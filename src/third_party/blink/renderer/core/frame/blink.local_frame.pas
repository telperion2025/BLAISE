{ blink.local_frame - what shows a page: the window that scripts have, the document in it, the frames that are in that
  document, and how one page follows another. After Chromium 150's third_party/blink/renderer/core/frame/local_frame.*,
  local_dom_window.*, core/loader/document_loader.*, frame_loader.*, core/dom/document.* and the HTML standard.
  Copyright 1998-2009 Apple Inc. and others, 2006-2009 Google Inc., The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - All frames are in one program and on one thread. Chromium puts pages of other sites into processes of their own;
    here only the checks of origins (blink.dom_origin) keep them apart.
  - An address is asked for at once, and what it leads to is read in a task. }
unit blink.local_frame;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$modeswitch nestedprocvars}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, gfx.geometry, url.gurl, blink.heap, blink.event_loop, blink.cookie_jar, blink.fetcher,
  blink.script_wrappable, blink.v8_binding, blink.event, blink.dom, blink.dom_origin, blink.html_document_parser,
  blink.session_history;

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

  { What performance tells of the loading of a page: when each of these was. }
  TLoadMoment = (kInteractive, kContentLoadedStart, kContentLoadedEnd, kComplete, kLoadStart, kLoadEnd);

  TWindowTask = procedure(Window: TDOMWindow);

  { What a sandbox forbids. A flag that is there takes something away, as in the text of the HTML standard; the words of
    the attribute sandbox, such as allow-forms, remove flags. }
  TSandboxFlag = (kNavigation, kPlugins, kOrigin, kScripts, kForms, kPopups, kPopupsStay, kTopNavigation,
    kTopNavigationIfActive, kPointerLock, kOrientationLock, kModals, kPresentation, kDownloads, kDocumentDomain);
  TSandbox = set of TSandboxFlag;

  { The global object of a page. Each page has one of its own; the frame that shows them stays the same }
  TDOMWindow = class(TEventTarget)
  private
    { history.state as this page has it, and of which entry that is }
    FState: TTagged;
    FStateItem: THistoryItem;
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
    { what the clock said when the last frame began. All that moves goes by this one }
    FrameTime: Double;
    { nobody sees it, but it is kept for when somebody comes back: nothing runs in it. What was to run }
    IsKept: Boolean;
    Held: array of TTask;
    { Somebody has come back to it. And with the second one it was only loaded again: then the frames in it begin with
      what the page says of them, and not with what they showed last }
    IsRestored, IsReloaded: Boolean;
    { how often something was scrolled in it, or moved by an animation without a new layout }
    MoveVersion: LongInt;
    { how often something was marked in it, or a picture in it has moved }
    MarkVersion: LongInt;
    { when it is painted again because a picture in it moves, on the clock of Now. 0 if that is not going to be }
    PictureDue: Double;
    { how many frames it has ever had }
    FrameCount: LongInt;
    { how many things there are that the event load waits for }
    Blockers: LongInt;
    { of scripts that must not write into the document }
    IgnoredWrites: LongInt;
    { WebSockets with a connection. As long as there is one the page is not kept }
    SocketCount: LongInt;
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
    { and whether that was ever }
    HasActed: Boolean;
    WasActive: Boolean;
    { how much others are told of its address: a word, or '' }
    ReferrerPolicy: RawByteString;
    { what its answer said of keeping it }
    CacheControl: RawByteString;
    { it only says why there is no page }
    IsOfError: Boolean;
    { another page comes by itself, this many milliseconds after the event load. Below 0: none }
    RefreshDelay: Double;
    RefreshUrl: TGURL;
    { LoopTime when it began }
    StartTime: Int64;
    { on the clock of Now. Below 0 if it has not come yet }
    Moments: array[TLoadMoment] of Double;
    constructor Create;
    function HistoryState: TTagged;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    function IsWindow: Boolean; override;
    function EventRealm: TRealm; override;
    function CompileHandler(Listener: TEventListener): TTagged; override;
    procedure ListenersChanged(const EventType: UnicodeString); override;
    { what a header Refresh or <meta http-equiv=refresh> says }
    procedure Refresh(const Text: UnicodeString);
    procedure StartRefresh;
    { whose it is, for more than one window with the same page of nobody }
    property Security: TDOMOrigin read GetSecurity write FSecurity;
    { remembers a load of this page, so that AbortLoads can end it while it is still on its way }
    procedure NoteLoad(Task: TTask);
    procedure AbortLoads;
    { one more or one less for the event load to wait for }
    procedure AddBlocker;
    procedure RemoveBlocker;
    procedure SetReadyState(Value: TReadyState);
    { remembers in Moments that this is happening now }
    procedure Note(M: TLoadMoment);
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
    { is it a file of this computer? }
    function IsOfFile: Boolean;
    { P is called later, if the page is still there }
    procedure Post(P: TWindowTask; Delay: Double = 0);
    { what is there once for a window: navigator, history and the like. nil if nobody has asked }
    property Parts[const Name: UnicodeString]: TScriptWrappable read GetPart write SetPart;
  end;

  TNavigationKind = (
    { a place of its own, unless the page is still loaded }
    kPush,
    { by the link or the form of a person }
    kLink, kForm,
    kReplace, kReload, kTraverse);

  { A place in the history of a page as another process can keep it. If the process of the page ends, the next one gets
    it back. Frames within the page are not in it: they show again what their elements say }
  TSavedPlace = record
    Request: TFetchRequest;
    Url, Referrer: UnicodeString;
    { what pushState or replaceState have left, as JSON. '' for null }
    State: UnicodeString;
    HasScroll: Boolean;
    ScrollX, ScrollY: Double;
    IsManual, HasName: Boolean;
    Name: UnicodeString;
  end;
  TSavedPlaces = array of TSavedPlace;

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
    procedure MakeEmptyWindow(const AOrigin: UnicodeString);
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
    { of the topmost: how many pixels of the screen one of a style sheet has. More than 1 on screens with small pixels,
      and when somebody has made the page larger }
    PixelRatio: Double;
    { of the topmost: nobody sees it now, as another tab is in front. SetHidden also tells the pages in it }
    IsHidden: Boolean;
    { with nothing around the page }
    IsPopup: Boolean;
    { those with the same number can find each other. Of a page without a parent }
    Group: LongInt;
    { of the topmost: where one can go back to }
    History: TSessionHistory;
    { what it shows, and by what it is known in the page around it }
    Item: THistoryItem;
    Key: UnicodeString;
    { a new tab that nobody looks at yet }
    IsInBackground: Boolean;
    { what it showed when that page was left. Its first navigation leads there }
    Restores: THistoryItem;
    { By which number the other processes know it. It is the same in all of them and never changes, whatever pages come
      and go in the frame }
    Id: Int64;
    { What it shows is in another process. This one only knows that it is there, what it is called and whose page is in
      it: a stand-in, with an empty window that belongs to nobody. See MakeRemote }
    IsRemote: Boolean;
    { Of one whose element is in another process: which part of it can be seen there }
    Seen: TRectF;
    { In a page process. How many places the history of the tab has before the first and after the last one here, which
      are pages of other processes. And whether one of those is shown now, so that this one rests: see Park }
    PlacesBefore, PlacesAfter: LongInt;
    IsParked: Boolean;
    { it begins with about:blank }
    constructor Create(AParent: TFrame; AOwner: TElement; const AName: UnicodeString; const BaseUrl: UnicodeString =
      '');
    { one whose page is in another process. Nobody has an element for it here, or AOwner is that }
    constructor CreateRemote(AParent: TFrame; AId: Int64; const AName, AOrigin: UnicodeString);
    procedure Trace(Visitor: TVisitor); override;
    { the outermost page, wherever that is }
    function Top: TFrame;
    { The outermost page around this one that is in this process, with no other process in between. All that has to do
      with the mouse, with what is drawn and with the size of things is counted from there }
    function Root: TFrame;
    { The page goes, as another process shows the next one. The frame stays, and whoever holds its window too. The page
      around it goes on waiting until RemoteIsLoaded }
    procedure MakeRemote;
    { what is known of a page elsewhere }
    procedure DescribeRemote(const AName, AOrigin: UnicodeString);
    { the page elsewhere has all that it needs, so the element of the frame hears its event load }
    procedure RemoteIsLoaded;
    { the page elsewhere begins to read something new }
    procedure RemoteIsLoading;
    { is there a page of another process somewhere in it? }
    function HasRemote: Boolean;
    procedure Navigate(const Url: TGURL; Kind: TNavigationKind = TNavigationKind.kPush; Source: TDOMWindow = nil);
      overload;
    procedure Navigate(const Request: TFetchRequest; Kind: TNavigationKind; Source: TDOMWindow); overload;
    { The answer is there already: another process has asked for this page. Flags: what it may not do }
    procedure ShowAnswer(const Request: TFetchRequest; const Answer: TFetched; Flags: TSandbox;
      Kind: TNavigationKind = TNavigationKind.kReplace);
    { A page of another process takes the place of this one. The page goes as if it had been left, and may be kept for
      coming back. Places: how many entries of the history stay, or -1 for all. Whoever holds this window still has it:
      it is empty then, and belongs to nobody }
    procedure Park(Places: LongInt);
    { goes back to that entry }
    procedure Unpark(Index: LongInt);
    { all places of its history }
    function SavePlaces: TSavedPlaces;
    { For a new frame: gives it that history, and goes to one of its places. Error: it is not loaded, but a page says
      what has happened, until somebody loads it again }
    procedure RestorePlaces(const Places: TSavedPlaces; Index, Error: LongInt);
    { of srcdoc }
    procedure NavigateToText(const Text: UnicodeString; Source: TDOMWindow; Kind: TNavigationKind);
    procedure StopLoading;
    procedure SetHidden(Value: Boolean);
    { back or forward }
    procedure Traverse(Delta: LongInt; IsHeld: Boolean = False);
    { Of the topmost page's process, for a frame whose page is elsewhere: it shows something else now. IsNew: that is a
      new entry }
    procedure PlaceIsElsewhere(AKey: Int64; const Url: TGURL; IsNew: Boolean);
    { Of the process that has told about AKey: shows that again. False if it is not known any more }
    function GoToPlace(AKey: Int64): Boolean;
    procedure Reload;
    { For when memory is short. The first one shows an error page in place of the page. The second one tells whether the
      page can be thrown away and loaded again without a loss, as far as that can be known. The third one throws away
      the styles and boxes of all pages that are kept for going back, and if IsHidden also those of the page itself }
    procedure GiveUp(Error: LongInt);
    function CanComeBack: Boolean;
    function ForgetLayouts(IsHidden: Boolean): Boolean;
    { changes the address and keeps the page }
    procedure SetUrl(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
    { what pushState does: nobody hears of it }
    procedure SetState(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
    { the page hears that it is about to go. True if it stays, or if it is gone already }
    function WarnOfEnd: Boolean;
    { it is taken out }
    procedure Detach;
    { a frame that is within the page, by its name }
    function FindBelow(const AName: UnicodeString): TFrame;
    { it forgets who has opened it }
    procedure LeaveGroup;
    { what target="..." means. nil: a new one }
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
  { The number of the frame that was made last. A page process begins to count where no other one does }
  LastFrameId: Int64;
  { In a page process. Another process has shown this frame, and now this one does }
  FrameIsTaken: procedure(Frame: TFrame);
  { the event load of a page has been whose frame has its element in another process }
  PartIsLoaded: procedure(Frame: TFrame);
  { of the scripts of a page that wait for its end: runs the next ones. False if there are no more }
  RunDeferred: function(Window: TDOMWindow): Boolean;
  { of javascript: addresses. False if it has no text }
  RunScriptUrl: function(Window: TDOMWindow; const Text: UnicodeString; out Answer: UnicodeString): Boolean;
  { in a page process: a script wants to go so far from here that the page is one of another process }
  GoesBeyond: procedure(Frame: TFrame; Delta: LongInt);
  { In a page process, of a page whose topmost frame is elsewhere. The history is there, so it has to hear of each new
    place, and of a script that wants to go back or forward. IsHeld: its sandbox forbids to move what is around it }
  PlaceIsMade: procedure(Frame: TFrame; Key: Int64; const Url: TGURL; IsNew: Boolean);
  TraversesElsewhere: procedure(Frame: TFrame; Delta: LongInt; IsHeld: Boolean);
  { in the process of the topmost frame: this one shall show a place that another process has told about }
  GoesToPlace: procedure(Frame: TFrame; Key: Int64; const Url: TGURL);
  { a frame has a new window: the units that keep something for each window prepare it }
  WindowIsMade: procedure(Window: TDOMWindow);
  { the event load of a page has been }
  PageIsLoaded: procedure(Window: TDOMWindow);
  { the event load is over, and Moments has all its times }
  LoadIsTimed: procedure(Window: TDOMWindow);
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
{ as a number, one bit for each flag, for another process; and back }
function NumberOfSandbox(const Flags: TSandbox): LongInt;
function SandboxOfNumber(Number: LongInt): TSandbox;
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
{ the same for one whose page is in another process. Only frames within it are here }
function NewRemotePage(Id: Int64; const Name, Origin: UnicodeString): TFrame;
{ the frame with that number, or nil }
function FrameOfId(Id: Int64): TFrame;
{ of its document; nil if no window shows that }
function WindowOf(Node: TNode): TDOMWindow; inline;
function WindowOfRealm(Realm: TRealm): TDOMWindow; inline;
{ the origin of an address as it is written, or 'null' for about: and the like. Those get the origin of the page that
  asked for them, which the one who calls has to see to }
function OriginText(const Url: TGURL): UnicodeString;
{ the address that is told to others, or none }
function PageThatAsks(Window: TDOMWindow): TGURL;
{ the same for its cookies: with the pages that it is in }
function CookieAskerOf(Window: TDOMWindow): TCookieAsker;
{ a request for what an element needs, with what its attributes say about it: crossorigin, referrerpolicy and others }
function RequestFor(W: TDOMWindow; const Url: TGURL; const Destination: RawByteString): TFetchRequest;
function RequestOf(Element: TElement; const Url: TGURL): TFetchRequest;
{ the last word of a header Referrer-Policy that means something, or '' }
function TakePolicy(const Text: RawByteString): RawByteString;
{ Does a server want an answer to be saved, by the header Content-Disposition? }
function IsDownload(const Disposition: RawByteString): Boolean;
{ Is there anything to be seen of an answer of that kind? What cannot be shown is saved. }
function CanShow(const Kind: RawByteString): Boolean;
{ empties the document of a window for document.open }
procedure OpenDocument(Window: TDOMWindow);
{ makes a document out of an answer, and begins to read it }
procedure ReadPage(Window: TDOMWindow; const Answer: TFetched);

procedure InitializeFrames;

var
  { Throws away the styles and boxes of a page. They are made anew when somebody needs them. False if there were none }
  ForgetLayoutOf: function(Window: TDOMWindow): Boolean;
  { of an object, which shows something else then }
  RefuseAnswer: function(Frame: TFrame; IsGood: Boolean): Boolean;
  { what is shown in place of a page that could not be had. Error is one of net.net_errors }
  ErrorPage: function(Frame: TFrame; const Url: TGURL; Error: LongInt): RawByteString;
  { An answer that is to be kept in a file and not to be shown. Name is what the page calls the file, or '' }
  KeepDownload: procedure(Frame: TFrame; const Answer: TFetched; const Name: UnicodeString);
  { The page has something to lose, such as a text that is not sent yet: does the person want to stay? Without this
    function nobody is asked }
  AsksToStay: function(Window: TDOMWindow): Boolean;
  { the text of a page is there, and the parser is about to begin }
  PageArrived: procedure(Window: TDOMWindow; const Text: UnicodeString);
  { how many pages are just being told that they go. No window opens meanwhile }
  Farewells: LongInt;

implementation

uses
  v8.bootstrapper, v8.isolate, v8.roots, v8.js_objects, url.origin, net.cookie_monster,
  base.strings.string_view, v8.builtins_json, v8.string_, blink.structured_clone,
  blink.idl,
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
    { nobody is asked: the page gives way to one that says why. 0, or one of net.net_errors }
    GivesUp: LongInt;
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

{ The document knows its window only as a plain object, because the unit blink.dom stands below this one and does not
  know the class TDOMWindow. This is the one place where the way back is taken. }
function WindowOf(Node: TNode): TDOMWindow;
begin
  Result := TDOMWindow(Node.GetDocument.Window);
end;

{ A realm is all that belongs to one global object of JavaScript. Each window has one of its own. }
function WindowOfRealm(Realm: TRealm): TDOMWindow;
begin
  { one realm has no page: see StoreOfStates }
  if Realm.Window is TDOMWindow then
    Result := TDOMWindow(Realm.Window)
  else
    Result := nil;
end;

{ --- tasks --- }

procedure TWindowMethodTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

{ A plain routine that a window has posted. If the page is no longer shown the task is dropped, or put aside when the
  page is only kept. }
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

{ The end of a navigation, whether it brought a page, failed or was called off. It must run exactly once for each
  navigation that was started, because the page around the frame counts it among the things that its event load waits
  for. }
procedure TNavigateTask.Done;
var
  W: TDOMWindow;
begin
  if Frame.FNavigation = Self then
    Frame.FNavigation := nil;
  { Whoever has gone back or forward has arrived now, so the history has nothing pending any more. }
  if (Kind = TNavigationKind.kTraverse) and (Frame.Top.History <> nil) then
    Frame.Top.History.Pending := -1;
  { Outer is cleared first: RemoveBlocker may run the event load of the outer page, and that could end up here again. }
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

{ The event hashchange. HTML wants it in a task of its own, after popstate, with both addresses as they were then. }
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

{ An origin of 'null' is the safe thing to begin with: it is equal to no other. RefreshDelay below zero means that
  nothing has asked for a refresh. }
const
  { ERR_FAILED of net.net_errors: nobody has said why }
  kErrFailed = -2;

constructor TDOMWindow.Create;
var
  M: TLoadMoment;
begin
  Origin := 'null';
  StartTime := LoopTime;
  for M := Low(TLoadMoment) to High(TLoadMoment) do
    Moments[M] := -1;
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
  Visitor.TraceValue(FState);
  Visitor.Trace(FStateItem);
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

{ Some events are only looked for once somebody listens, since finding out costs time: the size of the window for
  resize, and the first frame for pagereveal. }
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

{ The realm in which listeners run. nil means that none run at all, which is right for a page that is not shown. }
function TDOMWindow.EventRealm: TRealm;
begin
  Result := Realm;
  if not IsShown then
    Result := nil;
end;

{ Handlers that are written as an attribute, such as onload="...", are only compiled when they are needed for the first
  time. In a sandbox without scripts they never are. }
function TDOMWindow.CompileHandler(Listener: TEventListener): TTagged;
begin
  Result := NullValue;
  if Assigned(CompileAttribute) and MayRunScripts then
    Result := CompileAttribute(Self, Listener);
end;

{ Parts are few, so a list that is searched from the front does as well as a table. }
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

{ A window can outlive its frame's interest in it: scripts of other pages may still hold it. Nearly every task asks this
  first. }
function TDOMWindow.IsShown: Boolean;
begin
  Result := (Frame <> nil) and (Frame.Window = Self) and not IsKept;
end;

{ Every task that belongs to a page asks this first. For a page that is kept for going back, the task is put into Held
  and is posted again by SetKept when the page comes back; for a page that is gone it is simply lost. }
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

{ A page that is a file has an origin that is equal to no other, but as in the original it may still keep something in
  localStorage. All files of the computer share that. }
function TDOMWindow.IsNobodys: Boolean;
begin
  Result := (Origin = 'null') and (not IsOfFile or (TSandboxFlag.kOrigin in Sandbox));
end;

function TDOMWindow.IsOfFile: Boolean;
begin
  Result := Copy(Document.Url, 1, 5) = 'file:';
end;

function TDOMWindow.PassError(Event: TEvent): Boolean;
begin
  Result := False;
end;

{ Microseconds of the event loop as milliseconds, which is what performance.now and the time stamps of events are
  measured in. }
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

{ The object is made when somebody asks for the first time, and made anew when the origin has changed since. An origin
  of nobody gets IsKeyed, so that setting document.domain cannot open it for others. }
function TDOMWindow.GetSecurity: TDOMOrigin;
begin
  { The origin of a page in another process is known, but nobody here may look into its window. }
  if (Frame <> nil) and Frame.IsRemote then
  begin
    if (FSecurity = nil) or (FSecurity.Text <> 'null') then
    begin
      FSecurity := TDOMOrigin.Create('null');
      FSecurity.IsKeyed := True;
    end;
    Exit(FSecurity);
  end;
  if (FSecurity = nil) or (FSecurity.Text <> Origin) then
  begin
    FSecurity := TDOMOrigin.Create(Origin);
    FSecurity.IsKeyed := Origin = 'null';
  end;
  Result := FSecurity;
end;

{ Remembers a load that window.stop() or document.open() must be able to end. Those that are over are thrown out on this
  occasion, so that the list stays short without anybody tidying it up. }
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

{ The list is taken away before anything is aborted: aborting fires events, and their listeners may begin new loads
  which must survive. }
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

{ The last one lets the event load come, if the page has got as far as that. }
procedure TDOMWindow.RemoveBlocker;
begin
  Dec(Blockers);
  if Blockers = 0 then
    GoOn;
end;

{ Only the first time counts: document.open makes a page load once more, but its times stay. }
procedure TDOMWindow.Note(M: TLoadMoment);
begin
  if Moments[M] < 0 then
    Moments[M] := Now;
end;

procedure TDOMWindow.SetReadyState(Value: TReadyState);
begin
  if ReadyState = Value then
    Exit;
  ReadyState := Value;
  case Value of
    TReadyState.kInteractive: Note(TLoadMoment.kInteractive);
    TReadyState.kComplete: Note(TLoadMoment.kComplete);
  end;
  if Document <> nil then
    Document.Fire('readystatechange');
end;

{ The parser has reached the end of the text. What comes now are the scripts with defer and the modules, one after
  another; RunDeferred starts them and DeferredDone tells about each. }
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

{ Takes the page one step further if it can go. It is called after everything that might have been the last thing to
  wait for, and does nothing if there is still something. The two events that follow are fired in tasks of their own, as
  HTML has it. }
procedure TDOMWindow.GoOn;
begin
  { how far a page elsewhere is, that one says itself }
  if (Frame <> nil) and Frame.IsRemote then
    Exit;
  { The stage is looked at twice, because RunDeferred runs scripts, and they may call document.open and with it begin
    all over again. }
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

{ The event DOMContentLoaded. The place that the address names is shown before it, since everything that could have this
  id is there now. }
procedure TDOMWindow.ContentLoadedTask;
begin
  if not IsShown or (Stage <> TLoadStage.kContentLoading) then
    Exit;
  if Assigned(FragmentChanged) and not KeepsItsPlace then
    FragmentChanged(Self, False);
  Note(TLoadMoment.kContentLoadedStart);
  Document.Fire('DOMContentLoaded', True);
  Note(TLoadMoment.kContentLoadedEnd);
  { A listener has written the document anew, and that one goes its own way. }
  if Stage <> TLoadStage.kContentLoading then
    Exit;
  Stage := TLoadStage.kWaiting;
  GoOn;
end;

{ The event load and all that belongs to it: readyState becomes complete, the page is scrolled to where it is to be,
  then come load and pageshow, and at last the element of the frame in the outer page hears of it. Each event may take
  the page away, so IsShown is asked again and again. }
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
  { Somebody who has come back finds the page where it was left. Otherwise the place after the # in the address counts,
    but only if nobody has scrolled in between. }
  if IsRestored and Frame.Item.HasScroll and not Frame.Item.IsManual and Assigned(RestoreScroll) then
    RestoreScroll(Self, Frame.Item)
  else if Assigned(FragmentChanged) and not KeepsItsPlace then
    FragmentChanged(Self, True);
  Note(TLoadMoment.kLoadStart);
  DispatchEvent(TEvent.Create('load'), Document);
  Note(TLoadMoment.kLoadEnd);
  if Assigned(LoadIsTimed) and IsShown then
    LoadIsTimed(Self);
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
  { The element iframe hears load only after the page in it has heard its own. Its page has waited for that. A lazy one
    is not waited for, so there is no blocker to remove. }
  if (F.Owner <> nil) and IsShown then
  begin
    F.Owner.Fire('load');
    if (F.Parent <> nil) and not F.IsLate then
      F.Parent.Window.RemoveBlocker;
  end
  else if (F.Parent <> nil) and F.Parent.IsRemote and IsShown and Assigned(PartIsLoaded) then
    PartIsLoaded(F);
end;

{ Text is a number of seconds, and maybe a separator and an address with or without "url=" before it and quotes around
  it. The rules are those of HTML to the letter: digits after a point are read and forgotten, and nearly everything that
  looks wrong means that nothing happens. }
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
  { The time. It has to begin with a digit, or with a point, which is as good as 0. }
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
    { If "url" is there but no "=" after it, all of it is an address that happens to begin like that. So Rest is only
      replaced at the very end. }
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
    { What follows the second quote is not part of the address. Without a second one all of it is. }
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

{ The time is over, so the other page is asked for. }
procedure TRefreshTask.Run;
var
  Kind: TNavigationKind;
begin
  { not if another one has come in between }
  if not Window.IsShown or (Window.RefreshDelay <> Delay) then
    Exit;
  Window.RefreshDelay := -1;
  Kind := TNavigationKind.kPush;
  { Who goes back would only be sent forward again by a page that sends one on at once. So it leaves no place in the
    history. }
  if Delay <= 1000 then
    Kind := TNavigationKind.kReplace;
  { The same address once more is a reload. }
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

{ A page at the top: a window of its own, as the user or window.open makes one. }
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
    { Pages that know each other are in one group, and only there can a page be found by its name. What the opener must
      not do its popup must not do either, unless the sandbox lets popups escape. }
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

function NewRemotePage(Id: Int64; const Name, Origin: UnicodeString): TFrame;
begin
  if Pages.Obj = nil then
    Pages.Obj := TPages.Create;
  Result := TFrame.CreateRemote(nil, Id, Name, Origin);
  Result.LeaveGroup;
  Insert(Result, Pages.Obj.Frames, Length(Pages.Obj.Frames));
end;

function FrameOfId(Id: Int64): TFrame;

  function Find(F: TFrame): TFrame;
  var
    Child: TFrame;
  begin
    if F.Id = Id then
      Exit(F);
    for Child in F.Children do
    begin
      Result := Find(Child);
      if Result <> nil then
        Exit;
    end;
    Result := nil;
  end;

var
  F: TFrame;
begin
  Result := nil;
  if Pages.Obj <> nil then
    for F in Pages.Obj.Frames do
    begin
      Result := Find(F);
      if Result <> nil then
        Exit;
    end;
end;

{ --- TFrame --- }

function ReferrerOf(Window: TDOMWindow): UnicodeString; forward;

{ A frame has a page from its first moment on: about:blank, which is there at once and not in a task. Scripts can reach
  into it, and what they put into its window stays there when the first real page of the same origin comes. }
constructor TFrame.Create(AParent: TFrame; AOwner: TElement; const AName, BaseUrl: UnicodeString);

  { it may have been here before }
  { Gives the frame the key under which the history knows it: its name, if that is not taken, or else its number within
    the page. If the page was come back to, the history also knows what this frame showed, and that is loaded in place
    of what its element says. }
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
    if Parent.Window.IsRestored and not Parent.Window.IsReloaded and (Node.Child(Key) <> nil) then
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
  PixelRatio := 1;
  Inc(LastFrameId);
  Id := LastFrameId;
  { What the sandbox of the element and that of the page around it forbid adds up. }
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
    { The empty page belongs to whoever has made it, unless the sandbox takes its origin away. }
    if TSandboxFlag.kOrigin in Sandbox then
      Window.Origin := 'null'
    else
      Window.Security := Parent.Window.Security;
    Window.ReferrerPolicy := Parent.Window.ReferrerPolicy;
  end;
  { An empty text still makes the elements html, head and body. This page has nothing to load, so its events are taken
    as past. }
  ParseHTMLInto('', Window.Document, True);
  Window.Parser := nil;
  Window.Stage := TLoadStage.kLoaded;
  Window.ReadyState := TReadyState.kComplete;
  Window.IsLoadDone := True;
  { From here on it is as if it had been navigated to: the history needs to know how to get it again. }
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

{ It has no history of its own: that is in the process of the outermost page. }
constructor TFrame.CreateRemote(AParent: TFrame; AId: Int64; const AName, AOrigin: UnicodeString);
var
  Source: TPageSource;
begin
  Parent := AParent;
  Name := AName;
  PixelRatio := 1;
  Id := AId;
  IsRemote := True;
  if Parent <> nil then
  begin
    Insert(Self, Parent.Children, Length(Parent.Children));
    Key := '#' + UnicodeString(IntToStr(Parent.Window.FrameCount));
    Inc(Parent.Window.FrameCount);
  end;
  MakeEmptyWindow(AOrigin);
  Source := TPageSource.Create;
  Source.Request := TFetchRequest.Get(GURL(UnicodeString('about:blank')));
  Source.Origin := 'null';
  Item := THistoryItem.Create(Source.Request.Url, NullValue, Source);
end;

function TFrame.Top: TFrame;
begin
  Result := Self;
  while Result.Parent <> nil do
    Result := Result.Parent;
end;

function TFrame.Root: TFrame;
begin
  Result := Self;
  while (Result.Parent <> nil) and not Result.Parent.IsRemote do
    Result := Result.Parent;
end;

function TFrame.HasRemote: Boolean;
var
  Child: TFrame;
begin
  Result := IsRemote;
  for Child in Children do
    Result := Result or Child.HasRemote;
end;

{ A window with an empty page that has all it waits for. AOrigin is what others may hear of it; nobody can reach into
  it by that, as it is a page of nobody: see GetSecurity. }
procedure TFrame.MakeEmptyWindow(const AOrigin: UnicodeString);
begin
  NewWindow(GURL(UnicodeString('about:blank')), False);
  Window.Origin := AOrigin;
  Window.Sandbox := Sandbox;
  ParseHTMLInto('', Window.Document, True);
  Window.Parser := nil;
  Window.Stage := TLoadStage.kLoaded;
  Window.ReadyState := TReadyState.kComplete;
  Window.IsLoadDone := True;
end;

procedure Unload(F: TFrame; IsKept: Boolean = False); forward;
procedure DropChildren(F: TFrame); forward;

procedure TFrame.MakeRemote;
var
  Old: TDOMWindow;
  IsWaitedFor, WasRemote: Boolean;
begin
  if IsClosed then
    Exit;
  WasRemote := IsRemote;
  { does the page around it wait for the page that goes now? A navigation that is on its way waits by itself }
  Old := Window;
  IsWaitedFor := Old.Stage < TLoadStage.kLoaded;
  if not WasRemote then
  begin
    if not Old.IsInitial then
    begin
      Unload(Self);
      if IsClosed then
        Exit;
    end;
    DropChildren(Self);
    if Old.Parser <> nil then
      Old.Parser.Stop;
    Old.Parser := nil;
    Old.Frame := nil;
    IsRemote := True;
    MakeEmptyWindow('null');
  end;
  { One thing to wait for is there before the other one goes, or the event load would come too early. }
  if (Parent <> nil) and not IsLate and not IsWaitedFor then
    Parent.Window.AddBlocker;
  Window.Stage := TLoadStage.kWaiting;
  StopLoading;
end;

procedure TFrame.DescribeRemote(const AName, AOrigin: UnicodeString);
begin
  if not IsRemote then
    Exit;
  Name := AName;
  Window.Origin := AOrigin;
end;

procedure TFrame.RemoteIsLoading;
begin
  if not IsRemote or IsClosed or (Window.Stage < TLoadStage.kLoaded) then
    Exit;
  Window.Stage := TLoadStage.kWaiting;
  if (Parent <> nil) and not IsLate then
    Parent.Window.AddBlocker;
end;

procedure TFrame.RemoteIsLoaded;
begin
  if not IsRemote or IsClosed or (Window.Stage >= TLoadStage.kLoaded) then
    Exit;
  Window.Stage := TLoadStage.kLoaded;
  if Owner <> nil then
    Owner.Fire('load');
  if (Parent <> nil) and not IsLate then
    Parent.Window.RemoveBlocker;
end;

{ --- what a page may do --- }

function NumberOfSandbox(const Flags: TSandbox): LongInt;
var
  Flag: TSandboxFlag;
begin
  Result := 0;
  for Flag in Flags do
    Result := Result or 1 shl Ord(Flag);
end;

function SandboxOfNumber(Number: LongInt): TSandbox;
var
  Flag: TSandboxFlag;
begin
  Result := [];
  for Flag := Low(TSandboxFlag) to High(TSandboxFlag) do
    if Number and (1 shl Ord(Flag)) <> 0 then
      Include(Result, Flag);
end;

{ Everything is forbidden at first, and each word that is known takes one thing back. Unknown words are passed over. }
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

{ Only iframe has the attribute. Without it there is no sandbox at all, which is something else than an empty one. }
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

{ Also True if both are the same. }
function IsWithin(Frame, Outer: TFrame): Boolean;
begin
  while (Frame <> nil) and (Frame <> Outer) do
    Frame := Frame.Parent;
  Result := Frame <> nil;
end;

{ A header Content-Disposition that is there, that is not "inline" and that does begin with a word means that the answer
  is a file to be saved. "filename=x" without such a word before it does not count, as in Chromium. }
function IsDownload(const Disposition: RawByteString): Boolean;
var
  Kind: RawByteString;
begin
  Kind := LowerCase(Trim(System.Copy(Disposition + ';', 1, Pos(';', Disposition + ';') - 1)));
  Result := (Kind <> '') and (Kind <> 'inline') and (Pos('=', Kind) = 0);
end;

{ Is there anything to be seen of an answer of that kind? What cannot be shown is saved. }
function CanShow(const Kind: RawByteString): Boolean;
begin
  Result := (Kind = '') or (Copy(Kind, 1, 5) = 'text/') or (Copy(Kind, 1, 6) = 'image/') or IsXMLMimeType(Kind) or
    IsJavaScriptMimeType(Kind) or (Kind = 'application/json') or (Copy(Kind, 1, 10) = 'multipart/');
end;

{ Whoever is in no sandbox may, and everybody may within his own page. For the topmost page there are two permissions of
  their own: one that always counts, and one that counts only shortly after the person has pressed something. }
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

{ The person has pressed something. That counts for the page where it happened and for all pages around it, and also for
  those within it that are of the same origin. LoopTime can be 0, which would read as never, hence the + 1. }
procedure Activate(Window: TDOMWindow);

  procedure Go(W: TDOMWindow);
  begin
    W.ActiveAt := LoopTime + 1;
    W.HasActed := True;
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

{ Popups, fullscreen and the like are only allowed for five seconds after the person has done something. }
function IsActive(Window: TDOMWindow): Boolean;
const
  { µs }
  kActiveFor = 5000000;
begin
  Result := (Window.ActiveAt <> 0) and (LoopTime - Window.ActiveAt < kActiveFor);
end;

{ Opening a popup uses the permission up, in all frames of the page: one press does not open two windows. }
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

{ Such pages get their origin and their base address from whoever has asked for them. }
function IsOfNobody(const Url: TGURL): Boolean;
begin
  Result := Url.IsAboutBlank or Url.IsAboutSrcdoc or Url.SchemeIs('javascript');
end;

{ Some interfaces are only there on such pages. This follows the rule for "potentially trustworthy" addresses. }
function IsSecureUrl(const Url: TGURL): Boolean;
var
  Host: RawByteString;
begin
  Host := Url.Host;
  Result := Url.SchemeIs('https') or Url.SchemeIs('file') or (Host = 'localhost') or (Host = '[::1]') or
    (Copy(Host, 1, 4) = '127.') or (Copy(Host, Length(Host) - 9, 10) = '.localhost');
end;

{ Gives the frame a new document, and mostly also a new window for it. IsReused: the document takes the place of the
  empty first one, and scripts that already hold the window of the frame find the new page in it. }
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
    { Scripts elsewhere hold the proxy of the frame and never the global object itself. The proxy stays and is made to
      point to the new realm, which is why contentWindow is the same object after each navigation. }
    Window.Realm := TRealm.Create(Window, Proxy, IsSecure);
    Proxy := Window.Realm.GlobalProxy;
  end;
  { A document for HTML until something else is known. ReadPage changes it when the type of the answer says so. }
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
  Window.IsReloaded := False;
  Window.FrameCount := 0;
  Window.Security := nil;
  Window.Blockers := 0;
  Window.Stage := TLoadStage.kReading;
  Window.ReadyState := TReadyState.kLoading;
  if not IsOfNobody(Url) then
    Window.Origin := OriginText(Url);
  { Files do not belong together: a page that somebody has saved must not look into others by way of a frame. }
  if Url.SchemeIsFile then
    Window.Origin := 'null';
  if Assigned(WindowIsMade) then
    WindowIsMade(Window);
end;

{ How the history finds this frame: the keys of all frames from the outside to it, without the topmost. }
function TFrame.Path: THistoryPath;
begin
  if Parent = nil then
    Exit(nil);
  Result := Parent.Path;
  Insert(Key, Result, Length(Result));
end;

var
  { Where states of the history are kept. It has global objects like those of a page, but no page. }
  StoreOfStates: TPersistent<TRealm>;

{ A copy for another realm. An object knows the page that it was made in, and would keep all of that in memory for as
  long as it is in the history. Texts and numbers know nothing, and do not need to be copied. }
function CopyOfState(State: TTagged; Source, Target: TRealm): TTagged;
var
  Made: TTagged;

  procedure Copy_;
  begin
    Made := StructuredClone(State, Target);
  end;

begin
  if not IsReceiver(State) then
    Exit(State);
  Made := NullValue;
  RunInRealm(Source, Copy_);
  Result := Made;
end;

{ What pushState or replaceState have left with the entry that the page is at: the same object each time that it asks,
  until somebody goes elsewhere. }
function TDOMWindow.HistoryState: TTagged;
begin
  if (Frame = nil) or (Frame.Item = nil) then
    Exit(NullValue);
  if FStateItem <> Frame.Item then
  begin
    FState := Frame.Item.State;
    if IsReceiver(FState) then
      FState := CopyOfState(FState, StoreOfStates.Obj, Realm);
    FStateItem := Frame.Item;
  end;
  Result := FState;
end;

type
  { What frames of this process have shown while the history was in another one. It only knows the numbers. }
  TPlaceStore = class(TGarbageCollected)
  public
    Items: array of THistoryItem;
    procedure Trace(Visitor: TVisitor); override;
  end;

const
  { The oldest ones are forgotten. Whoever goes back to one of those gets its address loaded anew. }
  kMaxKeptPlaces = 200;

var
  PlaceStore: TPersistent<TPlaceStore>;
  LastPlace: LongWord;

procedure TPlaceStore.Trace(Visitor: TVisitor);
var
  I: THistoryItem;
begin
  inherited Trace(Visitor);
  for I in Items do
    Visitor.Trace(I);
end;

{ Gives it a number that no other process gives, and keeps it. }
procedure KeepPlace(Item: THistoryItem);
begin
  Inc(LastPlace);
  Item.Key := LastFrameId and not Int64($FFFFFFFF) + LastPlace;
  if PlaceStore.Obj = nil then
    PlaceStore.Obj := TPlaceStore.Create;
  if Length(PlaceStore.Obj.Items) >= kMaxKeptPlaces then
    Delete(PlaceStore.Obj.Items, 0, 1);
  Insert(Item, PlaceStore.Obj.Items, Length(PlaceStore.Obj.Items));
end;

function TFrame.GoToPlace(AKey: Int64): Boolean;
var
  I: THistoryItem;
begin
  Result := False;
  if (PlaceStore.Obj = nil) or IsClosed then
    Exit;
  for I in PlaceStore.Obj.Items do
    if I.Key = AKey then
    begin
      if not IsRemote and (I.Source = Item.Source) then
      begin
        if Assigned(SaveScroll) then
          SaveScroll(Window, Item);
        Item := I;
        SetUrl(I.Url, I.State, TNavigationKind.kTraverse);
      end
      else
        GoTo_(I, TNavigationKind.kTraverse);
      Exit(True);
    end;
end;

procedure TFrame.PlaceIsElsewhere(AKey: Int64; const Url: TGURL; IsNew: Boolean);
var
  Old: THistoryItem;
begin
  if not IsRemote or IsClosed or (Top.History = nil) then
    Exit;
  Old := Item;
  Item := THistoryItem.Create(Url, NullValue, nil);
  Item.Key := AKey;
  if IsNew then
    Top.History.Push(Path, Item)
  else
    Top.History.Replace(Old, Item);
end;

{ Notes in the history that the frame shows something else now. With kPush there is a new entry, and those after the
  present one are gone; else the new item takes the place of the old one in all entries that have it. }
procedure TFrame.AddItem(const Url: TGURL; State: TTagged; Kind: TNavigationKind; Source: TGarbageCollected);
var
  Old: THistoryItem;
begin
  Old := Item;
  if IsReceiver(State) and (StoreOfStates.Obj = nil) then
    StoreOfStates.Obj := TRealm.Create(TScriptWrappable.Create, 0, True);
  Item := THistoryItem.Create(Url, CopyOfState(State, Window.Realm, StoreOfStates.Obj), Source);
  Window.FState := State;
  Window.FStateItem := Item;
  if Source = Old.Source then
    Item.IsManual := Old.IsManual;
  if Top.History = nil then
  begin
    if Assigned(PlaceIsMade) then
    begin
      KeepPlace(Item);
      PlaceIsMade(Self, Item.Key, Url, Kind = TNavigationKind.kPush);
      { history.length is right at once then, and not only when the other process has told how many there are }
      if Kind = TNavigationKind.kPush then
        Inc(Top.PlacesBefore);
    end;
    Exit;
  end;
  if Kind = TNavigationKind.kPush then
    Top.History.Push(Path, Item)
  else
    Top.History.Replace(Old, Item);
end;

{ The page hears pagehide, visibilitychange and unload, and then those within it do. While this goes on Farewells is
  above zero, and no script can open a window. A page that was not even loaded hears nothing. }
procedure Unload(F: TFrame; IsKept: Boolean);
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
  { IsUnloading stays set, so that nobody can navigate the page on its way out. IsLeaving only tells that the listeners
    are running just now. }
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

{ The frames in a page go with it. From the inside to the outside, without events: those have been. }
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

{ document.hidden, and the event visibilitychange. Pages stop films then, or save what was written. }
procedure TFrame.SetHidden(Value: Boolean);

  procedure Tell(Frame: TFrame);
  var
    Child: TFrame;
    Children: array of TFrame;
  begin
    if Frame.Window.Document <> nil then Frame.Window.Document.Fire('visibilitychange', True);
    Children := Copy(Frame.Children);
    for Child in Children do Tell(Child);
    { the functions of requestAnimationFrame have waited until somebody sees it }
    if not Value and Frame.Window.IsShown and Assigned(WantsFrame) then WantsFrame(Frame.Window);
  end;

begin
  if IsHidden = Value then Exit;
  IsHidden := Value;
  Tell(Self);
end;

{ Done runs also here, so that the page around it does not wait for ever for something that was called off. }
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

{ The element of the frame was taken out of its page, or the window was closed. Listeners run in here, and they may do
  the same once more; so everything is looked at again after them. }
procedure TFrame.Detach;
var
  I: LongInt;
  Outer: TFrame;
  IsWaitedFor: Boolean;
begin
  Outer := Parent;
  { Whether the outer page counts this frame among those that it waits for. If a navigation is on its way, that one
    holds the blocker, and StopLoading below gives it back. }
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

{ Whether the page can be put away whole and be shown again when somebody goes back. That is only safe if nothing
  outside can reach it and nothing in it is unfinished. A page that listens to unload has probably thrown things away
  there, and one with "no-store" does not want to be kept. }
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
    { a frame in another process is not kept with the page }
    Result := F.Window.IsLoadDone and not F.Window.HasListeners('unload') and (F.FNavigation = nil) and
      (F.Window.SocketCount = 0) and not F.IsRemote;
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

{ Value True freezes a page: from then on its tasks end up in Held. False thaws it: they are posted again in their
  order, and the page hears pageshow with persisted, from which it can see that it was not loaded anew. }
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

{ The page moves from the frame into the item of the history that it belongs to. ForgetPages then throws away others
  that are too far off, as each one takes a lot of memory. }
procedure TFrame.Keep;
var
  Other: TFrame;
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
  { the boxes are most of what a page needs, and nobody sees them now }
  if IsMemoryShort then
    ForgetLayouts(False);
  { then all tabs have to give something }
  if IsMemoryShort then
    for Other in Pages.Obj.Frames do
      if Other.History <> nil then
        Other.History.ForgetPages;
end;

{ The other way round: the page of the frame goes, or is kept itself, and the one that was kept takes its place just as
  it was. Nothing is loaded or run anew. }
procedure TFrame.Revive(AItem: THistoryItem);
var
  Page: TKeptPage;
  I: LongInt;
  StaysHere: Boolean;
begin
  { Taken out before anything else happens. Keeping the present page can throw away others if memory is short, and that
    must not be the very page that is wanted now. }
  Page := TKeptPage(AItem.Kept);
  AItem.Kept := nil;
  StaysHere := False;
  { in a frame that rests there is nothing now }
  if not Window.IsInitial then
  begin
    if not Window.IsOfError and Assigned(SaveScroll) then
      SaveScroll(Window, Item);
    StaysHere := MayBeKept;
    Unload(Self, StaysHere);
  end;
  if IsClosed then
    Exit;
  if StaysHere then
    Keep
  else
    DropChildren(Self);
  if Window.Parser <> nil then
    Window.Parser.Stop;
  Window.Frame := nil;
  if History.Pending >= 0 then
    History.Index := History.Pending;
  History.Pending := -1;
  Item := AItem;
  Window := Page.Window;
  Window.Frame := Self;
  SetLength(Children, Length(Page.Children));
  for I := 0 to High(Children) do
    Children[I] := Page.Children[I];
  { The proxy that others hold must lead to the old global object again. }
  AttachGlobal(Window.Realm.Context);
  if Item.HasName then
    Name := Item.Name;
  SetKept(Window, False);
  SetAllKept(Self, False);
end;

procedure TFrame.Park(Places: LongInt);
var
  Old: TDOMWindow;
  StaysHere: Boolean;
begin
  if IsClosed or IsParked then
    Exit;
  StopLoading;
  Old := Window;
  StaysHere := False;
  if not Old.IsInitial then
  begin
    if not Old.IsOfError and Assigned(SaveScroll) then
      SaveScroll(Old, Item);
    { a place that does not stay needs no page }
    StaysHere := MayBeKept and ((Places < 0) or (Places > History.Index));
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
  Old.Frame := nil;
  IsParked := True;
  History.Pending := -1;
  if (Places >= 0) and (Places < History.Count) then
    SetLength(History.Entries, Places);
  MakeEmptyWindow('null');
  Window.IsInitial := True;
end;

procedure TFrame.Unpark(Index: LongInt);
begin
  if IsClosed or not IsParked or (Index < 0) or (Index >= History.Count) then
    Exit;
  IsParked := False;
  { the index moves when the page is there, as always }
  History.Index := Index;
  History.Pending := Index;
  Item := History.Entries[Index].Item;
  if Item.Kept <> nil then
    Revive(Item)
  else
    GoTo_(Item, TNavigationKind.kTraverse);
end;

function TFrame.SavePlaces: TSavedPlaces;
var
  I: LongInt;
  Place: THistoryItem;
  Text: TTagged;
  IsText: Boolean;

  { what JSON cannot say is lost, and what has no text at all becomes null }
  procedure Write_;
  begin
    Text := StringifyJSON(Place.State, UndefinedValue, UndefinedValue);
  end;

begin
  { it is noted only when somebody goes elsewhere }
  if not Window.IsInitial and not Window.IsOfError and Assigned(SaveScroll) then
    SaveScroll(Window, Item);
  Result := nil;
  SetLength(Result, History.Count);
  for I := 0 to High(Result) do
  begin
    Place := History.Entries[I].Item;
    Result[I].Request := TPageSource(Place.Source).Request;
    Result[I].Referrer := TPageSource(Place.Source).Referrer;
    Result[I].Url := UrlText(Place.Url);
    Result[I].HasScroll := Place.HasScroll;
    Result[I].ScrollX := Place.ScrollX;
    Result[I].ScrollY := Place.ScrollY;
    Result[I].IsManual := Place.IsManual;
    Result[I].HasName := Place.HasName;
    Result[I].Name := Place.Name;
    Result[I].State := '';
    if Place.State = NullValue then
      Continue;
    if StoreOfStates.Obj = nil then
      IsText := RunInRealm(Window.Realm, Write_)
    else
      IsText := RunInRealm(StoreOfStates.Obj, Write_);
    if IsText and IsString(Text) then
      Result[I].State := ToUnicodeString(Text);
  end;
end;

procedure TFrame.RestorePlaces(const Places: TSavedPlaces; Index, Error: LongInt);
var
  I: LongInt;
  Made: THistoryItem;
  Source: TPageSource;
  State: TTagged;

  procedure Read_;
  begin
    State := ParseJSON(NewText(Places[I].State));
  end;

begin
  if IsClosed or not Window.IsInitial or (Index < 0) or (Index > High(Places)) then
    Exit;
  if StoreOfStates.Obj = nil then
    StoreOfStates.Obj := TRealm.Create(TScriptWrappable.Create, 0, True);
  for I := 0 to High(Places) do
  begin
    Source := TPageSource.Create;
    Source.Request := Places[I].Request;
    Source.Referrer := Places[I].Referrer;
    State := NullValue;
    if (Places[I].State <> '') and not RunInRealm(StoreOfStates.Obj, Read_) then
      State := NullValue;
    Made := THistoryItem.Create(GURL(Places[I].Url), State, Source);
    Made.HasScroll := Places[I].HasScroll;
    Made.ScrollX := Places[I].ScrollX;
    Made.ScrollY := Places[I].ScrollY;
    Made.IsManual := Places[I].IsManual;
    Made.HasName := Places[I].HasName;
    Made.Name := Places[I].Name;
    if I = 0 then
      History := TSessionHistory.Create(Made)
    else
    begin
      SetLength(History.Entries, I + 1);
      History.Entries[I] := THistoryNode.Create('', Made);
    end;
  end;
  IsParked := True;
  if Error = 0 then
  begin
    Unpark(Index);
    Exit;
  end;
  IsParked := False;
  History.Index := Index;
  Item := History.Entries[Index].Item;
  GiveUp(Error);
end;

{ A header may have several words, so that old browsers find one that they know. The last one that is known counts. }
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

{ See the header Origin-Agent-Cluster. A page that asks for it cannot open itself to its site with document.domain. All
  pages of one origin in windows that can reach each other must be of one mind about it. So the first answer is written
  down at the first window of them all, and later ones only read it. }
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

{ An answer is there, and it becomes the page of the frame. This is the heart of a navigation: the old page is told that
  it goes and is put away or thrown away, the new window gets its origin, its sandbox and its policies from the answer
  and from whoever has asked, the history is brought up to date, and then the reading begins. }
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
  { from now on its page is here }
  if IsRemote then
  begin
    DropChildren(Self);
    IsRemote := False;
    Origin := 'null';
    if Assigned(FrameIsTaken) then
      FrameIsTaken(Self);
  end;
  { The place in the old page is noted while there still is one. }
  if not Old.IsInitial and not Old.IsOfError and Assigned(SaveScroll) then
    SaveScroll(Old, Item);
  StaysHere := False;
  { The empty first page goes without a word. }
  if not Old.IsInitial then
  begin
    StaysHere := (Kind in [TNavigationKind.kPush, TNavigationKind.kTraverse]) and MayBeKept;
    Unload(Self, StaysHere);
    if IsClosed then
      Exit;
  end;
  { Either all of it is kept, with the frames in it, or the frames go now. }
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
  IsReused := Old.IsInitial and not (TSandboxFlag.kOrigin in Flags) and (Answer.Error = 0) and
    (IsOfNobody(Url) or (OriginText(Url) = Origin));
  { From here on the old window is no longer shown, and none of its tasks run. }
  if not IsReused then
    Old.Frame := nil;
  { Nobody goes back to the empty page that was only there for a moment. }
  if (Kind = TNavigationKind.kPush) and Old.IsInitial then
    Kind := TNavigationKind.kReplace;
  NewWindow(Url, IsReused);
  { An address such as about:blank says nothing of an origin. The page gets that of whoever has asked for it, and with
    it the base address for what is relative in it. }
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
  Window.IsOfError := Answer.Error <> 0;
  { MayBeKept looks at this when the page goes one day. }
  if not FindHeader(Answer.Headers, 'Cache-Control', Window.CacheControl) then
    Window.CacheControl := '';
  { the server that could not be reached, or that did not want to be here, has not said any of this }
  if (TSandboxFlag.kOrigin in Flags) or Window.IsOfError then
    Window.Origin := 'null';
  { Only for pages that came over a safe way: the header '?1' is the word for yes in structured headers. }
  if not IsOfNobody(Url) and (Window.Origin <> 'null') and Window.Realm.IsSecure then
  begin
    if not FindHeader(Answer.Headers, 'Origin-Agent-Cluster', Policy) then
      Policy := '';
    Window.Security.IsKeyed := IsKeyed(Window.Origin, Copy(Trim(Policy), 1, 2) = '?1');
  end;
  { Run has put the policy of the one that has asked into StatusText, for pages that have no headers of their own. }
  if FindHeader(Answer.Headers, 'Referrer-Policy', Policy) then
    Window.ReferrerPolicy := TakePolicy(Policy)
  else if IsOfNobody(Url) then
    Window.ReferrerPolicy := Answer.StatusText;
  Window.Referrer := Task.Referrer;
  { A new place in the history, with all that is needed to get this page again. }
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
    { What a javascript: address gave is not kept: going back to it loads the page that was there before it. }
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
  { Somebody has gone back or forward. The entry is there already, and only the index moves, and that only now, when the
    page has really come. }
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
  end
  { a page that is loaded again is still read at the same place }
  else if (Kind = TNavigationKind.kReload) and (Task.Item <> nil) then
  begin
    Window.IsRestored := True;
    Window.IsReloaded := True;
  end;
  { the page around it waits for this one now, and no more for the other }
  if (Parent <> nil) and not WasLoading and not IsLate then
    Parent.Window.AddBlocker;
  if FindHeader(Answer.Headers, 'Refresh', Policy) then
    Window.Refresh(UnicodeString(Policy));
  ReadPage(Window, Answer);
end;

{ Fires beforeunload in the page and in all within it. A listener may take the frame away. It may also want the person
  to be asked whether to leave. That only happens if the person has ever done something in the page, and only once,
  however many frames want it. }
function TFrame.WarnOfEnd: Boolean;
var
  Stays, WasAsked: Boolean;

  procedure Go(F: TFrame);
  var
    Child: TFrame;
    W: TDOMWindow;
    Event: TEvent;
  begin
    W := F.Window;
    if F.IsClosed or W.IsWarned then
      Exit;
    W.IsWarned := True;
    Event := TEvent.CreateOf(iBeforeUnloadEvent, 'beforeunload', False, True);
    if (not W.DispatchEvent(Event, W.Document) or (Event.Fields.FieldText('returnValue') <> '')) and W.HasActed and
      not WasAsked and Assigned(AsksToStay) then
    begin
      WasAsked := True;
      Stays := AsksToStay(W);
    end;
    for Child in Copy(F.Children) do
      Go(Child);
    W.IsWarned := False;
  end;

begin
  Stays := False;
  WasAsked := False;
  Inc(Farewells);
  Go(Self);
  Dec(Farewells);
  Result := IsClosed or Stays;
end;

{ A navigation in its own task. In this order: the old page is warned; a page that was kept comes back as it is; a
  javascript: address runs its script; about:blank and srcdoc need no asking; everything else is fetched. If the answer
  would take a while the task posts itself again for the time when it would be there. Last, the answer becomes a page,
  or is found to be none. }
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
  Answer := Default(TFetched);
  WasInitial := Frame.Window.IsInitial;
  { Navigate has mostly done that already, except for a javascript: address and for going back. }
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
  { The text that the script gives, if it gives any, becomes the page, with the address of the page in which it ran.
    Otherwise nothing happens; only a frame that has never had a page fires load, as its element waits for one. }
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
  { Only an iframe can have a srcdoc. At the top this address leads nowhere. }
  if GivesUp <> 0 then
  begin
    IsFetched := False;
    Answer.Error := GivesUp;
  end
  else if not HasText and Request.Url.IsAboutSrcdoc and (Frame.Parent = nil) then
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
    HasWarned := True;
    { it comes back here when the answer is there }
    if FetchLater(Request, Self) then
      Exit;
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
  { a download leaves the page as it is }
  if IsFetched and ((Answer.Status = 204) or (Answer.Status = 205) or
    Request.Url.SchemeIsHTTPOrHTTPS and IsDownload(Answer.Header('Content-Disposition')) or Assigned(KeepDownload) and
    not CanShow(Answer.MimeType)) then
  begin
    if (Answer.Status <> 204) and (Answer.Status <> 205) and Assigned(KeepDownload) then
      KeepDownload(Frame, Answer, '');
    Done;
    Exit;
  end;
  { An element object shows what is between its tags when the answer is no good. }
  if Assigned(RefuseAnswer) and RefuseAnswer(Frame, IsFetched and (Answer.Status < 400)) then
  begin
    Done;
    Exit;
  end;
  { There is no answer at all: no network, or a server that does not speak. Scripts see an empty page that they cannot
    reach into. }
  if not IsFetched then
  begin
    { what the browser says then belongs to nobody }
    Answer.Url := Request.Url;
    Answer.Status := 0;
    { by this Commit sees that it is such a page }
    if Answer.Error = 0 then
      Answer.Error := kErrFailed;
    Answer.Headers := nil;
    AddHeader(Answer.Headers, 'Content-Type', 'text/html;charset=utf-8');
    Answer.Body := '<!DOCTYPE html><title></title>';
    if Assigned(ErrorPage) then
      Answer.Body := ErrorPage(Frame, Request.Url, Answer.Error);
  end;
  { A server never hears what comes after the #. After a redirect it is put back on, if the new address has none of its
    own. }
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

{ The address of the page as it is given to the fetcher, which shortens it according to the policy. }
function PageThatAsks(Window: TDOMWindow): TGURL;
begin
  Result := GURL(ReferrerOf(Window));
end;

{ Goes from the page to the one in the address line. If there is a page of another site on the way, nothing here counts
  as being of the same site: that one could have put it there to do something in its name. }
function CookieAskerOf(Window: TDOMWindow): TCookieAsker;

  { A page that is shut in a sandbox belongs to no site, wherever it has come from. Its address is not hidden from
    the fetcher, but for the cookies it is as good as any other that is foreign to all }
  function PageOf(W: TDOMWindow): TGURL;
  begin
    if W.Origin = 'null' then
      Result := GURL('data:,')
    else
      Result := PageThatAsks(W);
  end;

var
  Frame: TFrame;
  Site: RawByteString;
  IsMixed: Boolean;

  { of a page elsewhere only the origin is known, and that is enough to know the site }
  function AddressOf(F: TFrame): TGURL;
  begin
    if not F.IsRemote then
      Result := PageOf(F.Window)
    else if F.Window.Origin = 'null' then
      Result := GURL('data:,')
    else
      Result := GURL(F.Window.Origin + '/');
  end;

begin
  Result.IsPage := True;
  Result.IsOfFile := Window.IsOfFile;
  Result.IsMainFrame := False;
  Result.Initiator := PageOf(Window);
  Result.TopPage := Result.Initiator;
  Site := SiteOf(Result.Initiator);
  IsMixed := False;
  Frame := Window.Frame;
  while (Frame <> nil) and (Frame.Parent <> nil) do
  begin
    Frame := Frame.Parent;
    Result.TopPage := AddressOf(Frame);
    if SiteOf(Result.TopPage) <> Site then
      IsMixed := True;
  end;
  Result.TopSite := SiteOf(Result.TopPage);
  if IsMixed then
    Result.TopPage := GURL;
end;

{ Of a page for something that it needs, whatever says so. }
function RequestFor(W: TDOMWindow; const Url: TGURL; const Destination: RawByteString): TFetchRequest;
begin
  Result := TFetchRequest.Get(Url);
  Result.Origin := RawByteString(W.Origin);
  Result.Referrer := PageThatAsks(W);
  Result.Asker := CookieAskerOf(W);
  Result.ReferrerPolicy := W.ReferrerPolicy;
  Result.Destination := Destination;
end;

{ What it is for, by the element that wants it. }
function DestinationOf(Element: TElement): RawByteString;
var
  Name: UnicodeString;
begin
  Name := UnicodeString(Element.TagQName.LocalName);
  if (Name = 'img') or (Name = 'input') or (Name = 'image') or (Name = 'picture') then
    Exit('image');
  if (Name = 'script') or (Name = 'audio') or (Name = 'video') or (Name = 'track') or (Name = 'object') or
    (Name = 'embed') then
    Exit(RawByteString(Name));
  Result := '';
  if Name = 'link' then
  begin
    Result := 'style';
    Name := LowerCase(UnicodeString(Element.GetAttribute(TQualifiedName(kRelAttr))));
    if Pos('preload', Name) > 0 then
      Result := LowerCase(UTF8Encode(UnicodeString(Element.GetAttribute(TQualifiedName(kAsAttr)))));
    if Pos('modulepreload', Name) > 0 then
      Result := 'script';
    if Pos('prefetch', Name) > 0 then
      Result := '';
  end;
end;

{ What the attributes referrerpolicy, rel and crossorigin say, or else the page. Without crossorigin the answer of
  another origin can be used but not read; with it the server must allow it. }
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
  Result.Asker := CookieAskerOf(W);
  Result.Destination := DestinationOf(Element);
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
  end
  { Modules are always asked for in this way. The cache gives the answer to the import that comes later,
    and some servers
    only say that others may read something if they are told who asks. }
  else if (Result.Destination = 'script') and (Element.TagQName.LocalName.Text = 'link') and (Pos('modulepreload',
    LowerCase(UnicodeString(Element.GetAttribute(TQualifiedName(kRelAttr))))) > 0) then
  begin
    Result.Mode := TFetchMode.kCors;
    Result.Credentials := TFetchCredentials.kSameOrigin;
  end;
end;

{ Begins a navigation whatever it is for. Notes from the one that asks all that the page may need later, as that one can
  be gone by the time that the answer comes. }
procedure Start(Frame: TFrame; T: TNavigateTask; Source: TDOMWindow);
begin
  T.Request.Destination := 'document';
  if Frame.Parent <> nil then
    T.Request.Destination := 'iframe';
  { Navigate has looked whether that may be. }
  T.Request.Asker.IsOfFile := T.Request.Url.SchemeIsFile;
  { Loaded again: what was kept is not taken without asking. }
  if T.Kind = TNavigationKind.kReload then
    T.Request.Cache := TFetchCache.kNoCache
  else if T.Kind = TNavigationKind.kTraverse then
    T.Request.Cache := TFetchCache.kForceCache;
  T.Frame := Frame;
  T.FrameSandbox := Frame.Sandbox;
  T.Request.Frame := Frame.Id;
  T.Request.Kind := Ord(T.Kind);
  T.Request.Sandbox := NumberOfSandbox(T.FrameSandbox);
  if Source <> nil then
  begin
    T.HasNoScripts := not Source.MayRunScripts;
    if IsOfNobody(T.Request.Url) then
    begin
      T.BaseUrl := UrlText(BaseUrl(Source.Document));
      T.Origin := Source.Origin;
      T.Security := Source.Security;
      { Only pages without an origin of their own inherit this, so that a sandbox cannot be left by way of about:blank.
        }
      T.Sandbox := Source.Sandbox;
    end;
    T.Request.Referrer := PageThatAsks(Source);
    { The answer will be within the pages around the frame, and not within those around the one that asks. }
    if Frame.Parent <> nil then
      T.Request.Asker := CookieAskerOf(Frame.Parent.Window);
    T.Request.Asker.IsOfFile := T.Request.Url.SchemeIsFile;
    T.Request.Asker.IsPage := True;
    T.Request.Asker.IsMainFrame := Frame.Parent = nil;
    T.Request.Asker.Initiator := T.Request.Referrer;
    T.Request.Origin := RawByteString(Source.Origin);
    if T.Request.ReferrerPolicy = '' then
      T.Request.ReferrerPolicy := Source.ReferrerPolicy;
    T.Referrer := UnicodeString(ReferrerFor(T.Request.Url, T.Request.Referrer, T.Request.ReferrerPolicy));
    { Such a page sees the full address, as no server hears of it. }
    if IsOfNobody(T.Request.Url) then
      T.Referrer := ReferrerOf(Source);
  end;
  { Whatever was put off until the frame is nearly seen is no longer wanted. The page around it waits for the new one,
    unless the frame was a lazy one at some time. }
  Frame.IsLazy := False;
  if (Frame.Parent <> nil) and not Frame.IsLate then
  begin
    T.Outer := Frame.Parent.Window;
    T.Outer.AddBlocker;
  end;
  { There is only one navigation at a time, and the last one wins. The blocker of the new one was added before that of
    the old one goes: the count must not touch zero in between, or the event load would come too early. }
  Frame.StopLoading;
  Frame.FNavigation := T;
  PostTask(T);
end;

{ Whether the page gets no place of its own in the history. That is so for the address that is there already, for the
  empty first page, and for what a script does before the page is loaded, as nobody has decided to go there. }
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

{ All but going back and forward and srcdoc comes through here: links, forms, location, src of an iframe and
  window.open. }
procedure TFrame.Navigate(const Request: TFetchRequest; Kind: TNavigationKind; Source: TDOMWindow);
var
  T: TNavigateTask;
begin
  { A page on its way out cannot be sent elsewhere, and neither can one that is just being asked in beforeunload. }
  if IsClosed or Window.IsUnloading or Window.IsWarned or (Source <> nil) and not MayNavigate(Source, Self) then
    Exit;
  { A script cannot run in a page that is in another process, as such a page is always somebody else's. }
  if IsRemote and Request.Url.SchemeIs('javascript') then
    Exit;
  { A page from elsewhere cannot lead to the files of this computer. Nothing happens then, as in the original. }
  if (Source <> nil) and Request.Url.SchemeIsFile and not Source.IsOfFile then
    Exit;
  { The outer page was come back to, and this is the first thing that its frame loads. What it showed then comes, and
    not what its element says. }
  if Restores <> nil then
  begin
    GoTo_(Restores, TNavigationKind.kTraverse);
    Exit;
  end;
  if IsReplacing(Request.Url, Kind, Source) then
    Kind := TNavigationKind.kReplace
  else if Kind <> TNavigationKind.kReload then
    Kind := TNavigationKind.kPush;
  { Only what is after the # differs: the page stays, and nothing is fetched. This happens at once and not in a task. }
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

procedure TFrame.ShowAnswer(const Request: TFetchRequest; const Answer: TFetched; Flags: TSandbox;
  Kind: TNavigationKind);
var
  T: TNavigateTask;
begin
  if IsClosed then
    Exit;
  StopLoading;
  T := TNavigateTask.Create;
  T.Request := Request;
  T.Kind := Kind;
  { the page before it, in the other process, was asked already }
  T.HasWarned := True;
  T.IsWaiting := True;
  T.Late := Answer;
  T.Referrer := UnicodeString(ReferrerFor(Request.Url, Request.Referrer, Request.ReferrerPolicy));
  T.Frame := Self;
  Sandbox := Flags;
  T.FrameSandbox := Flags;
  FNavigation := T;
  PostTask(T);
end;

{ The attribute srcdoc. It is like a navigation, but the text is there already. }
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

{ All that was noted when the page came for the first time is put into a new task. Also a form that was sent with POST
  is sent once more in this way. }
procedure TFrame.GoTo_(AItem: THistoryItem; Kind: TNavigationKind);
var
  T: TNavigateTask;
  Source: TPageSource;
begin
  Restores := nil;
  Source := TPageSource(AItem.Source);
  { Another process has shown that, and here only the address is known. }
  if Source = nil then
  begin
    Source := TPageSource.Create;
    Source.Request := TFetchRequest.Get(AItem.Url);
    Source.Origin := 'null';
    AItem.Source := Source;
  end;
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

procedure TFrame.GiveUp(Error: LongInt);
var
  T: TNavigateTask;
begin
  if IsClosed or Window.IsUnloading then
    Exit;
  Restores := nil;
  T := TNavigateTask.Create;
  T.Item := Item;
  T.Kind := TNavigationKind.kReload;
  T.Request := TFetchRequest.Get(Item.Url);
  { nobody is asked whether that is all right }
  T.HasWarned := True;
  T.GivesUp := Error;
  Start(Self, T, nil);
end;

function TFrame.CanComeBack: Boolean;
begin
  Result := (Item <> nil) and Item.Url.SchemeIsHTTPOrHTTPS and (Item.Source <> nil) and
    (TPageSource(Item.Source).Request.Method = 'GET') and (FNavigation = nil) and Window.IsLoadDone and
    not Window.HasListeners('beforeunload') and (Opener = nil);
end;

function TFrame.ForgetLayouts(IsHidden: Boolean): Boolean;

  procedure Forget(W: TDOMWindow; const Within: array of TFrame);
  var
    Child: TFrame;
  begin
    if ForgetLayoutOf(W) then
      Result := True;
    for Child in Within do
      Forget(Child.Window, Child.Children);
  end;

var
  Entry: THistoryNode;
  Page: TKeptPage;
begin
  Result := False;
  if not Assigned(ForgetLayoutOf) then
    Exit;
  if IsHidden then
    Forget(Window, Children);
  if History <> nil then
    for Entry in History.Entries do
    begin
      Page := TKeptPage(Entry.Item.Kept);
      if Page <> nil then
        Forget(Page.Window, Page.Children);
    end;
end;

procedure TFrame.Reload;
begin
  if not IsClosed and not Window.IsUnloading then
    GoTo_(Item, TNavigationKind.kReload);
end;

{ The page stays and only its address changes: another place in it, or an entry that history.pushState has made. The
  page hears popstate, and hashchange if what is after the # is another one. }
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
  { Whoever goes back or forward has set the item already. }
  if Kind <> TNavigationKind.kTraverse then
  begin
    if Assigned(SaveScroll) then
      SaveScroll(W, Item);
    AddItem(Url, State, Kind, Item.Source);
  end
  else
    { it gets a new copy each time }
    W.FStateItem := nil;
  E := TEvent.CreateOf(iPopStateEvent, 'popstate');
  E.Fields.PutValue('state', W.HistoryState);
  W.DispatchEvent(E);
  { A listener of popstate has gone elsewhere. }
  if not W.IsShown then
    Exit;
  { With history.scrollRestoration = "manual" the page wants to scroll by itself. }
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

{ Goes to an entry of the history. An entry is a tree with what each frame showed. The tree is walked together with that
  of the frames there are, and each frame that shows something else than the entry says is brought there: with a
  navigation if it is another document, or at once if it is only another place in the same one. }
procedure TTraverseTask.Run;
var
  History: TSessionHistory;
  Index: LongInt;
  IsWaiting: Boolean;

  { What is within a frame that gets another document is not looked at: those frames do not exist yet, and find what
    they are to show when they are made. }
  procedure Go(F: TFrame; Node: THistoryNode);
  var
    Child: TFrame;
  begin
    if (Node = nil) or F.IsClosed then
      Exit;
    { one of them or both are in another process, and nobody waits for that }
    if (Node.Item <> F.Item) and ((Node.Item.Key <> 0) or F.IsRemote) then
    begin
      if Node.Item.Key = 0 then
        F.GoTo_(Node.Item, TNavigationKind.kTraverse)
      else if Assigned(GoesToPlace) then
        GoesToPlace(F, Node.Item.Key, Node.Item.Url);
      F.Item := Node.Item;
      Exit;
    end;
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
    if (Node = nil) or (Node.Item <> F.Item) and ((Node.Item.Key <> 0) or F.IsRemote) then
      Exit(False);
    Result := Node.Item.Source <> F.Item.Source;
    for Child in F.Children do
      Result := Result or HasOthers(Child, Node.Child(Child.Key));
  end;

begin
  History := Frame.History;
  if History = nil then
    Exit;
  { Several steps may have been asked for in a row. Each has its own task and its own target. }
  Dec(History.CountOfAsked);
  Index := History.IndexOf(Target);
  if Frame.IsClosed or (Index < 0) then
    Exit;
  { what is on its way does not come any more }
  if History.Pending >= 0 then
    StopTraversing(Frame);
  IsWaiting := HasOthers(Frame, History.Entries[Index]);
  { If a document must be loaded first, the index only moves when it is there. See Commit. }
  if not IsWaiting then
    History.Index := Index;
  Go(Frame, History.Entries[Index]);
end;

{ Asks to go so many entries back, or forward. It is counted from where the last request will lead, so that two calls of
  history.back() in a row go back by two. }
procedure TFrame.Traverse(Delta: LongInt; IsHeld: Boolean);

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
  IsHeld := IsHeld or (TSandboxFlag.kTopNavigation in Window.Sandbox);
  History := Top.History;
  if History = nil then
  begin
    if Assigned(TraversesElsewhere) then
      TraversesElsewhere(Self, Delta, IsHeld);
    Exit;
  end;
  Index := History.Index;
  if (History.CountOfAsked > 0) or (History.Pending >= 0) then
    Index := History.IndexOf(History.Asked);
  if Index < 0 then
    Index := History.Index;
  Inc(Index, Delta);
  if (Index < 0) or (Index >= History.Count) then
  begin
    { the place is in another process }
    if (Index >= -PlacesBefore) and (Index < History.Count + PlacesAfter) and Assigned(GoesBeyond) and
      ((Self = Top) or not IsHeld) then
      GoesBeyond(Top, Index - History.Index);
    Exit;
  end;
  { from a sandbox one does not move what is around it }
  if (Self <> Top) and IsHeld and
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

{ With a new number no other window finds this one by its name, and this one finds no other. }
procedure TFrame.LeaveGroup;
begin
  Opener := nil;
  Inc(Groups);
  Group := Groups;
end;

{ From the outside to the inside, the first child with all that is in it before the second one. The one that is found
  first counts. }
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

{ What the attribute target or the second argument of window.open mean: one of four words, or a name. It is looked for
  in this frame, then in the pages around it from the inside to the outside, and at last in the other windows of the
  group. }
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
    Window.Parser.MayPause := True;
    if Assigned(PageArrived) then
      PageArrived(Window, Text);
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
