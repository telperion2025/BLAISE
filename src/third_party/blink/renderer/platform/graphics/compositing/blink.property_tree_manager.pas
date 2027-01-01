{ blink.property_tree_manager - which layers are put together before they are drawn on others, and with what. After
  Chromium 150's third_party/blink/renderer/platform/graphics/compositing/{property_tree_manager,
  paint_artifact_compositor,content_layer_client_impl,adjust_mask_layer_geometry}.cc. Copyright 2015-2026 The Chromium
  Authors. BSD licence, see LICENSE. Pascal version copyright (c) 2026 Andrew Christison.
  What is different here:
  - Chromium copies all nodes into trees of the compositor, which lives in a thread of its own. Here layers name the
    nodes themselves, and only effects have a tree of their own, since clips make some more of them;
  - everything is made anew, nothing is animated or shared between pages. }
unit blink.property_tree_manager;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  cc.paint_op_buffer, gfx.geometry, skia.blend_mode, skia.color, skia.path, skia.rrect,
  blink.compositor_filter_operations, blink.paint_artifact, blink.paint_property_nodes,
  blink.pending_layer;

type
  { why something is drawn on pixels of its own first. For the last two it is not, if it is a single layer }
  TSurfaceReason = (kNoSurface, kRootSurface, kClipAxisSurface, kRoundedCornerSurface, kClipPathSurface,
    kBackdropScopeSurface, kFilterSurface, kBackdropFilterSurface, kBlendModeSurface, kFlatteningSurface,
    kScaleSurface, kDstInSurface, kOpacitySurface);

  TCompositedLayer = class;

  { something that is done to several layers at once. Those with a Reason get pixels of their own }
  TLayerEffect = class
  private
    FCount: LongInt;
    FHasText, FHasChildSurface: Boolean;
  public
    Parent: TLayerEffect;
    Transform: TTransformNode;
    Clip: TClipNode;
    Opacity: Single;
    BlendMode: TSkBlendMode;
    Filters, BackdropFilters: ICompositorFilters;
    BackdropBounds: TSkPath;
    Reason: TSurfaceReason;
    IsForScale: Boolean;
    { it only cuts off corners, and that can be done with each layer. Corners is in the space of CornersSpace }
    HasCorners: Boolean;
    Corners: TSkRRect;
    CornersSpace: TTransformNode;
    { how much is to be seen, also of what is behind }
    BackdropMask: TCompositedLayer;
    constructor Create(AParent: TLayerEffect);
    function HasSurface: Boolean; inline;
  end;

  { a layer with its place in the three trees }
  TCompositedLayer = class
  private
    FPending: TPendingLayer;
    FList: TDisplayItemList;
    FFills: Boolean;
    function GetList: TDisplayItemList;
  public
    Transform: TTransformNode;
    Clip: TClipNode;
    Effect: TLayerEffect;
    { in the space of Transform }
    Offset: TVector2dF;
    Size: TSize;
    DrawsContent, IsOpaque, HasText, HasHoles, IsBackdropMask: Boolean;
    { it needs no pixels of its own }
    IsSolid: Boolean;
    { with IsSolid all that there is }
    Background: TSkColor4f;
    destructor Destroy; override;
    { moved by -Offset }
    property List: TDisplayItemList read GetList;
  end;

  { the layers in the order in which they are drawn }
  TLayerTree = class
  private type
    TAlignment = (kAligned, kMisaligned, kUnknown);
    { what was made of a clip. Both can be }
    TClipEffects = set of (kForNonTrivialClip, kForAxisAlignment);
    PState = ^TState;
    { where in the trees it is now. Each step inwards is put onto a stack }
    TState = record
      Made: TLayerEffect;
      Kinds: TClipEffects;
      Effect: TEffectNode;
      Clip: TClipNode;
      Transform: TTransformNode;
      Alignment: TAlignment;
      { of clips that have no pixels of their own }
      IsWithinCorners: Boolean;
      { nothing is drawn with it yet }
      NeedsNoMask: Boolean;
    end;
  private
    FEffects: array of TLayerEffect;
    FLayers: array of TCompositedLayer;
    FStack: array of TState;
    { effects and what was made of them }
    FNodes: array of TEffectNode;
    FMade: array of TLayerEffect;
    function Top: PState; inline;
    function GetCount: LongInt; inline;
    function GetLayer(Index: LongInt): TCompositedLayer; inline;
    function NewEffect(Parent: TLayerEffect): TLayerEffect;
    procedure Push(Made: TLayerEffect; Kinds: TClipEffects; Effect: TEffectNode; Clip: TClipNode;
      Transform: TTransformNode);
    procedure Close;
    procedure EmitMask;
    function IsMisaligned(Index: LongInt): Boolean;
    function KindsFor(Clip: TClipNode): TClipEffects;
    function CornersOf(Clip: TClipNode; Kinds: TClipEffects; Transform: TTransformNode; out Corners: TSkRRect): Boolean;
    procedure Fill(Made: TLayerEffect; Effect: TEffectNode; Clip: TClipNode);
    function MakeEffectsForClips(Target: TClipNode; Next: TEffectNode): TLayerEffect;
    procedure MakeEffects(Next: TEffectNode);
    procedure SwitchTo(Effect: TEffectNode; Clip: TClipNode; DrawsContent: Boolean);
    procedure Add(Pending: TPendingLayer);
    procedure FindSurfaces;
  public
    { the pending layers have to stay as long as this does }
    constructor Create(const Pending: TPendingLayers; const Root: TPropertyState);
    destructor Destroy; override;
    function Root: TLayerEffect; inline;
    property Count: LongInt read GetCount;
    property Layers[Index: LongInt]: TCompositedLayer read GetLayer; default;
  end;

