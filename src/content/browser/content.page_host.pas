{ content.page_host - the page processes as the browser sees them. In place of Chromium 150's
  content/browser/renderer_host/render_process_host_impl.*, render_frame_host_impl.* and
  content/browser/loader/navigation_url_loader_impl.*. Copyright 2012-2025 The Chromium Authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  There is one process for each site. All that one asks for comes in here, is looked at with the TSiteLock of the
  process, and is done or refused. What concerns a page as a whole goes on to the tab that it is in, see
  content.web_contents.

  The browser never waits for a page process. If one does not answer, only its own pages stand still. If one says
  something that Blink would never say, it is ended at once, as somebody else may have taken hold of it. }
unit content.page_host;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, skia.pixmap, ui.platform_window, blaise.platform, blaise.processes, blink.cookie_jar, blink.fetcher,
  blink.local_frame, blink.text_finder, blink.v8_binding, chrome.popup, chrome.popup_contents,
  content.child_process_security_policy, content.page_channel, content.page_messages, net.websocket_channel, url.gurl;

type
  TPageProcess = class;
  TPagePlace = class;

  { something that a page wants to have chosen, beside a place in it }
  TPageQuestion = record
    Number: Int64;
    Question: TQuestion;
    Area: TRect;
    Items: TPopupItems;
    Menu: TMenuTarget;
    Color: UnicodeString;
    Year, Month, Day: LongInt;
    IsForMany: Boolean;
  end;

  { alert and the like. The page stands still until TPagePlace.Answer }
  TPageAsking = record
    IsOpen: Boolean;
    Kind: TAsking;
    { only something within the page asks }
    IsPart: Boolean;
    Text, Fallback: UnicodeString;
  end;

  { Who has pages, and wants to know what becomes of them: a tab }
  TPageClient = class
  public
    { Place.State is another one than Before }
    procedure StateChanged(Place: TPagePlace; const Before: TPageState); virtual; abstract;
    { The page is of another site than its process, so it has to get another one. IsThere: False if there is only an
      error in Answer }
    procedure Moved(Place: TPagePlace; const Request: TFetchRequest; const Answer: TFetched); virtual; abstract;
    { nothing comes to be shown: it was a file, or the server has said so }
    procedure NothingCame(Place: TPagePlace); virtual; abstract;
    { A new picture is in the memory of the process. It is good until this ends }
    procedure Painted(Place: TPagePlace; const Picture: TSkPixmap); virtual; abstract;
    procedure WantsChoice(Place: TPagePlace; const Question: TPageQuestion); virtual; abstract;
    { Place.Asking is new }
    procedure Asks(Place: TPagePlace); virtual; abstract;
    procedure MayLeave(Place: TPagePlace; IsFine: Boolean); virtual; abstract;
    { so many steps in the history from where Place is, which is further than its process knows }
    procedure GoesBeyond(Place: TPagePlace; Delta: LongInt); virtual; abstract;
    procedure Found(Place: TPagePlace; Index, Count: LongInt); virtual; abstract;
    { it has closed itself. Place is gone after this }
    procedure Closed(Place: TPagePlace); virtual; abstract;
    { Its process has ended without being told to. Place.Process is nil already }
    procedure Crashed(Place: TPagePlace); virtual; abstract;
    { sessionStorage, which belongs to the tab }
    procedure GetSession(const Key: UnicodeString; out Keys, Values: TNameArray); virtual; abstract;
    procedure PutSession(const Key: UnicodeString; const Keys, Values: TNameArray); virtual; abstract;
  end;

  { a page in a process, or several of the same site one after the other }
  TPagePlace = class
  private
    FProcess: TPageProcess;
    FId: LongInt;
    FClient: TPageClient;
    FView: TPageView;
    procedure Tell(Kind: TToPage);
  public
    { as the process says. The address in it has been looked at }
    State: TPageState;
    { the last one of kHistory }
    History: TSavedPlaces;
    HasHistory: Boolean;
    Cursor: TWindowCursor;
    Link: UnicodeString;
    Asking: TPageAsking;
    { it rests: another page is in its place }
    IsParked: Boolean;
    destructor Destroy; override;
    { It needs its process no more. What is known of it stays, so that it can be brought back with Restore }
    procedure LetGo;
    procedure Navigate(const Url: TGURL; IsOfPerson: Boolean);
    procedure TakeAnswer(const Request: TFetchRequest; const Answer: TFetched);
    procedure Restore(const Places: TSavedPlaces; Index, Error: LongInt);
    procedure SetView(const View: TPageView);
    procedure SetShown(Value: Boolean);
    procedure SetFocus(Value: Boolean);
    procedure SendEvent(const Event: TWindowEvent);
    procedure ReleaseMouse;
    procedure Traverse(Delta: LongInt);
    procedure Reload;
    procedure Stop;
    procedure WantToLeave;
    { how many places of its history stay, or -1 for all }
    procedure Park(Places: LongInt);
    procedure ReturnTo(Index: LongInt);
    procedure SetAround(Before, After: LongInt);
    procedure Command(const Word: UnicodeString);
    procedure Find(const Text: UnicodeString; Way: TFindWay);
    procedure GiveUp(Error: LongInt);
    { the answers to a TPageQuestion }
    procedure Choose(Number: Int64; const Value: UnicodeString);
    procedure GiveFiles(Number: Int64; const Names, Kinds: TNameArray; const Files: TArray<RawByteString>);
    { to Asking }
    procedure Answer(IsYes: Boolean; const Text: UnicodeString);
    { nil: it has ended }
    property Process: TPageProcess read FProcess;
    property Id: LongInt read FId;
    property Client: TPageClient read FClient write FClient;
    property View: TPageView read FView;
  end;

  THostSocket = class(TWebSocketListener)
  public
    Process: TPageProcess;
    Number: Int64;
    Url: TGURL;
    Asker: TCookieAsker;
    Connection: TWebSocketConnection;
    destructor Destroy; override;
    function News(Kind: TSocketNews): TMessageWriter;
    procedure OnOpen(const SubProtocol, Extensions: RawByteString); override;
    procedure OnHeader(const Name, Value: RawByteString); override;
    procedure OnMessage(IsText: Boolean; const Data: RawByteString); override;
    procedure OnSent(Bytes: Int64); override;
    procedure OnClosing; override;
    procedure OnFail(const Message: RawByteString); override;
    procedure OnDrop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString); override;
  end;

  TPageProcess = class
  private
    FChild: TPlatformChild;
    FChannel: TPageChannel;
    FFetches: array of record
      Number: Int64;
      Request: TFetchRequest;
      Step: TFetchStep;
    end;
    FSockets: array of THostSocket;
    { it has given up its rights }
    FIsReady: Boolean;
    { It has nothing more to do, and is ended as soon as it has told what its pages have stored in their last moment.
      Since when it was asked for that, and how many answers are still to come }
    FIsEnding: Boolean;
    FFinishSince: Int64;
    FFinishes: LongInt;
    { since when a kPing waits for its answer. 0: none does }
    FPingSince: Int64;
    { the person has done something in one of its pages, and wants to put something in }
    FGestureAt, FPasteAt: Int64;
    FIsBad: Boolean;
    FLastId: LongInt;
    { There is more to do for it than there was time for, so nobody should wait }
    FHasMore: Boolean;
    procedure Send(Message: TMessageWriter);
    procedure Ping;
    { unless it gets something new to do }
    procedure Finish;
    { answers a question that the process waits for }
    procedure ReplyBytes(const Value: RawByteString);
    procedure ReplyText(const Value: UnicodeString);
    procedure Take(M: TMessageReader);
    procedure TakeFetch(M: TMessageReader);
    procedure TakeSocket(M: TMessageReader);
    procedure SendAnswer(Number: Int64; IsThere: Boolean; const Answer: TFetched);
    procedure FinishFetch(Index: SizeInt);
    { of a page in the address line. False: it does not become a page here, and Answer says so }
    procedure Decide(const Request: TFetchRequest; var IsThere: Boolean; var Answer: TFetched);
    procedure Step;
    { It is gone, or has to go. All of its pages hear that }
    procedure Die;
  public
    Lock: TSiteLock;
    Places: array of TPagePlace;
    { when one of its pages was seen last }
    SeenAt: Int64;
    constructor Create;
    destructor Destroy; override;
    { a new place in it }
    function NewPlace(Client: TPageClient; const View: TPageView; IsShown, IsOfScript: Boolean): TPagePlace;
    function Find(Id: LongInt): TPagePlace;
    { it has not answered for a while }
    { how long it may take to answer }
    function Patience: Int64;
    function IsHung: Boolean;
    { of the system, for a list or a test }
    function SystemId: PtrInt;
    { what it needs, in bytes, as it says itself }
    function Memory: Int64;
    procedure Forget(Level: LongInt);
    { It is not to be trusted any more, and is ended by the next StepPageProcesses. Its clients hear that }
    procedure Distrust;
    { Ends it at once. The places stay without a process, and their clients are not told }
    procedure EndNow;
  end;

