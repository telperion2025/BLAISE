{ wpt - opens one page of the web platform tests and writes what it finds, in JSON: wpt FOLDER ADDRESS [--verbose]
  BLAISE_FONTS in the environment is the folder with the fonts of tests/fonts.txt, and BLAISE_FONT_LIST that file.
  BLAISE_WPT_DRIVER is tests/wpt_driver.js, for the tests that use the mouse and the keys. BLAISE_WPT_HANDLERS is
  tools/wpt_handlers.py, for the tests that need more from the server than files.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
program wpt;

{$mode delphi}{$H+}{$scopedenums on}

uses
  SysUtils, blaise.platform, url.gurl, v8.objects, v8.builtins, v8.builtins_console, v8.install, v8.isolate,
  v8.js_objects, v8.messages, v8.object_, v8.roots, v8.string_, blink.core_initializer, blink.event_loop, blink.fetcher,
  blink.dom, blink.event_handler, blink.keyboard_event_manager, blink.local_frame, blink.script_controller,
  blink.page_layout, blink.dom_window, blink.v8_binding, blink.cookie_jar, net.cookie_monster, net.parsed_cookie,
  base.time.time,
  net.proxy_config,  network.url_loader, loaded_page, wpt_server;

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

{ __wpt_input(window, what, ...): see tests/wpt_driver.js }
function DoInput(const A: TArguments): TTagged;
var
  Window: TDOMWindow;
  Page: TFrame;
  What, Kind: UnicodeString;
  X, Y: Double;
  P: TPointerInput;
  K: TKeyInput;

  function Num(Index: LongInt): Double;
  begin
    Result := NumberValue(ToNumber(A[Index]));
  end;

  function Held(Index: LongInt): TModifiers;
  var
    M: TModifier;
  begin
    Result := [];
    for M := Low(TModifier) to High(TModifier) do
      if Trunc(Num(Index)) and (1 shl Ord(M)) <> 0 then
        Include(Result, M);
  end;

begin
  Result := UndefinedValue;
  if not (Unwrap(A[0]) is TDOMWindow) then
    Exit;
  Window := TDOMWindow(Unwrap(A[0]));
  if not Window.IsShown then
    Exit;
  Page := Window.Frame.Top;
  What := ToUnicodeString(ToString(A[1]));
  if What = 'place' then
  begin
    X := Num(2);
    Y := Num(3);
    ToPage(Window, X, Y);
    Result := NewArray([NewNumber(X), NewNumber(Y)]);
  end
  else if What = 'wheel' then
  begin
    X := Num(2);
    Y := Num(3);
    ToPage(Window, X, Y);
    WheelTurns(Page, X, Y, Num(4), Num(5), Held(6));
  end
  else if Copy(What, 1, 3) = 'key' then
  begin
    K := Default(TKeyInput);
    K.Key := ToUnicodeString(ToString(A[2]));
    K.Code := ToUnicodeString(ToString(A[3]));
    K.Location := Trunc(Num(4));
    K.Modifiers := Held(5);
    if What = 'keydown' then
      KeyGoesDown(Page, K)
    else
      KeyGoesUp(Page, K);
  end
  else
  begin
    X := Num(4);
    Y := Num(5);
    ToPage(Window, X, Y);
    Kind := ToUnicodeString(ToString(A[2]));
    P := PointerInput(TPointerKind.kMouse, X, Y);
    if Kind = 'pen' then
      P.Kind := TPointerKind.kPen
    else if Kind = 'touch' then
      P.Kind := TPointerKind.kTouch;
    P.Id := Trunc(Num(3));
    P.Button := Trunc(Num(6));
    P.Buttons := Trunc(Num(7));
    P.Modifiers := Held(8);
    P.Width := Num(9);
    P.Height := Num(10);
    P.Pressure := Num(11);
    P.TangentialPressure := Num(12);
    P.TiltX := Trunc(Num(13));
    P.TiltY := Trunc(Num(14));
    P.Twist := Trunc(Num(15));
    if What = 'pointermove' then
      PointerMoves(Page, P)
    else if What = 'pointerdown' then
      PointerGoesDown(Page, P)
    else if What = 'pointerup' then
      PointerGoesUp(Page, P)
    else
      PointerIsCanceled(Page, P);
  end;
end;

{ __wpt_cookies(what): 'delete' forgets all cookies, also those that a script cannot see. 'all' gives those of the
  page's host, each as an array: name, value, domain, path, secure, httpOnly, the second in which it ends or null,
    sameSite }
function DoCookies(const A: TArguments): TTagged;
const
  kSameSiteNames: array[TCookieSameSite] of RawByteString = ('Lax', 'None', 'Lax', 'Strict');
var
  C: TCanonicalCookie;
  Found: TTagged;
  Count: LongInt;

  function EndOf(const C: TCanonicalCookie): TTagged;
  begin
    if C.Expires.is_null then
      Result := NullValue
    else
      Result := NewNumber(Int(C.Expires.InSecondsFSinceUnixEpoch));
  end;

begin
  Result := UndefinedValue;
  if ToUnicodeString(ToString(A[0])) = 'delete' then
  begin
    CookieMonster.DeleteAll;
    Exit;
  end;
  Found := NewFixedArray(Length(CookieMonster.Cookies));
  Count := 0;
  for C in CookieMonster.Cookies do
    if C.IsDomainMatch(ToUtf8(ToString(A[1]))) then
    begin
      FixedArray(Found).Items[Count] := NewArray([StringFromUtf8(C.Name), StringFromUtf8(C.Value),
        StringFromUtf8(C.Domain), StringFromUtf8(C.Path), ToBoolean_(C.Secure), ToBoolean_(C.HttpOnly), EndOf(C),
        StringFromUtf8(kSameSiteNames[C.SameSite])]);
      Inc(Count);
    end;
  Result := NewArrayWithElements(Found, Count);
end;

procedure WindowMade(Window: TDOMWindow);
var
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Window.Realm.Context;
  InstallFunction(Global, '__wpt_input', DoInput, 2);
  InstallFunction(Global, '__wpt_cookies', DoCookies, 2);
  if (Window.Frame.Parent = nil) and (Window.Frame.Opener = nil) then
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

procedure FindFonts;
begin
  PrepareFonts(GetEnvironmentVariable('BLAISE_FONT_LIST'), GetEnvironmentVariable('BLAISE_FONTS'));
end;

{ Only WebSockets go over the network, to the servers of tools/wpt_sockets.py on this computer. If these do not run the
  connections are refused. All other answers are made here. }
procedure StartSockets;
var
  Root: RawByteString;
begin
  StartNetwork('Mozilla/5.0 BLAISE');
  OnStartFetch := nil;
  { a proxy knows nothing of this computer }
  NetworkContext.Session.Proxies := Default(TProxyConfig);
  if PlatformFile(WptRoot + '/tools/certs/cacert.pem', 1024 * 1024, Root) then
    NetworkContext.Session.TrustStore.AddTrustedRootsFromPEM(Root);
end;

type
  { what the version of a document was when its style was last brought up to date }
  TStyledMark = class(TWindowPart)
  public
    Version: QWord;
  end;

var
  PreviousAfterFrame: procedure(Window: TDOMWindow);

{ Nothing is painted here, but where a browser would do that the style is brought up to date, as this starts transitions. }
procedure StyleAfterFrame(Window: TDOMWindow);
var
  Mark: TStyledMark;
begin
  if Assigned(PreviousAfterFrame) then
    PreviousAfterFrame(Window);
  if Window.IsShown then
  begin
    Styled(Window.Document);
    Mark := TStyledMark.Create(Window, -1);
    Mark.Version := VersionOf(Window.Document);
    Window.Parts['styled for test'] := Mark;
  end;
end;

{ A browser makes a new picture when something has changed. }
procedure AskForFrames(Frame: TFrame);
var
  I: SizeInt;
  Mark: TStyledMark;
begin
  if (Frame.Window <> nil) and Frame.Window.IsShown then
  begin
    Mark := TStyledMark(Frame.Window.Parts['styled for test']);
    if (Mark = nil) or (Mark.Version <> VersionOf(Frame.Window.Document)) then
      RequestFrame(Frame.Window);
  end;
  for I := 0 to High(Frame.Children) do
    AskForFrames(Frame.Children[I]);
end;

var
  Page: TFrame;
  Stop: Int64;
begin
  WptRoot := ParamStr(1);
  WptDriver := GetEnvironmentVariable('BLAISE_WPT_DRIVER');
  WptHandlers := GetEnvironmentVariable('BLAISE_WPT_HANDLERS');
  IsVerbose := ParamStr(3) = '--verbose';
  InitializeCore;
  if GetEnvironmentVariable('BLAISE_FONTS') <> '' then
    PrepareFontManager := FindFonts;
  ConsoleDelegate := TellConsole;
  TellError := TellPageError;
  WindowIsMade := WindowMade;
  OnFetch := AnswerForWpt;
  StartSockets;
  SkipsWaiting := True;
  Page := NewPage;
  Page.Navigate(GURL(UnicodeString(ParamStr(2))));
  { of the clock that jumps }
  Stop := LoopTime + 120 * Int64(1000000);
  PreviousAfterFrame := AfterFrame;
  AfterFrame := StyleAfterFrame;
  while not IsDone and (LoopTime < Stop) and RunTask do
    AskForFrames(Page);
  if IsDone then
    WriteLn(UTF8Encode(Outcome))
  else
    WriteLn('{"status": -1, "message": "no result", "subtests": []}');
end.
