{ scripts_unittest - runs the scripts of tests/js, and wants them to print what they print in V8. tools/scripts.py makes
  the list. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit scripts_unittest;

{$mode delphi}{$H+}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, v8.baseline_compiler, v8.bootstrapper, v8.builtins, v8.date, v8.dictionary, v8.execution, v8.heap,
  v8.install, v8.isolate, v8.macro_assembler, v8.messages, v8.object_, v8.objects, v8.promise, v8.roots, v8.string_;

{ a script, and what V8 prints for it }
type
  TScriptCase = record
    Name, Source, Printed: PAnsiChar;
  end;

{$I scripts_data.inc}

var
  { what the script has printed }
  Printed: RawByteString;

{ what the function print of the scripts does }
function Print(const A: TArguments): TTagged;
var
  B: TStringBuilder;
  I: LongInt;

  { apart, as what throws may have no strings of Pascal }
  procedure Add(V: TTagged);
  begin
    Printed := Printed + ToUtf8(V);
  end;

begin
  B.Init;
  for I := 0 to A.Count - 1 do
  begin
    if I > 0 then
      B.AddChar(32);
    { a symbol cannot be made a text in the usual way }
    if HasType(A[I], TInstanceType.SYMBOL) then
      Result := NoSideEffectsToString(A[I])
    else
      Result := ToString(A[I]);
    B.AddString(Result);
  end;
  B.AddChar(10);
  Add(B.Finish);
  Result := UndefinedValue;
end;

{ in the interpreter, or with every function compiled to machine code before it runs }
procedure RunOneWay(const Name: string; IsCompiled: Boolean);
var
  I, Line, Start: LongInt;
  Expected, Text: RawByteString;
  { what is still to be done when the script has ended }
  Source, NameText: TTagged;

  procedure Run;
  begin
    RunScript(Source, NameText);
  end;

  { the line that begins at Start }
  function LineOf(const S: RawByteString): RawByteString;
  begin
    Text := Copy(S, Start, 200);
    if Pos(#10, Text) > 0 then
      SetLength(Text, Pos(#10, Text) - 1);
    Result := Text;
  end;

begin
  { looks for the script by its name }
  I := 0;
  while (I <= High(kScripts)) and (kScripts[I].Name <> Name) do
    Inc(I);
  if I > High(kScripts) then
  begin
    EXPECT_TRUE(False, 'there is no such script: ' + Name);
    Exit;
  end;
  InitializeV8;
  { as in tools/scripts.py }
  SetLocalZone('America/New_York');
  IsBaselineOn := IsCompiled;
  IsBaselineAlways := IsCompiled;
  { each has a world of its own }
  CreateNativeContext;
  InstallFunction(Global, 'print', Print, 0, kNoAttributes);
  Printed := '';
  Source := StringFromUtf8(kScripts[I].Source);
  NameText := StringFromUtf8(Name + '.js');
  EXPECT_TRUE(TryRun(Run), 'it throws nothing');
  { what promises have left to be done }
  RunMicrotasks;
  IsBaselineOn := True;
  IsBaselineAlways := False;
  Expected := kScripts[I].Printed;
  if Printed = Expected then
  begin
    EXPECT_TRUE(True, 'it prints the same');
    Exit;
  end;
  { the first line that is not the same }
  Line := 1;
  Start := 1;
  I := 1;
  while (I <= Length(Expected)) and (I <= Length(Printed)) and (Expected[I] = Printed[I]) do
  begin
    if Expected[I] = #10 then
    begin
      Inc(Line);
      Start := I + 1;
    end;
    Inc(I);
  end;
  if IsCompiled then
    WriteLn('as machine code');
  WriteLn('line ', Line, ' is     ', LineOf(Printed));
  WriteLn('and should be ', LineOf(Expected));
  EXPECT_TRUE(False, 'it prints something else');
end;

procedure RunCase(const Name: string);
begin
  RunOneWay(Name, False);
  if kHasMacroAssembler then
    RunOneWay(Name, True);
end;

{ each script is a test of its own }
procedure Accessors;
begin
  RunCase('accessors');
end;

procedure Arguments;
begin
  RunCase('arguments');
end;

procedure ArrayErrors;
begin
  RunCase('array_errors');
end;

procedure Arrays;
begin
  RunCase('arrays');
end;

procedure AsyncStacks;
begin
  RunCase('async_stacks');
end;

procedure Basics;
begin
  RunCase('basics');
end;

procedure Calendars;
begin
  RunCase('calendars');
end;

procedure CallSites;
begin
  RunCase('call_sites');
end;

procedure Collections;
begin
  RunCase('collections');
end;

procedure Dates;
begin
  RunCase('dates');
end;

procedure DisposableStacks;
begin
  RunCase('disposable_stacks');
end;

procedure ErrorCalls;
begin
  RunCase('error_calls');
end;

procedure Iterators;
begin
  RunCase('iterators');
end;

procedure Json;
begin
  RunCase('json');
end;

procedure NumberTexts;
begin
  RunCase('number_texts');
end;

procedure Numbers;
begin
  RunCase('numbers');
end;

procedure Operators;
begin
  RunCase('operators');
end;

procedure Places;
begin
  RunCase('places');
end;

procedure Promises;
begin
  RunCase('promises');
end;

procedure Regexps;
begin
  RunCase('regexps');
end;

procedure SmallThings;
begin
  RunCase('small_things');
end;

procedure StackTraces;
begin
  RunCase('stack_traces');
end;

procedure StringSymbols;
begin
  RunCase('string_symbols');
end;

procedure Strings;
begin
  RunCase('strings');
end;

procedure Temporal;
begin
  RunCase('temporal');
end;

procedure TimeZones;
begin
  RunCase('time_zones');
end;

procedure TypedArrays;
begin
  RunCase('typed_arrays');
end;

procedure WideOperands;
begin
  RunCase('wide_operands');
end;

procedure RegisterTests;
begin
  TEST('ScriptsTest', 'Accessors', Accessors);
  TEST('ScriptsTest', 'Arguments', Arguments);
  TEST('ScriptsTest', 'ArrayErrors', ArrayErrors);
  TEST('ScriptsTest', 'Arrays', Arrays);
  TEST('ScriptsTest', 'AsyncStacks', AsyncStacks);
  TEST('ScriptsTest', 'Basics', Basics);
  TEST('ScriptsTest', 'Calendars', Calendars);
  TEST('ScriptsTest', 'CallSites', CallSites);
  TEST('ScriptsTest', 'Collections', Collections);
  TEST('ScriptsTest', 'Dates', Dates);
  TEST('ScriptsTest', 'DisposableStacks', DisposableStacks);
  TEST('ScriptsTest', 'ErrorCalls', ErrorCalls);
  TEST('ScriptsTest', 'Iterators', Iterators);
  TEST('ScriptsTest', 'Json', Json);
  TEST('ScriptsTest', 'NumberTexts', NumberTexts);
  TEST('ScriptsTest', 'Numbers', Numbers);
  TEST('ScriptsTest', 'Operators', Operators);
  TEST('ScriptsTest', 'Places', Places);
  TEST('ScriptsTest', 'Promises', Promises);
  TEST('ScriptsTest', 'Regexps', Regexps);
  TEST('ScriptsTest', 'SmallThings', SmallThings);
  TEST('ScriptsTest', 'StackTraces', StackTraces);
  TEST('ScriptsTest', 'StringSymbols', StringSymbols);
  TEST('ScriptsTest', 'Strings', Strings);
  TEST('ScriptsTest', 'Temporal', Temporal);
  TEST('ScriptsTest', 'TimeZones', TimeZones);
  TEST('ScriptsTest', 'TypedArrays', TypedArrays);
  TEST('ScriptsTest', 'WideOperands', WideOperands);
end;

end.
