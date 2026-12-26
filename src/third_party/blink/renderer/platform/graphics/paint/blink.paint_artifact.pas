{ blink.paint_artifact - all that is drawn on a page, in order, each with its place in the three trees of
  blink.paint_property_nodes; and how it becomes one list of steps for Skia. After Chromium 150's
  third_party/blink/renderer/platform/graphics/paint/paint_chunker.cc, paint_controller.cc and drawing_display_item.h,
  and platform/graphics/compositing/paint_chunks_to_cc_layer.cc and chunk_to_layer_mapper.cc. The tiles are after
  cc/tiles/picture_layer_tiling.cc and cc/raster/raster_source.cc. Copyright 2014-2024 The Chromium Authors. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - The whole page is one layer. Nothing is kept for the next time.
  - What scrolls within a page is drawn into the same list. }
unit blink.paint_artifact;

{$mode delphi}{$H+}{$excessprecision off}

interface

uses
  gfx.geometry, gfx.transform, skia.pixmap, cc.paint_op_buffer, blink.paint_property_nodes;

type
  { how much further than its rectangle something may reach because of smooth edges }
  TRasterEffectOutset = (kNoRasterOutset, kHalfPixelOutset, kWholePixelOutset);

  TPaintArtifact = class
  private type
    TItem = record
      Rec: IPaintRecord;
      VisualRect: TRect;
    end;
    { items with the same state }
    TChunk = record
      State: TPropertyState;
      First, Count: LongInt;
      DrawableBounds: TRect;
      Outset: TRasterEffectOutset;
    end;
    PChunk = ^TChunk;
  private
    FTrees: TPropertyTrees;
    FOwnsTrees: Boolean;
    FItems: array of TItem;
    FItemCount: LongInt;
    FChunks: array of TChunk;
    FChunkCount: LongInt;
    FState: TPropertyState;
    FStartsChunk: Boolean;
    FRecorder: TPaintRecorder;
    FIsDrawing: Boolean;
  public
    constructor Create;
    { for a part of a picture that is drawn as a whole: with the trees of the page }
    constructor CreateWithin(ATrees: TPropertyTrees);
    destructor Destroy; override;
    { draws one item: with what this gives, and then EndItem }
    function BeginItem: TPaintRecorder;
    { VisualRect: nothing is drawn outside of it }
    procedure EndItem(const VisualRect: TRect; Outset: TRasterEffectOutset = kNoRasterOutset);
    { what follows does not go with what was before, even if the state is the same }
    procedure ForceNewChunk;
    { its effects are done even if nothing is drawn with this state }
    procedure EnsureChunk;
    { for a layer with the state LayerState }
    function ToDisplayList(const LayerState: TPropertyState): TDisplayItemList;
    property Trees: TPropertyTrees read FTrees;
    { of what is drawn next }
    property State: TPropertyState read FState write FState;
    property ItemCount: LongInt read FItemCount;
  end;

{ draws the list as Chromium does, in tiles: how colours are dithered depends on them }
procedure RasterInTiles(List: TDisplayItemList; const Pixmap: TSkPixmap);

implementation

uses
  skia.blend_mode, skia.canvas, skia.color, skia.path, skia.rect, blink.float_rounded_rect;

type
  TEntryKind = (kClipEntry, kClipOmittedEntry, kEffectEntry);

  TStateEntry = record
    Kind: TEntryKind;
    State: TPropertyState;
    PreviousTransform: TTransformNode;
  end;

  TEffectBounds = record
    Layer: TPaintOp;
    Transform: TTransformNode;
    Bounds: TRectF;
  end;

  { walks from the state of one chunk to that of the next, with as few steps as can be }
  TConversion = class
  private
    FList: TDisplayItemList;
    FLayerState, FChunkState: TPropertyState;
    FCurrent: TPropertyState;
    { not nil: FCurrent.Transform was gone to from here with a step of its own }
    FPreviousTransform: TTransformNode;
    FStack: array of TStateEntry;
    FEffectBounds: array of TEffectBounds;
    { from the chunk to the layer }
    FTransform: TTransform;
    FClipRect: TClipBounds;
    FHasMovingFilter: Boolean;
    FOutset: TRasterEffectOutset;
    procedure SwitchToChunk(const State: TPropertyState; Outset: TRasterEffectOutset);
    function MapVisualRect(const R: TRect): TRect;
    procedure ApplyTransform(Target: TTransformNode; IfZeroToo: Boolean);
    procedure AppendRestore;
    procedure PushState(Kind: TEntryKind);
    procedure PopState;
    procedure SwitchToTransform(Target: TTransformNode);
    procedure EndTransform;
    procedure SwitchToClip(Target: TClipNode);
    procedure StartClip(const Combined: TFloatRoundedRect; Lowest: TClipNode);
    procedure EndClip;
    procedure EndClips;
    procedure SwitchToEffect(Target: TEffectNode);
    procedure StartEffect(Effect: TEffectNode);
    procedure EndEffect;
    procedure UpdateEffectBounds(const Bounds: TRectF; Transform: TTransformNode);
    function TopIsClip: Boolean;
  public
    constructor Create(AList: TDisplayItemList; const ALayerState: TPropertyState);
    procedure Finish;
  end;

