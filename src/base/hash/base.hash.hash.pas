{ base.hash.hash - numbers that stand for texts and for pairs of numbers.
  Ported from base/hash/hash.h and .cc, Chromium 150.0.7871.323. Copyright 2011
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is different here:
  - FastHash is not there yet: it comes with the first table that uses it.
  - HashInts and HashCombine take whole numbers; a template that takes
    everything that has a hash cannot be written in Pascal. }
unit base.hash.hash;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses base.strings.string_view, base.containers.span;

{ The same in every version and on every system: it may be written into files }
function PersistentHash(const Data: TByteSpan): LongWord; overload;
function PersistentHash(const Str: TStringView): LongWord; overload;
{ These two are not. In a build with assertions they are mixed up on purpose,
  so that nobody relies on them }
function HashInts32(Value1, Value2: LongWord): SizeUInt;
function HashInts64(Value1, Value2: QWord): SizeUInt;
{ by the size of the numbers }
function HashInts(Value1, Value2: LongWord): SizeUInt; overload; inline;
function HashInts(Value1, Value2: QWord): SizeUInt; overload; inline;
{ a hash with that of one thing more. Seed is 0 for the first }
function HashCombine(Seed, Hash: SizeUInt): SizeUInt;

implementation

uses superfasthash;

function PersistentHash(const Data: TByteSpan): LongWord;
begin
  { the original's length is a number of 32 bits with a sign }
  CHECK(Data.Len <= High(LongInt));
  Result := SuperFastHash_(Data.Data, Data.Len);
end;

function PersistentHash(const Str: TStringView): LongWord;
begin
  Result := PersistentHash(AsByteSpan(Str));
end;

{$push}{$Q-}{$R-}
function HashInts32Impl(Value1, Value2: LongWord): SizeUInt;
var Hash64: QWord;
begin
  { both side by side, so that with 64 bits different pairs always give
    different numbers }
  Hash64 := (QWord(Value1) shl 32) or Value2;
  if SizeOf(SizeUInt) >= SizeOf(QWord) then Exit(Hash64);
  { without 64 bits: multiplied by a large odd number that was chosen by chance,
    of which the highest bits are the best mixed }
  Hash64 := Hash64 * ((QWord(481046412) shl 32) or 1025306955) + (LongWord(10121) shl 16);
  Result := SizeUInt(Hash64 shr (8 * (SizeOf(QWord) - SizeOf(SizeUInt))));
end;

{ Thorup's universal hashing, as in "String hashing for linear probing",
  section 5.2 }
function HashInts64Impl(Value1, Value2: QWord): SizeUInt;
var Hash64: QWord;
begin
  { four halves, each times a number of its own that was chosen by chance }
  Hash64 := QWord(LongWord(Value1)) * 842304669 + (Value1 shr 32) * 619063811 +
    QWord(LongWord(Value2)) * 937041849 + (Value2 shr 32) * QWord(3309708029);
  if SizeOf(SizeUInt) >= SizeOf(QWord) then Exit(Hash64);
  { as in HashInts32Impl }
  Hash64 := Hash64 * ((QWord(1578233944) shl 32) or 194370989) + (LongWord(20591) shl 16);
  Result := SizeUInt(Hash64 shr (8 * (SizeOf(QWord) - SizeOf(SizeUInt))));
end;
{$pop}

{$ifopt C+}
var
  { where it is, is different each time that a program starts }
  Seed_: Byte;
{$endif}

{ with assertions another number each time that the program starts; without
  them, what it was }
function Scramble(Input: SizeUInt): SizeUInt; inline;
begin
{$ifopt C+}
  Result := HashInts64Impl(Input, PtrUInt(@Seed_));
{$else}
  Result := Input;
{$endif}
end;

function HashInts32(Value1, Value2: LongWord): SizeUInt;
begin
  Result := Scramble(HashInts32Impl(Value1, Value2));
end;

function HashInts64(Value1, Value2: QWord): SizeUInt;
begin
  Result := Scramble(HashInts64Impl(Value1, Value2));
end;

function HashInts(Value1, Value2: LongWord): SizeUInt;
begin
  Result := HashInts32(Value1, Value2);
end;

function HashInts(Value1, Value2: QWord): SizeUInt;
begin
  Result := HashInts64(Value1, Value2);
end;

function HashCombine(Seed, Hash: SizeUInt): SizeUInt;
begin
  { as wide as a hash is on this processor }
  if SizeOf(SizeUInt) = 8 then Result := HashInts64(Seed, Hash) else Result := HashInts32(Seed, Hash);
end;

end.
