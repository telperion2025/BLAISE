{ blink.paint_artifact - all that is drawn on a page, in order, each with its place in the three trees of
  blink.cull_rect, blink.paint_property_nodes; and how it becomes one list of steps for Skia. After Chromium 150's
  third_party/blink/renderer/platform/graphics/paint/paint_chunker.cc, paint_controller.cc and drawing_display_item.h,
  and platform/graphics/compositing/paint_chunks_to_cc_layer.cc and chunk_to_layer_mapper.cc. Copyright
  2014-2024 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Nothing is kept for the next time.
  - Of what can be clicked on it is only known where there is something, and whether clicks go through it.
  - What is scrolled within a layer is in its list as it is now. }
unit blink.paint_artifact;

{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}

interface

uses
  gfx.geometry, gfx.transform, skia.pixmap, cc.paint_op_buffer, blink.cull_rect, blink.paint_property_nodes;

type
  { how much further than its rectangle something may reach because of smooth edges }
  TRasterEffectOutset = (kNoRasterOutset, kHalfPixelOutset, kWholePixelOutset);

  { items with the same state }
  TPaintChunk = record
    State: TPropertyState;
    First, Count: LongInt;
    { Bounds: also of what can only be clicked on }
    Bounds, DrawableBounds: TRect;
    { a part that nothing shines through }
    OpaqueRect: TRect;
    Outset: TRasterEffectOutset;
    Background: TBackgroundColor;
    HasText: Boolean;
    { there are places in it for pictures of other processes. It is a single item then }
    HasHoles: Boolean;
    { clicks go through all of it }
    IsClickedThrough: Boolean;
    { it is there, but so faint that it is not drawn }
    IsInvisible: Boolean;
    { not nil: it draws nothing, but shows where this can be scrolled }
    Scrolling: TTransformNode;
    function DrawsContent: Boolean;
  end;
  PPaintChunk = ^TPaintChunk;

  TChunkIndices = array of LongInt;

  { IsBackground: that of a box or of the page }
  TPaintItemKind = (kOrdinaryItem, kBackgroundItem);

  { takes what is drawn, piece by piece, and sorts it into chunks with the same state }
  TPaintArtifact = class
  private type
    { one piece: its steps, and where it is }
    TItem = record
      Rec: IPaintRecord;
      VisualRect: TRect;
    end;
  private
    FTrees: TPropertyTrees;
    FOwnsTrees: Boolean;
    FItems: array of TItem;
    FItemCount: LongInt;
    FChunks: array of TPaintChunk;
    FChunkCount: LongInt;
    FState: TPropertyState;
    FStartsChunk: Boolean;
    FIsInvisible: Boolean;
    FRecorder: TPaintRecorder;
    FIsDrawing: Boolean;
    { of the window }
    FCullState: TPropertyState;
    { for the clip and transform of FCulledState }
    FCullRect: TCullRect;
    FCulledState: TPropertyState;
    FIsCulling: Boolean;
    function GetChunk(Index: LongInt): PPaintChunk; inline;
    procedure SetInvisible(Value: Boolean);
    procedure AddBounds(const R: TRect; IsClickedThrough: Boolean);
    procedure AddBackground(const Color: TBackgroundColor);
    procedure FinishChunk;
  public
    constructor Create;
    { for a part of a picture that is drawn as a whole: with the trees of the page }
    constructor CreateWithin(ATrees: TPropertyTrees);
    destructor Destroy; override;
    { draws one item: with what this gives, and then EndItem }
    function BeginItem: TPaintRecorder;
    { VisualRect: nothing is drawn outside of it }
    procedure EndItem(const VisualRect: TRect; Outset: TRasterEffectOutset = kNoRasterOutset;
      Kind: TPaintItemKind = kOrdinaryItem);
    { from now on what is far from the window, which has the state Root, is left out }
    procedure CullTo(const Root: TPropertyState);
    { is R, in the space of State, near enough? }
    function IsNear(const R: TRect): Boolean;
    { something that can be clicked on, or that is in the way of what is behind it }
    procedure RecordHitTest(const R: TRect; IsClickedThrough: Boolean);
    { the place R where Scrolling can be scrolled }
    procedure RecordScrollHitTest(Scrolling: TTransformNode; const R: TRect; IsClickedThrough: Boolean);
    { what follows does not go with what was before, even if the state is the same }
    procedure ForceNewChunk;
    { its effects are done even if nothing is drawn with this state }
    procedure EnsureChunk;
    { all is recorded }
    procedure Finish;
    { for a layer with the state LayerState }
    function ToDisplayList(const LayerState: TPropertyState): TDisplayItemList; overload;
    { with these chunks only, and with Offset as its corner }
    function ToDisplayList(const LayerState: TPropertyState; const Chunks: TChunkIndices; const Offset: TVector2dF):
      TDisplayItemList; overload;
    { will what is drawn next go into the last chunk? }
    function StartsNewChunk: Boolean;
    { is there something in the last chunk already, but nothing to click on? }
    function IsClickedThrough: Boolean;
    property Trees: TPropertyTrees read FTrees;
    { of what is drawn next }
    property State: TPropertyState read FState write FState;
    property ItemCount: LongInt read FItemCount;
    property ChunkCount: LongInt read FChunkCount;
    property Chunks[Index: LongInt]: PPaintChunk read GetChunk;
    { what is drawn next cannot be seen }
    property IsInvisible: Boolean read FIsInvisible write SetInvisible;
  end;

