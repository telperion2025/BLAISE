{ content.page_process - what a page process does from its beginning to its end. In place of Chromium 150's
  content/renderer/renderer_main.*, render_thread_impl.* and render_frame_impl.*. Copyright 2012-2025 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.  It is this same program,
  started once more with the word --page behind it. It has Blink and V8 in it, reads and draws the pages of one site,
  and runs their scripts. Whatever a page brings with it is only ever looked at in here.  At first it is a program
  like others: it reads which fonts there are, what time it is here, and how much memory the computer has. Then it
  gives up all rights, and only after that it hears of the first page. From then on it can do nothing but calculate,
  and speak with the browser over one channel. See blaise.processes for how that is done, and content.page_messages
  for what they say.  Like in the browser, there is one queue of tasks. Whenever it is empty, the process waits for
  the channel. What comes from there is put into a list, and a task goes through that. Only the answers to what is
  asked for do not wait there, as a script may be waiting for them in the middle of a task.  A page here can have
  frames that are in other processes, and can itself be a frame within a page of another process. In both cases there
  is a stand-in here for what is elsewhere, see TFrame.IsRemote, and the browser says what becomes of it. See
  content.frame_tree.  The pictures go through memory that both have. The page draws one, says so, and then leaves the
  memory alone until the browser says that it has taken it. }
unit content.page_process;

{$mode delphi}{$H+}

interface

const
  { the argument of the program }
  kRoleOfPage = '--page';

{ To be called first thing in the program. If it was started for this, it does not come back. }
procedure RunIfPageProcess;

implementation

uses
  Math, SysUtils, gfx.geometry, base.strings.string_view, blaise.platform, blaise.processes, ui.platform_window,
  url.gurl, skia.blend_mode, cc.paint_image, skia.canvas, skia.image, skia.pixmap, skia.rect, v8.compilation_cache,
  v8.heap, net.http_util, net.websocket_channel, blink.atomic_string, blink.autofocus, blink.blob,
  blink.clipboard_commands, blink.control_mouse, blink.cookie_jar, blink.core_initializer, blink.dom,
  blink.dom_websocket, blink.dom_window, blink.dom_window_storage, blink.element_geometry, blink.event_handler,
  blink.event_loop, blink.fetcher, blink.focus_controller, blink.form_controls, blink.form_state,
  blink.fragment_painter, blink.heap, blink.image, blink.image_resource, blink.keyboard_event_manager,
  blink.local_frame, blink.message_port, blink.names, blink.page_layout, cc.paint_op_buffer, blink.qualified_name,
  blink.reflection, blink.scroll_animator,
  blink.scrollbar, blink.selection, blink.string_functions, blink.text_finder, blink.undo_stack, blink.unified_heap,
  blink.v8_binding, blink.web_frame_widget, chrome.popup, chrome.popup_contents, chrome.system_fonts,
  components.localized_error, content.page_channel, content.page_messages,
  content.page_compositor;

const
  { microseconds that a caret is seen, and is not seen }
  kBlink = 500000;
  { there are never more than 60 pictures in a second }
  kFrame = 16000;
  { without anything to do in which the memory may be cleaned up }
  kEnoughToCollect = 2000;
  { what pages have stored is told to the browser after so long, so that many changes in a row are one }
  kStoreAfter = 100000;
  { so long it goes on with messages before other tasks have their turn }
  kLongEnough = 10000;
  { a page can change its address and its title very often }
  kStateEvery = 20000;

type
  { A place for a page, as the browser knows it: a frame that is in no other. Or a part: one that is in a frame of
    another process }
  TPlace = class(TGarbageCollected)
  public
    Frame: TFrame;
    Widget: TWebFrameWidget;
    View: TPageView;
    { what the browser was told last }
    Sent: TPageState;
    WasSent: Boolean;
    IsPart, IsShown: Boolean;
    { what is painted already of a part, in pixels of a style sheet }
    Painted: TRect;
    { the last thing that the mouse did was in a frame of another process }
    WasOver: Boolean;
    { all that kFrames said last }
    Frames: RawByteString;
    Cursor: TWindowCursor;
    Link: UnicodeString;
    { whose history the browser has, see TellHistory }
    HasHistory: Boolean;
    { the small picture, looked for once for each document }
    Icon: RawByteString;
    IconOf: TDOMWindow;
    procedure Trace(Visitor: TVisitor); override;
    function Id: Int64;
    function WantsPaint: Boolean;
    { tells the browser which frames there are, if that is new }
    procedure TellFrames;
    function State: TPageState;
    procedure FindIcon;
    procedure TellHistory;
  end;

  { something that somebody chooses in the browser, for an element here }
  TAsked = class(TGarbageCollected)
  public
    Number: LongInt;
    Question: TQuestion;
    Element: TElement;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TPageLoop = class(TGarbageCollected)
  public
    Places: array of TPlace;
    { which was painted last: each has its turn }
    LastPainted: LongInt;
    { what was asked and not answered yet }
    Asked: array of TAsked;
    { of the last menu }
    MenuTarget: TElement;
    procedure Trace(Visitor: TVisitor); override;
    function Find(Id: Int64): TPlace;
    { one that is seen, or nil }
    function Shown: TPlace;
    function Add(Frame: TFrame): TPlace;
  end;

  { goes through the messages, and draws }
  TStepTask = class(TTask)
  public
    procedure Run; override;
  end;

  { loads the small picture of a page }
  TIconTask = class(TTask)
  public
    Place: TPlace;
    Window: TDOMWindow;
    Request: TFetchRequest;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { something that the browser gets for a page }
  TRemoteStep = class(TFetchStep)
  public
    Number: Int64;
    HasCome: Boolean;
    destructor Destroy; override;
    function IsDone: Boolean; override;
  end;

  { a WebSocket whose other end is in the browser }
  TRemoteSocket = class(TWebSocketConnection)
  public
    Number: Int64;
    Listener: TWebSocketListener;
    destructor Destroy; override;
    procedure Send(IsText: Boolean; const Data: RawByteString); override;
    procedure Close(Code: LongInt; const Reason: RawByteString); override;
  end;

var
  Channel: TPageChannel;
  Shared: PByte;
  SharedSize: PtrUInt;
  Loop: TPersistent<TPageLoop>;
  { What has come and is not an answer. An event has been read already: then there is no reader }
  Messages: array of record
    Reader: TMessageReader;
    Frame, Number: Int64;
    Event: TWindowEvent;
  end;
  { the answer to a question that something waits for }
  Reply: TMessageReader;
  Steps: array of TRemoteStep;
  Sockets: array of TRemoteSocket;
  { they are never used twice }
  LastNumber: Int64;
  { how many kLeaveFrame have come }
  Leaves: Int64;
  { the frame that has the keyboard, as the browser knows it }
  LastFocus: Int64;
  { a TStepTask is on its way }
  HasTask: Boolean;
  { the browser has taken the last picture }
  MayPaint: Boolean = True;
  { it may be drawn again then. How long it took the last time }
  NextPaint, PaintTook: Int64;
  { when the caret goes on or off. 0: there is none }
  NextBlink: Int64;
  { the keyboard is for the page, and not for the browser around it }
  HasFocus: Boolean;
  { since when something in a storage was changed that the browser does not know. 0: nothing }
  StoreSince: Int64;
  { when the states were compared last }
  StatesAt: Int64;

{ --- asking --- }

{ The browser has gone, or has closed the channel. There is nobody left to work for. }
procedure CheckEnd;
begin
  if Channel.HasEnded then Halt(0);
end;