var
  { What a page process is started with. Tests have others, which try to do what they must not }
  RoleOfPages: RawByteString = '--page';
  { all that there are }
  PageProcesses: array of TPageProcess;
  { a page has opened another one. Whoever takes it becomes its Client }
  OnNewPlace: procedure(Place: TPagePlace; IsInBackground: Boolean);
  { something to be told to somebody }
  OnPageNews: procedure(const Text: UnicodeString);
  { the clipboard of the system }
  OnReadText: function: UnicodeString;
  OnWriteText: procedure(const Text: UnicodeString);
  { A process has ended that was not to end, or could not be started. For tests, and for whoever looks for mistakes }
  OnProcessTrouble: procedure(const Why: RawByteString);

{ The process for pages of this site: one that is there, or a new one. '' for a page that is not known yet. nil if none
  can be started }
function ProcessForSite(const Site: RawByteString): TPageProcess;
{ Reads all that has come from the processes, and answers. To be called after waiting }
procedure StepPageProcesses;
{ for waiting: what each of them waits for }
function PollsOfPageProcesses: TArray<TPlatformPoll>;
{ Pages have done something that nobody has looked at yet, so there is no time to wait }
function HasMoreOfPages: Boolean;
{ Ends all of them. They have a moment to tell what pages have stored }
procedure StopPageProcesses;
{ How long nothing has to be done for them, in microseconds. -1: for ever }
function TimeToStepPages: Int64;
{ all pages forget what is in localStorage }
procedure ForgetPageStorage;

implementation

uses
  Math, SysUtils, blink.dom_window_storage, blink.dom_websocket, chrome.downloads,
  blink.session_history, chrome.system_fonts, net.http_util, net.cookie_monster, net.net_errors, network.url_loader;

const
  { Room for one picture: a screen of 5120 times 2880 pixels. GIOCONDA has less memory, and smaller screens }
  {$ifdef GIOCONDA}
  kPictureSize = 1920 * 1200 * 4;
  {$else}
  kPictureSize = 5120 * 2880 * 4;
  {$endif}
  { microseconds: after so long without an answer something is wrong }
  kHungAfter = 8 * 1000000;
  { The same for one that has only just been started. The system has to load the whole program first, and that takes long
    from a slow memory card, or if several are started at once. }
  kHungAtStart = 60 * 1000000;
  { so long a process has to end by itself }
  kEndAfter = 2 * 1000000;
  { how long something counts that the person has done }
  kGestureLasts = 5 * 1000000;
  { a process gets not more of this at once than the others }
  kMostMessages = 200;
  { a page that opens more than that is no page any more }
  kMostPlaces = 200;
  { So many processes stay whose pages can only be seen by going back. It is less if there is little memory }
  kMostResting = 3;
  { if so much waits for a process that does not read, it is not worth going on }
  kMostWaiting = Int64(2) * 1024 * 1024 * 1024;
  { characters that are shown at most, in a line and in a question }
  kLongestTitle = 2000;
  kLongestQuestion = 20000;
  { characters of a storage area: a bit more than blink.dom_window_storage allows }
  kMostStorage = 6 * 1024 * 1024;

