{ base.bit_cast - what base/bit_cast.h is used for most, Chromium
  150.0.7871.323: the bits of a number as another. Pascal's own Double(x) and
  QWord(x) convert the value in one direction and keep the bits in the other.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit base.bit_cast;

{$mode delphi}{$H+}

interface

function BitsToDouble(Bits: QWord): Double; inline;
function DoubleToBits(Value: Double): QWord; inline;

implementation

function BitsToDouble(Bits: QWord): Double;
begin
  Move(Bits, Result, 8);
end;

function DoubleToBits(Value: Double): QWord;
begin
  Move(Value, Result, 8);
end;

end.