implementation

uses
  gfx.color_utils, skia.blend_mode, skia.canvas, skia.color, skia.path, skia.rect, blink.float_rounded_rect;

const
  { how much of something a colour must fill to be its background }
  kLeastBackground: Single = 0.5;

type
  { a clip, one that cuts nothing off, or an effect }
  TEntryKind = (kClipEntry, kClipOmittedEntry, kEffectEntry);

  { what was there before a step, so that it can be taken back }
  TStateEntry = record
    Kind: TEntryKind;
    State: TPropertyState;
    PreviousTransform: TTransformNode;
  end;

  { how large the layer of an effect must be; known only when all in it is drawn }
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
    FLayerOffset: TVector2dF;
    FIsMoved: Boolean;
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
    procedure MoveOnce;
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
    constructor Create(AList: TDisplayItemList; const ALayerState: TPropertyState; const ALayerOffset: TVector2dF);
    procedure Finish;
  end;

{ --- what is drawn --- }

function TPaintChunk.DrawsContent: Boolean;
begin
  Result := not IsInvisible and not DrawableBounds.IsEmpty;
end;

{ with trees of its own, for a page }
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

{ keeps what was drawn, if it is near enough to the window }
procedure TPaintArtifact.EndItem(const VisualRect: TRect; Outset: TRasterEffectOutset; Kind: TPaintItemKind);
var
  Chunk: PPaintChunk;
  Rec: IPaintRecord;
  Place: TRect;
begin
  FIsDrawing := False;
  Rec := FRecorder.Finish;
  if not IsNear(VisualRect) then
    Exit;
  if FItemCount = Length(FItems) then
    SetLength(FItems, FItemCount * 2 + 16);
  { most items are smaller than they say }
  Place := TightVisualRect(Rec, VisualRect);
  FItems[FItemCount].Rec := Rec;
  FItems[FItemCount].VisualRect := Place;
  if Rec.Buffer.HasHoles then
    ForceNewChunk;
  EnsureChunk;
  Chunk := @FChunks[FChunkCount - 1];
  Inc(Chunk.Count);
  Inc(FItemCount);
  { drawn things let clicks through, unless a hit test says otherwise }
  AddBounds(Place, True);
  { an item with no steps still counts, but not for how things look }
  if Rec.Buffer.Count > 0 then
  begin
    Chunk.DrawableBounds.Union(Place);
    AddBackground(BackgroundColorOf(Rec, Place, Kind = kBackgroundItem));
    Chunk.OpaqueRect := MaximumCoveredRect(Chunk.OpaqueRect, OpaqueRectOf(Rec, Place));
    Chunk.HasText := Chunk.HasText or HasText(Rec);
  end;
  if Outset > Chunk.Outset then
    Chunk.Outset := Outset;
  { Such an item is drawn by itself, and not on the tiles of others: see blink.layer_drawing. }
  if Rec.Buffer.HasHoles then
  begin
    Chunk.HasHoles := True;
    Chunk.OpaqueRect := TRect.Create(0, 0, 0, 0);
    ForceNewChunk;
  end;
end;