{ --- TPagePlace --- }

destructor TPagePlace.Destroy;
begin
  LetGo;
  inherited;
end;

procedure TPagePlace.LetGo;
var
  I: SizeInt;
begin
  if FProcess = nil then Exit;
  { somebody waits for an answer that nobody will give any more }
  if Asking.IsOpen then Answer(False, '');
  Tell(TToPage.kCloseFrame);
  for I := High(FProcess.Places) downto 0 do
    if FProcess.Places[I] = Self then Delete(FProcess.Places, I, 1);
  if FProcess.Places = nil then FProcess.Finish;
  FProcess := nil;
end;

{ a message with nothing in it but which place it is for }
procedure TPagePlace.Tell(Kind: TToPage);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(Kind);
  M.Int(FId);
  FProcess.Send(M);
end;

procedure TPagePlace.Navigate(const Url: TGURL; IsOfPerson: Boolean);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  FProcess.Lock.Command(Url);
  { these bring no answer of a server by which the site would be known }
  if (FProcess.Lock.Site = '') and not Url.SchemeIsHTTPOrHTTPS then FProcess.Lock.Site := SiteForUrl(Url);
  M := NewMessage(TToPage.kNavigate);
  M.Int(FId);
  WriteUrl(M, Url);
  M.Flag(IsOfPerson);
  FProcess.Send(M);
  FProcess.Ping;
end;

procedure TPagePlace.TakeAnswer(const Request: TFetchRequest; const Answer: TFetched);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kTakeAnswer);
  M.Int(FId);
  WriteRequest(M, Request);
  WriteAnswer(M, Answer);
  { it is asked for once more if the person loads the page again }
  if not Request.Asker.IsPage then FProcess.Lock.Command(Request.Url);
  FProcess.Send(M);
end;

procedure TPagePlace.Restore(const Places: TSavedPlaces; Index, Error: LongInt);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  History := Places;
  HasHistory := True;
  M := NewMessage(TToPage.kRestore);
  M.Int(FId);
  WritePlaces(M, Places);
  M.Int(Index);
  M.Int(Error);
  FProcess.Send(M);
end;

procedure TPagePlace.SetView(const View: TPageView);
var
  M: TMessageWriter;
begin
  if (FProcess = nil) or CompareMem(@View, @FView, SizeOf(FView)) then Exit;
  FView := View;
  M := NewMessage(TToPage.kSetView);
  M.Int(FId);
  WriteView(M, View);
  FProcess.Send(M);
end;

procedure TPagePlace.SetShown(Value: Boolean);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  FProcess.SeenAt := PlatformMicros;
  M := NewMessage(TToPage.kSetShown);
  M.Int(FId);
  M.Flag(Value);
  FProcess.Send(M);
end;

procedure TPagePlace.SetFocus(Value: Boolean);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kSetFocus);
  M.Int(FId);
  M.Flag(Value);
  FProcess.Send(M);
end;

procedure TPagePlace.SendEvent(const Event: TWindowEvent);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  if Event.Kind in [kMouseDown, kMouseUp, kKeyDown] then FProcess.FGestureAt := PlatformMicros;
  if (Event.Kind = kKeyDown) and ((Event.Modifiers * [kWithControl, kWithMeta] <> []) and
    ((Event.Key = 'v') or (Event.Key = 'V')) or (Event.Key = 'Insert') and (kWithShift in Event.Modifiers)) then
    FProcess.FPasteAt := PlatformMicros;
  M := NewMessage(TToPage.kEvent);
  M.Int(FId);
  WriteEvent(M, Event);
  FProcess.Send(M);
  FProcess.Ping;
end;

procedure TPagePlace.ReleaseMouse;
begin
  Tell(TToPage.kReleaseMouse);
end;

procedure TPagePlace.Traverse(Delta: LongInt);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kTraverse);
  M.Int(FId);
  M.Int(Delta);
  FProcess.Send(M);
end;

procedure TPagePlace.Reload;
begin
  Tell(TToPage.kReload);
  if FProcess <> nil then FProcess.Ping;
end;

procedure TPagePlace.Stop;
begin
  Tell(TToPage.kStop);
end;

procedure TPagePlace.WantToLeave;
begin
  Tell(TToPage.kWantToLeave);
  if FProcess <> nil then FProcess.Ping;
end;

procedure TPagePlace.Park(Places: LongInt);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  FProcess.SeenAt := PlatformMicros;
  IsParked := True;
  { a new one comes when it is at rest }
  HasHistory := False;
  M := NewMessage(TToPage.kPark);
  M.Int(FId);
  M.Int(Places);
  FProcess.Send(M);
end;

procedure TPagePlace.ReturnTo(Index: LongInt);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  IsParked := False;
  M := NewMessage(TToPage.kReturn);
  M.Int(FId);
  M.Int(Index);
  FProcess.Send(M);
end;

procedure TPagePlace.SetAround(Before, After: LongInt);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kSetAround);
  M.Int(FId);
  M.Int(Before);
  M.Int(After);
  FProcess.Send(M);
end;

procedure TPagePlace.Command(const Word: UnicodeString);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  FProcess.FGestureAt := PlatformMicros;
  if Word = 'paste' then FProcess.FPasteAt := PlatformMicros;
  M := NewMessage(TToPage.kCommand);
  M.Int(FId);
  M.Text(Word);
  FProcess.Send(M);
end;

procedure TPagePlace.Find(const Text: UnicodeString; Way: TFindWay);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kFind);
  M.Int(FId);
  M.Text(Text);
  M.Int(Ord(Way));
  FProcess.Send(M);
end;

procedure TPagePlace.GiveUp(Error: LongInt);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kGiveUp);
  M.Int(FId);
  M.Int(Error);
  FProcess.Send(M);
