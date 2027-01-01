{ base.bit_cast - what base/bit_cast.h is used for most, Chromium
  150.0.7871.323: the bits of a number as another. Pascal's own Double(x) and
  QWord(x) convert the value in one direction and keep the bits in the other.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit base.bit_cast;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

{ The Double that has these 64 bits, whatever they mean: also NaN and infinity }
function BitsToDouble(Bits: QWord): Double; inline;
{ The 64 bits of a Double: 1 for the sign, 11 for the exponent, 52 for the
  fraction }
function DoubleToBits(Value: Double): QWord; inline;

implementation

function BitsToDouble(Bits: QWord): Double;
begin
  { Move copies bytes and converts nothing }
  Move(Bits, Result, 8);
end;

function DoubleToBits(Value: Double): QWord;
begin
  Move(Value, Result, 8);
end;

end.
