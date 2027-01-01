{ skia_opts_unittest - do the loops with vector instructions give the same bytes as those in Pascal? Written for this
  port. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit skia_opts_unittest;

{$mode delphi}{$H+}{$pointermath on}{$Q-}{$R-}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, skia.lanes, skia.opts;

const
  { one more on each side, to see whether a loop goes too far }
  kMost = 37;

type
  TRow = array[-1..kMost] of LongWord;
  TMask = array[0..kMost] of Byte;

var
  Seed: LongWord;

{ the same numbers each time }
function NextRandom: LongWord;
begin
  Seed := Seed * 1664525 + 1013904223;
  Result := Seed xor Seed shr 15;
end;

{ A colour multiplied by alpha. Often it is opaque or empty, as in a real picture. }
function RandomColor: LongWord;
var
  Alpha: LongWord;
begin
  case NextRandom and 7 of
    0: Exit(0);
    1, 2: Alpha := 255;
  else
    Alpha := NextRandom shr 8 and 255;
  end;
  Result := Alpha shl 24 or (NextRandom shr 8 mod (Alpha + 1)) shl 16 or (NextRandom shr 8 mod (Alpha + 1)) shl 8
    or NextRandom shr 8 mod (Alpha + 1);
end;

procedure FillRow(out Row: TRow);
var
  I: LongInt;
begin
  for I := Low(Row) to High(Row) do Row[I] := RandomColor;
end;

{ long pieces of a mask are empty or full }
procedure FillMask(out Mask: TMask);
var
  I: LongInt;
  Kind: LongWord;
begin
  Kind := 0;
  for I := Low(Mask) to High(Mask) do
  begin
    if NextRandom and $700 = 0 then Kind := NextRandom shr 8 and 3;
    case Kind of
      0: Mask[I] := 0;
      1: Mask[I] := 255;
    else
      Mask[I] := NextRandom shr 8 and 255;
    end;
  end;
end;

{ the first place where they differ, or -2 }
function Difference(const A, B: TRow): LongInt;
begin
  for Result := Low(A) to High(A) do
    if A[Result] <> B[Result] then Exit;
  Result := -2;
end;

{ all lengths, from none on, each with several rows }
procedure SkiaOptsTest_MaskRow;
var
  Count, Round: LongInt;
  A, B: TRow;
  Mask: TMask;
  Color: LongWord;
begin
  for Count := 0 to kMost - 1 do
    for Round := 1 to 40 do
    begin
      FillRow(A);
      B := A;
      FillMask(Mask);
      Color := RandomColor;
      { an odd place for the mask, as letters have }
      SkMaskRowPlain(@A[0], @Mask[Round and 1], Count, Color);
      SkMaskRow(@B[0], @Mask[Round and 1], Count, Color);
      EXPECT_EQ(-2, Difference(A, B));
    end;
end;

procedure SkiaOptsTest_SrcOverRow;
var
  Count, Round, I: LongInt;
  A, B, Src: TRow;
begin
  for Count := 0 to kMost - 1 do
    for Round := 1 to 40 do
    begin
      FillRow(A);
      B := A;
      FillRow(Src);
      { all opaque, all empty, or colours that are not multiplied by alpha, so that sums go over 255 }
      for I := Low(Src) to High(Src) do
        case Round of
          1: Src[I] := Src[I] or $FF000000;
          2: Src[I] := 0;
          3: Src[I] := NextRandom;
        end;
      SkSrcOverRowPlain(@A[0], @Src[0], Count);
      SkSrcOverRow(@B[0], @Src[0], Count);
      EXPECT_EQ(-2, Difference(A, B));
    end;
end;

procedure SkiaOptsTest_ColorRow;
var
  Count, Round: LongInt;
  A, B: TRow;
  Color: LongWord;
begin
  for Count := 0 to kMost - 1 do
    for Round := 1 to 40 do
    begin
      FillRow(A);
      B := A;
      Color := RandomColor;
      SkColorRowPlain(@A[0], Count, Color);
      SkColorRow(@B[0], Count, Color);
      EXPECT_EQ(-2, Difference(A, B));
    end;
end;

{ the edges, worked out by hand }
procedure SkiaOptsTest_Edges;
var
  Dst: array[0..1] of LongWord;
  Mask: array[0..1] of Byte;
  Src: LongWord;
begin
  Dst[0] := $FFFFFFFF;
  Dst[1] := $FFFFFFFF;
  Mask[0] := 255;
  Mask[1] := 128;
  SkMaskRow(@Dst[0], @Mask[0], 2, $FF102030);
  EXPECT_EQ(LongWord($FF102030), Dst[0]);
  { $10 * 129 / 256 = 8, and 255 * 128 / 256 = 127 }
  EXPECT_EQ(LongWord($FF878F97), Dst[1]);
  Src := $80808080;
  SkSrcOverRow(@Dst[1], @Src, 1);
  { 128 more than half of what was there }
  EXPECT_EQ(LongWord($FFC3C7CB), Dst[1]);
end;

{ ---- skia.lanes }

type
  { four channels with a row of 16 each, and one number before and behind them }
  TLanes = array[-1..64] of Single;

{ mostly like a colour, and sometimes something that may only come from strange pages }
function RandomSingle: Single;
begin
  case NextRandom shr 8 and 31 of
    0: Result := 0;
    1: Result := 1;
    2: Result := -1e30;
    3: Result := 3e38;
    4: PLongWord(@Result)^ := $7FC00000;
    5: PLongWord(@Result)^ := $7F800000;
    6..12: Result := LongInt(NextRandom) / 1E6;
  else
    Result := (NextRandom shr 8) / $FFFFFF;
  end;
end;

procedure FillLanes(out Lanes: TLanes);
var
  I: LongInt;
begin
  for I := Low(Lanes) to High(Lanes) do Lanes[I] := RandomSingle;
end;

{ how many numbers are not the same. Two that are no numbers count as equal, whatever their bits }
function Differences(const A, B: TLanes): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := Low(A) to High(A) do
    if (PLongWord(@A[I])^ <> PLongWord(@B[I])^)
      and not ((PLongWord(@A[I])^ and $7FFFFFFF > $7F800000) and (PLongWord(@B[I])^ and $7FFFFFFF > $7F800000)) then
      Inc(Result);
end;

procedure SkiaLanesTest_Sums;
var
  Fours, Round: LongInt;
  A, B, X, Y: TLanes;
begin
  for Fours := 1 to 4 do
    for Round := 1 to 500 do
    begin
      FillLanes(A);
      FillLanes(X);
      FillLanes(Y);
      B := A;
      SkLanesLinePlain(@A[0], @X[0], @Y[3], Fours);
      SkLanesLine(@B[0], @X[0], @Y[3], Fours);
      EXPECT_EQ(0, Differences(A, B));
      { also into the row it comes from }
      SkLanesLinePlain(@A[0], @A[0], @Y[5], Fours);
      SkLanesLine(@B[0], @B[0], @Y[5], Fours);
      EXPECT_EQ(0, Differences(A, B));
      SkLanesAddScaledPlain(@A[16], @X[0], @Y[7], Fours);
      SkLanesAddScaled(@B[16], @X[0], @Y[7], Fours);
      EXPECT_EQ(0, Differences(A, B));
      SkLanesAddProductPlain(@A[32], @X[0], @Y[16], Fours);
      SkLanesAddProduct(@B[32], @X[0], @Y[16], Fours);
      EXPECT_EQ(0, Differences(A, B));
      SkLanesDitherPlain(@A[48], @X[0], @Y[32], Fours);
      SkLanesDither(@B[48], @X[0], @Y[32], Fours);
      EXPECT_EQ(0, Differences(A, B));
    end;
end;

procedure SkiaLanesTest_Pixels;
var
  Fours, Round: LongInt;
  A, B: TLanes;
  P, Q: TRow;
begin
  for Fours := 1 to 4 do
    for Round := 1 to 500 do
    begin
      FillLanes(A);
      B := A;
      FillRow(P);
      Q := P;
      SkLanesStorePlain(@P[0], @A[0], Fours);
      SkLanesStore(@Q[0], @B[0], Fours);
      EXPECT_EQ(-2, Difference(P, Q));
      SkLanesLoadPlain(@A[0], @P[1], Fours);
      SkLanesLoad(@B[0], @P[1], Fours);
      EXPECT_EQ(0, Differences(A, B));
      { there and back again nothing is lost }
      SkLanesStore(@Q[1], @B[0], Fours);
      EXPECT_EQ(-2, Difference(P, Q));
    end;
end;

procedure SkiaLanesTest_Blur;
type
  TNumbers = array[0..3, 0..kMost * 4 + 3] of LongWord;
var
  Count, Round, I, J: LongInt;
  A, B: TNumbers;
  P, Q, Src: TRow;

  procedure Prepare(out Run: TSkBlurRun; var Numbers: TNumbers; var Row: TRow);
  var
    K: LongInt;
  begin
    for K := 0 to 2 do Run.Olds[K] := @Numbers[K];
    Run.Sums := @Numbers[3];
    Run.Src := @Src[0];
    Run.Dst := @Row[0];
    { once as in rows, and once always the same pixel }
    Run.SrcStep := 4 * Ord(Round > 3);
    Run.DstStep := 4;
    Run.Count := Count;
    Run.Factor := 40000 - Round * 1000;
  end;

var
  One, Other: TSkBlurRun;
begin
  for Count := 1 to kMost - 1 do
    for Round := 2 to 20 do
    begin
      for I := 0 to 3 do
        for J := 0 to High(A[0]) do A[I][J] := NextRandom shr 8 and 255;
      { large enough not to go below 0, and as large that a result fits into a byte, as they always do }
      for J := 0 to 11 do A[3][J] := 10000 + NextRandom and 1023;
      B := A;
      FillRow(P);
      Q := P;
      FillRow(Src);
      Prepare(One, A, P);
      Prepare(Other, B, Q);
      SkLanesBlurPlain(@One);
      SkLanesBlur(@Other);
      EXPECT_TRUE(CompareByte(A, B, SizeOf(A)) = 0);
      EXPECT_EQ(-2, Difference(P, Q));
    end;
end;

procedure RegisterTests;
begin
  TEST('SkiaLanesTest', 'Sums', SkiaLanesTest_Sums);
  TEST('SkiaLanesTest', 'Pixels', SkiaLanesTest_Pixels);
  TEST('SkiaLanesTest', 'Blur', SkiaLanesTest_Blur);
  TEST('SkiaOptsTest', 'MaskRow', SkiaOptsTest_MaskRow);
  TEST('SkiaOptsTest', 'SrcOverRow', SkiaOptsTest_SrcOverRow);
  TEST('SkiaOptsTest', 'ColorRow', SkiaOptsTest_ColorRow);
  TEST('SkiaOptsTest', 'Edges', SkiaOptsTest_Edges);
end;

end.