{ Takes all that has come. Answers go to where they belong, and all else into the list. }
procedure Pump;
var
  M: TMessageReader;
  Number: Int64;
  I: SizeInt;

  procedure TakeSocketNews;
  var
    Listener: TWebSocketListener;
    News: TSocketNews;
    A, B: RawByteString;
    Code: LongInt;
    Flag: Boolean;
    J: SizeInt;
  begin
    Listener := nil;
    for J := 0 to High(Sockets) do
      if Sockets[J].Number = Number then Listener := Sockets[J].Listener;
    if Listener = nil then Exit;
    News := TSocketNews(M.Number(Ord(High(TSocketNews))));
    { these only make tasks of it, so it does not matter in the middle of what we are }
    case News of
      kSocketIsOpen:
        begin
          A := M.Bytes;
          B := M.Bytes;
          Listener.OnOpen(A, B);
        end;
      kSocketMessage:
        begin
          Flag := M.Flag;
          Listener.OnMessage(Flag, M.Bytes);
        end;
      kSocketSent: Listener.OnSent(M.Int);
      kSocketIsClosing: Listener.OnClosing;
      kSocketFailed: Listener.OnFail(M.Bytes);
      kSocketEnded:
        begin
          Flag := M.Flag;
          Code := M.Small;
          Listener.OnDrop(Flag, Code, M.Bytes);
        end;
    end;
  end;

  { Many moves of the mouse, or parts of a turn of its wheel, are one. A page that is slow then goes further at once,
    and does not lag behind. }
  procedure TakeEvent;
  var
    Frame, Number: Int64;
    Last: LongInt;
    Event: TWindowEvent;

    { The browser sends each turn on by itself if it was over a frame of another process, so none may get lost }
    function IsOver: Boolean;
    var
      Place: TPlace;
    begin
      Place := Loop.Obj.Find(Frame);
      Result := (Place <> nil) and Place.WasOver;
    end;

  begin
    Frame := M.Int;
    Number := M.Int;
    Event := ReadEvent(M);
    Last := High(Messages);
    if (Last < 0) or (Messages[Last].Reader <> nil) or (Messages[Last].Frame <> Frame) or
      (Messages[Last].Event.Kind <> Event.Kind) or not (Event.Kind in [kMouseMove, kMouseWheel]) or
      (Event.Kind = kMouseWheel) and IsOver then
    begin
      Inc(Last);
      SetLength(Messages, Last + 1);
      Messages[Last].Frame := Frame;
    end
    else if Event.Kind = kMouseWheel then
    begin
      Event.DeltaX := Event.DeltaX + Messages[Last].Event.DeltaX;
      Event.DeltaY := Event.DeltaY + Messages[Last].Event.DeltaY;
    end;
    Messages[Last].Event := Event;
    Messages[Last].Number := Number;
  end;

begin
  Channel.Flush;
  repeat
    M := Channel.Next;
    if M = nil then Break;
    case KindToPage(M) of
      TToPage.kReply:
        begin
          Reply.Free;
          Reply := M;
          Continue;
        end;
      TToPage.kPing: Channel.Send(NewMessage(TFromPage.kPong));
      TToPage.kMayPaint: MayPaint := True;
      TToPage.kFetched:
        begin
          Number := M.Int;
          for I := 0 to High(Steps) do
            if Steps[I].Number = Number then
            begin
              Steps[I].IsThere := M.Flag;
              Steps[I].Answer := ReadAnswer(M);
              Steps[I].HasCome := True;
            end;
        end;
      TToPage.kSocketNews:
        begin
          Number := M.Int;
          TakeSocketNews;
        end;
      TToPage.kEvent: TakeEvent;
    else
      SetLength(Messages, Length(Messages) + 1);
      Messages[High(Messages)].Reader := M;
      Continue;
    end;
    M.Free;
  until False;
  CheckEnd;
end;

{ Asks something and waits for the answer, which the caller frees. }
function Ask(Question: TMessageWriter): TMessageReader;
begin
  Channel.Send(Question);
  while Reply = nil do
  begin
    Channel.Wait(-1);
    Pump;
  end;
  Result := Reply;
  Reply := nil;
end;

{ --- what Blink wants from outside --- }

procedure LookForFrames; forward;
function PlaceOf(Window: TDOMWindow): TPlace; forward;

destructor TRemoteStep.Destroy;
var
  M: TMessageWriter;
  I: SizeInt;
begin
  for I := High(Steps) downto 0 do
    if Steps[I] = Self then Delete(Steps, I, 1);
  if not HasCome then
  begin
    M := NewMessage(TFromPage.kFetchCancel);
    M.Int(Number);
    Channel.Send(M);
  end;
  inherited;
end;

function TRemoteStep.IsDone: Boolean;
begin
  Result := HasCome;
end;

function FetchElsewhere(const Request: TFetchRequest): TFetchStep;
var
  Step: TRemoteStep;
  M: TMessageWriter;
  Place: TPlace;
begin
  { the browser has to know the frame that this is for }
  if (Request.Destination = 'document') or (Request.Destination = 'iframe') then
  begin
    LookForFrames;
    for Place in Loop.Obj.Places do Place.TellFrames;
  end;
  Step := TRemoteStep.Create;
  Inc(LastNumber);
  Step.Number := LastNumber;
  Insert(Step, Steps, Length(Steps));
  M := NewMessage(TFromPage.kFetch);
  M.Int(Step.Number);
  WriteRequest(M, Request);
  Channel.Send(M);
  Result := Step;
end;

function CookiesOfBrowser(const Page: TGURL; const Asker: TCookieAsker): RawByteString;
var
  M: TMessageWriter;
  R: TMessageReader;
begin
  M := NewMessage(TFromPage.kGetCookies);
  WriteUrl(M, Page);
  WriteAsker(M, Asker);
  R := Ask(M);
  Result := R.Bytes;
  R.Free;
end;

procedure CookieToBrowser(const Page: TGURL; const Line: RawByteString; const Asker: TCookieAsker);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kSetCookie);
  WriteUrl(M, Page);
  WriteAsker(M, Asker);
  M.Bytes(Line);
  Channel.Send(M);
end;

procedure LoadArea(Page: Int64; const Origin: UnicodeString; out Keys, Values: TNameArray);
var
  M: TMessageWriter;
  R: TMessageReader;
begin
  M := NewMessage(TFromPage.kLoadArea);
  M.Int(Page);
  M.Text(Origin);
  R := Ask(M);
  ReadArea(R, Keys, Values);
  R.Free;
end;

procedure SaveArea(Page: Int64; const Origin: UnicodeString; const Keys, Values: TNameArray);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kSaveArea);
  M.Int(Page);
  M.Text(Origin);
  WriteArea(M, Keys, Values);
  Channel.Send(M);
end;

procedure LoadLocal(const Origin: UnicodeString; out Keys, Values: TNameArray);
begin
  LoadArea(0, Origin, Keys, Values);
end;

procedure SaveLocal(const Origin: UnicodeString; const Keys, Values: TNameArray);
begin
  SaveArea(0, Origin, Keys, Values);
end;

{ The browser only knows places of this process. The page itself may be in another one }
function IdForBrowser(Page: TFrame): Int64;
var
  Place: TPlace;
begin
  Result := Page.Id;
  if Page.IsRemote then
    for Place in Loop.Obj.Places do
      if Place.Frame.Top = Page then Result := Place.Id;
end;

procedure LoadSession(Page: TFrame; const Origin: UnicodeString; out Keys, Values: TNameArray);
begin
  LoadArea(IdForBrowser(Page), Origin, Keys, Values);
end;

procedure SaveSession(Page: TFrame; const Origin: UnicodeString; const Keys, Values: TNameArray);
begin
  SaveArea(IdForBrowser(Page), Origin, Keys, Values);
end;

{ What pages have stored since the last time. IsNow: whatever else there is to do }
procedure SaveStorage(IsNow: Boolean);
begin
  if not HasLocalStorageChanges and not HasSessionChanges then
  begin
    StoreSince := 0;
    Exit;
  end;
  if StoreSince = 0 then StoreSince := PlatformMicros;
  if not IsNow and (PlatformMicros - StoreSince < kStoreAfter) then Exit;
  StoreSince := 0;
  SaveLocalStorage(SaveLocal);
  SaveSessions(SaveSession);
end;

function ReadFontOfBrowser(const Name: RawByteString; Offset: Int64; Count: LongInt): RawByteString;
var
  M: TMessageWriter;
  R: TMessageReader;
begin
  M := NewMessage(TFromPage.kReadFont);
  M.Bytes(Name);
  M.Int(Offset);
  M.Int(Count);
  R := Ask(M);
  Result := R.Bytes;
  R.Free;
end;

function TextOfClipboard: UnicodeString;
var
  R: TMessageReader;
begin
  R := Ask(NewMessage(TFromPage.kReadClipboard));
  Result := R.Text;
  R.Free;
end;

procedure SetTextOfClipboard(const Text: UnicodeString);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kWriteClipboard);
  M.Text(Text);
  Channel.Send(M);
end;

{ --- WebSockets --- }

destructor TRemoteSocket.Destroy;
var
  M: TMessageWriter;
  I: SizeInt;
begin
  for I := High(Sockets) downto 0 do
    if Sockets[I] = Self then Delete(Sockets, I, 1);
  M := NewMessage(TFromPage.kSocketFree);
  M.Int(Number);
  Channel.Send(M);
  inherited;
end;

procedure TRemoteSocket.Send(IsText: Boolean; const Data: RawByteString);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kSocketSend);
  M.Int(Number);
  M.Flag(IsText);
  M.Bytes(Data);
  Channel.Send(M);
end;