{ clicks go through a chunk only if they go through all of it }
procedure TPaintArtifact.AddBounds(const R: TRect; IsClickedThrough: Boolean);
var
  Chunk: PPaintChunk;
begin
  Chunk := @FChunks[FChunkCount - 1];
  if Chunk.Bounds.IsEmpty then
    Chunk.IsClickedThrough := IsClickedThrough
  else if not R.IsEmpty then
    Chunk.IsClickedThrough := Chunk.IsClickedThrough and IsClickedThrough;
  Chunk.Bounds.Union(R);
end;

{ finds the colour that fills most of the chunk }
procedure TPaintArtifact.AddBackground(const Color: TBackgroundColor);
var
  Chunk: PPaintChunk;
  Least: Single;
begin
  Chunk := @FChunks[FChunkCount - 1];
  Least := Single(kLeastBackground * Chunk.Bounds.Width) * Chunk.Bounds.Height;
  { too small to matter }
  if (Color.Area < Chunk.Background.Area) and (Color.Area < Least) then
    Exit;
  { one that shines through is mixed with what is there }
  if (Chunk.Background.Area >= Least) and (Color.Color.A <> 1) then
  begin
    Chunk.Background.Area := Color.Area;
    Chunk.Background.Color := TSkColor4f.FromSkColor(GetResultingPaintColor(Color.Color.ToSkColor,
      Chunk.Background.Color.ToSkColor));
  end
  else
    Chunk.Background := Color;
end;

{ a chunk of one colour is a single item that fills all of it }
procedure TPaintArtifact.FinishChunk;
var
  Chunk: PPaintChunk;
begin
  if FChunkCount = 0 then
    Exit;
  Chunk := @FChunks[FChunkCount - 1];
  if (Chunk.Count > 1) or (Chunk.Background.Area <> Single(Single(Chunk.Bounds.Width) * Chunk.Bounds.Height)) then
    Chunk.Background.IsSolid := False;
end;

procedure TPaintArtifact.Finish;
begin
  FinishChunk;
end;

function TPaintArtifact.GetChunk(Index: LongInt): PPaintChunk;
begin
  Result := @FChunks[Index];
end;

{ what cannot be seen must not be in one chunk with the rest }
procedure TPaintArtifact.SetInvisible(Value: Boolean);
begin
  if Value = FIsInvisible then
    Exit;
  FIsInvisible := Value;
  ForceNewChunk;
end;

procedure TPaintArtifact.RecordHitTest(const R: TRect; IsClickedThrough: Boolean);
begin
  if R.IsEmpty or not IsNear(R) then
    Exit;
  EnsureChunk;
  AddBounds(R, IsClickedThrough);
end;

{ scrolling has a chunk for itself }
procedure TPaintArtifact.RecordScrollHitTest(Scrolling: TTransformNode; const R: TRect; IsClickedThrough: Boolean);
begin
  if not IsNear(R) then
    Exit;
  ForceNewChunk;
  EnsureChunk;
  AddBounds(R, IsClickedThrough);
  FChunks[FChunkCount - 1].Scrolling := Scrolling;
  ForceNewChunk;
end;

{ at first no state has been looked at }
procedure TPaintArtifact.CullTo(const Root: TPropertyState);
begin
  FIsCulling := True;
  FCullState := Root;
  FCulledState := Default(TPropertyState);
end;

{ the rectangle is only found again when the state has changed }
function TPaintArtifact.IsNear(const R: TRect): Boolean;
begin
  if not FIsCulling then
    Exit(True);
  if (FState.Transform <> FCulledState.Transform) or (FState.Clip <> FCulledState.Clip) then
  begin
    FCulledState := FState;
    FCullRect := TCullRect.Create(FCullState, FState);
  end;
  Result := FCullRect.Intersects(R);
end;

function TPaintArtifact.IsClickedThrough: Boolean;
begin
  Result := not StartsNewChunk and not FChunks[FChunkCount - 1].Bounds.IsEmpty
    and FChunks[FChunkCount - 1].IsClickedThrough;
end;

{ the same state as before, and nobody asked for a new one }
function TPaintArtifact.StartsNewChunk: Boolean;
begin
  Result := FStartsChunk or (FChunkCount = 0) or (FChunks[FChunkCount - 1].State <> FState);
end;

