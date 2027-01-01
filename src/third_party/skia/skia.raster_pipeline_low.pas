{ skia.raster_pipeline_low - the quick steps of a pipeline, with colours from 0 to 255.
  After the namespace lowp of src/opts/SkRasterPipeline_opts.h of the Skia that is in
  Chromium 150. Copyright 2018 Google Inc. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see licences/skia.txt.

  What is different here: they give on every machine what a PC gives (on an ARM Skia
  rounds a product of two colours in another way). }
unit skia.raster_pipeline_low;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}{$scopedenums on}

interface

uses skia.raster_pipeline;

{ nil if there is none }
function SkLowStage(Op: TSkPipelineOp): TSkLowStage;

implementation

uses skia.rect;

type
  TChannel = function(S, D, SA, DA: LongWord): Word;

const
  kSmallest: Single = 1.17549435e-38;

{ ---- numbers. All of them have 16 bits, and what is more is lost --------------------- }

function Div255(V: LongWord): LongWord; inline;
begin
  { not quite exact, but quick }
  Result := (V + 255) and $FFFF shr 8;
end;

function Div255Accurate(V: LongWord): LongWord; inline;
begin
  { rounded as it should be }
  V := (V + 128) and $FFFF;
  Result := (V + V shr 8) and $FFFF shr 8;
end;

{ what is missing to 255 }
function Inv(V: LongWord): LongWord; inline;
begin
  Result := (255 - V) and $FFFF;
end;

{ the smaller one }
function LeastOf(A, B: LongWord): LongWord; inline;
begin
  if A < B then Result := A else Result := B;
end;

{ the larger one }
function MostOf(A, B: LongWord): LongWord; inline;
begin
  if A < B then Result := B else Result := A;
end;

{ T = 0 gives From, and T = 255 gives Till }
function Lerp(From, Till, T: LongWord): LongWord; inline;
begin
  Result := Div255(From * Inv(T) + Till * T);
end;

{ from a number between 0 and 1 to a byte }
function FromSingle(F: Single): LongWord; inline;
begin
  Result := Trunc(Single(F * Single(255)) + Single(0.5));
end;

{ the same for places, which have fractions here too }
function Min(A, B: Single): Single; inline;
begin
  if A < B then Result := A else Result := B;
end;

{ of no number it gives A }
function Max(A, B: Single): Single; inline;
begin
  if A < B then Result := B else Result := A;
end;

function Clamp01(X: Single): Single; inline;
begin
  Result := Min(Max(0, X), 1);
end;

{ rounded twice }
function Mad(F, M, A: Single): Single; inline;
begin
  Result := A + F * M;
end;

{ the bits of a number, not its value }
function BitsOf(X: Single): LongWord; inline;
begin
  Result := PLongWord(@X)^;
end;

{ and back again }
function SingleOf(X: LongWord): Single; inline;
begin
  Result := PSingle(@X)^;
end;

{ ---- moving colours ---------------------------------------------------------------- }

{ keeps the colour for later }
procedure MoveSrcDst(var S: TSkLowState; Context: Pointer);
begin
  S.DR := S.R;
  S.DG := S.G;
  S.DB := S.B;
  S.DA := S.A;
end;

{ takes it back }
procedure MoveDstSrc(var S: TSkLowState; Context: Pointer);
begin
  S.R := S.DR;
  S.G := S.DG;
  S.B := S.DB;
  S.A := S.DA;
end;

procedure SwapSrcDst(var S: TSkLowState; Context: Pointer);
var T: TSkWordLanes;
begin
  { through a third one, channel by channel }
  T := S.R; S.R := S.DR; S.DR := T;
  T := S.G; S.G := S.DG; S.DG := T;
  T := S.B; S.B := S.DB; S.DB := T;
  T := S.A; S.A := S.DA; S.DA := T;
end;

