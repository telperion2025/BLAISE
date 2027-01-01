{ cc.paint_op_buffer - all that is drawn, as a list which can be played back any number of
  times, for one part of the page after the other. After Chromium 150's cc/paint/paint_op.cc,
  paint_op_buffer.cc, paint_op_buffer_iterator.cc, paint_flags.cc, paint_shader.cc,
  scoped_raster_flags.cc, draw_looper.cc and display_item_list.cc, and
  src/shaders/SkPictureShader.cpp of its Skia. Copyright 2011-2023 The Chromium Authors; 2014
  The Android Open Source Project. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE and licences/skia.txt.

  What is different here:
  - each step is an object of its own;
  - a shadow has the colour of its layer at once, not by a colour filter, since that comes to
    the same for all that is opaque or has one colour;
  - pictures are owned by the page, and have to stay as long as a list that draws them;
  - only a layer can have a filter. }
unit cc.paint_op_buffer;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses
  base.content_hash, cc.paint_image, gfx.geometry, skia.aaclip, skia.canvas, skia.color, skia.font, skia.image,
  skia.image_filter_types, skia.m44, skia.matrix, skia.paint, skia.path, skia.rect, skia.rrect, skia.shader;

type
  { colours that can only be worked out when it is known how large they will be }
  IPaintShader = interface
    ['{7A2C1D9E-3B1E-4D7B-9C31-5D0A4B6E2F01}']
    { nil: nothing can be drawn }
    function Resolve(const CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
    { False if it is not known without working them out }
    function IsOpaque: Boolean;
    { what it does. Two that do the same add the same }
    procedure AddTo(var Hash: TContentHash);
  end;

  { what is drawn more than once: shadows, and then the thing itself }
  TLooperLayer = record
    Offset: TSkPoint;
    BlurSigma: Single;
    Color: TSkColor4f;
    { the thing itself }
    IsUnmodified: Boolean;
    { the offset and the blur are in pixels, whatever the matrix is }
    IsPostTransform: Boolean;
    { the shadow is as strong for something that shines through }
    OverridesAlpha: Boolean;
  end;
  { the first one is on top }
  TDrawLooper = array of TLooperLayer;

  TPaintFlags = record
    Paint: TSkPaint;
    { in place of Paint.Shader }
    Shader: IPaintShader;
    Looper: TDrawLooper;
    Quality: TFilterQuality;
    { of a layer }
    ImageFilter: ISkImageFilter;
    class operator Initialize(var F: TPaintFlags);
    class function Make(const Color: TSkColor4f; AntiAlias: Boolean = False): TPaintFlags; static;
    function HasShader: Boolean; inline;
    function NothingToDraw: Boolean;
    { being drawn with half the alpha is the same as being drawn, and then shown by half }
    function SupportsFoldingAlpha: Boolean;
    procedure AddTo(var Hash: TContentHash);
  end;

  TPaintOpKind = (kOtherOp, kSaveLayerAlphaOp, kRestoreOp, kDrawRecordOp, kDrawColorOp, kDrawTextOp,
    kDrawOp);

  TPaintOp = class
  private
    FKind: TPaintOpKind;
  protected
    { a list in a list draws pictures by the short way too, but not one that is a pattern }
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); virtual; abstract;
    { how many paths a graphics card would find hard }
    function SlowPaths: LongInt; virtual;
  public
    { all that it does. Two that draw the same add the same }
    procedure AddTo(var Hash: TContentHash); virtual;
    property Kind: TPaintOpKind read FKind;
  end;

  TPaintOpWithFlags = class(TPaintOp)
  private
    FFlags: TPaintFlags;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
    procedure RasterWithAlpha(Canvas: TSkCanvas; IsPattern: Boolean; Alpha: Single);
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
      virtual; abstract;
    function SlowPaths: LongInt; override;
  public
    constructor Create(const Flags: TPaintFlags);
    procedure AddTo(var Hash: TContentHash); override;
    property Flags: TPaintFlags read FFlags;
  end;

  { letters of one font }
  TGlyphRun = record
    Font: TSkFont;
    Glyphs: array of Word;
    Positions: TSkPointArray;
  end;
  TGlyphRuns = array of TGlyphRun;

  TPaintOpBuffer = class;

  { what was drawn, not to be changed any more }
  IPaintRecord = interface
    ['{2F0E5B57-8C0F-4E6A-A1BB-0C9E7E4B5D02}']
    function Buffer: TPaintOpBuffer;
    { KeepsState: the matrix and the clip are afterwards what they were }
    procedure Playback(Canvas: TSkCanvas; IsPattern: Boolean = False; KeepsState: Boolean = True);
  end;

  TPaintOpBuffer = class(TInterfacedObject, IPaintRecord)
  private
    FOps: array of TPaintOp;
    FCount, FSlowPaths: LongInt;
    { of all steps, once somebody has asked for it }
    FHash: QWord;
    FHasHash, FHasHoles: Boolean;
    function GetOp(Index: LongInt): TPaintOp; inline;
    { Indices: of those that are to be drawn; nil for all }
    procedure PlaybackSome(Canvas: TSkCanvas; IsPattern, KeepsState: Boolean; Indices: PLongInt;
      IndexCount: LongInt);
  public
    destructor Destroy; override;
    function Buffer: TPaintOpBuffer;
    procedure Push(Op: TPaintOp);
    { stands for all that it draws }
    function ContentHash: QWord;
    procedure Playback(Canvas: TSkCanvas; IsPattern: Boolean = False; KeepsState: Boolean = True);
    property Count: LongInt read FCount;
    { something is left out in it, or in a list in it, for a picture of another process: see DrawHole }
    property HasHoles: Boolean read FHasHoles;
    property Ops[Index: LongInt]: TPaintOp read GetOp; default;
  end;

  { what most of something is filled with }
  TBackgroundColor = record
    Color: TSkColor4f;
    { 0: nothing is known }
    Area: Single;
    { there is nothing else }
    IsSolid: Boolean;
  end;

  { draws on a list }
  TPaintRecorder = class
  private
    FBuffer: TPaintOpBuffer;
    FHold: IPaintRecord;
    FSaveCount: LongInt;
  public
    constructor Create;
    function IsEmpty: Boolean;
    { what was drawn until now; the next starts a new list }
    function Finish: IPaintRecord;
    property SaveCount: LongInt read FSaveCount;
    procedure Save;
    { Bounds nil: not known }
    procedure SaveLayer(Bounds: PSkRect; const Flags: TPaintFlags);
    procedure SaveLayerAlpha(Bounds: PSkRect; Alpha: Single);
    procedure Restore;
    procedure RestoreToCount(Count: LongInt);
    procedure Translate(DX, DY: Single);
    procedure Scale(SX, SY: Single);
    procedure Concat(const M: TSkM44); overload;
    procedure Concat(const M: TSkMatrix); overload;
    { with kSkClipDifference it is what is left out }
    procedure ClipRect(const R: TSkRect; AntiAlias: Boolean = False; Op: TSkClipOp = kSkClipIntersect);
    procedure ClipRRect(const R: TSkRRect; AntiAlias: Boolean; Op: TSkClipOp = kSkClipIntersect);
    procedure ClipPath(const Path: TSkPath; AntiAlias: Boolean; Op: TSkClipOp = kSkClipIntersect);
    procedure DrawColor(const Color: TSkColor4f);
    procedure DrawRect(const R: TSkRect; const Flags: TPaintFlags);
    procedure DrawRRect(const R: TSkRRect; const Flags: TPaintFlags);
    procedure DrawDRRect(const Outer, Inner: TSkRRect; const Flags: TPaintFlags);
    procedure DrawOval(const R: TSkRect; const Flags: TPaintFlags);
    procedure DrawPath(const Path: TSkPath; const Flags: TPaintFlags);
    procedure DrawLine(const A, B: TSkPoint; const Flags: TPaintFlags; AsPath: Boolean = False);
    procedure DrawImageRect(Image: TPaintImage; const Src, Dst: TSkRect; const Flags: TPaintFlags;
      IsStrict: Boolean = True);
    procedure DrawText(const Runs: TGlyphRuns; X, Y: Single; const Flags: TPaintFlags);
    procedure DrawRecord(const Rec: IPaintRecord; KeepsState: Boolean = True);
    { Here is a picture that this process does not have: that of a page in another one. Id says whose. It is as large as
      Area. Whoever plays the list hears of it by OnHole, and has to see to it that the picture is seen there. }
    procedure DrawHole(Id: Int64; const Area: TSkRect);
    destructor Destroy; override;
  end;

  { a list of which each step has the place where it can be seen, so that only some have to
    be played back for a part of the page. Steps come in groups: those between StartPaint and
    one of the three that end it }
  TDisplayItemList = class
  private type
    TPairedBegin = record
      First, Count: LongInt;
    end;
  private
    FBuffer: TPaintOpBuffer;
    FHold: IPaintRecord;
    FVisualRects: array of TRect;
    FBegins: array of TPairedBegin;
    FBackdropAt: LongInt;
    { of each step, once somebody has asked for it }
    FHashes: array of QWord;
    procedure Grow(const R: TRect);
    function RectCount: LongInt; inline;
  public
    { The first two steps only move all of it by the place of the layer. They, and the last one that undoes them, do
      not count for HashOf. }
    IsMoved: Boolean;
    constructor Create;
    procedure Push(Op: TPaintOp);
    { the steps since the last end can be seen there }
    procedure EndPaintOfUnpaired(const VisualRect: TRect);
    { they are undone by steps to come, and count for what is drawn until then }
    procedure EndPaintOfPairedBegin;
    procedure EndPaintOfPairedEnd;
    { of a step that starts a layer: what is drawn on it lies there }
    procedure UpdateSaveLayerBounds(Op: TPaintOp; const Bounds: TSkRect);
    procedure Raster(Canvas: TSkCanvas); overload;
    { the steps from First on, Last not included. No layer or clip may be open at either }
    procedure Raster(Canvas: TSkCanvas; First, Last: LongInt); overload;
    { stands for all that is drawn where Shown is }
    function HashOf(const Shown: TRect): QWord;
    { from this step on something depends on what was drawn before, also beside it. The number of
      steps if nothing does }
    function BackdropAt: LongInt;
    { around all that can be seen }
    function Bounds: TRect;
    { it was found out that all of R gets one colour, which may be none. Only lists with at most MaxSteps steps are
      looked at }
    function HasOneColor(const R: TRect; MaxSteps: LongInt; out Color: TSkColor4f): Boolean;
    { also those in lists in the list }
    function AllStepCount: LongInt;
    property StepCount: LongInt read RectCount;
    property Buffer: TPaintOpBuffer read FBuffer;
    { lasts longer than this list }
    property AsRecord: IPaintRecord read FHold;
  end;

