{ test_paint_artifact - puts together something to be drawn, piece by piece, for tests of the layers. After Chromium
  150's third_party/blink/renderer/platform/testing/{test_paint_artifact,paint_property_test_helpers}.*. Copyright
  2016 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit test_paint_artifact;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, gfx.transform, skia.blend_mode, blink.float_rounded_rect, blink.paint_artifact,
  blink.paint_property_nodes;

const
  { TSkColor }
  kBlack = $FF000000;
  kWhite = $FFFFFFFF;
  kGray = $FF808080;

type
  TTestPaintArtifact = class
  private
    { what is to be drawn, in pieces }
    FArtifact: TPaintArtifact;
    { for each piece the part that nothing shines through }
    FOpaque: array of TRect;
  public
    constructor Create;
    destructor Destroy; override;
    { the state of what is outside of everything }
    function T0: TTransformNode;
    function C0: TClipNode;
    function E0: TEffectNode;
    function Transform(Parent: TTransformNode; const M: TTransform; Reasons: TCompositingReasons = []; OriginX: Single = 0;
      OriginY: Single = 0): TTransformNode;
    function Translation(Parent: TTransformNode; X, Y: Single; Reasons: TCompositingReasons = []): TTransformNode;
    function Clip(Parent: TClipNode; Space: TTransformNode; const R: TFloatRoundedRect): TClipNode; overload;
    function Clip(Parent: TClipNode; Space: TTransformNode; X, Y, Width, Height: Single): TClipNode; overload;
    function Opacity(Parent: TEffectNode; Value: Single; Reasons: TCompositingReasons = []): TEffectNode; overload;
    { OutputClip may be nil }
    function Opacity(Parent: TEffectNode; Space: TTransformNode; OutputClip: TClipNode; Value: Single;
      Reasons: TCompositingReasons = []): TEffectNode; overload;
    function Blend(Parent: TEffectNode; OutputClip: TClipNode; Mode: TSkBlendMode; Reasons: TCompositingReasons = []):
      TEffectNode;
    { the next ones are for the last chunk }
    procedure Chunk; overload;
    procedure Chunk(ATransform: TTransformNode; AClip: TClipNode; AEffect: TEffectNode); overload;
    { nothing is drawn, but it can be clicked on }
    procedure Bounds(X, Y, Width, Height: LongInt);
    procedure Draw(X, Y, Width, Height: LongInt; Color: LongWord);
    procedure Opaque(X, Y, Width, Height: LongInt);
    { all is there }
    function Build: TPaintArtifact;
  end;

function RotationMatrix(Degrees: Double): TTransform;
function ToText(const R: TRectF): string;

implementation

uses
  SysUtils, cc.paint_op_buffer, skia.color, skia.rect;

function RotationMatrix(Degrees: Double): TTransform;
begin
  Result := TTransform.Translation(0, 0);
  Result.RotateAboutZAxis(Degrees);
end;

function ToText(const R: TRectF): string;
begin
  Result := Format('%g,%g %gx%g', [R.X, R.Y, R.Width, R.Height]);
end;

constructor TTestPaintArtifact.Create;
begin
  FArtifact := TPaintArtifact.Create;
end;

destructor TTestPaintArtifact.Destroy;
begin
  FArtifact.Free;
  inherited;
end;

{ the root of each of the three trees }
function TTestPaintArtifact.T0: TTransformNode;
begin
  Result := FArtifact.Trees.Root.Transform;
end;

function TTestPaintArtifact.C0: TClipNode;
begin
  Result := FArtifact.Trees.Root.Clip;
end;

function TTestPaintArtifact.E0: TEffectNode;
begin
  Result := FArtifact.Trees.Root.Effect;
end;

{ moves or turns what is below it; a reason can give it a layer of its own }
function TTestPaintArtifact.Transform(Parent: TTransformNode; const M: TTransform; Reasons: TCompositingReasons;
  OriginX, OriginY: Single): TTransformNode;
begin
  Result := FArtifact.Trees.Own(TTransformNode.Create(Parent, M, OriginX, OriginY, 0, True, nil, kBackfaceInherited,
    Reasons));
end;

function TTestPaintArtifact.Translation(Parent: TTransformNode; X, Y: Single; Reasons: TCompositingReasons):
  TTransformNode;
begin
  Result := Transform(Parent, TTransform.Translation(X, Y), Reasons);
end;

{ cuts off what is below it }
function TTestPaintArtifact.Clip(Parent: TClipNode; Space: TTransformNode; const R: TFloatRoundedRect): TClipNode;
begin
  Result := FArtifact.Trees.Own(TClipNode.Create(Parent, Space, R.Rect, R));
end;

function TTestPaintArtifact.Clip(Parent: TClipNode; Space: TTransformNode; X, Y, Width, Height: Single): TClipNode;
begin
  Result := Clip(Parent, Space, TFloatRoundedRect.Create(TRectF.Create(X, Y, Width, Height)));
end;

{ makes all below it together transparent }
function TTestPaintArtifact.Opacity(Parent: TEffectNode; Value: Single; Reasons: TCompositingReasons): TEffectNode;
begin
  Result := Opacity(Parent, T0, C0, Value, Reasons);
end;

function TTestPaintArtifact.Opacity(Parent: TEffectNode; Space: TTransformNode; OutputClip: TClipNode; Value: Single;
  Reasons: TCompositingReasons): TEffectNode;
begin
  Result := FArtifact.Trees.Own(TEffectNode.Create(Parent, Space, OutputClip, Value));
  Result.Reasons := Reasons;
end;

{ mixes all below it in another way with what is behind }
function TTestPaintArtifact.Blend(Parent: TEffectNode; OutputClip: TClipNode; Mode: TSkBlendMode;
  Reasons: TCompositingReasons): TEffectNode;
begin
  Result := FArtifact.Trees.Own(TEffectNode.Create(Parent, T0, OutputClip, 1, Mode));
  Result.Reasons := Reasons;
end;

{ not moved, not cut off, not transparent }
procedure TTestPaintArtifact.Chunk;
begin
  Chunk(T0, C0, E0);
end;

procedure TTestPaintArtifact.Chunk(ATransform: TTransformNode; AClip: TClipNode; AEffect: TEffectNode);
begin
  { a new piece, also if it is in the same place as the last one }
  FArtifact.State := TPropertyState.Create(ATransform, AClip, AEffect);
  FArtifact.ForceNewChunk;
  SetLength(FOpaque, Length(FOpaque) + 1);
end;

procedure TTestPaintArtifact.Bounds(X, Y, Width, Height: LongInt);
begin
  FArtifact.RecordHitTest(TRect.Create(X, Y, Width, Height), False);
end;

procedure TTestPaintArtifact.Draw(X, Y, Width, Height: LongInt; Color: LongWord);
begin
  FArtifact.BeginItem.DrawRect(TSkRect.MakeXYWH(X, Y, Width, Height),
    TPaintFlags.Make(TSkColor4f.FromSkColor(Color)));
  FArtifact.EndItem(TRect.Create(X, Y, Width, Height));
end;

procedure TTestPaintArtifact.Opaque(X, Y, Width, Height: LongInt);
begin
  FOpaque[High(FOpaque)] := TRect.Create(X, Y, Width, Height);
end;

{ what nothing shines through is told at the end, as drawing would say something else }
function TTestPaintArtifact.Build: TPaintArtifact;
var
  I: LongInt;
begin
  FArtifact.Finish;
  for I := 0 to High(FOpaque) do
    FArtifact.Chunks[I]^.OpaqueRect := FOpaque[I];
  Result := FArtifact;
end;

end.
