{ libm_unittest - compares libm.singles with the GNU C library, 20,000 numbers for
  each function, all of which have to be the same to the last bit. What that library
  gives comes from tools/libm.py. Copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE. }
unit libm_unittest;

{$mode delphi}{$H+}{$Q-}{$R-}

interface

procedure RegisterTests;

implementation

uses SysUtils, Math, blaise.testing, zlib.zutil, libm.singles;

{ one checksum for each function }
const
  kExpected: array[0..9] of record
    Name: AnsiString;
    Crc: LongWord;
  end = (
    (Name: 'SinF'; Crc: $9679CFFB),
    (Name: 'CosF'; Crc: $496FDCA1),
    (Name: 'TanF'; Crc: $344AE28E),
    (Name: 'AcosF'; Crc: $675E8645),
    (Name: 'AtanF'; Crc: $7F9C6E89),
    (Name: 'Atan2F'; Crc: $A98A3CD8),
    (Name: 'LogF'; Crc: $C2C3FD9A),
    (Name: 'PowF'; Crc: $FC5E70F3),
    (Name: 'CbrtF'; Crc: $AD7D3DB2),
    (Name: 'Log2F'; Crc: $56C2A211));

{ one function by its number; most need only X }
function Evaluate(Which: LongInt; X, Y: Single): Single;
begin
  case Which of
    0: Result := SinF(X);
    1: Result := CosF(X);
    2: Result := TanF(X);
    3: Result := AcosF(X);
    4: Result := AtanF(X);
    5: Result := Atan2F(X, Y);
    6: Result := LogF(X);
    7: Result := PowF(X, Y);
    8: Result := CbrtF(X);
  else
    Result := Log2F(X);
  end;
  { there are many ways to write that something is no number }
  if IsNan(Result) then
    Result := 0;
end;

procedure SameAsGlibc;
var
  State: QWord;
  Crcs: array[0..9] of LongWord;
  I, J: LongInt;
  X, Y, Value: Single;

  { half of them any bits, half of a common size }
  function Argument(Low, Size: LongWord): Single;
  var Bits: LongWord;
  begin
    { random numbers, always the same }
    State := State xor (State shl 13);
    State := State xor (State shr 7);
    State := State xor (State shl 17);
    Bits := LongWord(State shr 20);
    if Odd(I) then
      Bits := (Low + Bits mod Size) or (Bits shr 31) shl 31;
    { the bits are taken as they are }
    Argument := PSingle(@Bits)^;
  end;

begin
  { where the random numbers begin }
  State := 88172645463325252;
  FillChar(Crcs, SizeOf(Crcs), 0);
  for I := 0 to 19999 do
  begin
    X := Argument($38000000, $0C000000);
    Y := Argument($3A000000, $08000000);
    for J := 0 to 9 do
    begin
      Value := Evaluate(J, X, Y);
      { every bit of the result counts }
      Crcs[J] := crc32(Crcs[J], @Value, 4);
    end;
  end;
  for J := 0 to 9 do
    EXPECT_TRUE(Crcs[J] = kExpected[J].Crc, kExpected[J].Name);
end;

procedure RegisterTests;
begin
  TEST('LibmTest', 'SameAsGlibc', SameAsGlibc);
end;

end.
