{ blink.pending_layer - sorts what was recorded into layers: as few as possible, but what may move by itself stays
  apart, and nothing gets above what was drawn after it. After Chromium 150's
  third_party/blink/renderer/platform/graphics/compositing/pending_layer.* and the class Layerizer of
  paint_artifact_compositor.cc there. Copyright The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE. What is different here:
  - All layers are made anew for each picture of the page.
  - Letters are always smoothed in shades of grey, so a layer need not be opaque for them. }
unit blink.pending_layer;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  gfx.geometry, skia.color, blink.paint_artifact, blink.paint_property_nodes;

type
  { kOverlapLayer: only because it lies above another one. kScrollHitTestLayer: draws nothing, but shows where
    something can be scrolled }
  TLayerKind = (kPlainLayer, kOverlapLayer, kScrollHitTestLayer);

  { some chunks that will be drawn on one layer. It grows while more are merged into it }
  TPendingLayer = class
  private
    FArtifact: TPaintArtifact;
    FChunks: TChunkIndices;
    FState: TPropertyState;
    FBounds, FOpaqueRect: TRectF;
    { of the chunk whose colour is all that is to be seen; or -1 }
    FSolidChunk: LongInt;
    FKind: TLayerKind;
    FHasText, FHasHoles, FDrawsContent, FHasDecompositedBlendMode: Boolean;
    FOffset: TVector2dF;
    { the scrollers whose content is drawn into the layer }
    FScrollers: array of TTransformNode;
    function CanUpcast(Guest: TPendingLayer; const GuestState: TPropertyState; IsComposited: TIsCompositedScroll;
      out Common: TPropertyState): Boolean;
    function HasScroller(Node: TTransformNode): Boolean;
    function MapOpaqueRect(const NewState: TPropertyState; const Bounds: TRectF; IsTight: Boolean): TRectF;
    { nothing is left of the effect: it can be done while drawing }
    procedure Upcast(const NewState: TPropertyState);
    function GetIsSolidColor: Boolean;
  public
    constructor Create(AArtifact: TPaintArtifact; Chunk: LongInt; AKind: TLayerKind);
    { Guest, that comes after it, is drawn on it too. False: that cannot be }
    function Merge(Guest: TPendingLayer; IsComposited: TIsCompositedScroll): Boolean;
    function MightOverlap(Other: TPendingLayer): Boolean;
    { its place in the space of State }
    procedure GetBounds(out Offset: TVector2dF; out Size: TSize);
    { one that no chunk decides alone: that of most of the layer }
    function BackgroundColor: TSkColor4f;
    { it needs no pixels of its own }
    function UsesSolidColorLayer: Boolean;
    function SolidColor: TSkColor4f;
    { of kScrollHitTestLayer }
    function Scrolling: TTransformNode;
    { the chunks have their transforms, although the layer has none of them any more }
    property OffsetOfDecompositedTransforms: TVector2dF read FOffset;
    property Artifact: TPaintArtifact read FArtifact;
    property Chunks: TChunkIndices read FChunks;
    property State: TPropertyState read FState;
    property Bounds: TRectF read FBounds;
    property OpaqueRect: TRectF read FOpaqueRect;
    property Kind: TLayerKind read FKind;
    property HasText: Boolean read FHasText;
    { it has places for pictures of other processes, and nobody else is on it }
    property HasHoles: Boolean read FHasHoles;
    property DrawsContent: Boolean read FDrawsContent;
    property IsSolidColor: Boolean read GetIsSolidColor;
  end;

  TPendingLayers = array of TPendingLayer;

{ in the order in which they are drawn. Whoever asks for them frees them }
function Layerize(Artifact: TPaintArtifact): TPendingLayers;
{ is what is in a scroller, and was recorded with Node, a layer? }
function NeedsCompositedScrolling(Node: TTransformNode): Boolean;

implementation

uses
  Math, gfx.color_utils, skia.blend_mode;

const
  { how much larger than its parts a layer may be: a square of 100 pixels }
  kMergeSparsityTolerance: Single = 10000;
  { how much of a layer a colour must fill to be its background }
  kLeastBackground: Single = 0.5;

{ one that wants a layer for itself gets it. Others only if they can be scrolled, and are not plain }
function NeedsCompositedScrolling(Node: TTransformNode): Boolean;
begin
  if Node.Reasons <> [] then
    Exit(True);
  Result := Node.Scroll.IsScrollable and (Node.Scroll.WantsLayer or not Node.Scroll.IsPlain);
