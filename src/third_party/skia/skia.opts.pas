{ skia.opts - the loops that most pixels go through, with the vector instructions of the processor. After
  src/opts/SkBlitMask_opts.h and SkBlitRow_opts.h of the Skia that is in Chromium 150. Copyright 2014, 2017 Google Inc.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/skia.txt.

  A pixel has four bytes, blue first, multiplied by alpha already. With vector instructions two to eight of them are
  worked out at once. Each loop is here twice: in Pascal, with "Plain" behind its name, for any processor and as the
  description of what comes out; and in assembly, in x64/skia.opts_x64.inc and arm64/skia.opts_arm64.inc. Both give the
  same bytes, which tests/skia_opts_unittest.pas looks after.

  What is different here:
  - Only SSE2 is used on a PC and only NEON on ARM. All 64-bit processors have those, so nobody has to ask which
    instructions there are. Skia has more versions, for AVX2 and others. }
unit skia.opts;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

{ Color, multiplied by alpha, through a mask that says for each pixel how much of it is covered }
procedure SkMaskRow(Dst: PLongWord; Mask: PByte; Count: LongInt; Color: LongWord);
{ the pixels of Src, which may shine through, over those of Dst }
procedure SkSrcOverRow(Dst, Src: PLongWord; Count: LongInt);
{ one colour, multiplied by alpha, over all pixels }
procedure SkColorRow(Dst: PLongWord; Count: LongInt; Color: LongWord);

{ the same in Pascal }
procedure SkMaskRowPlain(Dst: PLongWord; Mask: PByte; Count: LongInt; Color: LongWord);
procedure SkSrcOverRowPlain(Dst, Src: PLongWord; Count: LongInt);
procedure SkColorRowPlain(Dst: PLongWord; Count: LongInt; Color: LongWord);

implementation

const
  { two channels of the four, with room above each }
  kPair = $00FF00FF;

{ Scale: 0 to 256. Each channel times that, divided by 256 }
function Scaled(Color, Scale: LongWord): LongWord; inline;
begin
  Result := LongWord((Color and kPair) * Scale) shr 8 and kPair
    or LongWord((Color shr 8 and kPair) * Scale) and not LongWord(kPair);
end;

{ The sum of two channels is at most 255 if both colours were multiplied by alpha, and is cut off there if not. }
function SumOf(A, B: LongWord): LongWord; inline;
var
  Low, High: LongWord;
begin
  Low := A and kPair + B and kPair;
  High := A shr 8 and kPair + B shr 8 and kPair;
  { the ninth bit of a sum becomes 255 below it }
  Low := (Low or (Low shr 8 and $00010001) * 255) and kPair;
  High := (High or (High shr 8 and $00010001) * 255) and kPair;
  Result := Low or High shl 8;
end;

procedure SkMaskRowPlain(Dst: PLongWord; Mask: PByte; Count: LongInt; Color: LongWord);
var
  I: LongInt;
  Src: LongWord;
begin
  for I := 0 to Count - 1 do
    { most of a letter's picture is empty }
    if Mask[I] <> 0 then
    begin
      Src := Scaled(Color, Mask[I] + 1);
      Dst[I] := SumOf(Src, Scaled(Dst[I], 256 - Src shr 24));
    end;
end;

{ Most pixels of most pictures are either transparent or opaque, and then there is nothing to be worked out. }
procedure SkSrcOverRowPlain(Dst, Src: PLongWord; Count: LongInt);
var
  I: LongInt;
  Color: LongWord;
begin
  for I := 0 to Count - 1 do
  begin
    Color := Src[I];
    if Color shr 24 = 255 then
      Dst[I] := Color
    else if Color <> 0 then
      Dst[I] := SumOf(Color, Scaled(Dst[I], 256 - Color shr 24));
  end;
end;

procedure SkColorRowPlain(Dst: PLongWord; Count: LongInt; Color: LongWord);
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    Dst[I] := SumOf(Color, Scaled(Dst[I], 256 - Color shr 24));
end;

{$if defined(CPUX86_64)}
  {$i x64/skia.opts_x64.inc}
{$elseif defined(CPUAARCH64)}
  {$i arm64/skia.opts_arm64.inc}
{$else}
procedure SkMaskRow(Dst: PLongWord; Mask: PByte; Count: LongInt; Color: LongWord);
begin
  SkMaskRowPlain(Dst, Mask, Count, Color);
end;

procedure SkSrcOverRow(Dst, Src: PLongWord; Count: LongInt);
begin
  SkSrcOverRowPlain(Dst, Src, Count);
end;

procedure SkColorRow(Dst: PLongWord; Count: LongInt; Color: LongWord);
begin
  SkColorRowPlain(Dst, Count, Color);
end;
{$endif}

end.