{ --- what is drawn --- }

constructor TPaintArtifact.Create;
begin
  CreateWithin(TPropertyTrees.Create);
  FOwnsTrees := True;
end;

constructor TPaintArtifact.CreateWithin(ATrees: TPropertyTrees);
begin
  inherited Create;
  FTrees := ATrees;
  FState := FTrees.Root;
  FRecorder := TPaintRecorder.Create;
end;

destructor TPaintArtifact.Destroy;
begin
  FRecorder.Free;
  if FOwnsTrees then
    FTrees.Free;
  inherited;
end;

function TPaintArtifact.BeginItem: TPaintRecorder;
begin
  Assert(not FIsDrawing);
  FIsDrawing := True;
  Result := FRecorder;
end;

procedure TPaintArtifact.EndItem(const VisualRect: TRect; Outset: TRasterEffectOutset);
var
  Chunk: PChunk;
begin
  FIsDrawing := False;
  if FItemCount = Length(FItems) then
    SetLength(FItems, FItemCount * 2 + 16);
  FItems[FItemCount].Rec := FRecorder.Finish;
  FItems[FItemCount].VisualRect := VisualRect;
  EnsureChunk;
  Chunk := @FChunks[FChunkCount - 1];
  Inc(Chunk.Count);
  if FItems[FItemCount].Rec.Buffer.Count > 0 then
    Chunk.DrawableBounds.Union(VisualRect);
  if Outset > Chunk.Outset then
    Chunk.Outset := Outset;
  Inc(FItemCount);
end;

procedure TPaintArtifact.EnsureChunk;
begin
  if not FStartsChunk and (FChunkCount > 0) and (FChunks[FChunkCount - 1].State = FState) then
    Exit;
  if FChunkCount = Length(FChunks) then
    SetLength(FChunks, FChunkCount * 2 + 16);
  FChunks[FChunkCount] := Default(TChunk);
  FChunks[FChunkCount].State := FState;
  FChunks[FChunkCount].First := FItemCount;
  Inc(FChunkCount);
  FStartsChunk := False;
end;

procedure TPaintArtifact.ForceNewChunk;
begin
  FStartsChunk := True;
end;

function TPaintArtifact.ToDisplayList(const LayerState: TPropertyState): TDisplayItemList;
var
  C: TConversion;
  I, J: LongInt;
  IsRootEffect: Boolean;
begin
  Result := TDisplayItemList.Create;
  C := TConversion.Create(Result, LayerState);
  try
    for I := 0 to FChunkCount - 1 do
    begin
      IsRootEffect := FChunks[I].State.Effect = FTrees.Root.Effect;
      if (FChunks[I].Count = 1) and IsRootEffect and (C.FCurrent.Effect = FChunks[I].State.Effect) and
        (FItems[FChunks[I].First].Rec.Buffer.Count = 0) then
        Continue;
      C.SwitchToChunk(FChunks[I].State, FChunks[I].Outset);
      C.SwitchToEffect(FChunks[I].State.Effect);
      C.SwitchToClip(FChunks[I].State.Clip);
      C.SwitchToTransform(FChunks[I].State.Transform);
      for J := FChunks[I].First to FChunks[I].First + FChunks[I].Count - 1 do
      begin
        { but a mask with nothing in it leaves nothing }
        if (FItems[J].Rec.Buffer.Count = 0) and IsRootEffect then
          Continue;
        if FItems[J].Rec.Buffer.Count > 0 then
          Result.Push(MakeDrawRecordOp(FItems[J].Rec));
        Result.EndPaintOfUnpaired(C.MapVisualRect(FItems[J].VisualRect));
      end;
      C.UpdateEffectBounds(TRectF.Create(FChunks[I].DrawableBounds), FChunks[I].State.Transform);
    end;
    C.Finish;
  finally
    C.Free;
  end;
end;

{ --- from one state to the next --- }

constructor TConversion.Create(AList: TDisplayItemList; const ALayerState: TPropertyState);
begin
  inherited Create;
  FList := AList;
  FLayerState := ALayerState;
  FChunkState := ALayerState;
  FCurrent := ALayerState;
  FClipRect := TClipBounds.Infinite;
