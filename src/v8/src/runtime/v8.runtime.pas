{ v8.runtime - the list of the functions that V8's own scripts and bytecode call. After Chromium 150's
  v8/src/runtime/runtime.h and runtime.cc. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.runtime;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  TRuntimeFunction = record
    Name: PAnsiChar;
    { -1 if any number of arguments may come }
    ArgumentCount, ResultSize: ShortInt;
  end;

{$I v8.runtime.inc}

{ of the Length characters at Name, without the % }
function FindRuntimeFunction(Name: PWideChar; Length: LongInt; out Id: TRuntimeFunctionId): Boolean;

implementation

function FindRuntimeFunction(Name: PWideChar; Length: LongInt; out Id: TRuntimeFunctionId): Boolean;
var
  Candidate: TRuntimeFunctionId;
  P: PAnsiChar;
  I: LongInt;
begin
  { only tests call them by name }
  for Candidate := Low(TRuntimeFunctionId) to High(TRuntimeFunctionId) do
  begin
    P := kRuntimeFunctions[Candidate].Name;
    I := 0;
    while (I < Length) and (P[I] <> #0) and (Ord(P[I]) = Ord(Name[I])) do
      Inc(I);
    { both ended at the same place }
    if (I = Length) and (P[I] = #0) then
    begin
      Id := Candidate;
      Exit(True);
    end;
  end;
  Result := False;
end;

end.