{ begins a chunk if what comes next does not fit into the last one }
procedure TPaintArtifact.EnsureChunk;
begin
  if not StartsNewChunk then
    Exit;
  FinishChunk;
  if FChunkCount = Length(FChunks) then
    SetLength(FChunks, FChunkCount * 2 + 16);
  FChunks[FChunkCount] := Default(TPaintChunk);
  FChunks[FChunkCount].IsClickedThrough := True;
  FChunks[FChunkCount].IsInvisible := FIsInvisible;
  FChunks[FChunkCount].State := FState;
  FChunks[FChunkCount].First := FItemCount;
  Inc(FChunkCount);
  FStartsChunk := False;
end;

procedure TPaintArtifact.ForceNewChunk;
begin
  FStartsChunk := True;
end;

{ all chunks, in order }
function TPaintArtifact.ToDisplayList(const LayerState: TPropertyState): TDisplayItemList;
var
  All: TChunkIndices;
  I: LongInt;
begin
  All := nil;
  SetLength(All, FChunkCount);
  for I := 0 to High(All) do
    All[I] := I;
  Result := ToDisplayList(LayerState, All, TVector2dF.Create(0, 0));
end;

{ goes from the state of each chunk to that of the next, and puts its items in between }
function TPaintArtifact.ToDisplayList(const LayerState: TPropertyState; const Chunks: TChunkIndices;
  const Offset: TVector2dF): TDisplayItemList;
var
  C: TConversion;
  Which, I, J: LongInt;
  IsRootEffect: Boolean;
begin
  Result := TDisplayItemList.Create;
  C := TConversion.Create(Result, LayerState, Offset);
  try
    for Which := 0 to High(Chunks) do
    begin
      I := Chunks[Which];
      { nothing is drawn, and there is no effect that has to be done }
      if FChunks[I].IsInvisible or (FChunks[I].Count = 0) and (C.FCurrent.Effect = FChunks[I].State.Effect) then
        Continue;
      IsRootEffect := FChunks[I].State.Effect = FTrees.Root.Effect;
      if (FChunks[I].Count = 1) and IsRootEffect and (C.FCurrent.Effect = FChunks[I].State.Effect) and
        (FItems[FChunks[I].First].Rec.Buffer.Count = 0) then
        Continue;
      { only when something is drawn at all }
      C.MoveOnce;
      C.SwitchToChunk(FChunks[I].State, FChunks[I].Outset);
      { effects first, as they contain clips, and the transform last, as it changes most often }
      C.SwitchToEffect(FChunks[I].State.Effect);
      C.SwitchToClip(FChunks[I].State.Clip);
      C.SwitchToTransform(FChunks[I].State.Transform);
      for J := FChunks[I].First to FChunks[I].First + FChunks[I].Count - 1 do
      begin
        { but a mask with nothing in it leaves nothing }
        if (FItems[J].Rec.Buffer.Count = 0) and IsRootEffect then
          Continue;
        { its steps go in as one, and are told where they are }
        if FItems[J].Rec.Buffer.Count > 0 then
          Result.Push(MakeDrawRecordOp(FItems[J].Rec));
        Result.EndPaintOfUnpaired(C.MapVisualRect(FItems[J].VisualRect));
      end;
      { the effect around it has to reach that far }
      C.UpdateEffectBounds(TRectF.Create(FChunks[I].DrawableBounds), FChunks[I].State.Transform);
    end;
    C.Finish;
  finally
    C.Free;
  end;
end;

{ --- from one state to the next --- }

{ begins in the state of the layer, where nothing has been done yet }
constructor TConversion.Create(AList: TDisplayItemList; const ALayerState: TPropertyState;
  const ALayerOffset: TVector2dF);
begin
  inherited Create;
  FList := AList;
  FLayerState := ALayerState;
  FChunkState := ALayerState;
  FCurrent := ALayerState;
  FClipRect := TClipBounds.Infinite;
  FLayerOffset := ALayerOffset;
  FTransform := TTransform.Translation(-FLayerOffset);
end;

{ the corner of the layer }
procedure TConversion.MoveOnce;
begin
  if FIsMoved or FLayerOffset.IsZero then
    Exit;
  FList.Push(MakeSaveOp);
  FList.Push(MakeTranslateOp(-FLayerOffset.X, -FLayerOffset.Y));
  FList.EndPaintOfPairedBegin;
  FList.IsMoved := True;
  FIsMoved := True;
