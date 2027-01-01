{ visit - opens pages over the network, runs their scripts, and draws what the window shows:
    visit FOLDER ADDRESS...
  BLAISE_FONTS and BLAISE_FONT_LIST say where the fonts are, BLAISE_ROOTS names a file with more certificates to trust,
  VISIT_SIZE=1200x3000 is another size for the window, and VISIT_SECONDS says how long a page has time.
  With VISIT_LOG=1 there is also a line for all that is fetched, all errors, and all that scripts say in the console.
  VISIT_QUIET says how many seconds scripts may go on after the page has loaded. VISIT_FIRST and VISIT_SCRIPT are
  scripts that run in the page when it has loaded, and at the end; their values are told. FOLDER gets the
  picture of page N as N.raw (4 bytes for each pixel: blue, green, red and alpha), and its text as N.txt. One line for
  each page says how it went. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
program visit;

{$mode delphi}{$H+}

uses
  SysUtils, blaise.platform, url.gurl, base.strings.string_view, skia.pixmap, v8.objects, v8.object_, v8.messages,
    v8.string_,
    v8.roots, v8.builtins,
  v8.builtins_console,
  blink.heap, blink.core_initializer, blink.event_loop, blink.fetcher, blink.dom, blink.local_frame, blink.dom_window,
  blink.page_layout, blink.element_inner_text, blink.fragment_painter, blink.layer_drawing, blink.paint_artifact,
  blink.script_controller, network.url_loader, loaded_page;

type
  { Comes round ten times a second, so that no wait for a server or a timer is longer than that. }
  TTickTask = class(TTask)
  public
    procedure Run; override;
  end;

  { With VISIT_LOG: something that is on its way, and tells how it went. }
  TLoggedStep = class(TFetchStep)
  public
    Step: TFetchStep;
    Url, Purpose: RawByteString;
    Start: Int64;
    destructor Destroy; override;
    function IsDone: Boolean; override;
  end;

var
  Folder: string;
  IsLogging: Boolean;
  { who starts what is fetched, if a TLoggedStep stands before it }
  RealStartFetch: function(const Request: TFetchRequest): TFetchStep;
  Errors: LongInt;
  FirstError: UnicodeString;

procedure TTickTask.Run;
begin
  PostTask(Self, 100);
end;

destructor TLoggedStep.Destroy;
begin
  Step.Free;
  inherited Destroy;
end;

function TLoggedStep.IsDone: Boolean;
begin
  Result := Step.IsDone;
  if not Result then
    Exit;
  IsThere := Step.IsThere;
  Answer := Step.Answer;
  WriteLn('  ', Answer.Status, ' ', (PlatformMicros - Start) div 1000, ' ms ', Length(Answer.Body), ' ',
    Answer.Header('content-type'), ' ', Purpose, ' ', Copy(Url, 1, 200));
end;

function StartLogged(const Request: TFetchRequest): TFetchStep;
var
  S: TLoggedStep;
begin
  S := TLoggedStep.Create;
  S.Step := RealStartFetch(Request);
  S.Url := Request.Url.Spec;
  S.Purpose := Request.Destination;
  S.Start := PlatformMicros;
  Result := S;
end;

{ What a script says in the console, as one line. Objects are only named. }
procedure LogConsole(Method: TConsoleMethod; const A: TArguments);
var
  I: LongInt;
begin
  if not (Method in [TConsoleMethod.kDebug..TConsoleMethod.kWarn, TConsoleMethod.kTrace, TConsoleMethod.kAssert]) then
    Exit;
  Write('  console:');
  for I := 0 to A.Count - 1 do
    Write(' ', UTF8Encode(Copy(ToUnicodeString(NoSideEffectsToString(A[I])), 1, 1000)));
  WriteLn;
end;

const
  { microseconds between two pictures of the page while it is still changing }
  kFrame = 500000;

procedure SaveText(const Name: string; const Text: RawByteString);
var
  F: file;
begin
  Assign(F, Name);
  Rewrite(F, 1);
  if Text <> '' then
    BlockWrite(F, Text[1], Length(Text));
  Close(F);
end;

{ What a window does now and then: only what is about to be painted has its fonts and backgrounds loaded. }
procedure PaintOnly(Window: TDOMWindow);
var
  Layout: TPageLayout;
  Artifact: TPaintArtifact;
begin
  Layout := LaidOut(Window.Document);
  if Layout = nil then
    Exit;
  Artifact := TPaintArtifact.Create;
  try
    PaintPage(Layout.View, Layout.Result_.Box, Layout.Engine.Images, Artifact, True);
  finally
    Artifact.Free;
  end;
end;

{ The window from its corner down, with all pictures and frames of the page that have come. }
procedure DrawPage(Window: TDOMWindow; const Name: string);
var
  Layout: TPageLayout;
  Artifact: TPaintArtifact;
  Bitmap: TSkBitmap;
  F: file;
begin
  Layout := LaidOut(Window.Document);
  if Layout = nil then
    Exit;
  Artifact := TPaintArtifact.Create;
  try
    PaintPage(Layout.View, Layout.Result_.Box, Layout.Engine.Images, Artifact, True);
    Bitmap.Allocate(Layout.Size.Width, Layout.Size.Height);
    DrawArtifact(Artifact, Bitmap.Pixmap);
  finally
    Artifact.Free;
  end;
  Assign(F, Name);
  Rewrite(F, 1);
  BlockWrite(F, Bitmap.Pixmap.Pixels^, Layout.Size.Width * Layout.Size.Height * 4);
  Close(F);
end;

procedure CountError(Window: TDOMWindow; Error: TTagged; const Text: UnicodeString);
begin
  if Errors = 0 then
    FirstError := Text;
  Inc(Errors);
  if IsLogging then
    WriteLn('  error: ', UTF8Encode(Text));
end;

{ Runs a script in the page, and tells its value. }
procedure Ask(Window: TDOMWindow; const Script: RawByteString);
var
  Answer: TTagged;
begin
  if (Script <> '') and RunClassicScript(Window, UTF8Decode(Script), 'visit', Answer) then
    WriteLn('  script: ', UTF8Encode(ToUnicodeString(NoSideEffectsToString(Answer))));
end;

procedure FindFonts;
begin
  PrepareFonts(GetEnvironmentVariable('BLAISE_FONT_LIST'), GetEnvironmentVariable('BLAISE_FONTS'));
end;

procedure Visit_(Number: LongInt; const Address: string);
var
  Page: TFrame;
  Start, Loaded, Stop, Quiet, NextFrame: Int64;
  Text: UnicodeString;
begin
  Errors := 0;
  FirstError := '';
  Start := PlatformMicros;
  Stop := Start + StrToIntDef(GetEnvironmentVariable('VISIT_SECONDS'), 30) * Int64(1000000);
  Page := NewPage;
  Page.Navigate(TGURL.Create(SV(RawByteString(Address))));
  Loaded := 0;
  { After it has loaded, scripts may go on for a little while to put in the rest. }
  Quiet := 0;
  NextFrame := 0;
  while PlatformMicros < Stop do
  begin
    if (Loaded = 0) and not Page.Window.IsInitial and (Page.Navigation = nil) and
      (Page.Window.Stage >= TLoadStage.kLoaded) then
    begin
      Loaded := PlatformMicros;
      Ask(Page.Window, GetEnvironmentVariable('VISIT_FIRST'));
      Quiet := Loaded + StrToIntDef(GetEnvironmentVariable('VISIT_QUIET'), 2) * Int64(1000000);
      if Quiet < Stop then
        Stop := Quiet;
    end;
    if (Loaded > 0) and (PlatformMicros >= NextFrame) then
    begin
      PaintOnly(Page.Window);
      NextFrame := PlatformMicros + kFrame;
    end;
    if not RunTask then
      Break;
  end;
  Ask(Page.Window, GetEnvironmentVariable('VISIT_SCRIPT'));
  Text := '';
  if Page.Window.Document.DocumentElement <> nil then
    Text := SeenText(Page.Window.Document.DocumentElement);
  SaveText(Folder + '/' + IntToStr(Number) + '.txt', UTF8Encode(Text));
  DrawPage(Page.Window, Folder + '/' + IntToStr(Number) + '.raw');
  if Loaded > 0 then
    Loaded := (Loaded - Start) div 1000;
  WriteLn(Number, #9, Address, #9, Page.Window.Document.Url, #9, 'loaded ', Loaded, ' ms, all ',
    (PlatformMicros - Start) div 1000, ' ms', #9, Length(Text), ' characters', #9, Errors, ' errors ',
    UTF8Encode(Copy(FirstError, 1, 150)));
  Flush(Output);
end;

{ "1200x3000" }
procedure ReadWindowSize(const Size: string);
var
  X: LongInt;
begin
  X := Pos('x', Size);
  if X = 0 then
    Exit;
  WindowWidth := StrToIntDef(Copy(Size, 1, X - 1), WindowWidth);
  WindowHeight := StrToIntDef(Copy(Size, X + 1, 10), WindowHeight);
end;

var
  I: LongInt;
  Roots: RawByteString;
begin
  Folder := ParamStr(1);
  ReadWindowSize(GetEnvironmentVariable('VISIT_SIZE'));
  InitializeCore;
  PrepareFontManager := FindFonts;
  TellError := CountError;
  StartNetwork(kUserAgent);
  if PlatformFile(GetEnvironmentVariable('BLAISE_ROOTS'), 100 * 1024 * 1024, Roots) then
    NetworkContext.Session.TrustStore.AddTrustedRootsFromPEM(Roots);
  PostTask(TTickTask.Create);
  IsLogging := GetEnvironmentVariable('VISIT_LOG') = '1';
  if IsLogging then
  begin
    RealStartFetch := OnStartFetch;
    OnStartFetch := StartLogged;
    ConsoleDelegate := LogConsole;
  end;
  for I := 2 to ParamCount do
    Visit_(I - 1, ParamStr(I));
end.