end;

procedure TConversion.Finish;
begin
  while FStack <> nil do
    if FStack[High(FStack)].Kind = kEffectEntry then
      EndEffect
    else
      EndClip;
  EndTransform;
end;

procedure TConversion.SwitchToChunk(const State: TPropertyState; Outset: TRasterEffectOutset);
begin
  FOutset := Outset;
  if State = FChunkState then
    Exit;
  if State.Transform <> FChunkState.Transform then
    if not SourceToDestinationProjection(State.Transform, FLayerState.Transform, FTransform) then
      FTransform := TTransform.Scaling(0, 0);
  FHasMovingFilter := State.Clip.NearestMovingFilterClip <> FLayerState.Clip.NearestMovingFilterClip;
  if FHasMovingFilter then
    FClipRect := TClipBounds.Infinite
  else
    FClipRect := LocalToAncestorClipRect(State.Clip, FLayerState.Clip, FLayerState.Transform);
  FChunkState := State;
end;

function TConversion.MapVisualRect(const R: TRect): TRect;
var
  Mapped: TRectF;
begin
  Result := TRect.Create(0, 0, 0, 0);
  if R.IsEmpty then
    Exit;
  if FHasMovingFilter then
    Mapped := LocalToAncestorVisualRect(FChunkState, FLayerState, TRectF.Create(R))
  else
  begin
    Mapped := FTransform.MapRect(TRectF.Create(R));
    if not Mapped.IsEmpty and not FClipRect.IsInfinite then
      Mapped.Intersect(FClipRect.Rect);
  end;
  if Mapped.IsEmpty then
    Exit;
  case FOutset of
    kHalfPixelOutset: Mapped.Outset(0.5);
    kWholePixelOutset: Mapped.Outset(1);
  end;
  Result := ToEnclosingRect(Mapped);
end;

procedure TConversion.ApplyTransform(Target: TTransformNode; IfZeroToo: Boolean);
var
  Projection: TTransform;
  T: TVector2dF;
begin
  if Target = FCurrent.Transform then
    Exit;
  if not SourceToDestinationProjection(Target, FCurrent.Transform, Projection) then
    FList.Push(MakeClipRectOp(TSkRect.MakeLTRB(0, 0, 0, 0), False))
  else if Projection.IsIdentityOr2dTranslation then
  begin
    T := Projection.To2dTranslation;
    if IfZeroToo or not T.IsZero then
      FList.Push(MakeTranslateOp(T.X, T.Y));
  end
  else
    FList.Push(MakeConcatOp(Projection.ToSkM44));
end;

procedure TConversion.AppendRestore;
begin
  FList.Push(MakeRestoreOp);
  FList.EndPaintOfPairedEnd;
end;

procedure TConversion.PushState(Kind: TEntryKind);
var
  E: TStateEntry;
begin
  E.Kind := Kind;
  E.State := FCurrent;
  E.PreviousTransform := FPreviousTransform;
  Insert(E, FStack, Length(FStack));
  FPreviousTransform := nil;
end;

procedure TConversion.PopState;
var
  E: TStateEntry;
begin
  E := FStack[High(FStack)];
  if E.Kind <> kClipOmittedEntry then
    AppendRestore;
  FCurrent := E.State;
  FPreviousTransform := E.PreviousTransform;
  SetLength(FStack, Length(FStack) - 1);
end;

function TConversion.TopIsClip: Boolean;
begin
  Result := (FStack <> nil) and (FStack[High(FStack)].Kind <> kEffectEntry);
end;

procedure TConversion.EndTransform;
begin
  if FPreviousTransform = nil then
    Exit;
  AppendRestore;
  FCurrent.Transform := FPreviousTransform;
  FPreviousTransform := nil;
end;

procedure TConversion.SwitchToTransform(Target: TTransformNode);
var
  Projection: TTransform;
begin
  if Target = FCurrent.Transform then
    Exit;
  EndTransform;
  if Target = FCurrent.Transform then
    Exit;
  if SourceToDestinationProjection(Target, FCurrent.Transform, Projection) and Projection.IsIdentity then
    Exit;
  FList.Push(MakeSaveOp);
  ApplyTransform(Target, True);
  FList.EndPaintOfPairedBegin;
  FPreviousTransform := FCurrent.Transform;
  FCurrent.Transform := Target;
end;

{ can the clip be done together with those around it, which are Combined? }
function CombineClip(Clip: TClipNode; var Combined: TFloatRoundedRect): Boolean;
var
  Parent: TClipNode;
