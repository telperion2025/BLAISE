{ base.bits - functions for powers of two. Ported from base/bits.h, Chromium
  150.0.7871.323. Copyright 2013 The Chromium Authors; Pascal version copyright
  (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here: LeftmostBit is LowestOf of
  base.numerics.safe_conversions for a number with a sign. }
unit base.bits;

{$mode delphi}{$H+}{$Q-}{$R-}

interface

{ To the next multiple of Alignment, which must be a power of two }
function AlignDown(Size, Alignment: SizeUInt): SizeUInt; overload; inline;
function AlignUp(Size, Alignment: SizeUInt): SizeUInt; overload; inline;
function AlignDown(Ptr: PByte; Alignment: SizeUInt): PByte; overload; inline;
function AlignUp(Ptr: PByte; Alignment: SizeUInt): PByte; overload; inline;

{ -1 for 0 }
function Log2Floor(N: LongWord): LongInt; inline;
function Log2Ceiling(N: LongWord): LongInt;

implementation

function HasSingleBit(N: SizeUInt): Boolean; inline;
begin
  Result := (N <> 0) and (N and (N - 1) = 0);
end;

function AlignDown(Size, Alignment: SizeUInt): SizeUInt;
begin
  Assert(HasSingleBit(Alignment));
  Result := Size and not (Alignment - 1);
end;

function AlignUp(Size, Alignment: SizeUInt): SizeUInt;
begin
  Assert(HasSingleBit(Alignment));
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
  if N = 0 then Result := -1 else Result := BsrDWord(N);
end;

function Log2Ceiling(N: LongWord): LongInt;
begin
  if N = 0 then Result := -1 else Result := Log2Floor(N - 1) + 1;
end;

end.