end;

procedure TPagePlace.Choose(Number: Int64; const Value: UnicodeString);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kChosen);
  M.Int(Number);
  M.Text(Value);
  FProcess.Send(M);
end;

procedure TPagePlace.GiveFiles(Number: Int64; const Names, Kinds: TNameArray; const Files: TArray<RawByteString>);
var
  M: TMessageWriter;
  I: SizeInt;
begin
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kFiles);
  M.Int(Number);
  M.Int(Length(Files));
  for I := 0 to High(Files) do
  begin
    M.Text(Names[I]);
    M.Text(Kinds[I]);
    M.Bytes(Files[I]);
  end;
  FProcess.Send(M);
end;

procedure TPagePlace.Answer(IsYes: Boolean; const Text: UnicodeString);
var
  M: TMessageWriter;
begin
  if not Asking.IsOpen then Exit;
  Asking.IsOpen := False;
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kReply);
  M.Flag(IsYes);
  M.Text(Text);
  FProcess.Send(M);
end;

{ --- THostSocket: a WebSocket of a page --- }

destructor THostSocket.Destroy;
begin
  Connection.Free;
  inherited;
end;

{ These come while the network is stepped, and only write messages. }
function THostSocket.News(Kind: TSocketNews): TMessageWriter;
begin
  Result := NewMessage(TToPage.kSocketNews);
  Result.Int(Number);
  Result.Int(Ord(Kind));
end;

procedure THostSocket.OnOpen(const SubProtocol, Extensions: RawByteString);
var
  M: TMessageWriter;
begin
  M := News(kSocketIsOpen);
  M.Bytes(SubProtocol);
  M.Bytes(Extensions);
  Process.Send(M);
end;

procedure THostSocket.OnHeader(const Name, Value: RawByteString);
begin
  if SameText(Name, 'Set-Cookie') then TakeCookie(Url, Value, '', Asker);
end;

procedure THostSocket.OnMessage(IsText: Boolean; const Data: RawByteString);
var
  M: TMessageWriter;
begin
  M := News(kSocketMessage);
  M.Flag(IsText);
  M.Bytes(Data);
  Process.Send(M);
end;

procedure THostSocket.OnSent(Bytes: Int64);
var
  M: TMessageWriter;
begin
  M := News(kSocketSent);
  M.Int(Bytes);
  Process.Send(M);
end;

procedure THostSocket.OnClosing;
begin
  Process.Send(News(kSocketIsClosing));
end;

procedure THostSocket.OnFail(const Message: RawByteString);
var
  M: TMessageWriter;
begin
  M := News(kSocketFailed);
  M.Bytes(Message);
  Process.Send(M);
end;

procedure THostSocket.OnDrop(WasClean: Boolean; Code: LongInt; const Reason: RawByteString);
var
  M: TMessageWriter;
begin
  M := News(kSocketEnded);
  M.Flag(WasClean);
  M.Int(Code);
  M.Bytes(Reason);
  Process.Send(M);
end;

{ --- TPageProcess --- }

constructor TPageProcess.Create;
begin
  inherited Create;
  Lock := TSiteLock.Create;
  FChild.Channel := NoSocket;
  SeenAt := PlatformMicros;
  Insert(Self, PageProcesses, Length(PageProcesses));
  { if that fails, its places hear of it in Step }
  if not PlatformStartChild(RoleOfPages, kPictureSize, FChild) then
  begin
    if Assigned(OnProcessTrouble) then OnProcessTrouble('a page process could not be started');
    Exit;
  end;
  FChannel := TPageChannel.Create(FChild.Channel);
  { until it is ready it also has to answer }
  Ping;
end;

destructor TPageProcess.Destroy;
var
  I: SizeInt;
begin
  for I := High(PageProcesses) downto 0 do
    if PageProcesses[I] = Self then Delete(PageProcesses, I, 1);
  EndNow;
  Lock.Free;
  inherited;
end;

procedure TPageProcess.Distrust;
begin
  FIsBad := True;
end;

procedure TPageProcess.EndNow;
var
  I: SizeInt;
begin
  for I := 0 to High(FFetches) do FFetches[I].Step.Free;
  FFetches := nil;
  for I := 0 to High(FSockets) do FSockets[I].Free;
  FSockets := nil;
  for I := 0 to High(Places) do Places[I].FProcess := nil;
  Places := nil;
  FreeAndNil(FChannel);
  PlatformEndChild(FChild);
end;

function TPageProcess.NewPlace(Client: TPageClient; const View: TPageView; IsShown, IsOfScript: Boolean): TPagePlace;
var
  M: TMessageWriter;
begin
  Result := TPagePlace.Create;
  Result.FProcess := Self;
  Result.FClient := Client;
  Result.FView := View;
  Result.State.HistoryCount := 1;
  { Those of the browser are above zero, and those of pages below it. None comes twice, as something may still be on its
    way for one that was closed }
  Inc(FLastId);
  Result.FId := FLastId;
  Insert(Result, Places, Length(Places));
  FIsEnding := False;
  M := NewMessage(TToPage.kOpenFrame);
  M.Int(Result.FId);
  M.Flag(IsShown);
  M.Flag(IsOfScript);
  WriteView(M, View);
  Send(M);
end;

function TPageProcess.Find(Id: LongInt): TPagePlace;
var
  I: SizeInt;
begin
  for I := 0 to High(Places) do
    if Places[I].FId = Id then Exit(Places[I]);
  Result := nil;
end;

function TPageProcess.Patience: Int64;
begin
  if FIsReady then Result := kHungAfter else Result := kHungAtStart;
end;

function TPageProcess.IsHung: Boolean;
begin
  Result := (FPingSince <> 0) and (PlatformMicros - FPingSince > Patience);
end;

function TPageProcess.SystemId: PtrInt;
begin
  Result := FChild.Id;
end;

function TPageProcess.Memory: Int64;
var
  I: SizeInt;