{ colours that are worked out already }
function MakePaintShader(const Shader: ISkShader): IPaintShader;
function MakeImagePaintShader(Image: TPaintImage; TileX, TileY: TSkTileMode;
  const Local: TSkMatrix): IPaintShader;
{ the part Tile of a list, again and again }
function MakeRecordPaintShader(const Rec: IPaintRecord; const Tile: TSkRect;
  TileX, TileY: TSkTileMode; const Local: TSkMatrix): IPaintShader;

{ --- what can be said of a list without drawing it. Nothing of it can be seen outside of VisualRect }

{ a part, as large as is found without much ado, that nothing shines through }
function OpaqueRectOf(const Rec: IPaintRecord; const VisualRect: TRect): TRect;
{ GoesOn: something that is no plain rectangle may come first }
function BackgroundColorOf(const Rec: IPaintRecord; const VisualRect: TRect; GoesOn: Boolean): TBackgroundColor;
{ if it is a single rectangle then that, or else VisualRect }
function TightVisualRect(const Rec: IPaintRecord; const VisualRect: TRect): TRect;
function HasText(const Rec: IPaintRecord): Boolean;

{ of something that is in a list }
function MakeSaveOp: TPaintOp;
function MakeRestoreOp: TPaintOp;
function MakeTranslateOp(DX, DY: Single): TPaintOp;
function MakeConcatOp(const M: TSkM44): TPaintOp;
function MakeClipRectOp(const R: TSkRect; AntiAlias: Boolean;
  AOp: TSkClipOp = kSkClipIntersect): TPaintOp;
function MakeClipRRectOp(const R: TSkRRect; AntiAlias: Boolean;
  AOp: TSkClipOp = kSkClipIntersect): TPaintOp;
function MakeClipPathOp(const Path: TSkPath; AntiAlias: Boolean;
  AOp: TSkClipOp = kSkClipIntersect): TPaintOp;
function MakeSaveLayerOp(Bounds: PSkRect; const Flags: TPaintFlags): TPaintOp;
{ what is within Path is seen through Filter behind that layer }
function MakeSaveBackdropLayerOp(const Flags: TPaintFlags; const Path: TSkPath; const Filter: ISkImageFilter): TPaintOp;
function MakeSaveLayerAlphaOp(Bounds: PSkRect; Alpha: Single): TPaintOp;
function MakeDrawRecordOp(const Rec: IPaintRecord; KeepsState: Boolean = True): TPaintOp;

var
  { Canvas is where the picture belongs, with its matrix and its clip. Only while a list with holes is played by
    somebody who knows what to do with them. Otherwise nothing is drawn there }
  OnHole: procedure(Canvas: TSkCanvas; Id: Int64; const Area: TSkRect);

implementation

uses
  Math, skia.blend_mode, skia.color_filter, skia.draw, skia.image_shader, skia.mask_blur, skia.pixmap, skia.scan_hair,
  skia.stroke;

{ ---- TPaintFlags ------------------------------------------------------------------- }

class operator TPaintFlags.Initialize(var F: TPaintFlags);
begin
  F.Quality := kFilterNone;
end;

{ For filling with a colour. All else is as usual. }
class function TPaintFlags.Make(const Color: TSkColor4f; AntiAlias: Boolean): TPaintFlags;
begin
  Result.Paint := Default(TSkPaint);
  Result.Paint.StrokeMiter := kSkDefaultMiter;
  Result.Paint.BlendMode := kSkBlendSrcOver;
  Result.Paint.Color := Color;
  Result.Paint.AntiAlias := AntiAlias;
  Result.Shader := nil;
  Result.Looper := nil;
  Result.ImageFilter := nil;
  Result.Quality := kFilterNone;
end;

function TPaintFlags.HasShader: Boolean;
begin
  Result := Shader <> nil;
end;

{ Would drawing with this change nothing? With these blend modes a colour that cannot be seen leaves everything as it
  is. }
function TPaintFlags.NothingToDraw: Boolean;
begin
  if Looper <> nil then
    Exit(False);
  case Paint.BlendMode of
    kSkBlendSrcOver, kSkBlendSrcATop, kSkBlendDstOut, kSkBlendDstOver, kSkBlendPlus:
      Result := Paint.Color.A = 0;
    kSkBlendDst:
      Result := True;
  else
    Result := False;
  end;
end;

{ Can the alpha of a layer be multiplied into the colour instead of making the layer? }
function TPaintFlags.SupportsFoldingAlpha: Boolean;
begin
  Result := (Paint.BlendMode = kSkBlendSrcOver) and (Paint.ColorFilter = nil) and (ImageFilter = nil) and
    (Looper = nil);
end;

{ ---- shaders ----------------------------------------------------------------------- }