end;

{ all that was begun is ended, the last first }
procedure TConversion.Finish;
begin
  while FStack <> nil do
    if FStack[High(FStack)].Kind = kEffectEntry then
      EndEffect
    else
      EndClip;
  EndTransform;
  if FIsMoved then
    AppendRestore;
end;

{ finds how to get from this chunk to the layer }
procedure TConversion.SwitchToChunk(const State: TPropertyState; Outset: TRasterEffectOutset);
begin
  FOutset := Outset;
  if State = FChunkState then
    Exit;
  if State.Transform <> FChunkState.Transform then
    { it was pressed flat, and nothing of it is seen }
    if SourceToDestinationProjection(State.Transform, FLayerState.Transform, FTransform) then
      FTransform.PostTranslate(-FLayerOffset.X, -FLayerOffset.Y)
    else
      FTransform := TTransform.Scaling(0, 0);
  { what a filter moves cannot be found by one matrix and one rectangle }
  FHasMovingFilter := State.Clip.NearestMovingFilterClip <> FLayerState.Clip.NearestMovingFilterClip;
  if FHasMovingFilter then
    FClipRect := TClipBounds.Infinite
  else
  begin
    FClipRect := LocalToAncestorClipRect(State.Clip, FLayerState.Clip, FLayerState.Transform);
    FClipRect.Move(-FLayerOffset);
  end;
  FChunkState := State;
end;

{ where something in the chunk is on the layer, for finding what has to be drawn }
function TConversion.MapVisualRect(const R: TRect): TRect;
var
  Mapped: TRectF;
begin
  Result := TRect.Create(0, 0, 0, 0);
  if R.IsEmpty then
    Exit;
  if FHasMovingFilter then
  begin
    Mapped := LocalToAncestorVisualRect(FChunkState, FLayerState, TRectF.Create(R));
    Mapped.Offset(-FLayerOffset);
  end
  else
  begin
    Mapped := FTransform.MapRect(TRectF.Create(R));
    if not Mapped.IsEmpty and not FClipRect.IsInfinite then
      Mapped.Intersect(FClipRect.Rect);
  end;
  if Mapped.IsEmpty then
    Exit;
  { smooth edges reach a bit further }
  case FOutset of
    kHalfPixelOutset: Mapped.Outset(0.5);
    kWholePixelOutset: Mapped.Outset(1);
  end;
  Result := ToEnclosingRect(Mapped);
end;

{ from the current transform to Target }
procedure TConversion.ApplyTransform(Target: TTransformNode; IfZeroToo: Boolean);
var
  Projection: TTransform;
  T: TVector2dF;
begin
  if Target = FCurrent.Transform then
    Exit;
  if not SourceToDestinationProjection(Target, FCurrent.Transform, Projection) then
    { nothing of it can be seen, so all is cut off }
    FList.Push(MakeClipRectOp(TSkRect.MakeLTRB(0, 0, 0, 0), False))
  { a plain move costs less than a matrix }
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

{ remembers how it was, for a clip or an effect that begins }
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

{ goes back to how it was before the last step }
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

{ the transform is only for what was drawn last, and does not nest }
procedure TConversion.EndTransform;
begin
  if FPreviousTransform = nil then
    Exit;
  AppendRestore;
  FCurrent.Transform := FPreviousTransform;
  FPreviousTransform := nil;
end;

{ ends the old one and begins the new one }
procedure TConversion.SwitchToTransform(Target: TTransformNode);
var
  Projection: TTransform;
begin
  if Target = FCurrent.Transform then
    Exit;
  EndTransform;
  if Target = FCurrent.Transform then
    Exit;
  { nothing would change }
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
  { it does not cut anything off }
  if Clip.MovingFilter <> nil then
    Exit(True);
  Parent := Clip.Parent;
  { a path is done by itself }
  if Parent.HasPath then
    Exit(False);
  { they are in different spaces }
  if (Clip.Space <> Parent.Space) and ((Clip.Space.Parent <> Parent.Space) or not Clip.Space.IsIdentity) then
    Exit(False);
  { only one of them may have round corners, and the other must not cut into them }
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