begin
  Result := 0;
  { each place says it for the whole process }
  for I := 0 to High(Places) do Result := Max(Result, Places[I].State.Memory);
end;

procedure TPageProcess.Send(Message: TMessageWriter);
begin
  if FChannel <> nil then FChannel.Send(Message) else Message.Free;
end;

procedure TPageProcess.Finish;
begin
  FIsEnding := True;
  FFinishSince := PlatformMicros;
  Inc(FFinishes);
  Send(NewMessage(TToPage.kFinish));
end;

{ There is never more than one on its way. }
procedure TPageProcess.Ping;
begin
  if FPingSince <> 0 then Exit;
  FPingSince := PlatformMicros;
  Send(NewMessage(TToPage.kPing));
end;

procedure TPageProcess.Forget(Level: LongInt);
var
  M: TMessageWriter;
begin
  M := NewMessage(TToPage.kForget);
  M.Int(Level);
  Send(M);
end;

procedure TPageProcess.ReplyBytes(const Value: RawByteString);
var
  M: TMessageWriter;
begin
  M := NewMessage(TToPage.kReply);
  M.Bytes(Value);
  Send(M);
end;

procedure TPageProcess.ReplyText(const Value: UnicodeString);
var
  M: TMessageWriter;
begin
  M := NewMessage(TToPage.kReply);
  M.Text(Value);
  Send(M);
end;

{ --- what a page wants from the network --- }

procedure TPageProcess.SendAnswer(Number: Int64; IsThere: Boolean; const Answer: TFetched);
var
  M: TMessageWriter;
begin
  M := NewMessage(TToPage.kFetched);
  M.Int(Number);
  M.Flag(IsThere);
  WriteAnswer(M, Answer);
  Send(M);
end;

procedure TPageProcess.TakeFetch(M: TMessageReader);
var
  Number: Int64;
  Request: TFetchRequest;
  Refused: TFetched;
  Place: TPagePlace;
begin
  Number := M.Int;
  Request := ReadRequest(M);
  if M.IsBad then Exit;
  Place := nil;
  if Request.Destination = 'document' then Place := Find(Request.Frame);
  if not Lock.CheckRequest(Request) or (Request.Destination = 'document') and (Place = nil) then
  begin
    Refused := Default(TFetched);
    Refused.Url := Request.Url;
    Refused.Error := ERR_ACCESS_DENIED;
    SendAnswer(Number, False, Refused);
    { the page says why, but nothing else comes }
    Exit;
  end;
  SetLength(FFetches, Length(FFetches) + 1);
  FFetches[High(FFetches)].Number := Number;
  FFetches[High(FFetches)].Request := Request;
  { it goes on in Step }
  FFetches[High(FFetches)].Step := StartWholeFetch(Request);
  FHasMore := True;
end;

procedure SaveAnswer(const Answer: TFetched; const Name: UnicodeString);
var
  Path: UnicodeString;
begin
  Path := SaveDownload(Answer, Name);
  if not Assigned(OnPageNews) then Exit;
  if Path <> '' then OnPageNews('Saved as ' + Path)
  else OnPageNews('The file ' + SuggestedFileName(Answer, Name) + ' could not be saved.');
end;

{ An answer that leaves the page as it is. }
procedure MakeEmpty(var Answer: TFetched);
begin
  Answer.Status := 204;
  Answer.StatusText := 'No Content';
  Answer.Headers := nil;
  Answer.Body := '';
end;

{ Here it is decided in which process a page is shown. The process that has asked only gets it if it is of its site. So
  nobody finds out by asking what is on the pages of others. }
procedure TPageProcess.Decide(const Request: TFetchRequest; var IsThere: Boolean; var Answer: TFetched);
var
  Place: TPagePlace;
  Site: RawByteString;
begin
  Place := Find(Request.Frame);
  if Place = nil then
  begin
    { it was closed meanwhile }
    MakeEmpty(Answer);
    IsThere := True;
    Exit;
  end;
  if not Answer.Url.IsValid then Answer.Url := Request.Url;
  if IsThere and not (Answer.Status in [204, 205]) and (IsDownload(Answer.Header('Content-Disposition')) and
    Answer.Url.SchemeIsHTTPOrHTTPS or not CanShow(Answer.MimeType)) then
  begin
    SaveAnswer(Answer, Request.FileName);
    MakeEmpty(Answer);
  end;
  if IsThere and (Answer.Status in [204, 205]) then
  begin
    Place.FClient.NothingCame(Place);
    Exit;
  end;
  Site := SiteForUrl(Answer.Url);
  { the first page of a process decides to whom it belongs, unless there is one for that site already }
  if Lock.Site = '' then
    if ProcessForSite(Site) = nil then Lock.Site := Site;
  if Site = Lock.Site then Exit;
  Place.FClient.Moved(Place, Request, Answer);
  { this one goes on as if nothing had come }
  MakeEmpty(Answer);
  IsThere := True;
end;

procedure TPageProcess.FinishFetch(Index: SizeInt);
var
  Request: TFetchRequest;
  Answer: TFetched;
  Number: Int64;
  IsThere: Boolean;
begin
  Request := FFetches[Index].Request;
  Number := FFetches[Index].Number;
  Answer := FFetches[Index].Step.Answer;
  IsThere := FFetches[Index].Step.IsThere;
  FFetches[Index].Step.Free;
  Delete(FFetches, Index, 1);
  if IsThere then IsThere := Lock.CleanAnswer(Request, Answer);
  if Request.Destination = 'document' then Decide(Request, IsThere, Answer)
  else if Request.IsForFile and IsThere and (Answer.Status < 400) and (Answer.Status <> 204) then
  begin
    { a page may save what it may not read }
    SaveAnswer(Answer, Request.FileName);
    MakeEmpty(Answer);
  end;
  SendAnswer(Number, IsThere, Answer);
end;

