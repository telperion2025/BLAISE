{ v8.regexp_flags - the letters behind a regular expression. After Chromium 150's v8/src/regexp/regexp-flags.h.
  Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt. }
unit v8.regexp_flags;

{$mode delphi}{$H+}{$scopedenums on}

interface

type
  { sorted by their letters. The original numbers them otherwise }
  TRegExpFlag = (kHasIndices, kGlobal, kIgnoreCase, kLinear, kMultiline, kDotAll, kUnicode, kUnicodeSets, kSticky);
  TRegExpFlags = set of TRegExpFlag;

const
  kRegExpFlagLetters: array[TRegExpFlag] of WideChar = ('d', 'g', 'i', 'l', 'm', 's', 'u', 'v', 'y');

{ False if there is no such one. l is one only with a switch that is off }
function RegExpFlagFromChar(C: LongWord; out Flag: TRegExpFlag): Boolean;

implementation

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
