{ skia.image_filters - what can be done to a picture before it is drawn: made soft, moved, mixed
  with another, lit, and so on, one after the other. After src/effects/imagefilters/*.cpp and
  src/core/SkImageFilter.cpp of the Skia that is in Chromium 150. Copyright 2006-2013 The
  Android Open Source Project; 2011-2023 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/skia.txt.

  A filter that is nil stands for what is filtered. Those that take a crop, a rectangle outside
  of which nothing is left, take nil for none.

  What is different here:
  - no filters from SkSL, no magnifier, and none for pictures of their own;
  - what was made once is kept only while a layer is drawn. }
unit skia.image_filters;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

uses
  base.content_hash, skia.blend_mode, skia.color, skia.color_filter, skia.effect_shaders, skia.image,
  skia.image_filter_types, skia.matrix, skia.rect, skia.shader;

type
  TSkImageFilters = array of ISkImageFilter;

  { what all filters have in common }
  TSkImageFilter = class(TInterfacedObject, ISkImageFilter)
  protected
    FInputs: TSkImageFilters;
    procedure SetInputs(const A: ISkImageFilter); overload;
    procedure SetInputs(const A, B: ISkImageFilter); overload;
    function ChildOutput(Index: LongInt; const Context: TSkFilterContext): TSkFilterResult;
    function ChildInputBounds(Index: LongInt; const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect;
    function ChildOutputBounds(Index: LongInt; const Mapping: TSkFilterMapping;
      const Content: TSkMaybeBounds): TSkMaybeBounds;
    function Run(const Context: TSkFilterContext): TSkFilterResult; virtual; abstract;
    { without its inputs }
    function OwnCapability: TSkMatrixCapability; virtual;
  public
    { which kind it is, and its inputs. A kind that has more to say adds that }
    procedure AddTo(var Hash: TContentHash); virtual;
    function FilterImage(const Context: TSkFilterContext): TSkFilterResult;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; virtual;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      virtual; abstract;
    function Capability: TSkMatrixCapability;
    function AsColorFilter(out Input: ISkImageFilter): ISkColorFilter; virtual;
  end;

{ gives nothing }
function SkMakeEmptyFilter: ISkImageFilter;
function SkMakeCropFilter(const Crop: TSkRect; Mode: TSkTileMode; const Input: ISkImageFilter): ISkImageFilter;
function SkMakeBlurFilter(SigmaX, SigmaY: Single; const Input: ISkImageFilter; Crop: PSkRect = nil): ISkImageFilter;
function SkMakeColorFilterFilter(const Filter: ISkColorFilter; const Input: ISkImageFilter;
  Crop: PSkRect = nil): ISkImageFilter;
{ Outer of what Inner makes }
function SkMakeComposeFilter(const Outer, Inner: ISkImageFilter): ISkImageFilter;
function SkMakeDropShadowFilter(DX, DY, SigmaX, SigmaY: Single; const Color: TSkColor4f; OnlyShadow: Boolean;
  const Input: ISkImageFilter; Crop: PSkRect = nil): ISkImageFilter;
{ the first lies at the bottom }
function SkMakeMergeFilter(const Inputs: TSkImageFilters; Crop: PSkRect = nil): ISkImageFilter;
function SkMakeMatrixFilter(const M: TSkMatrix; const Sampling: TSkSampling;
  const Input: ISkImageFilter): ISkImageFilter;
function SkMakeOffsetFilter(DX, DY: Single; const Input: ISkImageFilter; Crop: PSkRect = nil): ISkImageFilter;
{ what is in Src, again and again within Dst }
function SkMakeTileFilter(const Src, Dst: TSkRect; const Input: ISkImageFilter): ISkImageFilter;
function SkMakeBlendFilter(Mode: TSkBlendMode; const Background, Foreground: ISkImageFilter;
  Crop: PSkRect = nil): ISkImageFilter;
{ K[0] Foreground Background + K[1] Foreground + K[2] Background + K[3]. nil if a number is none }
function SkMakeArithmeticFilter(const K: TSkFour; KeepsPremul: Boolean; const Background, Foreground: ISkImageFilter;
  Crop: PSkRect = nil): ISkImageFilter;
function SkMakeShaderFilter(const Shader: ISkShader; Dither: Boolean; Crop: PSkRect = nil): ISkImageFilter;
{ the most of the pixels round each one, or the least }
function SkMakeMorphologyFilter(IsDilate: Boolean; RadiusX, RadiusY: Single; const Input: ISkImageFilter;
  Crop: PSkRect = nil): ISkImageFilter;
{ the channels are 0 for red to 3 for alpha }
function SkMakeDisplacementFilter(ChannelX, ChannelY: LongInt; Scale: Single; const Displacement,
  Color: ISkImageFilter; Crop: PSkRect = nil): ISkImageFilter;
{ Bias in What is from 0 to 255. nil if What means nothing }
function SkMakeConvolutionFilter(const What: TSkConvolution; Mode: TSkTileMode; const Input: ISkImageFilter;
  Crop: PSkRect = nil): ISkImageFilter;
{ Color and Falloff as they are used; Direction is where a light looks to, and K how much is
  reflected. nil if What means nothing }
function SkMakeLightingFilter(const What: TSkLighting; const Input: ISkImageFilter;
  Crop: PSkRect = nil): ISkImageFilter;

implementation

uses skia.blur_engine;

{ one input }
procedure TSkImageFilter.SetInputs(const A: ISkImageFilter);
begin
  SetLength(FInputs, 1);
  FInputs[0] := A;
end;

{ two inputs }
procedure TSkImageFilter.SetInputs(const A, B: ISkImageFilter);
begin
  SetLength(FInputs, 2);
  FInputs[0] := A;
  FInputs[1] := B;
end;

{ the work of the filter, with a look into the cache first }
function TSkImageFilter.FilterImage(const Context: TSkFilterContext): TSkFilterResult;
begin
  { nothing is wanted, or the matrix is broken }
  if Context.Desired.IsEmpty64 or not Context.Mapping.ParamToLayer.IsFinite then
    Exit(Default(TSkFilterResult));
  { made before for another filter }
  if (Context.Cache <> nil) and Context.Cache.Find(Self, Context.Desired, Context.SourceNumber, Result) then
    Exit;
  Result := Run(Context);
  if Context.Cache <> nil then
    Context.Cache.Add(Self, Context.Desired, Context.SourceNumber, Result);
end;

function TSkImageFilter.ChildOutput(Index: LongInt; const Context: TSkFilterContext): TSkFilterResult;
begin
  { no input stands for what is filtered }
  if FInputs[Index] = nil then
    Result := Context.Source
  else
    Result := FInputs[Index].FilterImage(Context);
end;

function TSkImageFilter.ChildInputBounds(Index: LongInt; const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  if FInputs[Index] <> nil then
    Exit(FInputs[Index].InputLayerBounds(Mapping, Desired, Content));
  Result := Desired;
  { beyond the content there is nothing }
  if Content.IsKnown and not Result.Intersect(Content.Rect) then
    Result := TSkIRect.MakeEmpty;
end;

{ without an input it is the source itself }
function TSkImageFilter.ChildOutputBounds(Index: LongInt; const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  if FInputs[Index] = nil then
    Result := Content
  else
    Result := FInputs[Index].OutputLayerBounds(Mapping, Content);
end;

{ most filters need what is asked for and no more }
function TSkImageFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  Result := ChildInputBounds(0, Mapping, Desired, Content);
end;

{ most filters work with every matrix }
function TSkImageFilter.OwnCapability: TSkMatrixCapability;
begin
  Result := kSkCanAll;
end;

{ what the filter and all of its inputs can do }
function TSkImageFilter.Capability: TSkMatrixCapability;
var
  I: LongInt;
  OfInput: TSkMatrixCapability;
begin
  { a chain can do no more than its weakest part }
  Result := OwnCapability;
  for I := 0 to High(FInputs) do
    if FInputs[I] <> nil then
    begin
      OfInput := FInputs[I].Capability;
      if OfInput < Result then
        Result := OfInput;
    end;
end;

{ most filters are more than a change of colours }
function TSkImageFilter.AsColorFilter(out Input: ISkImageFilter): ISkColorFilter;
begin
  Input := nil;
  Result := nil;
end;

{ ---- cut off ----------------------------------------------------------------------- }

type
  { cuts, and says what is beyond the cut }
  TSkCropFilter = class(TSkImageFilter)
  private
    FCrop: TSkRect;
    FMode: TSkTileMode;
    function CropRect(const Mapping: TSkFilterMapping): TSkIRect;
    function RequiredInput(const Mapping: TSkFilterMapping; const Desired: TSkIRect): TSkIRect;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

function SkMakeCropFilter(const Crop: TSkRect; Mode: TSkTileMode; const Input: ISkImageFilter): ISkImageFilter;
var
  Made: TSkCropFilter;
begin
  { a broken rectangle is no filter }
  if not Crop.IsFinite or not Crop.IsSorted then
    Exit(nil);
  Made := TSkCropFilter.Create;
  Made.SetInputs(Input);
  Made.FCrop := Crop;
  Made.FMode := Mode;
  Result := Made;
end;

{ cut to nothing }
function SkMakeEmptyFilter: ISkImageFilter;
begin
  Result := SkMakeCropFilter(TSkRect.MakeEmpty, kSkTileDecal, nil);
end;

{ many filters have such a rectangle as an option }
function Cropped(const Filter: ISkImageFilter; Crop: PSkRect): ISkImageFilter;
begin
  if Crop = nil then
    Result := Filter
  else
    Result := SkMakeCropFilter(Crop^, kSkTileDecal, Filter);
end;

{ Src is repeated all over Dst }
function SkMakeTileFilter(const Src, Dst: TSkRect; const Input: ISkImageFilter): ISkImageFilter;
begin
  { the inner one repeats, and the outer one ends it }
  Result := SkMakeCropFilter(Dst, kSkTileDecal, SkMakeCropFilter(Src, kSkTileRepeat, Input));
end;

function TSkCropFilter.CropRect(const Mapping: TSkFilterMapping): TSkIRect;
begin
  { when the edge goes on, no pixel may be taken in part }
  if FMode = kSkTileDecal then
    Result := SkFilterRoundOut(Mapping.RectToLayer(FCrop))
  else
    Result := SkFilterRoundIn(Mapping.RectToLayer(FCrop));
end;

function TSkCropFilter.RequiredInput(const Mapping: TSkFilterMapping; const Desired: TSkIRect): TSkIRect;
begin
  Result := SkRelevantSubset(CropRect(Mapping), Desired, FMode);
end;

function TSkCropFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
begin
  { only what is needed of the input, and then cut }
  Result := ChildOutput(0, Context.WithDesired(RequiredInput(Context.Mapping, Context.Desired)))
    .ApplyCrop(Context.Desired, CropRect(Context.Mapping), FMode);
end;

function TSkCropFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  Result := ChildInputBounds(0, Mapping, RequiredInput(Mapping, Desired), Content);
end;

{ nothing goes beyond the crop, unless its edge is repeated }
function TSkCropFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
var
  Child: TSkMaybeBounds;
  Crop: TSkIRect;
begin
  { what the input fills }
  Child := ChildOutputBounds(0, Mapping, Content);
  Crop := CropRect(Mapping);
  { nothing of the input lies in it }
  if Child.IsKnown and not Crop.Intersect(Child.Rect) then
    Result := TSkMaybeBounds.Of_(TSkIRect.MakeEmpty)
  else if FMode = kSkTileDecal then
    Result := TSkMaybeBounds.Of_(Crop)
  else
    { what is repeated has no end }
    Result := TSkMaybeBounds.Unbounded;
end;

{ ---- made soft --------------------------------------------------------------------- }

type
  TSkBlurFilter = class(TSkImageFilter)
  private
    FSigmaX, FSigmaY: Single;
    function LayerSigma(const Mapping: TSkFilterMapping): TSkPoint;
    { with all that has a part in it }
    function Outset(const Mapping: TSkFilterMapping; const Bounds: TSkIRect): TSkIRect;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
    function OwnCapability: TSkMatrixCapability; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

{ how wide the blur is in both directions }
function SkMakeBlurFilter(SigmaX, SigmaY: Single; const Input: ISkImageFilter; Crop: PSkRect): ISkImageFilter;
var
  Made: TSkBlurFilter;
begin
  if not SkIsFinite(SigmaX, SigmaY) or (SigmaX < 0) or (SigmaY < 0) then
    Exit(nil);
  Made := TSkBlurFilter.Create;
  Made.SetInputs(Input);
  Made.FSigmaX := SigmaX;
  Made.FSigmaY := SigmaY;
  Result := Made;
  Result := Cropped(Result, Crop);
end;

{ it can't blur along lines that are turned }
function TSkBlurFilter.OwnCapability: TSkMatrixCapability;
begin
  { a blur is the same along both axes, so it can't be turned }
  Result := kSkCanScaleTranslate;
end;

function TSkBlurFilter.LayerSigma(const Mapping: TSkFilterMapping): TSkPoint;

  function Fit(Sigma: Single): Single;
  const
    { wider ones look alike, and the numbers would get too large }
    kMost: Single = 532;
  begin
    Result := SkMin(Sigma, kMost);
    { too weak to be seen }
    if not SkIsFinite(Result) or SkIsBlurIdentity(Result) then
      Result := 0;
  end;

begin
  { as wide as it is in the layer }
  Result := Mapping.SizeToLayer(FSigmaX, FSigmaY);
  Result.SetXY(Fit(Result.X), Fit(Result.Y));
end;

{ three times sigma is as far as it can be seen }
function TSkBlurFilter.Outset(const Mapping: TSkFilterMapping; const Bounds: TSkIRect): TSkIRect;
var
  Sigma: TSkPoint;
begin
  Sigma := LayerSigma(Mapping);
  Result := Bounds.MakeOutset(SkFilterCeil(3 * Sigma.X), SkFilterCeil(3 * Sigma.Y));
end;

function TSkBlurFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  Sigma: TSkPoint;
begin
  { pixels further away have a part in it too }
  Result := ChildOutput(0, Context.WithDesired(Outset(Context.Mapping, Context.Desired)));
  Sigma := LayerSigma(Context.Mapping);
  { without a blur the input is the result }
  if (Sigma.X <> 0) or (Sigma.Y <> 0) then
    Result := Result.Blur(Context.Desired, Sigma.X, Sigma.Y);
end;

function TSkBlurFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  Result := ChildInputBounds(0, Mapping, Outset(Mapping, Desired), Content);
end;

function TSkBlurFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  Result := ChildOutputBounds(0, Mapping, Content);
  { a soft edge goes further than the shape }
  if Result.IsKnown then
    Result.Rect := Outset(Mapping, Result.Rect);
end;

{ ---- other colours ----------------------------------------------------------------- }

type
  TSkColorFilterFilter = class(TSkImageFilter)
  private
    FFilter: ISkColorFilter;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
    function AsColorFilter(out Input: ISkImageFilter): ISkColorFilter; override;
  end;

{ changes the colour of each pixel by itself }
function SkMakeColorFilterFilter(const Filter: ISkColorFilter; const Input: ISkImageFilter;
  Crop: PSkRect): ISkImageFilter;
var
  Made: TSkColorFilterFilter;
  Inner: ISkColorFilter;
  InnerInput: ISkImageFilter;
begin
  { no colours to change, so only the crop is left }
  if Filter = nil then
    Exit(Cropped(Input, Crop));
  Made := TSkColorFilterFilter.Create;
  Result := Made;
  Made.FFilter := Filter;
  Made.SetInputs(Input);
  { two after each other become one }
  if Input <> nil then
  begin
    { the input is such a filter too }
    Inner := Input.AsColorFilter(InnerInput);
    if Inner <> nil then
    begin
      Made.FFilter := SkComposeColorFilters(Filter, Inner);
      Made.SetInputs(InnerInput);
    end;
  end;
  Result := Cropped(Result, Crop);
end;

{ done while drawing, without a pass of its own }
function TSkColorFilterFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
begin
  Result := ChildOutput(0, Context).ApplyColorFilter(Context.Desired, FFilter);
end;

{ it may colour what was transparent }
function TSkColorFilterFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  { even empty places get a colour }
  if SkFilterAffectsTransparentBlack(FFilter) then
    Result := TSkMaybeBounds.Unbounded
  else
    Result := ChildOutputBounds(0, Mapping, Content);
end;

function TSkColorFilterFilter.AsColorFilter(out Input: ISkImageFilter): ISkColorFilter;
begin
  Input := FInputs[0];
  Result := FFilter;
end;

{ ---- one after the other ----------------------------------------------------------- }

type
  { the outer one is input 0 }
  TSkComposeFilter = class(TSkImageFilter)
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  public
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

function SkMakeComposeFilter(const Outer, Inner: ISkImageFilter): ISkImageFilter;
var
  Made: TSkComposeFilter;
begin
  { with only one there is nothing to put together }
  if Outer = nil then
    Exit(Inner);
  if Inner = nil then
    Exit(Outer);
  Made := TSkComposeFilter.Create;
  Made.SetInputs(Outer, Inner);
  Result := Made;
end;

{ the inner one is done first }
function TSkComposeFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  InnerBounds: TSkMaybeBounds;
  Needed: TSkIRect;
begin
  { how far the inner one goes, then what the outer one needs of that }
  InnerBounds := ChildOutputBounds(1, Context.Mapping, TSkMaybeBounds.Of_(Context.Source.LayerBounds));
  Needed := ChildInputBounds(0, Context.Mapping, Context.Desired, InnerBounds);
  { the result of the inner one is the source of the outer one }
  Result := ChildOutput(0, Context.WithSource(ChildOutput(1, Context.WithDesired(Needed))));
end;

{ asks the outer one what it needs, and then the inner one }
function TSkComposeFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
var
  OfInner: TSkMaybeBounds;
begin
  OfInner := TSkMaybeBounds.Unbounded;
  if Content.IsKnown then
    OfInner := ChildOutputBounds(1, Mapping, Content);
  Result := ChildInputBounds(1, Mapping, ChildInputBounds(0, Mapping, Desired, OfInner), Content);
end;

{ the bounds go through both }
function TSkComposeFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  Result := ChildOutputBounds(0, Mapping, ChildOutputBounds(1, Mapping, Content));
end;

type
  TSkMergeFilter = class(TSkImageFilter)
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  public
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

{ any number of inputs, the first one at the bottom }
function SkMakeMergeFilter(const Inputs: TSkImageFilters; Crop: PSkRect): ISkImageFilter;
var
  Made: TSkMergeFilter;
begin
  { nothing to put on each other }
  if Length(Inputs) = 0 then
    Exit(SkMakeEmptyFilter);
  Made := TSkMergeFilter.Create;
  Made.FInputs := Copy(Inputs);
  Result := Made;
  Result := Cropped(Result, Crop);
end;

function TSkMergeFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  I: LongInt;
  Results: TSkFilterResults;
begin
  { all of them, and then one over the other }
  SetLength(Results, Length(FInputs));
  for I := 0 to High(FInputs) do
    Results[I] := ChildOutput(I, Context);
  Result := SkMergeFilterResults(Results, Context.Desired);
end;

function TSkMergeFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
var
  I: LongInt;
begin
  Result := TSkIRect.MakeEmpty;
  { what any of them needs }
  for I := 0 to High(FInputs) do
    Result.Join(ChildInputBounds(I, Mapping, Desired, Content));
end;

function TSkMergeFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
var
  I: LongInt;
  OfOne: TSkMaybeBounds;
begin
  Result := TSkMaybeBounds.Of_(TSkIRect.MakeEmpty);
  { as large as all of them together }
  for I := 0 to High(FInputs) do
  begin
    OfOne := ChildOutputBounds(I, Mapping, Content);
    { one without an end makes all of it endless }
    if not OfOne.IsKnown then
      Exit(OfOne);
    Result.Rect.Join(OfOne.Rect);
  end;
end;

{ ---- elsewhere --------------------------------------------------------------------- }

type
  TSkMatrixFilter = class(TSkImageFilter)
  private
    FMatrix: TSkMatrix;
    FSampling: TSkSampling;
    function RequiredInput(const Mapping: TSkFilterMapping; const Desired: TSkIRect): TSkIRect;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

{ moves, turns or scales }
function SkMakeMatrixFilter(const M: TSkMatrix; const Sampling: TSkSampling;
  const Input: ISkImageFilter): ISkImageFilter;
var
  Made: TSkMatrixFilter;
  Unused: TSkMatrix;
begin
  { a flat picture can't be seen }
  if not M.Invert(Unused) then
    Exit(nil);
  Made := TSkMatrixFilter.Create;
  Made.SetInputs(Input);
  Made.FMatrix := M;
  Made.FSampling := Sampling;
  Result := Made;
end;

{ a move by whole pixels needs no mixing }
function SkMakeOffsetFilter(DX, DY: Single; const Input: ISkImageFilter; Crop: PSkRect): ISkImageFilter;
begin
  Result := Cropped(SkMakeMatrixFilter(TSkMatrix.Translate(DX, DY), TSkSampling.Make(kSkFilterNearest), Input), Crop);
end;

{ a copy that is moved, blurred and has one colour }
function SkMakeDropShadowFilter(DX, DY, SigmaX, SigmaY: Single; const Color: TSkColor4f; OnlyShadow: Boolean;
  const Input: ISkImageFilter; Crop: PSkRect): ISkImageFilter;
var
  Both: TSkImageFilters;
begin
  { the shape made soft, in one colour, and moved }
  Result := SkMakeBlurFilter(SigmaX, SigmaY, Input);
  Result := SkMakeColorFilterFilter(SkMakeBlendColorFilter(Color, kSkBlendSrcIn), Result);
  Result := SkMakeMatrixFilter(TSkMatrix.Translate(DX, DY), SkDefaultFilterSampling, Result);
  { the picture itself lies on top of its shadow }
  if not OnlyShadow then
  begin
    SetLength(Both, 2);
    Both[0] := Result;
    Both[1] := Input;
    Result := SkMakeMergeFilter(Both);
  end;
  Result := Cropped(Result, Crop);
end;

function TSkMatrixFilter.RequiredInput(const Mapping: TSkFilterMapping; const Desired: TSkIRect): TSkIRect;
begin
  { one pixel more, as neighbours are mixed in }
  if SkInverseMapFilterRect(Mapping.MatrixToLayer(FMatrix), Desired, Result) and not FSampling.IsNearest then
    Result.Outset(1, 1);
end;

function TSkMatrixFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
begin
  { joined with other matrices, and done while drawing }
  Result := ChildOutput(0, Context.WithDesired(RequiredInput(Context.Mapping, Context.Desired)))
    .ApplyTransform(Context.Desired, Context.Mapping.MatrixToLayer(FMatrix), FSampling);
end;

function TSkMatrixFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  Result := ChildInputBounds(0, Mapping, RequiredInput(Mapping, Desired), Content);
end;

function TSkMatrixFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  Result := ChildOutputBounds(0, Mapping, Content);
  { the matrix moves the bounds as well }
  if Result.IsKnown then
    Result.Rect := SkMapFilterRect(Result.Rect, Mapping.MatrixToLayer(FMatrix));
end;

{ ---- two together ------------------------------------------------------------------ }

type
  { the background is input 0 }
  TSkBlendFilter = class(TSkImageFilter)
  private
    FMode: TSkBlendMode;
    FIsArithmetic, FKeepsPremul: Boolean;
    FK: TSkFour;
    { a colour from two colours }
    function BlendShader(Background, Foreground: ISkShader): ISkShader;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

const
  { where nothing is drawn, what is there stays }
  kKeepsDst = [kSkBlendDst, kSkBlendSrcOver, kSkBlendDstOver, kSkBlendDstOut, kSkBlendSrcATop, kSkBlendXor,
    kSkBlendPlus, kSkBlendScreen];
  { where nothing is there, what is drawn shows }
  kKeepsSrc = [kSkBlendSrc, kSkBlendSrcOver, kSkBlendDstOver, kSkBlendSrcOut, kSkBlendDstATop, kSkBlendXor,
    kSkBlendPlus, kSkBlendScreen];

function MakeBlend(Mode: TSkBlendMode; IsArithmetic: Boolean; const K: TSkFour; KeepsPremul: Boolean; const Background,
  Foreground: ISkImageFilter; Crop: PSkRect): ISkImageFilter;
var
  Made: TSkBlendFilter;
begin
  { these need only one of both, or none }
  if not IsArithmetic then
    case Mode of
      { only the upper one }
      kSkBlendSrc: Exit(Cropped(Foreground, Crop));
      { only the lower one }
      kSkBlendDst: Exit(Cropped(Background, Crop));
      { neither of them }
      kSkBlendClear: Exit(SkMakeEmptyFilter);
    end;
  Made := TSkBlendFilter.Create;
  Made.SetInputs(Background, Foreground);
  Made.FMode := Mode;
  Made.FIsArithmetic := IsArithmetic;
  Made.FK := K;
  Made.FKeepsPremul := KeepsPremul;
  Result := Made;
  Result := Cropped(Result, Crop);
end;

{ with one of the usual modes }
function SkMakeBlendFilter(Mode: TSkBlendMode; const Background, Foreground: ISkImageFilter;
  Crop: PSkRect): ISkImageFilter;
begin
  Result := MakeBlend(Mode, False, Default(TSkFour), False, Background, Foreground, Crop);
end;

{ k1 to k4 of feComposite }
function SkMakeArithmeticFilter(const K: TSkFour; KeepsPremul: Boolean; const Background, Foreground: ISkImageFilter;
  Crop: PSkRect): ISkImageFilter;
var
  I: LongInt;

  function IsNearly(A, B: Single): Boolean;
  begin
    { whether it is as good as one of the simple modes }
    Result := SkNearlyZero(K[0]) and SkNearlyEqual(K[1], A) and SkNearlyEqual(K[2], B) and SkNearlyZero(K[3]);
  end;

begin
  { a broken number is no filter }
  for I := 0 to 3 do
    if not SkIsFinite(K[I]) then
      Exit(nil);
  { numbers that stand for a simple mode }
  if IsNearly(1, 0) then
    Result := SkMakeBlendFilter(kSkBlendSrc, Background, Foreground, Crop)
  else if IsNearly(0, 1) then
    Result := SkMakeBlendFilter(kSkBlendDst, Background, Foreground, Crop)
  else if IsNearly(0, 0) then
    Result := SkMakeBlendFilter(kSkBlendClear, Background, Foreground, Crop)
  else
    Result := MakeBlend(kSkBlendSrcOver, True, K, KeepsPremul, Background, Foreground, Crop);
end;

function TSkBlendFilter.BlendShader(Background, Foreground: ISkShader): ISkShader;
begin
  { nothing on both sides gives nothing, unless a number is added }
  if (Background = nil) and (Foreground = nil) and not (FIsArithmetic and (FK[3] <> 0)) then
    Exit(nil);
  if not FIsArithmetic then
  begin
    if (Foreground = nil) and (Background <> nil) and (FMode in kKeepsDst) then
      Exit(Background);
    if (Background = nil) and (Foreground <> nil) and (FMode in kKeepsSrc) then
      Exit(Foreground);
  end;
  { a missing side is transparent }
  if Background = nil then
    Background := SkMakeColorShader(TSkColor4f.Create(0, 0, 0, 0));
  if Foreground = nil then
    Foreground := SkMakeColorShader(TSkColor4f.Create(0, 0, 0, 0));
  if FIsArithmetic then
    Result := SkMakeArithmeticShader(FK, FKeepsPremul, Background, Foreground)
  else
    Result := SkMakeBlendShader(FMode, Background, Foreground);
end;

{ both inputs are drawn as shaders into a new picture }
function TSkBlendFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  Most: TSkMaybeBounds;
  Needed: TSkIRect;
  Background, Foreground: TSkFilterResult;
  Under, Over: ISkShader;
begin
  { how far the result can go at all }
  Most := OutputLayerBounds(Context.Mapping, TSkMaybeBounds.Of_(Context.Source.LayerBounds));
  Needed := Context.Desired;
  if Most.IsKnown then
  begin
    Needed := Most.Rect;
    if not Needed.Intersect(Context.Desired) then
      Exit(Default(TSkFilterResult));
  end;
  { both for the same place, and then mixed }
  Background := ChildOutput(0, Context.WithDesired(Needed));
  Foreground := ChildOutput(1, Context.WithDesired(Needed));
  { as colours for each place }
  Under := Background.AsShader(SkDefaultFilterSampling, False, False, Needed);
  Over := Foreground.AsShader(SkDefaultFilterSampling, False, False, Needed);
  Result := SkDrawFilterShader(BlendShader(Under, Over), Needed);
end;

function TSkBlendFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
var
  Needed: TSkIRect;
  Most: TSkMaybeBounds;
begin
  { how much of the inputs is needed }
  Needed := Desired;
  { no more than where something can be seen }
  if Content.IsKnown then
  begin
    Most := OutputLayerBounds(Mapping, Content);
    if Most.IsKnown then
    begin
      Needed := Most.Rect;
      if not Needed.Intersect(Desired) then
        Exit(TSkIRect.MakeEmpty);
    end;
  end;
  { the same for both }
  Result := ChildInputBounds(0, Mapping, Needed, Content);
  Result.Join(ChildInputBounds(1, Mapping, Needed, Content));
end;

{ how far the result can go }
function TSkBlendFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
var
  { nothing is outside of the foreground, or of the background }
  OnlyWithinForeground, OnlyWithinBackground: Boolean;
  Background, Foreground: TSkMaybeBounds;
begin
  if FIsArithmetic then
  begin
    { a number that is added is seen everywhere }
    if FK[3] <> 0 then
      Exit(TSkMaybeBounds.Unbounded);
    { without the upper one there is nothing }
    OnlyWithinForeground := FK[2] = 0;
    { without the lower one there is nothing }
    OnlyWithinBackground := FK[1] = 0;
  end
  else
  begin
    { modes that need something above }
    OnlyWithinForeground := FMode in [kSkBlendClear, kSkBlendSrc, kSkBlendSrcIn, kSkBlendDstIn, kSkBlendSrcOut,
      kSkBlendDstATop, kSkBlendModulate];
    { modes that need something below }
    OnlyWithinBackground := FMode in [kSkBlendClear, kSkBlendDst, kSkBlendSrcIn, kSkBlendDstIn, kSkBlendDstOut,
      kSkBlendSrcATop, kSkBlendModulate];
  end;
  Foreground := ChildOutputBounds(1, Mapping, Content);
  Background := ChildOutputBounds(0, Mapping, Content);
  if OnlyWithinForeground then
  begin
    { only where both of them are }
    if OnlyWithinBackground then
      if not Foreground.IsKnown then
        Foreground := Background
      else if Background.IsKnown and not Foreground.Rect.Intersect(Background.Rect) then
        Foreground.Rect := TSkIRect.MakeEmpty;
    Exit(Foreground);
  end;
  { wherever one of them is }
  if not OnlyWithinBackground then
    if Foreground.IsKnown and Background.IsKnown then
      Background.Rect.Join(Foreground.Rect)
    else
      Background := TSkMaybeBounds.Unbounded;
  Result := Background;
end;

{ ---- from nothing ------------------------------------------------------------------ }

type
  { a filter without an input }
  TSkShaderFilter = class(TSkImageFilter)
  private
    FShader: ISkShader;
    FDither: Boolean;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

{ for feFlood, feTurbulence and feImage }
function SkMakeShaderFilter(const Shader: ISkShader; Dither: Boolean; Crop: PSkRect): ISkImageFilter;
var
  Made: TSkShaderFilter;
begin
  { no shader draws nothing }
  if Shader = nil then
    Exit(SkMakeEmptyFilter);
  Made := TSkShaderFilter.Create;
  Made.FShader := Shader;
  Made.FDither := Dither;
  Result := Made;
  Result := Cropped(Result, Crop);
end;

{ the shader fills all that is asked for }
function TSkShaderFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
begin
  Result := SkFilterResultOfShader(Context, FShader, FDither);
end;

{ it needs nothing from the source }
function TSkShaderFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  { it needs nothing from before }
  Result := TSkIRect.MakeEmpty;
end;

function TSkShaderFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  Result := TSkMaybeBounds.Unbounded;
end;

{ ---- thicker and thinner ----------------------------------------------------------- }

type
  TSkMorphologyFilter = class(TSkImageFilter)
  private
    FIsDilate: Boolean;
    FRadiusX, FRadiusY: Single;
    { the radius in pixels of the layer }
    procedure FindRadii(const Mapping: TSkFilterMapping; out X, Y: LongInt);
    function RequiredInput(const Mapping: TSkFilterMapping; const Desired: TSkIRect): TSkIRect;
    function OutputBounds(const Mapping: TSkFilterMapping; const Bounds: TSkIRect): TSkIRect;
    function Pass(const Input: TSkFilterResult; const Desired: TSkIRect; IsVertical: Boolean;
      Radius: LongInt): TSkFilterResult;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
    function OwnCapability: TSkMatrixCapability; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

{ for shapes that get thicker or thinner }
function SkMakeMorphologyFilter(IsDilate: Boolean; RadiusX, RadiusY: Single; const Input: ISkImageFilter;
  Crop: PSkRect): ISkImageFilter;
var
  Made: TSkMorphologyFilter;
begin
  { a radius can't be less than nothing }
  if (RadiusX < 0) or (RadiusY < 0) then
    Exit(nil);
  { with a radius of 0 only the crop is left }
  Result := Input;
  if (RadiusX > 0) or (RadiusY > 0) then
  begin
    Made := TSkMorphologyFilter.Create;
    Made.SetInputs(Input);
    Made.FIsDilate := IsDilate;
    Made.FRadiusX := RadiusX;
    Made.FRadiusY := RadiusY;
    Result := Made;
  end;
  Result := Cropped(Result, Crop);
end;

{ it works along rows and columns only }
function TSkMorphologyFilter.OwnCapability: TSkMatrixCapability;
begin
  Result := kSkCanScaleTranslate;
end;

procedure TSkMorphologyFilter.FindRadii(const Mapping: TSkFilterMapping; out X, Y: LongInt);
const
  { more would take very long }
  kMost = 256;
var
  Size: TSkPoint;
begin
  { the matrix may make it larger }
  Size := Mapping.SizeToLayer(FRadiusX, FRadiusY);
  X := SkMin(SkRoundToInt(Size.X), kMost);
  Y := SkMin(SkRoundToInt(Size.Y), kMost);
end;

{ all pixels that can reach the result }
function TSkMorphologyFilter.RequiredInput(const Mapping: TSkFilterMapping; const Desired: TSkIRect): TSkIRect;
var
  X, Y: LongInt;
begin
  FindRadii(Mapping, X, Y);
  Result := Desired.MakeOutset(X, Y);
end;

function TSkMorphologyFilter.OutputBounds(const Mapping: TSkFilterMapping; const Bounds: TSkIRect): TSkIRect;
var
  X, Y: LongInt;
begin
  FindRadii(Mapping, X, Y);
  { shapes get thicker, or thinner }
  if FIsDilate then
    Result := Bounds.MakeOutset(X, Y)
  else
    Result := Bounds.MakeOutset(-X, -Y);
end;

{ one direction, in several steps if the radius is large }
function TSkMorphologyFilter.Pass(const Input: TSkFilterResult; const Desired: TSkIRect; IsVertical: Boolean;
  Radius: LongInt): TSkFilterResult;
const
  kMaxLinearRadius = 14;
var
  Sampled, Output: TSkIRect;
  Applied, Step: LongInt;
  Shader: ISkShader;

  function Outset(const R: TSkIRect; By: LongInt): TSkIRect;
  begin
    { one direction at a time }
    if IsVertical then
      Result := R.MakeOutset(0, By)
    else
      Result := R.MakeOutset(By, 0);
  end;

begin
  Result := Input;
  Sampled := Outset(Desired, Radius);
  Applied := 0;
  { each step doubles what was reached }
  while Applied < Radius do
  begin
    if Result.IsEmpty then
      Exit;
    { first all pixels up to 14 away, then twice as far with each step }
    if Applied = 0 then
      Step := SkMin(kMaxLinearRadius, Radius)
    else
      Step := SkMin(Radius - Applied, Applied);
    Output := Desired;
    { the steps after this one need more than the result }
    if Applied + Step < Radius then
      Output := Outset(Sampled, -Step);
    Shader := Result.AsShader(SkDefaultFilterSampling, False, True, Sampled);
    if Applied = 0 then
      { looks at every pixel within the first few }
      Shader := SkMakeLinearMorphologyShader(Shader, FIsDilate, IsVertical, Step)
    else
      { later ones need only two pixels, as the rest is known }
      Shader := SkMakeSparseMorphologyShader(Shader, FIsDilate, IsVertical, Step);
    Result := SkDrawFilterShader(Shader, Output);
    Sampled := Output;
    Inc(Applied, Step);
  end;
end;

function TSkMorphologyFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  Most: TSkIRect;
  X, Y: LongInt;
begin
  Result := ChildOutput(0, Context.WithDesired(RequiredInput(Context.Mapping, Context.Desired)));
  { how far it can go }
  Most := OutputBounds(Context.Mapping, Result.LayerBounds);
  if not Most.Intersect(Context.Desired) then
    Exit(Default(TSkFilterResult));
  FindRadii(Context.Mapping, X, Y);
  { sideways first, with the rows that the second pass needs }
  Result := Pass(Result, Most.MakeOutset(0, Y), False, X);
  { then up and down }
  Result := Pass(Result, Most, True, Y);
end;

function TSkMorphologyFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  Result := ChildInputBounds(0, Mapping, RequiredInput(Mapping, Desired), Content);
end;

function TSkMorphologyFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  Result := ChildOutputBounds(0, Mapping, Content);
  if Result.IsKnown then
    Result.Rect := OutputBounds(Mapping, Result.Rect);
end;

{ ---- moved by the colours of another ----------------------------------------------- }

type
  { what displaces is input 0 }
  TSkDisplacementFilter = class(TSkImageFilter)
  private
    FChannelX, FChannelY: LongInt;
    FScale: Single;
    function Outset(const Mapping: TSkFilterMapping; const Bounds: TSkIRect): TSkIRect;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
    function OwnCapability: TSkMatrixCapability; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

{ each pixel comes from a place that another picture names }
function SkMakeDisplacementFilter(ChannelX, ChannelY: LongInt; Scale: Single; const Displacement,
  Color: ISkImageFilter; Crop: PSkRect): ISkImageFilter;
var
  Made: TSkDisplacementFilter;
begin
  if not SkIsFinite(Scale) then
    Exit(nil);
  Made := TSkDisplacementFilter.Create;
  Made.SetInputs(Displacement, Color);
  Made.FChannelX := ChannelX;
  Made.FChannelY := ChannelY;
  Made.FScale := Scale;
  Result := Made;
  Result := Cropped(Result, Crop);
end;

function TSkDisplacementFilter.OwnCapability: TSkMatrixCapability;
begin
  Result := kSkCanScaleTranslate;
end;

{ how far away a pixel can come from }
function TSkDisplacementFilter.Outset(const Mapping: TSkFilterMapping; const Bounds: TSkIRect): TSkIRect;
var
  Size: TSkPoint;
begin
  { half of the scale to either side is the most it can move }
  Size := Mapping.SizeToLayer(Single(0.5) * FScale, Single(0.5) * FScale);
  Result := Bounds.MakeOutset(SkFilterCeil(Size.X), SkFilterCeil(Size.Y));
end;

function TSkDisplacementFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  Needed, Output: TSkIRect;
  Color, Displacement: TSkFilterResult;
  Scale: TSkPoint;
  Nearest: TSkSampling;
  Map, Colors: ISkShader;
begin
  { the map decides, and the colours move }
  Result := Default(TSkFilterResult);
  Needed := Outset(Context.Mapping, Context.Desired);
  Color := ChildOutput(1, Context.WithDesired(Needed));
  { no colours, so nothing can be moved }
  if Color.IsEmpty then
    Exit;
  Output := Outset(Context.Mapping, Color.LayerBounds);
  if not Output.Intersect(Context.Desired) then
    Exit;
  Displacement := ChildOutput(0, Context.WithDesired(Output));
  Scale := Context.Mapping.VectorToLayer(FScale, FScale);
  Nearest := TSkSampling.Make(kSkFilterNearest);
  { without a map all is moved by the same amount }
  if Displacement.IsEmpty then
    Exit(Color.ApplyTransform(Context.Desired, TSkMatrix.Translate(Single(-0.5) * Scale.X, Single(-0.5) * Scale.Y),
      Nearest));
  Map := Displacement.AsShader(SkDefaultFilterSampling, False, False, Output);
  Colors := Color.AsShader(Nearest, True, False, Needed);
  Result := SkDrawFilterShader(SkMakeDisplacementShader(Map, Colors, Scale.X, Scale.Y, FChannelX, FChannelY), Output);
end;

function TSkDisplacementFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  { the colours may come from further away, the map does not }
  Result := ChildInputBounds(1, Mapping, Outset(Mapping, Desired), Content);
  Result.Join(ChildInputBounds(0, Mapping, Desired, Content));
end;

function TSkDisplacementFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  Result := ChildOutputBounds(1, Mapping, Content);
  if Result.IsKnown then
    Result.Rect := Outset(Mapping, Result.Rect);
end;

{ ---- mixed with what is round it --------------------------------------------------- }

type
  TSkConvolutionFilter = class(TSkImageFilter)
  private
    FWhat: TSkConvolution;
    { what counts for the pixels of Bounds, and for which pixels those of Bounds count }
    function Sampled(const Bounds: TSkIRect): TSkIRect;
    function Affected(const Bounds: TSkIRect): TSkIRect;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
    function OwnCapability: TSkMatrixCapability; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

{ larger ones are kept with one byte for each number }
procedure RoundKernel(var Kernel: TSkSingles);
const
  kMaxExact = 28;
var
  I: LongInt;
  Least, Most, Range: Single;
begin
  if Length(Kernel) < kMaxExact then
    Exit;
  { the smallest and the largest number }
  Least := Kernel[0];
  Most := Kernel[0];
  for I := 1 to High(Kernel) do
  begin
    Least := SkMin(Least, Kernel[I]);
    Most := SkMax(Most, Kernel[I]);
  end;
  Range := Most - Least;
  { all the same, and nothing may be divided by 0 }
  if SkNearlyZero(Range) then
    Range := 1;
  { to one of 256 steps and back, so that the result is the same as there }
  for I := 0 to High(Kernel) do
    Kernel[I] := Single(Single(SkRoundToInt(Single(255 * Single(Kernel[I] - Least)) / Range) * Single(1 / 255))
      * Range) + Least;
end;

function SkMakeConvolutionFilter(const What: TSkConvolution; Mode: TSkTileMode; const Input: ISkImageFilter;
  Crop: PSkRect): ISkImageFilter;
const
  kLargestKernel = 256;
var
  Made: TSkConvolutionFilter;
begin
  { sizes and places that do not fit together }
  if (What.Width < 1) or (What.Height < 1) or (Int64(What.Width) * What.Height > kLargestKernel) or
    (Length(What.Kernel) < What.Width * What.Height) or (What.OffsetX < 0) or (What.OffsetX >= What.Width) or
    (What.OffsetY < 0) or (What.OffsetY >= What.Height) then
    Exit(nil);
  Result := Input;
  { what is beside the crop goes on as the mode says }
  if (Crop <> nil) and (Mode <> kSkTileDecal) then
    Result := SkMakeCropFilter(Crop^, Mode, Result);
  Made := TSkConvolutionFilter.Create;
  Made.SetInputs(Result);
  Made.FWhat := What;
  { a copy, as the caller may change its own }
  Made.FWhat.Kernel := Copy(What.Kernel, 0, What.Width * What.Height);
  RoundKernel(Made.FWhat.Kernel);
  Made.FWhat.Bias := What.Bias / 255;
  Result := Made;
  Result := Cropped(Result, Crop);
end;

{ its numbers are pixels, so the picture must not be turned }
function TSkConvolutionFilter.OwnCapability: TSkMatrixCapability;
begin
  Result := kSkCanScaleTranslate;
end;

{ the pixels that are read for Bounds }
function TSkConvolutionFilter.Sampled(const Bounds: TSkIRect): TSkIRect;
begin
  { as far as the numbers reach around each pixel }
  Result := TSkIRect.MakeLTRB(Bounds.Left - FWhat.OffsetX, Bounds.Top - FWhat.OffsetY,
    Bounds.Right + FWhat.Width - FWhat.OffsetX - 1, Bounds.Bottom + FWhat.Height - FWhat.OffsetY - 1);
end;

{ the pixels that change if Bounds has something in it }
function TSkConvolutionFilter.Affected(const Bounds: TSkIRect): TSkIRect;
begin
  Result := TSkIRect.MakeLTRB(Bounds.Left + FWhat.OffsetX - FWhat.Width + 1,
    Bounds.Top + FWhat.OffsetY - FWhat.Height + 1, Bounds.Right + FWhat.OffsetX, Bounds.Bottom + FWhat.OffsetY);
end;

function TSkConvolutionFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  Output: TSkIRect;
  Shader: ISkShader;
begin
  { more than asked for, as neighbours are read }
  Result := ChildOutput(0, Context.WithDesired(Sampled(Context.Desired)));
  Output := Context.Desired;
  { empty places stay empty, so it ends where the picture does }
  if not FWhat.WithAlpha or (FWhat.Bias = 0) then
  begin
    Output := Affected(Result.LayerBounds);
    if not Output.Intersect(Context.Desired) then
      Exit(Default(TSkFilterResult));
  end;
  { what is not there counts as empty }
  Shader := Result.AsShader(SkDefaultFilterSampling, False, True, Sampled(Output));
  Result := SkDrawFilterShader(SkMakeConvolutionShader(Shader, FWhat), Output);
end;

function TSkConvolutionFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  Result := ChildInputBounds(0, Mapping, Sampled(Desired), Content);
end;

function TSkConvolutionFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  { Bias alone fills everything }
  if FWhat.WithAlpha and (FWhat.Bias <> 0) then
    Exit(TSkMaybeBounds.Unbounded);
  Result := ChildOutputBounds(0, Mapping, Content);
  if Result.IsKnown then
    Result.Rect := Affected(Result.Rect);
end;

{ ---- lit --------------------------------------------------------------------------- }

type
  TSkLightingFilter = class(TSkImageFilter)
  private
    FWhat: TSkLighting;
  protected
    function Run(const Context: TSkFilterContext): TSkFilterResult; override;
    function OwnCapability: TSkMatrixCapability; override;
  public
    procedure AddTo(var Hash: TContentHash); override;
    function InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
      const Content: TSkMaybeBounds): TSkIRect; override;
    function OutputLayerBounds(const Mapping: TSkFilterMapping; const Content: TSkMaybeBounds): TSkMaybeBounds;
      override;
  end;

{ light from one side, as if alpha were a height }
function SkMakeLightingFilter(const What: TSkLighting; const Input: ISkImageFilter; Crop: PSkRect): ISkImageFilter;
var
  Made: TSkLightingFilter;
  I: LongInt;
begin
  { broken numbers are no light }
  for I := 0 to 2 do
    if not SkIsFinite(What.Color[I]) or (What.Color[I] < 0) then
      Exit(nil);
  if not SkIsFinite(What.Shininess, What.Depth) or not SkIsFinite(What.Location.X, What.Location.Y) or
    not SkIsFinite(What.Location.Z, What.Falloff) or not SkIsFinite(What.Direction.X, What.Direction.Y) or
    not SkIsFinite(What.Direction.Z, What.CosCutoff) or (What.CosCutoff < -1) or (What.CosCutoff > 1) then
    Exit(nil);
  Made := TSkLightingFilter.Create;
  { the edge must not look like a step }
  Made.SetInputs(Cropped(Input, Crop));
  Made.FWhat := What;
  Result := Made;
  Result := Cropped(Result, Crop);
end;

{ lamps have places, which can't be turned here }
function TSkLightingFilter.OwnCapability: TSkMatrixCapability;
begin
  Result := kSkCanScaleTranslate;
end;

function TSkLightingFilter.Run(const Context: TSkFilterContext): TSkFilterResult;
var
  What: TSkLighting;
  Needed, Clamped, Input, Output: TSkIRect;
  P: TSkPoint;
  Long: Single;
  Shader: ISkShader;

  { depth has only one scale for both directions }
  function Height(Z: Single): Single;
  var
    V: TSkPoint;
  begin
    { there is no third direction in the layer, so the mean of both is taken }
    V := Context.Mapping.VectorToLayer(Z, Z);
    Result := SkMidpoint(V.X, V.Y);
  end;

  { where the picture ends its edge goes on, but not where it is only not asked for }
  function EdgeClamp(Actual, Requested, Edge: LongInt): LongInt;
  begin
    if Actual = Edge then
      Result := Edge
    else
      Result := Requested;
  end;

begin
  { all in the numbers of the layer }
  What := FWhat;
  What.Depth := Height(FWhat.Depth);
  P := Context.Mapping.PointToLayer(TSkPoint.Make(FWhat.Location.X, FWhat.Location.Y));
  What.Location := TSkPoint3.Make(P.X, P.Y, Height(FWhat.Location.Z));
  P := Context.Mapping.VectorToLayer(FWhat.Direction.X, FWhat.Direction.Y);
  What.Direction := TSkPoint3.Make(P.X, P.Y, Height(FWhat.Direction.Z));
  { the direction made as long as 1 }
  Long := Sqrt(Single(Single(Single(What.Direction.X * What.Direction.X) + Single(What.Direction.Y * What.Direction.Y))
    + Single(What.Direction.Z * What.Direction.Z)));
  if Long <> 0 then
    Long := Single(1) / Long;
  What.Direction := TSkPoint3.Make(Long * What.Direction.X, Long * What.Direction.Y, Long * What.Direction.Z);
  { the eight pixels around each one }
  Needed := Context.Desired.MakeOutset(1, 1);
  Result := ChildOutput(0, Context.WithDesired(Needed));
  Clamped := Needed;
  Input := Result.LayerBounds;
  Output := Context.Desired;
  if Input.IsEmpty or not Input.Contains(Needed) then
    Clamped := TSkIRect.MakeLTRB(EdgeClamp(Input.Left, Needed.Left, Output.Left),
      EdgeClamp(Input.Top, Needed.Top, Output.Top), EdgeClamp(Input.Right, Needed.Right, Output.Right),
      EdgeClamp(Input.Bottom, Needed.Bottom, Output.Bottom));
  Shader := Result.AsShader(SkDefaultFilterSampling, False, True, Clamped);
  { first which way the surface looks, and then the light on it }
  Shader := SkMakeNormalShader(Shader, TSkRect.Make(Clamped).MakeInset(0.5, 0.5), What.Depth);
  Result := SkDrawFilterShader(SkMakeLightingShader(Shader, What), Output);
end;

function TSkLightingFilter.InputLayerBounds(const Mapping: TSkFilterMapping; const Desired: TSkIRect;
  const Content: TSkMaybeBounds): TSkIRect;
begin
  Result := ChildInputBounds(0, Mapping, Desired.MakeOutset(1, 1), Content);
end;

function TSkLightingFilter.OutputLayerBounds(const Mapping: TSkFilterMapping;
  const Content: TSkMaybeBounds): TSkMaybeBounds;
begin
  { light is everywhere }
  Result := TSkMaybeBounds.Unbounded;
end;

procedure TSkImageFilter.AddTo(var Hash: TContentHash);
var
  I: LongInt;
begin
  Hash.Add(PtrUInt(ClassType));
  for I := 0 to High(FInputs) do
    { nil is what the filter is used on }
    if FInputs[I] = nil then Hash.Add(1) else FInputs[I].AddTo(Hash);
end;

procedure TSkCropFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddBytes(@FCrop, SizeOf(FCrop));
  Hash.Add(Ord(FMode));
end;

procedure TSkBlurFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.AddSingle(FSigmaX);
  Hash.AddSingle(FSigmaY);
end;

procedure TSkColorFilterFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  if FFilter <> nil then FFilter.AddTo(Hash);
end;

procedure TSkMorphologyFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  Hash.Add(Ord(FIsDilate));
  Hash.AddSingle(FRadiusX);
  Hash.AddSingle(FRadiusY);
end;

procedure TSkMatrixFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  { rare, so it is drawn again each time }
  Hash.Unknown;
end;

procedure TSkBlendFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  { rare, so it is drawn again each time }
  Hash.Unknown;
end;

procedure TSkShaderFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  { rare, so it is drawn again each time }
  Hash.Unknown;
end;

procedure TSkDisplacementFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  { rare, so it is drawn again each time }
  Hash.Unknown;
end;

procedure TSkConvolutionFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  { rare, so it is drawn again each time }
  Hash.Unknown;
end;

procedure TSkLightingFilter.AddTo(var Hash: TContentHash);
begin
  inherited AddTo(Hash);
  { rare, so it is drawn again each time }
  Hash.Unknown;
end;

end.
