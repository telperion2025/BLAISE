{ d8 - runs scripts, as V8's shell of the same name does. After Chromium 150's v8/src/d8/d8.cc.
    d8 [OPTION...] FILE...
  Beside what the language has, scripts find print, write, read, load, quit, setTimeout, gc, d8, performance and Realm,
  and with --allow-natives-syntax what V8's own tests call, as %HaveSameMap. --throws, --ignore-unhandled-promises and
  --noasync-stack-traces mean what they do there; other options are read and mean nothing. If a script throws and
  nobody catches it, that is written, and the program ends with 1. Files whose name ends with .mjs, or that --module
  stands before, are modules; those after --json have a value in each line.
  Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt. }
program d8;

{$mode delphi}{$H+}{$scopedenums on}{$modeswitch nestedprocvars}

uses
  blaise.platform, v8.bootstrapper, v8.builtins, v8.builtins_array_buffer, v8.builtins_collections,
  v8.baseline_compiler, v8.builtins_console, v8.builtins_json, v8.compiler, v8.contexts, v8.dictionary, v8.execution,
    v8.frames, v8.heap,
  v8.install, v8.isolate, v8.js_objects, v8.messages, v8.object_, v8.objects, v8.promise, v8.roots, v8.runtime_test,
  v8.source_text_module, v8.string_, d8_modules;

const
  kMaxFileSize = 256 shl 20;

{ a string of V8 on the screen }
procedure WriteText(V: TTagged);
begin
  Write(ToUtf8(V));
end;

{ with a space between two of them }
procedure WriteArguments(const A: TArguments);
var
  I: LongInt;
begin
  for I := 0 to A.Count - 1 do
  begin
    if I > 0 then
      Write(' ');
    { a symbol cannot be made a string, so its description is written }
    if HasType(A[I], TInstanceType.SYMBOL) then
      WriteText(ToString(PSymbol(At(A[I])).Description))
    else
      WriteText(ToString(A[I]));
  end;
end;

