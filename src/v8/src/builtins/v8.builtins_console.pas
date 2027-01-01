{ v8.builtins_console - console. After Chromium 150's v8/src/builtins/builtins-console.cc and v8/src/debug/
  interface-types.h. Copyright 2017 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/v8.txt.
  What is different here: what console.context makes does not say which one it is. }
unit v8.builtins_console;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.builtins;

type
  TConsoleMethod = (kDebug, kError, kInfo, kLog, kWarn, kDir, kDirXml, kTable, kTrace, kGroup, kGroupCollapsed,
    kGroupEnd, kClear, kCount, kCountReset, kAssert, kProfile, kProfileEnd, kTime, kTimeLog, kTimeEnd, kTimeStamp);

var
  { who shows it. Numbers and texts for %d, %s and the like in the first argument are made already. It may throw }
  ConsoleDelegate: procedure(Method: TConsoleMethod; const A: TArguments);

procedure InstallConsole;

implementation

uses
  v8.contexts, v8.dictionary, v8.execution, v8.install, v8.js_objects, v8.object_, v8.objects, v8.roots, v8.string_;

{ makes of the arguments behind the text what its parts with % ask for. Index is where the text is }
procedure Format(const A: TArguments; Index: LongInt);
const
  kMaxDepth = 64;
var
  { a text that comes from %s may ask for more }
  Texts: array[0..kMaxDepth - 1] of TTagged;
  Offsets: array[0..kMaxDepth - 1] of LongInt;
  Depth, Offset: LongInt;
  C: TChars;
  Value: TTagged;
  Kind: LongWord;
begin
  if (A.Count < Index + 2) or not IsString(A[Index]) then
    Exit;
  { the texts stand on each other, the innermost one on top }
  Texts[0] := A[Index];
  Offsets[0] := 0;
  Depth := 1;
  Inc(Index);
  while (Depth > 0) and (Index < A.Count) do
  begin
    C := Chars(Texts[Depth - 1]);
    Offset := Offsets[Depth - 1];
    while (Offset < C.Length) and (CharAt(C, Offset) <> Ord('%')) do
      Inc(Offset);
    if Offset >= C.Length - 1 then
    begin
      { this one is at its end. The one below goes on }
      Dec(Depth);
      Continue;
    end;
    Kind := CharAt(C, Offset + 1);
    Offsets[Depth - 1] := Offset + 2;
    { no letter that means something }
    if Kind > 127 then
      Kind := 0;
    Value := A[Index];
    case AnsiChar(Kind) of
      'd', 'f', 'i':
        { a symbol cannot be made a number }
        if HasType(Value, TInstanceType.SYMBOL) then
          Value := NaNValue
        else if AnsiChar(Kind) = 'f' then
          Value := NewNumber(ParseFloat(ToString(Value)))
        else
          Value := NewNumber(ParseInt(ToString(Value), 10));
      's':
        begin
          Value := Call(Native(TNativeSlot.sStringFunction), UndefinedValue, Value);
          if Depth < kMaxDepth then
          begin
            { what came in is searched as well }
            Texts[Depth] := Value;
            Offsets[Depth] := 0;
            Inc(Depth);
          end;
        end;
      { how it looks is for who shows it }
      'c', 'o', 'O', '_':
        begin
          Inc(Index);
          Continue;
        end;
      '%': Continue;
    { nothing special, so the % is only a % }
    else
      Offsets[Depth - 1] := Offset + 1;
      Continue;
    end;
    { it takes the place of the argument }
    A.Items[Index] := Value;
    Inc(Index);
  end;
end;