procedure TPageProcess.TakeSocket(M: TMessageReader);
var
  Socket: THostSocket;
  Asker: TCookieAsker;
  Url: TGURL;
  Origin, Cookies: RawByteString;
  Protocols: TStringArray;
  Headers: TNameValues;
  Number: Int64;
  I: LongInt;
  IsFine: Boolean;
begin
  Number := M.Int;
  Url := ReadUrl(M);
  Origin := M.Bytes;
  Asker := ReadAsker(M);
  Protocols := nil;
  SetLength(Protocols, M.Number(1000));
  for I := 0 to High(Protocols) do Protocols[I] := M.Bytes;
  if M.IsBad then Exit;
  Socket := THostSocket.Create;
  Socket.Process := Self;
  Socket.Number := Number;
  Socket.Url := Url;
  Socket.Asker := Asker;
  Insert(Socket, FSockets, Length(FSockets));
  IsFine := Lock.CheckSocket(Url, Origin, Asker);
  { they go into a header }
  for I := 0 to High(Protocols) do IsFine := IsFine and IsToken(Protocols[I]);
  if not IsFine or not Assigned(OnOpenWebSocket) then
  begin
    Socket.OnFail('Error in connection establishment: net::ERR_ACCESS_DENIED');
    Exit;
  end;
  Headers := nil;
  SetLength(Headers, 1);
  Headers[0].Name := 'Origin';
  Headers[0].Value := Origin;
  Cookies := CookiesFor(Url, 'GET', Asker);
  if Cookies <> '' then
  begin
    SetLength(Headers, 2);
    Headers[1].Name := 'Cookie';
    Headers[1].Value := Cookies;
  end;
  Socket.Connection := OnOpenWebSocket(Url, Protocols, Headers, Asker, Socket);
end;

{ --- all that a process says --- }

procedure TPageProcess.Take(M: TMessageReader);
var
  Kind: TFromPage;
  Place: TPagePlace;
  Before: TPageState;
  Question: TPageQuestion;
  Picture: TSkPixmap;
  Asker: TCookieAsker;
  Answer: TFetched;
  Url: TGURL;
  Keys, Values: TNameArray;
  Name: RawByteString;
  Text: UnicodeString;
  Number, Offset, Total: Int64;
  I, Frame, Width, Height, Count: LongInt;
  Flag: Boolean;
  W: TMessageWriter;

  { of a storage area. For sessionStorage it has to be of a tab }
  function MayUse(const Key: UnicodeString): Boolean;
  begin
    Result := Lock.AllowsArea(Key) and ((Frame = 0) or (Place <> nil));
  end;

