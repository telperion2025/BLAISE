{ content.page_host - the page processes as the browser sees them. In place of Chromium 150's
  content/browser/renderer_host/render_process_host_impl.*, render_frame_host_impl.* and
  content/browser/loader/navigation_url_loader_impl.*. Copyright 2012-2025 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  There is one process for each site. All that one asks for comes in here, is looked at with the TSiteLock of the
  process, and is done or refused. What concerns a page as a whole goes on to the tab that it is in, see
  content.web_contents.

  A page can have frames of other sites, which are in the processes of those. Then the place of the page in its tab, a
  TPagePlace, has a tree of all frames in it, and each frame whose element is in another process than its page has a
  place of its own, too: a part. The tab hears nothing of parts. What they paint is put into the picture of the page,
  and what the person does over them is sent on to them.

  The browser never waits for a page process. If one does not answer, only its own pages stand still. If one says
  something that Blink would never say, it is ended at once, as somebody else may have taken hold of it. }
unit content.page_host;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, skia.matrix, skia.pixmap, ui.platform_window, blaise.platform, blaise.processes,
  blink.cookie_jar, blink.fetcher,
  blink.local_frame, blink.text_finder, blink.v8_binding, chrome.popup, chrome.popup_contents,
  content.child_process_security_policy, content.frame_tree, content.page_channel, content.page_compositor,
  content.page_messages, blink.message_port, net.websocket_channel, url.gurl;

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

  { an event, so that it can be sent on if it was over a part }
  TSentEvent = record
    Number: Int64;
    Event: TWindowEvent;
  end;

  { A page in a process, or several of the same site one after the other. Or a part: a frame within a page that is in
    another process }
  TPagePlace = class
  private
    FProcess: TPageProcess;
    FId: Int64;
    FClient: TPageClient;
    FView: TPageView;
    FIsShown, FHasFocus: Boolean;
    FCursor: TWindowCursor;
    FLink: UnicodeString;
    { of a part: the place of the page that it is in, and the frame. Else nil }
    FHost: TPagePlace;
    FNode: TFrameNode;
    { which part of a part can be seen }
    FSeen: TRect;
    { Of a page: all frames in it, and the processes that have been told of them }
    FTree: TFrameTree;
    FMembers: TArray<TPageProcess>;
    { how many places the history of the tab has before and after those of this page }
    FAround: LongInt;
    { the frame that has the keyboard. 0: the page itself }
    FFocused: Int64;
    { which places have asked last for something to be chosen, and for an answer to alert and the like }
    FChooser, FAsker: TPagePlace;
    { what it has drawn, if there is more than one process in the page }
    FPicture: TPartPicture;
    { the part within it that the mouse is over, and the last events that it has got itself }
    FOver: TPagePlace;
    FEvents: array[0..127] of TSentEvent;
    FLastEvent: Int64;
    procedure Tell(Kind: TToPage);
    { the same with the number of a frame that is not its own }
    procedure TellOf(Kind: TToPage; Frame: Int64);
    function GetCursor: TWindowCursor;
    function GetLink: UnicodeString;
    { the page itself, for a part as well }
    function Page_: TPagePlace;
    { --- of a part --- }
    { it goes, and its process closes the frame if IsClosed }
    procedure Unlink(IsClosed: Boolean);
    { the place of the page around it, in which its hole is }
    function Around: TPagePlace;
    procedure SetSeen(const Area: TRectF);
    { from its own room to that of the page }
    function AreaInPage(const Area: TRect): TRect;
    { --- of a page --- }
    { a frame is taken out of the tree }
    procedure NodeGoes(Node: TFrameNode);
    { the place in which a frame is }
    function PlaceOf(Node: TFrameNode): TPagePlace;
    { the process around a frame, or nil }
    function ProcessAround(Node: TFrameNode): TPageProcess;
    { the same page in this process from now on }
    procedure GiveFrame(Node: TFrameNode; Process: TPageProcess);
    { what has changed in the tree goes to all who have a part in it }
    procedure Share;
    procedure ShareNow;
    function HasParts: Boolean;
    function PartView(Node: TFrameNode): TPageView;
    procedure FitParts;
    procedure PaintAll;
    function PictureOf(Id: Int64): TPartPicture;
    procedure LoseParts;
    { --- of both --- }
    procedure PassOn(const Event: TWindowEvent);
    procedure MouseIsIn(Number, Frame: Int64);
    procedure MouseLeaves;
    procedure TakePicture(M: TMessageReader; X, Y, Width, Height: LongInt);
  public
    { as the process says. The address in it has been looked at }
    State: TPageState;
    { the last one of kHistory }
    History: TSavedPlaces;
    HasHistory: Boolean;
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
    property Id: Int64 read FId;
    { of what the mouse is over }
    property Cursor: TWindowCursor read GetCursor;
    property Link: UnicodeString read GetLink;
    { a script has opened it, and not the browser }
    function IsOfPage: Boolean;
    { all frames of the page. nil for a part }
    property Tree: TFrameTree read FTree;
    { the page itself, if this is a part }
    property Host: TPagePlace read FHost;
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
    { Its own number, which is in the upper half of those of its frames and ports. And how many kLeaveFrame it has got }
    FSerial: Int64;
    FLeaves: Int64;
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
    { a frame that it knows, and the page that this is in. nil if it has nothing to do with it }
    function FindNode(Frame: Int64; out Page: TPagePlace): TFrameNode;
    { a page for a frame has come. False: it does not become one here }
    procedure DecideFrame(const Request: TFetchRequest; var IsThere: Boolean; var Answer: TFetched);
    { it shall not show that frame any more }
    procedure SendLeave(Node: TFrameNode);
    { what it says about frames, windows and ports. False if it is something else }
    function TakeOfFrames(Kind: TFromPage; M: TMessageReader): Boolean;
    procedure TakePost(M: TMessageReader);
    function AllowsFrame(const Origin: RawByteString): Boolean;
    function ReadPorts(M: TMessageReader): TPortNumbers;
  public
    Lock: TSiteLock;
    Places: array of TPagePlace;
    { when one of its pages was seen last }
    SeenAt: Int64;
    constructor Create;
    destructor Destroy; override;
    { a new place in it }
    function NewPlace(Client: TPageClient; const View: TPageView; IsShown, IsOfScript: Boolean): TPagePlace;
    function Find(Id: Int64): TPagePlace;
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
    property Serial: Int64 read FSerial;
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
  Math, SysUtils, base.strings.string_view, blink.dom_window_storage, blink.dom_websocket, chrome.downloads,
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
  { The same for one that has only just been started. The system has to load the whole program first, and that takes
    long from a slow memory card, or if several are started at once. }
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
  { ports of one process that lead to others }
  kMostPorts = 20000;

