{ blink.local_frame - what shows a page: the window that scripts have, the document in it, the frames that are in that
  document, and how one page follows another. After Chromium 150's third_party/blink/renderer/core/frame/local_frame.*,
  local_dom_window.*, core/loader/document_loader.*, frame_loader.*, core/dom/document.* and the HTML standard.
  Copyright 1998-2009 Apple Inc. and others, 2006-2009 Google Inc., The Chromium Authors. Pascal version copyright (c)
  2026 telperion2025. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - All frames are in one program and on one thread. A page of another origin is as open to scripts as one of the same.
  - An address is asked for at once, and what it leads to is read in a task. }
unit blink.local_frame;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, url.gurl, blink.heap, blink.event_loop, blink.fetcher, blink.script_wrappable, blink.v8_binding,
  blink.event, blink.dom, blink.dom_origin, blink.html_document_parser, blink.session_history;

type
  TFrame = class;
  TDOMWindow = class;

  TReadyState = (kLoading, kInteractive, kComplete);

  { how far a page is }
  TLoadStage = (
    { it is read }
    kReading,
    { scripts that wait for its end run }
    kDeferred,
    { it has all that DOMContentLoaded waits for }
    kContentLoading,
    { waits for pictures and the like }
    kWaiting,
    { has all, and will hear so }
    kLoadEvent,
    kLoaded);

  TWindowTask = procedure(Window: TDOMWindow);

  { the global object of a page }
  { what a sandbox forbids }
  TSandboxFlag = (kNavigation, kPlugins, kOrigin, kScripts, kForms, kPopups, kPopupsStay, kTopNavigation,
    kTopNavigationIfActive, kPointerLock, kOrientationLock, kModals, kPresentation, kDownloads, kDocumentDomain);
  TSandbox = set of TSandboxFlag;

  TDOMWindow = class(TEventTarget)
  private
    FNames: array of UnicodeString;
    FLoads: array of TTask;
    FSecurity: TDOMOrigin;
    FObjects: array of TScriptWrappable;
    function GetPart(const Name: UnicodeString): TScriptWrappable;
    procedure SetPart(const Name: UnicodeString; Value: TScriptWrappable);
    procedure GoOn;
    function KeepsItsPlace: Boolean;
    procedure ContentLoadedTask;
    procedure LoadTask;
    function GetSecurity: TDOMOrigin;
  public
    Realm: TRealm;
    { which shows it. nil if it shows another one by now }
    Frame: TFrame;
    Document: TDocument;
    { nil once all is read }
    Parser: THTMLDocumentParser;
    ReadyState: TReadyState;
    Stage: TLoadStage;
    { the events load and pageshow have been }
    IsLoadDone: Boolean;
    { the event pagereveal has been }
    IsRevealed: Boolean;
    { nobody sees it, but it is kept for when somebody comes back: nothing runs in it. What was to run }
    IsKept: Boolean;
    Held: array of TTask;
    { somebody has come back to it }
    IsRestored: Boolean;
    { how many frames it has ever had }
    FrameCount: LongInt;
    { how many things there are that the event load waits for }
    Blockers: LongInt;
    { of scripts that must not write into the document }
    IgnoredWrites: LongInt;
    { the empty page that a frame has at first }
    IsInitial: Boolean;
    { the page is about to go }
    IsUnloading: Boolean;
    { it is being told that }
    IsLeaving: Boolean;
    { a script has stopped the reading }
    IsStopped: Boolean;
    { it hears beforeunload, and may not go elsewhere meanwhile }
    IsWarned: Boolean;
    { of the origin, as it is written. 'null' if it has none }
    Origin: UnicodeString;
    Referrer: UnicodeString;
    { what it must not do }
    Sandbox: TSandbox;
    { LoopTime when the person did something in it that counts for what comes next, or 0; and whether there was ever
      something }
    ActiveAt: Int64;
    WasActive: Boolean;
    { how much others are told of its address: a word, or '' }
    ReferrerPolicy: RawByteString;
    { what its answer said of keeping it }
    CacheControl: RawByteString;
    { another page comes by itself, this many milliseconds after the event load. Below 0: none }
    RefreshDelay: Double;
    RefreshUrl: TGURL;
    { LoopTime when it began }
    StartTime: Int64;
    { what is there once for a window: navigator, history and the like. nil if nobody has asked }
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function IsWindow: Boolean; override;
    function EventRealm: TRealm; override;
    function CompileHandler(Listener: TEventListener): TTagged; override;
    procedure ListenersChanged(const EventType: UnicodeString); override;
    { what a header Refresh or <meta http-equiv=refresh> says }
    procedure Refresh(const Text: UnicodeString);
    procedure StartRefresh;
    { one more or one less for the event load to wait for }
    { whose it is, for more than one window with the same page of nobody }
    property Security: TDOMOrigin read GetSecurity write FSecurity;
    { it can be aborted while it is posted }
    procedure NoteLoad(Task: TTask);
    procedure AbortLoads;
    procedure AddBlocker;
    procedure RemoveBlocker;
    procedure SetReadyState(Value: TReadyState);
    { the parser is done, or document.close was called }
    procedure ReadingDone;
    { a script that waits for the end of the page has run }
    procedure DeferredDone;
    { its frame shows it, so tasks of it should run }
    function IsShown: Boolean; virtual;
    { is it not, so that this task may not run? If it is kept, the task runs when somebody comes back }
    function Holds(Task: TTask): Boolean;
    { of a worker: tells the one that made it about an error. False if there is none }
    function PassError(Event: TEvent): Boolean; virtual;
    { milliseconds since it began }
    function Now: Double;
    function MayRunScripts: Boolean;
    { its origin is that of no other }
    function IsNobodys: Boolean;
    { P is called later, if the page is still there }
    procedure Post(P: TWindowTask; Delay: Double = 0);
    property Parts[const Name: UnicodeString]: TScriptWrappable read GetPart write SetPart;
  end;

  TNavigationKind = (
    { a place of its own, unless the page is still loaded }
    kPush,
    { by the link or the form of a person }
    kLink, kForm,
    kReplace, kReload, kTraverse);

  { a place for a page: the window of the browser, or a part of another page }
  TFrame = class(TGarbageCollected)
  private
    FNavigation: TTask;
    FKeys: array of record
      Origin: UnicodeString;
      IsKeyed: Boolean;
    end;
    procedure Commit(const Url: TGURL; const Answer: TFetched; NavigateTask: TTask);
    procedure NewWindow(const Url: TGURL; IsReused: Boolean);
    { Url is that of another document, or, if Source is the one from before, of another place in it }
    procedure AddItem(const Url: TGURL; State: TTagged; Kind: TNavigationKind; Source: TGarbageCollected);
    procedure GoTo_(AItem: THistoryItem; Kind: TNavigationKind);
    { may the page stay as it is, for when somebody comes back? }
    function MayBeKept: Boolean;
    procedure Keep;
    procedure Revive(AItem: THistoryItem);
    function Path: THistoryPath;
    { is it about to take the place of what there is? }
    function IsReplacing(const Url: TGURL; Kind: TNavigationKind; Source: TDOMWindow): Boolean;
    function IsKeyed(const Origin: UnicodeString; IsAsked: Boolean): Boolean;
  public
    Parent: TFrame;
    Children: array of TFrame;
    { the element that it is in, or nil }
    Owner: TElement;
    { which opened it with window.open }
    Opener: TFrame;
    Name: UnicodeString;
    { what the pages that come into it must not do, because of its element or its opener }
    Sandbox: TSandbox;
    { it is only read once it is nearly seen. The page around it does not wait for it then }
    IsLazy, IsLate: Boolean;
    { never nil }
    Window: TDOMWindow;
    { the global object that all its pages have for others }
    Proxy: TTagged;
    IsClosed: Boolean;
    { close was called, and it goes soon }
    IsClosing: Boolean;
    { a script or a link has opened it, so a script may close it }
    IsOfScript: Boolean;
    { of a page of its own that a script has opened: how large its window is, and where. No Width: as all others }
    Width, Height, ScreenX, ScreenY: LongInt;
    { with nothing around the page }
    IsPopup: Boolean;
    { those with the same number can find each other. Of a page without a parent }
    Group: LongInt;
    { of the topmost: where one can go back to }
    History: TSessionHistory;
    { what it shows, and by what it is known in the page around it }
    Item: THistoryItem;
    Key: UnicodeString;
    { what it showed when that page was left. Its first navigation leads there }
    Restores: THistoryItem;
    { it begins with about:blank }
    constructor Create(AParent: TFrame; AOwner: TElement; const AName: UnicodeString; const BaseUrl: UnicodeString =
      '');
    procedure Trace(Visitor: TVisitor); override;
    function Top: TFrame;
    procedure Navigate(const Url: TGURL; Kind: TNavigationKind = TNavigationKind.kPush; Source: TDOMWindow = nil);
      overload;
    procedure Navigate(const Request: TFetchRequest; Kind: TNavigationKind; Source: TDOMWindow); overload;
    { of srcdoc }
    procedure NavigateToText(const Text: UnicodeString; Source: TDOMWindow; Kind: TNavigationKind);
    procedure StopLoading;
    { back or forward }
    procedure Traverse(Delta: LongInt);
    procedure Reload;
    { changes the address and keeps the page }
    procedure SetUrl(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
    { what pushState does: nobody hears of it }
    procedure SetState(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
    { the page hears that it is about to go. True if it is gone already }
    function WarnOfEnd: Boolean;
    { it is taken out }
    procedure Detach;
    { a frame that is within the page, by its name }
    function FindBelow(const AName: UnicodeString): TFrame;
    { what target="..." means. nil: a new one }
    { it forgets who has opened it }
    procedure LeaveGroup;
    function FindByName(const AName: UnicodeString): TFrame;
    { it, with one like this in place of its own }
    procedure WriteAnew;
    property Navigation: TTask read FNavigation;
  end;

  TPages = class(TGarbageCollected)
  public
    Frames: array of TFrame;
    procedure Trace(Visitor: TVisitor); override;
  end;

var
  { all that are in no other }
  Pages: TPersistent<TPages>;
  { of the scripts of a page that wait for its end: runs the next ones. False if there are no more }
  RunDeferred: function(Window: TDOMWindow): Boolean;
  { of javascript: addresses. False if it has no text }
  RunScriptUrl: function(Window: TDOMWindow; const Text: UnicodeString; out Answer: UnicodeString): Boolean;
  { the text of a page that no parser reads: pictures and the like. nil for the ordinary }
  WindowIsMade: procedure(Window: TDOMWindow);
  { the event load of a page has been }
  PageIsLoaded: procedure(Window: TDOMWindow);
  { of navigator, location and the like; nil if Obj is nothing like that }
  RealmOfOther: function(Obj: TScriptWrappable): TRealm;
  { goes to the part of the page that its address has behind #. IsAgain: only if it is still where it went before }
  FragmentChanged: procedure(Window: TDOMWindow; IsAgain: Boolean);
  { notes how far the page is scrolled, and scrolls it there again }
  SaveScroll, RestoreScroll: procedure(Window: TDOMWindow; Item: THistoryItem);
  { somebody waits for what happens when it is shown }
  WantsFrame: procedure(Window: TDOMWindow);
  { somebody wants to hear when its size changes }
  ListensToSize: procedure(Window: TDOMWindow);

{ what an attribute or a header sandbox takes away }
function ParseSandbox(const Text: UnicodeString): TSandbox;
{ of the element of a frame }
function SandboxOf(Element: TElement): TSandbox;
{ may this one send another page into Target? }
function MayNavigate(Source: TDOMWindow; Target: TFrame): Boolean;
{ the person has pressed something in the window }
procedure Activate(Window: TDOMWindow);
{ that was not long ago }
function IsActive(Window: TDOMWindow): Boolean;
{ it counts only once }
procedure ConsumeActivation(Window: TDOMWindow);
function NewPage(const Name: UnicodeString = ''; Opener: TFrame = nil): TFrame;
{ of its document; nil if no window shows that }
function WindowOf(Node: TNode): TDOMWindow; inline;
function WindowOfRealm(Realm: TRealm): TDOMWindow; inline;
{ about: and the like are of the origin of the one that asked for them }
function OriginText(const Url: TGURL): UnicodeString;
{ the address that is told to others, or none }
function PageThatAsks(Window: TDOMWindow): TGURL;
{ asks for what an element needs, with what its attributes say about that }
function RequestOf(Element: TElement; const Url: TGURL): TFetchRequest;
{ the last word of a header Referrer-Policy that means something, or '' }
function TakePolicy(const Text: RawByteString): RawByteString;
{ empties the document of a window for document.open }
procedure OpenDocument(Window: TDOMWindow);
{ makes a document out of an answer, and begins to read it }
procedure ReadPage(Window: TDOMWindow; const Answer: TFetched);

procedure InitializeFrames;

var
  { of an object, which shows something else then }
  RefuseAnswer: function(Frame: TFrame; IsGood: Boolean): Boolean;
  { how many pages are just being told that they go. No window opens meanwhile }
  Farewells: LongInt;

implementation

uses
  v8.bootstrapper, v8.isolate, v8.roots, v8.js_objects, url.origin, base.strings.string_view, blink.idl,
  blink.atomic_string,
  blink.qualified_name, blink.html_tokenizer, blink.text_resource_decoder, blink.xml_document_parser, blink.reflection,
    SysUtils;

type
  TWindowMethodTask = class(TTask)
  public
    Window: TDOMWindow;
    Code: TWindowTask;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  { how a page was got, so that it can be had once more }
  TPageSource = class(TGarbageCollected)
  public
    Request: TFetchRequest;
    HasText: Boolean;
    Text, BaseUrl, Referrer, Origin: UnicodeString;
    Sandbox: TSandbox;
  end;

  TNavigateTask = class(TTask)
  public
    Frame: TFrame;
    { of a page that one comes back to }
    Item: THistoryItem;
    { whose event load waits for this }
    Outer: TDOMWindow;
    Request: TFetchRequest;
    Kind: TNavigationKind;
    HasText: Boolean;
    Text, BaseUrl, Referrer: UnicodeString;
    { of the page that asks, for one without an address of its own }
    Origin: UnicodeString;
    Security: TDOMOrigin;
    Sandbox: TSandbox;
    { what the frame had when this began }
    FrameSandbox: TSandbox;
    { a page without scripts has asked, and may not run one elsewhere }
    HasNoScripts: Boolean;
    { the answer that comes later }
    IsWaiting: Boolean;
    { the text is what a javascript: address gave }
    IsOfScript: Boolean;
    { the page has heard that it is about to go }
    HasWarned: Boolean;
    Late: TFetched;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
    procedure Done;
  end;

  THashTask = class(TTask)
  public
    Window: TDOMWindow;
    Old, New_: UnicodeString;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

  TTraverseTask = class(TTask)
  public
    Frame: TFrame;
    { the entry }
    Target: THistoryNode;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

function WindowOf(Node: TNode): TDOMWindow;
begin
  Result := TDOMWindow(Node.GetDocument.Window);
end;

function WindowOfRealm(Realm: TRealm): TDOMWindow;
begin
  Result := TDOMWindow(Realm.Window);
end;

{ --- tasks --- }

procedure TWindowMethodTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

procedure TWindowMethodTask.Run;
begin
  if not Window.Holds(Self) then
    Code(Window);
end;

{ what is kept of a page }
type
  TKeptPage = class(TGarbageCollected)
  public
    Window: TDOMWindow;
    Children: array of TFrame;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TKeptPage.Trace(Visitor: TVisitor);
var
  F: TFrame;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  for F in Children do
    Visitor.Trace(F);
end;

procedure TNavigateTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Frame);
  Visitor.Trace(Outer);
  Visitor.Trace(Item);
  Visitor.Trace(Security);
end;

procedure TNavigateTask.Done;
var
  W: TDOMWindow;
begin
  if Frame.FNavigation = Self then
    Frame.FNavigation := nil;
  if (Kind = TNavigationKind.kTraverse) and (Frame.Top.History <> nil) then
    Frame.Top.History.Pending := -1;
  W := Outer;
  Outer := nil;
  if W <> nil then
    W.RemoveBlocker;
end;

procedure THashTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

procedure THashTask.Run;
var
  E: TEvent;
begin
  if Window.Holds(Self) then
    Exit;
  E := TEvent.CreateOf(iHashChangeEvent, 'hashchange');
  E.Fields.PutText('oldURL', Old);
  E.Fields.PutText('newURL', New_);
  Window.DispatchEvent(E);
end;

procedure TTraverseTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Frame);
  Visitor.Trace(Target);
end;

{ --- TDOMWindow --- }

constructor TDOMWindow.Create;
begin
  Origin := 'null';
  StartTime := LoopTime;
  ReadyState := TReadyState.kLoading;
  RefreshDelay := -1;
end;

procedure TDOMWindow.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
  Visitor.Trace(FSecurity);
  Visitor.Trace(Frame);
  Visitor.Trace(Document);
  Visitor.Trace(Parser);
  for I := 0 to High(FObjects) do
    Visitor.Trace(FObjects[I]);
  for I := 0 to High(Held) do
    Visitor.Trace(Held[I]);
  for I := 0 to High(FLoads) do
    Visitor.Trace(FLoads[I]);
end;

function TDOMWindow.IdlInterface: LongInt;
begin
  Result := iWindow;
end;

procedure TDOMWindow.ListenersChanged(const EventType: UnicodeString);
begin
  inherited ListenersChanged(EventType);
  if (EventType = 'resize') and Assigned(ListensToSize) then
    ListensToSize(Self);
  if (EventType = 'pagereveal') and not IsRevealed and Assigned(WantsFrame) then
    WantsFrame(Self);
end;

function TDOMWindow.IsWindow: Boolean;
begin
  Result := True;
end;

function TDOMWindow.EventRealm: TRealm;
begin
  Result := Realm;
  if not IsShown then
    Result := nil;
end;

function TDOMWindow.CompileHandler(Listener: TEventListener): TTagged;
begin
  Result := NullValue;
  if Assigned(CompileAttribute) and MayRunScripts then
    Result := CompileAttribute(Self, Listener);
end;

function TDOMWindow.GetPart(const Name: UnicodeString): TScriptWrappable;
var
  I: LongInt;
begin
  for I := 0 to High(FNames) do
    if FNames[I] = Name then
      Exit(FObjects[I]);
  Result := nil;
end;

procedure TDOMWindow.SetPart(const Name: UnicodeString; Value: TScriptWrappable);
var
  I: LongInt;
begin
  for I := 0 to High(FNames) do
    if FNames[I] = Name then
    begin
      FObjects[I] := Value;
      Exit;
    end;
  SetLength(FNames, Length(FNames) + 1);
  SetLength(FObjects, Length(FNames));
  FNames[High(FNames)] := Name;
  FObjects[High(FNames)] := Value;
end;

function TDOMWindow.IsShown: Boolean;
begin
  Result := (Frame <> nil) and (Frame.Window = Self) and not IsKept;
end;

function TDOMWindow.Holds(Task: TTask): Boolean;
begin
  Result := not IsShown;
  if IsKept then
    Insert(Task, Held, Length(Held));
end;

function TDOMWindow.MayRunScripts: Boolean;
begin
  Result := not (TSandboxFlag.kScripts in Sandbox);
end;

function TDOMWindow.IsNobodys: Boolean;
begin
  Result := Origin = 'null';
end;

function TDOMWindow.PassError(Event: TEvent): Boolean;
begin
  Result := False;
end;

function TDOMWindow.Now: Double;
begin
  Result := (LoopTime - StartTime) / Double(1000);
end;

procedure TDOMWindow.Post(P: TWindowTask; Delay: Double);
var
  T: TWindowMethodTask;
begin
  T := TWindowMethodTask.Create;
  T.Window := Self;
  T.Code := P;
  PostTask(T, Delay);
end;

function TDOMWindow.GetSecurity: TDOMOrigin;
begin
  if (FSecurity = nil) or (FSecurity.Text <> Origin) then
  begin
    FSecurity := TDOMOrigin.Create(Origin);
    FSecurity.IsKeyed := Origin = 'null';
  end;
  Result := FSecurity;
end;

procedure TDOMWindow.NoteLoad(Task: TTask);
var
  I, N: LongInt;
begin
  N := 0;
  for I := 0 to High(FLoads) do
    if FLoads[I].IsPosted then
    begin
      FLoads[N] := FLoads[I];
      Inc(N);
    end;
  SetLength(FLoads, N + 1);
  FLoads[N] := Task;
end;

procedure TDOMWindow.AbortLoads;
var
  List: array of TTask;
  Task: TTask;
begin
  List := FLoads;
  FLoads := nil;
  for Task in List do
    if Task.IsPosted then
      Task.Abort;
end;

procedure TDOMWindow.AddBlocker;
begin
  Inc(Blockers);
end;

procedure TDOMWindow.RemoveBlocker;
begin
  Dec(Blockers);
  if Blockers = 0 then
    GoOn;
end;

procedure TDOMWindow.SetReadyState(Value: TReadyState);
begin
  if ReadyState = Value then
    Exit;
  ReadyState := Value;
  if Document <> nil then
    Document.Fire('readystatechange');
end;

procedure TDOMWindow.ReadingDone;
begin
  Parser := nil;
  if Stage <> TLoadStage.kReading then
    Exit;
  Stage := TLoadStage.kDeferred;
  SetReadyState(TReadyState.kInteractive);
  GoOn;
end;

procedure TDOMWindow.DeferredDone;
begin
  GoOn;
end;

procedure TDOMWindow.GoOn;
begin
  if (Stage = TLoadStage.kDeferred) and not (Assigned(RunDeferred) and RunDeferred(Self)) and
    (Stage = TLoadStage.kDeferred) then
  begin
    Stage := TLoadStage.kContentLoading;
    PostMethod(Self, ContentLoadedTask);
  end;
  if (Stage = TLoadStage.kWaiting) and (Blockers = 0) then
  begin
    Stage := TLoadStage.kLoadEvent;
    PostMethod(Self, LoadTask);
  end;
end;

{ it goes to where it was, and not to what its address means }
function TDOMWindow.KeepsItsPlace: Boolean;
begin
  Result := IsRestored and (Frame <> nil) and (Frame.Item.HasScroll or Frame.Item.IsManual);
end;

procedure TDOMWindow.ContentLoadedTask;
begin
  if not IsShown or (Stage <> TLoadStage.kContentLoading) then
    Exit;
  if Assigned(FragmentChanged) and not KeepsItsPlace then
    FragmentChanged(Self, False);
  Document.Fire('DOMContentLoaded', True);
  if Stage <> TLoadStage.kContentLoading then
    Exit;
  Stage := TLoadStage.kWaiting;
  GoOn;
end;

procedure TDOMWindow.LoadTask;
var
  E: TEvent;
  F: TFrame;
begin
  if not IsShown or (Stage <> TLoadStage.kLoadEvent) then
    Exit;
  { something new has come in the meantime }
  if Blockers > 0 then
  begin
    Stage := TLoadStage.kWaiting;
    Exit;
  end;
  F := Frame;
  SetReadyState(TReadyState.kComplete);
  if not IsShown then
    Exit;
  Stage := TLoadStage.kLoaded;
  if IsRestored and Frame.Item.HasScroll and not Frame.Item.IsManual and Assigned(RestoreScroll) then
    RestoreScroll(Self, Frame.Item)
  else if Assigned(FragmentChanged) and not KeepsItsPlace then
    FragmentChanged(Self, True);
  DispatchEvent(TEvent.Create('load'), Document);
  if IsShown then
  begin
    E := TEvent.CreateOf(iPageTransitionEvent, 'pageshow', True, True);
    DispatchEvent(E, Document);
  end;
  IsLoadDone := True;
  if Assigned(PageIsLoaded) and IsShown then
    PageIsLoaded(Self);
  if RefreshDelay >= 0 then
    StartRefresh;
  if (F.Owner <> nil) and IsShown then
  begin
    F.Owner.Fire('load');
    if (F.Parent <> nil) and not F.IsLate then
      F.Parent.Window.RemoveBlocker;
  end;
end;

{ the steps "shared declarative refresh" of HTML }
procedure TDOMWindow.Refresh(const Text: UnicodeString);
const
  kSpaces = [' ', #9, #10, #12, #13];
var
  I, First: SizeInt;
  Delay: Double;
  Rest: UnicodeString;
  Url: TGURL;
  Quote: WideChar;

  procedure SkipSpaces;
  begin
    while (I <= Length(Text)) and CharInSet(Text[I], kSpaces) do
      Inc(I);
  end;

  function IsLetter(C: AnsiChar): Boolean;
  begin
    Result := (I <= Length(Text)) and (Text[I] < #128) and (LowerCase(AnsiChar(Text[I])) = C);
  end;

begin
  I := 1;
  SkipSpaces;
  First := I;
  Delay := 0;
  while (I <= Length(Text)) and CharInSet(Text[I], ['0'..'9']) do
  begin
    Delay := Delay * 10 + Ord(Text[I]) - Ord('0');
    Inc(I);
  end;
  if (I = First) and ((I > Length(Text)) or (Text[I] <> '.')) then
    Exit;
  while (I <= Length(Text)) and CharInSet(Text[I], ['0'..'9', '.']) do
    Inc(I);
  Rest := '';
  if I <= Length(Text) then
  begin
    if not CharInSet(Text[I], kSpaces + [';', ',']) then
      Exit;
    SkipSpaces;
    if (I <= Length(Text)) and CharInSet(Text[I], [';', ',']) then
      Inc(I);
    SkipSpaces;
    Rest := Copy(Text, I, MaxInt);
    if IsLetter('u') then
    begin
      Inc(I);
      if IsLetter('r') then
      begin
        Inc(I);
        if IsLetter('l') then
        begin
          Inc(I);
          SkipSpaces;
          if IsLetter('=') then
          begin
            Inc(I);
            SkipSpaces;
            Rest := Copy(Text, I, MaxInt);
          end;
        end;
      end;
    end;
    if (Rest <> '') and CharInSet(Rest[1], ['"', '''']) then
    begin
      Quote := Rest[1];
      Delete(Rest, 1, 1);
      if Pos(Quote, Rest) > 0 then
        SetLength(Rest, Pos(Quote, Rest) - 1);
    end;
  end;
  if Rest = '' then
    Url := GURL(Document.Url)
  else
    Url := CompleteUrl(Document, Rest);
  if not Url.IsValid or Url.SchemeIs('javascript') or (Delay > MaxInt div 1000) then
    Exit;
  { the one that comes first counts }
  if (RefreshDelay >= 0) and (RefreshDelay < Delay * 1000) then
    Exit;
  RefreshDelay := Delay * 1000;
  RefreshUrl := Url;
  if Stage = TLoadStage.kLoaded then
    StartRefresh;
end;

type
  TRefreshTask = class(TTask)
  public
    Window: TDOMWindow;
    Delay: Double;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

procedure TRefreshTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

procedure TRefreshTask.Run;
var
  Kind: TNavigationKind;
begin
  { not if another one has come in between }
  if not Window.IsShown or (Window.RefreshDelay <> Delay) then
    Exit;
  Window.RefreshDelay := -1;
  Kind := TNavigationKind.kPush;
  if Delay <= 1000 then
    Kind := TNavigationKind.kReplace;
  if Window.RefreshUrl = GURL(Window.Document.Url) then
    Kind := TNavigationKind.kReload;
  Window.Frame.Navigate(Window.RefreshUrl, Kind, Window);
end;

procedure TDOMWindow.StartRefresh;
var
  T: TRefreshTask;
begin
  T := TRefreshTask.Create;
  T.Window := Self;
  T.Delay := RefreshDelay;
  PostTask(T, RefreshDelay);
end;

{ --- TPages --- }

procedure TPages.Trace(Visitor: TVisitor);
var
  F: TFrame;
begin
  inherited Trace(Visitor);
  for F in Frames do
    Visitor.Trace(F);
end;

var
  Groups: LongInt;

function NewPage(const Name: UnicodeString; Opener: TFrame): TFrame;
var
  Base: UnicodeString;
begin
  if Pages.Obj = nil then
    Pages.Obj := TPages.Create;
  Base := '';
  if Opener <> nil then
    Base := UrlText(BaseUrl(Opener.Window.Document));
  Result := TFrame.Create(nil, nil, Name, Base);
  if Opener = nil then
    Result.LeaveGroup
  else
  begin
    Result.Opener := Opener;
    Result.Group := Opener.Top.Group;
    if TSandboxFlag.kPopupsStay in Opener.Window.Sandbox then
      Result.Sandbox := Opener.Window.Sandbox;
    Result.Window.Sandbox := Result.Sandbox;
    Result.Window.Origin := Opener.Window.Origin;
    if not (TSandboxFlag.kOrigin in Result.Sandbox) then
      Result.Window.Security := Opener.Window.Security;
    Result.Window.ReferrerPolicy := Opener.Window.ReferrerPolicy;
  end;
  Insert(Result, Pages.Obj.Frames, Length(Pages.Obj.Frames));
end;

{ --- TFrame --- }

function ReferrerOf(Window: TDOMWindow): UnicodeString; forward;

constructor TFrame.Create(AParent: TFrame; AOwner: TElement; const AName, BaseUrl: UnicodeString);

  { it may have been here before }
  procedure FindInHistory;
  var
    F: TFrame;
    Node: THistoryNode;
  begin
    Key := '#' + UnicodeString(IntToStr(Parent.Window.FrameCount));
    Inc(Parent.Window.FrameCount);
    if AName <> '' then
    begin
      Key := AName;
      for F in Parent.Children do
        if (F <> Self) and (F.Key = AName) then
          Key := '#' + UnicodeString(IntToStr(Parent.Window.FrameCount));
    end;
    if Top.History = nil then
      Exit;
    Node := Top.History.Find(Parent.Path);
    if Node = nil then
      Exit;
    if Parent.Window.IsRestored and (Node.Child(Key) <> nil) then
      Restores := Node.Child(Key).Item
    else
      Node.Put(THistoryNode.Create(Key, Item));
  end;

var
  Source: TPageSource;
begin
  Parent := AParent;
  Owner := AOwner;
  Name := AName;
  if Parent <> nil then
    Insert(Self, Parent.Children, Length(Parent.Children));
  NewWindow(GURL(UnicodeString('about:blank')), False);
  Window.IsInitial := True;
  Window.Document.BaseUrl := BaseUrl;
  if Parent <> nil then
  begin
    Sandbox := SandboxOf(Owner) + Parent.Window.Sandbox;
    Window.Sandbox := Sandbox;
    Window.Origin := Parent.Window.Origin;
    Window.Referrer := ReferrerOf(Parent.Window);
    if TSandboxFlag.kOrigin in Sandbox then
      Window.Origin := 'null'
    else
      Window.Security := Parent.Window.Security;
    Window.ReferrerPolicy := Parent.Window.ReferrerPolicy;
  end;
  ParseHTMLInto('', Window.Document, True);
  Window.Parser := nil;
  Window.Stage := TLoadStage.kLoaded;
  Window.ReadyState := TReadyState.kComplete;
  Window.IsLoadDone := True;
  Source := TPageSource.Create;
  Source.Request := TFetchRequest.Get(GURL(UnicodeString('about:blank')));
  Source.Origin := Window.Origin;
  Source.BaseUrl := BaseUrl;
  Source.Sandbox := Sandbox;
  Item := THistoryItem.Create(Source.Request.Url, NullValue, Source);
  if Parent = nil then
    History := TSessionHistory.Create(Item)
  else
    FindInHistory;
end;

procedure TFrame.Trace(Visitor: TVisitor);
var
  F: TFrame;
begin
  inherited Trace(Visitor);
  Visitor.Trace(Parent);
  for F in Children do
    Visitor.Trace(F);
  Visitor.Trace(Owner);
  Visitor.Trace(Opener);
  Visitor.Trace(Window);
  Visitor.Trace(FNavigation);
  Visitor.TraceValue(Proxy);
  Visitor.Trace(History);
  Visitor.Trace(Item);
  Visitor.Trace(Restores);
end;

function TFrame.Top: TFrame;
begin
  Result := Self;
  while Result.Parent <> nil do
    Result := Result.Parent;
end;

{ --- what a page may do --- }

function ParseSandbox(const Text: UnicodeString): TSandbox;
var
  Words, W: UnicodeString;
  I: SizeInt;
begin
  Result := [Low(TSandboxFlag)..High(TSandboxFlag)];
  Words := LowerCase(Text) + ' ';
  W := '';
  for I := 1 to Length(Words) do
    if not (Words[I] in [' ', #9, #10, #12, #13]) then
      W := W + Words[I]
    else if W <> '' then
    begin
      if W = 'allow-same-origin' then
        Exclude(Result, TSandboxFlag.kOrigin)
      else if W = 'allow-forms' then
        Exclude(Result, TSandboxFlag.kForms)
      else if W = 'allow-scripts' then
        Exclude(Result, TSandboxFlag.kScripts)
      else if W = 'allow-top-navigation' then
        Exclude(Result, TSandboxFlag.kTopNavigation)
      else if W = 'allow-top-navigation-by-user-activation' then
        Exclude(Result, TSandboxFlag.kTopNavigationIfActive)
      else if W = 'allow-popups' then
        Exclude(Result, TSandboxFlag.kPopups)
      else if W = 'allow-popups-to-escape-sandbox' then
        Exclude(Result, TSandboxFlag.kPopupsStay)
      else if W = 'allow-pointer-lock' then
        Exclude(Result, TSandboxFlag.kPointerLock)
      else if W = 'allow-orientation-lock' then
        Exclude(Result, TSandboxFlag.kOrientationLock)
      else if W = 'allow-modals' then
        Exclude(Result, TSandboxFlag.kModals)
      else if W = 'allow-presentation' then
        Exclude(Result, TSandboxFlag.kPresentation)
      else if W = 'allow-downloads' then
        Exclude(Result, TSandboxFlag.kDownloads);
      W := '';
    end;
end;

function SandboxOf(Element: TElement): TSandbox;
begin
  Result := [];
  if (Element <> nil) and (Element.HTMLTag = kIFrameTag) and Element.HasAttribute(TQualifiedName(kSandboxAttr)) then
    Result := ParseSandbox(Element.GetAttribute(TQualifiedName(kSandboxAttr)).Text);
end;

{ what the directive sandbox of a policy takes away }
function SandboxOfPolicy(Text: UnicodeString): TSandbox;
var
  Part: UnicodeString;
  I: SizeInt;
begin
  Result := [];
  Text := Text + ';';
  while Text <> '' do
  begin
    I := Pos(';', Text);
    Part := Trim(Copy(Text, 1, I - 1));
    Delete(Text, 1, I);
    if LowerCase(Copy(Part + ' ', 1, 8)) = 'sandbox ' then
      Exit(ParseSandbox(Copy(Part, 9, Length(Part))));
  end;
end;

function IsWithin(Frame, Outer: TFrame): Boolean;
begin
  while (Frame <> nil) and (Frame <> Outer) do
    Frame := Frame.Parent;
  Result := Frame <> nil;
end;

{ everything that is not to be shown inline }
function IsDownload(const Disposition: RawByteString): Boolean;
var
  Kind: RawByteString;
begin
  Kind := LowerCase(Trim(System.Copy(Disposition + ';', 1, Pos(';', Disposition + ';') - 1)));
  Result := (Kind <> '') and (Kind <> 'inline') and (Pos('=', Kind) = 0);
end;

function MayNavigate(Source: TDOMWindow; Target: TFrame): Boolean;
var
  Flags: TSandbox;
begin
  Flags := Source.Sandbox;
  if (Source.Frame = nil) or not (TSandboxFlag.kNavigation in Flags) or IsWithin(Target, Source.Frame) then
    Exit(True);
  if Target = Source.Frame.Top then
    Exit(not (TSandboxFlag.kTopNavigation in Flags) or
      not (TSandboxFlag.kTopNavigationIfActive in Flags) and IsActive(Source));
  { a page may move the windows that it has opened itself, or that a page within it has }
  Result := (Target.Parent = nil) and (Target.Opener <> nil) and IsWithin(Target.Opener, Source.Frame);
end;

procedure Activate(Window: TDOMWindow);

  procedure Go(W: TDOMWindow);
  begin
    W.ActiveAt := LoopTime + 1;
    W.WasActive := True;
  end;

  procedure GoDown(F: TFrame);
  var
    Child: TFrame;
  begin
    for Child in F.Children do
    begin
      if (Child.Window.Origin = Window.Origin) and (Window.Origin <> 'null') then
        Go(Child.Window);
      GoDown(Child);
    end;
  end;

var
  F: TFrame;
begin
  F := Window.Frame;
  if F = nil then
    Exit;
  GoDown(F);
  while F <> nil do
  begin
    Go(F.Window);
    F := F.Parent;
  end;
end;

function IsActive(Window: TDOMWindow): Boolean;
const
  { µs }
  kActiveFor = 5000000;
begin
  Result := (Window.ActiveAt <> 0) and (LoopTime - Window.ActiveAt < kActiveFor);
end;

procedure ConsumeActivation(Window: TDOMWindow);

  procedure Go(F: TFrame);
  var
    Child: TFrame;
  begin
    F.Window.ActiveAt := 0;
    for Child in F.Children do
      Go(Child);
  end;

begin
  if Window.Frame <> nil then
    Go(Window.Frame.Top);
end;

function OriginText(const Url: TGURL): UnicodeString;
begin
  Result := UnicodeString(TOrigin.Create_(Url).Serialize);
end;

{ what an address that says nothing of an origin has }
function IsOfNobody(const Url: TGURL): Boolean;
begin
  Result := Url.IsAboutBlank or Url.IsAboutSrcdoc or Url.SchemeIs('javascript');
end;

{ also where nothing is encrypted, if it is this computer }
function IsSecureUrl(const Url: TGURL): Boolean;
var
  Host: RawByteString;
begin
  Host := Url.Host;
  Result := Url.SchemeIs('https') or Url.SchemeIs('file') or (Host = 'localhost') or (Host = '[::1]') or
    (Copy(Host, 1, 4) = '127.') or (Copy(Host, Length(Host) - 9, 10) = '.localhost');
end;

procedure TFrame.NewWindow(const Url: TGURL; IsReused: Boolean);
var
  D: TDocument;
  IsSecure: Boolean;
begin
  if not IsReused then
  begin
    Window := TDOMWindow.Create;
    Window.Frame := Self;
    if IsOfNobody(Url) and (Parent <> nil) then
      IsSecure := Parent.Window.Realm.IsSecure
    else
      IsSecure := IsSecureUrl(Url) and ((Parent = nil) or Parent.Window.Realm.IsSecure);
    Window.Realm := TRealm.Create(Window, Proxy, IsSecure);
    Proxy := Window.Realm.GlobalProxy;
  end;
  D := TDocument.Create;
  D.DocumentInterface := iHTMLDocument;
  D.ContentType := 'text/html';
  D.CharacterSet := 'UTF-8';
  D.Url := UrlText(Url);
  D.Realm := Window.Realm;
  D.Window := Window;
  Window.Document := D;
  Window.StartTime := LoopTime;
  Window.IsInitial := False;
  Window.IsLoadDone := False;
  Window.IsRestored := False;
  Window.FrameCount := 0;
  Window.Security := nil;
  Window.Blockers := 0;
  Window.Stage := TLoadStage.kReading;
  Window.ReadyState := TReadyState.kLoading;
  if not IsOfNobody(Url) then
    Window.Origin := OriginText(Url);
  if Assigned(WindowIsMade) then
    WindowIsMade(Window);
end;

function TFrame.Path: THistoryPath;
begin
  if Parent = nil then
    Exit(nil);
  Result := Parent.Path;
  Insert(Key, Result, Length(Result));
end;

procedure TFrame.AddItem(const Url: TGURL; State: TTagged; Kind: TNavigationKind; Source: TGarbageCollected);
var
  Old: THistoryItem;
begin
  Old := Item;
  Item := THistoryItem.Create(Url, State, Source);
  if Source = Old.Source then
    Item.IsManual := Old.IsManual;
  if Top.History = nil then
    Exit;
  if Kind = TNavigationKind.kPush then
    Top.History.Push(Path, Item)
  else
    Top.History.Replace(Old, Item);
end;

{ tells all pages in F that they go }
procedure Unload(F: TFrame; IsKept: Boolean = False);
var
  Child: TFrame;
  W: TDOMWindow;
  E: TEvent;
begin
  W := F.Window;
  if W.IsUnloading then
    Exit;
  W.IsUnloading := True;
  Inc(Farewells);
  W.IsLeaving := True;
  if W.Stage >= TLoadStage.kLoaded then
  begin
    E := TEvent.CreateOf(iPageTransitionEvent, 'pagehide', True, True);
    E.Fields.PutFlag('persisted', IsKept);
    W.DispatchEvent(E, W.Document);
    W.Document.Fire('visibilitychange', True);
    if not IsKept then
      W.DispatchEvent(TEvent.Create('unload'), W.Document);
  end;
  for Child in Copy(F.Children) do
    Unload(Child, IsKept);
  W.IsLeaving := False;
  Dec(Farewells);
end;

{ takes all frames out of F }
procedure DropChildren(F: TFrame);
var
  Child: TFrame;
begin
  for Child in Copy(F.Children) do
  begin
    DropChildren(Child);
    Child.StopLoading;
    Child.Parent := nil;
    Child.Owner := nil;
    Child.IsClosed := True;
    Child.Window.Frame := nil;
  end;
  F.Children := nil;
end;

procedure TFrame.StopLoading;
var
  T: TNavigateTask;
begin
  T := TNavigateTask(FNavigation);
  if T = nil then
    Exit;
  T.Cancel;
  T.Done;
end;

procedure TFrame.Detach;
var
  I: LongInt;
  Outer: TFrame;
  IsWaitedFor: Boolean;
begin
  Outer := Parent;
  IsWaitedFor := not IsLate and (Window.Stage < TLoadStage.kLoaded) and (FNavigation = nil);
  if IsClosed then
    Exit;
  Unload(Self);
  DropChildren(Self);
  StopLoading;
  if Window.Parser <> nil then
    Window.Parser.Stop;
  IsClosed := True;
  if Outer <> nil then
  begin
    for I := 0 to High(Outer.Children) do
      if Outer.Children[I] = Self then
      begin
        Delete(Outer.Children, I, 1);
        Break;
      end;
    if IsWaitedFor then
      Outer.Window.RemoveBlocker;
  end
  else if Pages.Obj <> nil then
    for I := 0 to High(Pages.Obj.Frames) do
      if Pages.Obj.Frames[I] = Self then
      begin
        Delete(Pages.Obj.Frames, I, 1);
        Break;
      end;
  Window.Frame := nil;
  Parent := nil;
  Owner := nil;
end;

{ --- pages that are kept --- }

function TFrame.MayBeKept: Boolean;

  { another page may speak with one of these }
  function IsKnown(F: TFrame): Boolean;
  var
    Other: TFrame;
  begin
    Result := F.Opener <> nil;
    for Other in Pages.Obj.Frames do
      Result := Result or (Other.Opener = F);
    for Other in F.Children do
      Result := Result or IsKnown(Other);
  end;

  function IsQuiet(F: TFrame): Boolean;
  var
    Child: TFrame;
  begin
    Result := F.Window.IsLoadDone and not F.Window.HasListeners('unload') and (F.FNavigation = nil);
    for Child in F.Children do
      Result := Result and IsQuiet(Child);
  end;

var
  Text: RawByteString;
begin
  Result := (Parent = nil) and (Window.Parser = nil) and GURL(Window.Document.Url).SchemeIsHTTPOrHTTPS and
    not IsKnown(Self) and IsQuiet(Self);
  Text := Window.CacheControl;
  Result := Result and (Pos('no-store', LowerCase(Text)) = 0);
end;

procedure SetKept(W: TDOMWindow; Value: Boolean);
var
  T: TTask;
  E: TEvent;
begin
  W.IsKept := Value;
  if Value then
    Exit;
  W.IsUnloading := False;
  for T in W.Held do
    PostTask(T);
  W.Held := nil;
  W.IsRevealed := False;
  W.Document.Fire('visibilitychange', True);
  E := TEvent.CreateOf(iPageTransitionEvent, 'pageshow', True, True);
  E.Fields.PutFlag('persisted', True);
  W.DispatchEvent(E, W.Document);
  if W.HasListeners('pagereveal') and Assigned(WantsFrame) then
    WantsFrame(W);
end;

procedure SetAllKept(F: TFrame; Value: Boolean);
var
  Child: TFrame;
begin
  for Child in F.Children do
  begin
    SetKept(Child.Window, Value);
    SetAllKept(Child, Value);
  end;
end;

{ it has been told that it goes }
procedure TFrame.Keep;
var
  Page: TKeptPage;
  I: LongInt;
begin
  SetKept(Window, True);
  SetAllKept(Self, True);
  Page := TKeptPage.Create;
  Page.Window := Window;
  SetLength(Page.Children, Length(Children));
  for I := 0 to High(Children) do
    Page.Children[I] := Children[I];
  Item.Kept := Page;
  Children := nil;
  if History <> nil then
    History.ForgetPages;
end;

{ in place of a navigation to it }
procedure TFrame.Revive(AItem: THistoryItem);
var
  Page: TKeptPage;
  I: LongInt;
  StaysHere: Boolean;
begin
  if Assigned(SaveScroll) then
    SaveScroll(Window, Item);
  StaysHere := MayBeKept;
  Unload(Self, StaysHere);
  if IsClosed then
    Exit;
  if StaysHere then
    Keep
  else
    DropChildren(Self);
  if Window.Parser <> nil then
    Window.Parser.Stop;
  Window.Frame := nil;
  Page := TKeptPage(AItem.Kept);
  AItem.Kept := nil;
  if History.Pending >= 0 then
    History.Index := History.Pending;
  History.Pending := -1;
  Item := AItem;
  Window := Page.Window;
  Window.Frame := Self;
  SetLength(Children, Length(Page.Children));
  for I := 0 to High(Children) do
    Children[I] := Page.Children[I];
  AttachGlobal(Window.Realm.Context);
  if Item.HasName then
    Name := Item.Name;
  SetKept(Window, False);
  SetAllKept(Self, False);
end;

function TakePolicy(const Text: RawByteString): RawByteString;
const
  kWords: array[0..7] of RawByteString = ('no-referrer', 'no-referrer-when-downgrade', 'same-origin', 'origin',
    'strict-origin', 'origin-when-cross-origin', 'strict-origin-when-cross-origin', 'unsafe-url');
var
  Rest, Part, W: RawByteString;
  I: SizeInt;
begin
  Result := '';
  Rest := Text + ',';
  while Rest <> '' do
  begin
    I := Pos(',', Rest);
    Part := LowerCase(Trim(Copy(Rest, 1, I - 1)));
    Delete(Rest, 1, I);
    for W in kWords do
      if W = Part then
        Result := W;
  end;
end;

{ whether pages of this origin share nothing with others of their site. What the first one has said counts for all that
  the same windows can reach }
function TFrame.IsKeyed(const Origin: UnicodeString; IsAsked: Boolean): Boolean;
var
  Root: TFrame;
  I: LongInt;
begin
  Root := Top;
  while Root.Opener <> nil do
    Root := Root.Opener.Top;
  for I := 0 to High(Root.FKeys) do
    if Root.FKeys[I].Origin = Origin then
      Exit(Root.FKeys[I].IsKeyed);
  I := Length(Root.FKeys);
  SetLength(Root.FKeys, I + 1);
  Root.FKeys[I].Origin := Origin;
  Root.FKeys[I].IsKeyed := IsAsked;
  Result := IsAsked;
end;

procedure TFrame.Commit(const Url: TGURL; const Answer: TFetched; NavigateTask: TTask);
var
  Task: TNavigateTask;
  Kind: TNavigationKind;
  Source: TPageSource;
  Old: TDOMWindow;
  IsReused, WasLoading, StaysHere: Boolean;
  Flags: TSandbox;
  Origin: UnicodeString;
  Policy: RawByteString;
begin
  Task := TNavigateTask(NavigateTask);
  Kind := Task.Kind;
  Old := Window;
  Origin := Old.Origin;
  if not Old.IsInitial and Assigned(SaveScroll) then
    SaveScroll(Old, Item);
  StaysHere := False;
  if not Old.IsInitial then
  begin
    StaysHere := (Kind in [TNavigationKind.kPush, TNavigationKind.kTraverse]) and MayBeKept;
    Unload(Self, StaysHere);
    if IsClosed then
      Exit;
  end;
  if StaysHere then
    Keep
  else
    DropChildren(Self);
  if Old.Parser <> nil then
    Old.Parser.Stop;
  Old.Parser := nil;
  WasLoading := (Parent <> nil) and (Old.Stage < TLoadStage.kLoaded);
  { the page that was empty has the window that this one gets, as a script may have put something into it }
  Flags := Task.FrameSandbox;
  if FindHeader(Answer.Headers, 'Content-Security-Policy', Policy) then
    Flags := Flags + SandboxOfPolicy(UnicodeString(Policy));
  IsReused := Old.IsInitial and not (TSandboxFlag.kOrigin in Flags) and
    (IsOfNobody(Url) or (OriginText(Url) = Origin));
  if not IsReused then
    Old.Frame := nil;
  if (Kind = TNavigationKind.kPush) and Old.IsInitial then
    Kind := TNavigationKind.kReplace;
  NewWindow(Url, IsReused);
  if IsOfNobody(Url) then
  begin
    if Task.Origin <> '' then
    begin
      Origin := Task.Origin;
      if not (TSandboxFlag.kOrigin in Flags) then
        Window.Security := Task.Security;
    end;
    Window.Origin := Origin;
    Window.Document.BaseUrl := Task.BaseUrl;
    { such a page may do no more than the one that made it }
    Flags := Flags + Task.Sandbox;
  end;
  Window.Sandbox := Flags;
  if not FindHeader(Answer.Headers, 'Cache-Control', Window.CacheControl) then
    Window.CacheControl := '';
  if TSandboxFlag.kOrigin in Flags then
    Window.Origin := 'null';
  if not IsOfNobody(Url) and (Window.Origin <> 'null') and Window.Realm.IsSecure then
  begin
    if not FindHeader(Answer.Headers, 'Origin-Agent-Cluster', Policy) then
      Policy := '';
    Window.Security.IsKeyed := IsKeyed(Window.Origin, Copy(Trim(Policy), 1, 2) = '?1');
  end;
  if FindHeader(Answer.Headers, 'Referrer-Policy', Policy) then
    Window.ReferrerPolicy := TakePolicy(Policy)
  else if IsOfNobody(Url) then
    Window.ReferrerPolicy := Answer.StatusText;
  Window.Referrer := Task.Referrer;
  if Kind in [TNavigationKind.kPush, TNavigationKind.kReplace] then
  begin
    { it has a name for itself that another site is not told }
    if (Parent = nil) and (Opener = nil) and (Old.Origin <> Window.Origin) and not Old.IsInitial then
    begin
      Item.HasName := True;
      Item.Name := Name;
      Name := '';
    end;
    Source := TPageSource.Create;
    Source.Request := Task.Request;
    if not Task.IsOfScript then
    begin
      Source.HasText := Task.HasText;
      Source.Text := Task.Text;
    end;
    Source.BaseUrl := Task.BaseUrl;
    Source.Referrer := Task.Referrer;
    Source.Origin := Window.Origin;
    Source.Sandbox := Task.Sandbox;
    AddItem(Url, NullValue, Kind, Source);
  end
  else if (Kind = TNavigationKind.kTraverse) and (Task.Item <> nil) then
  begin
    if (Top.History <> nil) and (Top.History.Pending >= 0) then
    begin
      Top.History.Index := Top.History.Pending;
      Top.History.Pending := -1;
    end;
    if (Parent = nil) and (Opener = nil) and (Old.Origin <> Window.Origin) then
    begin
      Item.HasName := True;
      Item.Name := Name;
    end;
    Item := Task.Item;
    Window.IsRestored := True;
    if Item.HasName then
      Name := Item.Name;
  end;
  { the page around it waits for this one now, and no more for the other }
  if (Parent <> nil) and not WasLoading and not IsLate then
    Parent.Window.AddBlocker;
  if FindHeader(Answer.Headers, 'Refresh', Policy) then
    Window.Refresh(UnicodeString(Policy));
  ReadPage(Window, Answer);
end;

function TFrame.WarnOfEnd: Boolean;

  procedure Go(F: TFrame);
  var
    Child: TFrame;
    W: TDOMWindow;
  begin
    W := F.Window;
    if F.IsClosed or W.IsWarned then
      Exit;
    W.IsWarned := True;
    W.DispatchEvent(TEvent.CreateOf(iBeforeUnloadEvent, 'beforeunload', False, True), W.Document);
    for Child in Copy(F.Children) do
      Go(Child);
    W.IsWarned := False;
  end;

begin
  Inc(Farewells);
  Go(Self);
  Dec(Farewells);
  Result := IsClosed;
end;

procedure TNavigateTask.Run;
var
  Answer: TFetched;
  IsFetched, WasInitial: Boolean;
  E: TEvent;
  Content: UnicodeString;
begin
  if Frame.IsClosed then
  begin
    Done;
    Exit;
  end;
  WasInitial := Frame.Window.IsInitial;
  if not HasWarned and not IsWaiting then
  begin
    if Frame.WarnOfEnd or IsCanceled then
    begin
      Done;
      Exit;
    end;
  end;
  if (Item <> nil) and (Item.Kept <> nil) and (Kind = TNavigationKind.kTraverse) then
  begin
    if Frame.FNavigation = Self then
      Frame.FNavigation := nil;
    Frame.Revive(Item);
    Done;
    Exit;
  end;
  if Request.Url.SchemeIs('javascript') then
  begin
    if HasNoScripts or not Assigned(RunScriptUrl) or not Frame.Window.MayRunScripts or not RunScriptUrl(Frame.Window,
      UTF8Decode(Request.Url.GetContent), Content) then
    begin
      if WasInitial and (Frame.Owner <> nil) then
        Frame.Owner.Fire('load');
      Done;
      Exit;
    end;
    Request.Url := GURL(Frame.Window.Document.Url);
    BaseUrl := Frame.Window.Document.BaseUrl;
    HasText := True;
    IsOfScript := True;
    Text := Content;
  end;
  if not HasText and Request.Url.IsAboutSrcdoc and (Frame.Parent = nil) then
    IsFetched := False
  else if HasText or Request.Url.IsAboutBlank or Request.Url.IsAboutSrcdoc then
  begin
    { such a page has the policy of the one that it is from }
    Answer.StatusText := Request.ReferrerPolicy;
    Answer.Delay := 0;
    Answer.Url := Request.Url;
    Answer.Status := 200;
    Answer.Headers := nil;
    AddHeader(Answer.Headers, 'Content-Type', 'text/html;charset=utf-8');
    Answer.Body := UTF8Encode(Text);
    IsFetched := True;
  end
  else if IsWaiting then
  begin
    IsFetched := Late.Status <> 0;
    Answer := Late;
  end
  else
  begin
    IsFetched := Fetch(Request, Answer);
    if Answer.Delay > 0 then
    begin
      { it takes a while }
      IsWaiting := True;
      Late := Answer;
      PostTask(Self, Answer.Delay);
      Exit;
    end;
  end;
  { there is nowhere to keep a download }
  if IsFetched and ((Answer.Status = 204) or (Answer.Status = 205) or
    Request.Url.SchemeIsHTTPOrHTTPS and IsDownload(Answer.Header('Content-Disposition'))) then
  begin
    Done;
    Exit;
  end;
  if Assigned(RefuseAnswer) and RefuseAnswer(Frame, IsFetched and (Answer.Status < 400)) then
  begin
    Done;
    Exit;
  end;
  if not IsFetched then
  begin
    { what the browser says then belongs to nobody }
    Answer.Url := Request.Url;
    Answer.Status := 0;
    Answer.Headers := nil;
    AddHeader(Answer.Headers, 'Content-Type', 'text/html;charset=utf-8');
    Answer.Body := '<!DOCTYPE html><title></title>';
  end;
  if Request.Url.HasRef and not Answer.Url.HasRef then
    Answer.Url := Answer.Url.Resolve(SV('#' + UTF8Decode(Request.Url.Ref)));
  if Frame.FNavigation = Self then
    Frame.FNavigation := nil;
  Frame.Commit(Answer.Url, Answer, Self);
  Done;
end;

procedure TFrame.Navigate(const Url: TGURL; Kind: TNavigationKind; Source: TDOMWindow);
var
  Request: TFetchRequest;
begin
  Request := TFetchRequest.Get(Url);
  Navigate(Request, Kind, Source);
end;

{ the address without what a server does not get }
function ReferrerOf(Window: TDOMWindow): UnicodeString;
var
  Url: TGURL;
begin
  Url := GURL(Window.Document.Url);
  { what has no address of its own }
  if IsOfNobody(Url) then
    Url := GURL(Window.Document.BaseUrl);
  if not Url.SchemeIsHTTPOrHTTPS then
    Exit('');
  Result := UrlText(Url.GetAsReferrer);
end;

function PageThatAsks(Window: TDOMWindow): TGURL;
begin
  Result := GURL(ReferrerOf(Window));
end;

function RequestOf(Element: TElement; const Url: TGURL): TFetchRequest;
var
  W: TDOMWindow;
  Mode: UnicodeString;
begin
  Result := TFetchRequest.Get(Url);
  W := WindowOf(Element);
  if W = nil then
    Exit;
  Result.Origin := RawByteString(W.Origin);
  Result.Referrer := PageThatAsks(W);
  Result.ReferrerPolicy := TakePolicy(UTF8Encode(UnicodeString(Element.GetAttribute(
    TQualifiedName(kReferrerpolicyAttr)))));
  if (Result.ReferrerPolicy = '') and (Pos(' noreferrer ', ' ' + LowerCase(UnicodeString(Element.GetAttribute(
    TQualifiedName(kRelAttr)))) + ' ') > 0) then
    Result.ReferrerPolicy := 'no-referrer';
  if Result.ReferrerPolicy = '' then
    Result.ReferrerPolicy := W.ReferrerPolicy;
  if Element.HasAttribute(TQualifiedName(kCrossoriginAttr)) then
  begin
    Result.Mode := TFetchMode.kCors;
    Mode := LowerCase(UnicodeString(Element.GetAttribute(TQualifiedName(kCrossoriginAttr))));
    if Mode <> 'use-credentials' then
      Result.Credentials := TFetchCredentials.kSameOrigin;
  end;
end;

procedure Start(Frame: TFrame; T: TNavigateTask; Source: TDOMWindow);
begin
  T.Frame := Frame;
  T.FrameSandbox := Frame.Sandbox;
  if Source <> nil then
  begin
    T.HasNoScripts := not Source.MayRunScripts;
    if IsOfNobody(T.Request.Url) then
    begin
      T.BaseUrl := UrlText(BaseUrl(Source.Document));
      T.Origin := Source.Origin;
      T.Security := Source.Security;
      T.Sandbox := Source.Sandbox;
    end;
    T.Request.Referrer := PageThatAsks(Source);
    T.Request.Origin := RawByteString(Source.Origin);
    if T.Request.ReferrerPolicy = '' then
      T.Request.ReferrerPolicy := Source.ReferrerPolicy;
    T.Referrer := UnicodeString(ReferrerFor(T.Request.Url, T.Request.Referrer, T.Request.ReferrerPolicy));
    if IsOfNobody(T.Request.Url) then
      T.Referrer := ReferrerOf(Source);
  end;
  Frame.IsLazy := False;
  if (Frame.Parent <> nil) and not Frame.IsLate then
  begin
    T.Outer := Frame.Parent.Window;
    T.Outer.AddBlocker;
  end;
  Frame.StopLoading;
  Frame.FNavigation := T;
  PostTask(T);
end;

function TFrame.IsReplacing(const Url: TGURL; Kind: TNavigationKind; Source: TDOMWindow): Boolean;
begin
  if not (Kind in [TNavigationKind.kPush, TNavigationKind.kLink, TNavigationKind.kForm]) then
    Exit(Kind = TNavigationKind.kReplace);
  if Window.IsInitial then
    Exit(True);
  if (Url = GURL(Window.Document.Url)) and (Kind <> TNavigationKind.kForm) and
    ((Source = nil) or (Source.Origin = Window.Origin)) then
    Exit(True);
  if Window.IsLoadDone or IsActive(Window) or (Kind = TNavigationKind.kForm) and (Source <> Window) then
    Exit(False);
  Result := Kind <> TNavigationKind.kLink;
end;

procedure TFrame.Navigate(const Request: TFetchRequest; Kind: TNavigationKind; Source: TDOMWindow);
var
  T: TNavigateTask;
begin
  if IsClosed or Window.IsUnloading or Window.IsWarned or (Source <> nil) and not MayNavigate(Source, Self) then
    Exit;
  if Restores <> nil then
  begin
    GoTo_(Restores, TNavigationKind.kTraverse);
    Exit;
  end;
  if IsReplacing(Request.Url, Kind, Source) then
    Kind := TNavigationKind.kReplace
  else if Kind <> TNavigationKind.kReload then
    Kind := TNavigationKind.kPush;
  if (Kind <> TNavigationKind.kReload) and Request.Url.HasRef and (Request.Method = 'GET') and not Window.IsInitial and
    Request.Url.EqualsIgnoringRef(GURL(Window.Document.Url)) then
  begin
    SetUrl(Request.Url, NullValue, Kind);
    Exit;
  end;
  T := TNavigateTask.Create;
  T.Request := Request;
  T.Kind := Kind;
  if not Request.Url.SchemeIs('javascript') then
  begin
    if WarnOfEnd then
      Exit;
    T.HasWarned := True;
  end;
  Start(Self, T, Source);
end;

procedure TFrame.NavigateToText(const Text: UnicodeString; Source: TDOMWindow; Kind: TNavigationKind);
var
  T: TNavigateTask;
begin
  T := TNavigateTask.Create;
  T.Request := TFetchRequest.Get(GURL(UnicodeString('about:srcdoc')));
  T.Kind := TNavigationKind.kPush;
  if IsReplacing(T.Request.Url, Kind, Source) then
    T.Kind := TNavigationKind.kReplace;
  if Restores <> nil then
  begin
    if not Restores.Url.IsAboutSrcdoc then
    begin
      GoTo_(Restores, TNavigationKind.kTraverse);
      Exit;
    end;
    T.Item := Restores;
    T.Kind := TNavigationKind.kTraverse;
    Restores := nil;
  end;
  T.HasText := True;
  T.Text := Text;
  Start(Self, T, Source);
end;

{ gets the page of an item once more }
procedure TFrame.GoTo_(AItem: THistoryItem; Kind: TNavigationKind);
var
  T: TNavigateTask;
  Source: TPageSource;
begin
  Restores := nil;
  Source := TPageSource(AItem.Source);
  T := TNavigateTask.Create;
  T.Item := AItem;
  T.Kind := Kind;
  T.Request := Source.Request;
  T.Request.Url := AItem.Url;
  T.HasText := Source.HasText;
  T.Text := Source.Text;
  T.BaseUrl := Source.BaseUrl;
  T.Referrer := Source.Referrer;
  T.Origin := Source.Origin;
  T.Sandbox := Source.Sandbox;
  Start(Self, T, nil);
end;

procedure TFrame.Reload;
begin
  if not IsClosed and not Window.IsUnloading then
    GoTo_(Item, TNavigationKind.kReload);
end;

procedure TFrame.SetUrl(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
var
  T: THashTask;
  Old, New_: TGURL;
  E: TEvent;
  W: TDOMWindow;
begin
  W := Window;
  Old := GURL(W.Document.Url);
  W.Document.Url := UrlText(Url);
  New_ := Url;
  if Kind <> TNavigationKind.kTraverse then
  begin
    if Assigned(SaveScroll) then
      SaveScroll(W, Item);
    AddItem(Url, State, Kind, Item.Source);
  end;
  E := TEvent.CreateOf(iPopStateEvent, 'popstate');
  E.Fields.PutValue('state', State);
  W.DispatchEvent(E);
  if not W.IsShown then
    Exit;
  if (Kind = TNavigationKind.kTraverse) and Item.HasScroll then
  begin
    if not Item.IsManual and Assigned(RestoreScroll) then
      RestoreScroll(W, Item);
  end
  else if Assigned(FragmentChanged) and not ((Kind = TNavigationKind.kTraverse) and Item.IsManual) then
    FragmentChanged(W, False);
  if (Old.HasRef <> New_.HasRef) or (Old.Ref <> New_.Ref) then
  begin
    T := THashTask.Create;
    T.Window := W;
    T.Old := UrlText(Old);
    T.New_ := UrlText(New_);
    PostTask(T);
  end;
end;

procedure TFrame.SetState(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
begin
  if (Kind = TNavigationKind.kPush) and Assigned(SaveScroll) then
    SaveScroll(Window, Item);
  Window.Document.Url := UrlText(Url);
  AddItem(Url, State, Kind, Item.Source);
end;

{ those that are on their way because somebody goes back or forward }
procedure StopTraversing(F: TFrame);
var
  Child: TFrame;
begin
  if (F.Navigation <> nil) and (TNavigateTask(F.Navigation).Kind = TNavigationKind.kTraverse) then
    F.StopLoading;
  for Child in F.Children do
    StopTraversing(Child);
end;

procedure TTraverseTask.Run;
var
  History: TSessionHistory;
  Index: LongInt;
  IsWaiting: Boolean;

  procedure Go(F: TFrame; Node: THistoryNode);
  var
    Child: TFrame;
  begin
    if (Node = nil) or F.IsClosed then
      Exit;
    if (Node.Item <> F.Item) and (Node.Item.Source <> F.Item.Source) then
    begin
      IsWaiting := True;
      F.GoTo_(Node.Item, TNavigationKind.kTraverse);
      History.Pending := Index;
      Exit;
    end;
    if Node.Item <> F.Item then
    begin
      if Assigned(SaveScroll) then
        SaveScroll(F.Window, F.Item);
      F.Item := Node.Item;
      F.SetUrl(F.Item.Url, F.Item.State, TNavigationKind.kTraverse);
    end;
    for Child in Copy(F.Children) do
      Go(Child, Node.Child(Child.Key));
  end;

  { do frames have to get other pages for this? }
  function HasOthers(F: TFrame; Node: THistoryNode): Boolean;
  var
    Child: TFrame;
  begin
    if Node = nil then
      Exit(False);
    Result := Node.Item.Source <> F.Item.Source;
    for Child in F.Children do
      Result := Result or HasOthers(Child, Node.Child(Child.Key));
  end;

begin
  History := Frame.History;
  if History = nil then
    Exit;
  Dec(History.CountOfAsked);
  Index := History.IndexOf(Target);
  if Frame.IsClosed or (Index < 0) then
    Exit;
  { what is on its way does not come any more }
  if History.Pending >= 0 then
    StopTraversing(Frame);
  IsWaiting := HasOthers(Frame, History.Entries[Index]);
  if not IsWaiting then
    History.Index := Index;
  Go(Frame, History.Entries[Index]);
end;

procedure TFrame.Traverse(Delta: LongInt);

  { has a frame that is not within this one another item there? }
  function ConcernsOthers(F: TFrame; Node: THistoryNode): Boolean;
  var
    Child: TFrame;
  begin
    if (F = Self) or (Node = nil) then
      Exit(False);
    Result := Node.Item <> F.Item;
    for Child in F.Children do
      Result := Result or ConcernsOthers(Child, Node.Child(Child.Key));
  end;

var
  History: TSessionHistory;
  Index: LongInt;
  T: TTraverseTask;
begin
  if Delta = 0 then
  begin
    Reload;
    Exit;
  end;
  History := Top.History;
  if History = nil then
    Exit;
  Index := History.Index;
  if (History.CountOfAsked > 0) or (History.Pending >= 0) then
    Index := History.IndexOf(History.Asked);
  if Index < 0 then
    Index := History.Index;
  Inc(Index, Delta);
  if (Index < 0) or (Index >= History.Count) then
    Exit;
  { from a sandbox one does not move what is around it }
  if (Self <> Top) and (TSandboxFlag.kTopNavigation in Window.Sandbox) and
    ConcernsOthers(Top, History.Entries[Index]) then
    Exit;
  History.Asked := History.Entries[Index];
  Inc(History.CountOfAsked);
  if (FNavigation <> nil) and (TNavigateTask(FNavigation).Kind <> TNavigationKind.kTraverse) then
    StopLoading;
  T := TTraverseTask.Create;
  T.Frame := Top;
  T.Target := History.Asked;
  PostTask(T);
end;

procedure TFrame.LeaveGroup;
begin
  Opener := nil;
  Inc(Groups);
  Group := Groups;
end;

function TFrame.FindBelow(const AName: UnicodeString): TFrame;
var
  F: TFrame;
begin
  for F in Children do
  begin
    if F.IsClosing or F.IsClosed then
      Continue;
    if F.Name = AName then
      Exit(F);
    Result := F.FindBelow(AName);
    if Result <> nil then
      Exit;
  end;
  Result := nil;
end;

function TFrame.FindByName(const AName: UnicodeString): TFrame;
var
  S: UnicodeString;
  F: TFrame;
begin
  S := LowerCase(AName);
  if (S = '') or (S = '_self') then
    Exit(Self);
  if S = '_blank' then
    Exit(nil);
  if S = '_top' then
    Exit(Top);
  if S = '_parent' then
  begin
    if Parent <> nil then
      Exit(Parent);
    Exit(Self);
  end;
  if Name = AName then
    Exit(Self);
  Result := FindBelow(AName);
  if Result <> nil then
    Exit;
  for F in Pages.Obj.Frames do
  begin
    if F.IsClosing or F.IsClosed or (F.Group <> Top.Group) then
      Continue;
    if F.Name = AName then
      Exit(F);
    Result := F.FindBelow(AName);
    if Result <> nil then
      Exit;
  end;
end;

procedure TFrame.WriteAnew;
begin
  StopLoading;
  DropChildren(Self);
end;

{ --- reading --- }

procedure IsDone(Parser: THTMLDocumentParser);
var
  W: TDOMWindow;
begin
  W := WindowOf(Parser.Document);
  if (W <> nil) and (W.Parser = Parser) then
    W.ReadingDone;
end;

{ a page around something that is no page }
procedure ReadAround(Window: TDOMWindow; const Text: UnicodeString);
begin
  ParseHTMLInto(Text, Window.Document, False);
  Window.ReadingDone;
end;

function Escaped(const S: UnicodeString): UnicodeString;
begin
  Result := UnicodeStringReplace(UnicodeStringReplace(S, '&', '&amp;', [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]);
end;

procedure ReadPage(Window: TDOMWindow; const Answer: TFetched);
var
  Kind, Encoding: RawByteString;
  D: TDocument;
  Text: UnicodeString;
  Options: THTMLParserOptions;
begin
  D := Window.Document;
  Kind := Answer.MimeType;
  if Kind = '' then
    Kind := 'text/html';
  D.ContentType := UnicodeString(Kind);
  if Kind = 'text/html' then
  begin
    Text := Answer.Text(TResourceContentType.kHTML, 'windows-1252', Encoding);
    D.CharacterSet := UnicodeString(Encoding);
    Options.ScriptingFlag := Window.MayRunScripts;
    D.ReadsShadowRoots := True;
    Options.ReadsShadowRoots := True;
    Window.Parser := THTMLDocumentParser.Create(D, Options);
    Window.Parser.Append(Text);
    if Window.Parser <> nil then
      Window.Parser.Finish;
  end
  else if IsXMLMimeType(Kind) then
  begin
    D.DocumentInterface := iXMLDocument;
    D.IsXML := True;
    Text := Answer.Text(TResourceContentType.kXML, 'UTF-8', Encoding);
    D.CharacterSet := UnicodeString(Encoding);
    ParseXMLInto(Text, D);
    Window.ReadingDone;
  end
  else if (Copy(Kind, 1, 5) = 'text/') or IsJavaScriptMimeType(Kind) or (Kind = 'application/json') then
  begin
    Text := Answer.Text(TResourceContentType.kPlainText, 'windows-1252', Encoding);
    D.CharacterSet := UnicodeString(Encoding);
    if (Text <> '') and (Text[1] = #10) then
      Text := #10 + Text;
    ReadAround(Window, '<!DOCTYPE html><html><head><meta name="color-scheme" content="light dark"></head><body>' +
      '<pre style="word-wrap: break-word; white-space: pre-wrap;">' + Escaped(Text) + '</pre></body></html>');
  end
  else if Copy(Kind, 1, 6) = 'image/' then
    ReadAround(Window, '<html style="height: 100%;"><head></head><body style="margin: 0px; height: 100%;">' +
      '<img src="' + Escaped(D.Url) + '"></body></html>')
  else
    ReadAround(Window, '');
end;

procedure OpenDocument(Window: TDOMWindow);
var
  Options: THTMLParserOptions;
begin
  if Window.Parser <> nil then
    Window.Parser.Stop;
  if Window.Frame <> nil then
    Window.Frame.WriteAnew;
  Window.IsInitial := False;
  Window.Document.CompatibilityMode := kNoQuirksMode;
  Options.ScriptingFlag := Window.MayRunScripts;
  Window.Document.ReadsShadowRoots := True;
  Options.ReadsShadowRoots := True;
  Window.Parser := THTMLDocumentParser.Create(Window.Document, Options);
  if (Window.Stage >= TLoadStage.kLoaded) and (Window.Frame <> nil) and (Window.Frame.Parent <> nil) and
    not Window.Frame.IsLate then
    Window.Frame.Parent.Window.AddBlocker;
  Window.Stage := TLoadStage.kReading;
end;

{ --- for the bindings --- }

function RealmOfNode(Obj: TScriptWrappable): TRealm;
begin
  if Obj is TNode then
    Exit(TNode(Obj).GetDocument.Realm);
  if Obj is TDOMWindow then
    Exit(TDOMWindow(Obj).Realm);
  Result := nil;
  if Assigned(RealmOfOther) then
    Result := RealmOfOther(Obj);
end;

function CountFrames(Realm: TRealm): LongWord;
begin
  Result := 0;
  if WindowOfRealm(Realm).Frame <> nil then
    Result := Length(WindowOfRealm(Realm).Frame.Children);
end;

function FrameItem(Realm: TRealm; Index: LongWord): TTagged;
begin
  Result := WindowOfRealm(Realm).Frame.Children[Index].Proxy;
end;

function ShownDocument(Realm: TRealm): TDocument;
begin
  Result := WindowOfRealm(Realm).Document;
end;

procedure InitializeFrames;
begin
  RealmOfObject := RealmOfNode;
  WindowLength := CountFrames;
  WindowItem := FrameItem;
  DocumentOf := ShownDocument;
  ParserIsDone := IsDone;
end;

end.