implementation

uses
  Math, gfx.transform, skia.canvas, skia.matrix, skia.paint, blink.float_rounded_rect;

{ --- TLayerEffect --- }

constructor TLayerEffect.Create(AParent: TLayerEffect);
begin
  inherited Create;
  Parent := AParent;
  Opacity := 1;
  BlendMode := kSkBlendSrcOver;
end;

function TLayerEffect.HasSurface: Boolean;
begin
  Result := Reason <> kNoSurface;
end;

function IsConditional(Reason: TSurfaceReason): Boolean; inline;
begin
  Result := Reason in [kDstInSurface, kOpacitySurface];
end;

{ --- TCompositedLayer --- }

destructor TCompositedLayer.Destroy;
begin
  FList.Free;
  inherited;
end;

{ the steps are only put together when somebody draws the layer }
function TCompositedLayer.GetList: TDisplayItemList;
begin
  if FList = nil then
  begin
    FList := FPending.Artifact.ToDisplayList(FPending.State, FPending.Chunks, Offset);
    if FFills then
      { nothing is drawn, but it counts }
      FList.EndPaintOfUnpaired(TRect.Create(0, 0, Size.Width, Size.Height));
  end;
  Result := FList;
end;

{ --- masks --- }

{ what is masked may be drawn by pixels of another size. About two pixels of the window on each side are added so that
  the mask covers its edges }
procedure AdjustMask(Transform: TTransformNode; Root: TTransformNode; var Offset: TVector2dF; var Size: TSize);
var
  M: TTransform;
  Pixel: TRectF;
  Outset: LongInt;
begin
  Pixel := TRectF.Create(0, 0, 1, 1);
  { how large a pixel of the window is on the layer }
  if SourceToDestinationProjection(Root, Transform, M) then
    Pixel := M.MapRect(Pixel)
  else
    Pixel := TRectF.Create(0, 0, 0, 0);
  Outset := Ceil(Min(Max(Pixel.Width, Pixel.Height) * 2, 1000));
  Offset := TVector2dF.Create(Offset.X - Outset, Offset.Y - Outset);
  Size := TSize.Create(Size.Width + 2 * Outset, Size.Height + 2 * Outset);
end;

{ a layer with the shape of Clip }
function MakeMaskLayer(Clip: TClipNode; Transform, Root: TTransformNode): TCompositedLayer;
var
  M: TTransform;
  Around: TRect;
  Shape: TSkRRect;
  Flags: TPaintFlags;
  Recorder: TPaintRecorder;
  By: TVector2dF;
