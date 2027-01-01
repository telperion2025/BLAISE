{ skia.raster_pipeline_high - the exact steps of a pipeline. After
  src/opts/SkRasterPipeline_opts.h of the Skia that is in Chromium 150. Copyright 2018
  Google Inc. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/skia.txt.

  What is different here:
  - Skia has these for several kinds of processors, and the results differ a little. These
    give what a PC with AVX2 gives, on every machine. There a product and a sum are
    rounded only once where Skia says `mad`, which is done here with Double;
  - 1 / x is always the exact one. Skia takes a quick one for colour-dodge, colour-burn,
    hue, saturation, colour and luminosity, which differs from one processor to the next. }
unit skia.raster_pipeline_high;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}{$scopedenums on}

interface

uses skia.raster_pipeline;

{ there is one for every step }
function SkHighStage(Op: TSkPipelineOp): TSkHighStage;

{ ---- what these steps calculate with }

{ F M + A, rounded once }
function Mad(F, M, A: Single): Single; inline;
{ 1 / A, or 0 if that is not a number }
function UnpremulScale(A: Single): Single; inline;
{ nearly X to the power of Y }
function ApproximatePow(X, Y: Single): Single;

implementation

uses skia.lanes, skia.rect, skia.skcms;

type
  TChannel = function(S, D, SA, DA: Single): Single;

const
  kSmallest: Single = 1.17549435e-38;
  kPi: Single = 3.14159265;

{ ---- numbers ----------------------------------------------------------------------- }

{ F * M + A, rounded once }
function Mad(F, M, A: Single): Single; inline;
begin
  Result := Double(F) * Double(M) + Double(A);
end;

{ A - F * M }
function NMad(F, M, A: Single): Single; inline;
begin
  Result := Double(A) - Double(F) * Double(M);
end;

{ of no number, both give B }
function Min(A, B: Single): Single; inline;
begin
  if A < B then Result := A else Result := B;
end;

function Max(A, B: Single): Single; inline;
begin
  if A > B then Result := A else Result := B;
end;

{ what is missing to 1 }
function Inv(X: Single): Single; inline;
begin
  Result := Single(1) - X;
end;

{ the double }
function Two(X: Single): Single; inline;
begin
  Result := X + X;
end;

{ what is behind the point }
function Fract(X: Single): Single; inline;
begin
  Result := X - SkFloor(X);
end;

{ no less than 0 and no more than 1 }
function Clamp01(X: Single): Single; inline;
begin
  Result := Min(Max(0, X), 1);
end;

{ T = 0 gives From, and T = 1 gives Till }
function Lerp(From, Till, T: Single): Single; inline;
begin
  Result := Mad(Till - From, T, From);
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

{ good enough for colours, and the same on all machines }
function ApproximateLog2(X: Single): Single;
var E, M: Single;
begin
  { the upper bits are nearly the logarithm already }
  E := Single(BitsOf(X)) * Single(1 / 8388608);
  { the lower bits as a number from 0.5 to 1 }
  M := SingleOf(BitsOf(X) and $007FFFFF or $3F000000);
  Result := NMad(M, 1.498030302, E - Single(124.225514990)) - Single(1.725879990) / (Single(0.3520887068) + M);
end;

function ApproximatePow2(X: Single): Single;
var F, Value: Single;
begin
  F := Fract(X);
  { back to the bits of a number }
  Value := NMad(F, 1.490129070, X + Single(121.274057500));
  Value := Value + Single(27.728023300) / (Single(4.84252568) - F);
  Value := Value * Single(8388608);
  { no more than the bits can say }
  Value := Min(Max(Value, 0), Single($7F800000));
  Result := SingleOf(LongWord(Round(Value)));
end;

function ApproximatePow(X, Y: Single): Single;
begin
  { these have to be exact }
  if (X = 0) or (X = 1) then Exit(X);
  Result := ApproximatePow2(ApproximateLog2(X) * Y);
end;

function Sin5q(X: Single): Single;
var X2: Single;
begin
  X2 := X * X;
  Result := X * Mad(Mad(X2, 74.4388885, -41.1693687), X2, 6.28230858);
end;

function SineOf(X: Single): Single;
begin
  { a quarter turn makes a cosine of the sine }
  X := Mad(X, -(1 / (2 * kPi)), 0.25);
  Result := Sin5q(Single(0.25) - Abs(Single(X - SkFloor(X + Single(0.5)))));
end;

function CosineOf(X: Single): Single;
begin
  X := X * Single(1 / (2 * kPi));
  Result := Sin5q(Single(0.25) - Abs(Single(X - SkFloor(X + Single(0.5)))));
end;

{ from 0 to 1 to one of 0 to 255 }
function ToByte(X: Single): LongWord; inline;
begin
  Result := Round(Min(Max(0, X * Single(255)), 255));
end;

function FromByte(X: LongWord): Single; inline;
begin
  Result := Single(LongInt(X)) * Single(1 / 255);
end;

{ How many times four numbers there are in the pixels of S. The rows of S are always 16 long, so a step that only works
  in them may do up to three too many. }
function FoursOf(const S: TSkHighState): PtrInt; inline;
begin
  Result := (S.Count + 3) shr 2;
end;

{ ---- moving colours ---------------------------------------------------------------- }

{ the source is the new colour, and the destination what was there }
procedure MoveSrcDst(var S: TSkHighState; Context: Pointer);
begin
  S.DR := S.R;
  S.DG := S.G;
  S.DB := S.B;
  S.DA := S.A;
end;

{ back again }
procedure MoveDstSrc(var S: TSkHighState; Context: Pointer);
begin
  S.R := S.DR;
  S.G := S.DG;
  S.B := S.DB;
  S.A := S.DA;
end;

procedure SwapSrcDst(var S: TSkHighState; Context: Pointer);
var T: TSkLanes;
begin
  { through a third one, channel by channel }
  T := S.R; S.R := S.DR; S.DR := T;
  T := S.G; S.G := S.DG; S.DG := T;
  T := S.B; S.B := S.DB; S.DB := T;
  T := S.A; S.A := S.DA; S.DA := T;
end;