end;

function AreaOf(const R: TRectF): Single; inline;
begin
  Result := Single(R.Width * R.Height);
end;

{ what is nearly at whole pixels is meant to be there }
procedure PreserveNearIntegral(var R: TRectF);

  function IsNear(X: Single): Boolean;
  const
    kTolerance: Single = 1e-3;
  begin
    Result := Abs(Single(Floor(X + 0.5) - X)) <= kTolerance;
  end;

begin
  if IsNear(R.X) and IsNear(R.Y) and IsNear(R.Right) and IsNear(R.Bottom) then
    R := TRectF.Create(ToRoundedRect(R));
end;

{ TPendingLayer }

{ begins with a single chunk }
constructor TPendingLayer.Create(AArtifact: TPaintArtifact; Chunk: LongInt; AKind: TLayerKind);
var
  First: PPaintChunk;
  Limit: TRectF;
begin
  FArtifact := AArtifact;
  First := FArtifact.Chunks[Chunk];
  SetLength(FChunks, 1);
  FChunks[0] := Chunk;
  FState := First.State;
  FBounds := TRectF.Create(First.Bounds);
  FOpaqueRect := TRectF.Create(First.OpaqueRect);
  FSolidChunk := -1;
  { a chunk of one colour may do without pixels }
  if First.Background.IsSolid then
    FSolidChunk := Chunk;
  FKind := AKind;
  FHasText := First.HasText;
  FHasHoles := First.HasHoles;
  FDrawsContent := First.DrawsContent;
  FOffset := TVector2dF.Create(0, 0);
  { what lies beyond the limit is never seen }
  if VisibilityLimit(FState, Limit) then
  begin
    FBounds.Intersect(Limit);
    if FBounds.IsEmpty then
      FDrawsContent := False;
  end;
  FOpaqueRect.Intersect(FBounds);
  { the place where it can be scrolled is drawn on this layer }
  if (FKind = kPlainLayer) and (First.Scrolling <> nil) then
  begin
    SetLength(FScrollers, 1);
    FScrollers[0] := First.Scrolling;
  end;
end;

function TPendingLayer.GetIsSolidColor: Boolean;
begin
  Result := FSolidChunk >= 0;
end;

function TPendingLayer.SolidColor: TSkColor4f;
begin
  Result := FArtifact.Chunks[FSolidChunk].Background.Color;
end;

function TPendingLayer.Scrolling: TTransformNode;
begin
  Result := FArtifact.Chunks[FChunks[0]].Scrolling;
end;

{ layers begin and end at whole pixels }
procedure TPendingLayer.GetBounds(out Offset: TVector2dF; out Size: TSize);
var
  Around: TRect;
begin
  Size := ToCeiledSize(FBounds.Size);
  Offset := TVector2dF.Create(FBounds.X, FBounds.Y);
  { one of a single colour may be anywhere, as it has no pixels }
  if IsSolidColor then
    Exit;
  Around := ToEnclosingRect(FBounds);
  { it had better not get transparent edges }
  if FOpaqueRect.Contains(TRectF.Create(FBounds.X, FBounds.Y, Size.Width, Size.Height))
    and not FOpaqueRect.Contains(TRectF.Create(Around)) then
    Exit;
  Offset := TVector2dF.Create(Around.X, Around.Y);
  Size := Around.Size;
end;

{ where the opaque part is in the new state. If that is no simple rectangle, there is none }
function TPendingLayer.MapOpaqueRect(const NewState: TPropertyState; const Bounds: TRectF; IsTight: Boolean): TRectF;
begin
  if not IsTight or FOpaqueRect.IsEmpty then
    Exit(TRectF.Create(0, 0, 0, 0));
  if FOpaqueRect = FBounds then
    Exit(Bounds);
  Result := LocalToAncestorVisualRect(FState, NewState, FOpaqueRect);
  Result.Intersect(Bounds);
end;

{ it moves outwards to NewState, and what was around it is done while its chunks are drawn }
procedure TPendingLayer.Upcast(const NewState: TPropertyState);
var
  Mapped: TRectF;
  IsTight: Boolean;