begin
  Result := TCompositedLayer.Create;
  { first where the shape is in the space of the mask }
  Shape := Clip.PaintRect.ToSkRRect;
  SourceToDestinationProjection(Clip.Space, Transform, M);
  Around := M.MapRect(gfx.geometry.ToEnclosingRect(Clip.PaintRect.Rect));
  Result.Offset := TVector2dF.Create(Around.X, Around.Y);
  Result.Size := Around.Size;
  AdjustMask(Transform, Root, Result.Offset, Result.Size);
  M.PostTranslate(-Result.Offset.X, -Result.Offset.Y);

  { then it is drawn there in black, as only its alpha counts }
  Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1), True);
  Recorder := TPaintRecorder.Create;
  if M.IsIdentityOr2dTranslation then
    By := M.To2dTranslation;
  { a round rectangle that is only moved can be drawn as it is }
  if not Clip.HasPath and M.IsIdentityOr2dTranslation then
  begin
    Shape.Offset(By.X, By.Y);
    Recorder.DrawRRect(Shape, Flags);
  end
  else
  begin
    Recorder.Save;
    if M.IsIdentityOr2dTranslation then
      Recorder.Translate(By.X, By.Y)
    else
      Recorder.Concat(M.ToSkM44);
    { a path is a second limit }
    if Clip.HasPath then
      Recorder.ClipPath(Clip.Path, True);
    Recorder.DrawRRect(Shape, Flags);
    Recorder.Restore;
  end;
  Result.FList := TDisplayItemList.Create;
  Result.FList.Push(MakeDrawRecordOp(Recorder.Finish));
  Result.FList.EndPaintOfUnpaired(TRect.Create(0, 0, Result.Size.Width, Result.Size.Height));
  Recorder.Free;
  Result.DrawsContent := True;
end;

{ --- TLayerTree: effects --- }

function TLayerTree.Top: PState;
begin
  Result := @FStack[High(FStack)];
end;

function TLayerTree.GetCount: LongInt;
begin
  Result := Length(FLayers);
end;

function TLayerTree.GetLayer(Index: LongInt): TCompositedLayer;
begin
  Result := FLayers[Index];
end;

function TLayerTree.Root: TLayerEffect;
begin
  Result := FEffects[0];
end;

function TLayerTree.NewEffect(Parent: TLayerEffect): TLayerEffect;
begin
  Result := TLayerEffect.Create(Parent);
  SetLength(FEffects, Length(FEffects) + 1);
  FEffects[High(FEffects)] := Result;
end;

{ goes one step inwards }
procedure TLayerTree.Push(Made: TLayerEffect; Kinds: TClipEffects; Effect: TEffectNode; Clip: TClipNode;
  Transform: TTransformNode);
var
  S: TState;
begin
  S.Made := Made;
  S.Kinds := Kinds;
  S.Effect := Effect;
  S.Clip := Clip;
  S.Transform := Transform;
  { with a surface it begins anew: all on it lies straight }
  S.Alignment := kAligned;
  S.IsWithinCorners := False;
  S.NeedsNoMask := kForNonTrivialClip in Kinds;
  { without one it depends on what is around it }
  if not Made.HasSurface or IsConditional(Made.Reason) then
  begin
    S.Alignment := Top^.Alignment;
    if (S.Alignment = kAligned) and (Transform <> Top^.Transform) then
      S.Alignment := kUnknown;
    S.IsWithinCorners := Top^.IsWithinCorners or (kForNonTrivialClip in Kinds);
  end;
  SetLength(FStack, Length(FStack) + 1);
  FStack[High(FStack)] := S;
end;

{ the clip of the effect on top is left: it cuts off what was drawn since }
procedure TLayerTree.EmitMask;
var
  S: PState;
  Layer: TCompositedLayer;
