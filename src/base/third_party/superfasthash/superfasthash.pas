{ superfasthash - a number for a text, quickly. Ported from
  base/third_party/superfasthash/superfasthash.c, Chromium 150.0.7871.323.
  Copyright (c) 2010, Paul Hsieh. All rights reserved. Pascal version
  copyright (c) 2026 Andrew Christison. Paul Hsieh's old BSD licence, see
  licences/superfasthash.txt. }
unit superfasthash;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

{ the name is the original's; Hash would be too common a one here }
function SuperFastHash_(Data: PByte; Len: LongInt): LongWord;

implementation

{$push}{$Q-}{$R-}
function SuperFastHash_(Data: PByte; Len: LongInt): LongWord;
var
  Tmp: LongWord;
  Rem: LongInt;

  { the lower byte first, on every processor }
  function Get16Bits(P: PByte): LongWord; inline;
  begin
    Result := P[0] or (LongWord(P[1]) shl 8);
  end;

begin
  if (Len <= 0) or (Data = nil) then Exit(0);
  { the length counts too, so that a text and the same with zeros behind it
    differ }
  Result := Len;
  { what is left over after pieces of four bytes }
  Rem := Len and 3;
  Len := Len shr 2;
  while Len > 0 do
  begin
    { the sum of one half goes together with the other half, and is moved apart
      again }
    Result := Result + Get16Bits(Data);
    Tmp := (Get16Bits(Data + 2) shl 11) xor Result;
    Result := (Result shl 16) xor Tmp;
    Data := Data + 4;
    Result := Result + (Result shr 11);
    Dec(Len);
  end;
  { in the original the last byte is a char, which has a sign }
  case Rem of
    3:
      begin
        Result := Result + Get16Bits(Data);
        Result := Result xor (Result shl 16);
        Result := Result xor (LongWord(LongInt(ShortInt(Data[2]))) shl 18);
        Result := Result + (Result shr 11);
      end;
    2:
      begin
        Result := Result + Get16Bits(Data);
        Result := Result xor (Result shl 11);
        Result := Result + (Result shr 17);
      end;
    1:
      begin
        Result := Result + LongWord(LongInt(ShortInt(Data[0])));
        Result := Result xor (Result shl 10);
        Result := Result + (Result shr 1);
      end;
  end;
  { so that the last bits change all the others too }
  Result := Result xor (Result shl 3);
  Result := Result + (Result shr 5);
  Result := Result xor (Result shl 4);
  Result := Result + (Result shr 17);
  Result := Result xor (Result shl 25);
  Result := Result + (Result shr 6);
end;
{$pop}

end.