begin
  if Clip.MovingFilter <> nil then
    Exit(True);
  Parent := Clip.Parent;
  if Parent.HasPath then
    Exit(False);
  if (Clip.Space <> Parent.Space) and ((Clip.Space.Parent <> Parent.Space) or not Clip.Space.IsIdentity) then
    Exit(False);
  if Combined.IsRounded then
    Exit(not Clip.PaintRect.IsRounded and Clip.PaintRect.Rect.Contains(Combined.Rect));
  if Clip.PaintRect.IsRounded then
  begin
    Result := Combined.Rect.Contains(Clip.PaintRect.Rect);
    if Result then
      Combined := Clip.PaintRect;
    Exit;
  end;
  Combined := TFloatRoundedRect.Create(IntersectRects(Combined.Rect, Clip.PaintRect.Rect));
  Result := True;
end;

procedure TConversion.SwitchToClip(Target: TClipNode);
var
  Common, Clip, Lowest: TClipNode;
  Pending: array of TClipNode;
  Combined: TFloatRoundedRect;
  I: LongInt;
begin
  if Target = FCurrent.Clip then
    Exit;
  Common := CommonAncestor(Target, FCurrent.Clip);
  Clip := FCurrent.Clip;
  while (Clip <> Common) and TopIsClip do
  begin
    Clip := Clip.Parent;
    { some of them were done together }
    if Clip = Common then
    begin
      Common := FStack[High(FStack)].State.Clip;
      Clip := Common;
    end;
    if Clip = FStack[High(FStack)].State.Clip then
      EndClip;
  end;
  if Target = FCurrent.Clip then
    Exit;
  Pending := nil;
  Clip := Target;
  while (Clip <> FCurrent.Clip) and (Clip <> nil) do
  begin
    Insert(Clip, Pending, Length(Pending));
    Clip := Clip.Parent;
  end;
  Lowest := Pending[High(Pending)];
  Combined := Lowest.PaintRect;
  for I := High(Pending) - 1 downto 0 do
  begin
    if not CombineClip(Pending[I], Combined) then
    begin
      StartClip(Combined, Lowest);
      Combined := Pending[I].PaintRect;
    end;
    Lowest := Pending[I];
  end;
  StartClip(Combined, Lowest);
end;

procedure TConversion.StartClip(const Combined: TFloatRoundedRect; Lowest: TClipNode);
begin
  if Combined.IsInfinite then
    PushState(kClipOmittedEntry)
  else
  begin
    if Lowest.Space <> FCurrent.Transform then
      EndTransform;
    FList.Push(MakeSaveOp);
    ApplyTransform(Lowest.Space, False);
    if Combined.IsRounded then
      FList.Push(MakeClipRRectOp(Combined.ToSkRRect, True))
    else
      FList.Push(MakeClipRectOp(ToSkRect(Combined.Rect), True));
    if Lowest.HasPath then
      FList.Push(MakeClipPathOp(Lowest.Path, True));
    FList.EndPaintOfPairedBegin;
    PushState(kClipEntry);
    FCurrent.Transform := Lowest.Space;
  end;
  FCurrent.Clip := Lowest;
end;

procedure TConversion.EndClip;
begin
  EndTransform;
  PopState;
end;

procedure TConversion.EndClips;
begin
  while TopIsClip do
    EndClip;
end;

procedure TConversion.SwitchToEffect(Target: TEffectNode);
var
  Common, E: TEffectNode;
  Pending: array of TEffectNode;
  I: LongInt;
begin
  if Target = FCurrent.Effect then
    Exit;
  Common := CommonAncestor(Target, FCurrent.Effect);
  while FCurrent.Effect <> Common do
  begin
    EndClips;
    if FStack = nil then
      Break;
    EndEffect;
  end;
  Pending := nil;
  E := Target;
  while E <> Common do
  begin
    Insert(E, Pending, Length(Pending));
    E := E.Parent;
  end;
  for I := High(Pending) downto 0 do
    StartEffect(Pending[I]);
end;

procedure TConversion.StartEffect(Effect: TEffectNode);
var
  Flags: TPaintFlags;
  B: TEffectBounds;
