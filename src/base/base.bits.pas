{ base.bits - functions for powers of two. Ported from base/bits.h, Chromium
  150.0.7871.323. Copyright 2013 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: LeftmostBit is LowestOf of
  base.numerics.safe_conversions for a number with a sign. }
unit base.bits;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}

interface

{ To the next multiple of Alignment, which must be a power of two }
function AlignDown(Size, Alignment: SizeUInt): SizeUInt; overload; inline;
function AlignUp(Size, Alignment: SizeUInt): SizeUInt; overload; inline;
function AlignDown(Ptr: PByte; Alignment: SizeUInt): PByte; overload; inline;
function AlignUp(Ptr: PByte; Alignment: SizeUInt): PByte; overload; inline;

{ -1 for 0 }
function Log2Floor(N: LongWord): LongInt; inline;
{ The exponent of the smallest that is not below N }
function Log2Ceiling(N: LongWord): LongInt;

implementation

{ Is it a power of two? N - 1 turns the lowest bit that is set to 0, and those
  under it to 1; if nothing remains of N, it was the only one }
function HasSingleBit(N: SizeUInt): Boolean; inline;
begin
  Result := (N <> 0) and (N and (N - 1) = 0);
end;

function AlignDown(Size, Alignment: SizeUInt): SizeUInt;
begin
  Assert(HasSingleBit(Alignment));
  { Alignment - 1 has all the bits below the power of two. Clearing them goes
    down to a multiple }
  Result := Size and not (Alignment - 1);
end;

function AlignUp(Size, Alignment: SizeUInt): SizeUInt;
begin
  Assert(HasSingleBit(Alignment));
  { beyond the next multiple, unless it is one already, and then down }
  Result := (Size + Alignment - 1) and not (Alignment - 1);
end;

function AlignDown(Ptr: PByte; Alignment: SizeUInt): PByte;
begin
  Result := PByte(AlignDown(SizeUInt(Ptr), Alignment));
end;

function AlignUp(Ptr: PByte; Alignment: SizeUInt): PByte;
begin
  Result := PByte(AlignUp(SizeUInt(Ptr), Alignment));
end;

function Log2Floor(N: LongWord): LongInt;
begin
  { BsrDWord finds the highest bit that is set. For 0 the processor's answer has
    no meaning }
  if N = 0 then Result := -1 else Result := BsrDWord(N);
end;

function Log2Ceiling(N: LongWord): LongInt;
begin
  { of N - 1, so that a power of two gives its own exponent and not the next.
    For N = 1 that is -1 + 1 }
  if N = 0 then Result := -1 else Result := Log2Floor(N - 1) + 1;
end;

end.