begin
  { it has to be mixed with what is below, so it needs the right layer }
  if FState.Effect.BlendMode <> kSkBlendSrcOver then
    FHasDecompositedBlendMode := True;
  IsTight := True;
  Mapped := LocalToAncestorVisualRect(FState, NewState, FBounds, IsTight);
  FOpaqueRect := MapOpaqueRect(NewState, Mapped, IsTight);
  FBounds := Mapped;
  FState := NewState;
  { its colour was mixed with others }
  FSolidChunk := -1;
end;

function TPendingLayer.HasScroller(Node: TTransformNode): Boolean;
var
  I: LongInt;
begin
  for I := 0 to High(FScrollers) do
    if FScrollers[I] = Node then
      Exit(True);
  Result := False;
end;

{ True if both can be on one layer, with the state Common }
function TPendingLayer.CanUpcast(Guest: TPendingLayer; const GuestState: TPropertyState;
  IsComposited: TIsCompositedScroll; out Common: TPropertyState): Boolean;
var
  Home, Other, Both: TTransformNode;
begin
  { a layer for scrolling stays alone, and both must have the same effect }
  if (FKind = kScrollHitTestLayer) or (Guest.FKind = kScrollHitTestLayer) or (FState.Effect <> GuestState.Effect)
    or not CanUpcastWith(FState, GuestState, IsComposited, Common) then
    Exit(False);
  { what a scroller shows can go onto the layer only if the place where it can be scrolled is there already }
  Home := FState.Transform.NearestScroll;
  Other := Guest.FState.Transform.NearestScroll;
  if Home = Other then
    Exit(True);
  Both := Common.Transform.NearestScroll;
  Result := ((Other = Both) or HasScroller(Other)) and ((Home = Both) or Guest.HasScroller(Home));
end;

{ tries to put Guest onto this layer. If that would waste too many pixels, they stay two }
function TPendingLayer.Merge(Guest: TPendingLayer; IsComposited: TIsCompositedScroll): Boolean;
var
  Common: TPropertyState;
  Limit, NewBounds, OtherBounds, Both, Opaque: TRectF;
  HasLimit, IsTight, IsOtherTight: Boolean;
  Solid, I, Count: LongInt;
begin
  if FHasHoles or Guest.FHasHoles or not CanUpcast(Guest, Guest.FState, IsComposited, Common) then
    Exit(False);
  HasLimit := VisibilityLimit(Common, Limit);
  Solid := -1;
  Opaque := TRectF.Create(0, 0, 0, 0);
  { this one fills all that can be seen, so Guest adds nothing to its size }
  if not Guest.FHasDecompositedBlendMode and HasLimit and (Limit = FBounds) and (Common = FState)
    and (FOpaqueRect = FBounds) then
  begin
    { all of it is there already, and nothing shines through }
    Both := FBounds;
    Opaque := FBounds;
    if not Guest.FDrawsContent then
      Solid := FSolidChunk;
  end
  else
  begin
    IsTight := True;
    IsOtherTight := True;
    { where both would be on the common layer }
    NewBounds := LocalToAncestorVisualRect(FState, Common, FBounds, IsTight);
    OtherBounds := LocalToAncestorVisualRect(Guest.FState, Common, Guest.FBounds, IsOtherTight);
    if HasLimit then
    begin
      NewBounds.Intersect(Limit);
      OtherBounds.Intersect(Limit);
    end;
    Both := UnionRects(NewBounds, OtherBounds);
    if not Guest.FHasDecompositedBlendMode then
    begin
      { there would be too much empty room between them }
      if Single(AreaOf(Both) - Single(AreaOf(NewBounds) + AreaOf(OtherBounds))) > kMergeSparsityTolerance then
        Exit(False);
      { the largest opaque rectangle that both have together }
      Opaque := MaximumCoveredRect(MapOpaqueRect(Common, NewBounds, IsTight),
        Guest.MapOpaqueRect(Common, OtherBounds, IsOtherTight));
      { it still has one colour if the larger one does, and the other draws nothing }
      if IsSolidColor and IsTight and not Guest.FDrawsContent and (NewBounds = Both) then
        Solid := FSolidChunk
      else if Guest.IsSolidColor and IsOtherTight and (OtherBounds = Both)
        and (not FDrawsContent or (Guest.SolidColor.A = 1)) then
        Solid := Guest.FSolidChunk;
      { a plain colour costs less than what it would save }
      if (FState.Transform.NearestComposited <> Guest.FState.Transform.NearestComposited)
        and (IsSolidColor or Guest.IsSolidColor) and (Solid < 0) then
        Exit(False);
    end;
    PreserveNearIntegral(Both);
    PreserveNearIntegral(Opaque);
  end;
  { from here on it is certain }
  Result := True;
  { the chunks of Guest come after its own }
  Count := Length(FChunks);
  SetLength(FChunks, Count + Length(Guest.FChunks));
  for I := 0 to High(Guest.FChunks) do
    FChunks[Count + I] := Guest.FChunks[I];
  FBounds := Both;
  FState := Common;
  FDrawsContent := FDrawsContent or Guest.FDrawsContent;
  FOpaqueRect := Opaque;
  FHasText := FHasText or Guest.FHasText;
  FSolidChunk := Solid;
  { also the scrollers of Guest are here now }
  Count := Length(FScrollers);
  SetLength(FScrollers, Count + Length(Guest.FScrollers));
  for I := 0 to High(Guest.FScrollers) do
    FScrollers[Count + I] := Guest.FScrollers[I];