type
  { For gradients, which do not depend on the scale. }
  TPlainPaintShader = class(TInterfacedObject, IPaintShader)
  private
    FShader: ISkShader;
  public
    constructor Create(const Shader: ISkShader);
    function IsOpaque: Boolean;
    procedure AddTo(var Hash: TContentHash);
    function Resolve(const CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
  end;

  { Something that is repeated in both directions. }
  TTiledPaintShader = class(TInterfacedObject)
  private
    FTileX, FTileY: TSkTileMode;
    FLocal: TSkMatrix;
  public
    function IsOpaque: Boolean;
  end;

  { A picture as a pattern. }
  TImagePaintShader = class(TTiledPaintShader, IPaintShader)
  private
    FImage: TPaintImage;
  public
    procedure AddTo(var Hash: TContentHash);
    function Resolve(const CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
  end;

  { A list of drawing steps as a pattern. }
  TRecordPaintShader = class(TTiledPaintShader, IPaintShader)
  private
    FRecord: IPaintRecord;
    FTile: TSkRect;
    { the last one that was made }
    FImage: ISkImage;
    FScaleX, FScaleY: Single;
  public
    procedure AddTo(var Hash: TContentHash);
    function Resolve(const CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
  end;

constructor TPlainPaintShader.Create(const Shader: ISkShader);
begin
  inherited Create;
  FShader := Shader;
end;

function TPlainPaintShader.Resolve(const CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
begin
  Result := FShader;
end;

function TPlainPaintShader.IsOpaque: Boolean;
begin
  Result := FShader.IsOpaque;
end;

{ whether a picture has holes comes out when its pixels are read }
function TTiledPaintShader.IsOpaque: Boolean;
begin
  Result := False;
end;

function TImagePaintShader.Resolve(const CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
begin
  Result := CreatePaintImageShader(FImage, FTileX, FTileY, FLocal, CTM, Quality);
end;

{ Draws one tile into a picture and repeats that. The picture is made as large as it will come out on the screen, so
  that it stays sharp. }
function TRecordPaintShader.Resolve(const CTM: TSkMatrix; Quality: TFilterQuality): ISkShader;
const
  kMaxTileArea = 2048 * 2048;
var
  Total, Rest, Fit, Local: TSkMatrix;
  SX, SY, Width, Height, Area, Shrink: Single;
  TileWidth, TileHeight: LongInt;
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Sampling: TSkSampling;
begin
  Total := TSkMatrix.Concat(CTM, FLocal);
  { Seen at an angle there is no scale. The area that the tile will cover has to do. }
  if not Total.DecomposeScale(SX, SY, Rest) then
  begin
    Area := Abs(Single(Total.ScaleX * Total.ScaleY) - Single(Total.SkewX * Total.SkewY));
    SX := 1;
    if SkIsFinite(Area) and not SkNearlyZero(Area) then
      SX := Sqrt(Area);
    SY := SX;
  end;
  Width := SX * FTile.Width;
  Height := SY * FTile.Height;
  Area := Width * Height;
  if Area > kMaxTileArea then
  begin
    Shrink := Sqrt(Single(kMaxTileArea / Area));
    Width := Width * Shrink;
    Height := Height * Shrink;
  end;
  TileWidth := SkCeilToInt(Width);
  TileHeight := SkCeilToInt(Height);
  if (TileWidth <= 0) or (TileHeight <= 0) then
    Exit(nil);
  SX := TileWidth / FTile.Width;
  SY := TileHeight / FTile.Height;
  { The tile is drawn anew only if the scale is another one. }
  if (FImage = nil) or (SX <> FScaleX) or (SY <> FScaleY) then
  begin
    Bitmap.Allocate(TileWidth, TileHeight, kSkRGBA);
    Canvas := TSkCanvas.Create(Bitmap.Pixmap);
    if TSkMatrix.RectToRect(TSkRect.MakeWH(FTile.Width, FTile.Height), TSkRect.MakeWH(TileWidth, TileHeight),
      kSkFillScaleToFit, Fit) then
      Canvas.Concat(Fit);
    Canvas.Translate(-FTile.Left, -FTile.Top);
    FRecord.Playback(Canvas, True);
    Canvas.Free;
    FImage := SkMakeImage(Bitmap);
    FScaleX := SX;
    FScaleY := SY;
  end;
  Local := TSkMatrix.Concat(FLocal, TSkMatrix.Scale(Single(1) / SX, Single(1) / SY));
  Sampling := TSkSampling.Make(SamplingFor(Quality, False).Filter);
  Result := SkMakeImageShader(FImage, FTileX, FTileY, Sampling, Local);
end;

function MakePaintShader(const Shader: ISkShader): IPaintShader;
begin
  Result := nil;
  if Shader <> nil then
    Result := TPlainPaintShader.Create(Shader);
end;

function MakeImagePaintShader(Image: TPaintImage; TileX, TileY: TSkTileMode;
  const Local: TSkMatrix): IPaintShader;
var
  S: TImagePaintShader;
begin
  S := TImagePaintShader.Create;
  S.FImage := Image;
  S.FTileX := TileX;
  S.FTileY := TileY;
  S.FLocal := Local;
  Result := S;
end;

function MakeRecordPaintShader(const Rec: IPaintRecord; const Tile: TSkRect;
  TileX, TileY: TSkTileMode; const Local: TSkMatrix): IPaintShader;
var
  S: TRecordPaintShader;
begin
  S := TRecordPaintShader.Create;
  S.FRecord := Rec;
  S.FTile := Tile;
  S.FTileX := TileX;
  S.FTileY := TileY;
  S.FLocal := Local;
  Result := S;
end;

{ ---- drawing with flags ------------------------------------------------------------ }

constructor TPaintOpWithFlags.Create(const Flags: TPaintFlags);
begin
  inherited Create;
  FFlags := Flags;
  FKind := kDrawOp;
end;

procedure TPaintOpWithFlags.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  RasterWithAlpha(Canvas, IsPattern, 1);
end;

{ a line that isn't smooth, but thinner than a pixel, becomes a paler one, or smooth }
procedure AdjustStroke(var Paint: TSkPaint; const CTM: TSkMatrix);
var
  SX, SY: Single;
  Rest: TSkMatrix;
begin
  if Paint.AntiAlias or (Paint.Style = kSkFill) or (Paint.StrokeWidth = 0) or
    not CTM.DecomposeScale(SX, SY, Rest) then
    Exit;
  SX := Paint.StrokeWidth * SX;
  SY := Paint.StrokeWidth * SY;
  if (SX >= 1) and (SY >= 1) then
    Exit;
  if (Paint.StrokeCap = kSkButtCap) and (Paint.StrokeJoin = kSkMiterJoin) and (SX < 1) and (SY < 1) then
  begin
    Paint.StrokeWidth := 0;
    Paint.Color.A := Paint.Color.A * Single(Sqrt(Single(SX * SY)));
  end
  else
    Paint.AntiAlias := True;
end;

{ Draws once for each layer of the looper, that is for each shadow and at last for the thing itself. Without a looper it
  is just the one time. }
procedure TPaintOpWithFlags.RasterWithAlpha(Canvas: TSkCanvas; IsPattern: Boolean; Alpha: Single);
var
  Paint, Layered: TSkPaint;
  I: LongInt;
  M: TSkM44;
begin
  Paint := FFlags.Paint;
  if Alpha <> 1 then
    Paint.Color.A := Paint.Color.A * Alpha;
  if FFlags.Shader <> nil then
  begin
    Paint.Shader := FFlags.Shader.Resolve(Canvas.Draw.CTM, FFlags.Quality);
    if Paint.Shader = nil then
      Exit;
  end;
  AdjustStroke(Paint, Canvas.Draw.CTM);
  if FFlags.Looper = nil then
  begin
    RasterWithPaint(Canvas, IsPattern, Paint);
    Exit;
  end;
  for I := High(FFlags.Looper) downto 0 do
  begin
    Canvas.Save;
    Layered := Paint;
    if not FFlags.Looper[I].IsUnmodified then
    begin
      if FFlags.Looper[I].OverridesAlpha then
        Layered.Color.A := 1;
      if FFlags.Looper[I].BlurSigma > 0 then
        Layered.Blur := TSkMaskBlur.Make(FFlags.Looper[I].BlurSigma, not FFlags.Looper[I].IsPostTransform);
      if (FKind = kDrawTextOp) or (Layered.Shader <> nil) then
        { letters may be pictures, with colours of their own; and of a pattern, what can be seen through }
        Layered.ColorFilter := SkMakeBlendColorFilter(FFlags.Looper[I].Color, kSkBlendSrcIn)
      else
      begin
        Alpha := Layered.Color.A;
        Layered.Color := FFlags.Looper[I].Color;
        Layered.Color.A := Layered.Color.A * Alpha;
        Layered.Shader := nil;
      end;
    end;
    { Shadows on a canvas are moved by pixels of the screen, those of CSS turn with the element. }
    if FFlags.Looper[I].IsPostTransform then
    begin
      M := Canvas.CTM;
      M.PostTranslate(FFlags.Looper[I].Offset.X, FFlags.Looper[I].Offset.Y);
      Canvas.SetMatrix(M);
    end
    else
      Canvas.Translate(FFlags.Looper[I].Offset.X, FFlags.Looper[I].Offset.Y);
    RasterWithPaint(Canvas, IsPattern, Layered);
    Canvas.Restore;
  end;
end;

{ ---- the steps --------------------------------------------------------------------- }

type
  { Each kind of step is a class that holds what its method of the canvas needs. }
  TSaveOp = class(TPaintOp)
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  end;

  TRestoreOp = class(TPaintOp)
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  end;

  TLayerOp = class(TPaintOp)
  private
    FHasBounds: Boolean;
    FBounds: TSkRect;
    function BoundsHint: PSkRect;
  public
    procedure AddTo(var Hash: TContentHash); override;
    constructor Create(Bounds: PSkRect);
  end;

  TSaveLayerOp = class(TLayerOp)
  private
    FFlags: TPaintFlags;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TSaveBackdropLayerOp = class(TLayerOp)
  private
    FFlags: TPaintFlags;
    FPath: TSkPath;
    FFilter: ISkImageFilter;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TSaveLayerAlphaOp = class(TLayerOp)
  private
    FAlpha: Single;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TPairOp = class(TPaintOp)
  private
    FX, FY: Single;
  public
    procedure AddTo(var Hash: TContentHash); override;
    constructor Create(X, Y: Single);
  end;

  TTranslateOp = class(TPairOp)
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  end;

  TScaleOp = class(TPairOp)
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  end;

  TConcatOp = class(TPaintOp)
  private
    FMatrix: TSkM44;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TClipRectOp = class(TPaintOp)
  private
    FRect: TSkRect;
    FAntiAlias: Boolean;
    FOp: TSkClipOp;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TClipRRectOp = class(TPaintOp)
  private
    FRRect: TSkRRect;
    FAntiAlias: Boolean;
    FOp: TSkClipOp;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TClipPathOp = class(TPaintOp)
  private
    FPath: TSkPath;
    FAntiAlias: Boolean;
    FOp: TSkClipOp;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
    function SlowPaths: LongInt; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TDrawColorOp = class(TPaintOp)
  private
    FColor: TSkColor4f;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    constructor Create(const Color: TSkColor4f);
  end;

  TDrawRectOp = class(TPaintOpWithFlags)
  private
    FRect: TSkRect;
  protected
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TDrawOvalOp = class(TDrawRectOp)
  protected
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint); override;
  end;

  TDrawRRectOp = class(TPaintOpWithFlags)
  private
    FRRect: TSkRRect;
  protected
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TDrawDRRectOp = class(TDrawRRectOp)
  private
    FInner: TSkRRect;
  protected
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TDrawPathOp = class(TPaintOpWithFlags)
  private
    FPath: TSkPath;
  protected
    function SlowPaths: LongInt; override;
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TDrawLineOp = class(TPaintOpWithFlags)
  private
    FA, FB: TSkPoint;
  protected
    function SlowPaths: LongInt; override;
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TDrawImageRectOp = class(TPaintOpWithFlags)
  private
    FImage: TPaintImage;
    FSrc, FDst: TSkRect;
    FIsStrict: Boolean;
  protected
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TDrawTextOp = class(TPaintOpWithFlags)
  private
    FRuns: TGlyphRuns;
    FOrigin: TSkPoint;
  protected
    procedure RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  TDrawRecordOp = class(TPaintOp)
  private
    FRecord: IPaintRecord;
    FKeepsState: Boolean;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
    function SlowPaths: LongInt; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

  { a place for a picture of another process }
  THoleOp = class(TPaintOp)
  private
    FId: Int64;
    FArea: TSkRect;
  protected
    procedure Raster(Canvas: TSkCanvas; IsPattern: Boolean); override;
  public
    procedure AddTo(var Hash: TContentHash); override;
  end;

procedure THoleOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  if Assigned(OnHole) and not IsPattern then
    OnHole(Canvas, FId, FArea);
end;

procedure THoleOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(FId);
  Hash.AddBytes(@FArea, SizeOf(FArea));
end;

procedure TSaveOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.Save;
end;

procedure TRestoreOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.Restore;
end;

constructor TLayerOp.Create(Bounds: PSkRect);
begin
  inherited Create;
  FHasBounds := Bounds <> nil;
  if FHasBounds then
    FBounds := Bounds^;
end;

{ How much of the page the layer has to cover, or nil for all. }
function TLayerOp.BoundsHint: PSkRect;
begin
  Result := nil;
  if FHasBounds then
    Result := @FBounds;
end;

procedure TSaveLayerOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.SaveLayer(BoundsHint, FFlags.Paint, FFlags.ImageFilter);
end;

procedure TSaveBackdropLayerOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.SaveBackdropLayer(BoundsHint, FFlags.Paint, FPath, FFilter);
end;

procedure TSaveLayerAlphaOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.SaveLayer(BoundsHint, FAlpha);
end;

constructor TPairOp.Create(X, Y: Single);
begin
  inherited Create;
  FX := X;
  FY := Y;
end;

procedure TTranslateOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.Translate(FX, FY);
end;

procedure TScaleOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.Scale(FX, FY);
end;

procedure TConcatOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.Concat(FMatrix);
end;

procedure TClipRectOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.ClipRect(FRect, FAntiAlias, FOp);
end;

procedure TClipRRectOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.ClipRRect(FRRect, FAntiAlias, FOp);
end;

{ How many paths this step has that would be slow for a graphics card. Why this is counted although there is none stands
  at TPaintOpBuffer.Push. }
function TPaintOp.SlowPaths: LongInt;
begin
  Result := 0;
end;

function TPaintOpWithFlags.SlowPaths: LongInt;
begin
  Result := Ord(not FFlags.Paint.Dash.IsNone);
end;

function TClipPathOp.SlowPaths: LongInt;
begin
  Result := Ord(FAntiAlias and not FPath.IsConvex);
end;

function TDrawPathOp.SlowPaths: LongInt;
begin
  Result := inherited;
  if not FFlags.Paint.AntiAlias or FPath.IsConvex then
    Exit;
  if (FFlags.Paint.Style = kSkStroke) and (FFlags.Paint.StrokeWidth = 0) then
    Exit;
  if (FFlags.Paint.Style = kSkFill) and (FPath.Bounds.Width < 64) and (FPath.Bounds.Height < 64)
    and not FPath.IsVolatile then
    Exit;
  Inc(Result);
end;

{ Simple dashed lines are quick after all. }
function TDrawLineOp.SlowPaths: LongInt;
begin
  Result := inherited;
  if (Result > 0) and (FFlags.Paint.StrokeCap <> kSkRoundCap) and (FFlags.Paint.Dash.IntervalCount = 2) then
    Dec(Result);
end;

function TDrawRecordOp.SlowPaths: LongInt;
begin
  Result := FRecord.Buffer.FSlowPaths;
end;

procedure TClipPathOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  Canvas.ClipPath(FPath, FAntiAlias, FOp);
end;

constructor TDrawColorOp.Create(const Color: TSkColor4f);
begin
  inherited Create;
  FColor := Color;
  FKind := kDrawColorOp;
end;

procedure TDrawColorOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
var
  Paint: TSkPaint;
begin
  Paint.Color := FColor;
  Canvas.DrawPaint(Paint);
end;

procedure TDrawRectOp.RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
begin
  Canvas.DrawRect(FRect, Paint);
end;

procedure TDrawOvalOp.RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
begin
  Canvas.DrawOval(FRect, Paint);
end;

procedure TDrawRRectOp.RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
begin
  Canvas.DrawRRect(FRRect, Paint);
end;

procedure TDrawDRRectOp.RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
begin
  Canvas.DrawDRRect(FRRect, FInner, Paint);
end;

procedure TDrawPathOp.RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
begin
  Canvas.DrawPath(FPath, Paint);
end;

procedure TDrawLineOp.RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
begin
  Canvas.DrawLine(FA, FB, Paint);
end;

{ in a pattern pictures are not made smaller beforehand }
function PatternSampling(Quality: TFilterQuality; const CTM: TSkMatrix; const Src, Dst: TSkRect): TSkSampling;
var
  M, Rest: TSkMatrix;
  SX, SY: Single;
begin
  if not TSkMatrix.RectToRect(Src, Dst, kSkFillScaleToFit, M) then
    M := TSkMatrix.Identity;
  M := TSkMatrix.Concat(CTM, M);
  Result := SamplingFor(Quality, M.DecomposeScale(SX, SY, Rest) and (SX > 1) and (SY > 1));
end;

procedure TDrawImageRectOp.RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
var
  Draw: TSkDraw;
begin
  Draw := Canvas.Draw;
  if not IsPattern then
    DrawPaintImageRect(Draw, FImage, FSrc, FDst, FFlags.Quality, Paint, FIsStrict)
  else if FImage.Image <> nil then
    Draw.DrawImageRect(FImage.Image, FSrc, FDst, PatternSampling(FFlags.Quality, Draw.CTM, FSrc, FDst), Paint,
      FIsStrict);
end;

{ A run for each font. }
procedure TDrawTextOp.RasterWithPaint(Canvas: TSkCanvas; IsPattern: Boolean; const Paint: TSkPaint);
var
  I: LongInt;
begin
  for I := 0 to High(FRuns) do
    Canvas.DrawGlyphs(FRuns[I].Font, Pointer(FRuns[I].Glyphs), Pointer(FRuns[I].Positions),
      Length(FRuns[I].Glyphs), FOrigin, Paint);
end;

procedure TDrawRecordOp.Raster(Canvas: TSkCanvas; IsPattern: Boolean);
begin
  FRecord.Playback(Canvas, IsPattern, FKeepsState);
end;

{ ---- making them ------------------------------------------------------------------- }

function MakeSaveOp: TPaintOp;
begin
  Result := TSaveOp.Create;
end;

function MakeRestoreOp: TPaintOp;
begin
  Result := TRestoreOp.Create;
  Result.FKind := kRestoreOp;
end;

function MakeTranslateOp(DX, DY: Single): TPaintOp;
begin
  Result := TTranslateOp.Create(DX, DY);
end;

function MakeConcatOp(const M: TSkM44): TPaintOp;
var
  Op: TConcatOp;
begin
  Op := TConcatOp.Create;
  Op.FMatrix := M;
  Result := Op;
end;

function MakeClipRectOp(const R: TSkRect; AntiAlias: Boolean; AOp: TSkClipOp): TPaintOp;
var
  Op: TClipRectOp;
begin
  Op := TClipRectOp.Create;
  Op.FRect := R;
  Op.FAntiAlias := AntiAlias;
  Op.FOp := AOp;
  Result := Op;
end;

function MakeClipRRectOp(const R: TSkRRect; AntiAlias: Boolean; AOp: TSkClipOp): TPaintOp;
var
  Op: TClipRRectOp;
begin
  Op := TClipRRectOp.Create;
  Op.FRRect := R;
  Op.FAntiAlias := AntiAlias;
  Op.FOp := AOp;
  Result := Op;
end;

function MakeClipPathOp(const Path: TSkPath; AntiAlias: Boolean; AOp: TSkClipOp): TPaintOp;
var
  Op: TClipPathOp;
begin
  Op := TClipPathOp.Create;
  Op.FPath := Path;
  Op.FAntiAlias := AntiAlias;
  Op.FOp := AOp;
  Result := Op;
end;

function MakeSaveLayerOp(Bounds: PSkRect; const Flags: TPaintFlags): TPaintOp;
var
  Op: TSaveLayerOp;
begin
  Op := TSaveLayerOp.Create(Bounds);
  Op.FFlags := Flags;
  Result := Op;
end;

function MakeSaveBackdropLayerOp(const Flags: TPaintFlags; const Path: TSkPath; const Filter: ISkImageFilter): TPaintOp;
var
  Op: TSaveBackdropLayerOp;
begin
  Op := TSaveBackdropLayerOp.Create(nil);
  Op.FFlags := Flags;
  Op.FPath := Path;
  Op.FFilter := Filter;
  Result := Op;
end;

function MakeSaveLayerAlphaOp(Bounds: PSkRect; Alpha: Single): TPaintOp;
var
  Op: TSaveLayerAlphaOp;
begin
  Op := TSaveLayerAlphaOp.Create(Bounds);
  Op.FAlpha := Alpha;
  Op.FKind := kSaveLayerAlphaOp;
  Result := Op;
end;

function MakeDrawRecordOp(const Rec: IPaintRecord; KeepsState: Boolean): TPaintOp;
var
  Op: TDrawRecordOp;
begin
  Op := TDrawRecordOp.Create;
  Op.FRecord := Rec;
  Op.FKeepsState := KeepsState;
  Op.FKind := kDrawRecordOp;
  Result := Op;
end;

{ ---- TPaintOpBuffer ---------------------------------------------------------------- }

destructor TPaintOpBuffer.Destroy;
var
  I: LongInt;
begin
  for I := 0 to FCount - 1 do
    FOps[I].Free;
  inherited;
end;

function TPaintOpBuffer.Buffer: TPaintOpBuffer;
begin
  Result := Self;
end;

function TPaintOpBuffer.GetOp(Index: LongInt): TPaintOp;
begin
  Result := FOps[Index];
end;

{ How many there are is only of use to a graphics card. But to find out whether a path is convex
  is done here once and for all, before it is moved to where it is drawn, and rounding can make
  the answer another one there. So what comes after the sixth one can look different }
procedure TPaintOpBuffer.Push(Op: TPaintOp);
const
  kEnoughSlowPaths = 6;
begin
  if FSlowPaths < kEnoughSlowPaths then
    Inc(FSlowPaths, Op.SlowPaths);
  if FCount = Length(FOps) then
    SetLength(FOps, FCount * 2 + 4);
  FOps[FCount] := Op;
  Inc(FCount);
  FHasHash := False;
  if Op is THoleOp then
    FHasHoles := True
  else if Op is TDrawRecordOp then
    FHasHoles := FHasHoles or TDrawRecordOp(Op).FRecord.Buffer.HasHoles;
end;

{ the only thing that Op draws, or nil if it draws none or more }
function SingleDrawingOp(Op: TPaintOp): TPaintOp;
begin
  while Op.Kind = kDrawRecordOp do
  begin
    if TDrawRecordOp(Op).FRecord.Buffer.Count <> 1 then
      Exit(nil);
    Op := TDrawRecordOp(Op).FRecord.Buffer[0];
  end;
  Result := Op;
  if Op.Kind < kDrawColorOp then
    Result := nil;
end;

{ Draws the steps, all of them or only those with the given indices, which a tile uses that needs only a few. }
procedure TPaintOpBuffer.PlaybackSome(Canvas: TSkCanvas; IsPattern, KeepsState: Boolean;
  Indices: PLongInt; IndexCount: LongInt);
var
  I, Last, SaveCount: LongInt;
  Op, Drawing: TPaintOp;
  Color: TSkColor4f;
  Paint: TSkPaint;

  { nil at the end }
  function Peek(Ahead: LongInt): TPaintOp;
  begin
    if I + Ahead >= Last then
      Result := nil
    else if Indices = nil then
      Result := FOps[I + Ahead]
    else
      Result := FOps[Indices[I + Ahead]];
  end;

  { a layer with only one thing is not needed }
  function Fold: Boolean;
  var
    Second, Third: TPaintOp;
  begin
    Result := False;
    Second := Peek(1);
    if Second = nil then
      Exit;
    if Second.Kind = kRestoreOp then
    begin
      Inc(I, 2);
      Exit(True);
    end;
    Third := Peek(2);
    if (Third = nil) or (Third.Kind <> kRestoreOp) then
      Exit;
    Drawing := SingleDrawingOp(Second);
    if Drawing = nil then
      Exit;
    if (Drawing.Kind = kDrawOp) and TPaintOpWithFlags(Drawing).FFlags.SupportsFoldingAlpha then
      TPaintOpWithFlags(Drawing).RasterWithAlpha(Canvas, IsPattern, TSaveLayerAlphaOp(Op).FAlpha)
    else if Drawing.Kind = kDrawColorOp then
    begin
      Color := TDrawColorOp(Drawing).FColor;
      Color.A := TSaveLayerAlphaOp(Op).FAlpha * Color.A;
      Paint.Color := Color;
      Canvas.DrawPaint(Paint);
    end
    else
      Exit;
    Inc(I, 3);
    Result := True;
  end;

begin
  Last := FCount;
  if Indices <> nil then
    Last := IndexCount;
  if Last = 0 then
    Exit;
  SaveCount := Canvas.SaveCount;
  if KeepsState then
    Canvas.Save;
  I := 0;
  { nobody will see a tile that is to be drawn again }
  while (I < Last) and not IsTileLost do
  begin
    Op := Peek(0);
    if (Op.Kind = kSaveLayerAlphaOp) and Fold then
      Continue;
    Op.Raster(Canvas, IsPattern);
    Inc(I);
  end;
  if KeepsState then
    Canvas.RestoreToCount(SaveCount);
end;

procedure TPaintOpBuffer.Playback(Canvas: TSkCanvas; IsPattern, KeepsState: Boolean);
begin
  PlaybackSome(Canvas, IsPattern, KeepsState, nil, 0);
end;

{ ---- what can be said of a list ---------------------------------------------------- }

{ something other than its own shape and colour may come of it }
function IsChanged(const Flags: TPaintFlags): Boolean;
begin
  Result := (Flags.Paint.Style <> kSkFill) or (Flags.Looper <> nil) or (Flags.Paint.ColorFilter <> nil)
    or (Flags.ImageFilter <> nil) or not (Flags.Paint.BlendMode in [kSkBlendSrc, kSkBlendSrcOver]);
end;

{ Fills a shape with a single colour and nothing more. }
function IsPlain(Op: TPaintOp): Boolean;
begin
  Result := (Op is TPaintOpWithFlags) and not IsChanged(TPaintOpWithFlags(Op).FFlags)
    and not TPaintOpWithFlags(Op).FFlags.HasShader;
end;

function RectOf(const R: TSkRect): TRectF;
begin
  Result := TRectF.Create(R.Left, R.Top, R.Width, R.Height);
end;

{ The part that this step surely covers entirely. What lies under it need not be drawn. }
function OpaqueRectOfOp(Op: TPaintOp; const VisualRect: TRect): TRect;
const
  { a corner is within this part of its radius }
  kCorner: Single = 0.3;
var
  R: TSkRRect;
  Whole: TRectF;
  Left, Top, Right, Bottom: Single;
begin
  Result := TRect.Create(0, 0, 0, 0);
  if Op is TDrawRecordOp then
    Exit(OpaqueRectOf(TDrawRecordOp(Op).FRecord, VisualRect));
  if not (Op is TPaintOpWithFlags) then
    Exit;
  with TPaintOpWithFlags(Op) do
    if IsChanged(FFlags) or (FFlags.Paint.Color.A <> 1) or FFlags.HasShader and not FFlags.Shader.IsOpaque then
      Exit;
  if Op.ClassType = TDrawRectOp then
    Result := ToEnclosedRect(RectOf(TDrawRectOp(Op).FRect))
  else if Op.ClassType = TDrawRRectOp then
  begin
    R := TDrawRRectOp(Op).FRRect;
    Whole := RectOf(R.Rect);
    Top := Max(R.Radii[kSkUpperLeft].Y, R.Radii[kSkUpperRight].Y) * kCorner;
    Right := Max(R.Radii[kSkUpperRight].X, R.Radii[kSkLowerRight].X) * kCorner;
    Bottom := Max(R.Radii[kSkLowerLeft].Y, R.Radii[kSkLowerRight].Y) * kCorner;
    Left := Max(R.Radii[kSkUpperLeft].X, R.Radii[kSkLowerLeft].X) * kCorner;
    Whole.Inset(TInsetsF.TLBR(Top, Left, Bottom, Right));
    Result := ToEnclosedRect(Whole);
  end;
end;

{ The same for a list. It looks at the first few steps only, since backgrounds come first. }
function OpaqueRectOf(const Rec: IPaintRecord; const VisualRect: TRect): TRect;
const
  kMostSteps = 8;
var
  Steps: TPaintOpBuffer;
  Clip: TRect;
  I: LongInt;
begin
  Result := TRect.Create(0, 0, 0, 0);
  Steps := Rec.Buffer;
  Clip := VisualRect;
  for I := 0 to Min(Steps.Count, kMostSteps) - 1 do
  begin
    if Steps[I] is TSaveOp then
      Continue;
    if Steps[I] is TClipRectOp then
    begin
      Clip.Intersect(ToEnclosedRect(RectOf(TClipRectOp(Steps[I]).FRect)));
      Continue;
    end;
    if not (Steps[I].Kind in [kDrawRecordOp, kDrawColorOp, kDrawTextOp, kDrawOp]) then
      Break;
    Result := MaximumCoveredRect(Result, OpaqueRectOfOp(Steps[I], VisualRect));
    Result.Intersect(Clip);
    if Result = VisualRect then
      Break;
  end;
end;

{ A guess at the colour behind everything: that of the first rectangle. With GoesOn, steps of another kind before it are
  passed over. }
function BackgroundColorOf(const Rec: IPaintRecord; const VisualRect: TRect; GoesOn: Boolean): TBackgroundColor;
var
  Steps: TPaintOpBuffer;
  I: LongInt;
  R: TSkRect;
begin
  Result.Color := TSkColor4f.Create(0, 0, 0, 0);
  Result.Area := 0;
  Result.IsSolid := False;
  Steps := Rec.Buffer;
  for I := 0 to Steps.Count - 1 do
  begin
    if not IsPlain(Steps[I]) then
      if GoesOn then
        Continue
      else
        Exit;
    if Steps[I].ClassType = TDrawRectOp then
      R := TDrawRectOp(Steps[I]).FRect
    else if Steps[I].ClassType = TDrawRRectOp then
      R := TDrawRRectOp(Steps[I]).FRRect.Rect
    else
      Exit;
    Result.Color := TPaintOpWithFlags(Steps[I]).FFlags.Paint.Color;
    Result.Area := R.Width * R.Height;
    Result.IsSolid := (Steps.Count = 1) and (Steps[I].ClassType = TDrawRectOp) and not VisualRect.IsEmpty
      and (R.Left <= VisualRect.X) and (R.Top <= VisualRect.Y) and (R.Right >= VisualRect.Right)
      and (R.Bottom >= VisualRect.Bottom);
    Exit;
  end;
end;

{ If the list draws one plain rectangle only, this is all of what it touches. }
function TightVisualRect(const Rec: IPaintRecord; const VisualRect: TRect): TRect;
var
  Op: TPaintOp;
begin
  Result := VisualRect;
  if Rec.Buffer.Count <> 1 then
    Exit;
  Op := Rec.Buffer[0];
  if not IsPlain(Op) then
    Exit;
  if Op.ClassType = TDrawRectOp then
    Result := ToEnclosingRect(RectOf(TDrawRectOp(Op).FRect))
  else if Op.ClassType = TDrawRRectOp then
    Result := ToEnclosingRect(RectOf(TDrawRRectOp(Op).FRRect.Rect));
end;

{ Does it draw any text? The edges of letters are treated differently on a background that is not opaque. }
function HasText(const Rec: IPaintRecord): Boolean;
var
  Steps: TPaintOpBuffer;
  I: LongInt;
begin
  Result := False;
  Steps := Rec.Buffer;
  for I := 0 to Steps.Count - 1 do
    if (Steps[I].Kind = kDrawTextOp)
      or (Steps[I].Kind = kDrawRecordOp) and HasText(TDrawRecordOp(Steps[I]).FRecord) then
      Exit(True);
end;

{ ---- TPaintRecorder ---------------------------------------------------------------- }

constructor TPaintRecorder.Create;
begin
  inherited Create;
  Finish;
end;

destructor TPaintRecorder.Destroy;
begin
  FHold := nil;
  inherited;
end;

function TPaintRecorder.IsEmpty: Boolean;
begin
  Result := FBuffer.Count = 0;
end;

function TPaintRecorder.Finish: IPaintRecord;
begin
  Result := FHold;
  FBuffer := TPaintOpBuffer.Create;
  FHold := FBuffer;
  FSaveCount := 1;
end;

procedure TPaintRecorder.Save;
begin
  Inc(FSaveCount);
  FBuffer.Push(MakeSaveOp);
end;

procedure TPaintRecorder.SaveLayer(Bounds: PSkRect; const Flags: TPaintFlags);
begin
  Inc(FSaveCount);
  FBuffer.Push(MakeSaveLayerOp(Bounds, Flags));
end;

procedure TPaintRecorder.SaveLayerAlpha(Bounds: PSkRect; Alpha: Single);
begin
  Inc(FSaveCount);
  FBuffer.Push(MakeSaveLayerAlphaOp(Bounds, Alpha));
end;

procedure TPaintRecorder.Restore;
begin
  Dec(FSaveCount);
  FBuffer.Push(MakeRestoreOp);
end;

procedure TPaintRecorder.RestoreToCount(Count: LongInt);
begin
  while FSaveCount > Count do
    Restore;
end;

procedure TPaintRecorder.Translate(DX, DY: Single);
begin
  FBuffer.Push(MakeTranslateOp(DX, DY));
end;

procedure TPaintRecorder.Scale(SX, SY: Single);
begin
  FBuffer.Push(TScaleOp.Create(SX, SY));
end;

procedure TPaintRecorder.Concat(const M: TSkM44);
begin
  FBuffer.Push(MakeConcatOp(M));
end;

procedure TPaintRecorder.Concat(const M: TSkMatrix);
begin
  FBuffer.Push(MakeConcatOp(TSkM44.Make(M)));
end;

procedure TPaintRecorder.ClipRect(const R: TSkRect; AntiAlias: Boolean; Op: TSkClipOp);
begin
  FBuffer.Push(MakeClipRectOp(R, AntiAlias, Op));
end;

procedure TPaintRecorder.ClipRRect(const R: TSkRRect; AntiAlias: Boolean; Op: TSkClipOp);
begin
  { as cc does it }
  if R.IsRect then
    ClipRect(R.Rect, AntiAlias, Op)
  else
    FBuffer.Push(MakeClipRRectOp(R, AntiAlias, Op));
end;

procedure TPaintRecorder.ClipPath(const Path: TSkPath; AntiAlias: Boolean; Op: TSkClipOp);
begin
  FBuffer.Push(MakeClipPathOp(Path, AntiAlias, Op));
end;

procedure TPaintRecorder.DrawColor(const Color: TSkColor4f);
begin
  FBuffer.Push(TDrawColorOp.Create(Color));
end;

procedure TPaintRecorder.DrawRect(const R: TSkRect; const Flags: TPaintFlags);
var
  Op: TDrawRectOp;
begin
  Op := TDrawRectOp.Create(Flags);
  Op.FRect := R;
  FBuffer.Push(Op);
end;

procedure TPaintRecorder.DrawRRect(const R: TSkRRect; const Flags: TPaintFlags);
var
  Op: TDrawRRectOp;
begin
  Op := TDrawRRectOp.Create(Flags);
  Op.FRRect := R;
  FBuffer.Push(Op);
end;

procedure TPaintRecorder.DrawDRRect(const Outer, Inner: TSkRRect; const Flags: TPaintFlags);
var
  Op: TDrawDRRectOp;
begin
  if Outer.IsEmpty then
    Exit;
  if Inner.IsEmpty then
  begin
    DrawRRect(Outer, Flags);
    Exit;
  end;
  Op := TDrawDRRectOp.Create(Flags);
  Op.FRRect := Outer;
  Op.FInner := Inner;
  FBuffer.Push(Op);
end;

procedure TPaintRecorder.DrawOval(const R: TSkRect; const Flags: TPaintFlags);
var
  Op: TDrawOvalOp;
begin
  Op := TDrawOvalOp.Create(Flags);
  Op.FRect := R;
  FBuffer.Push(Op);
end;

procedure TPaintRecorder.DrawPath(const Path: TSkPath; const Flags: TPaintFlags);
var
  Op: TDrawPathOp;
begin
  Op := TDrawPathOp.Create(Flags);
  Op.FPath := Path;
  FBuffer.Push(Op);
end;

procedure TPaintRecorder.DrawLine(const A, B: TSkPoint; const Flags: TPaintFlags; AsPath: Boolean);
var
  Op: TDrawLineOp;
begin
  if AsPath then
  begin
    DrawPath(TSkPath.MakeLine(A, B), Flags);
    Exit;
  end;
  Op := TDrawLineOp.Create(Flags);
  Op.FA := A;
  Op.FB := B;
  FBuffer.Push(Op);
end;

procedure TPaintRecorder.DrawImageRect(Image: TPaintImage; const Src, Dst: TSkRect;
  const Flags: TPaintFlags; IsStrict: Boolean);
var
  Op: TDrawImageRectOp;
begin
  Op := TDrawImageRectOp.Create(Flags);
  Op.FImage := Image;
  Op.FSrc := Src;
  Op.FDst := Dst;
  Op.FIsStrict := IsStrict;
  FBuffer.Push(Op);
end;

procedure TPaintRecorder.DrawText(const Runs: TGlyphRuns; X, Y: Single; const Flags: TPaintFlags);
var
  Op: TDrawTextOp;
begin
  Op := TDrawTextOp.Create(Flags);
  Op.FRuns := Runs;
  Op.FOrigin := TSkPoint.Make(X, Y);
  Op.FKind := kDrawTextOp;
  FBuffer.Push(Op);
end;

procedure TPaintRecorder.DrawRecord(const Rec: IPaintRecord; KeepsState: Boolean);
begin
  if (Rec <> nil) and (Rec.Buffer.Count > 0) then
    FBuffer.Push(MakeDrawRecordOp(Rec, KeepsState));
end;

procedure TPaintRecorder.DrawHole(Id: Int64; const Area: TSkRect);
var
  Op: THoleOp;
begin
  Op := THoleOp.Create;
  Op.FId := Id;
  Op.FArea := Area;
  FBuffer.Push(Op);
end;

{ ---- TDisplayItemList -------------------------------------------------------------- }

constructor TDisplayItemList.Create;
begin
  inherited Create;
  FBuffer := TPaintOpBuffer.Create;
  FHold := FBuffer;
  FBackdropAt := -1;
end;

function TDisplayItemList.RectCount: LongInt;
begin
  Result := Length(FVisualRects);
end;

procedure TDisplayItemList.Push(Op: TPaintOp);
begin
  if (FBackdropAt < 0) and (Op is TSaveBackdropLayerOp) then
  begin
    FBackdropAt := RectCount;
    if FBegins <> nil then
      FBackdropAt := FBegins[0].First;
  end;
  FBuffer.Push(Op);
end;

function TDisplayItemList.Bounds: TRect;
var
  I: LongInt;
begin
  Result := TRect.Create(0, 0, 0, 0);
  for I := 0 to High(FVisualRects) do
    Result.Union(FVisualRects[I]);
end;

function StepsOf(Buffer: TPaintOpBuffer): LongInt;
var
  I: LongInt;
begin
  Result := Buffer.Count;
  for I := 0 to Buffer.Count - 1 do
    if Buffer[I].ClassType = TDrawRecordOp then
      Inc(Result, StepsOf(TDrawRecordOp(Buffer[I]).FRecord.Buffer));
end;

function TDisplayItemList.AllStepCount: LongInt;
begin
  Result := StepsOf(FBuffer);
end;

type
  { plays a list back without drawing, only to see which colour is left }
  TColorAnalyzer = class
  private
    FCanvas: TSkCanvas;
    FDevice: TSkIRect;
    FMaxSteps, FSteps: LongInt;
    FColor: TSkColor4f;
    FIsSolid, FIsTransparent: Boolean;
    function LocalClip(out R: TSkRect): Boolean;
    procedure Cover(IsAll: Boolean; const Color: TSkColor4f; Mode: TSkBlendMode; IsPlainColor: Boolean);
    function Play(Op: TPaintOp): Boolean;
    function PlayAll(Buffer: TPaintOpBuffer): Boolean;
  end;

{ False: something is cut off, or it is turned. R is what can be drawn on }
function TColorAnalyzer.LocalClip(out R: TSkRect): Boolean;
var
  Shown: TSkIRect;
  M, Back: TSkMatrix;
begin
  Shown := FCanvas.DeviceClipBounds;
  M := FCanvas.CTM.AsM33;
  Result := Shown.Contains(FDevice) and M.RectStaysRect and M.Invert(Back);
  if Result then
    R := Back.MapRect(TSkRect.Make(Shown));
end;

procedure TColorAnalyzer.Cover(IsAll: Boolean; const Color: TSkColor4f; Mode: TSkBlendMode; IsPlainColor: Boolean);
var
  Under: Single;
begin
  if IsAll and ((Mode = kSkBlendClear) or (Mode = kSkBlendSrc) and (Color.A = 0)) then
    FIsTransparent := True
  else if (Color.A <> 0) or (Mode <> kSkBlendSrc) then
    FIsTransparent := False;
  if not IsAll or not IsPlainColor or ((Mode <> kSkBlendSrc) and (Mode <> kSkBlendSrcOver)) then
  begin
    FIsSolid := False;
    Exit;
  end;
  if Mode = kSkBlendSrc then
  begin
    FColor := Color;
    FIsSolid := True;
  end
  else if (Color.A = 1) or FIsSolid then
  begin
    Under := Single(FColor.A * Single(1 - Color.A));
    Under := Single(Color.A + Under);
    if Under = 0 then
      FColor := TSkColor4f.Create(0, 0, 0, 0)
    else
      FColor := TSkColor4f.Create(
        (Color.R * Color.A + FColor.R * FColor.A * (1 - Color.A)) / Under,
        (Color.G * Color.A + FColor.G * FColor.A * (1 - Color.A)) / Under,
        (Color.B * Color.A + FColor.B * FColor.A * (1 - Color.A)) / Under, Under);
    FIsSolid := True;
  end;
end;

{ False: nothing can be said }
function TColorAnalyzer.Play(Op: TPaintOp): Boolean;
var
  R: TSkRect;
  Flags: ^TPaintFlags;
  IsAll: Boolean;
begin
  Result := True;
  if Op.ClassType = TDrawRecordOp then
    Exit(PlayAll(TDrawRecordOp(Op).FRecord.Buffer));
  if (Op is TPairOp) or (Op.ClassType = TConcatOp) or (Op.ClassType = TSaveOp) or (Op.ClassType = TRestoreOp)
    or (Op.ClassType = TClipRectOp) and (TClipRectOp(Op).FOp = kSkClipIntersect) then
    Op.Raster(FCanvas, False)
  else if Op.ClassType = TClipRRectOp then
    Result := (TClipRRectOp(Op).FOp = kSkClipIntersect) and LocalClip(R) and TClipRRectOp(Op).FRRect.Contains(R)
  else if (Op.ClassType = TDrawColorOp) or (Op.ClassType = TDrawRectOp) or (Op.ClassType = TDrawRRectOp) then
  begin
    Inc(FSteps);
    if FSteps > FMaxSteps then
      Exit(False);
    IsAll := LocalClip(R);
    if Op.ClassType = TDrawColorOp then
    begin
      Cover(IsAll, TDrawColorOp(Op).FColor, kSkBlendSrcOver, True);
      Exit;
    end;
    Flags := @TPaintOpWithFlags(Op).FFlags;
    if Flags^.NothingToDraw then
      Exit;
    if Op.ClassType = TDrawRectOp then
      IsAll := IsAll and TDrawRectOp(Op).FRect.Contains(R)
    else
      IsAll := IsAll and TDrawRRectOp(Op).FRRect.Contains(R);
    Cover(IsAll, Flags^.Paint.Color, Flags^.Paint.BlendMode, not Flags^.HasShader and (Flags^.Looper = nil)
      and (Flags^.Paint.ColorFilter = nil) and (Flags^.ImageFilter = nil) and (Flags^.Paint.Style = kSkFill));
  end
  else
    Result := False;
end;

function TColorAnalyzer.PlayAll(Buffer: TPaintOpBuffer): Boolean;
var
  I, Saved: LongInt;
begin
  Saved := FCanvas.SaveCount;
  for I := 0 to Buffer.Count - 1 do
    if not Play(Buffer[I]) then
      Exit(False);
  FCanvas.RestoreToCount(Saved);
  Result := True;
end;

function TDisplayItemList.HasOneColor(const R: TRect; MaxSteps: LongInt; out Color: TSkColor4f): Boolean;
var
  Analyzer: TColorAnalyzer;
  Nowhere: TSkPixmap;
  I: LongInt;
begin
  Color := TSkColor4f.Create(0, 0, 0, 0);
  Result := True;
  if FBuffer.Count = 0 then
    Exit;
  Nowhere := Default(TSkPixmap);
  Nowhere.Width := R.Width;
  Nowhere.Height := R.Height;
  Analyzer := TColorAnalyzer.Create;
  Analyzer.FCanvas := TSkCanvas.Create(Nowhere);
  try
    Analyzer.FCanvas.Translate(-R.X, -R.Y);
    Analyzer.FDevice := TSkIRect.MakeWH(R.Width, R.Height);
    Analyzer.FMaxSteps := MaxSteps;
    Analyzer.FColor := Color;
    Analyzer.FIsSolid := True;
    Analyzer.FIsTransparent := True;
    for I := 0 to FBuffer.Count - 1 do
      if FVisualRects[I].Intersects(R) and not Analyzer.Play(FBuffer[I]) then
        Exit(False);
    if not Analyzer.FIsTransparent then
      Color := Analyzer.FColor;
    Result := Analyzer.FIsTransparent or Analyzer.FIsSolid;
  finally
    Analyzer.FCanvas.Free;
    Analyzer.Free;
  end;
end;

procedure TDisplayItemList.Grow(const R: TRect);
begin
  if FBegins <> nil then
    FVisualRects[FBegins[High(FBegins)].First].Union(R);
end;

procedure TDisplayItemList.EndPaintOfUnpaired(const VisualRect: TRect);
var
  I, First: LongInt;
begin
  First := RectCount;
  SetLength(FVisualRects, FBuffer.Count);
  for I := First to High(FVisualRects) do
    FVisualRects[I] := VisualRect;
  Grow(VisualRect);
end;

procedure TDisplayItemList.EndPaintOfPairedBegin;
var
  I, First: LongInt;
begin
  SetLength(FBegins, Length(FBegins) + 1);
  First := RectCount;
  FBegins[High(FBegins)].First := First;
  FBegins[High(FBegins)].Count := FBuffer.Count - First;
  SetLength(FVisualRects, FBuffer.Count);
  for I := First to High(FVisualRects) do
    FVisualRects[I] := Default(TRect);
end;

procedure TDisplayItemList.EndPaintOfPairedEnd;
var
  B: TPairedBegin;
  R: TRect;
  I, First: LongInt;
begin
  B := FBegins[High(FBegins)];
  SetLength(FBegins, Length(FBegins) - 1);
  R := FVisualRects[B.First];
  for I := 1 to B.Count - 1 do
    FVisualRects[B.First + I] := R;
  First := RectCount;
  SetLength(FVisualRects, FBuffer.Count);
  for I := First to High(FVisualRects) do
    FVisualRects[I] := R;
  Grow(R);
end;

procedure TDisplayItemList.UpdateSaveLayerBounds(Op: TPaintOp; const Bounds: TSkRect);
begin
  (Op as TLayerOp).FHasBounds := True;
  (Op as TLayerOp).FBounds := Bounds;
end;

function TDisplayItemList.BackdropAt: LongInt;
begin
  Result := FBackdropAt;
  if Result < 0 then
    Result := RectCount;
end;

procedure TDisplayItemList.Raster(Canvas: TSkCanvas);
begin
  Raster(Canvas, 0, RectCount);
end;

procedure TDisplayItemList.Raster(Canvas: TSkCanvas; First, Last: LongInt);
var
  Bounds: TSkIRect;
  Inverse: TSkMatrix;
  R: TSkRect;
  Shown: TRect;
  Indices: array of LongInt;
  I, Count: LongInt;
begin
  Bounds := Canvas.DeviceClipBounds;
  if Bounds.IsEmpty or not Canvas.CTM.AsM33.Invert(Inverse) then
    Exit;
  { some smooth edges reach a pixel further }
  R := Inverse.MapRect(TSkRect.Make(Bounds.MakeOutset(1, 1)));
  Shown := ToEnclosingRect(TRectF.Create(R.Left, R.Top, R.Width, R.Height));
  Indices := nil;
  SetLength(Indices, Last - First + 1);
  Count := 0;
  for I := First to Last - 1 do
    if FVisualRects[I].Intersects(Shown) then
    begin
      Indices[Count] := I;
      Inc(Count);
    end;
  if Count > 0 then
    FBuffer.PlaybackSome(Canvas, False, True, Pointer(Indices), Count);
end;

{ ---- what stands for them ---------------------------------------------------------- }

procedure TPlainPaintShader.AddTo(var Hash: TContentHash);
begin
  FShader.AddTo(Hash);
end;

procedure TImagePaintShader.AddTo(var Hash: TContentHash);
begin
  Hash.Add(FImage.UniqueID);
  Hash.Add(Ord(FTileX) + 8 * Ord(FTileY));
  FLocal.AddTo(Hash);
end;

procedure TRecordPaintShader.AddTo(var Hash: TContentHash);
begin
  Hash.Add(FRecord.Buffer.ContentHash);
  Hash.AddBytes(@FTile, SizeOf(FTile));
  Hash.Add(Ord(FTileX) + 8 * Ord(FTileY));
  FLocal.AddTo(Hash);
end;

procedure AddPaint(var Hash: TContentHash; const Paint: TSkPaint);
begin
  Hash.AddBytes(@Paint.Color, SizeOf(Paint.Color));
  Hash.Add(Ord(Paint.Style) + 4 * Ord(Paint.StrokeCap) + 16 * Ord(Paint.StrokeJoin) + 64 * Ord(Paint.AntiAlias) +
    128 * Ord(Paint.Dither) + 256 * Ord(Paint.BlendMode) + 65536 * Ord(Paint.Shader <> nil) +
    131072 * Ord(Paint.ColorFilter <> nil) + 262144 * Ord(Paint.Blur.IgnoresCTM));
  if Paint.Style <> kSkFill then
  begin
    Hash.AddSingle(Paint.StrokeWidth);
    Hash.AddSingle(Paint.StrokeMiter);
    Paint.Dash.AddTo(Hash);
  end;
  if Paint.Shader <> nil then
    Paint.Shader.AddTo(Hash);
  if Paint.ColorFilter <> nil then
    Paint.ColorFilter.AddTo(Hash);
  Hash.AddSingle(Paint.Blur.Sigma);
end;

procedure TPaintFlags.AddTo(var Hash: TContentHash);
var
  I: SizeInt;
begin
  AddPaint(Hash, Paint);
  Hash.Add(Ord(Quality) + 8 * Ord(Shader <> nil) + 16 * Ord(ImageFilter <> nil) + 32 * Length(Looper));
  if Shader <> nil then
    Shader.AddTo(Hash);
  if ImageFilter <> nil then
    ImageFilter.AddTo(Hash);
  for I := 0 to High(Looper) do
  begin
    Hash.AddSingle(Looper[I].Offset.X);
    Hash.AddSingle(Looper[I].Offset.Y);
    Hash.AddSingle(Looper[I].BlurSigma);
    Hash.AddBytes(@Looper[I].Color, SizeOf(Looper[I].Color));
    Hash.Add(Ord(Looper[I].IsUnmodified) + 2 * Ord(Looper[I].IsPostTransform) + 4 * Ord(Looper[I].OverridesAlpha));
  end;
end;

{ Which kind of step it is comes first. A step of a kind that has nothing more, such as Restore, is done with that. }
procedure TPaintOp.AddTo(var Hash: TContentHash);
begin
  Hash.Add(PtrUInt(ClassType));
end;

procedure TPaintOpWithFlags.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  FFlags.AddTo(Hash);
end;

procedure TLayerOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(Ord(FHasBounds));
  if FHasBounds then
    Hash.AddBytes(@FBounds, SizeOf(FBounds));
end;

procedure TSaveLayerOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  FFlags.AddTo(Hash);
end;

procedure TSaveBackdropLayerOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  FFlags.AddTo(Hash);
  FPath.AddTo(Hash);
  if FFilter <> nil then
    FFilter.AddTo(Hash);
end;

procedure TSaveLayerAlphaOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddSingle(FAlpha);
end;

procedure TPairOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddSingle(FX);
  Hash.AddSingle(FY);
end;

procedure TConcatOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FMatrix, SizeOf(FMatrix));
end;

procedure TClipRectOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FRect, SizeOf(FRect));
  Hash.Add(Ord(FAntiAlias) + 2 * Ord(FOp));
end;

procedure AddRRect(var Hash: TContentHash; const R: TSkRRect);
var
  Rect: TSkRect;
  Radii: TSkRadii;
begin
  Rect := R.Rect;
  Radii := R.Radii;
  Hash.AddBytes(@Rect, SizeOf(Rect));
  Hash.AddBytes(@Radii, SizeOf(Radii));
end;

procedure TClipRRectOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  AddRRect(Hash, FRRect);
  Hash.Add(Ord(FAntiAlias) + 2 * Ord(FOp));
end;

procedure TClipPathOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  FPath.AddTo(Hash);
  Hash.Add(Ord(FAntiAlias) + 2 * Ord(FOp));
end;

procedure TDrawColorOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FColor, SizeOf(FColor));
end;

procedure TDrawRectOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FRect, SizeOf(FRect));
end;

procedure TDrawRRectOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  AddRRect(Hash, FRRect);
end;

procedure TDrawDRRectOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  AddRRect(Hash, FInner);
end;

procedure TDrawPathOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  FPath.AddTo(Hash);
end;

procedure TDrawLineOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FA, SizeOf(FA));
  Hash.AddBytes(@FB, SizeOf(FB));
