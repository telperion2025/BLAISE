{ content.page_messages - what the browser and its page processes say to each other, and how the larger things among
  that are written. In place of Chromium 150's content/common/*.mojom and third_party/blink/public/mojom. Copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.  A page process shows the pages of one site. It calculates and
  draws. All else is with the browser: files, the network, cookies, the window, and the parts of the window around the
  page. So most of what a page process says is a question, and the browser looks whether it may ask that: see
  content.child_process_security_policy.  Every frame has a number in these messages, which is the same in all
  processes. Those that the browser makes, the places for pages in its tabs, count up from 1. All others are made by
  pages. In the upper half of their numbers is that of the process, which it hears in kHello, so that two processes
  never give the same one.  A page can have frames that are in other processes, see content.frame_tree. Such a frame
  is a part, and has a place like that of a tab: in TToPage "Frame" can be either, if nothing else is said. }
unit content.page_messages;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, ui.platform_window, url.gurl, blink.cookie_jar, blink.fetcher, blink.local_frame, blink.v8_binding,
  chrome.popup, chrome.popup_contents, content.page_channel;

type
  { from the browser. What follows each is in brackets; Frame is the number of a place for a page }
  TToPage = (
    { The answer to something that the page process waits for. [what each question says] }
    kReply,
    { a new place, empty at first. [Frame, IsShown, whether a script has opened the tab, TPageView] }
    kOpenFrame,
    { It goes there. IsOfPerson: somebody has written the address, or chosen it from the browser itself. Else it comes
      from a page, such as a link that is opened in another tab. [Frame, address, IsOfPerson] }
    kNavigate,
    { This is the page for it: another process has asked, and the answer was from this site. [Frame, request, answer] }
    kTakeAnswer,
    { All that it can go back and forward to, as kHistory has told it, and where to go in it. Error: it is not loaded,
      but a page says that it failed. [Frame, history, index, error] }
    kRestore,
    { [Frame, TPageView] }
    kSetView,
    { Is it the one that is seen? [Frame, flag] }
    kSetShown,
    { has it the keyboard? [Frame, flag] }
    kSetFocus,
    { [Frame, number, event] }
    kEvent,
    { the button of the mouse is up, whatever was said. [Frame] }
    kReleaseMouse,
    { back or forward within what it knows. [Frame, steps] }
    kTraverse,
    kReload,
    kStop,
    { The person wants to go elsewhere. The page may ask whether that is wise, if it has something to lose. It answers
      with kMayLeave. [Frame] }
    kWantToLeave,
    { it goes for ever. [Frame] }
    kCloseFrame,
    { Another page took its place in the tab, from another process. It rests, and may come back. [Frame, how many places
      of its history stay, or -1 for all] }
    kPark,
    { somebody has gone back to it. [Frame, index in its history] }
    kReturn,
    { how many places there are in the history before the first and after the last that it knows. [Frame, before, after]
      }
    kSetAround,
    { a word of the menu, such as copy. [Frame, word] }
    kCommand,
    { looks for a text. [Frame, text, TFindWay] }
    kFind,
    { what somebody has chosen in a list. [number of the question, value] }
    kChosen,
    { the files for a field. [number of the question, count, and for each: name, kind, bytes] }
    kFiles,
    { it shows an error in place of the page. [Frame, error] }
    kGiveUp,
    { the browser has taken the last picture, so there is room for the next }
    kMayPaint,
    { Memory is short. 1: what nobody sees may be thrown away as far as it can be made again. 2: pages that are kept for
      going back as well. [level] }
    kForget,
    { [number of the request, IsThere, answer] }
    kFetched,
    { of a WebSocket. [number of the socket, TSocketNews, and what belongs to it] }
    kSocketNews,
    { something of localStorage was deleted by the person }
    kForgetStorage,
    { Are you still there? It answers with kPong, whatever else it has to do }
    kPing,
    { It answers with kFinished when all is done that was said before }
    kFinish,
    { The first of all. [the number of the process] }
    kHello,
    { All frames of a page in which this process has one. Each frame is: its number, name, origin, sandbox, how many
      are in it, and those. [how many places the history has, the topmost frame] }
    kTree,
    { A frame of kTree shall be shown here, and its element is in another process. [Frame, IsShown, TPageView] }
    kOpenPart,
    { the element of that frame is gone. [Frame] }
    kClosePart,
    { no frame of that page is here any more. [topmost frame] }
    kDropTree,
    { Another process shows this frame from now on, or shows something new in it. [Frame] }
    kLeaveFrame,
    { a frame whose element is here has all that it needs. [Frame] }
    kPartLoaded,
    { which part of its page can be seen in the page around it. [Frame, x, y, width, height] }
    kSetSeen,
    { which frame has the keyboard, wherever it is. [Frame] }
    kFocusIs,
    { The tabulator has come to this frame. IsInto: to its page; else out of it, to what comes after its element.
      [Frame, IsForward, IsInto] }
    kTab,
    { Nothing in the frame could be scrolled, so what is around it may be. [Frame, x, y, TPersonScrolls] }
    kScrollAround,
    { window.postMessage. [target, source, origin, wanted origin, bytes, count, and each port] }
    kPosted,
    { something for a port, or that the other end was closed. [port, bytes, count, and each port]; [port] }
    kPortHasCome,
    kPortClosed,
    { A frame of this page shows something else. [Frame, number of the place in its process, address, IsNew] }
    kPlaceElsewhere,
    { it shall show that again. [Frame, number of the place, address] }
    kShowPlace,
    { a script in another process wants to go back or forward. [Frame, steps, IsHeld] }
    kTraverseFrom,
    { its page stays, and only what is behind # in the address is another one. [Frame, address] }
    kGoToHash);

  { from a page process }
  TFromPage = (
    { It has given up its rights, and is ready. Why: '' or what went wrong; then it ends. [Why] }
    kReady,
    { how a place is now. [Frame, TPageState] }
    kState,
    { all that it can go back and forward to, for kRestore. [Frame, history] }
    kHistory,
    { There is a new picture in the shared memory. X and Y: where its corner is in the page. The holes as WriteHoles has
      them. [Frame, X, Y, width, height, holes] }
    kPainted,
    { What the mouse looks like, and where the link under it leads. [Frame, cursor, address] }
    kLook,
    { It wants something from the network, or a file. [number, request] }
    kFetch,
    { it does not want it any more. [number] }
    kFetchCancel,
    { document.cookie. [page, asker]; the answer is a text }
    kGetCookies,
    { [page, asker, line] }
    kSetCookie,
    { All of localStorage of an origin, or of sessionStorage if there is a Frame. [Frame or 0, origin]; the answer:
      [count, and for each: key, value] }
    kLoadArea,
    { [Frame or 0, origin, count, and for each: key, value] }
    kSaveArea,
    { the answer is a text }
    kReadClipboard,
    { [text] }
    kWriteClipboard,
    { A font of the system. [name of the file, offset, count or -1 for all]; the answer: bytes }
    kReadFont,
    { Something to choose from beside a place in the page. [Frame, number of the question, TQuestion, area, and what
      belongs to it] }
    kAskToChoose,
    { A question that has to be answered before the page goes on. [Frame, TAsking, whether it is only a part of the page
      that asks, text, what is there already]; the answer: [flag, text] }
    kAsk,
    { of kWantToLeave. [Frame, flag] }
    kMayLeave,
    { a script has opened a page of its own, or a link has. [Frame, IsInBackground] }
    kNewFrame,
    { it has closed itself, or was closed. [Frame] }
    kFrameClosed,
    { a script wants to go further in the history than this process knows. [Frame, steps from the present page] }
    kGoBeyond,
    { of kFind. [Frame, index, count] }
    kFound,
    { a file that the page has made itself. [Frame, answer, name] }
    kSaveFile,
    { opens a WebSocket. [number, address, origin, asker, count, and each protocol] }
    kSocketOpen,
    { [number, IsText, data] }
    kSocketSend,
    { [number, code, reason] }
    kSocketClose,
    { it is not needed any more. [number] }
    kSocketFree,
    kPong,
    kFinished,
    { All frames of this process in one of its places. Each frame is: its name, origin, address, how many are in it,
      and for each of those: number, name, sandbox, width, height, whether it is here, and if so, the frame. [Frame,
      frame] }
    kFrames,
    { It shows this frame now, which another process had. [Frame, how many kLeaveFrame have come] }
    kClaim,
    { the page in it has all that it needs. [Frame] }
    kPartIsLoaded,
    { An event was in a frame of another process. Frame 0: the mouse is not in one any more. [Frame, event, frame
      within] }
    kOver,
    { a frame has the keyboard now. [Frame] }
    kFocused,
    { as kTab and kScrollAround, before the browser has found out whom it concerns }
    kTabGoes,
    kScrollGoes,
    { as kPosted, kPortHasCome and kPortClosed }
    kPost,
    kPortPost,
    kPortClose,
    { as kPlaceElsewhere, kShowPlace and kTraverseFrom }
    kPlaceMade,
    kGoToPlace,
    kTraverseGoes);

  { what a page wants to have chosen }
  TQuestion = (
    { [items] } kFromList,
    { [TMenuTarget] } kFromMenu,
    { [present colour] } kFromColors,
    { [year, month, chosen day or 0] } kFromMonth,
    { files. [IsForMany] } kFromFiles);

  { what a page asks }
  TAsking = (kAskAlert, kAskConfirm, kAskPrompt, kAskToStay);

  TSocketNews = (
    { [protocol, extensions] } kSocketIsOpen,
    { [IsText, data] } kSocketMessage,
    { [bytes] } kSocketSent,
    kSocketIsClosing,
    { [message] } kSocketFailed,
    { [WasClean, code, reason] } kSocketEnded);

  { How much room a page has, in pixels of a style sheet and in those of the screen, how many of the latter are one of
    the former, and how much larger the person wants to see it }
  TPageView = record
    Width, Height, ScreenWidth, ScreenHeight: LongInt;
    Scale, Zoom: Double;
  end;

  { all that the browser shows of a page around it }
  TPageState = record
    { '' for an empty page }
    Address, Title: UnicodeString;
    { how far it is: something is on its way, or what has come is still being read }
    IsLoading, IsReading: Boolean;
    { its first page has come. Before that nobody could go back to it }
    HasPage: Boolean;
    { it only says why there is none }
    IsOfError: Boolean;
    { It wants to be asked before it goes }
    MayAskToStay: Boolean;
    { it could be loaded again, and nothing would be lost }
    CanComeBack: Boolean;
    { a script or a link has opened it }
    IsOfScript: Boolean;
    { Places in the history that this process knows, and where it is among them. Pushes: how often a new one was made.
      What came after it is gone then }
    HistoryCount, HistoryIndex, Pushes: LongInt;
    { The small picture for the tab: 32 rows of 32 pixels with 4 bytes each: blue, green, red, and how much of it covers
      what is behind it. '' if there is none }
    Icon: RawByteString;
    { bytes that the whole process has in use }
    Memory: Int64;
    class operator Equal(const A, B: TPageState): Boolean;
  end;

const
  { of the small picture }
  kIconSize = 32;

function NewMessage(Kind: TToPage): TMessageWriter; overload;
function NewMessage(Kind: TFromPage): TMessageWriter; overload;
{ the kind of a message that has come. What is no kind makes it bad }
function KindToPage(M: TMessageReader): TToPage;
function KindFromPage(M: TMessageReader): TFromPage;

procedure WriteUrl(M: TMessageWriter; const Url: TGURL);
{ It is read as if somebody had just written it, so that no part of it can say something else than the whole }
function ReadUrl(M: TMessageReader): TGURL;
procedure WriteRect(M: TMessageWriter; const Area: TRect);
function ReadRect(M: TMessageReader): TRect;
procedure WriteAsker(M: TMessageWriter; const Asker: TCookieAsker);
function ReadAsker(M: TMessageReader): TCookieAsker;
procedure WriteRequest(M: TMessageWriter; const Request: TFetchRequest);
function ReadRequest(M: TMessageReader): TFetchRequest;
procedure WriteAnswer(M: TMessageWriter; const Answer: TFetched);
function ReadAnswer(M: TMessageReader): TFetched;
procedure WriteEvent(M: TMessageWriter; const Event: TWindowEvent);
function ReadEvent(M: TMessageReader): TWindowEvent;
procedure WriteView(M: TMessageWriter; const View: TPageView);
function ReadView(M: TMessageReader): TPageView;
procedure WriteState(M: TMessageWriter; const State: TPageState);
function ReadState(M: TMessageReader): TPageState;
{ the lines of a list, and what a menu is about }
procedure WriteItems(M: TMessageWriter; const Items: TPopupItems);
function ReadItems(M: TMessageReader): TPopupItems;
procedure WriteMenu(M: TMessageWriter; const Target: TMenuTarget);
function ReadMenu(M: TMessageReader): TMenuTarget;
{ a history }
procedure WritePlaces(M: TMessageWriter; const Places: TSavedPlaces);
function ReadPlaces(M: TMessageReader): TSavedPlaces;
{ keys and values of a storage area }
procedure WriteArea(M: TMessageWriter; const Keys, Values: TNameArray);
procedure ReadArea(M: TMessageReader; out Keys, Values: TNameArray);

implementation

uses
  Math, base.strings.string_view;

const
  { A list takes more memory than the message that it comes in. So there are bounds, far above what a page needs }
  kMostHeaders = 10000;
  kMostItems = 100000;
  kMostKeys = 4000000;

function NewMessage(Kind: TToPage): TMessageWriter;
begin
  Result := TMessageWriter.Create(Ord(Kind));
end;

function NewMessage(Kind: TFromPage): TMessageWriter;
begin
  Result := TMessageWriter.Create(Ord(Kind));
end;

function KindToPage(M: TMessageReader): TToPage;
begin
  if (M.Kind < 0) or (M.Kind > Ord(High(TToPage))) then
  begin
    M.IsBad := True;
    Exit(TToPage.kPing);
  end;
  Result := TToPage(M.Kind);
end;

function KindFromPage(M: TMessageReader): TFromPage;
begin
  if (M.Kind < 0) or (M.Kind > Ord(High(TFromPage))) then
  begin
    M.IsBad := True;
    Exit(TFromPage.kPong);
  end;
  Result := TFromPage(M.Kind);
end;

procedure WriteUrl(M: TMessageWriter; const Url: TGURL);
begin
  if Url.IsValid then M.Bytes(Url.Spec) else M.Bytes('');
end;

function ReadUrl(M: TMessageReader): TGURL;
var
  Spec: RawByteString;
begin
  Spec := M.Bytes;
  if Spec = '' then Exit(GURL);
  Result := TGURL.Create(SV(Spec));
  { it was a good one when it was written }
  if not Result.IsValid then M.IsBad := True;
end;

procedure WriteRect(M: TMessageWriter; const Area: TRect);
begin
  M.Int(Area.X);
  M.Int(Area.Y);
  M.Int(Area.Width);
  M.Int(Area.Height);
end;

function ReadRect(M: TMessageReader): TRect;
var
  X, Y, Width, Height: LongInt;
begin
  X := M.Small;
  Y := M.Small;
  Width := M.Number(High(LongInt));
  Height := M.Number(High(LongInt));
  Result := TRect.Create(X, Y, Width, Height);
end;

procedure WriteAsker(M: TMessageWriter; const Asker: TCookieAsker);
begin
  WriteUrl(M, Asker.TopPage);
  M.Bytes(Asker.TopSite);
  WriteUrl(M, Asker.Initiator);
  M.Flag(Asker.IsMainFrame);
  M.Flag(Asker.IsPage);
  M.Flag(Asker.IsOfFile);
end;

function ReadAsker(M: TMessageReader): TCookieAsker;
begin
  Result.TopPage := ReadUrl(M);
  Result.TopSite := M.Bytes;
  Result.Initiator := ReadUrl(M);
  Result.IsMainFrame := M.Flag;
  Result.IsPage := M.Flag;
  Result.IsOfFile := M.Flag;
end;

procedure WriteHeaders(M: TMessageWriter; const Headers: THeaders);
var
  H: THeader;
begin
  M.Int(Length(Headers));
  for H in Headers do
  begin
    M.Bytes(H.Name);
    M.Bytes(H.Value);
  end;
end;

function ReadHeaders(M: TMessageReader): THeaders;
var
  I: LongInt;
begin
  Result := nil;
  { with the check a wrong number cannot take all of the memory }
  SetLength(Result, M.Number(Min(M.Left, kMostHeaders)));
  for I := 0 to High(Result) do
  begin
    Result[I].Name := M.Bytes;
    Result[I].Value := M.Bytes;
  end;
end;

procedure WriteRequest(M: TMessageWriter; const Request: TFetchRequest);
begin
  M.Bytes(Request.Method);
  WriteUrl(M, Request.Url);
  WriteUrl(M, Request.Referrer);
  WriteHeaders(M, Request.Headers);
  M.Bytes(Request.Body);
  M.Flag(Request.HasBody);
  M.Bytes(Request.Origin);
  M.Int(Ord(Request.Mode));
  M.Int(Ord(Request.Credentials));
  M.Int(Ord(Request.Redirect));
  M.Bytes(Request.ReferrerPolicy);
  M.Int(Ord(Request.Cache));
  M.Bytes(Request.Destination);
  WriteAsker(M, Request.Asker);
  M.Flag(Request.IsForFile);
  M.Text(Request.FileName);
  M.Int(Request.Frame);
  M.Int(Request.Kind);
  M.Int(Request.Sandbox);
end;

function ReadRequest(M: TMessageReader): TFetchRequest;
begin
  Result := Default(TFetchRequest);
  Result.Method := M.Bytes;
  Result.Url := ReadUrl(M);
  Result.Referrer := ReadUrl(M);
  Result.Headers := ReadHeaders(M);
  Result.Body := M.Bytes;
  Result.HasBody := M.Flag;
  Result.Origin := M.Bytes;
  Result.Mode := TFetchMode(M.Number(Ord(High(TFetchMode))));
  Result.Credentials := TFetchCredentials(M.Number(Ord(High(TFetchCredentials))));
  Result.Redirect := TFetchRedirect(M.Number(Ord(High(TFetchRedirect))));
  Result.ReferrerPolicy := M.Bytes;
  Result.Cache := TFetchCache(M.Number(Ord(High(TFetchCache))));
  Result.Destination := M.Bytes;
  Result.Asker := ReadAsker(M);
  Result.IsForFile := M.Flag;
  Result.FileName := M.Text;
  Result.Frame := M.Int;
  Result.Kind := M.Number(Ord(High(TNavigationKind)));
  Result.Sandbox := M.Number(High(LongInt));
end;

procedure WriteAnswer(M: TMessageWriter; const Answer: TFetched);
begin
  M.Int(Answer.Status);
  M.Bytes(Answer.StatusText);
  WriteUrl(M, Answer.Url);
  WriteHeaders(M, Answer.Headers);
  M.Bytes(Answer.Body);
  M.Int(Ord(Answer.Kind));
  M.Flag(Answer.IsRedirected);
  M.Flag(Answer.HasCredentials);
  M.Int(Answer.Error);
end;

function ReadAnswer(M: TMessageReader): TFetched;
begin
  Result := Default(TFetched);
  Result.Status := M.Small;
  Result.StatusText := M.Bytes;
  Result.Url := ReadUrl(M);
  Result.Headers := ReadHeaders(M);
  Result.Body := M.Bytes;
  Result.Kind := TAnswerKind(M.Number(Ord(High(TAnswerKind))));
  Result.IsRedirected := M.Flag;
  Result.HasCredentials := M.Flag;
  Result.Error := M.Small;
end;

procedure WriteEvent(M: TMessageWriter; const Event: TWindowEvent);
begin
  M.Int(Ord(Event.Kind));
  M.Int(Event.X);
  M.Int(Event.Y);
  M.Int(Event.Button);
  M.Real(Event.DeltaX);
  M.Real(Event.DeltaY);
  M.Flag(Event.IsPrecise);
  M.Int(Byte(Event.Modifiers));
  M.Text(Event.Key);
  M.Text(Event.Code);
  M.Flag(Event.IsRepeat);
end;

function ReadEvent(M: TMessageReader): TWindowEvent;
begin
  Result := Default(TWindowEvent);
  Result.Kind := TWindowEventKind(M.Number(Ord(High(TWindowEventKind))));
  Result.X := M.Small;
  Result.Y := M.Small;
  Result.Button := M.Small;
  Result.DeltaX := M.Real;
  Result.DeltaY := M.Real;
  Result.IsPrecise := M.Flag;
  Result.Modifiers := TWindowModifiers(Byte(M.Number(15)));
  Result.Key := M.Text;
  Result.Code := M.Text;
  Result.IsRepeat := M.Flag;
end;

procedure WriteView(M: TMessageWriter; const View: TPageView);
begin
  M.Int(View.Width);
  M.Int(View.Height);
  M.Int(View.ScreenWidth);
  M.Int(View.ScreenHeight);
  M.Real(View.Scale);
  M.Real(View.Zoom);
end;

function ReadView(M: TMessageReader): TPageView;
begin
  Result.Width := M.Small;
  Result.Height := M.Small;
  Result.ScreenWidth := M.Small;
  Result.ScreenHeight := M.Small;
  Result.Scale := M.Real;
  Result.Zoom := M.Real;
end;

class operator TPageState.Equal(const A, B: TPageState): Boolean;
begin
  { The memory changes all the time, so that alone is not worth a message }
  Result := (A.Address = B.Address) and (A.Title = B.Title) and (A.IsLoading = B.IsLoading) and
    (A.IsReading = B.IsReading) and (A.HasPage = B.HasPage) and (A.IsOfError = B.IsOfError) and
    (A.MayAskToStay = B.MayAskToStay) and (A.CanComeBack = B.CanComeBack) and (A.IsOfScript = B.IsOfScript) and
    (A.HistoryCount = B.HistoryCount) and (A.HistoryIndex = B.HistoryIndex) and (A.Pushes = B.Pushes) and
    (A.Icon = B.Icon) and (Abs(A.Memory - B.Memory) < 16 * 1024 * 1024);
end;

procedure WriteState(M: TMessageWriter; const State: TPageState);
begin
  M.Text(State.Address);
  M.Text(State.Title);
  M.Flag(State.IsLoading);
  M.Flag(State.IsReading);
  M.Flag(State.HasPage);
  M.Flag(State.IsOfError);
  M.Flag(State.MayAskToStay);
  M.Flag(State.CanComeBack);
  M.Flag(State.IsOfScript);
  M.Int(State.HistoryCount);
  M.Int(State.HistoryIndex);
  M.Int(State.Pushes);
  M.Bytes(State.Icon);
  M.Int(State.Memory);
end;

function ReadState(M: TMessageReader): TPageState;
begin
  Result.Address := M.Text;
  Result.Title := M.Text;
  Result.IsLoading := M.Flag;
  Result.IsReading := M.Flag;
  Result.HasPage := M.Flag;
  Result.IsOfError := M.Flag;
  Result.MayAskToStay := M.Flag;
  Result.CanComeBack := M.Flag;
  Result.IsOfScript := M.Flag;
  Result.HistoryCount := M.Number(100000);
  Result.HistoryIndex := M.Number(100000);
  Result.Pushes := M.Number(High(LongInt));
  Result.Icon := M.Bytes;
  Result.Memory := M.Int;
  if (Result.Icon <> '') and (Length(Result.Icon) <> kIconSize * kIconSize * 4) then M.IsBad := True;
end;

procedure WriteItems(M: TMessageWriter; const Items: TPopupItems);
var
  Item: TPopupItem;
begin
  M.Int(Min(Length(Items), kMostItems));
  for Item in Copy(Items, 0, kMostItems) do
  begin
    M.Int(Ord(Item.Kind));
    M.Text(Item.Text);
    M.Text(Item.Value);
    M.Flag(Item.IsDisabled);
    M.Flag(Item.IsSelected);
    M.Flag(Item.IsIndented);
    M.Text(Item.Color);
  end;
end;

function ReadItems(M: TMessageReader): TPopupItems;
var
  I: LongInt;
begin
  Result := nil;
  SetLength(Result, M.Number(Min(M.Left, kMostItems)));
  for I := 0 to High(Result) do
  begin
    Result[I].Kind := TPopupItemKind(M.Number(Ord(High(TPopupItemKind))));
    Result[I].Text := M.Text;
    Result[I].Value := M.Text;
    Result[I].IsDisabled := M.Flag;
    Result[I].IsSelected := M.Flag;
    Result[I].IsIndented := M.Flag;
    { it goes into a style sheet of the browser, so it must not be anything that a page likes }
    M.Text;
    if M.IsBad then Exit;
  end;
end;

procedure WriteMenu(M: TMessageWriter; const Target: TMenuTarget);
begin
  M.Text(Target.Link);
  M.Text(Target.Image);
  M.Flag(Target.IsWritable);
  M.Flag(Target.HasMarked);
  M.Flag(Target.CanUndo);
  M.Flag(Target.CanRedo);
end;

{ Whether one can go back is not asked: the browser knows it better. }
function ReadMenu(M: TMessageReader): TMenuTarget;
begin
  Result := Default(TMenuTarget);
  Result.Link := M.Text;
  Result.Image := M.Text;
  Result.IsWritable := M.Flag;
  Result.HasMarked := M.Flag;
  Result.CanUndo := M.Flag;
  Result.CanRedo := M.Flag;
end;

procedure WritePlaces(M: TMessageWriter; const Places: TSavedPlaces);
var
  Place: TSavedPlace;
begin
  M.Int(Length(Places));
  for Place in Places do
  begin
    WriteRequest(M, Place.Request);
    M.Text(Place.Url);
    M.Text(Place.Referrer);
    M.Text(Place.State);
    M.Flag(Place.HasScroll);
    M.Real(Place.ScrollX);
    M.Real(Place.ScrollY);
    M.Flag(Place.IsManual);
    M.Flag(Place.HasName);
    M.Text(Place.Name);
  end;
end;

function ReadPlaces(M: TMessageReader): TSavedPlaces;
var
  I: LongInt;
begin
  Result := nil;
  SetLength(Result, M.Number(1000));
  for I := 0 to High(Result) do
  begin
    Result[I].Request := ReadRequest(M);
    Result[I].Url := M.Text;
    Result[I].Referrer := M.Text;
    Result[I].State := M.Text;
    Result[I].HasScroll := M.Flag;
    Result[I].ScrollX := M.Real;
    Result[I].ScrollY := M.Real;
    Result[I].IsManual := M.Flag;
    Result[I].HasName := M.Flag;
    Result[I].Name := M.Text;
    if M.IsBad then Exit;
  end;
end;

procedure WriteArea(M: TMessageWriter; const Keys, Values: TNameArray);
var
  I: SizeInt;
begin
  M.Int(Length(Keys));
  for I := 0 to High(Keys) do
  begin
    M.Text(Keys[I]);
    M.Text(Values[I]);
  end;
end;

procedure ReadArea(M: TMessageReader; out Keys, Values: TNameArray);
var
  I: SizeInt;
begin
  Keys := nil;
  Values := nil;
  SetLength(Keys, M.Number(Min(M.Left, kMostKeys)));
  SetLength(Values, Length(Keys));
  for I := 0 to High(Keys) do
  begin
    Keys[I] := M.Text;
    Values[I] := M.Text;
    if M.IsBad then Exit;
  end;
end;

end.
