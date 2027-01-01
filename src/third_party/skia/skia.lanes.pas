{ skia.lanes - what the steps of the raster pipeline and the blur calculate, for several pixels at once with the vector
  instructions of the processor. After src/opts/SkRasterPipeline_opts.h and
    src/core/SkBlurEngine.cpp of the Skia that is
  in Chromium 150. Copyright 2018, 2024 Google LLC. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/skia.txt.

  The steps keep one array for each channel, so a register holds the same channel of four pixels. Each loop is here
  twice, as in skia.opts: with "Plain" behind its name in Pascal, for any processor and as the description of what comes
  out, and in assembly. tests/skia_opts_unittest.pas looks after both giving the same bits.

  Fours is how many times four numbers are worked on, at least once. What is left of a row is done by the steps
  themselves.

  What is different here:
  - A product and a sum are rounded only once, as on the PCs with AVX2 whose results Skia's are compared with. Only SSE2
    and NEON are used here, and SSE2 has no such instruction. So it is done with twice the digits, two at a time. }
unit skia.lanes;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$excessprecision off}{$pointermath on}

interface

type
  { a number of steps along a row or column that is blurred. See TPass.Segment in skia.blur_engine }
  PSkBlurRun = ^TSkBlurRun;
  TSkBlurRun = record
    { the old values that the three sums lose, four numbers for each pixel, one behind the other }
    Olds: array[0..2] of PLongWord;
    { and the pixels, which are so many bytes apart }
    Src, Dst: PByte;
    SrcStep, DstStep: PtrInt;
    { three times four }
    Sums: PLongWord;
    Count: PtrInt;
    { what to multiply with, instead of a division }
    Factor: LongWord;
  end;

{ Dst := X * Line[0] + Line[1] }
procedure SkLanesLine(Dst, X, Line: PSingle; Fours: PtrInt);
{ Dst := X * Factor^ + Dst }
procedure SkLanesAddScaled(Dst, X, Factor: PSingle; Fours: PtrInt);
{ Dst := X * Y + Dst }
procedure SkLanesAddProduct(Dst, X, Y: PSingle; Fours: PtrInt);
{ Dst := X * Factor^ + Dst, but no less than 0 and no more than Most. Factor is what lies directly before X }
procedure SkLanesDither(Dst, X, Most: PSingle; Fours: PtrInt);
{ Pixels to four rows of 16 numbers from 0 to 1: red, green, blue and alpha }
procedure SkLanesLoad(Colors: PSingle; Src: PLongWord; Fours: PtrInt);
{ and back }
procedure SkLanesStore(Dst: PLongWord; Colors: PSingle; Fours: PtrInt);
procedure SkLanesBlur(Run: PSkBlurRun);

procedure SkLanesLinePlain(Dst, X, Line: PSingle; Fours: PtrInt);
procedure SkLanesAddScaledPlain(Dst, X, Factor: PSingle; Fours: PtrInt);
procedure SkLanesAddProductPlain(Dst, X, Y: PSingle; Fours: PtrInt);
procedure SkLanesDitherPlain(Dst, X, Most: PSingle; Fours: PtrInt);
procedure SkLanesLoadPlain(Colors: PSingle; Src: PLongWord; Fours: PtrInt);
procedure SkLanesStorePlain(Dst: PLongWord; Colors: PSingle; Fours: PtrInt);
procedure SkLanesBlurPlain(Run: PSkBlurRun);

implementation

const
  { how many numbers there are in the row of a channel }
  kRow = 16;

{ rounded once }
function Mad(F, M, A: Single): Single; inline;
begin
  Result := Double(F) * Double(M) + Double(A);
end;

procedure SkLanesLinePlain(Dst, X, Line: PSingle; Fours: PtrInt);
var
  I: PtrInt;
begin
  for I := 0 to Fours * 4 - 1 do
    Dst[I] := Mad(X[I], Line[0], Line[1]);
end;

procedure SkLanesAddScaledPlain(Dst, X, Factor: PSingle; Fours: PtrInt);
var
  I: PtrInt;
begin
  for I := 0 to Fours * 4 - 1 do
    Dst[I] := Mad(X[I], Factor^, Dst[I]);
end;

procedure SkLanesAddProductPlain(Dst, X, Y: PSingle; Fours: PtrInt);
var
  I: PtrInt;
begin
  for I := 0 to Fours * 4 - 1 do
    Dst[I] := Mad(X[I], Y[I], Dst[I]);
end;

procedure SkLanesDitherPlain(Dst, X, Most: PSingle; Fours: PtrInt);
var
  I: PtrInt;
  Value: Single;