{ numbers beyond the range would spoil bytes }
procedure StageClamp01(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := Clamp01(S.R[I]);
    S.G[I] := Clamp01(S.G[I]);
    S.B[I] := Clamp01(S.B[I]);
    S.A[I] := Clamp01(S.A[I]);
  end;
end;

{ only alpha }
procedure StageClampA01(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.A[I] := Clamp01(S.A[I]);
end;

procedure ClampGamut(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    { no colour is more than alpha }
    S.A[I] := Min(Max(S.A[I], 0), 1);
    S.R[I] := Min(Max(S.R[I], 0), S.A[I]);
    S.G[I] := Min(Max(S.G[I], 0), S.A[I]);
    S.B[I] := Min(Max(S.B[I], 0), S.A[I]);
  end;
end;

{ multiplied by alpha from here on }
procedure Premul(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := S.R[I] * S.A[I];
    S.G[I] := S.G[I] * S.A[I];
    S.B[I] := S.B[I] * S.A[I];
  end;
end;

{ 1 / A, and 0 if that is without end }
function UnpremulScale(A: Single): Single; inline;
begin
  Result := Single(1) / A;
  if not (Result < SingleOf($7F800000)) then Result := 0;
end;

procedure Unpremul(var S: TSkHighState; Context: Pointer);
var I: LongInt; Scale: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    { where nothing is seen there is no colour either }
    Scale := UnpremulScale(S.A[I]);
    S.R[I] := S.R[I] * Scale;
    S.G[I] := S.G[I] * Scale;
    S.B[I] := S.B[I] * Scale;
  end;
end;

{ the first channel is an angle, and stays }
procedure UnpremulPolar(var S: TSkHighState; Context: Pointer);
var I: LongInt; Scale: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    Scale := UnpremulScale(S.A[I]);
    S.G[I] := S.G[I] * Scale;
    S.B[I] := S.B[I] * Scale;
  end;
end;

procedure ForceOpaque(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  { alpha is 1, whatever it was }
  for I := 0 to S.Count - 1 do S.A[I] := 1;
end;

{ a colour for all of them, but alpha stays }
procedure SetRGB(var S: TSkHighState; Context: Pointer);
var I: LongInt; P: PSingle;
begin
  P := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := P[0];
    S.G[I] := P[1];
    S.B[I] := P[2];
  end;
end;

{ without a look at any memory }
procedure BlackColor(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
    S.A[I] := 1;
  end;
end;

{ the same with white }
procedure WhiteColor(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := 1;
    S.G[I] := 1;
    S.B[I] := 1;
    S.A[I] := 1;
  end;
end;

{ one colour for all pixels }
procedure UniformColor(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkUniformColorContext;
begin
  C := Context;
  { the same for each of them }
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := C.R;
    S.G[I] := C.G;
    S.B[I] := C.B;
    S.A[I] := C.A;
  end;
end;

{ the middle of each pixel }
procedure SeedShader(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := Single(S.X) + Single(Single(I) + Single(0.5));
    S.G[I] := Single(S.Y) + Single(0.5);
    S.B[I] := 1;
    S.A[I] := 0;
  end;
end;

var
  { how much brighter or darker each pixel of the pattern is. As it begins again after 8, a row that starts anywhere in
    the first 8 has a whole register's worth behind it }
  DitherRows: array[0..7, 0..7 + kSkPipelineWidth - 1] of Single;

procedure MakeDitherRows;
var
  Row, Column: LongInt;
  X, Y, M: LongWord;
begin
  for Row := 0 to 7 do
    for Column := 0 to High(DitherRows[0]) do
    begin
      X := Column and 7;
      Y := LongWord(Row) xor X;
      { the bits of X and Y in turn, the lowest ones first }
      M := (Y and 1) shl 5 or (X and 1) shl 4 or (Y and 2) shl 2 or (X and 2) shl 1 or (Y and 4) shr 1 or
        (X and 4) shr 2;
      { from there to a number around 0 }
      DitherRows[Row][Column] := Mad(Single(LongInt(M)), 2 / 128, -63 / 128);
    end;
end;

{ a pattern of 8 by 8, so that colours that are between two others are seen }
procedure Dither(var S: TSkHighState; Context: Pointer);
var
  I: LongInt;
  Row: PSingle;
  { the rate, and behind it how much each pixel gets of it }
  Values: array[0..kSkPipelineWidth] of Single;
begin
  Values[0] := PSingle(Context)^;
  Row := @DitherRows[S.Y and 7][S.X and 7];
  for I := 0 to kSkPipelineWidth - 1 do Values[I + 1] := Row[I];
  { a colour has to stay between 0 and alpha }
  SkLanesDither(@S.R, @Values[1], @S.A, FoursOf(S));
  SkLanesDither(@S.G, @Values[1], @S.A, FoursOf(S));
  SkLanesDither(@S.B, @Values[1], @S.A, FoursOf(S));
end;

{ ---- memory ------------------------------------------------------------------------ }

{ where the first of these pixels is }
function PlaceOf(const S: TSkHighState; Context: PSkMemoryContext): PByte; inline;
begin
  Result := Context.Pixels + PtrInt(S.Y) * Context.Stride + S.X;
end;

{ four bytes for each }
function PlaceOf32(const S: TSkHighState; Context: PSkMemoryContext): PLongWord; inline;
begin
  Result := PLongWord(Context.Pixels) + PtrInt(S.Y) * Context.Stride + S.X;
end;

procedure FromN32(C: LongWord; out R, G, B, A: Single); inline;
begin
  { blue lies at the lowest place }
  B := FromByte(C and 255);
  G := FromByte(C shr 8 and 255);
  R := FromByte(C shr 16 and 255);
  A := FromByte(C shr 24);
end;

{ only alpha, so there is no colour }
procedure LoadA8(var S: TSkHighState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
    S.A[I] := FromByte(P[I]);
  end;
end;

{ the same into the destination }
procedure LoadA8Dst(var S: TSkHighState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do
  begin
    S.DR[I] := 0;
    S.DG[I] := 0;
    S.DB[I] := 0;
    S.DA[I] := FromByte(P[I]);
  end;
end;

{ only alpha is written }
procedure StoreA8(var S: TSkHighState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do P[I] := ToByte(S.A[I]);
end;

{ four bytes become four numbers }
procedure LoadN32(var S: TSkHighState; Context: Pointer);
var I, Fours: LongInt; P: PLongWord;
begin
  P := PlaceOf32(S, Context);
  Fours := S.Count shr 2;
  if Fours > 0 then SkLanesLoad(@S.R, P, Fours);
  for I := Fours * 4 to S.Count - 1 do FromN32(P[I], S.R[I], S.G[I], S.B[I], S.A[I]);
end;

{ what was there before }
procedure LoadN32Dst(var S: TSkHighState; Context: Pointer);
var I, Fours: LongInt; P: PLongWord;
begin
  P := PlaceOf32(S, Context);
  Fours := S.Count shr 2;
  if Fours > 0 then SkLanesLoad(@S.DR, P, Fours);
  { what lies behind the row may not be read }
  for I := Fours * 4 to S.Count - 1 do FromN32(P[I], S.DR[I], S.DG[I], S.DB[I], S.DA[I]);
end;

procedure StoreN32(var S: TSkHighState; Context: Pointer);
var I, Fours: LongInt; P: PLongWord;
begin
  P := PlaceOf32(S, Context);
  Fours := S.Count shr 2;
  if Fours > 0 then SkLanesStore(P, @S.R, Fours);
  for I := Fours * 4 to S.Count - 1 do
    { rounded, and put together again }
    P[I] := ToByte(S.B[I]) or ToByte(S.G[I]) shl 8 or ToByte(S.R[I]) shl 16 or ToByte(S.A[I]) shl 24;
end;

procedure LoadF32(var S: TSkHighState; Context: Pointer);
var I: LongInt; P: PSingle;
begin
  { four numbers for each pixel }
  P := PSingle(PSkMemoryContext(Context).Pixels) + 4 * (PtrInt(S.Y) * PSkMemoryContext(Context).Stride + S.X);
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := P[4 * I];
    S.G[I] := P[4 * I + 1];
    S.B[I] := P[4 * I + 2];
    S.A[I] := P[4 * I + 3];
  end;
end;

{ without rounding }
procedure StoreF32(var S: TSkHighState; Context: Pointer);
var I: LongInt; P: PSingle;
begin
  P := PSingle(PSkMemoryContext(Context).Pixels) + 4 * (PtrInt(S.Y) * PSkMemoryContext(Context).Stride + S.X);
  for I := 0 to S.Count - 1 do
  begin
    P[4 * I] := S.R[I];
    P[4 * I + 1] := S.G[I];
    P[4 * I + 2] := S.B[I];
    P[4 * I + 3] := S.A[I];
  end;
end;

type
  PFourLanes = ^TFourLanes;
  TFourLanes = array[0..3] of TSkLanes;

{ from memory of the caller, for all pixels of this step }
procedure LoadSrc(var S: TSkHighState; Context: Pointer);
begin
  S.R := PFourLanes(Context)[0];
  S.G := PFourLanes(Context)[1];
  S.B := PFourLanes(Context)[2];
  S.A := PFourLanes(Context)[3];
end;

{ and into it }
procedure StoreSrc(var S: TSkHighState; Context: Pointer);
begin
  PFourLanes(Context)[0] := S.R;
  PFourLanes(Context)[1] := S.G;
  PFourLanes(Context)[2] := S.B;
  PFourLanes(Context)[3] := S.A;
end;

procedure StoreSrcA(var S: TSkHighState; Context: Pointer);
type PLanes = ^TSkLanes;
begin
  PLanes(Context)^ := S.A;
end;

{ the same for the destination }
procedure LoadDst(var S: TSkHighState; Context: Pointer);
begin
  S.DR := PFourLanes(Context)[0];
  S.DG := PFourLanes(Context)[1];
  S.DB := PFourLanes(Context)[2];
  S.DA := PFourLanes(Context)[3];
end;

procedure StoreDst(var S: TSkHighState; Context: Pointer);
begin
  PFourLanes(Context)[0] := S.DR;
  PFourLanes(Context)[1] := S.DG;
  PFourLanes(Context)[2] := S.DB;
  PFourLanes(Context)[3] := S.DA;
end;

{ which pixel is at a place; the nearest if it is outside }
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

{ reads pixels that lie anywhere }
procedure GatherA8(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkGatherContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { the place is in red and green, so alpha comes first }
    S.A[I] := FromByte(C.Pixels[IndexOf(C, S.R[I], S.G[I])]);
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
  end;
end;

procedure GatherN32(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkGatherContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
    FromN32(PLongWord(C.Pixels)[IndexOf(C, S.R[I], S.G[I])], S.R[I], S.G[I], S.B[I], S.A[I]);
end;

{ ---- coverage ---------------------------------------------------------------------- }

{ less of it, as only a part of the pixel is covered }
procedure ScalePixel(var S: TSkHighState; I: LongInt; C: Single); inline;
begin
  S.R[I] := S.R[I] * C;
  S.G[I] := S.G[I] * C;
  S.B[I] := S.B[I] * C;
  S.A[I] := S.A[I] * C;
end;

{ between what was there and the new colour }
procedure LerpPixel(var S: TSkHighState; I: LongInt; C: Single); inline;
begin
  S.R[I] := Lerp(S.DR[I], S.R[I], C);
  S.G[I] := Lerp(S.DG[I], S.G[I], C);
  S.B[I] := Lerp(S.DB[I], S.B[I], C);
  S.A[I] := Lerp(S.DA[I], S.A[I], C);
end;

procedure Scale1Float(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: Single;
begin
  { the same for all pixels }
  C := PSingle(Context)^;
  for I := 0 to S.Count - 1 do ScalePixel(S, I, C);
end;

procedure Lerp1Float(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: Single;
begin
  C := PSingle(Context)^;
  for I := 0 to S.Count - 1 do LerpPixel(S, I, C);
end;

{ a byte for each pixel }
procedure ScaleU8(var S: TSkHighState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do ScalePixel(S, I, FromByte(P[I]));
end;

procedure LerpU8(var S: TSkHighState; Context: Pointer);
var I: LongInt; P: PByte;
begin
  P := PlaceOf(S, Context);
  for I := 0 to S.Count - 1 do LerpPixel(S, I, FromByte(P[I]));
end;

{ ---- blend modes ------------------------------------------------------------------- }

{ alpha is mixed as the colours are }
procedure BlendAll(var S: TSkHighState; Channel: TChannel);
var I: LongInt; SA, DA: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    SA := S.A[I];
    DA := S.DA[I];
    { the three colours, each by itself }
    S.R[I] := Channel(S.R[I], S.DR[I], SA, DA);
    S.G[I] := Channel(S.G[I], S.DG[I], SA, DA);
    S.B[I] := Channel(S.B[I], S.DB[I], SA, DA);
    S.A[I] := Channel(SA, DA, SA, DA);
  end;
end;

{ alpha is that of source-over }
procedure BlendColors(var S: TSkHighState; Channel: TChannel);
var I: LongInt; SA, DA: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    SA := S.A[I];
    DA := S.DA[I];
    S.R[I] := Channel(S.R[I], S.DR[I], SA, DA);
    S.G[I] := Channel(S.G[I], S.DG[I], SA, DA);
    S.B[I] := Channel(S.B[I], S.DB[I], SA, DA);
    S.A[I] := Mad(DA, Inv(SA), SA);
  end;
end;

{ nothing is left, not even alpha }
procedure Clear(var S: TSkHighState; Context: Pointer);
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

procedure SrcOver(var S: TSkHighState; Context: Pointer);
const
  kRest: array[0..1] of Single = (-1, 1);
var Rest: TSkLanes;
begin
  { how much of what was there can still be seen }
  SkLanesLine(@Rest, @S.A, @kRest, FoursOf(S));
  { the new colour, and the rest of the old one }
  SkLanesAddProduct(@S.R, @S.DR, @Rest, FoursOf(S));
  SkLanesAddProduct(@S.G, @S.DG, @Rest, FoursOf(S));
  SkLanesAddProduct(@S.B, @S.DB, @Rest, FoursOf(S));
  SkLanesAddProduct(@S.A, @S.DA, @Rest, FoursOf(S));
end;

{ the formulas of the modes: S and D are colours, SA and DA their alphas }
function SrcATopOf(S, D, SA, DA: Single): Single;
begin
  Result := Mad(S, DA, D * Inv(SA));
end;

{ the same with changed roles }
function DstATopOf(S, D, SA, DA: Single): Single;
begin
  Result := Mad(D, SA, S * Inv(DA));
end;

{ only where something was }
function SrcInOf(S, D, SA, DA: Single): Single;
begin
  Result := S * DA;
end;

{ only where something is drawn }
function DstInOf(S, D, SA, DA: Single): Single;
begin
  Result := D * SA;
end;

{ only where nothing was }
function SrcOutOf(S, D, SA, DA: Single): Single;
begin
  Result := S * Inv(DA);
end;

{ what was there, without what is drawn }
function DstOutOf(S, D, SA, DA: Single): Single;
begin
  Result := D * Inv(SA);
end;

{ below what was there }
function DstOverOf(S, D, SA, DA: Single): Single;
begin
  Result := Mad(S, Inv(DA), D);
end;

{ colours times each other, and nothing more }
function ModulateOf(S, D, SA, DA: Single): Single;
begin
  Result := S * D;
end;

{ the same, but where one is missing the other stays }
function MultiplyOf(S, D, SA, DA: Single): Single;
begin
  Result := Mad(S, D, Mad(S, Inv(DA), D * Inv(SA)));
end;

{ added, up to white }
function PlusOf(S, D, SA, DA: Single): Single;
begin
  Result := Min(S + D, 1);
end;

{ always brighter }
function ScreenOf(S, D, SA, DA: Single): Single;
begin
  Result := NMad(S, D, S + D);
end;

{ where only one of both is }
function XOrOf(S, D, SA, DA: Single): Single;
begin
  Result := Mad(S, Inv(DA), D * Inv(SA));
end;

{ the darker one of both }
function DarkenOf(S, D, SA, DA: Single): Single;
begin
  Result := S + D - Max(S * DA, D * SA);
end;

{ the brighter one of both }
function LightenOf(S, D, SA, DA: Single): Single;
begin
  Result := S + D - Min(S * DA, D * SA);
end;

{ how far they are from each other }
function DifferenceOf(S, D, SA, DA: Single): Single;
begin
  Result := S + D - Two(Min(S * DA, D * SA));
end;

{ like the one before, but softer }
function ExclusionOf(S, D, SA, DA: Single): Single;
begin
  Result := S + D - Two(S * D);
end;

function ColorBurnOf(S, D, SA, DA: Single): Single;
begin
  { the two cases in which nothing may be divided }
  if D = DA then Result := D + S * Inv(DA)
  else if S = 0 then Result := D * Inv(SA)
  else Result := SA * (DA - Min(DA, (DA - D) * SA * (Single(1) / S))) + S * Inv(DA) + D * Inv(SA);
end;

function ColorDodgeOf(S, D, SA, DA: Single): Single;
begin
  { the two cases in which nothing may be divided }
  if D = 0 then Result := S * Inv(DA)
  else if S = SA then Result := S + D * Inv(SA)
  else Result := SA * Min(DA, (D * SA) * (Single(1) / (SA - S))) + S * Inv(DA) + D * Inv(SA);
end;

function HardLightOf(S, D, SA, DA: Single): Single;
begin
  { dark ones make it darker, and light ones lighter }
  if Two(S) <= SA then Result := Two(S * D) else Result := SA * DA - Two((DA - D) * (SA - S));
  Result := S * Inv(DA) + D * Inv(SA) + Result;
end;

function OverlayOf(S, D, SA, DA: Single): Single;
begin
  { as hard light, but here it depends on what was there }
  if Two(D) <= DA then Result := Two(S * D) else Result := SA * DA - Two((DA - D) * (SA - S));
  Result := S * Inv(DA) + D * Inv(SA) + Result;
end;

function SoftLightOf(S, D, SA, DA: Single): Single;
var M, S2, M4, Light: Single;
begin
  { the colour as it was before it was multiplied by alpha }
  if DA > 0 then M := D / DA else M := 0;
  S2 := Two(S);
  M4 := Two(Two(M));
  if S2 <= SA then Result := D * (SA + (S2 - SA) * (Single(1) - M))
  else
  begin
    { one formula for dark ones, and one for light ones }
    if Two(Two(D)) <= DA then Light := (M4 * M4 + M4) * (M - Single(1)) + Single(7) * M
    else Light := Single(Sqrt(M)) - M;
    Result := D * SA + DA * (S2 - SA) * Light;
  end;
  { where only one of both is, that one is seen }
  Result := S * Inv(DA) + D * Inv(SA) + Result;
end;

{ alpha is mixed in the same way }
procedure SrcATop(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @SrcATopOf); end;
procedure DstATop(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @DstATopOf); end;
procedure SrcIn(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @SrcInOf); end;
procedure DstIn(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @DstInOf); end;
procedure SrcOut(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @SrcOutOf); end;
procedure DstOut(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @DstOutOf); end;
procedure DstOver(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @DstOverOf); end;
procedure Modulate(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @ModulateOf); end;
procedure Multiply(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @MultiplyOf); end;
procedure Plus(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @PlusOf); end;
procedure Screen(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @ScreenOf); end;
procedure XOrStage(var S: TSkHighState; Context: Pointer); begin BlendAll(S, @XOrOf); end;
{ these leave alpha to the usual formula }
procedure Darken(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @DarkenOf); end;
procedure Lighten(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @LightenOf); end;
procedure Difference(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @DifferenceOf); end;
procedure Exclusion(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @ExclusionOf); end;
procedure ColorBurn(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @ColorBurnOf); end;
procedure ColorDodge(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @ColorDodgeOf); end;
procedure HardLight(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @HardLightOf); end;
procedure Overlay(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @OverlayOf); end;
procedure SoftLight(var S: TSkHighState; Context: Pointer); begin BlendColors(S, @SoftLightOf); end;

{ how far a colour is from grey }
function SaturationOf(R, G, B: Single): Single;
begin
  Result := Max(R, Max(G, B)) - Min(R, Min(G, B));
end;

{ the eye sees green best, and blue least }
function LuminanceOf(R, G, B: Single): Single;
begin
  Result := Mad(R, 0.30, Mad(G, 0.59, B * Single(0.11)));
end;

procedure SetSaturation(var R, G, B: Single; S: Single);
var Low, Range: Single;
begin
  { the smallest becomes 0, and the largest S }
  Low := Min(R, Min(G, B));
  Range := Max(R, Max(G, B)) - Low;
  if Range = 0 then S := 0 else S := S * (Single(1) / Range);
  R := (R - Low) * S;
  G := (G - Low) * S;
  B := (B - Low) * S;
end;

procedure SetLuminance(var R, G, B: Single; L: Single);
var Diff: Single;
begin
  { all by the same amount }
  Diff := L - LuminanceOf(R, G, B);
  R := R + Diff;
  G := G + Diff;
  B := B + Diff;
end;

procedure ClipColor(var R, G, B: Single; A: Single);
var Low, High, L, LowScale, HighScale: Single; IsLow, IsHigh: Boolean;

  function Clip(C: Single): Single;
  begin
    if IsLow then C := Mad(LowScale, C - L, L);
    if IsHigh then C := Mad(HighScale, C - L, L);
    { rounding can make it a little less than 0 }
    Result := Max(C, 0);
  end;

begin
  Low := Min(R, Min(G, B));
  High := Max(R, Max(G, B));
  L := LuminanceOf(R, G, B);
  { how near to grey it has to be so that it fits }
  LowScale := L * (Single(1) / (L - Low));
  HighScale := (A - L) * (Single(1) / (High - L));
  IsLow := (Low < 0) and (L <> Low);
  IsHigh := (High > A) and (L <> High);
  R := Clip(R);
  G := Clip(G);
  B := Clip(B);
end;

{ mixes what the two have in common with what each has alone }
procedure FinishColor(var S: TSkHighState; I: LongInt; R, G, B: Single);
var RestS, RestD: Single;
begin
  RestS := Inv(S.A[I]);
  RestD := Inv(S.DA[I]);
  S.R[I] := Mad(S.R[I], RestD, Mad(S.DR[I], RestS, R));
  S.G[I] := Mad(S.G[I], RestD, Mad(S.DG[I], RestS, G));
  S.B[I] := Mad(S.B[I], RestD, Mad(S.DB[I], RestS, B));
  S.A[I] := S.A[I] + NMad(S.A[I], S.DA[I], S.DA[I]);
end;

procedure Hue(var S: TSkHighState; Context: Pointer);
var I: LongInt; R, G, B, A: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    A := S.A[I];
    { both on the same scale }
    R := S.R[I] * A;
    G := S.G[I] * A;
    B := S.B[I] * A;
    { the hue is of the source, and the rest of what was there }
    SetSaturation(R, G, B, SaturationOf(S.DR[I], S.DG[I], S.DB[I]) * A);
    SetLuminance(R, G, B, LuminanceOf(S.DR[I], S.DG[I], S.DB[I]) * A);
    { the result may lie beyond what can be shown }
    ClipColor(R, G, B, A * S.DA[I]);
    { mixed with the parts where only one is }
    FinishColor(S, I, R, G, B);
  end;
end;

procedure Saturation(var S: TSkHighState; Context: Pointer);
var I: LongInt; R, G, B, A: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    A := S.A[I];
    { it starts with the colour that was there }
    R := S.DR[I] * A;
    G := S.DG[I] * A;
    B := S.DB[I] * A;
    { only the saturation is of the source }
    SetSaturation(R, G, B, SaturationOf(S.R[I], S.G[I], S.B[I]) * S.DA[I]);
    SetLuminance(R, G, B, LuminanceOf(S.DR[I], S.DG[I], S.DB[I]) * A);
    ClipColor(R, G, B, A * S.DA[I]);
    FinishColor(S, I, R, G, B);
  end;
end;

procedure ColorStage(var S: TSkHighState; Context: Pointer);
var I: LongInt; R, G, B: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    { here the colour of the source is the start }
    R := S.R[I] * S.DA[I];
    G := S.G[I] * S.DA[I];
    B := S.B[I] * S.DA[I];
    { hue and saturation are of the source }
    SetLuminance(R, G, B, LuminanceOf(S.DR[I], S.DG[I], S.DB[I]) * S.A[I]);
    ClipColor(R, G, B, S.A[I] * S.DA[I]);
    FinishColor(S, I, R, G, B);
  end;
end;

procedure Luminosity(var S: TSkHighState; Context: Pointer);
var I: LongInt; R, G, B: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    { only the brightness changes }
    R := S.DR[I] * S.A[I];
    G := S.DG[I] * S.A[I];
    B := S.DB[I] * S.A[I];
    { only the luminance is of the source }
    SetLuminance(R, G, B, LuminanceOf(S.R[I], S.G[I], S.B[I]) * S.DA[I]);
    ClipColor(R, G, B, S.A[I] * S.DA[I]);
    FinishColor(S, I, R, G, B);
  end;
end;

procedure SrcOverN32(var S: TSkHighState; Context: Pointer);
begin
  LoadN32Dst(S, Context);
  SrcOver(S, nil);
  StoreN32(S, Context);
end;

{ ---- places ------------------------------------------------------------------------ }

{ a place is kept in red and green }
procedure MatrixTranslate(var S: TSkHighState; Context: Pointer);
var I: LongInt; M: PSingle;
begin
  M := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := S.R[I] + M[0];
    S.G[I] := S.G[I] + M[1];
  end;
end;

{ the two factors, and then the move }
procedure MatrixScaleTranslate(var S: TSkHighState; Context: Pointer);
var M: PSingle; Line: array[0..1] of Single;
begin
  M := Context;
  Line[0] := M[0];
  Line[1] := M[2];
  SkLanesLine(@S.R, @S.R, @Line, FoursOf(S));
  Line[0] := M[1];
  Line[1] := M[3];
  SkLanesLine(@S.G, @S.G, @Line, FoursOf(S));
end;

{ the full matrix of the plane }
procedure Matrix2x3(var S: TSkHighState; Context: Pointer);
var M: PSingle; X, Y: TSkLanes;
begin
  M := Context;
  SkLanesLine(@X, @S.G, @M[1], FoursOf(S));
  SkLanesAddScaled(@X, @S.R, @M[0], FoursOf(S));
  SkLanesLine(@Y, @S.G, @M[4], FoursOf(S));
  SkLanesAddScaled(@Y, @S.R, @M[3], FoursOf(S));
  { both were needed for both results }
  S.R := X;
  S.G := Y;
end;

{ things that are further away get smaller }
procedure MatrixPerspective(var S: TSkHighState; Context: Pointer);
var I: LongInt; M: PSingle; R, G, Z: Single;
begin
  M := Context;
  for I := 0 to S.Count - 1 do
  begin
    R := S.R[I];
    G := S.G[I];
    { divided by how far away it is }
    Z := Single(1) / Mad(R, M[6], Mad(G, M[7], M[8]));
    S.R[I] := Mad(R, M[0], Mad(G, M[1], M[2])) * Z;
    S.G[I] := Mad(R, M[3], Mad(G, M[4], M[5])) * Z;
  end;
end;

procedure RepeatX(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkTileContext;
begin
  C := Context;
  { as if the picture began anew }
  for I := 0 to S.Count - 1 do S.R[I] := S.R[I] - SkFloor(S.R[I] * C.InvScale) * C.Scale;
end;

procedure RepeatY(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkTileContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do S.G[I] := S.G[I] - SkFloor(S.G[I] * C.InvScale) * C.Scale;
end;

{ every second picture is turned round }
function Mirror(V: Single; C: PSkTileContext): Single;
var U, S, M: Single;
begin
  { it is the same again after two widths }
  U := V - SkFloor(V * C.InvScale * Single(0.5)) * Single(2) * C.Scale;
  S := SkFloor(U * C.InvScale);
  { the second half runs backwards }
  M := U - Single(2) * S * (U - C.Scale);
  { a tiny step, so that no pixel beyond the edge is read }
  Result := SingleOf(BitsOf(M) + LongWord(C.MirrorBiasDir * LongInt(Trunc(S))));
end;

procedure MirrorX(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  { the same in both directions }
  for I := 0 to S.Count - 1 do S.R[I] := Mirror(S.R[I], Context);
end;

procedure MirrorY(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.G[I] := Mirror(S.G[I], Context);
end;

{ for gradients, which go from 0 to 1 }
procedure ClampX1(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.R[I] := Clamp01(S.R[I]);
end;

{ only what is behind the point }
procedure RepeatX1(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  { rounding may have left 0 to 1 by a little }
  for I := 0 to S.Count - 1 do S.R[I] := Clamp01(Fract(S.R[I]));
end;

procedure MirrorX1(var S: TSkHighState; Context: Pointer);
var I: LongInt; T: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    T := S.R[I] - Single(1);
    { up and down between 0 and 1 }
    S.R[I] := Clamp01(Abs(Single(T - Two(SkFloor(T * Single(0.5))) - Single(1))));
  end;
end;

{ the nearest place that may be read }
procedure ClampXAndY(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkCoordClampContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := Min(C.MaxX, Max(C.MinX, S.R[I]));
    S.G[I] := Min(C.MaxY, Max(C.MinY, S.G[I]));
  end;
end;

{ 0 and the end are not within, but Edge can be }
function IsWithin(V, Limit, Edge: Single): Boolean; inline;
begin
  Result := ((0 < V) and (V < Limit)) or (V = Edge);
end;

{ all bits, or none }
function MaskOf(Condition: Boolean): LongWord; inline;
begin
  if Condition then Result := $FFFFFFFF else Result := 0;
end;

{ which pixels are beyond the edge }
procedure DecalX(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkDecalTileContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do C.Mask[I] := MaskOf(IsWithin(S.R[I], C.LimitX, C.InclusiveEdgeX));
end;

procedure DecalY(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkDecalTileContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do C.Mask[I] := MaskOf(IsWithin(S.G[I], C.LimitY, C.InclusiveEdgeY));
end;

{ both at once }
procedure DecalXAndY(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkDecalTileContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
    C.Mask[I] := MaskOf(IsWithin(S.R[I], C.LimitX, C.InclusiveEdgeX)
      and IsWithin(S.G[I], C.LimitY, C.InclusiveEdgeY));
end;

{ the pixels that a mask does not have become transparent }
procedure ApplyVectorMask(var S: TSkHighState; Context: Pointer);
type PMaskLanes = ^TSkMaskLanes;
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
    { beyond the edge }
    if PMaskLanes(Context)[I] = 0 then
    begin
      S.R[I] := 0;
      S.G[I] := 0;
      S.B[I] := 0;
      S.A[I] := 0;
    end;
end;

{ ---- gradients --------------------------------------------------------------------- }

{ the colour of a gradient at the place T }
procedure LookUp(var S: TSkHighState; I: LongInt; C: PSkGradientContext; Stop: LongInt); inline;
var T: Single;
begin
  T := S.R[I];
  { a line for each channel }
  S.R[I] := Mad(T, C.Factors[0][Stop], C.Biases[0][Stop]);
  S.G[I] := Mad(T, C.Factors[1][Stop], C.Biases[1][Stop]);
  S.B[I] := Mad(T, C.Factors[2][Stop], C.Biases[2][Stop]);
  S.A[I] := Mad(T, C.Factors[3][Stop], C.Biases[3][Stop]);
end;

procedure EvenlySpacedGradient(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkGradientContext; Last: Single;
begin
  C := Context;
  Last := C.StopCount - 1;
  { all stops are equally far apart, so the place says which one it is }
  for I := 0 to S.Count - 1 do LookUp(S, I, C, Trunc(S.R[I] * Last));
end;

procedure Gradient(var S: TSkHighState; Context: Pointer);
var I, J, Stop: LongInt; C: PSkGradientContext; T: Single;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    T := S.R[I];
    Stop := 0;
    { as many as there are stops before the place }
    for J := 1 to C.StopCount - 1 do
      if T >= C.Ts[J] then Inc(Stop);
    LookUp(S, I, C, Stop);
  end;
end;

{ one line for all of it }
procedure EvenlySpaced2StopGradient(var S: TSkHighState; Context: Pointer);
var
  I: LongInt;
  C: PSkTwoStopContext;
  Lines: array[0..3, 0..1] of Single;
begin
  C := Context;
  for I := 0 to 3 do
  begin
    Lines[I][0] := C.Factor[I];
    Lines[I][1] := C.Bias[I];
  end;
  { the place is in R, so that one comes last }
  SkLanesLine(@S.G, @S.R, @Lines[1], FoursOf(S));
  SkLanesLine(@S.B, @S.R, @Lines[2], FoursOf(S));
  SkLanesLine(@S.A, @S.R, @Lines[3], FoursOf(S));
  SkLanesLine(@S.R, @S.R, @Lines[0], FoursOf(S));
end;

{ once around is 1 }
procedure XYToUnitAngle(var S: TSkHighState; Context: Pointer);
var I: LongInt; XAbs, YAbs, Slope, Square, Phi: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    XAbs := Abs(S.R[I]);
    YAbs := Abs(S.G[I]);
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
    if S.R[I] < 0 then Phi := Single(0.5) - Phi;
    if S.G[I] < 0 then Phi := Single(1) - Phi;
    { 0 / 0 }
    if Phi <> Phi then Phi := 0;
    S.R[I] := Phi;
  end;
end;

{ how far it is from the middle }
procedure XYToRadius(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.R[I] := Sqrt(Single(S.R[I] * S.R[I] + S.G[I] * S.G[I]));
end;

{ mirrored }
procedure NegateX(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.R[I] := -S.R[I];
end;

{ circles of the same size }
procedure XYTo2ptConicalStrip(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkConicalContext;
begin
  C := Context;
  { of the two circles through this place the later one }
  for I := 0 to S.Count - 1 do S.R[I] := S.R[I] + Single(Sqrt(Single(C.P0 - S.G[I] * S.G[I])));
end;

{ the place where the lines meet lies on one circle }
procedure XYTo2ptConicalFocalOnCircle(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.R[I] := S.R[I] + S.G[I] * S.G[I] / S.R[I];
end;

{ one circle is inside of the other }
procedure XYTo2ptConicalWellBehaved(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkConicalContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
    S.R[I] := Single(Sqrt(Single(S.R[I] * S.R[I] + S.G[I] * S.G[I]))) - S.R[I] * C.P0;
end;

{ of two results the larger one }
procedure XYTo2ptConicalGreater(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkConicalContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
    S.R[I] := Single(Sqrt(Single(S.R[I] * S.R[I] - S.G[I] * S.G[I]))) - S.R[I] * C.P0;
end;

{ of two results the smaller one }
procedure XYTo2ptConicalSmaller(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkConicalContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
    S.R[I] := -Single(Sqrt(Single(S.R[I] * S.R[I] - S.G[I] * S.G[I]))) - S.R[I] * C.P0;
end;

{ the place where the lines meet was moved to 0, so it is added again }
procedure Alter2ptConicalCompensateFocal(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkConicalContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do S.R[I] := S.R[I] + C.P1;
end;

{ the circles were exchanged }
procedure Alter2ptConicalUnswap(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.R[I] := Single(1) - S.R[I];
end;

{ no circle goes through this place }
procedure Mask2ptConicalNaN(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkConicalContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { what is not a number is not equal to itself }
    C.Mask[I] := MaskOf(S.R[I] = S.R[I]);
    if C.Mask[I] = 0 then S.R[I] := 0;
  end;
end;

procedure Mask2ptConicalDegenerates(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkConicalContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { nothing is drawn for numbers that are not above 0 }
    C.Mask[I] := MaskOf(S.R[I] > 0);
    if C.Mask[I] = 0 then S.R[I] := 0;
  end;
end;

{ ---- colour spaces ----------------------------------------------------------------- }

{ the numbers go down the columns }
procedure Matrix3x3(var S: TSkHighState; Context: Pointer);
var I: LongInt; M: PSingle; R, G, B: Single;
begin
  M := Context;
  for I := 0 to S.Count - 1 do
  begin
    { kept, as each result needs all of them }
    R := S.R[I];
    G := S.G[I];
    B := S.B[I];
    { the numbers lie along the columns }
    S.R[I] := Mad(R, M[0], Mad(G, M[3], B * M[6]));
    S.G[I] := Mad(R, M[1], Mad(G, M[4], B * M[7]));
    S.B[I] := Mad(R, M[2], Mad(G, M[5], B * M[8]));
  end;
end;

{ with something added at the end }
procedure Matrix3x4(var S: TSkHighState; Context: Pointer);
var I: LongInt; M: PSingle; R, G, B: Single;
begin
  M := Context;
  for I := 0 to S.Count - 1 do
  begin
    R := S.R[I];
    G := S.G[I];
    B := S.B[I];
    S.R[I] := Mad(R, M[0], Mad(G, M[3], Mad(B, M[6], M[9])));
    S.G[I] := Mad(R, M[1], Mad(G, M[4], Mad(B, M[7], M[10])));
    S.B[I] := Mad(R, M[2], Mad(G, M[5], Mad(B, M[8], M[11])));
  end;
end;

{ and these along the rows }
procedure Matrix4x5(var S: TSkHighState; Context: Pointer);
var
  I: LongInt;
  M: PSingle;
  Results: array[0..3] of TSkLanes;
begin
  M := Context;
  { one after the other, as all four are needed for each }
  for I := 0 to 3 do
  begin
    SkLanesLine(@Results[I], @S.A, @M[3], FoursOf(S));
    SkLanesAddScaled(@Results[I], @S.B, @M[2], FoursOf(S));
    SkLanesAddScaled(@Results[I], @S.G, @M[1], FoursOf(S));
    SkLanesAddScaled(@Results[I], @S.R, @M[0], FoursOf(S));
    Inc(M, 5);
  end;
  S.R := Results[0];
  S.G := Results[1];
  S.B := Results[2];
  S.A := Results[3];
end;

{ the curve of a colour space }
procedure Parametric(var S: TSkHighState; Context: Pointer);
type PTransfer = ^TSkTransferFunction;
var I: LongInt; C: PTransfer;

  function Transfer(V: Single): Single;
  var Sign: LongWord;
  begin
    { the curve is the same below 0, only with the other sign }
    Sign := BitsOf(V) and $80000000;
    V := SingleOf(BitsOf(V) xor Sign);
    { a line for dark ones, and a power for the rest }
    if V <= C.D then Result := Mad(C.C, V, C.F)
    else Result := ApproximatePow(Mad(C.A, V, C.B), C.G) + C.E;
    Result := SingleOf(BitsOf(Result) or Sign);
  end;

begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { alpha has no curve }
    S.R[I] := Transfer(S.R[I]);
    S.G[I] := Transfer(S.G[I]);
    S.B[I] := Transfer(S.B[I]);
  end;
end;

procedure Gamma(var S: TSkHighState; Context: Pointer);
var I: LongInt; G: Single;

  function Transfer(V: Single): Single;
  var Sign: LongWord;
  begin
    { the curve is the same below 0, only with the other sign }
    Sign := BitsOf(V) and $80000000;
    V := SingleOf(BitsOf(V) xor Sign);
    Result := SingleOf(BitsOf(ApproximatePow(V, G)) or Sign);
  end;

begin
  { only a power }
  G := PSingle(Context)^;
  for I := 0 to S.Count - 1 do
  begin
    S.R[I] := Transfer(S.R[I]);
    S.G[I] := Transfer(S.G[I]);
    S.B[I] := Transfer(S.B[I]);
  end;
end;

{ from Lab, with the formulas of the standard }
procedure CssLabToXYZ(var S: TSkHighState; Context: Pointer);
const
  kK: Single = 24389 / 27;
  kE: Single = 216 / 24389;
  kX: Single = 0.3457;
  kY: Single = 0.3585;
var I: LongInt; FX, FY, FZ, D50X, D50Z, Limit: Single;

  { the cube, but a line near 0 }
  function Undo(F: Single): Single;
  begin
    { a cube, or a line for the dark ones }
    Result := F * F * F;
    if not (Result > kE) then Result := (Single(116) * F - Single(16)) * Single(Single(1) / kK);
  end;

begin
  { the white of D50 }
  D50X := kX / kY;
  D50Z := Single(Single(Single(1) - kX) - kY) / kY;
  Limit := kK * kE;
  for I := 0 to S.Count - 1 do
  begin
    { brightness, and the two directions of colour }
    FY := (S.R[I] + Single(16)) * Single(1 / 116);
    FX := S.G[I] * Single(1 / 500) + FY;
    FZ := FY - S.B[I] * Single(1 / 200);
    if S.R[I] > Limit then S.G[I] := FY * FY * FY else S.G[I] := S.R[I] * Single(Single(1) / kK);
    S.R[I] := Undo(FX) * D50X;
    S.B[I] := Undo(FZ) * D50Z;
  end;
end;

{ from the cube roots of the three kinds of light an eye sees }
procedure SetFromLMS(var S: TSkHighState; I: LongInt; L, M, N: Single); inline;
begin
  { back from the cube roots }
  L := L * L * L;
  M := M * M * M;
  N := N * N * N;
  { to red, green and blue as light }
  S.R[I] := Single(4.0767416621) * L - Single(3.3077115913) * M + Single(0.2309699292) * N;
  S.G[I] := Single(-1.2684380046) * L + Single(2.6097574011) * M - Single(0.3413193965) * N;
  S.B[I] := Single(-0.0041960863) * L - Single(0.7034186147) * M + Single(1.7076147010) * N;
end;

{ the newer space, made for screens }
procedure CssOklabToLinearSRGB(var S: TSkHighState; Context: Pointer);
var I: LongInt; R, G, B: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    R := S.R[I];
    G := S.G[I];
    B := S.B[I];
    { to the three kinds of cells in the eye }
    SetFromLMS(S, I, R + Single(0.3963377774) * G + Single(0.2158037573) * B,
      R - Single(0.1055613458) * G - Single(0.0638541728) * B,
      R - Single(0.0894841775) * G - Single(1.2914855480) * B);
  end;
end;

{ a hue is an angle }
procedure CssHCLToLab(var S: TSkHighState; Context: Pointer);
var I: LongInt; Angle, C: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    { from degrees to radians }
    Angle := S.R[I] * Single(kPi / Single(180));
    C := S.G[I];
    S.R[I] := S.B[I];
    { the angle and the length become two directions }
    S.G[I] := C * CosineOf(Angle);
    S.B[I] := C * SineOf(Angle);
  end;
end;

{ the rest, which is never below 0 }
function ModOf(X, Y: Single): Single;
begin
  Result := NMad(Y, SkFloor(X * Single(Single(1) / Y)), X);
end;

{ hue, saturation and lightness }
procedure SetFromHSL(var S: TSkHighState; I: LongInt; H, Sat, L: Single);
var A: Single;

  function Channel(N: Single): Single;
  var K: Single;
  begin
    { which twelfth of the circle, counted from N }
    K := ModOf(N + H * Single(1 / 30), 12);
    Result := L - A * Max(-1, Min(Min(K - Single(3), Single(9) - K), 1));
  end;

begin
  H := ModOf(H, 360);
  { from percent }
  Sat := Sat * Single(0.01);
  L := L * Single(0.01);
  { how strong the colour can be at this lightness }
  A := Sat * Min(L, Single(1) - L);
  { the three are a third of the circle apart }
  S.R[I] := Channel(0);
  S.G[I] := Channel(8);
  S.B[I] := Channel(4);
end;

procedure CssHSLToSRGB(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  { pixel by pixel }
  for I := 0 to S.Count - 1 do SetFromHSL(S, I, S.R[I], S.G[I], S.B[I]);
end;

{ a hue with white and black in it }
procedure CssHWBToSRGB(var S: TSkHighState; Context: Pointer);
var I: LongInt; W, K, Gray, Rest: Single;
begin
  for I := 0 to S.Count - 1 do
  begin
    W := S.G[I] * Single(0.01);
    K := S.B[I] * Single(0.01);
    { more white and black than there is room for, so only grey is left }
    if W + K >= 1 then
    begin
      Gray := W / (W + K);
      S.R[I] := Gray;
      S.G[I] := Gray;
      S.B[I] := Gray;
    end
    else
    begin
      { the pure colour, and then white and black with it }
      SetFromHSL(S, I, S.R[I], 100, 50);
      Rest := Single(1) - W - K;
      S.R[I] := S.R[I] * Rest + W;
      S.G[I] := S.G[I] * Rest + W;
      S.B[I] := S.B[I] * Rest + W;
    end;
  end;
end;

{ how bright a colour is becomes its alpha }
procedure LuminanceToAlpha(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    S.A[I] := S.R[I] * Single(0.2126) + S.G[I] * Single(0.7152) + S.B[I] * Single(0.0722);
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
  end;
end;

{ the colour filter of masks }
procedure Luma(var S: TSkHighState; Context: Pointer);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    { the share of each colour }
    S.A[I] := S.R[I] * Single(0.2126) + S.G[I] * Single(0.7152) + S.B[I] * Single(0.0722);
    { between 0 and 1 }
    if S.A[I] < 0 then S.A[I] := 0
    else if S.A[I] > 1 then S.A[I] := 1;
    S.R[I] := 0;
    S.G[I] := 0;
    S.B[I] := 0;
  end;
end;

{ each byte is looked up }
procedure ByteTables(var S: TSkHighState; Context: Pointer);
var I: LongInt; T: PSkTablesContext;
begin
  T := Context;
  for I := 0 to S.Count - 1 do
  begin
    { each colour through a table of its own }
    S.R[I] := FromByte(T.R[ToByte(S.R[I])]);
    S.G[I] := FromByte(T.G[ToByte(S.G[I])]);
    S.B[I] := FromByte(T.B[ToByte(S.B[I])]);
    S.A[I] := FromByte(T.A[ToByte(S.A[I])]);
  end;
end;

{ ---- pictures ---------------------------------------------------------------------- }

procedure SavePlace(var S: TSkHighState; C: PSkSamplerContext);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do
  begin
    C.X[I] := S.R[I];
    C.Y[I] := S.G[I];
    { how far it is beyond the middle of the pixel before it }
    C.FX[I] := Fract(S.R[I] + Single(0.5));
    C.FY[I] := Fract(S.G[I] + Single(0.5));
    { nothing was added up yet }
    S.DR[I] := 0;
    S.DG[I] := 0;
    S.DB[I] := 0;
    S.DA[I] := 0;
  end;
end;

{ adds one neighbour to the sum }
procedure Accumulate(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkSamplerContext; Scale: Single;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { how much this neighbour counts }
    Scale := C.ScaleX[I] * C.ScaleY[I];
    S.DR[I] := Mad(Scale, S.R[I], S.DR[I]);
    S.DG[I] := Mad(Scale, S.G[I], S.DG[I]);
    S.DB[I] := Mad(Scale, S.B[I], S.DB[I]);
    S.DA[I] := Mad(Scale, S.A[I], S.DA[I]);
  end;
end;

{ keeps the place for all four neighbours }
procedure BilinearSetup(var S: TSkHighState; Context: Pointer);
begin
  SavePlace(S, Context);
end;

{ the neighbour to the left }
procedure BilinearNX(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkSamplerContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { the neighbour to the left, which counts more the nearer it is }
    S.R[I] := C.X[I] - Single(0.5);
    C.ScaleX[I] := Single(1) - C.FX[I];
  end;
end;

procedure BilinearPX(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkSamplerContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { the neighbour to the right }
    S.R[I] := C.X[I] + Single(0.5);
    { the nearer, the more }
    C.ScaleX[I] := C.FX[I];
  end;
end;

{ the one above }
procedure BilinearNY(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkSamplerContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.G[I] := C.Y[I] - Single(0.5);
    C.ScaleY[I] := Single(1) - C.FY[I];
  end;
end;

{ the one below }
procedure BilinearPY(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkSamplerContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    S.G[I] := C.Y[I] + Single(0.5);
    C.ScaleY[I] := C.FY[I];
  end;
end;

{ the weight is a curve with four numbers }
function BicubicWeight(W: PSingle; Index: LongInt; T: Single): Single;
begin
  { a curve of the third degree }
  Result := Mad(T, Mad(T, Mad(T, W[Index + 12], W[Index + 8]), W[Index + 4]), W[Index]);
end;

procedure BicubicSetup(var S: TSkHighState; Context: Pointer);
var I, J: LongInt; C: PSkSamplerContext;
begin
  C := Context;
  SavePlace(S, C);
  { how much each of the four neighbours counts, in both directions }
  for J := 0 to 3 do
    for I := 0 to S.Count - 1 do
    begin
      C.WX[J][I] := BicubicWeight(@C.Weights[0], J, C.FX[I]);
      C.WY[J][I] := BicubicWeight(@C.Weights[0], J, C.FY[I]);
    end;
end;

{ one of the four columns }
procedure BicubicX(var S: TSkHighState; C: PSkSamplerContext; Which: LongInt; Offset: Single);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.R[I] := C.X[I] + Offset;
  C.ScaleX := C.WX[Which];
end;

{ one of the four rows }
procedure BicubicY(var S: TSkHighState; C: PSkSamplerContext; Which: LongInt; Offset: Single);
var I: LongInt;
begin
  for I := 0 to S.Count - 1 do S.G[I] := C.Y[I] + Offset;
  C.ScaleY := C.WY[Which];
end;

{ one and a half pixels to the left, and so on to the right }
procedure BicubicN3X(var S: TSkHighState; Context: Pointer); begin BicubicX(S, Context, 0, -1.5); end;
procedure BicubicN1X(var S: TSkHighState; Context: Pointer); begin BicubicX(S, Context, 1, -0.5); end;
procedure BicubicP1X(var S: TSkHighState; Context: Pointer); begin BicubicX(S, Context, 2, 0.5); end;
procedure BicubicP3X(var S: TSkHighState; Context: Pointer); begin BicubicX(S, Context, 3, 1.5); end;
{ the same from the top to the bottom }
procedure BicubicN3Y(var S: TSkHighState; Context: Pointer); begin BicubicY(S, Context, 0, -1.5); end;
procedure BicubicN1Y(var S: TSkHighState; Context: Pointer); begin BicubicY(S, Context, 1, -0.5); end;
procedure BicubicP1Y(var S: TSkHighState; Context: Pointer); begin BicubicY(S, Context, 2, 0.5); end;
procedure BicubicP3Y(var S: TSkHighState; Context: Pointer); begin BicubicY(S, Context, 3, 1.5); end;

{ four neighbours in one step, without a repeat }
procedure BilerpClampN32(var S: TSkHighState; Context: Pointer);
var
  I, PX, PY: LongInt; C: PSkGatherContext;
  X, Y, FX, FY, SX, SY, Area, R, G, B, A, SR, SG, SB, SA: Single;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    X := S.R[I];
    Y := S.G[I];
    { how far it is beyond the middle of the pixel before it }
    FX := Fract(X + Single(0.5));
    FY := Fract(Y + Single(0.5));
    R := 0;
    G := 0;
    B := 0;
    A := 0;
    for PY := 0 to 1 do
      for PX := 0 to 1 do
      begin
        FromN32(PLongWord(C.Pixels)[IndexOf(C, X + Single(PX - 0.5), Y + Single(PY - 0.5))], SR, SG, SB, SA);
        { the nearer it is the more it counts }
        if PX = 1 then SX := FX else SX := Single(1) - FX;
        if PY = 1 then SY := FY else SY := Single(1) - FY;
        Area := SX * SY;
        R := R + SR * Area;
        G := G + SG * Area;
        B := B + SB * Area;
        A := A + SA * Area;
      end;
    S.R[I] := R;
    { the sum of the four }
    S.G[I] := G;
    S.B[I] := B;
    S.A[I] := A;
  end;
end;

{ sixteen neighbours in one step }
procedure BicubicClampN32(var S: TSkHighState; Context: Pointer);
var
  I, J, PX, PY: LongInt; C: PSkGatherContext;
  X, Y, FX, FY, SampleX, SampleY, Scale, R, G, B, A, SR, SG, SB, SA: Single;
  ScaleX, ScaleY: array[0..3] of Single;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    X := S.R[I];
    Y := S.G[I];
    { how far it is between two pixels }
    FX := Fract(X + Single(0.5));
    FY := Fract(Y + Single(0.5));
    { how much each of the four neighbours counts, in both directions }
    for J := 0 to 3 do
    begin
      ScaleX[J] := BicubicWeight(@C.Weights[0], J, FX);
      ScaleY[J] := BicubicWeight(@C.Weights[0], J, FY);
    end;
    R := 0;
    G := 0;
    B := 0;
    A := 0;
    { the first one is one and a half pixels before }
    SampleY := Y - Single(1.5);
    for PY := 0 to 3 do
    begin
      { from left to right }
      SampleX := X - Single(1.5);
      for PX := 0 to 3 do
      begin
        Scale := ScaleX[PX] * ScaleY[PY];
        { beyond the edge the last pixel is read }
        FromN32(PLongWord(C.Pixels)[IndexOf(C, SampleX, SampleY)], SR, SG, SB, SA);
        R := Mad(Scale, SR, R);
        G := Mad(Scale, SG, G);
        B := Mad(Scale, SB, B);
        A := Mad(Scale, SA, A);
        { one further }
        SampleX := SampleX + Single(1);
      end;
      { one row further }
      SampleY := SampleY + Single(1);
    end;
    S.R[I] := R;
    S.G[I] := G;
    S.B[I] := B;
    S.A[I] := A;
  end;
end;

{ both sizes are read at the same place }
procedure MipmapLinearInit(var S: TSkHighState; Context: Pointer);
begin
  PSkMipmapContext(Context).X := S.R;
  PSkMipmapContext(Context).Y := S.G;
end;

procedure MipmapLinearUpdate(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkMipmapContext;
begin
  { the colours of the larger picture are kept while the smaller one is read }
  C := Context;
  C.R := S.R;
  C.G := S.G;
  C.B := S.B;
  C.A := S.A;
  for I := 0 to S.Count - 1 do
  begin
    { the same place in the smaller picture }
    S.R[I] := C.X[I] * C.ScaleX;
    S.G[I] := C.Y[I] * C.ScaleY;
  end;
end;

{ between the two of them }
procedure MipmapLinearFinish(var S: TSkHighState; Context: Pointer);
var I: LongInt; C: PSkMipmapContext;
begin
  C := Context;
  for I := 0 to S.Count - 1 do
  begin
    { both pictures are mixed }
    S.R[I] := Lerp(C.R[I], S.R[I], C.LowerWeight);
    S.G[I] := Lerp(C.G[I], S.G[I], C.LowerWeight);
    S.B[I] := Lerp(C.B[I], S.B[I], C.LowerWeight);
    S.A[I] := Lerp(C.A[I], S.A[I], C.LowerWeight);
  end;
end;

procedure RunCustom(var S: TSkHighState; Context: Pointer);
begin
  TSkPipelineStep(Context).Run(S);
end;

{ ---- the table --------------------------------------------------------------------- }

const
  kStages: array[TSkPipelineOp] of TSkHighStage = (
    @MoveSrcDst, @MoveDstSrc, @SwapSrcDst, @StageClamp01, @StageClampA01, @ClampGamut, @Premul,
    @ForceOpaque, @SetRGB, @BlackColor, @WhiteColor, @UniformColor, @SeedShader, @LoadA8,
    @LoadA8Dst, @StoreA8, @GatherA8, @LoadN32, @LoadN32Dst, @StoreN32, @GatherN32,
    @LuminanceToAlpha, @BilerpClampN32, @LoadSrc, @StoreSrc, @StoreSrcA, @LoadDst, @StoreDst,
    @ScaleU8, @Scale1Float, @LerpU8, @Lerp1Float, @DstATop, @DstIn, @DstOut, @DstOver, @SrcATop,
    @SrcIn, @SrcOut, @SrcOver, @Clear, @Modulate, @Multiply, @Plus, @Screen, @XOrStage, @Darken,
    @Difference, @Exclusion, @HardLight, @Lighten, @Overlay, @MatrixTranslate,
    @MatrixScaleTranslate, @Matrix2x3, @MatrixPerspective, @DecalX, @DecalY, @DecalXAndY,
    @ApplyVectorMask, @ClampX1, @MirrorX1, @RepeatX1, @ClampXAndY, @EvenlySpacedGradient,
    @Gradient, @EvenlySpaced2StopGradient, @XYToUnitAngle, @XYToRadius, @SrcOverN32, @SetRGB,
    @UniformColor, @Unpremul, @UnpremulPolar, @Dither, @LoadF32, @StoreF32, @ColorBurn, @ColorDodge,
    @SoftLight, @Hue, @Saturation, @ColorStage, @Luminosity, @Matrix3x3, @Matrix3x4, @Matrix4x5,
    @Parametric, @Gamma, @CssLabToXYZ, @CssOklabToLinearSRGB, @CssHCLToLab,
    @CssHSLToSRGB, @CssHWBToSRGB, @ByteTables, @Luma, @MirrorX, @RepeatX, @MirrorY,
    @RepeatY, @NegateX, @BilinearSetup, @BilinearNX, @BilinearPX, @BilinearNY, @BilinearPY,
    @Accumulate, @BicubicSetup, @BicubicN3X, @BicubicN1X, @BicubicP1X, @BicubicP3X, @BicubicN3Y,
    @BicubicN1Y, @BicubicP1Y, @BicubicP3Y, @BicubicClampN32, @BilerpClampN32, @MipmapLinearInit,
    @MipmapLinearUpdate, @MipmapLinearFinish, @ApplyVectorMask, @XYTo2ptConicalStrip,
    @XYTo2ptConicalFocalOnCircle, @XYTo2ptConicalWellBehaved, @XYTo2ptConicalSmaller,
    @XYTo2ptConicalGreater, @Mask2ptConicalNaN, @Mask2ptConicalDegenerates,
    @Alter2ptConicalCompensateFocal, @Alter2ptConicalUnswap, @RunCustom
  );

{ there is one for each step }
function SkHighStage(Op: TSkPipelineOp): TSkHighStage;
begin
  Result := kStages[Op];
end;

initialization
  MakeDitherRows;
end.