procedure TRemoteSocket.Close(Code: LongInt; const Reason: RawByteString);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kSocketClose);
  M.Int(Number);
  M.Int(Code);
  M.Bytes(Reason);
  Channel.Send(M);
end;

{ The browser writes the headers itself, so of those only the origin is needed. }
function OpenSocket(const Url: TGURL; const Protocols: TStringArray; const Headers: TNameValues;
  const Asker: TCookieAsker; Listener: TWebSocketListener): TWebSocketConnection;
var
  Socket: TRemoteSocket;
  M: TMessageWriter;
  Origin, Protocol: RawByteString;
  I: SizeInt;
begin
  Origin := 'null';
  for I := 0 to High(Headers) do
    if Headers[I].Name = 'Origin' then Origin := Headers[I].Value;
  Socket := TRemoteSocket.Create;
  Inc(LastNumber);
  Socket.Number := LastNumber;
  Socket.Listener := Listener;
  Insert(Socket, Sockets, Length(Sockets));
  M := NewMessage(TFromPage.kSocketOpen);
  M.Int(Socket.Number);
  WriteUrl(M, Url);
  M.Bytes(Origin);
  WriteAsker(M, Asker);
  M.Int(Length(Protocols));
  for Protocol in Protocols do M.Bytes(Protocol);
  Channel.Send(M);
  Result := Socket;
end;

{ --- TPlace --- }

procedure TPlace.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Frame);
  Visitor.Trace(Widget);
  Visitor.Trace(IconOf);
end;

function TPlace.Id: Int64;
begin
  Result := Frame.Id;
end;

{ A part is only painted where it can be seen, and a bit around that. }
function TPlace.WantsPaint: Boolean;
var
  Seen: TRect;
begin
  Result := IsShown and not Frame.IsClosed and not Frame.IsRemote;
  if not Result or not IsPart then Exit(Result and Widget.NeedsPaint);
  Seen := ToEnclosingRect(Frame.Seen);
  Result := not Seen.IsEmpty and (Widget.NeedsPaint or not Painted.Contains(Seen));
end;

procedure TPlace.TellFrames;
var
  M: TMessageWriter;
  Bytes: RawByteString;

  procedure Put(F: TFrame);
  var
    Child: TFrame;
    Size: TSize;
  begin
    M.Text(F.Name);
    M.Text(F.Window.Origin);
    M.Text(F.Window.Document.Url);
    M.Int(Length(F.Children));
    for Child in F.Children do
    begin
      { Only another process has to hear how large it is. As long as something is new in the page, its boxes are not
        where they will be. Then the size from before counts. }
      if (Child.IsRemote or (Child.Navigation <> nil)) and ((Child.Width = 0) or not Widget.NeedsPaint) then
      begin
        Size := SizeOfWindow(Child.Window);
        Child.Width := Size.Width;
        Child.Height := Size.Height;
      end;
      M.Int(Child.Id);
      M.Text(Child.Name);
      M.Int(NumberOfSandbox(Child.Sandbox));
      M.Int(EnsureRange(Child.Width, 0, 1000000));
      M.Int(EnsureRange(Child.Height, 0, 1000000));
      M.Flag(not Child.IsRemote);
      if not Child.IsRemote then Put(Child);
    end;
  end;

begin
  if Frame.IsClosed or Frame.IsRemote then Exit;
  M := NewMessage(TFromPage.kFrames);
  M.Int(Id);
  Put(Frame);
  Bytes := M.AsStringView.ToString;
  if Bytes = Frames then
  begin
    M.Free;
    Exit;
  end;
  Frames := Bytes;
  Channel.Send(M);
end;

{ Would it ask before it goes? Only if somebody has done something in it. }
function MayAsk(Frame: TFrame): Boolean;
var
  Child: TFrame;
begin
  Result := Frame.Window.HasActed and Frame.Window.HasListeners('beforeunload');
  for Child in Frame.Children do Result := Result or MayAsk(Child);
end;

function TPlace.State: TPageState;
var
  Window: TDOMWindow;
begin
  Window := Frame.Window;
  Result := Default(TPageState);
  Result.HistoryCount := 1;
  if IsPart then
  begin
    { nobody asks for more than that }
    Result.Memory := Int64(GetFPCHeapStatus.CurrHeapUsed) + Int64(HeapMapped);
    Exit;
  end;
  Result.Address := Window.Document.Url;
  if Result.Address = 'about:blank' then Result.Address := '';
  Result.Title := Window.Document.Title;
  Result.HasPage := not Window.IsInitial and not Frame.IsParked;
  Result.IsReading := Window.Stage < TLoadStage.kLoaded;
  Result.IsLoading := Result.IsReading or (Frame.Navigation <> nil);
  Result.IsOfError := Window.IsOfError;
  Result.MayAskToStay := MayAsk(Frame);
  Result.CanComeBack := Frame.CanComeBack;
  Result.IsOfScript := Frame.IsOfScript or (Frame.Opener <> nil);
  Result.HistoryCount := Frame.History.Count;
  Result.HistoryIndex := Max(0, Frame.History.Index);
  Result.Pushes := Frame.History.Pushes;
  Result.Icon := Icon;
  Result.Memory := Int64(GetFPCHeapStatus.CurrHeapUsed) + Int64(HeapMapped);
end;

{ The last <link rel=icon> counts. }
procedure TPlace.FindIcon;
var
  Document: TDocument;
  Element: TElement;
  Task: TIconTask;
  Rel: UnicodeString;
  Url: TGURL;
begin
  if (IconOf = Frame.Window) or (Frame.Window.Stage < TLoadStage.kWaiting) then Exit;
  IconOf := Frame.Window;
  Icon := '';
  Document := IconOf.Document;
  if Document.Head = nil then Exit;
  Url := GURL;
  Element := Document.Head.FirstElementChild;
  while Element <> nil do
  begin
    if Element.HasTagName(kLinkTag) and Element.HasAttribute(kHrefAttr) then
    begin
      Rel := ' ' + ToAsciiLowerString(Element.GetAttribute(kRelAttr).Text) + ' ';
      if Pos(UnicodeString(' icon '), Rel) > 0 then
        Url := BaseUrl(Document).Resolve(SV(Element.GetAttribute(kHrefAttr).Text));
    end;
    Element := NextElementSibling(Element);
  end;
  if not Url.IsValid then Exit;
  Task := TIconTask.Create;
  Task.Place := Self;
  Task.Window := IconOf;
  Task.Request := RequestFor(IconOf, Url, 'image');
  PostTask(Task);
end;

{ With this the browser can bring the page back in another process, if this one ends. }
procedure TPlace.TellHistory;
var
  M: TMessageWriter;
begin
  HasHistory := True;
  M := NewMessage(TFromPage.kHistory);
  M.Int(Id);
  WritePlaces(M, Frame.SavePlaces);
  Channel.Send(M);
end;

procedure TIconTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Place);
  Visitor.Trace(Window);
end;

{ The browser gets it as pixels. So it does not have to read a file that anybody could have made. }
procedure TIconTask.Run;
var
  Answer: TFetched;
  Data: TBytes;
  Resource: TImageResource;
  Image: IImage;
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Recorder: TPaintRecorder;
begin
  { it comes back here when the answer is there }
  if (Place.IconOf <> Window) or FetchLater(Request, Self) then Exit;
  if not Fetch(Request, Answer) or not Answer.IsOk or (Answer.Body = '') then Exit;
  SetLength(Data, Length(Answer.Body));
  Move(Answer.Body[1], Data[0], Length(Data));
  Resource := TImageResource.Create(Data);
  if Resource.IsBroken then Exit;
  Image := Resource.GetImage(TSizeF.Create(kIconSize, kIconSize), 1, True);
  if (Image = nil) or (Image.Size.Width < 1) or (Image.Size.Height < 1) then Exit;
  Bitmap.Allocate(kIconSize, kIconSize);
  Canvas := TSkCanvas.Create(Bitmap.Pixmap);
  Recorder := TPaintRecorder.Create;
  Image.Draw(Recorder, TRectF.Create(0, 0, kIconSize, kIconSize),
    TRectF.Create(0, 0, Image.Size.Width, Image.Size.Height), kSkBlendSrcOver, kFilterHigh);
  Recorder.Finish.Playback(Canvas);
  Recorder.Free;
  Canvas.Free;
  SetLength(Place.Icon, kIconSize * kIconSize * 4);
  Move(Bitmap.Pixmap.Pixels^, Place.Icon[1], Length(Place.Icon));
end;

{ --- TPageLoop --- }

procedure TAsked.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
end;

procedure TPageLoop.Trace(Visitor: TVisitor);
var
  Place: TPlace;
  A: TAsked;