{ the functions that a script finds. This one ends no line }
function WriteOnly(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
  WriteArguments(A);
end;

function Print(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
  WriteArguments(A);
  WriteLn;
end;

{ as a script would throw it }
procedure ThrowText(S: PAnsiChar);
begin
  Throw(ConstructError(ErrorFunction(TErrorKind.kError), UndefinedValue, AsciiString(S), UndefinedValue));
end;

{ what console.log and the others write: the name of the method first, but not for log }
procedure TellConsole(Method: TConsoleMethod; const A: TArguments);
const
  kNames: array[TConsoleMethod] of PAnsiChar = ('debug', 'error', 'info', nil, 'warn', nil, nil, nil, 'trace', nil,
    nil, nil, nil, nil, nil, 'assert', nil, nil, nil, nil, nil, nil);
begin
  { those that write nothing here }
  if (kNames[Method] = nil) and (Method <> TConsoleMethod.kLog) then
    Exit;
  if kNames[Method] <> nil then
    Write('console.', kNames[Method], ': ');
  WriteArguments(A);
  WriteLn;
  if Method = TConsoleMethod.kAssert then
    ThrowText('console.assert failed');
end;

{ 0 if there is none }
function FileText(const Name: RawByteString): TTagged;
var
  Bytes: RawByteString;
begin
  Result := 0;
  if PlatformFile(Name, kMaxFileSize, Bytes) then
    Result := StringFromUtf8(Bytes);
end;

{ throws if the file cannot be read }
function FileArgument(V: TTagged): TTagged;
begin
  Result := FileText(ToUtf8(V));
  if Result = 0 then
    Throw(Concat(AsciiString('Error loading file: '), V));
end;

function Read(const A: TArguments): TTagged;
begin
  Result := FileArgument(ToString(A[0]));
end;

{ runs one file after the other }
function Load(const A: TArguments): TTagged;
var
  I: LongInt;
  Name: TTagged;
begin
  Result := UndefinedValue;
  for I := 0 to A.Count - 1 do
  begin
    Name := ToString(A[I]);
    RunScript(FileArgument(Name), Name);
  end;
end;

function Quit(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
  Halt(ToInt32(A[0]));
end;

{ a test asks for it when it wants to see what is left }
function Collect(const A: TArguments): TTagged;
begin
  CollectGarbage;
  Result := UndefinedValue;
end;

{ the message with the line where it happened, and then the stack }
procedure ReportError(Error: TTagged);
var
  Script, Text: TTagged;
  Position, Stop, Line, Column, I: LongInt;

  { both can run code of the script, so an error in them must be caught }
  procedure MakeText;
  begin
    Text := ToString(Error);
  end;

  procedure MakeStack;
  begin
    Text := UndefinedValue;
    if IsReceiver(Error) then
      Text := GetProperty(Error, Str[sStack]);
  end;

begin
  Text := 0;
  { even that threw }
  if not TryRun(MakeText) then
    Text := AsciiString('an error that cannot be written');
  if ErrorLocation(Error, Script, Position, Stop) then
  begin
    PositionInScript(Script, Position, Line, Column);
    WriteText(NoSideEffectsToString(PScript(At(Script)).Name));
    Write(':', Line + 1, ': ');
    WriteText(Text);
    WriteLn;
    { the line of the script, and below it a mark under each character that is meant }
    WriteText(SourceLine(Script, Line));
    WriteLn;
    Write('^':Column + 1);
    for I := Position + 2 to Stop do
      Write('^');
    WriteLn;
  end
  else
  begin
    WriteText(Text);
    WriteLn;
  end;
  { the stack, if the error has one }
  if TryRun(MakeStack) and IsString(Text) then
  begin
    WriteText(Text);
    WriteLn;
  end;
  WriteLn;
end;

{ False if it cannot be read, or threw }
function RunFile(const Name: string): Boolean;
var
  Source, NameText: TTagged;

  procedure Run;
  begin
    RunScript(Source, NameText);
  end;

begin
  Source := FileText(Name);
  if Source = 0 then
  begin
    WriteLn('Error reading ', Name);
    Exit(False);
  end;
  NameText := StringFromUtf8(Name);
  Result := TryRun(Run);
  if not Result then
    ReportError(CaughtException);
end;

{ --- what is done after a script --- }

var
  { arrays: functions that setTimeout was given; and in turn promises and why they were rejected }
  Timers, Rejected: TTagged;
  IgnoresRejections: Boolean;
  StartTime: Int64;

{ the time is not looked at: what comes first is called first }
function SetTimeout(const A: TArguments): TTagged;
begin
  ArrayPush(Timers, A[0]);
  Result := 0;
end;

{ called when a promise is rejected, and again when somebody takes care of it }
procedure TrackRejection(Promise, Value: TTagged);
var
  I: LongWord;
begin
  if IgnoresRejections then
    Exit;
  { the hole stands for the second case }
  if Value = TheHoleValue then
  begin
    { now somebody waits for it }
    I := 0;
    while I < ArrayLength(Rejected) do
    begin
      { its place stays empty, so that the others keep theirs }
      if GetElement(Rejected, I) = Promise then
        PutProperty(Rejected, KeyOfIndex(I), UndefinedValue);
      Inc(I, 2);
    end;
    Exit;
  end;
  { what is no object has no stack, so there is an error in its place }
  if not IsReceiver(Value) then
  begin
    Value := ConstructError(ErrorFunction(TErrorKind.kError), UndefinedValue, AsciiString('Unhandled Promise.'),
      UndefinedValue);
    CaptureErrorStack(Value, 0);
  end;
  ArrayPush(Rejected, Promise);
  ArrayPush(Rejected, Value);
end;

{ False if a timer threw }
function RunTimers: Boolean;
var
  Next: LongWord;
  F: TTagged;
  HasCleaned: Boolean;

  { what was cleared by the garbage collector, and who waits for memory to change }
  procedure CleanUp;
  begin
    HasCleaned := CleanUpRegistries or RunWaiters;
  end;

  procedure RunTimer;
  begin
    Call(F, UndefinedValue);
  end;

  procedure Try_(P: TNestedProcedure);
  begin
    { one that throws does not stop the others }
    if not TryRun(P) then
    begin
      ReportError(CaughtException);
      Result := False;
    end;
    RunMicrotasks;
  end;

begin
  Next := 0;
  Result := True;
  RunMicrotasks;
  { until nothing has happened in a whole round }
  repeat
    HasCleaned := False;
    Try_(CleanUp);
    { no timer is left }
    if Next = ArrayLength(Timers) then
      Continue;
    F := GetElement(Timers, Next);
    Inc(Next);
    HasCleaned := True;
    Try_(RunTimer);
  until not HasCleaned;
  Timers := NewArray([]);
end;

{ the same for a module. It goes on until that has run, or nothing happens any more }
function RunModuleFile(const Name: string): Boolean;
var
  Module, Promise, Stalled: TTagged;

  procedure Run;
  begin
    Promise := RunModule(Name, Module);
  end;

begin
  Promise := UndefinedValue;
  Result := TryRun(Run);
  if not Result then
  begin
    ReportError(CaughtException);
    Exit;
  end;
  Result := RunTimers;
  { the module itself threw }
  if PromiseState(Promise) = TPromiseState.kRejected then
  begin
    MarkAsHandled(Promise);
    ReportError(PromiseResult(Promise));
    Exit(False);
  end;
  { it waits for something that never comes }
  Stalled := StalledModule(Module);
  if Stalled <> 0 then
  begin
    ReportError(StalledModuleError(Stalled));
    Exit(False);
  end;
end;

{ each line is a value }
function RunJson(const Name: string): Boolean;
var
  Text: TTagged;
  Start, Stop: LongInt;

  procedure Parse;
  begin
    ParseJSON(SubString(Text, Start, Stop));
  end;

begin
  Text := FileText(Name);
  if Text = 0 then
  begin
    WriteLn('Error reading ''', Name, '''');
    Exit(False);
  end;
  Start := 0;
  Result := True;
  while Result and (Start < StringLength(Text)) do
  begin
    Stop := Start;
    { up to the end of the line }
    while (Stop < StringLength(Text)) and (CharCodeAt(Text, Stop) <> 10) do
      Inc(Stop);
    Result := TryRun(Parse);
    Start := Stop + 1;
  end;
  if not Result then
    ReportError(CaughtException);
end;

{ how many }
function ReportRejections: LongInt;
var
  I: LongWord;
begin
  Result := 0;
  I := 0;
  while I < ArrayLength(Rejected) do
  begin
    { those that somebody took care of later are empty }
    if GetElement(Rejected, I) <> UndefinedValue then
    begin
      ReportError(GetElement(Rejected, I + 1));
      Inc(Result);
    end;
    Inc(I, 2);
  end;
end;

{ milliseconds since the start, with parts }
function PerformanceNow(const A: TArguments): TTagged;
begin
  Result := NewNumber((PlatformMicros - StartTime) / 1000);
end;

{ --- d8 and performance --- }

{ is there such a file? }
function FileExists_(const A: TArguments): TTagged;
var
  Name: TTagged;
begin
  Name := ToString(A[0]);
  if FileText(ToUtf8(Name)) <> 0 then
    Result := TrueValue
  else
    Result := FalseValue;
end;

{ a point in time with a name, as a page can set it }
function PerformanceMark(const A: TArguments): TTagged;
begin
  if not IsString(A[0]) then
    ThrowText('Invalid ''name'' argument');
  Result := NewPlainObject;
  InstallValue(Result, 'entryType', AsciiString('mark'), kReadOnly);
  InstallValue(Result, 'name', A[0], kReadOnly);
  InstallValue(Result, 'startTime', PerformanceNow(A), kReadOnly);
  InstallValue(Result, 'duration', Smi(0), kReadOnly);
end;

{ --- Realm: pages beside the first one, each with its own objects --- }

var
  { an array: of NATIVE_CONTEXTs, or undefined for those that are no more. The current one is that in which a script
    was started, and not the one of the function that runs }
  Realms, SharedValue: TTagged;
  CurrentRealm: LongInt;

procedure InstallShell; forward;

function EmptyConstructor(const A: TArguments): TTagged;
begin
  Result := A.Receiver;
end;

function RealmArgument(const A: TArguments): LongInt;
begin
  { a number that a script gave: is there such a realm? }
  if not IsNumber(A[0]) then
    ThrowText('Invalid argument');
  Result := ToInt32(A[0]);
  if (Result < 0) or (LongWord(Result) >= ArrayLength(Realms)) or (GetElement(Realms, Result) = UndefinedValue) then
    ThrowText('Invalid realm index');
end;

procedure CreateRealm(Index: LongInt; GlobalProxy: TTagged);
var
  Old, New: TTagged;
begin
  { the new one is current while its functions are made }
  Old := CurrentNativeContext;
  New := CreateNativeContext(GlobalProxy);
  InstallShell;
  CurrentNativeContext := Old;
  PutProperty(Realms, KeyOfIndex(Index), New);
end;

{ the number of the new one is its place in the array }
function RealmCreate(const A: TArguments): TTagged;
begin
  Result := Smi(ArrayLength(Realms));
  CreateRealm(SmiValue(Result), 0);
end;

function RealmCurrent(const A: TArguments): TTagged;
begin
  Result := Smi(CurrentRealm);
end;

{ the realm that an object belongs to: its map says so }
function RealmOwner(const A: TArguments): TTagged;
var
  I: LongInt;
begin
  if not IsReceiver(A[0]) then
    ThrowText('Invalid argument');
  for I := 0 to LongInt(ArrayLength(Realms)) - 1 do
    if GetElement(Realms, I) = MapOf(A[0]).NativeContext then
      Exit(Smi(I));
  Result := UndefinedValue;
end;

function RealmGlobal(const A: TArguments): TTagged;
begin
  Result := NativeOf(GetElement(Realms, RealmArgument(A)), TNativeSlot.sGlobalProxy);
end;

{ not the first and not the current one }
function OtherRealm(const A: TArguments): LongInt;
begin
  Result := RealmArgument(A);
  if (Result = 0) or (Result = CurrentRealm) then
    ThrowText('Invalid realm index');
end;

{ the same global object from outside, but a new page behind it }
function RealmNavigate(const A: TArguments): TTagged;
var
  Index: LongInt;
  Old: TTagged;
begin
  Index := OtherRealm(A);
  Old := GetElement(Realms, Index);
  CreateRealm(Index, NativeOf(Old, TNativeSlot.sGlobalProxy));
  Result := Smi(Index);
end;

{ the global object is cut off from its page }
function RealmDetachGlobal(const A: TArguments): TTagged;
begin
  DetachGlobal(GetElement(Realms, OtherRealm(A)));
  Result := UndefinedValue;
end;

function RealmDispose(const A: TArguments): TTagged;
var
  Index: LongInt;
begin
  Index := OtherRealm(A);
  DetachGlobal(GetElement(Realms, Index));
  { the number is not used again }
  PutProperty(Realms, KeyOfIndex(Index), UndefinedValue);
  Result := UndefinedValue;
end;

function RealmEval(const A: TArguments): TTagged;
var
  Index, OldRealm: LongInt;
  OldContext, Value, Source: TTagged;
  Works: Boolean;

  procedure Run;
  begin
    Value := RunScript(Source, AsciiString('(d8)'));
  end;

begin
  { the script runs there, and what it throws is thrown here }
  Index := RealmArgument(A);
  Source := A[1];
  if not IsString(Source) then
    ThrowText('Invalid argument');
  Value := UndefinedValue;
  OldRealm := CurrentRealm;
  OldContext := CurrentNativeContext;
  CurrentRealm := Index;
  CurrentNativeContext := GetElement(Realms, Index);
  Works := TryRun(Run);
  { back again, whether it worked or not }
  CurrentRealm := OldRealm;
  CurrentNativeContext := OldContext;
  if not Works then
    Rethrow;
  Result := Value;
end;

{ a value that all realms can reach }
function GetShared(const A: TArguments): TTagged;
begin
  Result := SharedValue;
end;

function SetShared(const A: TArguments): TTagged;
begin
  SharedValue := A[0];
  Result := UndefinedValue;
end;

{ the global object of V8's shell comes from a template: there is an object of its own behind it }
procedure InstallTemplate;
var
  P: TTagged;
begin
  P := NewPlainObject;
  InstallConstructor(0, '', EmptyConstructor, 0, P);
  SetPrototypeOf(Native(TNativeSlot.sGlobalObject), P, TShouldThrow.kDontThrow);
  PutProperty(Global, KeyOfName(Sym[yToStringTag]), AsciiString('global'));
end;

procedure InstallShell;
var
  Performance, Realm, D8, Folder: TTagged;
begin
  { what the shell has beside the language }
  InstallTemplate;
  InstallFunction(Global, 'print', Print, 0, kNoAttributes);
  InstallFunction(Global, 'printErr', Print, 0, kNoAttributes);
  InstallFunction(Global, 'write', WriteOnly, 0, kNoAttributes);
  InstallFunction(Global, 'read', Read, 0, kNoAttributes);
  InstallFunction(Global, 'load', Load, 0, kNoAttributes);
  InstallFunction(Global, 'setTimeout', SetTimeout, 0, kNoAttributes);
  InstallFunction(Global, 'quit', Quit, 0, kNoAttributes);
  InstallFunction(Global, 'gc', Collect, 0, kNoAttributes);

  { other realms, for the tests that need more than one }
  Realm := NewPlainObject;
  InstallValue(Global, 'Realm', Realm, kNoAttributes);
  InstallFunction(Realm, 'current', RealmCurrent, 0, kNoAttributes);
  InstallFunction(Realm, 'owner', RealmOwner, 0, kNoAttributes);
  InstallFunction(Realm, 'global', RealmGlobal, 0, kNoAttributes);
  InstallFunction(Realm, 'create', RealmCreate, 0, kNoAttributes);
  InstallFunction(Realm, 'createAllowCrossRealmAccess', RealmCreate, 0, kNoAttributes);
  InstallFunction(Realm, 'navigate', RealmNavigate, 0, kNoAttributes);
  InstallFunction(Realm, 'navigateSameOrigin', RealmNavigate, 0, kNoAttributes);
  InstallFunction(Realm, 'detachGlobal', RealmDetachGlobal, 0, kNoAttributes);
  InstallFunction(Realm, 'dispose', RealmDispose, 0, kNoAttributes);
  InstallFunction(Realm, 'eval', RealmEval, 0, kNoAttributes);
  InstallAccessor(Realm, 'shared', GetShared, SetShared);

  { the clock }
  Performance := NewPlainObject;
  InstallValue(Global, 'performance', Performance, kNoAttributes);
  InstallFunction(Performance, 'now', PerformanceNow, 0, kNoAttributes);
  InstallFunction(Performance, 'mark', PerformanceMark, 0, kNoAttributes);

  { files }
  D8 := NewPlainObject;
  InstallValue(Global, 'd8', D8, kNoAttributes);
  Folder := NewPlainObject;
  InstallValue(D8, 'file', Folder, kNoAttributes);
  InstallFunction(Folder, 'read', Read, 0, kNoAttributes);
  InstallFunction(Folder, 'execute', Load, 0, kNoAttributes);
  InstallFunction(Folder, 'exists', FileExists_, 0, kNoAttributes);
end;

var
  I, Next: LongInt;
  Works, ExpectsToThrow: Boolean;
begin
  { everything starts here }
  StartTime := PlatformMicros;
  InitializeV8;
  CreateNativeContext;
  ConsoleDelegate := TellConsole;
  { the garbage collector must know what these hold }
  RegisterRoots(@Realms, 1);
  ExpectsToThrow := False;
  RegisterRoots(@SharedValue, 1);
  Realms := NewArray([CurrentNativeContext]);
  SharedValue := UndefinedValue;
  RegisterRoots(@Timers, 1);
  RegisterRoots(@Rejected, 1);
  Timers := NewArray([]);
  Rejected := NewArray([]);
  { the shell is asked by V8 for these }
  RejectionTracker := TrackRejection;
  UncaughtHandler := ReportError;
  ReadText := FileText;
  InitializeModuleLoader;
  { for the first realm }
  InstallShell;
  Works := True;
  Next := 1;
  { options and files in the order in which they were given }
  while Next <= ParamCount do
  begin
    I := Next;
    Inc(Next);
    { these two have the file behind them }
    if ((ParamStr(I) = '--module') or (ParamStr(I) = '--json')) and (Next <= ParamCount) then
    begin
      Inc(Next);
      if ParamStr(I) = '--module' then
        Works := RunModuleFile(ParamStr(I + 1))
      else
        Works := RunJson(ParamStr(I + 1));
      if not Works then
        Break;
      Continue;
    end;
    { an option, not a file }
    if Copy(ParamStr(I), 1, 2) = '--' then
    begin
      if (ParamStr(I) = '--allow-natives-syntax') and not AllowNativesSyntax then
      begin
        AllowNativesSyntax := True;
        InitializeRuntimeTestFunctions;
      end
      { V8 has these too. Without them a function gets machine code once it has run often }
      else if ParamStr(I) = '--jitless' then
        IsBaselineOn := False
      else if ParamStr(I) = '--always-sparkplug' then
        IsBaselineAlways := True
      else if ParamStr(I) = '--throws' then
        ExpectsToThrow := True
      else if ParamStr(I) = '--ignore-unhandled-promises' then
        IgnoresRejections := True
      else if ParamStr(I) = '--noasync-stack-traces' then
        { stacks then end where the waiting began }
        NextAsyncSite := nil
      else if ParamStr(I) = '--use-strict' then
        AllIsStrict := True
      else if ParamStr(I) = '--expose-gc-as=v8GC' then
        InstallFunction(Global, 'v8GC', Collect, 0, kNoAttributes)
      else if ParamStr(I) = '--no-can-block' then
        { a script that waits for memory would stop everything }
        AllowAtomicsWait := False
      else if ParamStr(I) = '--js-import-text' then
        AllowsText := True;
      { any other option means nothing here }
      Continue;
    end;
    { the name says what kind of file it is }
    if Copy(ParamStr(I), Length(ParamStr(I)) - 3, 4) = '.mjs' then
      Works := RunModuleFile(ParamStr(I))
    else
      Works := RunFile(ParamStr(I));
    { after the first that fails, no other file is run }
    if not RunTimers or not Works then
      Break;
  end;
  I := ReportRejections;
  if I > 0 then
    WriteLn(I, ' pending unhandled Promise rejection(s) detected.');
  { a test that must throw has failed if it did not }
  if (Works and (I = 0)) = ExpectsToThrow then
    Halt(1);
end.
