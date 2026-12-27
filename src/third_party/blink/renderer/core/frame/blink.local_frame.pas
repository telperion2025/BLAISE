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
  blink.event, blink.dom, blink.html_document_parser;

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
  TDOMWindow = class(TEventTarget)
  private
    FNames: array of UnicodeString;
    FObjects: array of TScriptWrappable;
    function GetPart(const Name: UnicodeString): TScriptWrappable;
    procedure SetPart(const Name: UnicodeString; Value: TScriptWrappable);
    procedure GoOn;
    procedure ContentLoadedTask;
    procedure LoadTask;
  public
    Realm: TRealm;
    { which shows it. nil if it shows another one by now }
    Frame: TFrame;
    Document: TDocument;
    { nil once all is read }
    Parser: THTMLDocumentParser;
    ReadyState: TReadyState;
    Stage: TLoadStage;
    { how many things there are that the event load waits for }
    Blockers: LongInt;
    { of scripts that must not write into the document }
    IgnoredWrites: LongInt;
    { the empty page that a frame has at first }
    IsInitial: Boolean;
    { the page is about to go }
    IsUnloading: Boolean;
    { of the origin, as it is written. 'null' if it has none }
    Origin: UnicodeString;
    Referrer: UnicodeString;
    { how much others are told of its address: a word, or '' }
    ReferrerPolicy: RawByteString;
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
    { what a header Refresh or <meta http-equiv=refresh> says }
    procedure Refresh(const Text: UnicodeString);
    procedure StartRefresh;
    { one more or one less for the event load to wait for }
    procedure AddBlocker;
    procedure RemoveBlocker;
    procedure SetReadyState(Value: TReadyState);
    { the parser is done, or document.close was called }
    procedure ReadingDone;
    { a script that waits for the end of the page has run }
    procedure DeferredDone;
    { its frame shows it, so tasks of it should run }
    function IsShown: Boolean; virtual;
    { of a worker: tells the one that made it about an error. False if there is none }
    function PassError(Event: TEvent): Boolean; virtual;
    { milliseconds since it began }
    function Now: Double;
    { P is called later, if the page is still there }
    procedure Post(P: TWindowTask; Delay: Double = 0);
    property Parts[const Name: UnicodeString]: TScriptWrappable read GetPart write SetPart;
  end;

  THistoryEntry = record
    Frame: TFrame;
    { that it had. Another one if the page has been read again }
    Window: TDOMWindow;
    Url: TGURL;
    { a copy of what a script gave, or null }
    State: TTagged;
  end;

  TNavigationKind = (kPush, kReplace, kReload, kTraverse);

  { a place for a page: the window of the browser, or a part of another page }
  TFrame = class(TGarbageCollected)
  private
    FNavigation: TTask;
    procedure Commit(const Url: TGURL; const Answer: TFetched; IsFetched: Boolean; Kind: TNavigationKind;
      const BaseUrl, Referrer: UnicodeString);
    procedure NewWindow(const Url: TGURL; IsReused: Boolean);
    procedure AddEntry(const Url: TGURL; Kind: TNavigationKind);
  public
    Parent: TFrame;
    Children: array of TFrame;
    { the element that it is in, or nil }
    Owner: TElement;
    { which opened it with window.open }
    Opener: TFrame;
    Name: UnicodeString;
    { never nil }
    Window: TDOMWindow;
    { the global object that all its pages have for others }
    Proxy: TTagged;
    IsClosed: Boolean;
    { of the topmost: where one can go back to }
    Entries: array of THistoryEntry;
    EntryIndex: LongInt;
    { it begins with about:blank }
    constructor Create(AParent: TFrame; AOwner: TElement; const AName: UnicodeString; const BaseUrl: UnicodeString =
      '');
    procedure Trace(Visitor: TVisitor); override;
    function Top: TFrame;
    procedure Navigate(const Url: TGURL; Kind: TNavigationKind = TNavigationKind.kPush; Source: TDOMWindow = nil);
      overload;
    procedure Navigate(const Request: TFetchRequest; Kind: TNavigationKind; Source: TDOMWindow); overload;
    { of srcdoc }
    procedure NavigateToText(const Text: UnicodeString; Source: TDOMWindow);
    procedure StopLoading;
    { back or forward }
    procedure Traverse(Delta: LongInt);
    { changes the address and keeps the page }
    procedure SetUrl(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
    { what pushState does: nobody hears of it }
    procedure SetState(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
    { it is taken out }
    procedure Detach;
    { a frame that is within the page, by its name }
    function FindBelow(const AName: UnicodeString): TFrame;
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
  { of the scripts of a page that wait for its end: runs the next ones. False if there are no more }
  RunDeferred: function(Window: TDOMWindow): Boolean;
  { of javascript: addresses. False if it has no text }
  RunScriptUrl: function(Window: TDOMWindow; const Text: UnicodeString; out Answer: UnicodeString): Boolean;
  { the text of a page that no parser reads: pictures and the like. nil for the ordinary }
  WindowIsMade: procedure(Window: TDOMWindow);
  { the event load of a page has been }
  PageIsLoaded: procedure(Window: TDOMWindow);
  { its address has another part behind # }
  FragmentChanged: procedure(Window: TDOMWindow);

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

implementation

uses
  v8.isolate, v8.roots, v8.js_objects, url.origin, base.strings.string_view, blink.idl, blink.atomic_string,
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

  TNavigateTask = class(TTask)
  public
    Frame: TFrame;
    { whose event load waits for this }
    Outer: TDOMWindow;
    Request: TFetchRequest;
    Kind: TNavigationKind;
    HasText: Boolean;
    Text, BaseUrl, Referrer: UnicodeString;
    { the answer that comes later }
    IsWaiting: Boolean;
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
    Delta: LongInt;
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
  if Window.IsShown then
    Code(Window);
end;

procedure TNavigateTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Frame);
  Visitor.Trace(Outer);
end;

procedure TNavigateTask.Done;
var
  W: TDOMWindow;
begin
  if Frame.FNavigation = Self then
    Frame.FNavigation := nil;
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
  if not Window.IsShown then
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
  Visitor.Trace(Frame);
  Visitor.Trace(Document);
  Visitor.Trace(Parser);
  for I := 0 to High(FObjects) do
    Visitor.Trace(FObjects[I]);
end;

function TDOMWindow.IdlInterface: LongInt;
begin
  Result := iWindow;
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
  if Assigned(CompileAttribute) then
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
  Result := (Frame <> nil) and (Frame.Window = Self);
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

procedure TDOMWindow.ContentLoadedTask;
begin
  if not IsShown or (Stage <> TLoadStage.kContentLoading) then
    Exit;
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
  DispatchEvent(TEvent.Create('load'), Document);
  if IsShown then
  begin
    E := TEvent.CreateOf(iPageTransitionEvent, 'pageshow', True, True);
    DispatchEvent(E, Document);
  end;
  if Assigned(PageIsLoaded) and IsShown then
    PageIsLoaded(Self);
  if RefreshDelay >= 0 then
    StartRefresh;
  if (F.Owner <> nil) and IsShown then
  begin
    F.Owner.Fire('load');
    if F.Parent <> nil then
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
  Result.Opener := Opener;
  if Opener <> nil then
  begin
    Result.Window.Origin := Opener.Window.Origin;
    Result.Window.ReferrerPolicy := Opener.Window.ReferrerPolicy;
  end;
  Insert(Result, Pages.Obj.Frames, Length(Pages.Obj.Frames));
end;

{ --- TFrame --- }

constructor TFrame.Create(AParent: TFrame; AOwner: TElement; const AName, BaseUrl: UnicodeString);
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
    Window.Origin := Parent.Window.Origin;
    Window.ReferrerPolicy := Parent.Window.ReferrerPolicy;
  end;
  ParseHTMLInto('', Window.Document, True);
  Window.Parser := nil;
  Window.Stage := TLoadStage.kLoaded;
  Window.ReadyState := TReadyState.kComplete;
  EntryIndex := -1;
  AddEntry(GURL(UnicodeString('about:blank')), TNavigationKind.kPush);
end;

procedure TFrame.Trace(Visitor: TVisitor);
var
  F: TFrame;
  I: LongInt;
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
  for I := 0 to High(Entries) do
  begin
    Visitor.Trace(Entries[I].Frame);
    Visitor.Trace(Entries[I].Window);
    Visitor.TraceValue(Entries[I].State);
  end;
end;

function TFrame.Top: TFrame;
begin
  Result := Self;
  while Result.Parent <> nil do
    Result := Result.Parent;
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
  Window.Blockers := 0;
  Window.Stage := TLoadStage.kReading;
  Window.ReadyState := TReadyState.kLoading;
  if not IsOfNobody(Url) then
    Window.Origin := OriginText(Url);
  if Assigned(WindowIsMade) then
    WindowIsMade(Window);
end;

procedure TFrame.AddEntry(const Url: TGURL; Kind: TNavigationKind);
var
  T: TFrame;
  E: THistoryEntry;
begin
  T := Top;
  E.Frame := Self;
  E.Window := Window;
  E.Url := Url;
  E.State := NullValue;
  if (Kind = TNavigationKind.kPush) and (T.Entries <> nil) and not ((Parent <> nil) and Window.IsInitial) then
  begin
    SetLength(T.Entries, T.EntryIndex + 2);
    Inc(T.EntryIndex);
    T.Entries[T.EntryIndex] := E;
    Exit;
  end;
  if T.Entries = nil then
  begin
    SetLength(T.Entries, 1);
    T.EntryIndex := 0;
    T.Entries[0] := E;
    Exit;
  end;
  if (Self = T) or (T.Entries[T.EntryIndex].Frame = Self) then
    T.Entries[T.EntryIndex] := E;
end;

{ tells all pages in F that they go. Windows is what was there }
procedure Unload(F: TFrame);
var
  Child: TFrame;
  W: TDOMWindow;
begin
  W := F.Window;
  if W.IsUnloading then
    Exit;
  W.IsUnloading := True;
  if W.Stage >= TLoadStage.kLoaded then
  begin
    W.DispatchEvent(TEvent.CreateOf(iPageTransitionEvent, 'pagehide', True, True), W.Document);
    W.Document.Fire('visibilitychange', True);
    W.DispatchEvent(TEvent.Create('unload'), W.Document);
  end;
  for Child in Copy(F.Children) do
    Unload(Child);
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
  IsWaitedFor := (Window.Stage < TLoadStage.kLoaded) and (FNavigation = nil);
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

procedure TFrame.Commit(const Url: TGURL; const Answer: TFetched; IsFetched: Boolean; Kind: TNavigationKind;
  const BaseUrl, Referrer: UnicodeString);
var
  Old: TDOMWindow;
  IsReused, WasLoading: Boolean;
  Origin: UnicodeString;
  I: LongInt;
  Policy: RawByteString;
begin
  Old := Window;
  Origin := Old.Origin;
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
  WasLoading := (Parent <> nil) and (Old.Stage < TLoadStage.kLoaded);
  { the page that was empty has the window that this one gets, as a script may have put something into it }
  IsReused := Old.IsInitial and (IsOfNobody(Url) or (OriginText(Url) = Origin));
  if IsReused then
    Old.RemoveAllListeners
  else
    Old.Frame := nil;
  if (Kind = TNavigationKind.kPush) and Old.IsInitial then
    Kind := TNavigationKind.kReplace;
  NewWindow(Url, IsReused);
  if IsOfNobody(Url) then
  begin
    Window.Origin := Origin;
    Window.Document.BaseUrl := BaseUrl;
  end;
  if FindHeader(Answer.Headers, 'Referrer-Policy', Policy) then
    Window.ReferrerPolicy := TakePolicy(Policy)
  else if IsOfNobody(Url) then
    Window.ReferrerPolicy := Answer.StatusText;
  Window.Referrer := Referrer;
  if Kind in [TNavigationKind.kPush, TNavigationKind.kReplace] then
    AddEntry(Url, Kind)
  else
    for I := 0 to High(Top.Entries) do
      if (Top.Entries[I].Frame = Self) and (Top.Entries[I].Window = Old) then
        Top.Entries[I].Window := Window;
  { the page around it waits for this one now, and no more for the other }
  if (Parent <> nil) and not WasLoading then
    Parent.Window.AddBlocker;
  if FindHeader(Answer.Headers, 'Refresh', Policy) then
    Window.Refresh(UnicodeString(Policy));
  ReadPage(Window, Answer);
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
  if not WasInitial and not IsWaiting then
  begin
    E := TEvent.CreateOf(iBeforeUnloadEvent, 'beforeunload', False, True);
    Frame.Window.DispatchEvent(E, Frame.Window.Document);
    if Frame.IsClosed or IsCanceled then
    begin
      Done;
      Exit;
    end;
  end;
  if Request.Url.SchemeIs('javascript') then
  begin
    if not Assigned(RunScriptUrl) or not RunScriptUrl(Frame.Window, UTF8Decode(Request.Url.GetContent), Content) then
    begin
      if WasInitial and (Frame.Owner <> nil) then
        Frame.Owner.Fire('load');
      Done;
      Exit;
    end;
    Request.Url := GURL(Frame.Window.Document.Url);
    BaseUrl := Frame.Window.Document.BaseUrl;
    HasText := True;
    Text := Content;
  end;
  if HasText or Request.Url.IsAboutBlank or Request.Url.IsAboutSrcdoc then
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
  if IsFetched and ((Answer.Status = 204) or (Answer.Status = 205)) then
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
  Frame.Commit(Answer.Url, Answer, IsFetched, Kind, BaseUrl, Referrer);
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
  if Source <> nil then
  begin
    if IsOfNobody(T.Request.Url) then
      T.BaseUrl := UrlText(BaseUrl(Source.Document));
    T.Request.Referrer := PageThatAsks(Source);
    T.Request.Origin := RawByteString(Source.Origin);
    if T.Request.ReferrerPolicy = '' then
      T.Request.ReferrerPolicy := Source.ReferrerPolicy;
    T.Referrer := UnicodeString(ReferrerFor(T.Request.Url, T.Request.Referrer, T.Request.ReferrerPolicy));
    if IsOfNobody(T.Request.Url) then
      T.Referrer := ReferrerOf(Source);
  end;
  if Frame.Parent <> nil then
  begin
    T.Outer := Frame.Parent.Window;
    T.Outer.AddBlocker;
  end;
  Frame.StopLoading;
  Frame.FNavigation := T;
  PostTask(T);
end;

procedure TFrame.Navigate(const Request: TFetchRequest; Kind: TNavigationKind; Source: TDOMWindow);
var
  T: TNavigateTask;
begin
  if IsClosed or Window.IsUnloading then
    Exit;
  if (Kind in [TNavigationKind.kPush, TNavigationKind.kReplace]) and Request.Url.HasRef and
    (Request.Method = 'GET') and not Window.IsInitial and
    Request.Url.EqualsIgnoringRef(GURL(Window.Document.Url)) then
  begin
    if Request.Url = GURL(Window.Document.Url) then
      Kind := TNavigationKind.kReplace;
    SetUrl(Request.Url, NullValue, Kind);
    Exit;
  end;
  { a page that has not been read yet, or says this while it is loaded, is not one to go back to }
  if (Kind = TNavigationKind.kPush) and ((Window.Stage < TLoadStage.kLoaded) or
    (Request.Url = GURL(Window.Document.Url))) then
    Kind := TNavigationKind.kReplace;
  T := TNavigateTask.Create;
  T.Request := Request;
  T.Kind := Kind;
  Start(Self, T, Source);
end;

procedure TFrame.NavigateToText(const Text: UnicodeString; Source: TDOMWindow);
var
  T: TNavigateTask;
begin
  T := TNavigateTask.Create;
  T.Request := TFetchRequest.Get(GURL(UnicodeString('about:srcdoc')));
  T.Kind := TNavigationKind.kReplace;
  T.HasText := True;
  T.Text := Text;
  Start(Self, T, Source);
end;

procedure TFrame.SetUrl(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
var
  T: THashTask;
  Old, New_: TGURL;
begin
  Old := GURL(Window.Document.Url);
  Window.Document.Url := UrlText(Url);
  New_ := Url;
  if Kind <> TNavigationKind.kTraverse then
  begin
    AddEntry(Url, Kind);
    if Top.Entries[Top.EntryIndex].Frame = Self then
      Top.Entries[Top.EntryIndex].State := State;
  end;
  if Assigned(FragmentChanged) then
    FragmentChanged(Window);
  if (Old.HasRef <> New_.HasRef) or (Old.Ref <> New_.Ref) then
  begin
    T := THashTask.Create;
    T.Window := Window;
    T.Old := UrlText(Old);
    T.New_ := UrlText(New_);
    PostTask(T);
  end;
end;

procedure TFrame.SetState(const Url: TGURL; State: TTagged; Kind: TNavigationKind);
begin
  Window.Document.Url := UrlText(Url);
  AddEntry(Url, Kind);
  if Top.Entries[Top.EntryIndex].Frame = Self then
    Top.Entries[Top.EntryIndex].State := State;
end;

procedure TTraverseTask.Run;
var
  T: TFrame;
  Index, I: LongInt;
  E: THistoryEntry;
  Event: TEvent;
begin
  T := Frame;
  Index := T.EntryIndex + Delta;
  if T.IsClosed or (Index < 0) or (Index > High(T.Entries)) then
    Exit;
  if Delta = 0 then
  begin
    T.Navigate(GURL(T.Window.Document.Url), TNavigationKind.kReload);
    Exit;
  end;
  { going back over what a frame did shows what it had before }
  E := T.Entries[Index];
  if Delta < 0 then
  begin
    E := T.Entries[Index + 1];
    I := Index;
    while (I > 0) and (T.Entries[I].Frame <> E.Frame) do
      Dec(I);
    E := T.Entries[I];
  end;
  T.EntryIndex := Index;
  if E.Frame.IsClosed then
    Exit;
  if E.Window = E.Frame.Window then
  begin
    E.Frame.SetUrl(E.Url, E.State, TNavigationKind.kTraverse);
    Event := TEvent.CreateOf(iPopStateEvent, 'popstate');
    Event.Fields.PutValue('state', E.State);
    E.Frame.Window.DispatchEvent(Event);
  end
  else
    E.Frame.Navigate(E.Url, TNavigationKind.kTraverse);
end;

procedure TFrame.Traverse(Delta: LongInt);
var
  T: TTraverseTask;
begin
  T := TTraverseTask.Create;
  T.Frame := Top;
  T.Delta := Delta;
  if Delta = 0 then
    Navigate(GURL(Window.Document.Url), TNavigationKind.kReload)
  else
    PostTask(T);
end;

function TFrame.FindBelow(const AName: UnicodeString): TFrame;
var
  F: TFrame;
begin
  for F in Children do
  begin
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
    Options.ScriptingFlag := True;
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
  Options.ScriptingFlag := True;
  Window.Parser := THTMLDocumentParser.Create(Window.Document, Options);
  if (Window.Stage >= TLoadStage.kLoaded) and (Window.Frame <> nil) and (Window.Frame.Parent <> nil) then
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