begin
  { nothing was drawn, or the corners are cut off in a simpler way }
  S := Top;
  if S^.NeedsNoMask or S^.Made.HasCorners then
    Exit;
  Layer := MakeMaskLayer(S^.Clip, S^.Transform, Root.Transform);
  Layer.Transform := S^.Transform;
  Layer.Effect := NewEffect(S^.Made);
  Layer.Effect.Transform := Root.Transform;
  Layer.Effect.Clip := S^.Made.Clip;
  { what is there stays only where the mask is }
  Layer.Effect.BlendMode := kSkBlendDstIn;
  Layer.Clip := S^.Made.Clip;
  SetLength(FLayers, Length(FLayers) + 1);
  FLayers[High(FLayers)] := Layer;
  { it is not for what is drawn, but for what is seen through it }
  if S^.Made.BackdropFilters <> nil then
  begin
    Layer.IsBackdropMask := True;
    S^.Made.BackdropMask := Layer;
  end;
end;

{ goes one step outwards }
procedure TLayerTree.Close;
var
  WithClips: Boolean;
begin
  WithClips := (Top^.Kinds = []) and Top^.Effect.MayHaveBackdropEffect;
  if kForNonTrivialClip in Top^.Kinds then
    EmitMask;
  SetLength(FStack, High(FStack));
  { those were made for it alone }
  if WithClips then
    while Top^.Kinds <> [] do
      Close;
end;

{ is one of them turned against the other? }
function MayBeMisaligned(A, B: TTransformNode): Boolean;
var
  M: TTransform;
begin
  if A = B then
    Exit(False);
  SourceToDestinationProjection(A, B, M);
  Result := not M.Preserves2dAxisAlignment;
end;

{ found only when it is needed, as it takes a matrix }
function TLayerTree.IsMisaligned(Index: LongInt): Boolean;
begin
  if FStack[Index].Alignment = kUnknown then
    if IsMisaligned(Index - 1) or MayBeMisaligned(FStack[Index - 1].Transform, FStack[Index].Transform) then
      FStack[Index].Alignment := kMisaligned
    else
      FStack[Index].Alignment := kAligned;
  Result := FStack[Index].Alignment = kMisaligned;
end;

{ empty: the compositor can do it by itself }
function TLayerTree.KindsFor(Clip: TClipNode): TClipEffects;
begin
  Result := [];
  if Clip.PaintRect.IsRounded or Clip.HasPath then
    Include(Result, kForNonTrivialClip);
  { a rectangle that leans cannot be cut off at pixels }
  if IsMisaligned(High(FStack)) or MayBeMisaligned(Clip.Space, Top^.Transform) then
    Include(Result, kForAxisAlignment);
end;

{ True if it is a round rectangle that can be cut off directly: round corners with the same radius both ways }
function TLayerTree.CornersOf(Clip: TClipNode; Kinds: TClipEffects; Transform: TTransformNode; out Corners: TSkRRect):
  Boolean;
var
  M: TTransform;
  By: TVector2dF;
  C: TSkRRectCorner;
begin
  Result := False;
  if (kForAxisAlignment in Kinds) or Clip.HasPath then
    Exit;
  Corners := Clip.PaintRect.ToSkRRect;
  for C := Low(C) to High(C) do
    if Corners.Radii[C].X <> Corners.Radii[C].Y then
      Exit;
  { the corners must not be turned or made larger }
  if Transform <> Clip.Space then
  begin
    SourceToDestinationProjection(Clip.Space, Transform, M);
    if not M.IsIdentityOr2dTranslation then
      Exit;
    By := M.To2dTranslation;
    Corners.Offset(By.X, By.Y);
  end;
  Result := True;
end;

{ what the node of the page says about the effect, and why it needs a surface }
procedure TLayerTree.Fill(Made: TLayerEffect; Effect: TEffectNode; Clip: TClipNode);
begin
  Made.Clip := Clip;
  Made.Transform := Effect.Space;
  Made.Opacity := Effect.Opacity;
  Made.IsForScale := Effect.IsForScale;
  if (Effect.Filters <> nil) or (kWillChangeFilterReason in Effect.Reasons) then
    Made.Reason := kFilterSurface
  else if (Effect.BackdropFilters <> nil) or (kWillChangeBackdropFilterReason in Effect.Reasons) then
    Made.Reason := kBackdropFilterSurface
  else if (Effect.BlendMode <> kSkBlendSrcOver) and (Effect.BlendMode <> kSkBlendDstIn) then
    Made.Reason := kBlendModeSurface
  else if kTransform3DSceneLeafReason in Effect.Reasons then
    Made.Reason := kFlatteningSurface
  else if Effect.BlendMode = kSkBlendDstIn then
    Made.Reason := kDstInSurface
  else if Effect.Opacity <> 1 then
    Made.Reason := kOpacitySurface
  else
    Made.Reason := kNoSurface;
  { what is behind it is changed by it }
  if Effect.MayHaveBackdropEffect then
  begin
    Made.BackdropFilters := Effect.BackdropFilters;
    Made.BackdropBounds := Effect.BackdropBounds;
    Made.BlendMode := Effect.BlendMode;
  end
  else
    Made.Filters := Effect.Filters;