{ sums can be larger than a byte }
procedure StageClamp01(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := LeastOf(S.R[I], 255);
    S.G[I] := LeastOf(S.G[I], 255);
    S.B[I] := LeastOf(S.B[I], 255);
    S.A[I] := LeastOf(S.A[I], 255);
  end;
end;

{ only alpha }
procedure ClampA01(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.A[I] := LeastOf(S.A[I], 255);
end;

{ no colour is more than its alpha }
procedure ClampGamut(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.A[I] := LeastOf(S.A[I], 255);
    { alpha is right already }
    S.R[I] := LeastOf(S.R[I], S.A[I]);
    S.G[I] := LeastOf(S.G[I], S.A[I]);
    S.B[I] := LeastOf(S.B[I], S.A[I]);
  end;
end;

{ multiplied by alpha from here on }
procedure Premul(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    { exact, as this is done once for a colour }
    S.R[I] := Div255Accurate(LongWord(S.R[I]) * S.A[I]);
    S.G[I] := Div255Accurate(LongWord(S.G[I]) * S.A[I]);
    S.B[I] := Div255Accurate(LongWord(S.B[I]) * S.A[I]);
  end;
end;

{ nothing shines through }
procedure ForceOpaque(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.A[I] := 255;
end;

{ a colour, but no alpha }
procedure SetRGB(var S: TSkLowState; Context: Pointer);
var I: LongInt; R, G, B: Word;
begin
  { the same for all pixels, so it is rounded only once }
  R := FromSingle(PSingle(Context)[0]);
  G := FromSingle(PSingle(Context)[1]);
  B := FromSingle(PSingle(Context)[2]);
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := R;
    S.G[I] := G;
    S.B[I] := B;
  end;
end;

{ the colour that text mostly has }
procedure BlackColor(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
    S.A[I] := 255;
  end;
end;

{ and the one that pages mostly have }
procedure WhiteColor(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := 255;
    S.G[I] := 255;
    S.B[I] := 255;
    S.A[I] := 255;
  end;
end;

{ one colour for all pixels }
procedure UniformColor(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkUniformColorContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { these were made to bytes before }
    S.R[I] := C.RGBA[0];
    S.G[I] := C.RGBA[1];
    S.B[I] := C.RGBA[2];
    S.A[I] := C.RGBA[3];
  end;
end;

{ the middle of each pixel }
procedure SeedShader(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    { one pixel further each time }
    S.PX[I] := Single(S.X) + Single(Single(I) + Single(0.5));
    { all of them are in one row }
    S.PY[I] := Single(S.Y) + Single(0.5);
  end;
end;

{ ---- memory ------------------------------------------------------------------------ }

{ where the first of these pixels is }
function PlaceOf(const S: TSkLowState; Context: PSkMemoryContext): PByte; inline;
begin
  Result := Context.Pixels + PtrInt(S.Y) * Context.Stride + S.X;
end;

{ four bytes for each }
function PlaceOf32(const S: TSkLowState; Context: PSkMemoryContext): PLongWord; inline;
begin
  Result := PLongWord(Context.Pixels) + PtrInt(S.Y) * Context.Stride + S.X;
end;

{ taken apart, with blue at the lowest place }
procedure FromN32(C: LongWord; out R, G, B, A: Word); inline;
begin
  B := C and 255;
  G := C shr 8 and 255;
  R := C shr 16 and 255;
  A := C shr 24;
end;

{ only alpha, so there is no colour }
procedure LoadA8(var S: TSkLowState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
    S.A[I] := P[I];
  end;
end;

{ the same into the destination }
procedure LoadA8Dst(var S: TSkLowState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do
  begin
    S.DR[I] := 0;
    S.DG[I] := 0;
    S.DB[I] := 0;
    S.DA[I] := P[I];
  end;
end;

{ only alpha is written }
procedure StoreA8(var S: TSkLowState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do P[I] := LeastOf(S.A[I], 255);
end;

{ four channels for each pixel }
procedure LoadN32(var S: TSkLowState; Context: Pointer);
var I: LongInt; P: PLongWord;
begin
  P := PlaceOf32(S, Context);
  for I := 0 to S.Count - 1 do FromN32(P[I], S.R[I], S.G[I], S.B[I], S.A[I]);
end;

{ what was there before }
procedure LoadN32Dst(var S: TSkLowState; Context: Pointer);
var I: LongInt; P: PLongWord;
begin
  P := PlaceOf32(S, Context);
  for I := 0 to S.Count - 1 do FromN32(P[I], S.DR[I], S.DG[I], S.DB[I], S.DA[I]);
end;

{ put together again, and written }
procedure StoreN32(var S: TSkLowState; Context: Pointer);
var I: LongInt; P: PLongWord;
begin
  P := PlaceOf32(S, Context);
  for I := 0 to S.Count - 1 do
    { no colour is more than 255 }
    P[I] := LeastOf(S.B[I], 255) or LeastOf(S.G[I], 255) shl 8 or LeastOf(S.R[I], 255) shl 16
      or LeastOf(S.A[I], 255) shl 24;
end;

type
  PFourLanes = ^TFourLanes;
  TFourLanes = array[0..3] of TSkWordLanes;

{ from memory of the caller }
procedure LoadSrc(var S: TSkLowState; Context: Pointer);
begin
  S.R := PFourLanes(Context)[0];
  S.G := PFourLanes(Context)[1];
  S.B := PFourLanes(Context)[2];
  S.A := PFourLanes(Context)[3];
end;

{ and into it }
procedure StoreSrc(var S: TSkLowState; Context: Pointer);
begin
  PFourLanes(Context)[0] := S.R;
  PFourLanes(Context)[1] := S.G;
  PFourLanes(Context)[2] := S.B;
  PFourLanes(Context)[3] := S.A;
end;

{ only alpha, for masks }
procedure StoreSrcA(var S: TSkLowState; Context: Pointer);
type PLanes = ^TSkWordLanes;
begin
  PLanes(Context)^ := S.A;
end;

{ the same for the destination }
procedure LoadDst(var S: TSkLowState; Context: Pointer);
begin
  S.DR := PFourLanes(Context)[0];
  S.DG := PFourLanes(Context)[1];
  S.DB := PFourLanes(Context)[2];
  S.DA := PFourLanes(Context)[3];
end;

{ for later steps }
procedure StoreDst(var S: TSkLowState; Context: Pointer);
begin
  PFourLanes(Context)[0] := S.DR;
  PFourLanes(Context)[1] := S.DG;
  PFourLanes(Context)[2] := S.DB;
  PFourLanes(Context)[3] := S.DA;
end;

function IndexOf(C: PSkGatherContext; X, Y: Single): PtrInt;
begin
  { a little less than the width, so that it is still inside }
  X := Min(Max(kSmallest, X), SingleOf(BitsOf(C.Width) - 1));
  Y := Min(Max(kSmallest, Y), SingleOf(BitsOf(C.Height) - 1));
  { on the border between two pixels the one before is meant }
  if C.RoundDownAtInteger then
  begin
    X := SingleOf(BitsOf(X) - 1);
    Y := SingleOf(BitsOf(Y) - 1);
  end;
  { the number of the pixel in memory }
  Result := PtrInt(Trunc(Y)) * C.Stride + Trunc(X);
end;

{ a picture with only alpha }
procedure GatherA8(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkGatherContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
    { the pixel at this place }
    S.A[I] := C.Pixels[IndexOf(C, S.PX[I], S.PY[I])];
  end;
end;

{ pixels from anywhere in a picture }
procedure GatherN32(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkGatherContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
    FromN32(PLongWord(C.Pixels)[IndexOf(C, S.PX[I], S.PY[I])], S.R[I], S.G[I], S.B[I], S.A[I]);
end;

{ ---- coverage ---------------------------------------------------------------------- }

{ less of it, as only a part of the pixel is covered }
procedure ScalePixel(var S: TSkLowState; I: LongInt; C: LongWord); inline;
begin
  S.R[I] := Div255(S.R[I] * C);
  S.G[I] := Div255(S.G[I] * C);
  S.B[I] := Div255(S.B[I] * C);
  S.A[I] := Div255(S.A[I] * C);
end;

{ between what was there and the new colour }
procedure LerpPixel(var S: TSkLowState; I: LongInt; C: LongWord); inline;
begin
  S.R[I] := Lerp(S.DR[I], S.R[I], C);
  S.G[I] := Lerp(S.DG[I], S.G[I], C);
  S.B[I] := Lerp(S.DB[I], S.B[I], C);
  S.A[I] := Lerp(S.DA[I], S.A[I], C);
end;

procedure Scale1Float(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: LongWord;
begin
  { the same for all pixels }
  C := FromSingle(PSingle(Context)^);
  for I := 0 to S.Count - 1 do ScalePixel(S, I, C);
end;

procedure Lerp1Float(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: LongWord;
begin
  { mixed by one number }
  C := FromSingle(PSingle(Context)^);
  for I := 0 to S.Count - 1 do LerpPixel(S, I, C);
end;

{ a byte for each pixel }
procedure ScaleU8(var S: TSkLowState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do ScalePixel(S, I, P[I]);
end;

{ mixed by a byte for each pixel }
procedure LerpU8(var S: TSkLowState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do LerpPixel(S, I, P[I]);
end;

{ ---- blend modes ------------------------------------------------------------------- }

procedure BlendAll(var S: TSkLowState; Channel: TChannel);
var I: LongInt; SA, DA: LongWord;
begin
  { pixel by pixel }
  for I := 0 to S.Count - 1 do
  begin
    SA := S.A[I];
    DA := S.DA[I];
    { the three colours, each by itself }
    S.R[I] := Channel(S.R[I], S.DR[I], SA, DA);
    S.G[I] := Channel(S.G[I], S.DG[I], SA, DA);
    S.B[I] := Channel(S.B[I], S.DB[I], SA, DA);
    { alpha in the same way }
    S.A[I] := Channel(SA, DA, SA, DA);
  end;
end;

{ for modes that only change the colours }
procedure BlendColors(var S: TSkLowState; Channel: TChannel);
var I: LongInt; SA, DA: LongWord;
begin
  for I := 0 to S.Count - 1 do
  begin
    SA := S.A[I];
    DA := S.DA[I];
    S.R[I] := Channel(S.R[I], S.DR[I], SA, DA);
    S.G[I] := Channel(S.G[I], S.DG[I], SA, DA);
    S.B[I] := Channel(S.B[I], S.DB[I], SA, DA);
    { where any of both is, something can be seen }
    S.A[I] := SA + Div255(DA * Inv(SA));
  end;
end;

{ nothing is left }
procedure Clear(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
    S.A[I] := 0;
  end;
end;

procedure SrcOver(var S: TSkLowState; Context: Pointer);
var I: LongInt; Rest: LongWord;
begin
  for I := 0 to S.Count - 1 do
  begin
    { how much of what was there can still be seen }
    Rest := Inv(S.A[I]);
    S.R[I] := S.R[I] + Div255Accurate(S.DR[I] * Rest);
    S.G[I] := S.G[I] + Div255Accurate(S.DG[I] * Rest);
    S.B[I] := S.B[I] + Div255Accurate(S.DB[I] * Rest);
    S.A[I] := S.A[I] + Div255Accurate(S.DA[I] * Rest);
  end;
end;

{ onto the pixels themselves, in one step. It rounds in another way }
procedure SrcOverN32(var S: TSkLowState; Context: Pointer);
var I: LongInt; Rest: LongWord;
begin
  { what is there now }
  LoadN32Dst(S, Context);
  for I := 0 to S.Count - 1 do
  begin
    { how much of it can still be seen }
    Rest := Inv(S.A[I]);
    S.R[I] := S.R[I] + Div255(S.DR[I] * Rest);
    S.G[I] := S.G[I] + Div255(S.DG[I] * Rest);
    S.B[I] := S.B[I] + Div255(S.DB[I] * Rest);
    S.A[I] := S.A[I] + Div255(S.DA[I] * Rest);
  end;
  { back at once }
  StoreN32(S, Context);
end;

{ the formulas of the modes: S and D are colours, SA and DA their alphas }
function SrcATopOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255(S * DA + D * Inv(SA));
end;

{ the same with changed roles }
function DstATopOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255(D * SA + S * Inv(DA));
end;

{ only where something was }
function SrcInOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255Accurate(S * DA);
end;

{ only where something is drawn }
function DstInOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255Accurate(D * SA);
end;

{ only where nothing was }
function SrcOutOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255Accurate(S * Inv(DA));
end;

{ what was there, without what is drawn }
function DstOutOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255Accurate(D * Inv(SA));
end;

{ below what was there }
function DstOverOf(S, D, SA, DA: LongWord): Word;
begin
  Result := D + Div255Accurate(S * Inv(DA));
end;

{ colours times each other }
function ModulateOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255Accurate(S * D);
end;

{ the same, but where one is missing the other stays }
function MultiplyOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255(S * Inv(DA) + D * Inv(SA) + S * D);
end;

{ added, but no more than white }
function PlusOf(S, D, SA, DA: LongWord): Word;
begin
  Result := LeastOf((S + D) and $FFFF, 255);
end;

{ always brighter }
function ScreenOf(S, D, SA, DA: LongWord): Word;
begin
  Result := S + D - Div255Accurate(S * D);
end;

{ where only one of both is }
function XOrOf(S, D, SA, DA: LongWord): Word;
begin
  Result := Div255(S * Inv(DA) + D * Inv(SA));
end;

{ the darker one. The numbers have 16 bits, as in the original }
function DarkenOf(S, D, SA, DA: LongWord): Word;
begin
  Result := S + D - Div255(MostOf(S * DA and $FFFF, D * SA and $FFFF));
end;

{ the brighter one }
function LightenOf(S, D, SA, DA: LongWord): Word;
begin
  Result := S + D - Div255(LeastOf(S * DA and $FFFF, D * SA and $FFFF));
end;

{ how far they are from each other }
function DifferenceOf(S, D, SA, DA: LongWord): Word;
begin
  Result := S + D - 2 * Div255(LeastOf(S * DA and $FFFF, D * SA and $FFFF));
end;

{ the same, but softer }
function ExclusionOf(S, D, SA, DA: LongWord): Word;
begin
  Result := S + D - 2 * Div255(S * D);
end;

{ dark colours make it darker, and bright ones brighter }
function HardLightOf(S, D, SA, DA: LongWord): Word;
var Mixed: LongWord;
begin
  { dark ones make it darker, and light ones lighter }
  if 2 * S <= SA then Mixed := 2 * S * D else Mixed := SA * DA - 2 * (SA - S) * (DA - D);
  Result := Div255(S * Inv(DA) + D * Inv(SA) + Mixed);
end;

function OverlayOf(S, D, SA, DA: LongWord): Word;
var Mixed: LongWord;
begin
  { as hard light, but here it depends on what was there }
  if 2 * D <= DA then Mixed := 2 * S * D else Mixed := SA * DA - 2 * (SA - S) * (DA - D);
  Result := Div255(S * Inv(DA) + D * Inv(SA) + Mixed);
end;

{ alpha is mixed in the same way }
procedure SrcATop(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @SrcATopOf); end;
procedure DstATop(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @DstATopOf); end;
procedure SrcIn(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @SrcInOf); end;
procedure DstIn(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @DstInOf); end;
procedure SrcOut(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @SrcOutOf); end;
procedure DstOut(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @DstOutOf); end;
procedure DstOver(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @DstOverOf); end;
procedure Modulate(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @ModulateOf); end;
procedure Multiply(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @MultiplyOf); end;
procedure Plus(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @PlusOf); end;
procedure Screen(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @ScreenOf); end;
procedure XOrStage(var S: TSkLowState; Context: Pointer); begin BlendAll(S, @XOrOf); end;
{ these leave alpha to the usual formula }
procedure Darken(var S: TSkLowState; Context: Pointer); begin BlendColors(S, @DarkenOf); end;
procedure Lighten(var S: TSkLowState; Context: Pointer); begin BlendColors(S, @LightenOf); end;
procedure Difference(var S: TSkLowState; Context: Pointer); begin BlendColors(S, @DifferenceOf); end;
procedure Exclusion(var S: TSkLowState; Context: Pointer); begin BlendColors(S, @ExclusionOf); end;
procedure HardLight(var S: TSkLowState; Context: Pointer); begin BlendColors(S, @HardLightOf); end;
procedure Overlay(var S: TSkLowState; Context: Pointer); begin BlendColors(S, @OverlayOf); end;

{ ---- places ------------------------------------------------------------------------ }

{ places are numbers with fractions, also here }
procedure MatrixTranslate(var S: TSkLowState; Context: Pointer);
var I: LongInt; M: PSingle;
begin
  M := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.PX[I] := S.PX[I] + M[0];
    S.PY[I] := S.PY[I] + M[1];
  end;
end;

{ the two factors, and then the move }
procedure MatrixScaleTranslate(var S: TSkLowState; Context: Pointer);
var I: LongInt; M: PSingle;
begin
  M := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.PX[I] := Mad(S.PX[I], M[0], M[2]);
    S.PY[I] := Mad(S.PY[I], M[1], M[3]);
  end;
end;

{ the full matrix of the plane }
procedure Matrix2x3(var S: TSkLowState; Context: Pointer);
var I: LongInt; M: PSingle; X, Y: Single;
begin
  M := Context;
  for I := 0 to S.Count - 1 do
  begin
    { both are needed for both results }
    X := S.PX[I];
    Y := S.PY[I];
    S.PX[I] := Mad(X, M[0], Mad(Y, M[1], M[2]));
    S.PY[I] := Mad(X, M[3], Mad(Y, M[4], M[5]));
  end;
end;

{ things that are further away get smaller }
procedure MatrixPerspective(var S: TSkLowState; Context: Pointer);
var I: LongInt; M: PSingle; X, Y, Z: Single;
begin
  M := Context;
  for I := 0 to S.Count - 1 do
  begin
    X := S.PX[I];
    Y := S.PY[I];
    { divided by how far away it is }
    Z := Single(1) / Mad(X, M[6], Mad(Y, M[7], M[8]));
    S.PX[I] := Mad(X, M[0], Mad(Y, M[1], M[2])) * Z;
    S.PY[I] := Mad(X, M[3], Mad(Y, M[4], M[5])) * Z;
  end;
end;

{ for gradients, which go from 0 to 1 }
procedure ClampX1(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.PX[I] := Clamp01(S.PX[I]);
end;

{ only what is behind the point }
procedure RepeatX1(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.PX[I] := Clamp01(S.PX[I] - SkFloor(S.PX[I]));
end;

{ there and back again }
procedure MirrorX1(var S: TSkLowState; Context: Pointer);
var I: LongInt; T, Pairs: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    T := S.PX[I] - Single(1);
    Pairs := SkFloor(T * Single(0.5));
    { up and down between 0 and 1 }
    S.PX[I] := Clamp01(Abs(Single(T - (Pairs + Pairs) - Single(1))));
  end;
end;

{ the nearest place that may be read }
procedure ClampXAndY(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkCoordClampContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.PX[I] := Min(C.MaxX, Max(C.MinX, S.PX[I]));
    S.PY[I] := Min(C.MaxY, Max(C.MinY, S.PY[I]));
  end;
end;

procedure DecalX(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkDecalTileContext;
begin
  C := Context;
  { the right edge does not belong to the picture }
  for I := 0 to S.Count - 1 do C.Mask[I] := Ord((0 <= S.PX[I]) and (S.PX[I] < C.LimitX));
end;

{ the same for the other direction }
procedure DecalY(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkDecalTileContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do C.Mask[I] := Ord((0 <= S.PY[I]) and (S.PY[I] < C.LimitY));
end;

{ both at once }
procedure DecalXAndY(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkDecalTileContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
    C.Mask[I] := Ord((0 <= S.PX[I]) and (S.PX[I] < C.LimitX) and (0 <= S.PY[I]) and (S.PY[I] < C.LimitY));
end;

{ beyond the edge nothing is seen }
procedure CheckDecalMask(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
    if PSkDecalTileContext(Context).Mask[I] = 0 then
    begin
      S.R[I] := 0;
      S.G[I] := 0;
      S.B[I] := 0;
      S.A[I] := 0;
    end;
end;

{ ---- gradients --------------------------------------------------------------------- }

procedure SetRounded(var S: TSkLowState; I: LongInt; R, G, B, A: Single); inline;
begin
  { only what is from 0 to 1 fits into a byte }
  S.R[I] := FromSingle(Clamp01(R));
  S.G[I] := FromSingle(Clamp01(G));
  S.B[I] := FromSingle(Clamp01(B));
  S.A[I] := FromSingle(A);
end;

{ the colour of a gradient at the place T }
procedure LookUp(var S: TSkLowState; I: LongInt; C: PSkGradientContext; Stop: LongInt);
var T: Single;
begin
  T := S.PX[I];
  SetRounded(S, I, Mad(T, C.Factors[0][Stop], C.Biases[0][Stop]), Mad(T, C.Factors[1][Stop], C.Biases[1][Stop]),
    Mad(T, C.Factors[2][Stop], C.Biases[2][Stop]), Mad(T, C.Factors[3][Stop], C.Biases[3][Stop]));
end;

procedure EvenlySpacedGradient(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkGradientContext; Last: Single;
begin
  C := Context;
  { the piece can be computed when all are alike }
  Last := C.StopCount - 1;
  { all stops are equally far apart, so the place says which one it is }
  for I := 0 to S.Count - 1 do LookUp(S, I, C, Trunc(S.PX[I] * Last));
end;

procedure Gradient(var S: TSkLowState; Context: Pointer);
var I, J, Stop: LongInt; C: PSkGradientContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    Stop := 0;
    { as many as there are stops before the place }
    for J := 1 to C.StopCount - 1 do
      if S.PX[I] >= C.Ts[J] then Inc(Stop);
    { the line of this piece }
    LookUp(S, I, C, Stop);
  end;
end;

{ one line for all of it }
procedure EvenlySpaced2StopGradient(var S: TSkLowState; Context: Pointer);
var I: LongInt; C: PSkTwoStopContext; T: Single;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { from 0 to 1 }
    T := S.PX[I];
    SetRounded(S, I, Mad(T, C.Factor[0], C.Bias[0]), Mad(T, C.Factor[1], C.Bias[1]),
      Mad(T, C.Factor[2], C.Bias[2]), Mad(T, C.Factor[3], C.Bias[3]));
  end;
end;

{ how far round the middle a place is, from 0 to 1 }
procedure XYToUnitAngle(var S: TSkLowState; Context: Pointer);
var I: LongInt; XAbs, YAbs, Slope, Square, Phi: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    { only one eighth of the circle has to be computed }
    XAbs := Abs(S.PX[I]);
    YAbs := Abs(S.PY[I]);
    { only an eighth of a turn, so this is from 0 to 1 }
    Slope := Min(XAbs, YAbs) / Max(XAbs, YAbs);
    Square := Slope * Slope;
    { a good guess at the arc tangent }
    Phi := Slope * (Single(0.15912117063999176025390625) + Square
      * (Single(-5.185396969318389892578125e-2) + Square
      * (Single(2.476101927459239959716796875e-2) + Square
      * Single(-7.0547382347285747528076171875e-3))));
    { all other eighths follow from this one }
    if XAbs < YAbs then Phi := Single(0.25) - Phi;
    if S.PX[I] < 0 then Phi := Single(0.5) - Phi;
    if S.PY[I] < 0 then Phi := Single(1) - Phi;
    if Phi <> Phi then Phi := 0;
    S.PX[I] := Phi;
  end;
end;

{ how far it is from the middle }
procedure XYToRadius(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.PX[I] := Sqrt(Single(S.PX[I] * S.PX[I] + S.PY[I] * S.PY[I]));
end;

{ how bright a colour is becomes its alpha }
procedure LuminanceToAlpha(var S: TSkLowState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    { nearly 0.2126, 0.7152 and 0.0722 }
    S.A[I] := (LongWord(S.R[I]) * 54 + LongWord(S.G[I]) * 183 + LongWord(S.B[I]) * 19) and $FFFF shr 8;
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
  end;
end;

{ ---- pictures ---------------------------------------------------------------------- }

{ A * B / 32768, both with a sign }
function ScaledMult(A, B: SmallInt): LongInt; inline;
begin
  Result := SmallInt(SarLongint(LongInt(A) * B + (1 shl 14), 15));
end;

{ between two neighbours in a row }
function LerpX(TX: SmallInt; Left, Right: LongInt): LongInt; inline;
begin
  Result := Word(ScaledMult(TX, SmallInt((Right - Left) shl 7)) + (Right + Left) shl 7 + 1) shr 1;
end;

{ and then between two rows }
function LerpY(TY: SmallInt; Top, Bottom: LongInt): Word; inline;
begin
  Result := Word(ScaledMult(TY, SmallInt(Bottom - Top)) + Bottom + Top + $80) shr 8;
end;

{ the most common step for pictures, so all in one }
procedure BilerpClampN32(var S: TSkLowState; Context: Pointer);
var
  I, QX, QY, X0, X1, Y0, Y1: LongInt; C: PSkGatherContext; TX, TY: SmallInt;
  P00, P01, P10, P11: LongWord;

  { the last pixel goes on beyond the edge }
  function Clamp(V, Size: LongInt): LongInt; inline;
  begin
    if V >= Size then V := Size - 1;
    if V < 0 then V := 0;
    Result := V;
  end;

  { one channel of the four neighbours }
  function Channel(Shift: LongInt): Word;
  begin
    { first along both rows, and then between them }
    Result := LerpY(TY, LerpX(TX, P00 shr Shift and 255, P01 shr Shift and 255),
      LerpX(TX, P10 shr Shift and 255, P11 shr Shift and 255));
  end;

begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { with 16 bits after the point; the middle of a pixel is half of one further }
    QX := LongInt(Trunc(SkFloor(Single(Single(65536) * S.PX[I]) + Single(0.5)))) - 32768;
    QY := LongInt(Trunc(SkFloor(Single(Single(65536) * S.PY[I]) + Single(0.5)))) - 32768;
    { how far it is between two pixels, from -32768 to 32767 }
    TX := SmallInt(QX xor $8000);
    TY := SmallInt(QY xor $8000);
    { the four pixels around it; beyond an edge the last one is taken }
    X0 := Clamp(SarLongint(QX, 16), Trunc(C.Width));
    X1 := Clamp(SarLongint(QX, 16) + 1, Trunc(C.Width));
    Y0 := Clamp(SarLongint(QY, 16), Trunc(C.Height));
    Y1 := Clamp(SarLongint(QY, 16) + 1, Trunc(C.Height));
    P00 := PLongWord(C.Pixels)[PtrInt(Y0) * C.Stride + X0];
    P01 := PLongWord(C.Pixels)[PtrInt(Y0) * C.Stride + X1];
    P10 := PLongWord(C.Pixels)[PtrInt(Y1) * C.Stride + X0];
    P11 := PLongWord(C.Pixels)[PtrInt(Y1) * C.Stride + X1];
    { each colour by itself }
    S.B[I] := Channel(0);
    S.G[I] := Channel(8);
    S.R[I] := Channel(16);
    S.A[I] := Channel(24);
  end;
end;

{ ---- the table --------------------------------------------------------------------- }

const
  { the last one that has a quick version }
  kLastLow = TSkPipelineOp.SrcOverN32;
  kStages: array[TSkPipelineOp.MoveSrcDst..kLastLow] of TSkLowStage = (
    @MoveSrcDst, @MoveDstSrc, @SwapSrcDst, @StageClamp01, @ClampA01, @ClampGamut, @Premul,
    @ForceOpaque, @SetRGB, @BlackColor, @WhiteColor, @UniformColor, @SeedShader, @LoadA8,
    @LoadA8Dst, @StoreA8, @GatherA8, @LoadN32, @LoadN32Dst, @StoreN32, @GatherN32,
    @LuminanceToAlpha, @BilerpClampN32, @LoadSrc, @StoreSrc, @StoreSrcA, @LoadDst, @StoreDst,
    @ScaleU8, @Scale1Float, @LerpU8, @Lerp1Float, @DstATop, @DstIn, @DstOut, @DstOver, @SrcATop,
    @SrcIn, @SrcOut, @SrcOver, @Clear, @Modulate, @Multiply, @Plus, @Screen, @XOrStage, @Darken,
    @Difference, @Exclusion, @HardLight, @Lighten, @Overlay, @MatrixTranslate,
    @MatrixScaleTranslate, @Matrix2x3, @MatrixPerspective, @DecalX, @DecalY, @DecalXAndY,
    @CheckDecalMask, @ClampX1, @MirrorX1, @RepeatX1, @ClampXAndY, @EvenlySpacedGradient,
    @Gradient, @EvenlySpaced2StopGradient, @XYToUnitAngle, @XYToRadius,
    @SrcOverN32
  );

{ nil: there is only the exact one }
function SkLowStage(Op: TSkPipelineOp): TSkLowStage;
begin
  { all later steps have no quick version }
  if Op <= kLastLow then Result := kStages[Op] else Result := nil;
end;

end.
