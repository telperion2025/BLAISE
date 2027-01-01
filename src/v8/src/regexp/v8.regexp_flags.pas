{ v8.regexp_flags - the letters behind a regular expression. After Chromium 150's v8/src/regexp/regexp-flags.h.
  Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.regexp_flags;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  { sorted by their letters. The original numbers them otherwise }
  TRegExpFlag = (kHasIndices, kGlobal, kIgnoreCase, kLinear, kMultiline, kDotAll, kUnicode, kUnicodeSets, kSticky);
  TRegExpFlags = set of TRegExpFlag;

const
  kRegExpFlagLetters: array[TRegExpFlag] of WideChar = ('d', 'g', 'i', 'l', 'm', 's', 'u', 'v', 'y');

{ the number that V8 has for them in its bytecode }
function RegExpFlagsToInt(Flags: TRegExpFlags): LongInt;
{ False if there is no such one. l is one only with a switch that is off }
function RegExpFlagFromChar(C: LongWord; out Flag: TRegExpFlag): Boolean;

implementation

function RegExpFlagsToInt(Flags: TRegExpFlags): LongInt;
const
  { the places of the bits, in the order of the flags above }
  kBits: array[TRegExpFlag] of Byte = (7, 0, 1, 6, 2, 5, 4, 8, 3);
var
  Flag: TRegExpFlag;
begin
  Result := 0;
  for Flag in Flags do
    Result := Result or (1 shl kBits[Flag]);
end;

function RegExpFlagFromChar(C: LongWord; out Flag: TRegExpFlag): Boolean;
var
  Each: TRegExpFlag;
begin
  Flag := TRegExpFlag.kGlobal;
  for Each := Low(TRegExpFlag) to High(TRegExpFlag) do
    if (Ord(kRegExpFlagLetters[Each]) = C) and (Each <> TRegExpFlag.kLinear) then
    begin
      Flag := Each;
      Exit(True);
    end;
  Result := False;
end;

end.