end;

{ clips that are no upright rectangles are effects: what they cut off is drawn on pixels of its own first. If Next is
  given and needs what is behind it, then the outermost of them does what it does, and is the result }
function TLayerTree.MakeEffectsForClips(Target: TClipNode; Next: TEffectNode): TLayerEffect;
type
  { a clip that needs an effect of its own }
  TPendingClip = record
    Clip: TClipNode;
    Kinds: TClipEffects;
  end;
var
  Pending: array of TPendingClip;
  Shared, Before, Node: TClipNode;
  Kinds: TClipEffects;
  IsBackdrop: Boolean;
  I, J: LongInt;
  Made: TLayerEffect;
  OutputClip: TClipNode;
  Space: TTransformNode;
  Corners: TSkRRect;

  { is Clip among those from Last out to First? }
  function IsBetween(Clip, Last, First: TClipNode): Boolean;
  begin
    while Last <> First do
    begin
      if Last = Clip then
        Exit(True);
      Last := Last.Parent;
    end;
    Result := False;
  end;

  { the round corners of S are done with a surface after all }
  procedure ForceSurface(const S: TState);
  begin
    if kForNonTrivialClip in S.Kinds then
      S.Made.Reason := kRoundedCornerSurface;
  end;

begin
  Result := nil;
  IsBackdrop := (Next <> nil) and Next.MayHaveBackdropEffect;
  { what is behind must be complete, so all clips are closed before }
  if IsBackdrop then
  begin
    while Top^.Kinds <> [] do
      Close;
    { no further out than this may be seen through it }
    if Top^.Made <> Root then
      Top^.Made.Reason := kBackdropScopeSurface;
  end
  else
  begin
    { goes out to the clip that both have in common }
    Shared := CommonAncestor(Top^.Clip, Target);
    while Top^.Clip <> Shared do
    begin
      if Top^.Kinds = [] then
        { what is drawn is not cut off by all that cuts off its effect }
        Exit;
      Before := Top^.Clip;
      Close;
      { one effect stands for several clips here, so it is gone completely }
      if IsBetween(Shared, Before, Top^.Clip) then
        Break;
    end;
  end;

  { collects those clips on the way in that need an effect }
  Pending := nil;
  Node := Target;
  while (Node <> nil) and (Node <> Top^.Clip) do
  begin
    Kinds := KindsFor(Node);
    if Kinds <> [] then
    begin
      I := Length(Pending);
      SetLength(Pending, I + 1);
      Pending[I].Clip := Node;
      Pending[I].Kinds := Kinds;
    end;
    Node := Node.Parent;
  end;
  { all can be done with plain rectangles }
  if (Node = nil) or (Pending = nil) then
    Exit;

  { and makes them from the outside to the inside }
  for I := High(Pending) downto 0 do
  begin
    OutputClip := nil;
    if IsBackdrop then
    begin
      OutputClip := Target;
      Space := Next.Space;
    end
    else
      Space := Pending[I].Clip.Space;
    Made := NewEffect(Top^.Made);
    { on a surface that lies straight with it, the clip is an upright rectangle }
    if kForAxisAlignment in Pending[I].Kinds then
      if IsBackdrop then
        Include(Pending[I].Kinds, kForNonTrivialClip)
      else
      begin
        Made.Reason := kClipAxisSurface;
        OutputClip := Pending[I].Clip.Parent;
      end;
    { corners or a path }
    if kForNonTrivialClip in Pending[I].Kinds then
    begin
      if OutputClip = nil then
        OutputClip := Pending[I].Clip.Parent;
      if CornersOf(Pending[I].Clip, Pending[I].Kinds, Pending[I].Clip.Space, Corners) then
      begin
        Made.HasCorners := True;
        Made.Corners := Corners;
        Made.CornersSpace := Pending[I].Clip.Space;
        { a layer can be cut off like this only once }
        if Top^.IsWithinCorners then
          { those around it have to become surfaces, up to the next one that is }
          for J := High(FStack) downto 0 do
          begin
            if (J < High(FStack)) and FStack[J].Made.HasSurface and not IsConditional(FStack[J].Made.Reason) then
              Break;
            ForceSurface(FStack[J]);
          end;
      end
      { no simple corners, so it takes a mask }
      else if Pending[I].Clip.PaintRect.IsRounded then
        Made.Reason := kRoundedCornerSurface
      else
        Made.Reason := kClipPathSurface;
    end;
    if IsBackdrop then
    begin
      { the first one also does what Next does }
      Fill(Made, Next, OutputClip);
      Result := Made;
      IsBackdrop := False;
    end
    else
      Made.Clip := OutputClip;
    Made.Transform := Space;
    Push(Made, Pending[I].Kinds, Top^.Effect, Pending[I].Clip, Space);
  end;