begin
  inherited Trace(Visitor);
  for Place in Places do Visitor.Trace(Place);
  for A in Asked do Visitor.Trace(A);
  Visitor.Trace(MenuTarget);
end;

function TPageLoop.Shown: TPlace;
begin
  for Result in Places do
    if Result.IsShown then Exit;
  Result := nil;
end;

function TPageLoop.Find(Id: Int64): TPlace;
var
  I: SizeInt;
begin
  for I := 0 to High(Places) do
    if Places[I].Id = Id then Exit(Places[I]);
  Result := nil;
end;

function TPageLoop.Add(Frame: TFrame): TPlace;
begin
  Result := TPlace.Create;
  Result.Frame := Frame;
  Result.Widget := TWebFrameWidget.Create(Frame);
  { the empty page has none }
  Result.IconOf := Frame.Window;
  Insert(Result, Places, Length(Places));
end;

{ Gives a place to each new frame that is in no other, and tells the browser which have come and gone. }
procedure LookForFrames;
var
  Frame: TFrame;
  Place: TPlace;
  M: TMessageWriter;
  I: SizeInt;
  IsKnown: Boolean;
begin
  if Pages.Obj <> nil then
    for Frame in Copy(Pages.Obj.Frames) do
    begin
      { that is in another process, and only something within it is here }
      if Frame.IsRemote then Continue;
      IsKnown := False;
      for Place in Loop.Obj.Places do IsKnown := IsKnown or (Place.Frame = Frame);
      if IsKnown then Continue;
      Place := Loop.Obj.Add(Frame);
      if Loop.Obj.Shown <> nil then Place.View := Loop.Obj.Shown.View;
      Place.Widget.ScreenScale := Max(1, Place.View.Scale);
      Place.Widget.Resize(Place.View.Width, Place.View.Height);
      Frame.IsHidden := True;
      M := NewMessage(TFromPage.kNewFrame);
      M.Int(Frame.Id);
      M.Flag(Frame.IsInBackground);
      Channel.Send(M);
    end;
  for I := High(Loop.Obj.Places) downto 0 do
    if Loop.Obj.Places[I].Frame.IsClosed then
    begin
      if not Loop.Obj.Places[I].IsPart then
      begin
        M := NewMessage(TFromPage.kFrameClosed);
        M.Int(Loop.Obj.Places[I].Id);
        Channel.Send(M);
      end;
      Delete(Loop.Obj.Places, I, 1);
    end;
end;

{ which place a window is in, or nil }
function PlaceOf(Window: TDOMWindow): TPlace;
var
  Top: TFrame;
begin
  Result := nil;
  if (Window = nil) or (Window.Frame = nil) then Exit;
  Result := Loop.Obj.Find(Window.Frame.Root.Id);
  if Result <> nil then Exit;
  { it is elsewhere. Then any part of the same page will do }
  Top := Window.Frame.Top;
  for Result in Loop.Obj.Places do
    if Result.Frame.Top = Top then Exit;
  Result := nil;
end;

{ --- what a page wants the person to do --- }

{ Where an element is in the room of the page. }
function AreaOf(Element: TElement): TRect;
var
  Box: TRectF;
  X, Y, Zoom: Double;
begin
  Box := BoundingClientRect(Element);
  X := Box.X;
  Y := Box.Y;
  blink.event_handler.ToPage(WindowOf(Element), X, Y);
  Zoom := PlaceOf(WindowOf(Element)).Widget.Zoom;
  Result := TRect.Create(Round(X * Zoom), Round(Y * Zoom), Max(0, Round(Box.Width * Zoom)),
    Max(0, Round(Box.Height * Zoom)));
end;

{ A question that is answered some time later: see Choose. }
function NewQuestion(Element: TElement; Question: TQuestion; const Area: TRect): TMessageWriter;
var
  A: TAsked;
begin
  Inc(LastNumber);
  A := TAsked.Create;
  A.Number := LastNumber;
  A.Question := Question;
  A.Element := Element;
  { the browser only shows one, so older ones will not be answered any more }
  Loop.Obj.Asked := nil;
  Insert(A, Loop.Obj.Asked, 0);
  Result := NewMessage(TFromPage.kAskToChoose);
  Result.Int(PlaceOf(WindowOf(Element)).Id);
  Result.Int(A.Number);
  Result.Int(Ord(Question));
  WriteRect(Result, Area);
end;

{ Is it in the page that is seen? Others cannot ask for anything }
function IsSeen(Element: TElement): Boolean;
var
  Place: TPlace;
begin
  Place := PlaceOf(WindowOf(Element));
  Result := (Place <> nil) and Place.IsShown;
end;

function OpenList(Select: THTMLSelectElement): Boolean;
var
  M: TMessageWriter;
begin
  Result := IsSeen(Select);
  if not Result then Exit;
  M := NewQuestion(Select, kFromList, AreaOf(Select));
  WriteItems(M, ItemsOfList(Select));
  Channel.Send(M);
end;

function OpenPicker(Input: THTMLInputElement): Boolean;
var
  M: TMessageWriter;
  Day: Double;
  Date: TDateTime;
  Year, Month, Chosen: Word;
const
  { from the first day of a TDateTime to that of a page, 1970 }
  kDays = 25569;
  kMilliseconds = 86400000;
begin
  Result := IsSeen(Input) and (Input.Kind in [kFile, kColor, kDate]);
  if not Result then Exit;
  case Input.Kind of
    kFile:
      begin
        M := NewQuestion(Input, kFromFiles, AreaOf(Input));
        M.Flag(Input.HasAttribute(TQualifiedName(kMultipleAttr)));
      end;
    kColor:
      begin
        M := NewQuestion(Input, kFromColors, AreaOf(Input));
        M.Text(Input.Value);
      end;
  else
    M := NewQuestion(Input, kFromMonth, AreaOf(Input));
    Chosen := 0;
    if NumberOfValue(kDate, Input.Value, Day) then
    begin
      Date := Day / kMilliseconds + kDays;
      DecodeDate(Date, Year, Month, Chosen);
    end
    else
      DecodeDate(SysUtils.Date, Year, Month, Chosen);
    M.Int(Year);
    M.Int(Month);
    M.Int(Chosen);
  end;
  Channel.Send(M);
end;

procedure OpenMenu(Page: TFrame; Target: TElement; X, Y: Double);
var
  About: TMenuTarget;
  M: TMessageWriter;
  Zoom: Double;
begin
  if not IsSeen(Target) then Exit;
  About := Default(TMenuTarget);
  LookAround(Target, About.Link, About.Image);
  About.IsWritable := (Target is TTextControl) and IsWritable(Target) or (EditingHostOf(Target) <> nil);
  About.CanUndo := CanUndo(WindowOf(Target));
  About.CanRedo := CanRedo(WindowOf(Target));
  About.HasMarked := MarkedText(WindowOf(Target)) <> '';
  Loop.Obj.MenuTarget := Target;
  Zoom := PlaceOf(WindowOf(Target)).Widget.Zoom;
  M := NewQuestion(Target, kFromMenu, TRect.Create(Round(X * Zoom), Round(Y * Zoom), 1, 1));
  WriteMenu(M, About);
  Channel.Send(M);
end;

{ alert and the like. The browser writes above it which page that is. }
function AskPerson(Window: TDOMWindow; Kind: TAsking; const Text, Fallback: UnicodeString;
  out Answer: UnicodeString): Boolean;
var
  M: TMessageWriter;
  R: TMessageReader;
  Place: TPlace;
begin
  Answer := '';
  Place := PlaceOf(Window);
  { a page that nobody sees cannot ask anything }
  if (Place = nil) or not Place.IsShown then Exit(False);
  M := NewMessage(TFromPage.kAsk);
  M.Int(Place.Id);
  M.Int(Ord(Kind));
  M.Flag(Window.Frame.Parent <> nil);
  M.Text(Text);
  M.Text(Fallback);
  R := Ask(M);
  Result := R.Flag;
  Answer := R.Text;
  R.Free;
end;

function TellAll(Window: TDOMWindow; const Kind, Text, Fallback: UnicodeString; out Answer: UnicodeString): Boolean;
begin
  if Kind = 'alert' then Result := AskPerson(Window, kAskAlert, Text, '', Answer)
  else if Kind = 'confirm' then Result := AskPerson(Window, kAskConfirm, Text, '', Answer)
  else Result := AskPerson(Window, kAskPrompt, Text, Fallback, Answer);
end;

function AskToStay(Window: TDOMWindow): Boolean;
var
  Ignored: UnicodeString;
begin
  Result := AskPerson(Window, kAskToStay, '', '', Ignored);
end;