end;

{ can Other lie under or above it, also after something was scrolled? }
function TPendingLayer.MightOverlap(Other: TPendingLayer): Boolean;
begin
  Result := MightOverlapForCompositing(FBounds, FState, Other.FBounds, Other.FState);
end;

{ a mask always needs its pixels }
function TPendingLayer.UsesSolidColorLayer: Boolean;
begin
  Result := IsSolidColor and not (kBackdropFilterMaskReason in FState.Effect.Reasons);
end;

{ colours that fill most of the layer, from the top down until one is opaque }
function TPendingLayer.BackgroundColor: TSkColor4f;
var
  Colors: array of TSkColor4f;
  Least: Single;
  I: LongInt;
  Chunk: PPaintChunk;
  Color: TSkColor4f;
begin
  Colors := nil;
  Least := Single(Single(kLeastBackground * FBounds.Width) * FBounds.Height);
  for I := High(FChunks) downto 0 do
  begin
    Chunk := FArtifact.Chunks[FChunks[I]];
    Color := Chunk.Background.Color;
    if (Color.A = 0) or (Chunk.Background.Area < Least) then
      Continue;
    { a chunk with another effect counts only if that just makes it fainter }
    if Chunk.State.Effect <> FState.Effect then
    begin
      if (Chunk.State.Effect.Parent <> FState.Effect) or not Chunk.State.Effect.IsOpacityOnly then
        Continue;
      Color.A := Color.A * Chunk.State.Effect.Opacity;
    end;
    SetLength(Colors, Length(Colors) + 1);
    Colors[High(Colors)] := Color;
    if Color.A = 1 then
      Break;
  end;
  if Colors = nil then
    Exit(TSkColor4f.Create(0, 0, 0, 0));
  { then they are mixed from the bottom up }
  Result := Colors[High(Colors)];
  for I := High(Colors) - 1 downto 0 do
    Result := TSkColor4f.FromSkColor(GetResultingPaintColor(Colors[I].ToSkColor, Result.ToSkColor));
end;

{ --- sorting --- }

type
  { a list of things in which each is only once }
  TNodeList = record
    Items: array of Pointer;
    Count: LongInt;
    { False: it is there already }
    function Add(Node: Pointer): Boolean;
    function Has(Node: Pointer): Boolean;
  end;

  { goes through the chunks in order and finds a layer for each }
  TLayerizer = class
  private
    FArtifact: TPaintArtifact;
    FNextChunk: LongInt;
    FLayers: TPendingLayers;
    FCount: LongInt;
    { those with a layer that others may go onto }
    FStarted: TNodeList;
    function IsCompositedScroll(Node: TTransformNode): Boolean;
    procedure Add(Layer: TPendingLayer);
    function DecompositeEffect(Parent: TEffectNode; FirstInParent: LongInt; Effect: TEffectNode;
      Index: LongInt): Boolean;
    procedure LayerizeGroup(Group: TEffectNode; ForcesDrawing: Boolean);
    procedure DecompositeTransforms;
  end;

function TNodeList.Has(Node: Pointer): Boolean;
var
  I: LongInt;
begin
  { what was added last is most often asked for }
  for I := Count - 1 downto 0 do
    if Items[I] = Node then
      Exit(True);
  Result := False;