begin
  if Effect.OutputClip <> nil then
  begin
    SwitchToClip(Effect.OutputClip);
    SwitchToTransform(Effect.Space);
  end
  else
    EndClips;
  if Effect.Filters <> nil then
  begin
    Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1));
    Flags.ImageFilter := Effect.Filters.BuildImageFilter;
    B.Layer := MakeSaveLayerOp(nil, Flags);
  end
  else if Effect.BackdropFilters <> nil then
  begin
    Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, Effect.Opacity));
    Flags.Paint.BlendMode := Effect.BlendMode;
    B.Layer := MakeSaveBackdropLayerOp(Flags, Effect.BackdropBounds, Effect.BackdropFilters.BuildImageFilter);
  end
  else if Effect.BlendMode <> kSkBlendSrcOver then
  begin
    Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, Effect.Opacity));
    Flags.Paint.BlendMode := Effect.BlendMode;
    B.Layer := MakeSaveLayerOp(nil, Flags);
  end
  else
    B.Layer := MakeSaveLayerAlphaOp(nil, Effect.Opacity);
  FList.Push(B.Layer);
  FList.EndPaintOfPairedBegin;
  PushState(kEffectEntry);
  B.Transform := FCurrent.Transform;
  B.Bounds := TRectF.Create(0, 0, 0, 0);
  if Effect.HasReferenceFilter then
    B.Bounds := TRectF.Create(Effect.FilterReach);
  if Effect.BackdropFilters <> nil then
    B.Bounds := TRectF.Create(gfx.geometry.ToEnclosingRect(ToRectF(Effect.BackdropBounds.Bounds)));
  Insert(B, FEffectBounds, Length(FEffectBounds));
  FCurrent.Effect := Effect;
  { it may draw something where there is nothing }
  if Effect.HasReferenceFilter then
    FList.EndPaintOfUnpaired(MapVisualRect(Effect.FilterReach));
  if Effect.BackdropFilters <> nil then
    FList.EndPaintOfUnpaired(MapVisualRect(gfx.geometry.ToEnclosingRect(B.Bounds)));
end;

procedure TConversion.UpdateEffectBounds(const Bounds: TRectF; Transform: TTransformNode);
var
  Projection: TTransform;
begin
  if (FEffectBounds = nil) or Bounds.IsEmpty then
    Exit;
  SourceToDestinationProjection(Transform, FEffectBounds[High(FEffectBounds)].Transform, Projection);
  FEffectBounds[High(FEffectBounds)].Bounds.Union(Projection.MapRect(Bounds));
end;

procedure TConversion.EndEffect;
var
  B: TEffectBounds;
begin
  B := FEffectBounds[High(FEffectBounds)];
  if not B.Bounds.IsEmpty or (FCurrent.Effect.Filters <> nil) then
    FList.UpdateSaveLayerBounds(B.Layer, ToSkRect(B.Bounds));
  if FCurrent.Effect.Filters <> nil then
    B.Bounds := TRectF.Create(FCurrent.Effect.MapRect(gfx.geometry.ToEnclosingRect(B.Bounds)));
  SetLength(FEffectBounds, Length(FEffectBounds) - 1);
  EndTransform;
  UpdateEffectBounds(B.Bounds, FCurrent.Transform);
  PopState;
end;

{ --- the tiles --- }

procedure RasterInTiles(List: TDisplayItemList; const Pixmap: TSkPixmap);
const
  kTileSize = 256;
  { they overlap by a pixel on each side }
  kStep = kTileSize - 2;

  function TileCount(Size: LongInt): LongInt;
  begin
    Result := 1;
    if Size > kTileSize then
      Result := 1 + (Size - 3) div kStep;
  end;

  function TileSize(Start, Whole: LongInt): LongInt;
  begin
    Result := Whole - Start;
    if Result > kTileSize then
      Result := kTileSize;
  end;

var
  Tile: TSkBitmap;
  Canvas: TSkCanvas;
  I, J, X, Y, Width, Height, Row, FromX: LongInt;
begin
  for J := 0 to TileCount(Pixmap.Height) - 1 do
    for I := 0 to TileCount(Pixmap.Width) - 1 do
    begin
      X := I * kStep;
      Y := J * kStep;
      Width := TileSize(X, Pixmap.Width);
      Height := TileSize(Y, Pixmap.Height);
      Tile.Allocate(Width, Height);
      Canvas := TSkCanvas.Create(Tile.Pixmap);
      try
        Canvas.Translate(-X, -Y);
        List.Raster(Canvas, 0, List.BackdropAt);
      finally
        Canvas.Free;
      end;
      FromX := Ord(I > 0);
      for Row := Ord(J > 0) to Height - 1 do
        Move(Tile.Pixmap.Addr32(FromX, Row)^, Pixmap.Addr32(X + FromX, Y + Row)^, (Width - FromX) * 4);
    end;
  if List.BackdropAt < List.StepCount then
  begin
    { Chromium puts such pages together from layers }
    Canvas := TSkCanvas.Create(Pixmap);
    List.Raster(Canvas, List.BackdropAt, List.StepCount);
    Canvas.Free;
  end;
end;

end.