procedure SaveFile(Frame: TFrame; const Answer: TFetched; const Name: UnicodeString);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kSaveFile);
  if PlaceOf(Frame.Window) = nil then
  begin
    M.Free;
    Exit;
  end;
  M.Int(PlaceOf(Frame.Window).Id);
  WriteAnswer(M, Answer);
  M.Text(Name);
  Channel.Send(M);
end;

function MakeErrorPage(Frame: TFrame; const Url: TGURL; Error: LongInt): RawByteString;
begin
  Result := ErrorPageFor(Url, Error);
end;

procedure GoBeyond(Frame: TFrame; Delta: LongInt);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kGoBeyond);
  M.Int(Frame.Id);
  M.Int(Delta);
  Channel.Send(M);
end;

{ --- what the browser says --- }

procedure SetView(Place: TPlace; const View: TPageView);
begin
  Place.View := View;
  { a window that a script opens is as large as this one }
  WindowWidth := View.Width;
  WindowHeight := View.Height;
  Place.Widget.ScreenScale := EnsureRange(View.Scale, 1, 10);
  Place.Widget.Resize(View.Width, View.Height);
  Place.Widget.Zoom := EnsureRange(View.Zoom, 0.1, 10);
  Place.Widget.Invalidate;
end;

{ Something was chosen for the element that has asked. }
procedure Choose(Number: Int64; M: TMessageReader);
var
  A: TAsked;
  Value: UnicodeString;
  Files: TFileList;
  Input: THTMLInputElement;
  Names: array of UnicodeString;
  Name, Kind: UnicodeString;
  I, Count: LongInt;
begin
  if (Loop.Obj.Asked = nil) or (Loop.Obj.Asked[0].Number <> Number) then Exit;
  A := Loop.Obj.Asked[0];
  Loop.Obj.Asked := nil;
  if not A.Element.IsConnected then Exit;
  case A.Question of
    kFromList:
      begin
        Value := M.Text;
        ChooseOption(THTMLSelectElement(A.Element), OptionOfList(THTMLSelectElement(A.Element), Value));
      end;
    kFromColors, kFromMonth: ChooseValue(THTMLInputElement(A.Element), M.Text);
    kFromFiles:
      begin
        Input := THTMLInputElement(A.Element);
        Files := TFileList.Create;
        Count := M.Number(M.Left);
        SetLength(Names, Count);
        for I := 0 to Count - 1 do
        begin
          Name := M.Text;
          Kind := M.Text;
          Files.Add(TFile.Create(M.Bytes, Name, Kind, 0));
          Names[I] := Name;
        end;
        Input.Files := Files;
        SetLength(Input.FileNames, Count);
        for I := 0 to Count - 1 do Input.FileNames[I] := Names[I];
        Input.NoteChange;
        FireInputAndChange(Input);
      end;
  end;
end;

{ a word of the menu }
procedure Obey(Place: TPlace; const Command: UnicodeString);
var
  Window: TDOMWindow;
begin
  Window := Place.Frame.Window;
  if (Loop.Obj.MenuTarget <> nil) and Loop.Obj.MenuTarget.IsConnected and (PlaceOf(WindowOf(Loop.Obj.MenuTarget)) =
    Place) then Window := WindowOf(Loop.Obj.MenuTarget);
  Loop.Obj.MenuTarget := nil;
  if Command = 'undo' then Undo(Window)
  else if Command = 'redo' then Redo(Window)
  else if Command = 'cut' then DoClipboardCommand(Window, kCutCommand)
  else if Command = 'copy' then DoClipboardCommand(Window, kCopyCommand)
  else if Command = 'paste' then DoClipboardCommand(Window, kPasteCommand)
  else if Command = 'all' then SelectAll(Window);
end;

{ Gives back memory, first where nobody notices it. }
procedure Forget(Level: LongInt);
var
  Place: TPlace;
begin
  { scripts are compiled again when they are needed }
  ClearCompilationCache;
  for Place in Loop.Obj.Places do
  begin
    Place.Frame.ForgetLayouts(not Place.IsShown);
    if not Place.IsShown then Place.Widget.ForgetPictures;
    if (Level > 1) and (Place.Frame.History <> nil) then Place.Frame.History.ForgetAllPages;
  end;
  CollectAllGarbage;
end;

procedure ShowCaret; forward;

{ --- frames of other processes --- }

procedure TellFocus; forward;

procedure ClosePortElsewhere(Number: Int64);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kPortClose);
  M.Int(Number);
  Channel.Send(M);
end;

{ All frames of a page, as the browser has put them together. Frames that are here are known better here, so only what
  stands for others is brought into line with that. }
procedure TakeTree(M: TMessageReader);
var
  Count: LongInt;

  function Put(Parent: TFrame; IsWanted: Boolean): TFrame;
  var
    Id: Int64;
    Name, Origin: UnicodeString;
    Sandbox, I, Number: LongInt;
    Child: TFrame;
    Children: array of TFrame;
  begin
    Result := nil;
    Id := M.Int;
    Name := M.Text;
    Origin := M.Text;
    Sandbox := M.Number(High(LongInt));
    Number := M.Number(M.Left);
    if M.IsBad then Exit;
    if IsWanted then
      if Parent = nil then
      begin
        Result := FrameOfId(Id);
        if Result = nil then Result := NewRemotePage(Id, Name, Origin);
        if Result.IsRemote then Result.PlacesBefore := Count;
      end
      else
      begin
        for Child in Parent.Children do
          if Child.Id = Id then Result := Child;
        if (Result = nil) and Parent.IsRemote then Result := TFrame.CreateRemote(Parent, Id, Name, Origin);
      end;
    if Result <> nil then
    begin
      Result.DescribeRemote(Name, Origin);
      { whoever has the element of the frame knows that himself }
      if Result.Owner = nil then Result.Sandbox := SandboxOfNumber(Sandbox);
    end;
    Children := nil;
    for I := 1 to Number do
    begin
      Child := Put(Result, Result <> nil);
      if M.IsBad then Exit;
      if Child <> nil then Insert(Child, Children, Length(Children));
    end;
    if (Result = nil) or not Result.IsRemote then Exit;
    { those that are not in the list are gone, and the others are in that order }
    for Child in Copy(Result.Children) do
    begin
      I := High(Children);
      while (I >= 0) and (Children[I] <> Child) do Dec(I);
      if I < 0 then Child.Detach;
    end;
    for I := 0 to Min(High(Children), High(Result.Children)) do Result.Children[I] := Children[I];
  end;

begin
  Count := M.Number(1000000);
  Put(nil, True);
end;

procedure DropPlace(Frame: TFrame);
var
  I: SizeInt;
begin
  for I := High(Loop.Obj.Places) downto 0 do
    if (Loop.Obj.Places[I].Frame = Frame) and Loop.Obj.Places[I].IsPart then Delete(Loop.Obj.Places, I, 1);
end;

function ReadPorts(M: TMessageReader): TPortNumbers;
var
  I: SizeInt;
begin
  Result := nil;
  SetLength(Result, M.Number(M.Left));
  for I := 0 to High(Result) do Result[I] := M.Int;
end;

{ What the browser says about frames, windows and ports. False if it is something else. }
function TakeOfFrames(Kind: TToPage; M: TMessageReader): Boolean;
var
  Frame, Source: TFrame;
  Place: TPlace;
  Request: TFetchRequest;
  Answer: TFetched;
  Number, Port: Int64;
  Text, Origin, Wanted: UnicodeString;
  Bytes: RawByteString;
  Ports: TPortNumbers;
  X, Y: Double;
  Steps_: LongInt;
  Flag: Boolean;
  NavigationKind: TNavigationKind;
  Url: TGURL;