end;

function TNodeList.Add(Node: Pointer): Boolean;
begin
  if Has(Node) then
    Exit(False);
  if Count = Length(Items) then
    SetLength(Items, 2 * Count + 16);
  Items[Count] := Node;
  Inc(Count);
  Result := True;
end;

function TLayerizer.IsCompositedScroll(Node: TTransformNode): Boolean;
begin
  Result := NeedsCompositedScrolling(Node);
end;

procedure TLayerizer.Add(Layer: TPendingLayer);
begin
  if FCount = Length(FLayers) then
    SetLength(FLayers, 2 * FCount + 16);
  FLayers[FCount] := Layer;
  Inc(FCount);
end;

{ the effect around Effect that is directly in Ancestor; nil if it is not in there }
function ChildOfAlongPath(Ancestor, Effect: TEffectNode): TEffectNode;
begin
  Result := Effect;
  while (Result <> nil) and (Result.Parent <> Ancestor) do
    Result := Result.Parent;
end;

{ the only layer in Effect can do without it }
function TLayerizer.DecompositeEffect(Parent: TEffectNode; FirstInParent: LongInt; Effect: TEffectNode;
  Index: LongInt): Boolean;
var
  Layer, Previous: TPendingLayer;
  Group, Common, Ignored: TPropertyState;
  Siblings: LongInt;
begin
  Layer := FLayers[Index];
  { it has a reason for its own layer, or something else is on it }
  if (Layer.State.Effect <> Effect) or (Layer.Kind = kScrollHitTestLayer) or (Effect.Reasons <> []) then
    Exit(False);
  { the state in which the effect draws its result }
  Group := TPropertyState.Create(Effect.Space, Effect.OutputClip, Effect);
  if Group.Clip = nil then
    Group.Clip := Layer.State.Clip;
  { the content has to fit into it }
  if not CanUpcastWith(Group, Layer.State, IsCompositedScroll, Common) then
    Exit(False);
  Common.Effect := Parent;
  { the way it is mixed must come out the same }
  if Effect.BlendMode <> kSkBlendSrcOver then
  begin
    { all that it is mixed with must be on the layer that it will go onto }
    Siblings := Index - FirstInParent;
    if (Siblings > 2) or (Siblings = 2) and FLayers[FirstInParent].DrawsContent then
      Exit(False);
    if Siblings > 0 then
    begin
      Previous := FLayers[Index - 1];
      if Previous.DrawsContent and not Previous.CanUpcast(Layer, Common, IsCompositedScroll, Ignored) then
        Exit(False);
    end;
  end;
  Layer.Upcast(Common);
  Result := True;
end;

{ all chunks in Group, and those of the effects in it. ForcesDrawing: something around it makes pixels even of
  nothing }
procedure TLayerizer.LayerizeGroup(Group: TEffectNode; ForcesDrawing: Boolean);
var
  First, FirstInSubgroup, I: LongInt;
  Chunk: PPaintChunk;
  Subgroup: TEffectNode;
  Kind: TLayerKind;
  New: TPendingLayer;
  Composited: TTransformNode;
begin
  First := FCount;
  while FNextChunk < FArtifact.ChunkCount do
  begin
    { the chunk lies directly in Group }
    Chunk := FArtifact.Chunks[FNextChunk];
    if Chunk.State.Effect = Group then
    begin
      Kind := kPlainLayer;
      if (Chunk.Scrolling <> nil) and NeedsCompositedScrolling(Chunk.Scrolling) then
        Kind := kScrollHitTestLayer;
      Add(TPendingLayer.Create(FArtifact, FNextChunk, Kind));
      Inc(FNextChunk);
      { the place for scrolling gets no company }
      if Kind = kScrollHitTestLayer then
        Continue;
    end
    else
    begin
      Subgroup := ChildOfAlongPath(Group, Chunk.State.Effect);
      { the chunk is not in here any more, so the group has ended }
      if Subgroup = nil then
        Break;
      FirstInSubgroup := FCount;
      LayerizeGroup(Subgroup, ForcesDrawing or Subgroup.DrawsContent);
      { more than one layer came out, or the effect has to stay: nothing to merge }
      if (FirstInSubgroup <> FCount - 1) or not DecompositeEffect(Group, First, Subgroup, FirstInSubgroup) then
        Continue;
    end;
    New := FLayers[FCount - 1];
    if ForcesDrawing then
      New.FDrawsContent := True;
    { the first in something that moves by itself begins a layer, so all that moves with it can go there }
    Composited := New.State.Transform.NearestComposited;
    if (Composited <> nil) and (Composited.Reasons - [kFixedPositionReason, kFixedToBottomReason] <> [])
      and (Composited.Reasons <> [kStickyPositionReason]) and FStarted.Add(Composited) then
      Continue;
    { looks for a layer to go onto, from the top down }
    for I := FCount - 2 downto First do
    begin
      if FLayers[I].Merge(New, IsCompositedScroll) then
      begin
        New.Free;
        Dec(FCount);
        Break;
      end;
      { it may lie on this one, so it must not go below it }
      if New.MightOverlap(FLayers[I]) then
      begin
        New.FKind := kOverlapLayer;
        Break;
      end;
    end;
  end;
