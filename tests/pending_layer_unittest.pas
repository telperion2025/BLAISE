{ pending_layer_unittest - after Chromium 150's
  third_party/blink/renderer/platform/graphics/compositing/pending_layer_test.cc. Copyright 2021 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  Not here: PendingLayerTextOpaquenessTest. Here letters are always smoothed in shades of grey, so nobody asks what
  is behind them. }
unit pending_layer_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, test_paint_artifact, blink.paint_artifact, blink.paint_property_nodes,
  blink.pending_layer, skia.color;

{ a piece that may still be joined with others before it becomes a layer }
type
  TPendingLayerTest = class
  private
    FTest: TTestPaintArtifact;
    FArtifact: TPaintArtifact;
    FLayer: TPendingLayer;
    function IsComposited(Node: TTransformNode): Boolean;
    { starts with the first chunk }
    procedure Build;
    function Merge(Chunk: LongInt): Boolean;
    function Bounds: string;
    function OpaqueRect: string;
    function Chunks: string;
    function HasState(Chunk: LongInt): Boolean;
    function HasRootState: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
  end;

constructor TPendingLayerTest.Create;
begin
  FTest := TTestPaintArtifact.Create;
end;

destructor TPendingLayerTest.Destroy;
begin
  FLayer.Free;
  FTest.Free;
  inherited;
end;

function TPendingLayerTest.IsComposited(Node: TTransformNode): Boolean;
begin
  { has it a reason to be a layer of its own? }
  Result := Node.Reasons <> [];
end;

procedure TPendingLayerTest.Build;
begin
  FArtifact := FTest.Build;
  FLayer := TPendingLayer.Create(FArtifact, 0, kPlainLayer);
end;

{ True if they fit together, and then they are one }
function TPendingLayerTest.Merge(Chunk: LongInt): Boolean;
var
  Guest: TPendingLayer;
begin
  Guest := TPendingLayer.Create(FArtifact, Chunk, kPlainLayer);
  Result := FLayer.Merge(Guest, IsComposited);
  Guest.Free;
end;

function TPendingLayerTest.Bounds: string;
begin
  Result := ToText(FLayer.Bounds);
end;

function TPendingLayerTest.OpaqueRect: string;
begin
  Result := ToText(FLayer.OpaqueRect);
end;

{ the numbers of all pieces in it, without anything between them }
function TPendingLayerTest.Chunks: string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to High(FLayer.Chunks) do
    Result := Result + IntToStr(FLayer.Chunks[I]);
end;

function TPendingLayerTest.HasState(Chunk: LongInt): Boolean;
begin
  Result := FLayer.State = FArtifact.Chunks[Chunk]^.State;
end;

function TPendingLayerTest.HasRootState: Boolean;
begin
  Result := FLayer.State = FArtifact.Trees.Root;
end;

{ what covers everything grows only if the whole layer stays covered }
procedure MergeTest;
var
  T: TPendingLayerTest;
begin
  T := TPendingLayerTest.Create;
  T.FTest.Chunk;
  T.FTest.Bounds(0, 0, 30, 40);
  T.FTest.Opaque(0, 0, 30, 40);
  T.FTest.Chunk;
  T.FTest.Bounds(10, 20, 30, 40);
  T.FTest.Opaque(10, 20, 30, 40);
  T.FTest.Chunk;
  T.FTest.Bounds(-5, -25, 20, 20);
  T.FTest.Opaque(-5, -25, 20, 20);
  T.Build;
  EXPECT_EQ('0,0 30x40', T.Bounds);
  EXPECT_EQ('0', T.Chunks);
  EXPECT_EQ('0,0 30x40', T.OpaqueRect);

  EXPECT_TRUE(T.Merge(1));
  { not the same as those of a chunk }
  EXPECT_EQ('0,0 40x60', T.Bounds);
  EXPECT_EQ('01', T.Chunks);
  EXPECT_EQ('0,0 30x40', T.OpaqueRect);

  EXPECT_TRUE(T.Merge(2));
  EXPECT_EQ('-5,-25 45x85', T.Bounds);
  EXPECT_EQ('012', T.Chunks);
  EXPECT_EQ('0,0 30x40', T.OpaqueRect);
  T.Free;
end;

{ the second piece is moved, and the place of both is told in the space around them }
procedure MergeWithGuestTransform;
var
  T: TPendingLayerTest;