begin
  Result := (Kind = TToPage.kTakeAnswer) or (Kind >= TToPage.kHello);
  if not Result then Exit;
  Number := 0;
  if Kind <> TToPage.kTree then Number := M.Int;
  case Kind of
    TToPage.kHello:
      begin
        LastFrameId := Number shl 32;
        Exit;
      end;
    TToPage.kTree:
      begin
        TakeTree(M);
        Exit;
      end;
    TToPage.kPortHasCome:
      begin
        Bytes := M.Bytes;
        PortHasCome(Number, Bytes, ReadPorts(M));
        Exit;
      end;
    TToPage.kPortClosed:
      begin
        PortWasClosed(Number);
        Exit;
      end;
    TToPage.kLeaveFrame: Inc(Leaves);
  end;
  Frame := FrameOfId(Number);
  if Kind = TToPage.kPosted then
  begin
    Source := FrameOfId(M.Int);
    Origin := M.Text;
    Wanted := M.Text;
    Bytes := M.Bytes;
    Ports := ReadPorts(M);
    if (Frame <> nil) and not Frame.IsRemote then PostHasCome(Frame, Source, Origin, Wanted, Bytes, Ports)
    else
      for Port in Ports do ClosePortElsewhere(Port);
    Exit;
  end;
  { it has been taken out meanwhile }
  if Frame = nil then Exit;
  case Kind of
    TToPage.kTakeAnswer:
      begin
        Request := ReadRequest(M);
        Answer := ReadAnswer(M);
        NavigationKind := TNavigationKind.kReplace;
        { a tab sees to its history itself, but that of a frame is in the page around it }
        if (Frame.Parent <> nil) and (Request.Kind in [Ord(TNavigationKind.kPush),
          Ord(TNavigationKind.kLink), Ord(TNavigationKind.kForm)]) then
          NavigationKind := TNavigationKind.kPush;
        Frame.ShowAnswer(Request, Answer, SandboxOfNumber(Request.Sandbox), NavigationKind);
      end;
    TToPage.kOpenPart:
      begin
        if (Loop.Obj.Find(Frame.Id) <> nil) or (Frame.Parent = nil) or not Frame.Parent.IsRemote then Exit;
        Place := Loop.Obj.Add(Frame);
        Place.IsPart := True;
        Place.IsShown := M.Flag;
        Frame.Top.IsHidden := not Place.IsShown;
        SetView(Place, ReadView(M));
      end;
    TToPage.kClosePart:
      begin
        Frame.Detach;
        DropPlace(Frame);
        SaveStorage(True);
      end;
    TToPage.kDropTree:
      if Frame.IsRemote then Frame.Detach;
    TToPage.kLeaveFrame:
      begin
        Frame.MakeRemote;
        DropPlace(Frame);
        { there is a hole now where it was }
        for Place in Loop.Obj.Places do Place.Widget.Invalidate;
      end;
    TToPage.kPartLoaded:
      begin
        { it may have read something new by itself, and then the event comes once more }
        Frame.RemoteIsLoading;
        Frame.RemoteIsLoaded;
      end;
    TToPage.kSetSeen:
      begin
        Frame.Seen := TRectF.Create(ReadRect(M));
        if not Frame.IsRemote then RequestFrame(Frame.Window);
      end;
    TToPage.kFocusIs:
      begin
        LastFocus := Number;
        SetFocusedWindow(Frame.Window);
      end;
    TToPage.kTab:
      begin
        Flag := M.Flag;
        if M.Flag then
        begin
          if Frame.IsRemote then Exit;
          SetFocusedWindow(Frame.Window);
          AdvanceFocus(Frame, Flag);
        end
        else if Frame.Owner <> nil then AdvanceFocusFrom(Frame.Owner, Flag);
      end;
    TToPage.kScrollAround:
      begin
        X := M.Real;
        Y := M.Real;
        Steps_ := M.Number(Ord(High(TPersonScrolls)));
        if Frame.Owner <> nil then ScrollFrom(Frame.Owner, X, Y, TPersonScrolls(Steps_));
      end;
    TToPage.kPlaceElsewhere:
      begin
        Number := M.Int;
        Text := M.Text;
        Frame.PlaceIsElsewhere(Number, GURL(Text), M.Flag);
      end;
    TToPage.kShowPlace:
      begin
        Number := M.Int;
        Text := M.Text;
        if not Frame.GoToPlace(Number) then Frame.Navigate(GURL(Text), TNavigationKind.kReplace);
      end;
    TToPage.kTraverseFrom:
      begin
        Steps_ := M.Small;
        Frame.Traverse(Steps_, M.Flag);
      end;
    TToPage.kGoToHash:
      begin
        Url := ReadUrl(M);
        if not Frame.IsRemote then Frame.Navigate(Url);
      end;
  end;
end;

{ --- what Blink says about them --- }

procedure ClaimFrame(Frame: TFrame);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kClaim);
  M.Int(Frame.Id);
  M.Int(Leaves);
  Channel.Send(M);
end;

procedure TellPartIsLoaded(Frame: TFrame);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kPartIsLoaded);
  M.Int(Frame.Id);
  Channel.Send(M);
end;

procedure TellPlace(Frame: TFrame; Key: Int64; const Url: TGURL; IsNew: Boolean);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kPlaceMade);
  M.Int(Frame.Id);
  M.Int(Key);
  M.Text(UTF8Decode(Url.Spec));
  M.Flag(IsNew);
  Channel.Send(M);
end;

procedure TraverseElsewhere(Frame: TFrame; Delta: LongInt; IsHeld: Boolean);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kTraverseGoes);
  M.Int(Frame.Id);
  M.Int(Delta);
  M.Flag(IsHeld);
  Channel.Send(M);
end;

procedure GoToPlaceElsewhere(Frame: TFrame; Key: Int64; const Url: TGURL);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kGoToPlace);
  M.Int(Frame.Id);
  M.Int(Key);
  M.Text(UTF8Decode(Url.Spec));
  Channel.Send(M);
end;

procedure WritePorts(M: TMessageWriter; const Ports: TPortNumbers);
var
  Port: Int64;
begin
  M.Int(Length(Ports));
  for Port in Ports do M.Int(Port);
end;

procedure PostElsewhere(Target, Source: TFrame; const Origin, Wanted: UnicodeString; const Bytes: RawByteString;
  const Ports: TPortNumbers);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kPost);
  M.Int(Target.Id);
  M.Int(Source.Id);
  M.Text(Origin);
  M.Text(Wanted);
  M.Bytes(Bytes);
  WritePorts(M, Ports);
  Channel.Send(M);
end;

procedure SendToPortElsewhere(Number: Int64; const Bytes: RawByteString; const Ports: TPortNumbers);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kPortPost);
  M.Int(Number);
  M.Bytes(Bytes);
  WritePorts(M, Ports);
  Channel.Send(M);
end;

procedure TellTab(Frame: TFrame; IsForward, IsInto: Boolean);
var
  M: TMessageWriter;
begin
  { where the focus goes now only the other process knows }
  M := NewMessage(TFromPage.kTabGoes);
  M.Int(Frame.Id);
  M.Flag(IsForward);
  M.Flag(IsInto);
  Channel.Send(M);
end;

procedure TabEntersElsewhere(Frame: TFrame; IsForward: Boolean);
begin
  TellFocus;
  TellTab(Frame, IsForward, True);
end;

procedure TabLeavesElsewhere(Frame: TFrame; IsForward: Boolean);
begin
  TellTab(Frame, IsForward, False);
end;

procedure ScrollElsewhere(Frame: TFrame; DeltaX, DeltaY: Double; Way: TPersonScrolls);
var
  M: TMessageWriter;
begin
  M := NewMessage(TFromPage.kScrollGoes);
  M.Int(Frame.Id);
  M.Real(DeltaX);
  M.Real(DeltaY);
  M.Int(Ord(Way));
  Channel.Send(M);
end;

procedure TakeMessage(M: TMessageReader);
var
  Kind: TToPage;
  Place: TPlace;
  Frame: TFrame;
  Request: TFetchRequest;
  Answer: TFetched;
  Places: TSavedPlaces;
  Url: TGURL;
  Text: UnicodeString;
  Way: TFindWay;
  Index, Count, Error: LongInt;
  Number: Int64;
  Flag: Boolean;
  W: TMessageWriter;