var
  { of the places that the browser makes }
  LastPlaceId: Int64;
  LastSerial: Int64;
  { the two ends of each port that leads from one process to another }
  PortRoutes: array of record
    Number: Int64;
    A, B: TPageProcess;
  end;

{ --- TPagePlace --- }

destructor TPagePlace.Destroy;
begin
  LetGo;
  FTree.Free;
  FPicture.Free;
  inherited;
end;

{ The tree of a page, which has only the page itself at first. }
procedure PlantTree(Place: TPagePlace);
begin
  Place.FTree := TFrameTree.Create(Place.FId, Place.NodeGoes);
  Place.FTree.Root.Owner := Place.FProcess;
  Place.FMembers := [Place.FProcess];
  Place.FHasFocus := False;
end;

function TPagePlace.IsOfPage: Boolean;
begin
  Result := FId shr 32 <> 0;
end;

procedure TPagePlace.LetGo;
var
  I: SizeInt;
begin
  if FProcess = nil then Exit;
  { somebody waits for an answer that nobody will give any more }
  if Asking.IsOpen then Answer(False, '');
  LoseParts;
  Tell(TToPage.kCloseFrame);
  for I := High(FProcess.Places) downto 0 do
    if FProcess.Places[I] = Self then Delete(FProcess.Places, I, 1);
  if FProcess.Places = nil then FProcess.Finish;
  FProcess := nil;
end;

{ a message with nothing in it but which place it is for }
procedure TPagePlace.Tell(Kind: TToPage);
begin
  if FProcess = nil then Exit;
  TellOf(Kind, FId);
end;

procedure TPagePlace.TellOf(Kind: TToPage; Frame: Int64);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  M := NewMessage(Kind);
  M.Int(Frame);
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
  if FHost = nil then FitParts;
end;

procedure TPagePlace.SetShown(Value: Boolean);
var
  M: TMessageWriter;

  procedure Parts(Node: TFrameNode);
  var
    Child: TFrameNode;
  begin
    for Child in Node.Children do
    begin
      if Child.Place <> nil then TPagePlace(Child.Place).SetShown(Value);
      Parts(Child);
    end;
  end;

begin
  FIsShown := Value;
  if FTree <> nil then Parts(FTree.Root);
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

  procedure Parts(Node: TFrameNode);
  var
    Child: TFrameNode;
  begin
    for Child in Node.Children do
    begin
      if Child.Place <> nil then TPagePlace(Child.Place).SetFocus(Value);
      Parts(Child);
    end;
  end;

begin
  FHasFocus := Value;
  if FTree <> nil then Parts(FTree.Root);
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kSetFocus);
  M.Int(FId);
  M.Flag(Value);
  FProcess.Send(M);
end;

{ A key goes to the frame that has the keyboard. All that the mouse does goes to the page first, as only that one knows
  what lies above what. If it was over a part, MouseIsIn is called. }
procedure TPagePlace.SendEvent(const Event: TWindowEvent);
var
  Node: TFrameNode;
begin
  if (Event.Kind in [kKeyDown, kKeyUp]) and (FFocused <> 0) and (FTree <> nil) then
  begin
    Node := FTree.Find(FFocused);
    if Node <> nil then
    begin
      PlaceOf(Node).PassOn(Event);
      Exit;
    end;
  end;
  if Event.Kind = kMouseLeave then MouseLeaves;
  PassOn(Event);
end;

procedure TPagePlace.PassOn(const Event: TWindowEvent);
var
  M: TMessageWriter;
begin
  if FProcess = nil then Exit;
  if Event.Kind in [kMouseDown, kMouseUp, kKeyDown] then FProcess.FGestureAt := PlatformMicros;
  if (Event.Kind = kKeyDown) and ((Event.Modifiers * [kWithControl, kWithMeta] <> []) and
    ((Event.Key = 'v') or (Event.Key = 'V')) or (Event.Key = 'Insert') and (kWithShift in Event.Modifiers)) then
    FProcess.FPasteAt := PlatformMicros;
  Inc(FLastEvent);
  FEvents[FLastEvent mod Length(FEvents)].Number := FLastEvent;
  FEvents[FLastEvent mod Length(FEvents)].Event := Event;
  M := NewMessage(TToPage.kEvent);
  M.Int(FId);
  M.Int(FLastEvent);
  WriteEvent(M, Event);
  FProcess.Send(M);
  FProcess.Ping;
end;

{ The process has found the event with this number over a frame of another process. It does not get to say where the
  event was: that is calculated here, from the picture that the person sees. }
procedure TPagePlace.MouseIsIn(Number, Frame: Int64);
var
  Node: TFrameNode;
  Part: TPagePlace;
  Event: TWindowEvent;
  X, Y, Zoom: Double;
begin
  Node := nil;
  Part := nil;
  if Frame <> 0 then Node := Page_.FTree.Find(Frame);
  if Node <> nil then Part := TPagePlace(Node.Place);
  if (Part = nil) or (Part = Self) or (Part.Around <> Self) then Part := nil;
  if FOver <> Part then MouseLeaves;
  FOver := Part;
  if (Part = nil) or (Number <= 0) or (FPicture = nil) or
    (FEvents[Number mod Length(FEvents)].Number <> Number) then Exit;
  Event := FEvents[Number mod Length(FEvents)].Event;
  { it is not sent on twice }
  FEvents[Number mod Length(FEvents)].Number := 0;
  Zoom := Max(0.01, FView.Zoom);
  X := Event.X / Zoom;
  Y := Event.Y / Zoom;
  if not FPicture.ToFrame(Frame, X, Y) then Exit;
  Event.X := Round(EnsureRange(X * Zoom, -1E6, 1E6));
  Event.Y := Round(EnsureRange(Y * Zoom, -1E6, 1E6));
  { What is typed next belongs to it. The process says so too, but that could come later than the next key }
  if Event.Kind = kMouseDown then Page_.FFocused := Frame;
  Part.PassOn(Event);
