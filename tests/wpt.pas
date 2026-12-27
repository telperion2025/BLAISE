{ wpt - opens one page of the web platform tests and writes what it finds, in JSON: wpt FOLDER ADDRESS [--verbose]
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program wpt;

{$mode delphi}{$H+}{$scopedenums on}

uses
  blaise.platform, url.gurl, v8.objects, v8.builtins, v8.builtins_console, v8.install, v8.isolate, v8.js_objects,
  v8.messages, v8.object_, v8.roots, v8.string_, blink.core_initializer, blink.event_loop, blink.fetcher,
  blink.local_frame, blink.script_controller, blink.v8_binding, wpt_server;

var
  Outcome: UnicodeString;
  IsDone, IsVerbose: Boolean;

function Done(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
  if IsDone then
    Exit;
  IsDone := True;
  Outcome := ToUnicodeString(ToString(A[0]));
end;

procedure WindowMade(Window: TDOMWindow);
var
  Saved: TTagged;
begin
  if (Window.Frame.Parent <> nil) or (Window.Frame.Opener <> nil) then
    Exit;
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  InstallFunction(Global, '__wpt_done', Done, 1);
  CurrentNativeContext := Saved;
end;

procedure TellPageError(Window: TDOMWindow; Error: TTagged; const Text: UnicodeString);
begin
  if IsVerbose then
    WriteLn(StdErr, Window.Document.Url, ': ', UTF8Encode(Text), ' ', UTF8Encode(ToUnicodeString(NoSideEffectsToString(
      GetErrorStack(Error)))));
end;

procedure TellConsole(Method: TConsoleMethod; const A: TArguments);
var
  I: LongInt;
begin
  if not IsVerbose then
    Exit;
  for I := 0 to A.Count - 1 do
    Write(StdErr, UTF8Encode(ToUnicodeString(NoSideEffectsToString(A[I]))), ' ');
  WriteLn(StdErr);
end;

var
  Page: TFrame;
  Stop: Int64;
begin
  WptRoot := ParamStr(1);
  IsVerbose := ParamStr(3) = '--verbose';
  InitializeCore;
  ConsoleDelegate := TellConsole;
  TellError := TellPageError;
  WindowIsMade := WindowMade;
  OnFetch := AnswerForWpt;
  SkipsWaiting := True;
  Page := NewPage;
  Page.Navigate(GURL(UnicodeString(ParamStr(2))));
  { of the clock that jumps }
  Stop := LoopTime + 120 * Int64(1000000);
  while not IsDone and (LoopTime < Stop) and RunTask do;
  if IsDone then
    WriteLn(UTF8Encode(Outcome))
  else
    WriteLn('{"status": -1, "message": "no result", "subtests": []}');
end.