begin
  Kind := KindToPage(M);
  case Kind of
    TToPage.kFinish:
      begin
        SaveStorage(True);
        Channel.Send(NewMessage(TFromPage.kFinished));
        Exit;
      end;
    TToPage.kForget:
      begin
        Forget(M.Number(2));
        Exit;
      end;
    TToPage.kForgetStorage:
      begin
        ClearLocalStorage;
        Exit;
      end;
    TToPage.kChosen, TToPage.kFiles:
      begin
        Number := M.Int;
        Choose(Number, M);
        Exit;
      end;
    TToPage.kOpenFrame:
      begin
        Number := M.Int;
        Frame := NewPage;
        Frame.Id := Number;
        Place := Loop.Obj.Add(Frame);
        Frame.IsHidden := not M.Flag;
        Frame.IsOfScript := M.Flag;
        SetView(Place, ReadView(M));
        Place.IsShown := not Frame.IsHidden;
        Exit;
      end;
  end;
  if TakeOfFrames(Kind, M) then Exit;
  Place := Loop.Obj.Find(M.Int);
  { it was closed, and the browser had not heard of that yet }
  if Place = nil then Exit;
  Frame := Place.Frame;
  case Kind of
    TToPage.kNavigate:
      begin
        Url := ReadUrl(M);
        Request := TFetchRequest.Get(Url);
        if not M.Flag then
        begin
          { a page has written this address, but nobody knows any more which one }
          Request.Asker.IsPage := True;
          Request.Asker.Initiator := TGURL.Create(SV('data:,'));
          Request.Origin := 'null';
        end;
        Frame.Navigate(Request, TNavigationKind.kPush, nil);
      end;
    TToPage.kRestore:
      begin
        Places := ReadPlaces(M);
        Index := M.Small;
        Error := M.Small;
        Frame.RestorePlaces(Places, Index, Error);
      end;
    TToPage.kSetView: SetView(Place, ReadView(M));
    TToPage.kSetShown:
      begin
        Flag := M.Flag;
        Place.IsShown := Flag;
        { pages ask the outermost one whether somebody sees them }
        if Place.IsPart then Frame.Top.IsHidden := not Flag;
        if Flag then
        begin
          Place.Widget.Invalidate;
          WindowWidth := Place.View.Width;
          WindowHeight := Place.View.Height;
        end
        else
        begin
          { how far it is scrolled is in there }
          if not Place.IsPart and not Frame.IsParked and not Frame.Window.IsInitial then Place.TellHistory;
        end;
        Frame.SetHidden(not Flag);
      end;
    TToPage.kSetFocus:
      begin
        HasFocus := M.Flag;
        if HasFocus and not Frame.IsClosed and not Place.IsPart and ((FocusedWindow = nil) or
          (PlaceOf(FocusedWindow) <> Place)) then
          SetFocusedWindow(Frame.Window);
        if HasFocus then ShowCaret;
      end;
    TToPage.kReleaseMouse: Place.Widget.ReleaseMouse;
    TToPage.kTraverse: Frame.Traverse(M.Small);
    TToPage.kReload: Frame.Reload;
    TToPage.kStop:
      begin
        Frame.StopLoading;
        Frame.Window.AbortLoads;
      end;
    TToPage.kWantToLeave:
      begin
        Flag := not Frame.WarnOfEnd;
        W := NewMessage(TFromPage.kMayLeave);
        W.Int(Place.Id);
        W.Flag(Flag);
        Channel.Send(W);
      end;
    TToPage.kCloseFrame:
      begin
        Frame.Detach;
        { what it has stored in its last moment }
        SaveStorage(True);
      end;
    TToPage.kPark:
      begin
        Frame.Park(M.Small);
        Place.IsShown := False;
        SaveStorage(True);
        Place.TellHistory;
      end;
    TToPage.kReturn:
      begin
        RefreshSession(Frame);
        Frame.Unpark(M.Small);
        { The browser waits to hear that the page is there. If it has rested only for a moment, nothing about it is
          new, but that has to be said all the same. }
        Place.WasSent := False;
      end;
    TToPage.kSetAround:
      begin
        Frame.PlacesBefore := M.Number(100000);
        Frame.PlacesAfter := M.Number(100000);
      end;
    TToPage.kCommand: Obey(Place, M.Text);
    TToPage.kFind:
      begin
        Text := M.Text;
        Way := TFindWay(M.Number(Ord(High(TFindWay))));
        FindText(Frame.Window, Text, Way, Index, Count);
        W := NewMessage(TFromPage.kFound);
        W.Int(Place.Id);
        W.Int(Index);
        W.Int(Count);
        Channel.Send(W);
      end;
    TToPage.kGiveUp: Frame.GiveUp(M.Small);
  end;
end;

procedure HandleEvent(Frame, Number: Int64; const Event: TWindowEvent);
var
  Place: TPlace;
  M: TMessageWriter;
begin
  Place := Loop.Obj.Find(Frame);
  if Place = nil then Exit;
  if Event.Kind in [kKeyDown, kKeyUp, kMouseDown] then ShowCaret;
  Place.Widget.Handle(Event, 0, 0);
  if Event.Kind in [kKeyDown, kKeyUp] then Exit;
  if (Place.Widget.Forwarded = nil) and not Place.WasOver then Exit;
  Place.WasOver := Place.Widget.Forwarded <> nil;
  M := NewMessage(TFromPage.kOver);
  M.Int(Frame);
  M.Int(Number);
  if Place.WasOver then M.Int(Place.Widget.Forwarded.Id) else M.Int(0);
  Channel.Send(M);
end;

{ --- the caret, and drawing --- }

function HasCaret: Boolean;
var
  Window: TDOMWindow;
begin
  Result := False;
  if not HasFocus then Exit;
  { it may be in a frame within the page }
  Window := FocusedWindow;
  Result := (PlaceOf(Window) <> nil) and PlaceOf(Window).IsShown and not Window.Frame.IsRemote and
    (Window.Document <> nil) and (Window.Document.FocusedElement <> nil) and
    ShowsCaret(Window.Document.FocusedElement);
end;

{ shows it and begins to count again }
procedure ShowCaret;
begin
  if IsCaretHidden and HasCaret then PlaceOf(FocusedWindow).Widget.Invalidate;
  IsCaretHidden := False;
  NextBlink := PlatformMicros + kBlink;
end;

{ On and off, but not on a computer that has enough to do with drawing already. }
procedure BlinkCaret;
begin
  if not HasCaret then
  begin
    { no caret is drawn in a page without the keyboard }
    IsCaretHidden := not HasFocus;
    NextBlink := 0;
    Exit;
  end;
  if NextBlink = 0 then
  begin
    IsCaretHidden := False;
    NextBlink := PlatformMicros + kBlink;
  end;
  if PlatformMicros < NextBlink then Exit;
  NextBlink := PlatformMicros + kBlink;
  if PaintTook > kBlink div 10 then
  begin
    if not IsCaretHidden then Exit;
    IsCaretHidden := False;
  end
  else IsCaretHidden := not IsCaretHidden;
  PlaceOf(FocusedWindow).Widget.Invalidate;
end;

{ the next one that has something new to be seen, or nil }
function NextToPaint: TPlace;
var
  I, Index: LongInt;
begin
  for I := 1 to Length(Loop.Obj.Places) do
  begin
    Index := (Loop.Obj.LastPainted + I) mod Length(Loop.Obj.Places);
    Result := Loop.Obj.Places[Index];
    if Result.WantsPaint then Exit;
  end;
  Result := nil;
end;

function TimeToPaint: Int64;
begin
  if not MayPaint or (NextToPaint = nil) then Exit(-1);
  Result := Max(0, NextPaint - PlatformMicros);
end;

procedure Paint;
var
  Place: TPlace;
  Target: TSkPixmap;
  M: TMessageWriter;
  Start: Int64;
  X, Y, I: LongInt;
  Ratio: Double;
  Area: TRect;
const
  { so much is painted around what can be seen of a part, so that it need not be painted each time it is scrolled }
  kMargin = 200;
begin
  Place := NextToPaint;
  for I := 0 to High(Loop.Obj.Places) do
    if Loop.Obj.Places[I] = Place then Loop.Obj.LastPainted := I;
  Target := Default(TSkPixmap);
  Target.Width := Place.View.ScreenWidth;
  Target.Height := Place.View.ScreenHeight;
  X := 0;
  Y := 0;
  if Place.IsPart then
  begin
    Area := ToEnclosingRect(Place.Frame.Seen);
    Area := TRect.Create(Area.X - kMargin, Area.Y - kMargin, Area.Width + 2 * kMargin, Area.Height + 2 * kMargin);
    Area.Intersect(TRect.Create(0, 0, Place.Frame.Width, Place.Frame.Height));
    Place.Painted := Area;
    Ratio := Place.Frame.PixelRatio;
    X := Floor(Area.X * Ratio);
    Y := Floor(Area.Y * Ratio);
    Target.Width := Min(Target.Width, Ceil((Area.X + Area.Width) * Ratio)) - X;
    Target.Height := Min(Target.Height, Ceil((Area.Y + Area.Height) * Ratio)) - Y;
  end;
  if (Target.Width <= 0) or (Target.Height <= 0) then
  begin
    NextPaint := PlatformMicros + kFrame;
    Exit;
  end;
  Target.RowBytes := Target.Width * 4;
  { a larger window than anybody has: the lower part of it stays empty }
  if Int64(Target.RowBytes) * Target.Height > Int64(SharedSize) then Target.Height := SharedSize div Target.RowBytes;
  Target.Pixels := Shared;
  Target.Format := kSkN32;
  Target.IsOpaque := True;
  Start := PlatformMicros;
  Place.Widget.Paint(Target, X, Y);
  MayPaint := False;
  M := NewMessage(TFromPage.kPainted);
  M.Int(Place.Id);
  M.Int(X);
  M.Int(Y);
  M.Int(Target.Width);
  M.Int(Target.Height);
  WriteHoles(M, Place.Widget.Holes, Shared, PtrUInt(Target.RowBytes) * PtrUInt(Target.Height), SharedSize);
  Channel.Send(M);
  PaintTook := PlatformMicros - Start;
  { only now is it known how large the frames in it are }
  if Place.Frame.Children <> nil then Place.TellFrames;
  NextPaint := Start + kFrame;
  { what takes long is not done all the time while a page is still being read }
  if Place.Frame.Window.Stage < TLoadStage.kLoaded then Inc(NextPaint, 3 * PaintTook);