end;

procedure TDrawImageRectOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(FImage.UniqueID);
  Hash.AddBytes(@FSrc, SizeOf(FSrc));
  Hash.AddBytes(@FDst, SizeOf(FDst));
  Hash.Add(Ord(FIsStrict));
end;

procedure TDrawTextOp.AddTo(var Hash: TContentHash);
var
  I: SizeInt;
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FOrigin, SizeOf(FOrigin));
  for I := 0 to High(FRuns) do
  begin
    with FRuns[I].Font do
    begin
      if Typeface.Get <> nil then
        Hash.Add(Typeface.Get.UniqueID);
      Hash.AddSingle(Size);
      Hash.AddSingle(SkewX);
      Hash.Add(Ord(Embolden) + 2 * Ord(IsOnWholePixels));
    end;
    Hash.AddBytes(Pointer(FRuns[I].Glyphs), Length(FRuns[I].Glyphs) * SizeOf(Word));
    Hash.AddBytes(Pointer(FRuns[I].Positions), Length(FRuns[I].Positions) * SizeOf(TSkPoint));
  end;
end;

procedure TDrawRecordOp.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(FRecord.Buffer.ContentHash);
  Hash.Add(Ord(FKeepsState));
end;

{ It is asked for once for each tile that the list is in, so it is kept. }
function TPaintOpBuffer.ContentHash: QWord;
var
  Hash: TContentHash;
  I: LongInt;
begin
  if not FHasHash then
  begin
    Hash := TContentHash.Start;
    for I := 0 to FCount - 1 do
      FOps[I].AddTo(Hash);
    FHash := Hash.Value;
    FHasHash := True;
  end;
  Result := FHash;
end;

{ The same steps as Raster takes for that place. }
function TDisplayItemList.HashOf(const Shown: TRect): QWord;
var
  Hash, Step: TContentHash;
  I, First, Last: LongInt;
begin
  if FHashes = nil then
  begin
    SetLength(FHashes, RectCount);
    for I := 0 to High(FHashes) do
    begin
      Step := TContentHash.Start;
      FBuffer[I].AddTo(Step);
      FHashes[I] := Step.Value;
    end;
  end;
  First := 0;
  Last := High(FHashes);
  if IsMoved then
  begin
    First := 2;
    Dec(Last);
  end;
  Hash := TContentHash.Start;
  for I := First to Last do
    if FVisualRects[I].Intersects(Shown) then
      Hash.Add(FHashes[I]);
  Result := Hash.Value;
end;

end.
