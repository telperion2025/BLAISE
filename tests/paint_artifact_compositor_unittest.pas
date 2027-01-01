{ paint_artifact_compositor_unittest - after Chromium 150's
  third_party/blink/renderer/platform/graphics/compositing/paint_artifact_compositor_test.cc. Copyright 2015 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  Here only: which layers there are, where, and with which effects. What each draws is seen by tools/pictures.py. Not
  here: tests for what moves, is scrolled or drawn anew, for layers from elsewhere, and for the numbers of nodes. }
unit paint_artifact_compositor_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, test_paint_artifact, blink.float_rounded_rect, blink.paint_artifact,
  blink.paint_property_nodes, blink.pending_layer, blink.property_tree_manager, gfx.geometry, gfx.transform,
  skia.blend_mode, skia.rrect;

{ a list of what is to be drawn is divided into layers, which can be moved without being drawn anew }
type
  TPaintArtifactCompositorTest = class(TTestPaintArtifact)
  private
    FPending: TPendingLayers;
    FTree: TLayerTree;
    procedure Update;
    function Count: LongInt;
    { a layer each: place and size, in its own space }
    function Layers: string;
    { opacity of a layer's effect, and whether it is drawn on pixels of its own }
    function EffectOf(Layer: LongInt): string;
    function Effect(Layer: LongInt): TLayerEffect;
  public
    destructor Destroy; override;
  end;
  TCase = TPaintArtifactCompositorTest;

destructor TPaintArtifactCompositorTest.Destroy;
var
  I: LongInt;
begin
  FTree.Free;
  for I := 0 to High(FPending) do
    FPending[I].Free;
  inherited;
end;

procedure TPaintArtifactCompositorTest.Update;
var
  Artifact: TPaintArtifact;
begin
  { the pieces are joined into as few layers as possible }
  Artifact := Build;
  FPending := Layerize(Artifact);
  FTree := TLayerTree.Create(FPending, Artifact.Trees.Root);
end;

function TPaintArtifactCompositorTest.Count: LongInt;
begin
  Result := FTree.Count;
end;

{ the layers from the back to the front }
function TPaintArtifactCompositorTest.Layers: string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to FTree.Count - 1 do
  begin
    if I > 0 then
      Result := Result + '; ';
    Result := Result + Format('%g,%g %dx%d', [FTree[I].Offset.X, FTree[I].Offset.Y, FTree[I].Size.Width,
      FTree[I].Size.Height]);
  end;
end;

{ a surface means that the result is drawn first, and only then made transparent }
function TextOf(Effect: TLayerEffect): string;
begin
  Result := Format('%.1f', [Effect.Opacity]);
  if Effect.HasSurface then
    Result := Result + ' surface';
end;

function TPaintArtifactCompositorTest.Effect(Layer: LongInt): TLayerEffect;
begin
  Result := FTree[Layer].Effect;
end;

function TPaintArtifactCompositorTest.EffectOf(Layer: LongInt): string;
begin
  Result := TextOf(FTree[Layer].Effect);
end;

function Turn: TTransform;
begin
  Result := RotationMatrix(90);
end;

function Nothing: TTransform;
begin
  Result := TTransform.Translation(0, 0);
end;

{ --- PaintArtifactCompositorTest }

{ nothing to draw needs no layer }
procedure EmptyPaintArtifact;
var
  T: TCase;
begin
  T := TCase.Create;
  T.Update;
  EXPECT_EQ(0, T.Count);
  T.Free;
end;

{ the layer begins where its content does }
procedure OneChunkWithAnOffset;
var
  T: TCase;
begin
  T := TCase.Create;
  T.Chunk;
  T.Draw(50, -50, 100, 100, kWhite);
  T.Update;
  EXPECT_EQ('50,-50 100x100', T.Layers);
  T.Free;
end;

{ something that is turned in space gets a layer of its own }
procedure OneTransform;
var
  T: TCase;
  Transform: TTransformNode;
begin
  T := TCase.Create;
  Transform := T.Transform(T.T0, Turn, [k3DTransformReason], 100, 100);
  T.Chunk(Transform, T.C0, T.E0);
  T.Draw(0, 0, 100, 100, kWhite);
  T.Chunk;
  T.Draw(0, 0, 100, 100, kGray);
  T.Chunk(Transform, T.C0, T.E0);
  T.Draw(100, 0, 100, 100, kBlack);
  T.Update;
  { the third is drawn with the first, as it is not above the second }
  EXPECT_EQ('0,0 200x100; 0,0 100x100', T.Layers);
  EXPECT_TRUE(T.FTree[0].Transform = Transform);
  EXPECT_TRUE(T.FTree[1].Transform = T.T0);
  T.Free;
end;

{ nothing speaks against one layer for both }
procedure MergeSimpleChunks;
var
  T: TCase;
begin
  T := TCase.Create;
  T.Chunk;
  T.Draw(0, 0, 100, 100, kWhite);
  T.Chunk;
  T.Draw(0, 0, 200, 300, kGray);
  T.Update;
  EXPECT_EQ('0,0 200x300', T.Layers);
  T.Free;
end;

{ something plain, something with this state, and something plain again }
function LayersBetween(T: TCase; Transform: TTransformNode; Clip: TClipNode; Effect: TEffectNode; Width: LongInt = 200;
  Height: LongInt = 300): string;
begin
  T.Chunk;
  T.Draw(0, 0, 100, 100, kWhite);
  T.Chunk(Transform, Clip, Effect);
  T.Draw(0, 0, Width, Height, kBlack);
  T.Chunk;
  T.Draw(0, 0, 200, 300, kGray);
  T.Update;
  Result := T.Layers;
end;

{ what is cut off can be drawn that way in the same layer }
procedure MergeClip;
var
  T: TCase;
begin
  T := TCase.Create;
  EXPECT_EQ('0,0 200x300', LayersBetween(T, T.T0, T.Clip(T.C0, T.T0, 10, 20, 50, 60), T.E0));
  T.Free;
end;

{ the same for what is only moved }
procedure Merge2DTransform;
var
  T: TCase;
begin
  T := TCase.Create;
  EXPECT_EQ('0,0 200x300', LayersBetween(T, T.Translation(T.T0, 50, 50), T.C0, T.E0, 100, 100));
  T.Free;
end;

{ joined with what it is moved with, though that has a reason of its own }
procedure Merge2DTransformDirectAncestor;
var
  T: TCase;
  Transform: TTransformNode;
begin
  T := TCase.Create;
  Transform := T.Transform(T.T0, Nothing, [k3DTransformReason]);
  T.Chunk(Transform, T.C0, T.E0);
  T.Draw(0, 0, 100, 100, kWhite);
  T.Chunk(T.Translation(Transform, 50, 50), T.C0, T.E0);
  T.Draw(0, 0, 100, 100, kBlack);
  T.Update;
  EXPECT_EQ('0,0 150x150', T.Layers);
  T.Free;
end;

{ turned around the middle of the piece }
procedure MergeTransformOrigin;
var
  T: TCase;
begin
  T := TCase.Create;
  { what is turned begins 41.42 higher, and the layer at a whole pixel }
  EXPECT_EQ('0,-42 200x342', LayersBetween(T, T.Transform(T.T0, RotationMatrix(45), [], 100, 100), T.C0, T.E0, 100,
    100));
  T.Free;
end;

{ the same for what is nearly transparent }
procedure MergeOpacity;
var
  T: TCase;
begin
  T := TCase.Create;
  EXPECT_EQ('0,0 200x300', LayersBetween(T, T.T0, T.C0, T.Opacity(T.E0, 2 / 255), 100, 100));
  T.Free;
end;

{ the clip is in another space than what it cuts off }
procedure ClipPushedUp;
var
  T: TCase;
  Transform: TTransformNode;
begin
  T := TCase.Create;
  Transform := T.Translation(T.Translation(T.T0, 20, 25), 20, 25);
  EXPECT_EQ('0,0 200x300', LayersBetween(T, T.T0, T.Clip(T.C0, Transform, 10, 20, 50, 60), T.E0, 300, 400));
  T.Free;
end;

{ the same for an effect }
procedure EffectPushedUp;
var
  T: TCase;
  Transform: TTransformNode;
begin
  T := TCase.Create;
  Transform := T.Translation(T.Translation(T.T0, 20, 25), 20, 25);
  EXPECT_EQ('0,0 300x400', LayersBetween(T, T.T0, T.C0, T.Opacity(T.E0, Transform, T.C0, 2 / 255), 300, 400));
  T.Free;
end;

{ and for both, one within the other }
procedure EffectAndClipPushedUp;
var
  T: TCase;
  Transform: TTransformNode;
  Clip: TClipNode;
begin
  T := TCase.Create;
  Transform := T.Translation(T.T0, 20, 25);
  Clip := T.Clip(T.C0, Transform, 10, 20, 50, 60);
  Transform := T.Translation(Transform, 20, 25);
  EXPECT_EQ('0,0 200x300', LayersBetween(T, T.T0, Clip, T.Opacity(T.E0, Transform, Clip, 2 / 255), 300, 400));
  T.Free;
end;

procedure ClipAndEffectNoTransform;
var
  T: TCase;
  Clip: TClipNode;
begin
  T := TCase.Create;
  Clip := T.Clip(T.C0, T.T0, 10, 20, 50, 60);
  EXPECT_EQ('0,0 200x300', LayersBetween(T, T.T0, Clip, T.Opacity(T.E0, T.T0, Clip, 2 / 255), 300, 400));
  T.Free;
end;

{ one clip within the other }
procedure TwoClips;
var
  T: TCase;
  Clip: TClipNode;
begin
  T := TCase.Create;
  Clip := T.Clip(T.C0, T.T0, 20, 30, 10, 20);
  EXPECT_EQ('0,0 200x300', LayersBetween(T, T.T0, T.Clip(Clip, T.T0, 10, 20, 50, 60), T.E0, 300, 400));
  T.Free;
end;

{ the clip belongs to the space outside }
procedure TwoTransformsClipBetween;
var
  T: TCase;
  Transform: TTransformNode;
begin
  T := TCase.Create;
  Transform := T.Translation(T.Translation(T.T0, 20, 25), 20, 25);
  EXPECT_EQ('0,0 200x300', LayersBetween(T, Transform, T.Clip(T.C0, T.T0, 0, 0, 50, 60), T.E0, 300, 400));
  T.Free;
end;

{ with a reason in space nothing may be joined, as the last one lies above it }
procedure OverlapTransform;
var
  T: TCase;
begin
  T := TCase.Create;
  EXPECT_EQ('0,0 100x100; 50,50 100x100; 0,0 200x300', LayersBetween(T, T.Translation(T.T0, 50, 50,
    [k3DTransformReason]), T.C0, T.E0, 100, 100));
  T.Free;
end;

{ the colors are mixed with what is behind, in the same layer }
procedure NonCompositedSimpleExoticBlendMode;
var
  T: TCase;
  Masked: TEffectNode;
begin
  T := TCase.Create;
  Masked := T.Opacity(T.E0, 1, [kWillChangeOpacityReason]);
  T.Chunk(T.T0, T.C0, Masked);
  T.Draw(100, 100, 200, 200, kGray);
  T.Chunk(T.T0, T.C0, T.Blend(Masked, T.C0, kSkBlendXor));
  T.Draw(150, 150, 100, 100, kWhite);
  T.Update;
  EXPECT_EQ(1, T.Count);
  EXPECT_FALSE(T.Effect(0).HasSurface);
  EXPECT_TRUE(T.Effect(0).BlendMode = kSkBlendSrcOver);
  T.Free;
end;

{ the page has said that the way to mix will change, so it needs a layer }
procedure ForcedCompositedExoticBlendMode;
var
  T: TCase;
  Masked: TEffectNode;
begin
  T := TCase.Create;
  Masked := T.Opacity(T.E0, 1, [kWillChangeOpacityReason]);
  T.Chunk(T.T0, T.C0, Masked);
  T.Draw(100, 100, 200, 200, kGray);
  T.Chunk(T.T0, T.C0, T.Blend(Masked, T.C0, kSkBlendXor, [kWillChangeMixBlendModeReason]));
  T.Draw(150, 150, 100, 100, kWhite);
  T.Update;
  EXPECT_EQ(2, T.Count);
  EXPECT_TRUE(T.Effect(1).BlendMode = kSkBlendXor);
  { what is behind must be there as pixels before it can be mixed }
  EXPECT_TRUE(T.Effect(1).HasSurface);
  EXPECT_TRUE(T.Effect(1).Parent.HasSurface);
  T.Free;
end;

{ what is behind lies in two layers, so they cannot do it in one of them }
procedure CompositedExoticBlendModeOnTwo3DTransformLayers;
var
  T: TCase;
  Masked: TEffectNode;
begin
  T := TCase.Create;
  Masked := T.Opacity(T.E0, 1, [kWillChangeOpacityReason]);
  T.Chunk(T.Transform(T.T0, Nothing, [k3DTransformReason]), T.C0, Masked);
  T.Draw(100, 100, 200, 200, kGray);
  T.Chunk(T.Transform(T.T0, Nothing, [k3DTransformReason]), T.C0, Masked);
  T.Draw(100, 100, 200, 200, kBlack);
  T.Chunk(T.T0, T.C0, T.Blend(Masked, T.C0, kSkBlendXor));
  T.Draw(150, 150, 100, 100, kWhite);
  T.Update;
  EXPECT_EQ(3, T.Count);
  EXPECT_TRUE(T.Effect(2).BlendMode = kSkBlendXor);
  EXPECT_TRUE(T.Effect(2).HasSurface);
  EXPECT_TRUE(T.Effect(2).Parent.HasSurface);
  T.Free;
end;

{ with nothing behind it the way to mix makes no difference }
procedure DecompositeExoticBlendModeWithoutBackdrop;
var
  T: TCase;
  Parent: TEffectNode;
begin
  T := TCase.Create;
  Parent := T.Opacity(T.E0, 1, [kWillChangeOpacityReason]);
  T.Chunk(T.T0, T.C0, T.Blend(Parent, nil, kSkBlendScreen));
  T.Draw(100, 100, 200, 200, kGray);
  T.Chunk(T.T0, T.C0, T.Blend(Parent, nil, kSkBlendScreen));
  T.Draw(100, 100, 200, 200, kBlack);
  T.Update;
  EXPECT_EQ(1, T.Count);
  EXPECT_EQ('1.0', T.EffectOf(0));
  EXPECT_TRUE(T.Effect(0).BlendMode = kSkBlendSrcOver);
  T.Free;
end;

{ a layer in which nothing is drawn is nothing behind it either }
procedure DecompositeExoticBlendModeWithNonDrawingLayer;
var
  T: TCase;
  Parent: TEffectNode;
begin
  T := TCase.Create;
  Parent := T.Opacity(T.E0, 1, [kWillChangeOpacityReason]);
  T.Chunk(T.Transform(T.T0, Nothing, [kWillChangeTransformReason]), T.C0, Parent);
  T.Bounds(0, 0, 33, 44);
  T.Chunk(T.T0, T.C0, T.Blend(Parent, nil, kSkBlendScreen));
  T.Draw(100, 100, 200, 200, kGray);
  T.Chunk(T.T0, T.C0, T.Blend(Parent, nil, kSkBlendScreen));
  T.Draw(200, 200, 200, 200, kBlack);
  T.Update;
  EXPECT_EQ('0,0 33x44; 100,100 300x300', T.Layers);
  EXPECT_FALSE(T.FTree[0].DrawsContent);
  EXPECT_EQ('1.0', T.EffectOf(1));
  EXPECT_TRUE(T.Effect(1).BlendMode = kSkBlendSrcOver);
  T.Free;
end;

{ a clip alone is no reason for a layer }
procedure DecompositeClip;
var
  T: TCase;
begin
  T := TCase.Create;
  T.Chunk;
  T.Draw(50, 50, 100, 100, kGray);
  T.Chunk(T.T0, T.Clip(T.C0, T.T0, 75, 75, 100, 100), T.E0);
  T.Draw(100, 100, 100, 100, kGray);
  T.Update;
  EXPECT_EQ('50,50 125x125', T.Layers);
  T.Free;
end;

{ three boxes, of which the one in the middle has an effect }
procedure DrawThree(T: TCase; Effect: TEffectNode);
begin
  T.Chunk;
  T.Draw(50, 25, 100, 100, kGray);
  T.Chunk(T.T0, T.C0, Effect);
  T.Draw(25, 75, 100, 100, kGray);
  T.Chunk;
  T.Draw(75, 75, 100, 100, kGray);
  T.Update;
end;

const
  kThree = '50,25 100x100; 25,75 100x100; 75,75 100x100';

{ an effect without a reason is drawn at once }
procedure DecompositeEffect;
var
  T: TCase;
begin
  T := TCase.Create;
  DrawThree(T, T.Opacity(T.E0, 0.5));
  EXPECT_EQ('25,25 150x150', T.Layers);
  EXPECT_TRUE(T.Effect(0) = T.FTree.Root);
  T.Free;
end;

{ with a reason it is left to the layer }
procedure DirectlyCompositedEffect;
var
  T: TCase;
begin
  T := TCase.Create;
  DrawThree(T, T.Opacity(T.E0, 0.5, [kWillChangeOpacityReason]));
  EXPECT_EQ(kThree, T.Layers);
  EXPECT_TRUE(T.Effect(0) = T.FTree.Root);
  EXPECT_EQ('0.5', T.EffectOf(1));
  EXPECT_TRUE(T.Effect(1).Parent = T.FTree.Root);
  EXPECT_TRUE(T.Effect(2) = T.FTree.Root);
  T.Free;
end;

{ only the one in the middle has a reason, so the one outside is kept with it }
procedure DecompositeDeepEffect;
var
  T: TCase;
  Effect: TEffectNode;
begin
  T := TCase.Create;
  Effect := T.Opacity(T.E0, 0.1);
  Effect := T.Opacity(Effect, 0.2, [kWillChangeOpacityReason]);
  Effect := T.Opacity(Effect, 0.3);
  DrawThree(T, Effect);
  EXPECT_EQ(kThree, T.Layers);
  EXPECT_TRUE(T.Effect(0) = T.FTree.Root);
  { the one inside is drawn at once }
  EXPECT_EQ('0.2', T.EffectOf(1));
  EXPECT_EQ('0.1', TextOf(T.Effect(1).Parent));
  EXPECT_TRUE(T.Effect(1).Parent.Parent = T.FTree.Root);
  EXPECT_TRUE(T.Effect(2) = T.FTree.Root);
  T.Free;
end;

{ the effect has no reason, but something in it has, so it must be done for both layers together }
procedure IndirectlyCompositedEffect;
var
  T: TCase;
  Effect: TEffectNode;
begin
  T := TCase.Create;
  Effect := T.Opacity(T.E0, 0.5);
  T.Chunk;
  T.Draw(50, 25, 100, 100, kGray);
  T.Chunk(T.T0, T.C0, Effect);
  T.Draw(25, 75, 100, 100, kGray);
  T.Chunk(T.Transform(T.T0, Nothing, [k3DTransformReason]), T.C0, Effect);
  T.Draw(75, 75, 100, 100, kGray);
  T.Update;
  EXPECT_EQ(kThree, T.Layers);
  EXPECT_TRUE(T.Effect(0) = T.FTree.Root);
  { both are drawn first, and then made transparent as one }
  EXPECT_EQ('0.5 surface', T.EffectOf(1));
  EXPECT_TRUE(T.Effect(1).Parent = T.FTree.Root);
  EXPECT_TRUE(T.Effect(2) = T.Effect(1));
  T.Free;
end;

{ the last two lie above a layer, so they cannot go to the front ones }
procedure DecompositedEffectNotMergingDueToOverlap;
var
  T: TCase;
  Effect1, Effect2: TEffectNode;
begin
  T := TCase.Create;
  Effect1 := T.Opacity(T.E0, 0.1);
  Effect2 := T.Opacity(T.E0, 0.2);
  T.Chunk;
  T.Draw(0, 0, 40, 40, kGray);
  T.Chunk(T.T0, T.C0, Effect1);
  T.Draw(50, 0, 40, 40, kGray);
  T.Chunk(T.Transform(T.T0, Nothing, [k3DTransformReason]), T.C0, Effect1);
  T.Draw(100, 0, 40, 40, kGray);
  T.Chunk(T.T0, T.C0, Effect2);
  T.Draw(100, 50, 40, 40, kGray);
  T.Chunk(T.T0, T.C0, Effect2);
  T.Draw(50, 0, 40, 40, kGray);
  T.Update;
  EXPECT_EQ('0,0 40x40; 50,0 40x40; 100,0 40x40; 50,0 90x90', T.Layers);
  EXPECT_TRUE(T.Effect(0) = T.FTree.Root);
  EXPECT_EQ('0.1 surface', T.EffectOf(1));
  EXPECT_TRUE(T.Effect(2) = T.Effect(1));
  EXPECT_TRUE(T.Effect(3) = T.FTree.Root);
  T.Free;
end;

{ --- corners that are cut off }

function Rounded(T: TCase; Parent: TClipNode): TClipNode;
begin
  Result := T.Clip(Parent, T.T0, TFloatRoundedRect.Create(TRectF.Create(50, 50, 300, 200), TCornerRadii.Uniform(5,
    5)));
end;

{ with each layer, and not afterwards }
procedure CheckCorners(Effect: TLayerEffect);
begin
  EXPECT_TRUE(Effect.HasCorners);
  EXPECT_EQ('50,50 300x200', Format('%g,%g %gx%g', [Effect.Corners.Rect.Left, Effect.Corners.Rect.Top,
    Effect.Corners.Rect.Width, Effect.Corners.Rect.Height]));
  EXPECT_TRUE(Effect.Corners.Radii[kSkUpperLeft].X = 5);
  EXPECT_FALSE(Effect.HasSurface);
  EXPECT_TRUE(Effect.BlendMode = kSkBlendSrcOver);
end;

{ a single layer }
procedure SynthesizedClipSimple;
var
  T: TCase;
begin
  T := TCase.Create;
  T.Chunk(T.T0, Rounded(T, T.C0), T.E0);
  T.Draw(0, 0, 100, 100, kBlack);
  T.Update;
  EXPECT_EQ(1, T.Count);
  CheckCorners(T.Effect(0));
  EXPECT_TRUE(T.Effect(0).Parent = T.FTree.Root);
  T.Free;
end;

{ two layers with the same corners share the effect }
procedure SynthesizedClipContiguous;
var
  T: TCase;
  Clip: TClipNode;
begin
  T := TCase.Create;
  Clip := Rounded(T, T.C0);
  T.Chunk(T.T0, Clip, T.E0);
  T.Draw(0, 0, 100, 100, kBlack);
  T.Chunk(T.Transform(T.T0, Nothing, [kWillChangeTransformReason]), Clip, T.E0);
  T.Draw(0, 0, 100, 100, kBlack);
  T.Update;
  EXPECT_EQ(2, T.Count);
  CheckCorners(T.Effect(0));
  EXPECT_TRUE(T.Effect(1) = T.Effect(0));
  T.Free;
end;

{ another layer lies between them, so each has its own }
procedure SynthesizedClipDiscontiguous;
var
  T: TCase;
  Clip: TClipNode;
begin
  T := TCase.Create;
  Clip := Rounded(T, T.C0);
  T.Chunk(T.T0, Clip, T.E0);
  T.Draw(0, 0, 100, 100, kBlack);
  T.Chunk(T.Transform(T.T0, Nothing, [kWillChangeTransformReason]), T.C0, T.E0);
  T.Draw(0, 0, 100, 100, kBlack);
  T.Chunk(T.T0, Clip, T.E0);
  T.Draw(0, 0, 100, 100, kBlack);
  T.Update;
  EXPECT_EQ(3, T.Count);
  CheckCorners(T.Effect(0));
  EXPECT_TRUE(T.Effect(1) = T.FTree.Root);
  CheckCorners(T.Effect(2));
  EXPECT_FALSE(T.Effect(2) = T.Effect(0));
  EXPECT_TRUE(T.Effect(2).Parent = T.FTree.Root);
  T.Free;
end;

{ not at whole pixels, but still without holes }
procedure ContentsOpaqueNonIntegralOffset;
var
  T: TCase;
begin
  T := TCase.Create;
  T.Chunk(T.Translation(T.T0, 1.25, 2.75), T.C0, T.E0);
  T.Draw(100, 100, 200, 200, kBlack);
  T.Opaque(100, 100, 200, 200);
  T.Update;
  EXPECT_EQ('101.25,102.75 200x200', T.Layers);
  EXPECT_TRUE(T.FTree[0].IsOpaque);
  T.Free;
end;

{ the corners show what is behind, so it does not cover all }
procedure ContentsOpaqueUnitedWithRoundedClip;
var
  T: TCase;
begin
  T := TCase.Create;
  T.Chunk(T.T0, T.Clip(T.C0, T.T0, TFloatRoundedRect.Create(TRectF.Create(175, 175, 100, 100),
    TCornerRadii.Uniform(5, 5))), T.E0);
  T.Draw(100, 100, 210, 210, kBlack);
  T.Opaque(100, 100, 210, 210);
  T.Chunk;
  T.Draw(200, 200, 100, 100, kBlack);
  T.Opaque(200, 200, 100, 100);
  T.Update;
  EXPECT_EQ('175,175 125x125', T.Layers);
  EXPECT_FALSE(T.FTree[0].IsOpaque);
  T.Free;
end;

{ an effect that is not cut off itself, while its content is }
procedure DecompositeEffectWithNoOutputClip;
var
  T: TCase;
begin
  T := TCase.Create;
  T.Chunk;
  T.Draw(50, 50, 100, 100, kGray);
  T.Chunk(T.T0, T.Clip(T.C0, T.T0, 75, 75, 100, 100), T.Opacity(T.E0, T.T0, nil, 0.5));
  T.Draw(100, 100, 100, 100, kGray);
  T.Update;
  EXPECT_EQ('50,50 125x125', T.Layers);
  EXPECT_TRUE(T.Effect(0) = T.FTree.Root);
  T.Free;
end;

{ the same with a reason of its own }
procedure CompositedEffectWithNoOutputClip;
var
  T: TCase;
  Effect: TEffectNode;
begin
  T := TCase.Create;
  Effect := T.Opacity(T.E0, T.T0, nil, 0.5, [kWillChangeOpacityReason]);
  T.Chunk(T.T0, T.C0, Effect);
  T.Draw(50, 50, 100, 100, kGray);
  T.Chunk(T.T0, T.Clip(T.C0, T.T0, 75, 75, 100, 100), Effect);
  T.Draw(100, 100, 100, 100, kGray);
  T.Update;
  EXPECT_EQ('50,50 125x125', T.Layers);
  EXPECT_TRUE(T.FTree[0].Clip = T.C0);
  EXPECT_EQ('0.5', T.EffectOf(0));
  T.Free;
end;

{ --- pixels of its own }

procedure OpacityRenderSurfaces;
var
  T: TCase;
  E, A, B, C: TEffectNode;

  procedure Add(Transform: TTransformNode; Effect: TEffectNode);
  begin
    T.Chunk(Transform, T.C0, Effect);
    T.Draw(150, 150, 100, 100, kWhite);
  end;

const
  kReasons = [kWillChangeOpacityReason];
begin
  T := TCase.Create;
  { effects within effects, each with another number so that they can be told apart }
  E := T.Opacity(T.E0, 0.1);
  A := T.Opacity(E, 0.2);
  B := T.Opacity(E, 0.3, kReasons);
  C := T.Opacity(E, 0.4, kReasons);
  Add(T.T0, T.Opacity(A, 0.5, kReasons));
  Add(T.T0, T.Opacity(A, 0.6, kReasons));
  Add(T.T0, B);
  Add(T.Transform(T.T0, Turn, [k3DTransformReason]), B);
  Add(T.T0, C);
  Add(T.T0, T.Opacity(C, 0.7, kReasons));
  T.Update;
  EXPECT_EQ(6, T.Count);
  { those of one layer are done with that }
  EXPECT_EQ('0.5', T.EffectOf(0));
  EXPECT_EQ('0.6', T.EffectOf(1));
  EXPECT_EQ('0.7', T.EffectOf(5));
  EXPECT_TRUE(T.Effect(2) = T.Effect(3));
  EXPECT_EQ('0.3 surface', T.EffectOf(2));
  EXPECT_TRUE(T.Effect(0).Parent = T.Effect(1).Parent);
  { two layers are in it }
  EXPECT_EQ('0.2 surface', TextOf(T.Effect(0).Parent));
  EXPECT_EQ('0.4 surface', T.EffectOf(4));
  { all others are in it }
  EXPECT_EQ('0.1 surface', TextOf(T.Effect(4).Parent));
  T.Free;
end;

{ two layers, one within the other, with effects that do nothing around the second }
procedure AddTwo(T: TCase; Around: TEffectNode; IsFirstPlain: Boolean);
var
  Transform: TTransformNode;
  Effect: TEffectNode;
begin
  if IsFirstPlain then
    T.Chunk(T.T0, T.C0, Around)
  else
  begin
    Transform := T.Transform(T.T0, Nothing, [k3DTransformReason]);
    Effect := T.Opacity(Around, 1);
    T.Chunk(Transform, T.C0, Effect);
  end;
  T.Draw(0, 0, 100, 100, kBlack);
  if IsFirstPlain then
    T.Chunk(T.Transform(T.T0, Nothing, [k3DTransformReason]), T.C0, T.Opacity(Around, 1))
  else
    T.Chunk(T.Transform(Transform, Nothing, [k3DTransformReason]), T.C0, T.Opacity(Effect, 1));
  T.Draw(150, 150, 100, 100, kWhite);
  T.Update;
  EXPECT_EQ(2, T.Count);
  EXPECT_EQ('1.0', T.EffectOf(0));
  EXPECT_EQ('1.0', T.EffectOf(1));
end;

{ two layers in the outer effect, so it has to be done for both }
procedure OpacityIndirectlyAffectingTwoLayers;
var
  T: TCase;
begin
  T := TCase.Create;
  AddTwo(T, T.Opacity(T.E0, 0.5), False);
  EXPECT_EQ('0.5 surface', TextOf(T.Effect(0).Parent));
  T.Free;
end;

{ a reason alone, with nothing to do, needs no pixels of its own }
procedure WillChangeOpacityRenderSurfaceWithLayer;
var
  T: TCase;
begin
  T := TCase.Create;
  AddTwo(T, T.Opacity(T.E0, 1, [kWillChangeOpacityReason]), True);
  T.Free;
end;

{ the same when both layers lie deeper }
procedure WillChangeOpacityRenderSurfaceWithoutLayer;
var
  T: TCase;
begin
  T := TCase.Create;
  AddTwo(T, T.Opacity(T.E0, 1, [kWillChangeOpacityReason]), False);
  EXPECT_EQ('1.0', TextOf(T.Effect(0).Parent));
  T.Free;
end;

procedure RegisterTests;

  procedure Add(const Name: string; Proc: TTestProc);
  begin
    TEST('PaintArtifactCompositorTest', Name, Proc);
  end;

begin
  Add('EmptyPaintArtifact', EmptyPaintArtifact);
  Add('OneChunkWithAnOffset', OneChunkWithAnOffset);
  Add('OneTransform', OneTransform);
  Add('MergeSimpleChunks', MergeSimpleChunks);
  Add('MergeClip', MergeClip);
  Add('Merge2DTransform', Merge2DTransform);
  Add('Merge2DTransformDirectAncestor', Merge2DTransformDirectAncestor);
  Add('MergeTransformOrigin', MergeTransformOrigin);
  Add('MergeOpacity', MergeOpacity);
  Add('ClipPushedUp', ClipPushedUp);
  Add('EffectPushedUp', EffectPushedUp);
  Add('EffectAndClipPushedUp', EffectAndClipPushedUp);
  Add('ClipAndEffectNoTransform', ClipAndEffectNoTransform);
  Add('TwoClips', TwoClips);
  Add('TwoTransformsClipBetween', TwoTransformsClipBetween);
  Add('OverlapTransform', OverlapTransform);
  Add('NonCompositedSimpleExoticBlendMode', NonCompositedSimpleExoticBlendMode);
  Add('ForcedCompositedExoticBlendMode', ForcedCompositedExoticBlendMode);
  Add('CompositedExoticBlendModeOnTwo3DTransformLayers', CompositedExoticBlendModeOnTwo3DTransformLayers);
  Add('DecompositeExoticBlendModeWithoutBackdrop', DecompositeExoticBlendModeWithoutBackdrop);
  Add('DecompositeExoticBlendModeWithNonDrawingLayer', DecompositeExoticBlendModeWithNonDrawingLayer);
  Add('DecompositeClip', DecompositeClip);
  Add('DecompositeEffect', DecompositeEffect);
  Add('DirectlyCompositedEffect', DirectlyCompositedEffect);
  Add('DecompositeDeepEffect', DecompositeDeepEffect);
  Add('IndirectlyCompositedEffect', IndirectlyCompositedEffect);
  Add('DecompositedEffectNotMergingDueToOverlap', DecompositedEffectNotMergingDueToOverlap);
  Add('SynthesizedClipSimple', SynthesizedClipSimple);
  Add('SynthesizedClipContiguous', SynthesizedClipContiguous);
  Add('SynthesizedClipDiscontiguous', SynthesizedClipDiscontiguous);
  Add('ContentsOpaqueNonIntegralOffset', ContentsOpaqueNonIntegralOffset);
  Add('ContentsOpaqueUnitedWithRoundedClip', ContentsOpaqueUnitedWithRoundedClip);
  Add('DecompositeEffectWithNoOutputClip', DecompositeEffectWithNoOutputClip);
  Add('CompositedEffectWithNoOutputClip', CompositedEffectWithNoOutputClip);
  Add('OpacityRenderSurfaces', OpacityRenderSurfaces);
  Add('OpacityIndirectlyAffectingTwoLayers', OpacityIndirectlyAffectingTwoLayers);
  Add('WillChangeOpacityRenderSurfaceWithLayer', WillChangeOpacityRenderSurfaceWithLayer);
  Add('WillChangeOpacityRenderSurfaceWithoutLayer', WillChangeOpacityRenderSurfaceWithoutLayer);
end;

end.
