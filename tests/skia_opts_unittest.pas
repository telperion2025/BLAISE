{ skia_opts_unittest - do the loops with vector instructions give the same bytes as those in Pascal? Written for this
  port. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit skia_opts_unittest;

{$mode delphi}{$H+}{$pointermath on}{$Q-}{$R-}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, skia.opts;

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

procedure RegisterTests;
begin
  TEST('SkiaOptsTest', 'MaskRow', SkiaOptsTest_MaskRow);
  TEST('SkiaOptsTest', 'SrcOverRow', SkiaOptsTest_SrcOverRow);
  TEST('SkiaOptsTest', 'ColorRow', SkiaOptsTest_ColorRow);
  TEST('SkiaOptsTest', 'Edges', SkiaOptsTest_Edges);
end;

end.