end;

{ all effects from the one on top to Next }
procedure TLayerTree.MakeEffects(Next: TEffectNode);
var
  Made, Real: TLayerEffect;
  Clip: TClipNode;
begin
  if Next = Top^.Effect then
    Exit;
  { those around it come first }
  MakeEffects(Next.Parent);
  Real := nil;
  if Next.OutputClip <> nil then
  begin
    Clip := Next.OutputClip;
    Real := MakeEffectsForClips(Clip, Next);
  end
  else
  begin
    { no common clip, so all of them are closed }
    while Top^.Kinds <> [] do
      Close;
    Clip := Top^.Clip;
  end;
  Made := NewEffect(Top^.Made);
  if Real = nil then
  begin
    Fill(Made, Next, Clip);
    Real := Made;
  end
  else
  { the effect was done with the clips already, so this one is only a place in the tree }
  begin
    Made.Clip := Clip;
    Made.Transform := Next.Space;
  end;
  { so that a mask can find its effect again }
  SetLength(FNodes, Length(FNodes) + 1);
  FNodes[High(FNodes)] := Next;
  SetLength(FMade, Length(FNodes));
  FMade[High(FNodes)] := Real;
  Push(Made, [], Next, Clip, Next.Space);
end;

{ brings the stack to the place where the next layer is }
procedure TLayerTree.SwitchTo(Effect: TEffectNode; Clip: TClipNode; DrawsContent: Boolean);
var
  Shared: TEffectNode;
  I: LongInt;
begin
  Shared := CommonAncestor(Top^.Effect, Effect);
  while Top^.Effect <> Shared do
    Close;
  MakeEffects(Effect);
  MakeEffectsForClips(Clip, nil);
  { now something is on them, and they need their masks }
  if DrawsContent then
    for I := 0 to High(FStack) do
      FStack[I].NeedsNoMask := False;
end;

{ --- TLayerTree: layers --- }

{ makes a layer out of a pending one }
procedure TLayerTree.Add(Pending: TPendingLayer);
var
  Layer: TCompositedLayer;
  Effect: TEffectNode;
  Scroll: TScrollArea;
  I: LongInt;
