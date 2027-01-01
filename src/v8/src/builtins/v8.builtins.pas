{ v8.builtins - the list of functions of scripts that are written in Pascal. After Chromium 150's
  v8/src/builtins/builtins.* and builtins-utils.h. Copyright 2012 the V8 project authors. Pascal version copyright (c)
  2026 telperion2025. BSD licence, see licences/v8.txt. }
unit v8.builtins;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

type
  { what a function is called with }
  TArguments = record
    { the function itself, and what is before the dot }
    Callee, Receiver: TTagged;
    { undefined if it is not called with new }
    NewTarget: TTagged;
    { one behind the other, without the receiver }
    Items: PTagged;
    Count: LongInt;
  private
    function GetValue(Index: LongInt): TTagged; inline;
  public
    function IsConstructCall: Boolean; inline;
    { undefined for those that are not there }
    property Values[Index: LongInt]: TTagged read GetValue; default;
  end;

  { It may throw. So it must have no strings or dynamic arrays of Pascal while it calls others }
  TBuiltin = function(const Args: TArguments): TTagged;

var
  { functions of the engine are known by their number here }
  Builtins: array of TBuiltin;
  { Function.prototype.call and apply. Whoever calls one of them may as well call the function that is meant. }
  CodeOfCall, CodeOfApply: TBuiltin;

{ gives a function of the engine its number }
function RegisterBuiltin(Code: TBuiltin): LongInt;

implementation

uses
  v8.roots;

var
  BuiltinCount: LongInt;

{ what was not given is undefined, as in a script }
function TArguments.GetValue(Index: LongInt): TTagged;
begin
  if Index < Count then
    Result := Items[Index]
  else
    Result := UndefinedValue;
end;

{ called with new? }
function TArguments.IsConstructCall: Boolean;
begin
  Result := NewTarget <> UndefinedValue;
end;

{ gives the number that the function object keeps }
function RegisterBuiltin(Code: TBuiltin): LongInt;
begin
  Result := BuiltinCount;
  if BuiltinCount = Length(Builtins) then
    SetLength(Builtins, BuiltinCount + 1024);
  Builtins[BuiltinCount] := Code;
  Inc(BuiltinCount);
end;

end.