begin
  Kind := KindFromPage(M);
  if not FIsReady and (Kind <> TFromPage.kReady) then M.IsBad := True;
  if M.IsBad then
  begin
    FIsBad := True;
    Exit;
  end;
  { those that are not about a place }
  case Kind of
    TFromPage.kReady:
      begin
        Name := M.Bytes;
        FIsReady := Name = '';
        { from here on it has the usual time for its first answer }
        if FPingSince <> 0 then FPingSince := PlatformMicros;
        if not FIsReady then
        begin
          FIsBad := True;
          if Assigned(OnProcessTrouble) then OnProcessTrouble('a page process has kept its rights: ' + Name);
        end;
      end;
    TFromPage.kPong:
      FPingSince := 0;
    TFromPage.kFinished:
      Dec(FFinishes);
    TFromPage.kFetch:
      TakeFetch(M);
    TFromPage.kFetchCancel:
      begin
        Number := M.Int;
        for I := High(FFetches) downto 0 do
          if FFetches[I].Number = Number then
          begin
            FFetches[I].Step.Free;
            Delete(FFetches, I, 1);
          end;
      end;
    TFromPage.kGetCookies, TFromPage.kSetCookie:
      begin
        Url := ReadUrl(M);
        Asker := ReadAsker(M);
        Flag := not M.IsBad and Lock.CheckCookies(Url, Asker);
        if Kind = TFromPage.kSetCookie then
        begin
          Name := M.Bytes;
          if Flag then TakeCookieOfScript(Url, Name, Asker);
        end
        else if Flag then ReplyBytes(CookiesForScript(Url, Asker))
        else ReplyBytes('');
      end;
    TFromPage.kLoadArea, TFromPage.kSaveArea:
      begin
        Frame := M.Small;
        Text := M.Text;
        Place := nil;
        if Frame <> 0 then Place := Find(Frame);
        Keys := nil;
        Values := nil;
        if Kind = TFromPage.kLoadArea then
        begin
          if MayUse(Text) then
            if Place = nil then GetLocalArea(Text, Keys, Values) else Place.FClient.GetSession(Text, Keys, Values);
          W := NewMessage(TToPage.kReply);
          WriteArea(W, Keys, Values);
          Send(W);
        end
        else
        begin
          ReadArea(M, Keys, Values);
          Total := 0;
          for I := 0 to High(Keys) do Inc(Total, Length(Keys[I]) + Length(Values[I]));
          if not M.IsBad and MayUse(Text) and (Total <= kMostStorage) then
            if Place = nil then PutLocalArea(Text, Keys, Values) else Place.FClient.PutSession(Text, Keys, Values);
        end;
      end;
    TFromPage.kReadClipboard:
      begin
        { only if the person has just wanted that }
        if (FPasteAt <> 0) and (PlatformMicros - FPasteAt < kGestureLasts) and Assigned(OnReadText) then
          ReplyText(OnReadText())
        else
          ReplyText('');
      end;
    TFromPage.kWriteClipboard:
      begin
        Text := M.Text;
        if not M.IsBad and (FGestureAt <> 0) and (PlatformMicros - FGestureAt < kGestureLasts) and
          Assigned(OnWriteText) then OnWriteText(Text);
      end;
    TFromPage.kReadFont:
      begin
        Name := M.Bytes;
        Offset := M.Int;
        Count := M.Small;
        if not M.IsBad and (Offset >= 0) and IsSystemFontFile(Name) then ReplyBytes(ReadFontFile(Name, Offset, Count))
        else ReplyBytes('');
      end;
    TFromPage.kSocketOpen:
      TakeSocket(M);
    TFromPage.kSocketSend, TFromPage.kSocketClose, TFromPage.kSocketFree:
      begin
        Number := M.Int;
        for I := High(FSockets) downto 0 do
          if FSockets[I].Number = Number then
          begin
            if Kind = TFromPage.kSocketFree then
            begin
              FSockets[I].Free;
              Delete(FSockets, I, 1);
              Break;
            end;
            if FSockets[I].Connection = nil then Break;
            if Kind = TFromPage.kSocketSend then
            begin
              Flag := M.Flag;
              Name := M.Bytes;
              if not M.IsBad then FSockets[I].Connection.Send(Flag, Name);
            end
            else
            begin
              Count := M.Small;
              Name := M.Bytes;
              if not M.IsBad then FSockets[I].Connection.Close(Count, Name);
            end;
            Break;
          end;
      end;
    TFromPage.kNewFrame:
      begin
        Frame := M.Small;
        Flag := M.Flag;
        { they count downwards, and each only comes once }
        if (Frame >= 0) or (Find(Frame) <> nil) or (Length(Places) >= kMostPlaces) or not Assigned(OnNewPlace) then
          M.IsBad := True;
        if not M.IsBad then
        begin
          Place := TPagePlace.Create;
          Place.FProcess := Self;
          Place.FId := Frame;
          Place.State.HistoryCount := 1;
          Insert(Place, Places, Length(Places));
          OnNewPlace(Place, Flag);
        end;
      end;
  else
    { all others are about a place. It may have been closed here, while this was on its way }
    Place := Find(M.Small);
    if Place = nil then
    begin
      { somebody waits for this }
      if Kind = TFromPage.kAsk then
      begin
        W := NewMessage(TToPage.kReply);
        W.Flag(False);
        W.Text('');
        Send(W);
      end;
      if Kind = TFromPage.kPainted then Send(NewMessage(TToPage.kMayPaint));
      if M.IsBad then FIsBad := True;
      Exit;
    end;
    case Kind of
      TFromPage.kState:
        begin
          Before := Place.State;
          Place.State := ReadState(M);
          { the toolbar has to lay it out }
          SetLength(Place.State.Title, Min(Length(Place.State.Title), kLongestTitle));
          { The person trusts this line. No process may write the address of another site into it. }
          if not Lock.AllowsAddress(Place.State.Address) then M.IsBad := True;
          if M.IsBad then Place.State := Before else Place.FClient.StateChanged(Place, Before);
        end;
      TFromPage.kHistory:
        begin
          Place.History := ReadPlaces(M);
          Place.HasHistory := not M.IsBad and (Place.History <> nil);
          { somebody will be sent to these }
          for I := 0 to High(Place.History) do
            if not Lock.AllowsAddress(Place.History[I].Url) then M.IsBad := True;
        end;
      TFromPage.kPainted:
        begin
          Width := M.Number(100000);
          Height := M.Number(100000);
          if (Int64(Width) * Height * 4 > Int64(FChild.SharedSize)) then M.IsBad := True;
          if not M.IsBad and (Width > 0) and (Height > 0) then
          begin
            Picture := Default(TSkPixmap);
            Picture.Pixels := FChild.Shared;
            Picture.Width := Width;
            Picture.Height := Height;
            Picture.RowBytes := Width * 4;
            Picture.Format := kSkN32;
            Picture.IsOpaque := True;
            Place.FClient.Painted(Place, Picture);
          end;
          Send(NewMessage(TToPage.kMayPaint));
        end;
      TFromPage.kLook:
        begin
          Place.Cursor := TWindowCursor(M.Number(Ord(High(TWindowCursor))));
          Place.Link := Copy(M.Text, 1, kLongestTitle);
        end;
      TFromPage.kAskToChoose:
        begin
          Question := Default(TPageQuestion);
          Question.Number := M.Int;
          Question.Question := TQuestion(M.Number(Ord(High(TQuestion))));
          Question.Area := ReadRect(M);
          case Question.Question of
            kFromList: Question.Items := ReadItems(M);
            kFromMenu: Question.Menu := ReadMenu(M);
            kFromColors: Question.Color := M.Text;
            kFromMonth:
              begin
                Question.Year := M.Number(9999);
                Question.Month := M.Number(12);
                Question.Day := M.Number(31);
                if (Question.Year < 1) or (Question.Month < 1) then M.IsBad := True;
              end;
            kFromFiles: Question.IsForMany := M.Flag;
          end;
          if not M.IsBad then Place.FClient.WantsChoice(Place, Question);
        end;
      TFromPage.kAsk:
        begin
          Place.Asking.Kind := TAsking(M.Number(Ord(High(TAsking))));
          Place.Asking.IsPart := M.Flag;
          Place.Asking.Text := Copy(M.Text, 1, kLongestQuestion);
          Place.Asking.Fallback := Copy(M.Text, 1, kLongestQuestion);
          if not M.IsBad then
          begin
            Place.Asking.IsOpen := True;
            Place.FClient.Asks(Place);
          end;
        end;
      TFromPage.kMayLeave:
        Place.FClient.MayLeave(Place, M.Flag);
      TFromPage.kFrameClosed:
        begin
          { it is closed there already }
          for I := High(Places) downto 0 do
            if Places[I] = Place then Delete(Places, I, 1);
          Place.FProcess := nil;
          Place.FClient.Closed(Place);
          if Places = nil then Finish;
        end;
      TFromPage.kGoBeyond:
        Place.FClient.GoesBeyond(Place, M.Small);
      TFromPage.kFound:
        begin
          I := M.Small;
          Count := M.Small;
          Place.FClient.Found(Place, I, Count);
        end;
      TFromPage.kSaveFile:
        begin
          Answer := ReadAnswer(M);
          Text := M.Text;
          if not M.IsBad then SaveAnswer(Answer, Text);
        end;
    end;
  end;
  if M.IsBad then FIsBad := True;