end;

{ the part that the mouse was over hears that it is not any more, and the one in that }
procedure TPagePlace.MouseLeaves;
var
  Part: TPagePlace;
  Event: TWindowEvent;
begin
  Part := FOver;
  FOver := nil;
  if Part = nil then Exit;
  Part.MouseLeaves;
  Event := Default(TWindowEvent);
  Event.Kind := kMouseLeave;
  Part.PassOn(Event);
end;

procedure TPagePlace.ReleaseMouse;
begin
  Tell(TToPage.kReleaseMouse);
  if FOver <> nil then FOver.ReleaseMouse;
end;

function TPagePlace.GetCursor: TWindowCursor;
begin
  if FOver <> nil then Result := FOver.GetCursor else Result := FCursor;
end;

function TPagePlace.GetLink: UnicodeString;
begin
  if FOver <> nil then Result := FOver.GetLink else Result := FLink;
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

  procedure Parts(Node: TFrameNode);
  var
    Child: TFrameNode;
  begin
    for Child in Node.Children do
    begin
      if Child.Place <> nil then TPagePlace(Child.Place).Tell(TToPage.kStop);
      Parts(Child);
    end;
  end;

begin
  Tell(TToPage.kStop);
  Parts(FTree.Root);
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
  if FAround <> Before + After then FTree.IsChanged := True;
  FAround := Before + After;
  Share;
  M := NewMessage(TToPage.kSetAround);
  M.Int(FId);
  M.Int(Before);
  M.Int(After);
  FProcess.Send(M);
end;

procedure TPagePlace.Command(const Word: UnicodeString);
var
  M: TMessageWriter;
  Node: TFrameNode;
  Place: TPagePlace;
begin
  { it is for whom the menu was, or else for the frame with the keyboard }
  Place := FChooser;
  FChooser := nil;
  if (Place = nil) and (FFocused <> 0) and (FTree <> nil) then
  begin
    Node := FTree.Find(FFocused);
    if Node <> nil then Place := PlaceOf(Node);
  end;
  if (Place <> nil) and (Place <> Self) then
  begin
    Place.Command(Word);
    Exit;
  end;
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
  if (FChooser <> nil) and (FChooser <> Self) then
  begin
    FChooser.Choose(Number, Value);
    Exit;
  end;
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
  if (FChooser <> nil) and (FChooser <> Self) then
  begin
    FChooser.GiveFiles(Number, Names, Kinds, Files);
    Exit;
  end;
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
  Part: TPagePlace;
begin
  if not Asking.IsOpen then Exit;
  Asking.IsOpen := False;
  Part := FAsker;
  FAsker := nil;
  if (Part <> nil) and (Part <> Self) then
  begin
    Part.Answer(IsYes, Text);
    Exit;
  end;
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
var
  M: TMessageWriter;
begin
  inherited Create;
  Lock := TSiteLock.Create;
  FChild.Channel := NoSocket;
  SeenAt := PlatformMicros;
  Insert(Self, PageProcesses, Length(PageProcesses));
  Inc(LastSerial);
  FSerial := LastSerial;
  { if that fails, its places hear of it in Step }
  if not PlatformStartChild(RoleOfPages, kPictureSize, FChild) then
  begin
    if Assigned(OnProcessTrouble) then OnProcessTrouble('a page process could not be started');
    Exit;
  end;
  FChannel := TPageChannel.Create(FChild.Channel);
  M := NewMessage(TToPage.kHello);
  M.Int(FSerial);
  Send(M);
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

{ One end of a port is closed: the other one hears it. }
procedure ClosePort(Index: SizeInt; From: TPageProcess);
var
  Other: TPageProcess;
  M: TMessageWriter;
begin
  Other := PortRoutes[Index].A;
  if Other = From then Other := PortRoutes[Index].B;
  M := NewMessage(TToPage.kPortClosed);
  M.Int(PortRoutes[Index].Number);
  Delete(PortRoutes, Index, 1);
  Other.Send(M);
end;

procedure TPageProcess.EndNow;
var
  I: SizeInt;
  Place, Page: TPagePlace;
  Node: TFrameNode;
begin
  for I := 0 to High(FFetches) do FFetches[I].Step.Free;
  FFetches := nil;
  for I := 0 to High(FSockets) do FSockets[I].Free;
  FSockets := nil;
  FreeAndNil(FChannel);
  for I := High(PortRoutes) downto 0 do
    if (PortRoutes[I].A = Self) or (PortRoutes[I].B = Self) then ClosePort(I, Self);
  while Places <> nil do
  begin
    Place := Places[High(Places)];
    if Place.FHost <> nil then
    begin
      { a page goes on without its part }
      Page := Place.FHost;
      Node := Place.FNode;
      Place.Unlink(False);
      Node.DropChildren;
      Node.Owner := nil;
      Node.Origin := 'null';
      Node.Address := '';
      Page.FTree.IsChanged := True;
      Page.Share;
      if Page.ProcessAround(Node) <> nil then Page.PlaceOf(Node.Parent).TellOf(TToPage.kPartLoaded, Node.Id);
      Page.PaintAll;
      Continue;
    end;
    SetLength(Places, Length(Places) - 1);
    Place.LoseParts;
    Place.FProcess := nil;
    Place.FTree.Root.Owner := nil;
    Place.FMembers := nil;
  end;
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
  { None comes twice, as something may still be on its way for one that was closed }
  Inc(LastPlaceId);
  Result.FId := LastPlaceId;
  Result.FIsShown := IsShown;
  PlantTree(Result);
  Insert(Result, Places, Length(Places));
  FIsEnding := False;
  M := NewMessage(TToPage.kOpenFrame);
  M.Int(Result.FId);
  M.Flag(IsShown);
  M.Flag(IsOfScript);
  WriteView(M, View);
  Send(M);
end;

function TPageProcess.Find(Id: Int64): TPagePlace;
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

{ An answer that leaves the page as it is. }
{ Url is what was asked for. Where that has led to can be a secret of the other site }
procedure MakeEmpty(var Answer: TFetched; const Url: TGURL);
begin
  Answer.Url := Url;
  Answer.Status := 204;
  Answer.StatusText := 'No Content';
  Answer.Headers := nil;
  Answer.Body := '';
