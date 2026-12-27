{ d8 - runs scripts, as V8's shell of the same name does. After Chromium 150's v8/src/d8/d8.cc.
    d8 FILE...
  Beside what the language has, scripts find print, read, load, quit, setTimeout and gc. If one throws and nobody
  catches it, that is written, and the program ends with 1. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt. }
program d8;

{$mode delphi}{$H+}{$scopedenums on}{$modeswitch nestedprocvars}

uses
  blaise.platform, v8.bootstrapper, v8.builtins, v8.builtins_collections, v8.dictionary, v8.execution, v8.heap,
    v8.install, v8.isolate,
  v8.js_objects, v8.messages, v8.object_, v8.objects, v8.promise, v8.roots, v8.string_;

const
  kMaxFileSize = 256 shl 20;

procedure WriteText(V: TTagged);
begin
  Write(ToUtf8(V));
end;

function Print(const A: TArguments): TTagged;
var
  I: LongInt;
begin
  Result := UndefinedValue;
  for I := 0 to A.Count - 1 do
  begin
    if I > 0 then
      Write(' ');
    if HasType(A[I], TInstanceType.SYMBOL) then
      WriteText(NoSideEffectsToString(A[I]))
    else
      WriteText(ToString(A[I]));
  end;
  WriteLn;
end;

{ 0 if there is none }
function FileText(const Name: string): TTagged;
var
  Bytes: RawByteString;
begin
  Result := 0;
  if PlatformFile(Name, kMaxFileSize, Bytes) then
    Result := StringFromUtf8(Bytes);
end;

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

function Collect(const A: TArguments): TTagged;
begin
  CollectGarbage;
  Result := UndefinedValue;
end;

procedure ReportError(Error: TTagged);
var
  Script, Text: TTagged;
  Position, Stop, Line, Column, I: LongInt;

  procedure MakeText;
  begin
    Text := ToString(Error);
  end;

  procedure MakeStack;
  begin
    Text := UndefinedValue;
    if IsErrorObject(Error) then
      Text := GetErrorStack(Error);
  end;

begin
  Text := 0;
  if not TryRun(MakeText) then
    Text := AsciiString('an error that cannot be written');
  if ErrorLocation(Error, Script, Position, Stop) then
  begin
    PositionInScript(Script, Position, Line, Column);
    WriteText(NoSideEffectsToString(PScript(At(Script)).Name));
    Write(':', Line + 1, ': ');
    WriteText(Text);
    WriteLn;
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
  if TryRun(MakeStack) and IsString(Text) then
  begin
    WriteText(Text);
    WriteLn;
  end;
  WriteLn;
end;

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
  StartTime: Int64;

function SetTimeout(const A: TArguments): TTagged;
begin
  ArrayPush(Timers, A[0]);
  Result := 0;
end;

procedure TrackRejection(Promise, Value: TTagged);
var
  I: LongWord;
begin
  if Value = TheHoleValue then
  begin
    { now somebody waits for it }
    I := 0;
    while I < ArrayLength(Rejected) do
    begin
      if GetElement(Rejected, I) = Promise then
        PutProperty(Rejected, KeyOfIndex(I), UndefinedValue);
      Inc(I, 2);
    end;
    Exit;
  end;
  if not IsErrorObject(Value) then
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

  procedure CleanUp;
  begin
    HasCleaned := CleanUpRegistries;
  end;

  procedure RunTimer;
  begin
    Call(F, UndefinedValue);
  end;

  procedure Try_(P: TNestedProcedure);
  begin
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
  repeat
    HasCleaned := False;
    Try_(CleanUp);
    if Next = ArrayLength(Timers) then
      Continue;
    F := GetElement(Timers, Next);
    Inc(Next);
    HasCleaned := True;
    Try_(RunTimer);
  until not HasCleaned;
  Timers := NewArray([]);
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
    if GetElement(Rejected, I) <> UndefinedValue then
    begin
      ReportError(GetElement(Rejected, I + 1));
      Inc(Result);
    end;
    Inc(I, 2);
  end;
end;

function PerformanceNow(const A: TArguments): TTagged;
begin
  Result := NewNumber((PlatformMicros - StartTime) / 1000);
end;

procedure InstallShell;
var
  Performance: TTagged;
begin
  StartTime := PlatformMicros;
  Performance := NewPlainObject;
  InstallFunction(Performance, 'now', PerformanceNow, 0, kNoAttributes);
  InstallValue(Global, 'performance', Performance);
  InstallFunction(Global, 'print', Print, 0, kNoAttributes);
  InstallFunction(Global, 'read', Read, 0, kNoAttributes);
  InstallFunction(Global, 'load', Load, 0, kNoAttributes);
  InstallFunction(Global, 'quit', Quit, 0, kNoAttributes);
  InstallFunction(Global, 'setTimeout', SetTimeout, 0, kNoAttributes);
  InstallFunction(Global, 'gc', Collect, 0, kNoAttributes);
end;

var
  I: LongInt;
  Works: Boolean;
begin
  InitializeV8;
  CreateNativeContext;
  RegisterRoots(@Timers, 1);
  RegisterRoots(@Rejected, 1);
  Timers := NewArray([]);
  Rejected := NewArray([]);
  RejectionTracker := TrackRejection;
  UncaughtHandler := ReportError;
  InstallShell;
  Works := True;
  for I := 1 to ParamCount do
  begin
    Works := RunFile(ParamStr(I)) and Works;
    if not RunTimers or not Works then
      Break;
  end;
  I := ReportRejections;
  if I > 0 then
    WriteLn(I, ' pending unhandled Promise rejection(s) detected.');
  if not Works or (I > 0) then
    Halt(1);
end.