end;

procedure TPageProcess.Die;
var
  Gone: array of TPagePlace;
  Place: TPagePlace;
begin
  Gone := Copy(Places);
  if Assigned(OnProcessTrouble) and not FIsEnding and (Gone <> nil) then
    if FIsBad then OnProcessTrouble('a page process has said something wrong')
    else if PlatformHasEnded(FChild) then
      OnProcessTrouble('a page process has ended with ' + IntToStr(FChild.ExitCode));
  EndNow;
  for Place in Gone do Place.FClient.Crashed(Place);
end;

procedure TPageProcess.Step;
var
  M: TMessageReader;
  I, Count: SizeInt;
begin
  if FChannel = nil then
  begin
    if Places <> nil then Die;
    Exit;
  end;
  FChannel.Flush;
  FHasMore := False;
  Count := 0;
  while not FIsBad and (Count < kMostMessages) do
  begin
    M := FChannel.Next;
    if M = nil then Break;
    Take(M);
    M.Free;
    Inc(Count);
    { somebody may have ended it because of that }
    if FChannel = nil then Exit;
  end;
  if Count = kMostMessages then FHasMore := True;
  I := 0;
  while (I < Length(FFetches)) and not FIsBad do
    if FFetches[I].Step.IsDone then
    begin
      FinishFetch(I);
      if FChannel = nil then Exit;
    end
    else
      Inc(I);
  if FIsBad or FChannel.HasEnded or (FChannel.Waiting > kMostWaiting) then Die;
end;

{ --- all of them --- }

function ProcessForSite(const Site: RawByteString): TPageProcess;
var
  Process: TPageProcess;
begin
  if Site <> '' then
    for Process in PageProcesses do
      if (Process.Lock.Site = Site) and (Process.FChannel <> nil) and not Process.FIsBad and not Process.IsHung then
        Exit(Process);
  Result := nil;
end;

{ Ends processes in which nothing is seen, if there are too many of them, or if they do not answer. Their pages are
  loaded again when somebody goes back to them. }
procedure EndRestingProcesses;
var
  Process, Oldest: TPageProcess;
  Place: TPagePlace;
  Count: LongInt;
  IsResting, IsKnown: Boolean;
begin
  Count := 0;
  Oldest := nil;
  for Process in PageProcesses do
  begin
    if (Process.FChannel = nil) or (Process.Places = nil) then Continue;
    IsResting := True;
    IsKnown := True;
    for Place in Process.Places do
    begin
      IsResting := IsResting and Place.IsParked;
      { with the history it can be made again }
      IsKnown := IsKnown and (Place.HasHistory or (Place.State.HistoryCount = 0));
    end;
    if not IsResting then Continue;
    if Process.IsHung then
    begin
      Process.EndNow;
      Exit;
    end;
    Inc(Count);
    if IsKnown and ((Oldest = nil) or (Process.SeenAt < Oldest.SeenAt)) then Oldest := Process;
  end;
  if (Count > kMostResting) or (Count > 1) and IsMemoryShort then
    if Oldest <> nil then Oldest.EndNow;
end;

procedure StepPageProcesses;
var
  Process: TPageProcess;
  All: array of TPageProcess;
  I: SizeInt;
  IsThere: Boolean;
begin
  All := Copy(PageProcesses);
  for Process in All do
  begin
    { one of them may have brought another one to its end }
    IsThere := False;
    for I := 0 to High(PageProcesses) do IsThere := IsThere or (PageProcesses[I] = Process);
    if not IsThere then Continue;
    Process.Step;
    if (Process.FChannel = nil) or Process.FIsEnding and (Process.Places = nil) and
      ((Process.FFinishes <= 0) or (PlatformMicros - Process.FFinishSince > kEndAfter)) then Process.Free;
  end;
  EndRestingProcesses;
end;

function PollsOfPageProcesses: TArray<TPlatformPoll>;
var
  Process: TPageProcess;
begin
  Result := nil;
  for Process in PageProcesses do
    if Process.FChannel <> nil then Insert(Process.FChannel.ForPoll, Result, Length(Result));
end;

function HasMoreOfPages: Boolean;
var
  Process: TPageProcess;
begin
  for Process in PageProcesses do
    if Process.FHasMore then Exit(True);
  Result := False;
end;

function TimeToStepPages: Int64;

  procedure WaitUntil(Time: Int64);
  var
    Left: Int64;
  begin
    Left := Max(0, Time - PlatformMicros);
    if (Result < 0) or (Left < Result) then Result := Left;
  end;

var
  Process: TPageProcess;
begin
  if HasMoreOfPages then Exit(0);
  Result := -1;
  for Process in PageProcesses do
    if Process.FIsEnding and (Process.Places = nil) then WaitUntil(Process.FFinishSince + kEndAfter)
    { afterwards it is known already that it hangs }
    else if (Process.FPingSince <> 0) and not Process.IsHung then WaitUntil(Process.FPingSince + Process.Patience);
end;

procedure ForgetPageStorage;
var
  Process: TPageProcess;
begin
  for Process in PageProcesses do Process.Send(NewMessage(TToPage.kForgetStorage));
end;

procedure StopPageProcesses;
var
  Process: TPageProcess;
  Until_: Int64;
  Polls: TArray<TPlatformPoll>;
begin
  for Process in PageProcesses do
  begin
    while Process.Places <> nil do
    begin
      Process.Places[0].Tell(TToPage.kCloseFrame);
      Process.Places[0].FProcess := nil;
      Delete(Process.Places, 0, 1);
    end;
    Process.Finish;
  end;
  Until_ := PlatformMicros + kEndAfter;
  while (PageProcesses <> nil) and (PlatformMicros < Until_) do
  begin
    Polls := PollsOfPageProcesses;
    PlatformPoll(Polls, 100000);
    StepPageProcesses;
  end;
  while PageProcesses <> nil do PageProcesses[High(PageProcesses)].Free;
end;

end.