begin
  T := TPendingLayerTest.Create;
  T.FTest.Chunk;
  T.FTest.Bounds(0, 0, 30, 40);
  T.FTest.Chunk(T.FTest.Translation(T.FTest.T0, 20, 25), T.FTest.C0, T.FTest.E0);
  T.FTest.Bounds(0, 0, 50, 60);
  T.Build;
  EXPECT_TRUE(T.Merge(1));
  EXPECT_EQ('0,0 70x85', T.Bounds);
  EXPECT_TRUE(T.HasRootState);
  T.Free;
end;

{ the first piece is moved }
procedure MergeWithHomeTransform;
var
  T: TPendingLayerTest;
begin
  T := TPendingLayerTest.Create;
  T.FTest.Chunk(T.FTest.Translation(T.FTest.T0, 20, 25), T.FTest.C0, T.FTest.E0);
  T.FTest.Bounds(0, 0, 30, 40);
  T.FTest.Chunk;
  T.FTest.Bounds(0, 0, 50, 60);
  T.Build;
  EXPECT_TRUE(T.Merge(1));
  EXPECT_EQ('0,0 50x65', T.Bounds);
  EXPECT_TRUE(T.HasRootState);
  T.Free;
end;

{ both are moved, each to another side }
procedure MergeWithBothTransforms;
var
  T: TPendingLayerTest;
begin
  T := TPendingLayerTest.Create;
  T.FTest.Chunk(T.FTest.Translation(T.FTest.T0, 20, 25), T.FTest.C0, T.FTest.E0);
  T.FTest.Bounds(0, 0, 30, 40);
  T.FTest.Chunk(T.FTest.Translation(T.FTest.T0, -20, -25), T.FTest.C0, T.FTest.E0);
  T.FTest.Bounds(0, 0, 50, 60);
  T.Build;
  EXPECT_TRUE(T.Merge(1));
  EXPECT_EQ('-20,-25 70x90', T.Bounds);
  EXPECT_TRUE(T.HasRootState);
  T.Free;
end;

{ far from each other, but so small that the empty pixels cost nothing }
procedure MergeSparseTinyLayers;
var
  T: TPendingLayerTest;
begin
  T := TPendingLayerTest.Create;
  T.FTest.Chunk;
  T.FTest.Bounds(0, 0, 3, 4);
  T.FTest.Opaque(0, 0, 3, 4);
  T.FTest.Chunk;
  T.FTest.Bounds(20, 20, 3, 4);
  T.FTest.Opaque(20, 20, 3, 4);
  T.Build;
  EXPECT_TRUE(T.Merge(1));
  EXPECT_EQ('0,0 23x24', T.Bounds);
  EXPECT_EQ('01', T.Chunks);
  T.Free;
end;

{ most of the layer would be empty }
procedure DontMergeSparse;
var
  T: TPendingLayerTest;
begin
  T := TPendingLayerTest.Create;
  T.FTest.Chunk;
  T.FTest.Bounds(0, 0, 30, 40);
  T.FTest.Opaque(0, 0, 30, 40);
  T.FTest.Chunk;
  T.FTest.Bounds(200, 200, 30, 40);
  T.FTest.Opaque(200, 200, 30, 40);
  T.Build;
  EXPECT_FALSE(T.Merge(1));
  EXPECT_EQ('0,0 30x40', T.Bounds);
  EXPECT_TRUE(T.HasState(0));
  EXPECT_EQ('0', T.Chunks);
  T.Free;
end;

{ far from each other, whatever effect is around them }
procedure CheckSparse(HasEffect: Boolean; Reasons: TCompositingReasons);
var
  T: TPendingLayerTest;
  Effect: TEffectNode;
begin
  T := TPendingLayerTest.Create;
  Effect := T.FTest.E0;
  if HasEffect then
    Effect := T.FTest.Opacity(Effect, 1, Reasons);
  T.FTest.Chunk(T.FTest.Translation(T.FTest.T0, 20, 25), T.FTest.C0, Effect);
  T.FTest.Bounds(0, 0, 30, 40);
  T.FTest.Chunk(T.FTest.Translation(T.FTest.T0, 1000, 1000), T.FTest.C0, Effect);
  T.FTest.Bounds(0, 0, 50, 60);
  T.Build;
  EXPECT_FALSE(T.Merge(1));
  EXPECT_EQ('0,0 30x40', T.Bounds);
  EXPECT_TRUE(T.HasState(0));
  EXPECT_EQ('0', T.Chunks);
  T.Free;