end;

{ a layer that is only moved needs no transform for that }
procedure TLayerizer.DecompositeTransforms;
const
  kNotFor2dTranslation = [Low(TCompositingReason)..High(TCompositingReason)] - [k3DTransformReason,
    kTrivial3DTransformReason, k3DTranslateReason, k3DRotateReason, k3DScaleReason];
var
  { each transform is looked at once }
  Possible, Impossible, Seen: TNodeList;
  I: LongInt;
  Node: TTransformNode;
  Clip: TClipNode;
  Effect: TEffectNode;
  Layer: TPendingLayer;

  { neither it nor those around it can go }
  procedure Exclude(Node: TTransformNode);
  begin
    while (Node <> nil) and (Node.Parent <> nil) do
    begin
      if not Impossible.Add(Node) then
        Exit;
      Node := Node.Parent;
    end;
  end;

begin
  Possible := Default(TNodeList);
  Impossible := Default(TNodeList);
  Seen := Default(TNodeList);
  for I := 0 to FCount - 1 do
  begin
    Layer := FLayers[I];
    { all transforms up to the root are tried }
    Node := Layer.State.Transform;
    while (Node.Parent <> nil) and not Possible.Has(Node) and not Impossible.Has(Node) do
    begin
      { only plain moves can go, and none that scrolls or may move by itself }
      if not Node.IsIdentityOr2dTranslation or (Node.Scroll <> nil) or (Node.Reasons * kNotFor2dTranslation <> [])
        or not Node.FlattensAsParent or not Node.ShowsBackfaceAsParent then
      begin
        Exclude(Node);
        Break;
      end;
      Possible.Add(Node);
      Node := Node.Parent;
    end;
    { clips and effects still need theirs }
    Clip := Layer.State.Clip;
    while (Clip.Parent <> nil) and Seen.Add(Clip) do
    begin
      Exclude(Clip.Space);
      Clip := Clip.Parent;
    end;
    Effect := Layer.State.Effect;
    while (Effect.Parent <> nil) and Seen.Add(Effect) do
    begin
      Exclude(Effect.Space);
      Effect := Effect.Parent;
    end;
    if Layer.Kind = kScrollHitTestLayer then
      Exclude(Layer.Scrolling);
  end;
  { then the moves are added to each layer's own place }
  for I := 0 to FCount - 1 do
  begin
    Layer := FLayers[I];
    Node := Layer.State.Transform;
    while (Node.Parent <> nil) and not Impossible.Has(Node) do
    begin
      Layer.FOffset := Layer.FOffset + Node.Matrix.To2dTranslation;
      Node := Node.Parent;
    end;
    Layer.FState.Transform := Node;
    Layer.FBounds.Offset(Layer.FOffset);
    Layer.FOpaqueRect.Offset(Layer.FOffset);
  end;
end;

{ from what was recorded to a list of layers }
function Layerize(Artifact: TPaintArtifact): TPendingLayers;
var
  Layerizer: TLayerizer;
begin
  Layerizer := TLayerizer.Create;
  try
    Layerizer.FArtifact := Artifact;
    Layerizer.LayerizeGroup(Artifact.Trees.Root.Effect, False);
    Layerizer.DecompositeTransforms;
    SetLength(Layerizer.FLayers, Layerizer.FCount);
    Result := Layerizer.FLayers;
  finally
    Layerizer.Free;
  end;
end;

end.