function Tell(Method: TConsoleMethod; const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
  { only these take a text with % }
  if Method in [TConsoleMethod.kDebug..TConsoleMethod.kWarn, TConsoleMethod.kTrace..TConsoleMethod.kGroupCollapsed] then
    Format(A, 0)
  else if Method = TConsoleMethod.kAssert then
  begin
    { nothing is said if it is true }
    if ToBoolean(A[0]) then
      Exit;
    Format(A, 1);
  end;
  if Assigned(ConsoleDelegate) then
    ConsoleDelegate(Method, A);
end;

function ConsoleDebug(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kDebug, A);
end;

function ConsoleError(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kError, A);
end;

function ConsoleInfo(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kInfo, A);
end;

function ConsoleLog(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kLog, A);
end;

function ConsoleWarn(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kWarn, A);
end;

function ConsoleDir(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kDir, A);
end;

function ConsoleDirXml(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kDirXml, A);
end;

function ConsoleTable(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kTable, A);
end;

function ConsoleTrace(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kTrace, A);
end;

function ConsoleGroup(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kGroup, A);
end;

{ console.groupCollapsed(...): a group that is shown closed }
function ConsoleGroupCollapsed(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kGroupCollapsed, A);
end;

{ console.groupEnd() ends the innermost group }
function ConsoleGroupEnd(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kGroupEnd, A);
end;

{ console.clear() }
function ConsoleClear(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kClear, A);
end;

{ console.count(name) tells how often it was called with this name }
function ConsoleCount(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kCount, A);
end;

{ console.countReset(name) }
function ConsoleCountReset(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kCountReset, A);
end;

{ console.assert(condition, ...) says something only if the condition is false. Whoever listens sees to that }
function ConsoleAssert(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kAssert, A);
end;

{ console.profile and profileEnd begin and end a measurement }
function ConsoleProfile(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kProfile, A);
end;

function ConsoleProfileEnd(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kProfileEnd, A);
end;

{ console.time(name) starts a clock, and the next two read it }
function ConsoleTime(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kTime, A);
end;

function ConsoleTimeLog(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kTimeLog, A);
end;

{ console.timeEnd(name) also stops the clock }
function ConsoleTimeEnd(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kTimeEnd, A);
end;

{ console.timeStamp(name) puts a mark into a measurement }
function ConsoleTimeStamp(const A: TArguments): TTagged;
begin
  Result := Tell(TConsoleMethod.kTimeStamp, A);
end;

{ puts the methods into the console, or into one that console.context has made }
procedure InstallMethods(V: TTagged);
begin
  { unlike elsewhere, these are seen by for in, as the standard for the console wants it }
  InstallFunction(V, 'debug', ConsoleDebug, 0, kNoAttributes);
  InstallFunction(V, 'error', ConsoleError, 0, kNoAttributes);
  InstallFunction(V, 'info', ConsoleInfo, 0, kNoAttributes);
  InstallFunction(V, 'log', ConsoleLog, 0, kNoAttributes);
  InstallFunction(V, 'warn', ConsoleWarn, 0, kNoAttributes);
  InstallFunction(V, 'dir', ConsoleDir, 0, kNoAttributes);
  InstallFunction(V, 'dirxml', ConsoleDirXml, 0, kNoAttributes);
  InstallFunction(V, 'table', ConsoleTable, 0, kNoAttributes);
  InstallFunction(V, 'trace', ConsoleTrace, 0, kNoAttributes);
  InstallFunction(V, 'group', ConsoleGroup, 0, kNoAttributes);
  InstallFunction(V, 'groupCollapsed', ConsoleGroupCollapsed, 0, kNoAttributes);
  InstallFunction(V, 'groupEnd', ConsoleGroupEnd, 0, kNoAttributes);
  InstallFunction(V, 'clear', ConsoleClear, 0, kNoAttributes);
  InstallFunction(V, 'count', ConsoleCount, 0, kNoAttributes);
  InstallFunction(V, 'countReset', ConsoleCountReset, 0, kNoAttributes);
  InstallFunction(V, 'assert', ConsoleAssert, 0, kNoAttributes);
  InstallFunction(V, 'profile', ConsoleProfile, 0, kNoAttributes);
  InstallFunction(V, 'profileEnd', ConsoleProfileEnd, 0, kNoAttributes);
  InstallFunction(V, 'time', ConsoleTime, 0, kNoAttributes);
  InstallFunction(V, 'timeLog', ConsoleTimeLog, 0, kNoAttributes);
  InstallFunction(V, 'timeEnd', ConsoleTimeEnd, 0, kNoAttributes);
  InstallFunction(V, 'timeStamp', ConsoleTimeStamp, 0, kNoAttributes);
end;

{ one more console, with the same methods }
function ConsoleContext(const A: TArguments): TTagged;
begin
  if A.Count > 0 then
    { this can throw, and nothing else is done with the name }
    ToString(A[0]);
  Result := NewObjectWithPrototype(NewPlainObject);
  InstallMethods(Result);
end;

{ the console of a page }
procedure InstallConsole;
var
  V: TTagged;
begin
  { between it and Object.prototype there is an empty object, which the standard asks for }
  V := NewObjectWithPrototype(NewPlainObject);
  InstallValue(Global, 'console', V);
  InstallMethods(V);
  InstallFunction(V, 'context', ConsoleContext, 1, kNoAttributes);
  InstallToStringTag(V, 'console');
end;

end.