end;

procedure TPageProcess.TakeFetch(M: TMessageReader);
var
  Number: Int64;
  Request: TFetchRequest;
  Refused: TFetched;
  Place: TPagePlace;
  Node: TFrameNode;
  IsOfFrame: Boolean;
  W: TMessageWriter;
begin
  Number := M.Int;
  Request := ReadRequest(M);
  if M.IsBad then Exit;
  Node := nil;
  IsOfFrame := (Request.Destination = 'document') or (Request.Destination = 'iframe');
  if IsOfFrame then
  begin
    Node := FindNode(Request.Frame, Place);
    { The page itself, or one within it. And a page can only send those elsewhere that are in it, and the page itself }
    if (Node <> nil) and (((Node.Parent = nil) <> (Request.Destination = 'document')) or (Node.Parent <> nil) and
      not Node.IsUnder(Self, FSerial)) then Node := nil;
  end;
  if (Node <> nil) and (Node.Parent <> nil) then Request.Sandbox := Request.Sandbox or Node.Sandbox;
  if not Lock.CheckRequest(Request) or IsOfFrame and (Node = nil) then
  begin
    Refused := Default(TFetched);
    Refused.Url := Request.Url;
    Refused.Error := ERR_ACCESS_DENIED;
    SendAnswer(Number, False, Refused);
    { the page says why, but nothing else comes }
    Exit;
  end;
  { Only what is behind # is another one. Whoever asks does not know what is in the frame, so this is found out here }
  if (Request.Destination = 'iframe') and (Node.Owner <> nil) and (Node.Owner <> Self) and
    (Request.Method = 'GET') and Request.Url.HasRef and (Request.Kind <> Ord(TNavigationKind.kReload)) and
    (Node.Address <> '') and (WithoutRef(Node.Address) = WithoutRef(UTF8Decode(Request.Url.Spec))) then
  begin
    W := NewMessage(TToPage.kGoToHash);
    W.Int(Node.Id);
    WriteUrl(W, Request.Url);
    TPageProcess(Node.Owner).Send(W);
    Refused := Default(TFetched);
    Refused.Url := Request.Url;
    MakeEmpty(Refused, Request.Url);
    SendAnswer(Number, True, Refused);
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

{ Here it is decided in which process a page is shown. The process that has asked only gets it if it is of its site. So
  nobody finds out by asking what is on the pages of others. }
procedure TPageProcess.Decide(const Request: TFetchRequest; var IsThere: Boolean; var Answer: TFetched);
var
  Place: TPagePlace;
  Site: RawByteString;
  IsOwn: Boolean;
begin
  Place := Find(Request.Frame);
  { a part sends the page around it elsewhere }
  IsOwn := Place <> nil;
  if Place = nil then FindNode(Request.Frame, Place);
  if Place = nil then
  begin
    { it was closed meanwhile }
    MakeEmpty(Answer, Request.Url);
    IsThere := True;
    Exit;
  end;
  if not Answer.Url.IsValid then Answer.Url := Request.Url;
  if IsThere and not (Answer.Status in [204, 205]) and (IsDownload(Answer.Header('Content-Disposition')) and
    Answer.Url.SchemeIsHTTPOrHTTPS or not CanShow(Answer.MimeType)) then
  begin
    SaveAnswer(Answer, Request.FileName);
    MakeEmpty(Answer, Request.Url);
  end;
  if IsThere and (Answer.Status in [204, 205]) then
  begin
    if IsOwn then Place.FClient.NothingCame(Place);
    Exit;
  end;
  Site := SiteForUrl(Answer.Url);
  { the first page of a process decides to whom it belongs, unless there is one for that site already }
  if Lock.Site = '' then
    if ProcessForSite(Site) = nil then Lock.Site := Site;
  if IsOwn and (Site = Lock.Site) then Exit;
  Place.FClient.Moved(Place, Request, Answer);
  { this one goes on as if nothing had come }
  MakeEmpty(Answer, Request.Url);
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
  else if Request.Destination = 'iframe' then DecideFrame(Request, IsThere, Answer)
  else if Request.IsForFile and IsThere and (Answer.Status < 400) and (Answer.Status <> 204) then
  begin
    { a page may save what it may not read }
    SaveAnswer(Answer, Request.FileName);
    MakeEmpty(Answer, Request.Url);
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
  Place, Page: TPagePlace;
  Before: TPageState;
  Question: TPageQuestion;
  Picture: TSkPixmap;
  Asker: TCookieAsker;
  Answer: TFetched;
  Url: TGURL;
  Keys, Values: TNameArray;
  Name: RawByteString;
  Text: UnicodeString;
  Number, Offset, Total, Frame: Int64;
  I, X, Y, Width, Height, Count: LongInt;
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
        Frame := M.Int;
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
        Frame := M.Int;
        Flag := M.Flag;
        { its own number is in it, and each only comes once }
        if (Frame shr 32 <> FSerial) or (Find(Frame) <> nil) or (Length(Places) >= kMostPlaces) or
          not Assigned(OnNewPlace) then
          M.IsBad := True;
        if not M.IsBad then
        begin
          Place := TPagePlace.Create;
          Place.FProcess := Self;
          Place.FId := Frame;
          Place.State.HistoryCount := 1;
          PlantTree(Place);
          Insert(Place, Places, Length(Places));
          OnNewPlace(Place, Flag);
        end;
      end;
  else
    if TakeOfFrames(Kind, M) then
    begin
      if M.IsBad then FIsBad := True;
      Exit;
    end;
    { all others are about a place. It may have been closed here, while this was on its way }
    Place := Find(M.Int);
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
    { these are for the page as a whole }
    if (Place.FHost <> nil) and (Kind in [TFromPage.kHistory, TFromPage.kFrameClosed, TFromPage.kGoBeyond,
      TFromPage.kFound, TFromPage.kMayLeave]) then
    begin
      FIsBad := True;
      Exit;
    end;
    Page := Place.Page_;
    case Kind of
      TFromPage.kState:
        begin
          Before := Place.State;
          Place.State := ReadState(M);
          { the toolbar has to lay it out }
          SetLength(Place.State.Title, Min(Length(Place.State.Title), kLongestTitle));
          { The person trusts this line. No process may write the address of another site into it. }
          if not Lock.AllowsAddress(Place.State.Address) then M.IsBad := True;
          if M.IsBad then Place.State := Before
          else if Place.FHost = nil then
          begin
            if Place.State.HistoryCount <> Before.HistoryCount then Place.FTree.IsChanged := True;
            Place.Share;
            Place.FClient.StateChanged(Place, Before);
          end;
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
          X := M.Number(1000000);
          Y := M.Number(1000000);
          Width := M.Number(100000);
          Height := M.Number(100000);
          if (Int64(Width) * Height * 4 > Int64(FChild.SharedSize)) then M.IsBad := True;
          if M.IsBad then
            { nothing of it is looked at }
          else if (Place.FHost <> nil) or Place.HasParts then Place.TakePicture(M, X, Y, Width, Height)
          else if (Width > 0) and (Height > 0) then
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
          Place.FCursor := TWindowCursor(M.Number(Ord(High(TWindowCursor))));
          Place.FLink := Copy(M.Text, 1, kLongestTitle);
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
          if not M.IsBad then
          begin
            Page.FChooser := Place;
            if Place <> Page then Question.Area := Place.AreaInPage(Question.Area);
            Place.FClient.WantsChoice(Page, Question);
          end;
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
            if Place <> Page then
              { one after the other }
              if Page.Asking.IsOpen then Place.Answer(False, '')
              else
              begin
                Page.Asking := Place.Asking;
                Page.Asking.IsPart := True;
                Page.FAsker := Place;
              end;
            if Place.Asking.IsOpen then Place.FClient.Asks(Page);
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
  Gone := nil;
  { what was within another page has nobody here who wants to hear of it }
  for Place in Places do
    if Place.FHost = nil then Insert(Place, Gone, Length(Gone));
  if Assigned(OnProcessTrouble) and not FIsEnding and (Places <> nil) then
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

{ --- frames of other processes --- }

function TPagePlace.Page_: TPagePlace;
begin
  if FHost <> nil then Result := FHost else Result := Self;
end;

function TPagePlace.PlaceOf(Node: TFrameNode): TPagePlace;
begin
  while (Node.Place = nil) and (Node.Parent <> nil) do Node := Node.Parent;
  if Node.Place <> nil then Result := TPagePlace(Node.Place) else Result := Self;
end;

function TPagePlace.Around: TPagePlace;
begin
  Result := FHost.PlaceOf(FNode.Parent);
end;

function TPagePlace.ProcessAround(Node: TFrameNode): TPageProcess;
begin
  if Node.Parent = nil then Result := nil else Result := TPageProcess(Node.Parent.Owner);
end;

{ are there frames of others, or such whose process has ended? }
function TPagePlace.HasParts: Boolean;

  function Look(Node: TFrameNode): Boolean;
  var
    Child: TFrameNode;
  begin
    Result := Node.Owner <> FProcess;
    for Child in Node.Children do Result := Result or Look(Child);
  end;

begin
  Result := Look(FTree.Root);
end;

{ It is freed by this. }
procedure TPagePlace.Unlink(IsClosed: Boolean);
var
  Process: TPageProcess;
  I: SizeInt;
begin
  { its process may wait for an answer }
  if Asking.IsOpen then Answer(False, '');
  if FHost.FAsker = Self then
  begin
    FHost.FAsker := nil;
    FHost.Asking.IsOpen := False;
  end;
  if FHost.FChooser = Self then FHost.FChooser := nil;
  if Around.FOver = Self then Around.FOver := nil;
  if IsClosed then Tell(TToPage.kClosePart);
  Process := FProcess;
  FProcess := nil;
  FNode.Place := nil;
  for I := High(Process.Places) downto 0 do
    if Process.Places[I] = Self then Delete(Process.Places, I, 1);
  if Process.Places = nil then Process.Finish;
  Free;
end;

procedure TPagePlace.NodeGoes(Node: TFrameNode);
begin
  if FFocused = Node.Id then FFocused := 0;
  if Node.Place <> nil then TPagePlace(Node.Place).Unlink(True);
end;

{ The page goes, or its process has ended: nothing in it is needed any more. }
procedure TPagePlace.LoseParts;
begin
  if (FTree = nil) or (FTree.Root.Children = nil) then Exit;
  FTree.Root.DropChildren;
  ShareNow;
  FreeAndNil(FPicture);
end;

{ A frame is shown by Process from now on. All who have to do with it hear that, in an order in which each knows what
  the next message is about. }
procedure TPagePlace.GiveFrame(Node: TFrameNode; Process: TPageProcess);
var
  Old, Outer: TPageProcess;
  Part: TPagePlace;
  Top: RawByteString;
  M: TMessageWriter;
begin
  Old := TPageProcess(Node.Owner);
  Outer := ProcessAround(Node);
  { what was in the old page goes with that }
  Node.DropChildren;
  if Old <> nil then Old.SendLeave(Node);
  { the page around it learns that something new is on its way }
  if (Outer <> nil) and (Outer <> Old) and (Outer <> Process) then Outer.SendLeave(Node);
  if Node.Place <> nil then TPagePlace(Node.Place).Unlink(False);
  Node.Owner := Process;
  Node.Called := 0;
  Node.Origin := 'null';
  Node.Address := '';
  { what it keeps within this page is kept apart }
  Top := '';
  if FTree.Root.Origin <> 'null' then Top := SiteForUrl(TGURL.Create(SV(UTF8Encode(FTree.Root.Origin) + '/')));
  if Top <> '' then Process.Lock.AddTop(Top);
  Process.FIsEnding := False;
  ShareNow;
  if Outer <> Process then
  begin
    Part := TPagePlace.Create;
    Part.FProcess := Process;
    Part.FClient := FClient;
    Part.FId := Node.Id;
    Part.FHost := Self;
    Part.FNode := Node;
    Part.FIsShown := FIsShown;
    Part.FHasFocus := FHasFocus;
    Node.Place := Part;
    Insert(Part, Process.Places, Length(Process.Places));
    Part.FView := PartView(Node);
    M := NewMessage(TToPage.kOpenPart);
    M.Int(Node.Id);
    M.Flag(FIsShown);
    WriteView(M, Part.FView);
    Process.Send(M);
    Part.SetFocus(FHasFocus);
  end;
  M := NewMessage(TToPage.kFocusIs);
  if FFocused <> 0 then M.Int(FFocused) else M.Int(FId);
  Process.Send(M);
end;

{ How large a part is. Its element says that in pixels of a style sheet, and all else is as in the page. }
function TPagePlace.PartView(Node: TFrameNode): TPageView;
begin
  Result := FView;
  Result.Width := Round(EnsureRange(Node.Width * FView.Zoom, 0, 100000));
  Result.Height := Round(EnsureRange(Node.Height * FView.Zoom, 0, 100000));
  Result.ScreenWidth := Round(EnsureRange(Result.Width * FView.Scale, 0, 100000));
  Result.ScreenHeight := Round(EnsureRange(Result.Height * FView.Scale, 0, 100000));
end;

procedure TPagePlace.FitParts;

  procedure Look(Node: TFrameNode);
  var
    Child: TFrameNode;
  begin
    if Node.Place <> nil then TPagePlace(Node.Place).SetView(PartView(Node));
    for Child in Node.Children do Look(Child);
  end;

begin
  Look(FTree.Root);
end;

procedure TPagePlace.Share;
begin
  if FTree.IsChanged then ShareNow;
end;

procedure TPagePlace.ShareNow;
var
  Old: TArray<TPageProcess>;
  Process: TPageProcess;
  Owner: TObject;
  M: TMessageWriter;
  IsThere: Boolean;
begin
  FTree.IsChanged := False;
  Old := FMembers;
  FMembers := nil;
  for Owner in FTree.Owners do Insert(TPageProcess(Owner), FMembers, Length(FMembers));
  for Process in Old do
  begin
    IsThere := Process = FProcess;
    for Owner in FMembers do IsThere := IsThere or (Owner = Process);
    if IsThere then Continue;
    M := NewMessage(TToPage.kDropTree);
    M.Int(FId);
    Process.Send(M);
  end;
  { a page without others in it knows all this itself }
  if (Length(FMembers) > 1) or (Length(Old) > 1) then
    for Process in FMembers do
    begin
      M := NewMessage(TToPage.kTree);
      M.Int(FAround + State.HistoryCount);
      FTree.Write(M, Process);
      Process.Send(M);
    end;
  FitParts;
end;

{ Nothing of a part is painted that nobody sees. Scripts hear of it, too, with IntersectionObserver. }
procedure TPagePlace.SetSeen(const Area: TRectF);
var
  Whole: TRect;
  M: TMessageWriter;
begin
  Whole := ToEnclosingRect(Area);
  if CompareMem(@Whole, @FSeen, SizeOf(Whole)) then Exit;
  FSeen := Whole;
  if FProcess = nil then Exit;
  M := NewMessage(TToPage.kSetSeen);
  M.Int(FId);
  WriteRect(M, Whole);
  FProcess.Send(M);
end;

function TPagePlace.AreaInPage(const Area: TRect): TRect;
var
  R: TRectF;
  Place, Outer: TPagePlace;
  Zoom: Double;
begin
  Zoom := Max(0.01, FView.Zoom);
  R := TRectF.Create(Area.X / Zoom, Area.Y / Zoom, Area.Width / Zoom, Area.Height / Zoom);
  Place := Self;
  while Place.FHost <> nil do
  begin
    Outer := Place.Around;
    if Outer.FPicture = nil then Exit(TRect.Create(0, 0, 0, 0));
    R := Outer.FPicture.FromFrame(Place.FId, R);
    Place := Outer;
  end;
  { no window is that large }
  Result := TRect.Create(Round(EnsureRange(R.X * Zoom, -1E5, 1E5)), Round(EnsureRange(R.Y * Zoom, -1E5, 1E5)),
    Round(EnsureRange(R.Width * Zoom, 0, 1E5)), Round(EnsureRange(R.Height * Zoom, 0, 1E5)));
end;

procedure TPagePlace.TakePicture(M: TMessageReader; X, Y, Width, Height: LongInt);

  { which part of each frame can be seen is known from the holes }
  procedure Look(Node: TFrameNode);
  var
    Child: TFrameNode;
  begin
    for Child in Node.Children do
      if Child.Place = nil then Look(Child)
      else TPagePlace(Child.Place).SetSeen(FPicture.SeenOf(Child.Id));
  end;

begin
  if FPicture = nil then FPicture := TPartPicture.Create;
  FPicture.X := X;
  FPicture.Y := Y;
  FPicture.Ratio := Max(0.01, FView.Scale * FView.Zoom);
  if not FPicture.Take(M, FProcess.FChild.Shared, FProcess.FChild.SharedSize, Width, Height) then
  begin
    M.IsBad := True;
    FreeAndNil(FPicture);
    Exit;
  end;
  if FHost <> nil then Look(FNode) else Look(FTree.Root);
  Page_.PaintAll;
end;

function TPagePlace.PictureOf(Id: Int64): TPartPicture;
var
  Node: TFrameNode;
begin
  Result := nil;
  Node := FTree.Find(Id);
  if (Node <> nil) and (Node.Place <> nil) then Result := TPagePlace(Node.Place).FPicture;
end;

procedure TPagePlace.PaintAll;
var
  Picture: TSkPixmap;

  procedure Look(Node: TFrameNode);
  var
    Child: TFrameNode;
  begin
    if (Node.Place <> nil) and (TPagePlace(Node.Place).FPicture <> nil) then
      TPagePlace(Node.Place).FPicture.Invalidate;
    for Child in Node.Children do Look(Child);
  end;

begin
  if (FPicture = nil) or not FIsShown then Exit;
  FPicture.Invalidate;
  Look(FTree.Root);
  Picture := FPicture.All(PictureOf);
  if (Picture.Width <= 0) or (Picture.Height <= 0) then Exit;
  Picture.IsOpaque := True;
  FClient.Painted(Self, Picture);
end;

{ --- what a process says about frames --- }

function TPageProcess.FindNode(Frame: Int64; out Page: TPagePlace): TFrameNode;
var
  Place: TPagePlace;
begin
  for Place in Places do
  begin
    Page := Place.Page_;
    Result := Page.FTree.Find(Frame);
    if Result <> nil then Exit;
  end;
  Page := nil;
  Result := nil;
end;

procedure TPageProcess.SendLeave(Node: TFrameNode);
var
  M: TMessageWriter;
begin
  Inc(FLeaves);
  Node.NoteLeft(FSerial, FLeaves);
  M := NewMessage(TToPage.kLeaveFrame);
  M.Int(Node.Id);
  Send(M);
end;

{ The page for a frame is shown by the process of its site. Whoever has asked for it only gets it if he is that. All who
  are around the frame have to be allowed by the page. }
procedure TPageProcess.DecideFrame(const Request: TFetchRequest; var IsThere: Boolean; var Answer: TFetched);
var
  Page: TPagePlace;
  Node, Outer: TFrameNode;
  Process: TPageProcess;
  Site: RawByteString;
  Url: TGURL;
  M: TMessageWriter;

  procedure Refuse(Error: LongInt);
  begin
    { not where it has led to: that is a secret of the other site }
    Answer := Default(TFetched);
    Answer.Url := Request.Url;
    Answer.Error := Error;
    IsThere := False;
  end;

begin
  Node := FindNode(Request.Frame, Page);
  if (Node = nil) or (Node.Parent = nil) or not Node.IsUnder(Self, FSerial) then
  begin
    { it was taken out meanwhile }
    MakeEmpty(Answer, Request.Url);
    IsThere := True;
    Exit;
  end;
  { the one who has asked says that it failed }
  if not IsThere then
  begin
    Answer.Url := Request.Url;
    Exit;
  end;
  if not Answer.Url.IsValid then Answer.Url := Request.Url;
  Outer := Node.Parent;
  while Outer <> nil do
  begin
    Url := GURL;
    if Outer.Origin <> 'null' then Url := TGURL.Create(SV(UTF8Encode(Outer.Origin) + '/'));
    if not AllowsFraming(Answer, Url) then
    begin
      Refuse(ERR_BLOCKED_BY_RESPONSE);
      Exit;
    end;
    Outer := Outer.Parent;
  end;
  { pages that are in themselves would go on like that for ever }
  if (Node.Depth >= kDeepestFrame) or (Node.CountAround(UTF8Decode(Answer.Url.Spec)) > 1) then
  begin
    Refuse(ERR_BLOCKED_BY_CLIENT);
    Exit;
  end;
  Site := SiteForUrl(Answer.Url);
  if Site = Lock.Site then Exit;
  if (Answer.Status in [204, 205]) then
  begin
    MakeEmpty(Answer, Request.Url);
    Exit;
  end;
  if IsDownload(Answer.Header('Content-Disposition')) or not CanShow(Answer.MimeType) then
  begin
    SaveAnswer(Answer, Request.FileName);
    MakeEmpty(Answer, Request.Url);
    Exit;
  end;
  Process := ProcessForSite(Site);
  if Process = nil then
  begin
    Process := TPageProcess.Create;
    Process.Lock.Site := Site;
  end;
  if Node.Owner <> Process then Page.GiveFrame(Node, Process);
  M := NewMessage(TToPage.kTakeAnswer);
  M.Int(Node.Id);
  WriteRequest(M, Request);
  WriteAnswer(M, Answer);
  Process.Send(M);
  Process.Ping;
  MakeEmpty(Answer, Request.Url);
end;

function TPageProcess.ReadPorts(M: TMessageReader): TPortNumbers;
var
  I: SizeInt;
begin
  Result := nil;
  SetLength(Result, M.Number(1000));
  for I := 0 to High(Result) do
  begin
    Result[I] := M.Int;
    if Result[I] shr 32 <> FSerial then M.IsBad := True;
  end;
end;

procedure WritePorts(M: TMessageWriter; const Ports: TPortNumbers);
var
  Port: Int64;
begin
  M.Int(Length(Ports));
  for Port in Ports do M.Int(Port);
end;

{ New ports lead from one process to another. If there is no other one, they are closed. }
procedure LayPorts(const Ports: TPortNumbers; From, To_: TPageProcess);
var
  Port: Int64;
  M: TMessageWriter;
  I, Count: SizeInt;
begin
  Count := 0;
  for I := 0 to High(PortRoutes) do
    if PortRoutes[I].A = From then Inc(Count);
  for Port in Ports do
  begin
    if (To_ = nil) or (To_ = From) or (Count >= kMostPorts) then
    begin
      M := NewMessage(TToPage.kPortClosed);
      M.Int(Port);
      From.Send(M);
      Continue;
    end;
    Inc(Count);
    SetLength(PortRoutes, Length(PortRoutes) + 1);
    PortRoutes[High(PortRoutes)].Number := Port;
    PortRoutes[High(PortRoutes)].A := From;
    PortRoutes[High(PortRoutes)].B := To_;
  end;
end;

{ window.postMessage to a window whose page is elsewhere. The one who gets it believes what is said there about who has
  sent it, so that is looked at here. }
procedure TPageProcess.TakePost(M: TMessageReader);
var
  Page: TPagePlace;
  Target, Source: TFrameNode;
  TargetId, SourceId: Int64;
  Origin, Wanted: UnicodeString;
  Bytes: RawByteString;
  Ports: TPortNumbers;
  Process: TPageProcess;
  W: TMessageWriter;
begin
  TargetId := M.Int;
  SourceId := M.Int;
  Origin := M.Text;
  Wanted := M.Text;
  Bytes := M.Bytes;
  Ports := ReadPorts(M);
  if not AllowsFrame(UTF8Encode(Origin)) then M.IsBad := True;
  if M.IsBad then Exit;
  Target := FindNode(TargetId, Page);
  Source := nil;
  if Target <> nil then Source := Page.FTree.Find(SourceId);
  Process := nil;
  if (Source <> nil) and (Source.Owner = Self) then Process := TPageProcess(Target.Owner);
  if Process = Self then Process := nil;
  LayPorts(Ports, Self, Process);
  if Process = nil then Exit;
  W := NewMessage(TToPage.kPosted);
  W.Int(TargetId);
  W.Int(SourceId);
  W.Text(Origin);
  W.Text(Wanted);
  W.Bytes(Bytes);
  WritePorts(W, Ports);
  Process.Send(W);
end;

{ what a frame of it may have as its origin }
function TPageProcess.AllowsFrame(const Origin: RawByteString): Boolean;
begin
  Result := Lock.AllowsOrigin(Origin) or (Origin = 'file://') and (Lock.Site = kSiteOfFiles);
end;

function TPageProcess.TakeOfFrames(Kind: TFromPage; M: TMessageReader): Boolean;
var
  Place, Page: TPagePlace;
  Node: TFrameNode;
  Target, Process: TPageProcess;
  Frame, Number: Int64;
  X, Y: Double;
  Way, I: LongInt;
  IsForward, IsInto: Boolean;
  Text: UnicodeString;
  Bytes: RawByteString;
  Ports: TPortNumbers;
  W: TMessageWriter;
begin
  Result := (Kind >= TFromPage.kFrames) and (Kind <= TFromPage.kTraverseGoes);
  if not Result then Exit;
  Target := nil;
  W := nil;
  case Kind of
    TFromPage.kPost:
      begin
        TakePost(M);
        Exit;
      end;
    TFromPage.kPortPost, TFromPage.kPortClose:
      begin
        Number := M.Int;
        I := High(PortRoutes);
        while (I >= 0) and ((PortRoutes[I].Number <> Number) or (PortRoutes[I].A <> Self) and
          (PortRoutes[I].B <> Self)) do Dec(I);
        if Kind = TFromPage.kPortClose then
        begin
          if I >= 0 then ClosePort(I, Self);
          Exit;
        end;
        Bytes := M.Bytes;
        Ports := ReadPorts(M);
        if M.IsBad then Exit;
        if I >= 0 then
          if PortRoutes[I].A = Self then Target := PortRoutes[I].B else Target := PortRoutes[I].A;
        LayPorts(Ports, Self, Target);
        if Target = nil then Exit;
        W := NewMessage(TToPage.kPortHasCome);
        W.Int(Number);
        W.Bytes(Bytes);
        WritePorts(W, Ports);
        Target.Send(W);
        Exit;
      end;
  end;
  Frame := M.Int;
  if Kind in [TFromPage.kFrames, TFromPage.kPartIsLoaded, TFromPage.kOver] then
  begin
    { these are about a place. It may be gone }
    Place := Find(Frame);
    if Place = nil then Exit;
    Page := Place.Page_;
    if Place.FHost = nil then Node := Page.FTree.Root else Node := Place.FNode;
    case Kind of
      TFromPage.kFrames:
        begin
          if not Page.FTree.Take(M, Node, Self, FSerial, AllowsFrame) then M.IsBad := True;
          if M.IsBad then Exit;
          Page.Share;
          Page.FitParts;
        end;
      TFromPage.kPartIsLoaded:
        if Place.FHost <> nil then Place.Around.TellOf(TToPage.kPartLoaded, Frame);
      TFromPage.kOver:
        begin
          Number := M.Int;
          Place.MouseIsIn(Number, M.Int);
        end;
    end;
    Exit;
  end;
  Node := FindNode(Frame, Page);
  if Node = nil then Exit;
  case Kind of
    TFromPage.kClaim:
      begin
        Number := M.Int;
        { It was told meanwhile that somebody else has it, and will hear that in a moment. }
        if M.IsBad or (Node.Parent = nil) or (Node.Owner = Self) or not Node.IsUnder(Self, FSerial) or
          (Node.LeftAt(FSerial) > Number) then Exit;
        Page.GiveFrame(Node, Self);
      end;
    TFromPage.kFocused:
      begin
        Page.FFocused := Frame;
        for Process in Page.FMembers do
          if Process <> Self then
          begin
            W := NewMessage(TToPage.kFocusIs);
            W.Int(Frame);
            Process.Send(W);
            W := nil;
          end;
      end;
    TFromPage.kTabGoes:
      begin
        IsForward := M.Flag;
        IsInto := M.Flag;
        if M.IsBad then Exit;
        if IsInto and (Page.ProcessAround(Node) = Self) then Target := TPageProcess(Node.Owner)
        else if not IsInto and (Node.Owner = Self) then Target := Page.ProcessAround(Node);
        if (Target = nil) or (Target = Self) then Exit;
        W := NewMessage(TToPage.kTab);
        W.Int(Frame);
        W.Flag(IsForward);
        W.Flag(IsInto);
      end;
    TFromPage.kScrollGoes:
      begin
        X := M.Real;
        Y := M.Real;
        Way := M.Number(100);
        if M.IsBad or (Node.Owner <> Self) then Exit;
        Target := Page.ProcessAround(Node);
        if (Target = nil) or (Target = Self) then Exit;
        W := NewMessage(TToPage.kScrollAround);
        W.Int(Frame);
        W.Real(X);
        W.Real(Y);
        W.Int(Way);
      end;
    TFromPage.kPlaceMade:
      begin
        Number := M.Int;
        Text := M.Text;
        IsForward := M.Flag;
        if (Number shr 32 <> FSerial) then M.IsBad := True;
        if M.IsBad or (Node.Owner <> Self) or (Page.FProcess = Self) then Exit;
        { an error page has the address of somebody else. One can come back to this frame, but not by that }
        if not Lock.AllowsAddress(Text) then Text := 'about:blank';
        Target := Page.FProcess;
        W := NewMessage(TToPage.kPlaceElsewhere);
        W.Int(Frame);
        W.Int(Number);
        W.Text(Text);
        W.Flag(IsForward);
      end;
    TFromPage.kGoToPlace:
      begin
        Number := M.Int;
        Text := M.Text;
        if M.IsBad or (Page.FProcess <> Self) then Exit;
        { The one who has shown it before knows best what there was. Otherwise the address is all that is known }
        Target := TPageProcess(Node.Owner);
        for Process in Page.FMembers do
          if Process.FSerial = Number shr 32 then Target := Process;
        if Target = nil then Target := Self;
        Node.Called := Target.FSerial;
        W := NewMessage(TToPage.kShowPlace);
        W.Int(Frame);
        W.Int(Number);
        W.Text(Text);
      end;
    TFromPage.kTraverseGoes:
      begin
        Way := M.Small;
        IsForward := M.Flag;
        if M.IsBad or (Node.Owner <> Self) then Exit;
        Target := Page.FProcess;
        W := NewMessage(TToPage.kTraverseFrom);
        W.Int(Frame);
        W.Int(Way);
        W.Flag(IsForward);
      end;
  end;
  if Target <> nil then Target.Send(W) else W.Free;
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
      if Process.Places[0].FHost <> nil then Process.Places[0].FHost.LetGo else Process.Places[0].LetGo;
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