{ clips that are left are ended, and those that are new are begun, as few as possible }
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
  { goes outwards until both are the same }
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
  { the new ones, from the inside to the outside }
  Pending := nil;
  Clip := Target;
  while (Clip <> FCurrent.Clip) and (Clip <> nil) do
  begin
    Insert(Clip, Pending, Length(Pending));
    Clip := Clip.Parent;
  end;
  { and then from the outside to the inside. As many as possible become one }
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

{ Lowest is the innermost of those that are combined }
procedure TConversion.StartClip(const Combined: TFloatRoundedRect; Lowest: TClipNode);
begin
  { without limits there is nothing to do, but it is remembered }
  if Combined.IsInfinite then
    PushState(kClipOmittedEntry)
  else
  begin
    { what is saved must not include the old transform }
    if Lowest.Space <> FCurrent.Transform then
      EndTransform;
    FList.Push(MakeSaveOp);
    ApplyTransform(Lowest.Space, False);
    if Combined.IsRounded then
      FList.Push(MakeClipRRectOp(Combined.ToSkRRect, True))
    else
      FList.Push(MakeClipRectOp(ToSkRect(Combined.Rect), True));
    { the path comes after the rectangle around it }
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

{ as with clips, but an effect also ends all clips in it }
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
  { the effects between the two, from the inside to the outside }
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

{ begins a layer that is put down with the effect when it ends }
procedure TConversion.StartEffect(Effect: TEffectNode);
var
  Flags: TPaintFlags;
  B: TEffectBounds;
begin
  { it is cut off as its output is }
  if Effect.OutputClip <> nil then
  begin
    SwitchToClip(Effect.OutputClip);
    SwitchToTransform(Effect.Space);
  end
  else
    EndClips;
  { a filter }
  if Effect.Filters <> nil then
  begin
    Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, 1));
    Flags.ImageFilter := Effect.Filters.BuildImageFilter;
    B.Layer := MakeSaveLayerOp(nil, Flags);
  end
  { something that is seen through it }
  else if Effect.BackdropFilters <> nil then
  begin
    Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, Effect.Opacity));
    Flags.Paint.BlendMode := Effect.BlendMode;
    B.Layer := MakeSaveBackdropLayerOp(Flags, Effect.BackdropBounds, Effect.BackdropFilters.BuildImageFilter);
  end
  { mixed in another way than just being above }
  else if Effect.BlendMode <> kSkBlendSrcOver then
  begin
    Flags := TPaintFlags.Make(TSkColor4f.Create(0, 0, 0, Effect.Opacity));
    Flags.Paint.BlendMode := Effect.BlendMode;
    B.Layer := MakeSaveLayerOp(nil, Flags);
  end
  else
    { only its opacity }
    B.Layer := MakeSaveLayerAlphaOp(nil, Effect.Opacity);
  FList.Push(B.Layer);
  FList.EndPaintOfPairedBegin;
  { what is drawn from here on belongs to it }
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

{ makes the layer of the last effect large enough for Bounds }
procedure TConversion.UpdateEffectBounds(const Bounds: TRectF; Transform: TTransformNode);
var
  Projection: TTransform;
begin
  if (FEffectBounds = nil) or Bounds.IsEmpty then
    Exit;
  SourceToDestinationProjection(Transform, FEffectBounds[High(FEffectBounds)].Transform, Projection);
  FEffectBounds[High(FEffectBounds)].Bounds.Union(Projection.MapRect(Bounds));
end;

{ now it is known how large the layer has to be }
procedure TConversion.EndEffect;
var
  B: TEffectBounds;
begin
  B := FEffectBounds[High(FEffectBounds)];
  if not B.Bounds.IsEmpty or (FCurrent.Effect.Filters <> nil) then
    FList.UpdateSaveLayerBounds(B.Layer, ToSkRect(B.Bounds));
  { the filter may bring it further }
  if FCurrent.Effect.Filters <> nil then
    B.Bounds := TRectF.Create(FCurrent.Effect.MapRect(gfx.geometry.ToEnclosingRect(B.Bounds)));
  SetLength(FEffectBounds, Length(FEffectBounds) - 1);
  EndTransform;
  { and the effect around it needs that room too }
  UpdateEffectBounds(B.Bounds, FCurrent.Transform);
  PopState;
end;

end.