end;

procedure PendingLayerDontMergeSparseWithTransforms;
begin
  CheckSparse(False, []);
end;

procedure DontMergeSparseInCompositedEffect;
begin
  CheckSparse(True, [kWillChangeOpacityReason]);
end;

procedure MergeSparseInNonCompositedEffect;
begin
  CheckSparse(True, []);
end;

{ which part has no holes, and grows with each piece }
procedure KnownOpaque;
var
  T: TPendingLayerTest;
begin
  T := TPendingLayerTest.Create;
  T.FTest.Chunk;
  T.FTest.Bounds(0, 0, 30, 40);
  T.FTest.Chunk;
  T.FTest.Bounds(0, 0, 25, 35);
  T.FTest.Opaque(0, 0, 25, 35);
  T.FTest.Chunk;
  T.FTest.Bounds(0, 0, 50, 60);
  T.FTest.Opaque(0, 0, 50, 60);
  T.Build;
  { the first one says nothing about it }
  EXPECT_TRUE(T.FLayer.OpaqueRect.IsEmpty);

  EXPECT_TRUE(T.Merge(1));
  { it does not cover all of the layer }
  EXPECT_EQ('0,0 30x40', T.Bounds);
  EXPECT_EQ('0,0 25x35', T.OpaqueRect);

  EXPECT_TRUE(T.Merge(2));
  { but this one does }
  EXPECT_EQ('0,0 50x60', T.Bounds);
  EXPECT_EQ('0,0 50x60', T.OpaqueRect);
  T.Free;
end;

{ a layer with a single color needs no pixels at all }
procedure SolidColor;
var
  T: TPendingLayerTest;
  Layer: TPendingLayer;
begin
  T := TPendingLayerTest.Create;
  T.FTest.Chunk;
  T.FTest.Draw(100, 100, 250, 250, kBlack);
  T.FTest.Chunk;
  T.FTest.Draw(100, 100, 150, 150, kWhite);
  T.FTest.Chunk;
  T.FTest.Draw(0, 0, 100, 100, kBlack);
  T.FTest.Draw(100, 100, 150, 150, kWhite);
  T.Build;
  EXPECT_TRUE(T.FLayer.IsSolidColor);
  EXPECT_TRUE(T.FLayer.BackgroundColor.ToSkColor = kBlack);
  Layer := TPendingLayer.Create(T.FArtifact, 1, kPlainLayer);
  EXPECT_TRUE(Layer.IsSolidColor);
  EXPECT_TRUE(Layer.BackgroundColor.ToSkColor = kWhite);
  Layer.Free;
  { two colors }
  Layer := TPendingLayer.Create(T.FArtifact, 2, kPlainLayer);
  EXPECT_FALSE(Layer.IsSolidColor);
  Layer.Free;
  { joined there are two colors again }
  EXPECT_TRUE(T.Merge(1));
  EXPECT_FALSE(T.FLayer.IsSolidColor);
  T.Free;
end;

procedure RegisterTests;
begin
  TEST('PendingLayerTest', 'Merge', MergeTest);
  TEST('PendingLayerTest', 'MergeWithGuestTransform', MergeWithGuestTransform);
  TEST('PendingLayerTest', 'MergeWithHomeTransform', MergeWithHomeTransform);
  TEST('PendingLayerTest', 'MergeWithBothTransforms', MergeWithBothTransforms);
  TEST('PendingLayerTest', 'MergeSparseTinyLayers', MergeSparseTinyLayers);
  TEST('PendingLayerTest', 'DontMergeSparse', DontMergeSparse);
  TEST('PendingLayerTest', 'PendingLayerDontMergeSparseWithTransforms', PendingLayerDontMergeSparseWithTransforms);
  TEST('PendingLayerTest', 'DontMergeSparseInCompositedEffect', DontMergeSparseInCompositedEffect);
  TEST('PendingLayerTest', 'MergeSparseInNonCompositedEffect', MergeSparseInNonCompositedEffect);
  TEST('PendingLayerTest', 'KnownOpaque', KnownOpaque);
  TEST('PendingLayerTest', 'SolidColor', SolidColor);
end;

end.