end;

{ --- telling the browser how all is --- }

{ True if something was new }
function TellStates: Boolean;
var
  Place: TPlace;
  State: TPageState;
  M: TMessageWriter;
begin
  Result := False;
  StatesAt := PlatformMicros;
  for Place in Loop.Obj.Places do
  begin
    if not Place.IsPart then Place.FindIcon;
    Place.TellFrames;
    State := Place.State;
    if Place.WasSent and (State = Place.Sent) then Continue;
    Result := True;
    if (State.HistoryCount <> Place.Sent.HistoryCount) or (State.HistoryIndex <> Place.Sent.HistoryIndex) or
      (State.Address <> Place.Sent.Address) or (State.Pushes <> Place.Sent.Pushes) then Place.HasHistory := False;
    Place.Sent := State;
    Place.WasSent := True;
    M := NewMessage(TFromPage.kState);
    M.Int(Place.Id);
    WriteState(M, State);
    Channel.Send(M);
    { of a page that is there }
    if not Place.IsPart and not Place.HasHistory and State.HasPage and not State.IsLoading then Place.TellHistory;
  end;
end;

procedure TellLook;
var
  Place: TPlace;
  Link, Image: UnicodeString;
  Cursor: TWindowCursor;
  M: TMessageWriter;
begin
  for Place in Loop.Obj.Places do
  begin
    if not Place.IsShown or Place.Frame.IsRemote then Continue;
    Cursor := Place.Widget.Cursor;
    LookAround(Place.Widget.ElementUnderMouse, Link, Image);
    if (Cursor = Place.Cursor) and (Link = Place.Link) then Continue;
    Place.Cursor := Cursor;
    Place.Link := Link;
    M := NewMessage(TFromPage.kLook);
    M.Int(Place.Id);
    M.Int(Ord(Cursor));
    M.Text(Link);
    Channel.Send(M);
  end;
end;

{ Another frame has the keyboard than the browser knows. }
procedure TellFocus;
var
  Window: TDOMWindow;
  Place: TPlace;
  M: TMessageWriter;
begin
  Window := FocusedWindow;
  Place := PlaceOf(Window);
  if (Place = nil) or not Place.IsShown or (Window.Frame.Id = LastFocus) then Exit;
  LastFocus := Window.Frame.Id;
  M := NewMessage(TFromPage.kFocused);
  M.Int(LastFocus);
  Channel.Send(M);
end;

{ --- the loop --- }

procedure TStepTask.Run;
var
  M: TMessageReader;
  Event: TWindowEvent;
  Frame, Number: Int64;
  Start: Int64;
begin
  HasTask := False;
  Start := PlatformMicros;
  while (Messages <> nil) and (PlatformMicros - Start < kLongEnough) do
  begin
    { what it brings may take long, and wait for the browser, so that more is put into the list meanwhile }
    M := Messages[0].Reader;
    Frame := Messages[0].Frame;
    Number := Messages[0].Number;
    Event := Messages[0].Event;
    Delete(Messages, 0, 1);
    if M = nil then HandleEvent(Frame, Number, Event) else TakeMessage(M);
    M.Free;
  end;
  LookForFrames;
  BlinkCaret;
  TellStates;
  if TimeToPaint = 0 then Paint;
  TellLook;
  TellFocus;
  SaveStorage(False);
end;

{ in how many microseconds a TStepTask has something to do. -1: nothing before something else happens }
function TimeToStep: Int64;

  procedure WaitUntil(Time: Int64);
  var
    Left: Int64;
  begin
    Left := Max(0, Time - PlatformMicros);
    if (Result < 0) or (Left < Result) then Result := Left;
  end;

var
  Place: TPlace;
begin
  if Messages <> nil then Exit(0);
  Result := TimeToPaint;
  if Result = 0 then Exit;
  if NextBlink <> 0 then WaitUntil(NextBlink);
  if HasLocalStorageChanges or HasSessionChanges then
    if StoreSince = 0 then WaitUntil(PlatformMicros + kStoreAfter) else WaitUntil(StoreSince + kStoreAfter);
  { something that the browser should know }
  for Place in Loop.Obj.Places do
    if Place.Frame.IsClosed or not Place.WasSent or not (Place.State = Place.Sent) or
      not Place.IsPart and (Place.IconOf <> Place.Frame.Window) and
        (Place.Frame.Window.Stage >= TLoadStage.kWaiting) then
      WaitUntil(StatesAt + kStateEvery);
end;

{ Waits for the browser, and for the time of the next task. This also runs while a script waits for something; what the
  browser says meanwhile is kept until that is over. }
procedure WaitForBrowser(Micros: Int64);
var
  Left: Int64;
begin
  Pump;
  Left := TimeToStep;
  if not HasTask and (Left >= 0) and ((Micros < 0) or (Left < Micros)) then Micros := Left;
  { an answer that has come meanwhile }
  for Left := 0 to High(Steps) do
    if Steps[Left].HasCome then Micros := 0;
  { a good moment to clean up the memory, if no task waits for what this brings }
  if ((Micros < 0) or (Micros >= kEnoughToCollect)) and (TasksRunning = 0) and CollectBothWhenIdle then Micros := 0;
  if Micros <> 0 then Channel.Wait(Micros);
  Pump;
  AdvanceFetches;
  ReleaseSocketsOfClosedPages;
  if HasTask or (TimeToStep <> 0) then Exit;
  HasTask := True;
  PostTask(TStepTask.Create);
end;

{ Something may come from the browser at any time. }
function AlwaysBusy: Boolean;
begin
  Result := True;
end;

procedure RunPageProcess;
var
  Socket: TPlatformSocket;
  M: TMessageWriter;
  Why: RawByteString;
  Ignored: Int64;
begin
  if not PlatformJoinParent(Socket, Shared, SharedSize) then Halt(1);
  Channel := TPageChannel.Create(Socket);
  { All that needs files comes first. There is nothing here yet that has come from others. }
  InitializeCore;
  FindSystemFonts;
  PlatformRandom(@Ignored, SizeOf(Ignored));
  Why := PlatformGiveUpRights;
  M := NewMessage(TFromPage.kReady);
  M.Bytes(Why);
  Channel.Send(M);
  if Why <> '' then
  begin
    while Channel.WantsToSend and not Channel.HasEnded do Channel.Wait(-1);
    Halt(1);
  end;
  Loop.Obj := TPageLoop.Create;
  ErrorPage := MakeErrorPage;
  ShowsScrollbars := True;
  PersonScrollsSmoothly := True;
  ReadClipboard := TextOfClipboard;
  WriteClipboard := SetTextOfClipboard;
  OpensList := OpenList;
  OpensPicker := OpenPicker;
  OpensMenu := OpenMenu;
  Tell := TellAll;
  AsksToStay := AskToStay;
  KeepDownload := SaveFile;
  GoesBeyond := GoBeyond;
  FrameIsTaken := ClaimFrame;
  PartIsLoaded := TellPartIsLoaded;
  PlaceIsMade := TellPlace;
  TraversesElsewhere := TraverseElsewhere;
  GoesToPlace := GoToPlaceElsewhere;
  PostsElsewhere := PostElsewhere;
  SendsToPort := SendToPortElsewhere;
  ClosesPort := ClosePortElsewhere;
  TabEnters := TabEntersElsewhere;
  TabLeaves := TabLeavesElsewhere;
  ScrollLeaves := ScrollElsewhere;
  OnFetchElsewhere := FetchElsewhere;
  OnCookiesForScript := CookiesOfBrowser;
  OnTakeCookieOfScript := CookieToBrowser;
  OnOpenWebSocket := OpenSocket;
  OnReadFontFile := ReadFontOfBrowser;
  LoadLocalArea := LoadLocal;
  LoadSessionArea := LoadSession;
  OnIsNetworkBusy := AlwaysBusy;
  OnWaitForNetwork := WaitForBrowser;
  while True do RunTask;
end;

procedure RunIfPageProcess;
begin
  if (ParamCount > 0) and (ParamStr(1) = kRoleOfPage) then RunPageProcess;
end;

end.