begin
  for I := 0 to Fours * 4 - 1 do
  begin
    Value := Mad(X[I], X[-1], Dst[I]);
    { in this order, as a comparison with something that is no number is never true }
    if not (Value < Most[I]) then Value := Most[I];
    if 0 > Value then Value := 0;
    Dst[I] := Value;
  end;
end;

procedure SkLanesLoadPlain(Colors: PSingle; Src: PLongWord; Fours: PtrInt);
var
  I, Channel: PtrInt;
begin
  for I := 0 to Fours * 4 - 1 do
  begin
    { blue lies at the lowest place }
    for Channel := 0 to 2 do
      Colors[Channel * kRow + I] := Single(LongInt(Src[I] shr (16 - Channel * 8) and 255)) * Single(1 / 255);
    Colors[3 * kRow + I] := Single(LongInt(Src[I] shr 24)) * Single(1 / 255);
  end;
end;

procedure SkLanesStorePlain(Dst: PLongWord; Colors: PSingle; Fours: PtrInt);

  function ToByte(X: Single): LongWord;
  begin
    X := X * Single(255);
    if 0 > X then X := 0;
    if not (X < 255) then X := 255;
    Result := Round(X);
  end;

var
  I: PtrInt;
begin
  for I := 0 to Fours * 4 - 1 do
    Dst[I] := ToByte(Colors[2 * kRow + I]) or ToByte(Colors[kRow + I]) shl 8 or ToByte(Colors[I]) shl 16
      or ToByte(Colors[3 * kRow + I]) shl 24;
end;

procedure SkLanesBlurPlain(Run: PSkBlurRun);
var
  I, Step: PtrInt;
  Edge, Made: LongWord;
  B0, B1, B2, S: PLongWord;
  Src, Dst: PByte;
begin
  B0 := Run.Olds[0];
  B1 := Run.Olds[1];
  B2 := Run.Olds[2];
  S := Run.Sums;
  Src := Run.Src;
  Dst := Run.Dst;
  { one pixel goes in and one comes out }
  for Step := 1 to Run.Count do
  begin
    Made := 0;
    { each channel by itself }
    for I := 0 to 3 do
    begin
      Edge := Src[I];
      { each sum gets the new value, hands itself to the next one, and loses the oldest }
      Inc(S[I], Edge);
      Inc(S[4 + I], S[I]);
      Inc(S[8 + I], S[4 + I]);
      { divided by the number of values in it }
      Made := Made or (LongWord(QWord(S[8 + I]) * Run.Factor shr 32) and 255) shl (I * 8);
      { the oldest value of the last sum }
      Dec(S[8 + I], B2[I]);
      B2[I] := S[4 + I];
      Dec(S[4 + I], B1[I]);
      B1[I] := S[I];
      Dec(S[I], B0[I]);
      B0[I] := Edge;
    end;
    PLongWord(Dst)^ := Made;
    Inc(Src, Run.SrcStep);
    Inc(Dst, Run.DstStep);
    Inc(B0, 4);
    Inc(B1, 4);
    Inc(B2, 4);
  end;
end;

{$ifdef CPUX86_64}
{$i x64/skia.lanes_x64.inc}
{$endif}
{$ifdef CPUAARCH64}
{$i arm64/skia.lanes_arm64.inc}
{$endif}
{$if not defined(CPUX86_64) and not defined(CPUAARCH64)}

procedure SkLanesLine(Dst, X, Line: PSingle; Fours: PtrInt);
begin
  SkLanesLinePlain(Dst, X, Line, Fours);
end;

procedure SkLanesAddScaled(Dst, X, Factor: PSingle; Fours: PtrInt);
begin
  SkLanesAddScaledPlain(Dst, X, Factor, Fours);
end;

procedure SkLanesAddProduct(Dst, X, Y: PSingle; Fours: PtrInt);
begin
  SkLanesAddProductPlain(Dst, X, Y, Fours);
end;

procedure SkLanesDither(Dst, X, Most: PSingle; Fours: PtrInt);
begin
  SkLanesDitherPlain(Dst, X, Most, Fours);
end;

procedure SkLanesLoad(Colors: PSingle; Src: PLongWord; Fours: PtrInt);
begin
  SkLanesLoadPlain(Colors, Src, Fours);
end;

procedure SkLanesStore(Dst: PLongWord; Colors: PSingle; Fours: PtrInt);
begin
  SkLanesStorePlain(Dst, Colors, Fours);
end;

procedure SkLanesBlur(Run: PSkBlurRun);
begin
  SkLanesBlurPlain(Run);
end;
{$endif}

end.