begin
  Layer := TCompositedLayer.Create;
  Layer.FPending := Pending;
  Pending.GetBounds(Layer.Offset, Layer.Size);
  Effect := Pending.State.Effect;
  Layer.Transform := Pending.State.Transform;
  Layer.Clip := Pending.State.Clip;
  Layer.HasText := Pending.HasText;
  Layer.HasHoles := Pending.HasHoles;
  if Pending.Kind <> kScrollHitTestLayer then
  begin
    Layer.IsSolid := Pending.UsesSolidColorLayer;
    { one of a single colour }
    if Layer.IsSolid then
    begin
      Layer.DrawsContent := True;
      Layer.Background := Pending.SolidColor;
      Layer.IsOpaque := Layer.Background.A = 1;
    end
    else
    begin
      Layer.DrawsContent := Pending.DrawsContent;
      { a mask also cuts off where it has nothing, so it needs its full size }
      if Effect.BlendMode = kSkBlendDstIn then
      begin
        AdjustMask(Layer.Transform, Root.Transform, Layer.Offset, Layer.Size);
        Layer.FFills := True;
      end;
      Scroll := Layer.Transform.Scroll;
      { what is scrolled fills all of its scroller, even where nothing is drawn }
      if (Scroll <> nil) and (Layer.Size.Width >= Scroll.ContentsRect.Width)
        and (Layer.Size.Height >= Scroll.ContentsRect.Height) then
        Layer.FFills := True;
      Layer.Background := Pending.BackgroundColor;
      { opaque only if nothing shines through anywhere }
      Layer.IsOpaque := (Layer.Background.A <> 0) and Pending.OpaqueRect.Contains(
        TRectF.Create(Layer.Offset.X, Layer.Offset.Y, Layer.Size.Width, Layer.Size.Height));
    end;
  end;
  { finds or makes the effect for it }
  SwitchTo(Effect, Layer.Clip, Layer.DrawsContent);
  Layer.Effect := Top^.Made;
  { is it a mask for what is seen through its effect? }
  if (kBackdropFilterMaskReason in Effect.Reasons) and (Top^.Effect = Effect) then
    for I := High(FNodes) downto 0 do
      if FNodes[I] = Effect then
      begin
        if FMade[I] = Layer.Effect then
        begin
          Layer.IsBackdropMask := True;
          if Layer.Effect.Parent.BackdropFilters <> nil then
            Layer.Effect.Parent.BackdropMask := Layer;
        end;
        Break;
      end;
  SetLength(FLayers, Length(FLayers) + 1);
  FLayers[High(FLayers)] := Layer;
end;

{ a single layer can be drawn with its opacity where it belongs }
procedure TLayerTree.FindSurfaces;
var
  I: LongInt;
  E: TLayerEffect;
begin
  { how many layers each effect has }
  for I := 0 to High(FLayers) do
    if FLayers[I].DrawsContent then
    begin
      Inc(FLayers[I].Effect.FCount);
      FLayers[I].Effect.FHasText := FLayers[I].Effect.FHasText or FLayers[I].HasText;
    end;
  { from the inside to the outside, as each adds to the one around it }
  for I := High(FEffects) downto 1 do
  begin
    E := FEffects[I];
    { what grows as a whole is made once in its own size, but letters would get blurred }
    if (E.Reason = kNoSurface) and E.IsForScale and (E.FCount >= 2) and not E.FHasText then
      E.Reason := kScaleSurface;
    { with a single thing on it no surface is needed }
    if (E.FCount < 2) and IsConditional(E.Reason) and ((E.Reason <> kDstInSurface)
      or not (E.FHasChildSurface or E.HasCorners)) then
      E.Reason := kNoSurface;
    if E.HasSurface then
    begin
      { a surface counts as one, whatever is on it }
      Inc(E.Parent.FCount);
      E.Parent.FHasChildSurface := True;
    end
    else
    begin
      { without one, all of its layers count }
      Inc(E.Parent.FCount, E.FCount);
      E.Parent.FHasChildSurface := E.Parent.FHasChildSurface or E.FHasChildSurface;
    end;
    E.Parent.FHasText := E.Parent.FHasText or E.FHasText;
  end;
end;

{ adds one layer after the other, and closes what is left open }
constructor TLayerTree.Create(const Pending: TPendingLayers; const Root: TPropertyState);
var
  E: TLayerEffect;
  I: LongInt;
begin
  inherited Create;
  E := NewEffect(nil);
  E.Reason := kRootSurface;
  E.Transform := Root.Transform;
  E.Clip := Root.Clip;
  Push(E, [], Root.Effect, Root.Clip, Root.Transform);
  for I := 0 to High(Pending) do
    Add(Pending[I]);
  while Length(FStack) > 1 do
    Close;
  FindSurfaces;
end;

destructor TLayerTree.Destroy;
var
  I: LongInt;
begin
  for I := 0 to High(FLayers) do
    FLayers[I].Free;
  for I := 0 to High(FEffects) do
    FEffects[I].Free;
  inherited;
end;

end.
