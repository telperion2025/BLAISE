{ chrome.browser - the window of the browser with all that is in it: the tabs and the toolbar, and the page of the tab
  that is chosen. In place of Chromium 150's chrome/browser/ui/browser.*, tabs/tab_strip_model.* and
  views/frame/browser_view.*. Copyright 2012 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE.

  All happens in one queue of tasks, that of the pages. While it waits for the network or for the time of the next task,
  it also waits for the window, and what somebody does there becomes a task too. }
unit chrome.browser;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, skia.pixmap, skia.rect, ui.platform_window, blink.heap, blink.event_loop, blink.local_frame,
  blink.text_finder, blink.undo_stack, blink.web_frame_widget, chrome.toolbar, chrome.popup,
  blink.dom, blink.form_state;

type
  { what the popup that is open is for }
  TPopupPurpose = (kForNothing, kForList, kForMenu, kForColor, kForDay, kForFind);

  { one page of the browser }
  TTab = class(TGarbageCollected)
  public
    Widget: TWebFrameWidget;
    { an address that is still on its way, as it was asked for }
    Asked: UnicodeString;
    { of its small picture, looked for once for each document }
    Icon: UnicodeString;
    IconOf: TDOMWindow;
    { the page was thrown away because memory was short, and is loaded again when somebody wants to see it }
    IsDiscarded: Boolean;
    { what it was called }
    OldTitle: UnicodeString;
    { which selection of a tab it was that showed this one last, counted from the beginning }
    Shown: LongInt;
    procedure Trace(Visitor: TVisitor); override;
    function IsLoading: Boolean;
    function Title: UnicodeString;
    function Address: UnicodeString;
    procedure FindIcon;
  end;

  TBrowser = class(TGarbageCollected)
  private
    FWindow: TPlatformWindow;
    { what has come from it and was not looked at yet }
    FEvents: array of TWindowEvent;
    { all that is seen in the window, and the parts of it }
    FPixels: TSkBitmap;
    { Everything below here is measured in the pixels of a style sheet, of which each has FScale pixels of the screen.
      Only FPixels and FWindow are in pixels of the screen. }
    FScale: Double;
    FWidth, FHeight: LongInt;
    { how much larger than usual the pages of a host are shown. A host with nothing special is not in it }
    FZooms: array of record
      Host: RawByteString;
      Zoom: Double;
    end;
    FToolbar: TToolbar;
    FTabs: array of TTab;
    FSelected: LongInt;
    { the keyboard belongs to the toolbar, and not to the page }
    FIsInToolbar: Boolean;
    { of a dead key, waiting for the letter that it goes onto, or #0 }
    FAccent: WideChar;
    { from where the mouse went down until it goes up again all of it belongs to that part }
    FPressed: TWebFrameWidget;
    FCursor: TWindowCursor;
    { what LoadingState was when the toolbar was told last }
    FShownLoading: QWord;
    { how many times a tab was selected }
    FSelections: LongInt;
    { WatchMemory looks again after this many collections, or at this time }
    FCollections: LongInt;
    FLooksAgainAt: Int64;
    FTitle: UnicodeString;
    { a task that takes the events of the window or draws is on its way }
    FHasTask: Boolean;
    { when it may be drawn again. After something that took long to draw the page gets time to go on }
    FNextPaint: Int64;
    { when the caret goes on or off. 0: there is none }
    FNextBlink: Int64;
    { how long drawing took the last time }
    FTook: Int64;
    FIsClosed: Boolean;
    { what lies on top of the page, or nil. FOwner is the element that it belongs to }
    FPopup: TPopup;
    FPurpose: TPopupPurpose;
    FOwner: TElement;
    { what was looked for last }
    FWanted: UnicodeString;
    { the month that is shown }
    FYear, FMonth: Word;
    { a line at the lower edge: where a link leads, or what has just happened, which stays until FNoteUntil }
    FNote: TPopup;
    FNoteText, FNews: UnicodeString;
    FNoteUntil: Int64;
    { a part of the window in pixels of the screen, with those that are only partly in it }
    function OnScreen(const Area: TRect): TRect;
    { the other way round, for the place of the mouse }
    procedure FromScreen(var Event: TWindowEvent);
    procedure ShowOnScreen(const Area: TRect);
    { makes the page that is seen larger, or smaller, or as usual with 0 }
    procedure ChangeZoom(Steps: LongInt);
    { gives the page the size that was chosen for its host }
    procedure FindZoom(Widget: TWebFrameWidget);
    { without the toolbar }
    function PageArea: TRect;
    procedure ShowPopup(Popup: TPopup; Purpose: TPopupPurpose; Owner: TElement);
    procedure ClosePopup;
    { somebody has chosen something in it, or has closed it }
    procedure FinishPopup;
    procedure ShowMonth;
    { opens the line for looking for something in the page }
    procedure OpenFind;
    { goes to the next place where it is, or to another one }
    procedure Find(Way: TFindWay);
    { a key while that line is open }
    procedure TakeFindKey(const Event: TWindowEvent);
    procedure DoMenu(const Command: UnicodeString; Target: TElement);
    { shows it and waits for the answer. All else has to wait too }
    procedure Ask(Popup: TPopup);
    procedure ChooseFile(Input: THTMLInputElement);
    { keeps the line at the lower edge as it should be }
    procedure UpdateNote;
    { says that for some seconds }
    procedure Announce(const Text: UnicodeString);
    function Page: TWebFrameWidget;
    procedure Layout;
    procedure ReadWindow;
    procedure WhileHeld;
    procedure TakeAccent(var Event: TWindowEvent);
    procedure TakeEvents;
    procedure TakeMouse(const Event: TWindowEvent);
    { a key that means something for the browser itself. False: it is for the page }
    function TakeShortcut(const Event: TWindowEvent): Boolean;
    procedure Obey(Command: TToolbarCommand; Number: LongInt; const Text: UnicodeString);
    procedure LookForPages;
    procedure ShowState;
    { a number that is another one as soon as a tab begins or ends to load }
    function LoadingState: QWord;
    procedure Paint;
    procedure Step;
    { how long to wait for the next time to draw. -1: for ever }
    function TimeToPaint: Int64;
    { the part of the window with a caret in it, or nil }
    function PartWithCaret: TWebFrameWidget;
    { shows it and begins to count again }
    procedure ShowCaret;
    procedure Blink;
    procedure ToPage;
    { how long nothing has to be done }
    function TimeToStep: Int64;
  public
    constructor Create(AWindow: TPlatformWindow);
    procedure Trace(Visitor: TVisitor); override;
    { a new tab with that address. '' for an empty one }
    procedure AddTab(const Address: RawByteString);
    { gives memory back when it gets short, first where nobody notices }
    procedure WatchMemory;
    procedure SelectTab(Index: LongInt);
    procedure CloseTab(Index: LongInt);
    { shows that address in the tab that is seen }
    procedure Open(const Address: RawByteString);
    { until somebody closes the window }
    procedure Run;
  end;

implementation

uses
  Math, SysUtils, base.strings.string_view, blaise.platform, chrome.downloads, chrome.popup_contents,
    chrome.download_manager, chrome.profile,
    ui.keycode_converter, url.gurl,
  blink.blob, blink.control_mouse, blink.element_geometry, blink.event_handler, blink.scroll_animator,
  blink.form_controls,
  blink.keyboard_event_manager, blink.selection, blink.session_history, net.stream_socket, network.url_loader,
  components.autocomplete_input, components.localized_error, blink.atomic_string, blink.autofocus,
  blink.clipboard_commands, blink.core_initializer, net.net_errors, v8.compilation_cache, v8.heap,
  blink.dom_window, blink.fetcher, blink.focus_controller, blink.fragment_painter, blink.names, blink.qualified_name,
  blink.reflection, blink.scrollbar, blink.string_functions, blink.unified_heap;

const
  { microseconds that a caret is seen, and is not seen }
  kBlink = 500000;
  { microseconds without anything to do in which the memory may be cleaned up }
  kEnoughToCollect = 2000;

type
  { what the browser itself does between the tasks of the pages }
  TBrowserTask = class(TTask)
  public
    Browser: TBrowser;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

var
  { the one that is open }
  Current: TPersistent<TBrowser>;
  { what waits for the network }
  WaitForPages: procedure(Micros: Int64);

{ --- TTab --- }

procedure TTab.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Widget);
  Visitor.Trace(IconOf);
end;

function TTab.IsLoading: Boolean;
begin
  Result := (Widget.Frame.Navigation <> nil) or (Widget.Frame.Window.Stage < TLoadStage.kLoaded);
end;

function TTab.Address: UnicodeString;
begin
  { what was typed stays there until the page comes }
  if (Asked <> '') and (Widget.Frame.Navigation <> nil) then Exit(Asked);
  Result := Widget.Frame.Window.Document.Url;
  if Result = 'about:blank' then Result := '';
end;

function TTab.Title: UnicodeString;
begin
  if IsDiscarded then Exit(OldTitle);
  Result := Widget.Frame.Window.Document.Title;
  if Result = '' then Result := TitleForAddress(UTF8Encode(Address));
  if Result = '' then Result := 'New tab';
end;

{ The last <link rel=icon> counts. The picture itself is loaded by the toolbar. }
procedure TTab.FindIcon;
var
  Document: TDocument;
  Element: TElement;
  Rel: UnicodeString;
begin
  if IsDiscarded or (IconOf = Widget.Frame.Window) or (Widget.Frame.Window.Stage < TLoadStage.kWaiting) then Exit;
  IconOf := Widget.Frame.Window;
  Icon := '';
  Document := IconOf.Document;
  if Document.Head = nil then Exit;
  Element := Document.Head.FirstElementChild;
  while Element <> nil do
  begin
    if Element.HasTagName(kLinkTag) and Element.HasAttribute(kHrefAttr) then
    begin
      Rel := ' ' + ToAsciiLowerString(Element.GetAttribute(kRelAttr).Text) + ' ';
      if Pos(UnicodeString(' icon '), Rel) > 0 then
        Icon := UTF8Decode(BaseUrl(Document).Resolve(SV(Element.GetAttribute(kHrefAttr).Text)).Spec);
    end;
    Element := NextElementSibling(Element);
  end;
end;

{ --- waiting --- }

procedure TBrowserTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Browser);
end;

procedure TBrowserTask.Run;
begin
  Browser.FHasTask := False;
  Browser.Step;
end;

{ Something may come from the window at any time. }
function WindowIsOpen: Boolean;
begin
  Result := True;
end;

{ Waits for the network and the window at once. The first to have something ends it. This also runs while a page waits
  for a script; what is done in the window meanwhile is kept until that is over. }
procedure WaitForAll(Micros: Int64);
var
  Task: TBrowserTask;
  Left: Int64;
begin
  { Something may have come while the window was asked for something else. The network does not know of that. }
  Current.Obj.ReadWindow;
  if Current.Obj.FEvents <> nil then Micros := 0;
  SaveProfile;
  Left := Current.Obj.TimeToStep;
  if not Current.Obj.FHasTask and (Left >= 0) and ((Micros < 0) or (Left < Micros)) then Micros := Left;
  { what pages want to have remembered is written even if nothing else happens }
  Left := TimeToSaveProfile;
  if (Left >= 0) and ((Micros < 0) or (Left < Micros)) then Micros := Left;
  if HasMoreOfDownloads then Micros := 0;
  { A good moment to clean up the memory, if no task waits for what this brings. After it the time is another one, so all
    is asked again. }
  if ((Micros < 0) or (Micros >= kEnoughToCollect)) and (TasksRunning = 0) and CollectBothWhenIdle then Micros := 0;
  WaitForPages(Micros);
  StepDownloads;
  Current.Obj.ReadWindow;
  if Current.Obj.FHasTask or (Current.Obj.FEvents = nil) and (Current.Obj.TimeToStep <> 0) then Exit;
  Task := TBrowserTask.Create;
  Task.Browser := Current.Obj;
  Current.Obj.FHasTask := True;
  PostTask(Task);
end;

function MakeErrorPage(Frame: TFrame; const Url: TGURL; Error: LongInt): RawByteString;
begin
  Result := ErrorPageFor(Url, Error);
end;

function TextOfClipboard: UnicodeString;
begin
  Result := Current.Obj.FWindow.ClipboardText;
end;

procedure SetTextOfClipboard(const Text: UnicodeString);
begin
  Current.Obj.FWindow.SetClipboardText(Text);
end;

{ --- what pages want from the browser --- }

{ Where an element is in the window of the browser. }
function AreaOf(Element: TElement): TRect;
var
  Box: TRectF;
  X, Y, Zoom: Double;
begin
  Box := BoundingClientRect(Element);
  X := Box.X;
  Y := Box.Y;
  blink.event_handler.ToPage(WindowOf(Element), X, Y);
  { from the pixels of the page to those of the window around it }
  Zoom := Current.Obj.Page.Zoom;
  Result := TRect.Create(Round(X * Zoom), Round(Y * Zoom) + kToolbarHeight, Round(Box.Width * Zoom),
    Round(Box.Height * Zoom));
end;

function OpenList(Select: THTMLSelectElement): Boolean;
begin
  Result := True;
  Current.Obj.ShowPopup(TPopup.CreateList(ItemsOfList(Select)), kForList, Select);
  Current.Obj.FPopup.PlaceBeside(AreaOf(Select), Current.Obj.PageArea, True);
end;

function OpenPicker(Input: THTMLInputElement): Boolean;
var
  Day: Double;
  Date: TDateTime;
  Ignored: Word;
const
  { from the first day of a TDateTime to that of a page, 1970 }
  kDays = 25569;
  kMilliseconds = 86400000;
begin
  Result := True;
  case Input.Kind of
    kFile: Current.Obj.ChooseFile(Input);
    kColor:
      begin
        Current.Obj.ShowPopup(TPopup.CreateList(ItemsOfColors(Input.Value), '', True), kForColor, Input);
        Current.Obj.FPopup.PlaceBeside(AreaOf(Input), Current.Obj.PageArea, False);
      end;
    kDate:
      begin
        if NumberOfValue(kDate, Input.Value, Day) then Date := Day / kMilliseconds + kDays else Date := SysUtils.Date;
        DecodeDate(Date, Current.Obj.FYear, Current.Obj.FMonth, Ignored);
        Current.Obj.ClosePopup;
        Current.Obj.FOwner := Input;
        Current.Obj.ShowMonth;
      end;
  else
    Result := False;
  end;
end;

{ The page that asks is named, so that nobody takes its words for those of the browser. }
function NameOfPage(Window: TDOMWindow): UnicodeString;
var
  Url: TGURL;
begin
  Url := GURL(Window.Document.Url);
  Result := UTF8Decode(Url.Host);
  if Url.HasPort then Result := Result + ':' + UTF8Decode(Url.Port);
  if Result = '' then Result := 'This page';
  if Window.Frame.Parent <> nil then Result := 'A part of this page (' + Result + ')';
end;

{ alert, confirm and prompt }
function TellAll(Window: TDOMWindow; const Kind, Text, Fallback: UnicodeString; out Answer: UnicodeString): Boolean;
var
  Popup: TPopup;
  Title: UnicodeString;
begin
  Answer := '';
  { a page that nobody sees cannot ask anything }
  if Window.Frame.Top <> Current.Obj.Page.Frame then Exit(False);
  Title := NameOfPage(Window) + ' says';
  if Kind = 'alert' then Popup := TPopup.CreateQuestion(kTelling, Title, Text, '', 'OK', '')
  else if Kind = 'confirm' then Popup := TPopup.CreateQuestion(kAsking, Title, Text, '', 'OK', 'Cancel')
  else Popup := TPopup.CreateQuestion(kWriting, Title, Text, Fallback, 'OK', 'Cancel');
  Current.Obj.Ask(Popup);
  Result := Popup.Choice = 'yes';
  if Result then Answer := Popup.Written;
end;

function AskToStay(Window: TDOMWindow): Boolean;
var
  Popup: TPopup;
begin
  if Window.Frame.Top <> Current.Obj.Page.Frame then Exit(False);
  Popup := TPopup.CreateQuestion(kAsking, 'Leave this page?', 'Changes that you made may not be saved.', '', 'Leave',
    'Stay');
  Current.Obj.Ask(Popup);
  Result := (Popup.Choice <> 'yes') and not Current.Obj.FIsClosed;
end;

procedure TellNews(const Text: UnicodeString);
begin
  Current.Obj.Announce(Text);
end;

procedure SaveFile(Frame: TFrame; const Answer: TFetched; const Name: UnicodeString);
var
  Path: UnicodeString;
begin
  Path := SaveDownload(Answer, Name);
  if Path <> '' then Current.Obj.Announce('Saved as ' + Path)
  else Current.Obj.Announce('The file ' + SuggestedFileName(Answer, Name) + ' could not be saved.');
end;

procedure OpenMenu(Page: TFrame; Target: TElement; X, Y: Double);
var
  About: TMenuTarget;
  Popup: TPopup;
  Zoom: Double;
  History: TSessionHistory;
begin
  { the toolbar has none }
  if (Page <> Current.Obj.Page.Frame) or (Current.Obj.FPopup <> nil) then Exit;
  About := Default(TMenuTarget);
  LookAround(Target, About.Link, About.Image);
  About.IsWritable := (Target is TTextControl) and IsWritable(Target) or (EditingHostOf(Target) <> nil);
  About.CanUndo := CanUndo(WindowOf(Target));
  About.CanRedo := CanRedo(WindowOf(Target));
  About.HasMarked := MarkedText(WindowOf(Target)) <> '';
  History := Page.History;
  if History <> nil then
  begin
    About.CanGoBack := History.Index > 0;
    About.CanGoForward := History.Index < History.Count - 1;
  end;
  Popup := TPopup.CreateList(ItemsOfMenu(About));
  Current.Obj.ShowPopup(Popup, kForMenu, Target);
  Zoom := Current.Obj.Page.Zoom;
  Popup.PlaceBeside(TRect.Create(Round(X * Zoom), Round(Y * Zoom) + kToolbarHeight, 1, 1), Current.Obj.PageArea, False);
end;

{ Pages are shown larger or smaller by their host, as in Chromium. }
function HostOf(Widget: TWebFrameWidget): RawByteString;
begin
  Result := TGURL.Create(SV(UTF8Encode(Widget.Frame.Window.Document.Url))).Host;
end;

{ --- TBrowser --- }

{ the last part }
function NameOfPath(const Path: RawByteString): RawByteString;
begin
  Result := Copy(Path, Length(FolderAround(Path)) + 1, Length(Path));
  if (Result <> '') and (Result[1] = '/') then Delete(Result, 1, 1);
end;


constructor TBrowser.Create(AWindow: TPlatformWindow);
begin
  FWindow := AWindow;
  FScale := 1;
  Current.Obj := Self;
  ErrorPage := MakeErrorPage;
  ShowsScrollbars := True;
  ReadClipboard := TextOfClipboard;
  WriteClipboard := SetTextOfClipboard;
  OpensList := OpenList;
  OpensPicker := OpenPicker;
  OpensMenu := OpenMenu;
  PersonScrollsSmoothly := True;
  Tell := TellAll;
  AsksToStay := AskToStay;
  KeepDownload := SaveFile;
  OnDownloadNews := TellNews;
  TakeDownloads;
  FToolbar := TToolbar.Create;
  FToolbar.OnCommand := Obey;
end;

procedure TBrowser.Trace(Visitor: TVisitor);
var
  Tab: TTab;
begin
  inherited Trace(Visitor);
  Visitor.Trace(FToolbar);
  for Tab in FTabs do Visitor.Trace(Tab);
  Visitor.Trace(FPressed);
  Visitor.Trace(FPopup);
  Visitor.Trace(FOwner);
  Visitor.Trace(FNote);
end;

function TBrowser.Page: TWebFrameWidget;
begin
  Result := FTabs[FSelected].Widget;
end;

function TBrowser.PageArea: TRect;
begin
  Result := TRect.Create(0, kToolbarHeight, FWidth, FHeight - kToolbarHeight);
end;

function TBrowser.OnScreen(const Area: TRect): TRect;
begin
  Result := TRect.Bounds(Floor(Area.X * FScale), Floor(Area.Y * FScale), Ceil(Area.Right * FScale),
    Ceil(Area.Bottom * FScale));
  Result.Intersect(TRect.Create(0, 0, FWindow.Width, FWindow.Height));
end;

procedure TBrowser.FromScreen(var Event: TWindowEvent);
begin
  Event.X := Floor(Event.X / FScale);
  Event.Y := Floor(Event.Y / FScale);
end;

procedure TBrowser.ShowOnScreen(const Area: TRect);
begin
  FWindow.Show(FPixels.Pixmap.Pixels, FWindow.Width * 4, OnScreen(Area));
end;

{ The steps are those of Chromium. }
procedure TBrowser.ChangeZoom(Steps: LongInt);
const
  kZooms: array[0..16] of Double = (0.25, 0.33, 0.5, 0.67, 0.75, 0.8, 0.9, 1, 1.1, 1.25, 1.5, 1.75, 2, 2.5, 3, 4, 5);
  kUsual = 7;
var
  I, J: LongInt;
  Host: RawByteString;
begin
  I := kUsual;
  if Steps <> 0 then
  begin
    for J := 0 to High(kZooms) do
      if Page.Zoom >= kZooms[J] then I := J;
    I := EnsureRange(I + Steps, 0, High(kZooms));
  end;
  Host := HostOf(Page);
  for J := High(FZooms) downto 0 do
    if FZooms[J].Host = Host then Delete(FZooms, J, 1);
  if I <> kUsual then
  begin
    SetLength(FZooms, Length(FZooms) + 1);
    FZooms[High(FZooms)].Host := Host;
    FZooms[High(FZooms)].Zoom := kZooms[I];
  end;
  { what lies on the page has lost its place }
  if (FPopup <> nil) and not FPopup.IsModal then ClosePopup;
  for J := 0 to High(FTabs) do FindZoom(FTabs[J].Widget);
  Announce(UnicodeString(IntToStr(Round(kZooms[I] * 100))) + ' %');
end;

procedure TBrowser.FindZoom(Widget: TWebFrameWidget);
var
  I: LongInt;
  Host: RawByteString;
  Zoom: Double;
begin
  Zoom := 1;
  if FZooms <> nil then
  begin
    Host := HostOf(Widget);
    for I := 0 to High(FZooms) do
      if FZooms[I].Host = Host then Zoom := FZooms[I].Zoom;
  end;
  Widget.Zoom := Zoom;
end;

procedure TBrowser.ShowPopup(Popup: TPopup; Purpose: TPopupPurpose; Owner: TElement);
begin
  ClosePopup;
  FPopup := Popup;
  FPurpose := Purpose;
  FOwner := Owner;
end;

procedure TBrowser.ClosePopup;
begin
  if FPopup = nil then Exit;
  if FPressed = FPopup.Widget then FPressed := nil;
  FPopup := nil;
  FPurpose := kForNothing;
  FOwner := nil;
  { what was under it has to be drawn again }
  FToolbar.Widget.Invalidate;
  if FTabs <> nil then Page.Invalidate;
end;

procedure TBrowser.ShowMonth;
var
  Input: THTMLInputElement;
  Day: Double;
  Year, Month, Chosen: Word;
begin
  Input := FOwner as THTMLInputElement;
  Chosen := 0;
  if NumberOfValue(kDate, Input.Value, Day) then
  begin
    DecodeDate(Day / 86400000 + 25569, Year, Month, Chosen);
    if (Year <> FYear) or (Month <> FMonth) then Chosen := 0;
  end;
  ShowPopup(TPopup.CreateMonth(FYear, FMonth, Chosen), kForDay, Input);
  FPopup.PlaceBeside(AreaOf(Input), PageArea, False);
end;

procedure TBrowser.OpenFind;
begin
  if (FPopup = nil) or (FPurpose <> kForFind) then
  begin
    ShowPopup(TPopup.CreateFind(FWanted), kForFind, nil);
    FPopup.PlaceInCorner(PageArea);
  end;
  { what was there before is marked, so that it goes as soon as somebody writes }
  FPopup.Enter;
end;

procedure TBrowser.Find(Way: TFindWay);
var
  Index, Count: LongInt;
begin
  if (FPopup <> nil) and (FPurpose = kForFind) then FWanted := FPopup.Text;
  FindText(Page.Frame.Window, FWanted, Way, Index, Count);
  if (FPopup <> nil) and (FPurpose = kForFind) then FPopup.ShowCount(Index, Count);
end;

procedure TBrowser.TakeFindKey(const Event: TWindowEvent);
var
  HasMain: Boolean;
begin
  HasMain := Event.Modifiers * [kWithControl, kWithMeta] <> [];
  if Event.Kind <> kKeyDown then FPopup.Widget.Handle(Event, FPopup.Area.X, FPopup.Area.Y)
  else if Event.Key = 'Escape' then
  begin
    ClosePopup;
    ToPage;
  end
  else if (Event.Key = 'Enter') or (Event.Key = 'F3') or HasMain and (ToAsciiLowerString(Event.Key) = 'g') then
  begin
    if kWithShift in Event.Modifiers then Find(kFindPrevious) else Find(kFindNext);
  end
  else if HasMain and (ToAsciiLowerString(Event.Key) = 'f') then OpenFind
  { these move the page under it }
  else if (Event.Key = 'PageUp') or (Event.Key = 'PageDown') or (Event.Key = 'ArrowUp') or
    (Event.Key = 'ArrowDown') then
    Page.Handle(Event, 0, kToolbarHeight)
  else
  begin
    { whatever else belongs to the browser, such as a new tab }
    if (HasMain or (Length(Event.Key) > 1)) and TakeShortcut(Event) then Exit;
    FPopup.Widget.Handle(Event, FPopup.Area.X, FPopup.Area.Y);
    if FPopup.Text <> FWanted then Find(kFindHere);
  end;
end;

procedure TBrowser.FinishPopup;
var
  Choice: UnicodeString;
  Purpose: TPopupPurpose;
  Owner: TElement;
begin
  Choice := FPopup.Choice;
  Purpose := FPurpose;
  if Purpose = kForFind then
  begin
    { its buttons can be pressed again and again }
    FPopup.IsDone := False;
    if Choice = 'next' then Find(kFindNext)
    else if Choice = 'previous' then Find(kFindPrevious)
    else ClosePopup;
    Exit;
  end;
  Owner := FOwner;
  { the page may open another one at once }
  ClosePopup;
  if (Choice = '') or not Owner.IsConnected then Exit;
  case Purpose of
    kForList: ChooseOption(THTMLSelectElement(Owner), OptionOfList(THTMLSelectElement(Owner), Choice));
    kForMenu: DoMenu(Choice, Owner);
    kForColor: ChooseValue(THTMLInputElement(Owner), Choice);
    kForDay:
      if (Choice = 'back') or (Choice = 'on') then
      begin
        FOwner := Owner;
        if Choice = 'back' then Dec(FMonth) else Inc(FMonth);
        if FMonth = 0 then
        begin
          FMonth := 12;
          Dec(FYear);
        end;
        if FMonth = 13 then
        begin
          FMonth := 1;
          Inc(FYear);
        end;
        if (FYear < 1) or (FYear > 9999) then FYear := 2000;
        ShowMonth;
      end
      else
        ChooseValue(THTMLInputElement(Owner), UnicodeString(Format('%.4d-%.2d-%.2d', [FYear, FMonth,
          StrToIntDef(Choice, 1)])));
  end;
end;

procedure TBrowser.DoMenu(const Command: UnicodeString; Target: TElement);
var
  Link, Image: UnicodeString;
  Window: TDOMWindow;

  { behind this one }
  procedure OpenBeside(const Address: UnicodeString);
  var
    Frame: TFrame;
  begin
    { the same rule as for a link that is clicked }
    if TGURL.Create(SV(UTF8Encode(Address))).SchemeIsFile and not Window.IsOfFile then Exit;
    Frame := NewPage;
    Frame.IsInBackground := True;
    Frame.Navigate(TGURL.Create(SV(UTF8Encode(Address))));
  end;

  { it cannot be undone, so it asks first }
  procedure ForgetAll;
  var
    Popup: TPopup;
  begin
    Popup := TPopup.CreateQuestion(kAsking, 'Delete cookies and stored data',
      'You will be signed out of all pages, and they forget your settings.', '', 'Delete', 'Cancel');
    Ask(Popup);
    if Popup.Choice = 'yes' then ForgetProfile;
  end;

begin
  LookAround(Target, Link, Image);
  Window := WindowOf(Target);
  if Command = 'back' then Page.Frame.Traverse(-1)
  else if Command = 'forward' then Page.Frame.Traverse(1)
  else if Command = 'reload' then Page.Frame.Reload
  else if Command = 'link' then OpenBeside(Link)
  else if Command = 'copylink' then FWindow.SetClipboardText(Link)
  else if Command = 'image' then OpenBeside(Image)
  else if Command = 'copyimage' then FWindow.SetClipboardText(Image)
  else if Command = 'undo' then Undo(Window)
  else if Command = 'redo' then Redo(Window)
  else if Command = 'cut' then DoClipboardCommand(Window, kCutCommand)
  else if Command = 'copy' then DoClipboardCommand(Window, kCopyCommand)
  else if Command = 'paste' then DoClipboardCommand(Window, kPasteCommand)
  else if Command = 'all' then SelectAll(Window)
  else if Command = 'forget' then ForgetAll;
end;

{ This runs within a script that has called alert(), or within the reading of an event. So none of the tasks of pages
  may run here, only the window and the network go on, whose answers wait in the queue. }
procedure TBrowser.Ask(Popup: TPopup);
var
  Left: Int64;
begin
  ShowPopup(Popup, kForNothing, nil);
  Popup.PlaceAtTop(PageArea);
  { a button that is held is for the page before the question }
  FPressed := nil;
  Popup.Enter;
  while not Popup.IsDone and not FIsClosed and (FPopup = Popup) do
  begin
    ReadWindow;
    TakeEvents;
    if Popup.IsDone or FIsClosed then Break;
    Blink;
    Left := TimeToStep;
    if TimeToPaint = 0 then Paint
    else
    begin
      ReadWindow;
      if FEvents = nil then WaitForPages(Left);
    end;
    FWindow.SetCursor(FCursor);
  end;
  if FPopup = Popup then ClosePopup;
  if FTabs = nil then Exit;
  Page.ReleaseMouse;
  if Popup.HasField then SetFocusedWindow(Page.Frame.Window);
end;

{ Goes from folder to folder until somebody chooses a file. If the field takes several, the list stays until all are
  chosen; to choose one again takes it out. }
procedure TBrowser.ChooseFile(Input: THTMLInputElement);
const
  { a page gets no file that is larger }
  kLargest = 512 * 1024 * 1024;
var
  Folder, Path, Bytes: RawByteString;
  Chosen: array of RawByteString;
  Names: array of UnicodeString;
  Popup: TPopup;
  Files: TFileList;
  TakesMany: Boolean;
  Count: LongInt;

  { into the list, or out of it }
  procedure Take;
  var
    I: LongInt;
  begin
    for I := 0 to High(Chosen) do
      if Chosen[I] = Path then
      begin
        Delete(Chosen, I, 1);
        Exit;
      end;
    Insert(Path, Chosen, Length(Chosen));
  end;

begin
  Chosen := nil;
  TakesMany := Input.HasAttribute(TQualifiedName(kMultipleAttr));
  Folder := PlatformHome;
  if Folder = '' then Folder := '/';
  repeat
    if TakesMany then
      Popup := TPopup.CreateList(ItemsOfFolder(Folder, Chosen), 'Choose files in ' + UTF8Decode(Folder))
    else
      Popup := TPopup.CreateList(ItemsOfFolder(Folder, []), 'Choose a file in ' + UTF8Decode(Folder));
    Popup.IsModal := True;
    Ask(Popup);
    if (Popup.Choice = '') or FIsClosed then Exit;
    if Popup.Choice = './' then Break;
    if Popup.Choice = '../' then Folder := FolderAround(Folder)
    else
    begin
      Path := FileInFolder(Folder, UTF8Encode(Popup.Choice));
      if Path[Length(Path)] = '/' then Folder := Copy(Path, 1, Length(Path) - 1)
      else
      begin
        Take;
        if not TakesMany then Break;
      end;
    end;
  until False;
  Files := TFileList.Create;
  Names := nil;
  for Path in Chosen do
  begin
    if not PlatformFile(Path, kLargest, Bytes) then
    begin
      Announce('The file ' + UTF8Decode(NameOfPath(Path)) + ' cannot be read.');
      Exit;
    end;
    Files.Add(TFile.Create(Bytes, UTF8Decode(NameOfPath(Path)), MimeTypeOfFile(Path), 0));
    Insert(UTF8Decode(NameOfPath(Path)), Names, Length(Names));
  end;
  if not Input.IsConnected then Exit;
  Input.Files := Files;
  SetLength(Input.FileNames, Length(Names));
  for Count := 0 to High(Names) do Input.FileNames[Count] := Names[Count];
  Input.NoteChange;
  FireInputAndChange(Input);
end;

procedure TBrowser.Announce(const Text: UnicodeString);
begin
  FNews := Text;
  FNoteUntil := PlatformMicros + 6000000;
end;

procedure TBrowser.UpdateNote;
var
  Text, Image: UnicodeString;
begin
  Text := '';
  if (FNews <> '') and (PlatformMicros < FNoteUntil) then Text := FNews
  else
  begin
    FNews := '';
    if (FPopup = nil) and not FIsInToolbar and (FTabs <> nil) then
      LookAround(Page.ElementUnderMouse, Text, Image);
  end;
  if Text = FNoteText then Exit;
  FNoteText := Text;
  if FNote <> nil then Page.Invalidate;
  FNote := nil;
  if Text = '' then Exit;
  FNote := TPopup.CreateNote(Text);
  FNote.PlaceAtBottom(PageArea);
end;

{ Gives each part of the window its place. Pages that are not seen get their size when they are. }
procedure TBrowser.Layout;
begin
  { In quarters, so that the edge of the toolbar lies between two pixels. Nothing gets smaller than usual. }
  FScale := Max(1, Round(FWindow.Scale * 4) / 4);
  FWidth := Ceil(FWindow.Width / FScale);
  FHeight := Ceil(FWindow.Height / FScale);
  { a list that has lost its place goes; a question gets a new one }
  if (FPopup <> nil) and not FPopup.IsModal then ClosePopup;
  if FPopup <> nil then FPopup.PlaceAtTop(PageArea);
  FNote := nil;
  FNoteText := '';
  if (FPixels.Pixmap.Width <> FWindow.Width) or (FPixels.Pixmap.Height <> FWindow.Height) then
    FPixels.Allocate(FWindow.Width, FWindow.Height);
  { a new window that a page opens is as large as this one }
  WindowWidth := FWidth;
  WindowHeight := FHeight - kToolbarHeight;
  FToolbar.Widget.ScreenScale := FScale;
  FToolbar.Widget.Resize(FWidth, kToolbarHeight);
  if FTabs <> nil then
  begin
    Page.ScreenScale := FScale;
    Page.Resize(FWidth, FHeight - kToolbarHeight);
    Page.Invalidate;
  end;
  FToolbar.Widget.Invalidate;
end;

procedure TBrowser.AddTab(const Address: RawByteString);
var
  Tab: TTab;
begin
  Tab := TTab.Create;
  Tab.Widget := TWebFrameWidget.Create(NewPage);
  Insert(Tab, FTabs, Length(FTabs));
  SelectTab(High(FTabs));
  if Address <> '' then
    Open(Address)
  else
  begin
    FIsInToolbar := True;
    FToolbar.EditAddress;
  end;
end;

procedure TBrowser.SelectTab(Index: LongInt);
var
  I: LongInt;
  Tabs: array of TTab;
begin
  if (Index < 0) or (Index > High(FTabs)) then Exit;
  { First the page that was seen hears that it is not any more, and then the new one. A listener could close a tab, so
    this goes through a copy of the list. }
  Tabs := Copy(FTabs);
  for I := 0 to High(Tabs) do
    if (I <> Index) and not Tabs[I].Widget.Frame.IsClosed then Tabs[I].Widget.Frame.SetHidden(True);
  if not Tabs[Index].Widget.Frame.IsClosed then Tabs[Index].Widget.Frame.SetHidden(False);
  if FTabs[FSelected].Widget.Frame.Window <> nil then SetFocusedWindow(FTabs[Index].Widget.Frame.Window);
  if Index <> FSelected then FToolbar.ResetAddress;
  FSelected := Index;
  Inc(FSelections);
  FTabs[Index].Shown := FSelections;
  if FTabs[Index].IsDiscarded then
  begin
    FTabs[Index].IsDiscarded := False;
    FTabs[Index].Widget.Frame.Reload;
  end;
  FIsInToolbar := False;
  Layout;
end;

{ For computers with little memory, such as a Raspberry Pi with 1 GB, and for days with very many tabs. In three steps,
  after how much is in use once all unused objects are gone:
  from a quarter of the memory on, pages that nobody sees lose their boxes and pictures, which are made anew when
  somebody looks at them; from two fifths on, pages that were kept for going back go, and then the tabs that were not
  looked at for longest, one after the other, which are loaded again when they are selected; and from three fifths on
  the page that is shown gives way to one that says why. That is bad, but if the system has none left, the program ends
  with all that is in it. Chromium does all of this too, see its "discards" and "Aw, Snap!". }
procedure TBrowser.WatchMemory;

  { without the space between things, which grows as well. So the limits above are lower than one could think }
  function Share: Double;
  begin
    Result := (Int64(GetFPCHeapStatus.CurrHeapUsed) + Int64(HeapMapped)) / MemoryOfMachine;
  end;

const
  kHideAt = 0.25;
  kDiscardAt = 0.4;
  kGiveUpAt = 0.6;
  { a page that has given way needs a moment to go }
  kPause = 500 * 1000;
var
  Oldest: TTab;
  Tab: TTab;
  HasChanged: Boolean;
begin
  if MemoryOfMachine <= 0 then Exit;
  if (CountOfCollections = FCollections) and ((FLooksAgainAt = 0) or (PlatformMicros < FLooksAgainAt)) then Exit;
  if FLooksAgainAt <> 0 then CollectAllGarbage;
  FLooksAgainAt := 0;
  FCollections := CountOfCollections;
  if Share < kHideAt then Exit;
  HasChanged := False;
  { scripts are compiled again when they are needed }
  ClearCompilationCache;
  for Tab in FTabs do
  begin
    if Tab.Widget.Frame.ForgetLayouts(Tab <> FTabs[FSelected]) then HasChanged := True;
    if (Tab <> FTabs[FSelected]) and Tab.Widget.ForgetPictures then HasChanged := True;
  end;
  if HasChanged then CollectAllGarbage;
  FCollections := CountOfCollections;
  if Share < kDiscardAt then Exit;
  HasChanged := False;
  for Tab in FTabs do
    if (Tab.Widget.Frame.History <> nil) and Tab.Widget.Frame.History.ForgetAllPages then HasChanged := True;
  if HasChanged then CollectAllGarbage;
  FCollections := CountOfCollections;
  if Share < kDiscardAt then Exit;
  Oldest := nil;
  for Tab in FTabs do
    if (Tab <> FTabs[FSelected]) and not Tab.IsDiscarded and Tab.Widget.Frame.CanComeBack and
      ((Oldest = nil) or (Tab.Shown < Oldest.Shown)) then Oldest := Tab;
  if Oldest <> nil then
  begin
    Oldest.OldTitle := Oldest.Title;
    Oldest.IsDiscarded := True;
    Oldest.Widget.Frame.GiveUp(ERR_OUT_OF_MEMORY);
  end
  else if (Share >= kGiveUpAt) and not Page.Frame.Window.IsOfError then Page.Frame.GiveUp(ERR_OUT_OF_MEMORY)
  else Exit;
  FLooksAgainAt := PlatformMicros + kPause;
end;

procedure TBrowser.CloseTab(Index: LongInt);
var
  Frame: TFrame;
begin
  if (Index < 0) or (Index > High(FTabs)) then Exit;
  Frame := FTabs[Index].Widget.Frame;
  if not Frame.IsClosed then
  begin
    { the page may ask to stay }
    if Frame.WarnOfEnd then Exit;
    Frame.Detach;
  end;
  if FPressed = FTabs[Index].Widget then FPressed := nil;
  Delete(FTabs, Index, 1);
  if FTabs = nil then
  begin
    FIsClosed := True;
    Exit;
  end;
  if (FSelected > Index) or (FSelected > High(FTabs)) then Dec(FSelected);
  FToolbar.ResetAddress;
  SelectTab(FSelected);
end;

procedure TBrowser.Open(const Address: RawByteString);
begin
  if Address = '' then Exit;
  FTabs[FSelected].Asked := UTF8Decode(Address);
  Page.Frame.Navigate(TGURL.Create(SV(Address)));
end;

{ Gives the keyboard to the page. }
procedure TBrowser.ToPage;
begin
  FIsInToolbar := False;
  SetFocusedElement(FToolbar.Widget.Frame.Window.Document, nil);
  SetFocusedWindow(Page.Frame.Window);
end;

{ What somebody has done with the toolbar. }
procedure TBrowser.Obey(Command: TToolbarCommand; Number: LongInt; const Text: UnicodeString);
begin
  case Command of
    kGoBack: Page.Frame.Traverse(-1);
    kGoForward: Page.Frame.Traverse(1);
    kGoReload: Page.Frame.Reload;
    kGoStop:
      begin
        Page.Frame.StopLoading;
        Page.Frame.Window.AbortLoads;
      end;
    kGoTo:
      begin
        ToPage;
        Open(AddressFor(Text));
      end;
    kNewTab: AddTab('');
    kCloseTab: CloseTab(Number);
    kSelectTab: SelectTab(Number);
    kLeaveAddress:
      ToPage;
  end;
end;

{ Takes all that has come from the window, so that nothing waits there any more. Moves of the mouse in a row are one. }
{ Somebody holds the edge of the window. This comes from within ReadWindow, where nothing else is under way. }
procedure TBrowser.WhileHeld;
begin
  ReadWindow;
  Step;
end;

procedure TBrowser.ReadWindow;
var
  Event: TWindowEvent;
begin
  while FWindow.Next(Event) do
    if (Event.Kind = kMouseMove) and (FEvents <> nil) and (FEvents[High(FEvents)].Kind = kMouseMove) then
      FEvents[High(FEvents)] := Event
    else if (Event.Kind = kMouseWheel) and (FEvents <> nil) and (FEvents[High(FEvents)].Kind = kMouseWheel) then
    begin
      { a page that is slow to draw then goes further at once, and does not lag behind }
      Event.DeltaX := Event.DeltaX + FEvents[High(FEvents)].DeltaX;
      Event.DeltaY := Event.DeltaY + FEvents[High(FEvents)].DeltaY;
      FEvents[High(FEvents)] := Event;
    end
    else
      Insert(Event, FEvents, Length(FEvents));
end;

function TBrowser.TakeShortcut(const Event: TWindowEvent): Boolean;
var
  Key: UnicodeString;
  { the key with which shortcuts are written: Control, and Command on a Mac }
  HasMain, HasShift, IsAlt: Boolean;
begin
  Result := False;
  if Event.Kind <> kKeyDown then Exit;
  Key := ToAsciiLowerString(Event.Key);
  HasMain := Event.Modifiers * [kWithControl, kWithAlt,
    kWithMeta] = [{$ifdef DARWIN}kWithMeta{$else}kWithControl{$endif}];
  HasShift := kWithShift in Event.Modifiers;
  { on a Mac that key writes other characters, and goes through a text by words }
  IsAlt := {$ifdef DARWIN}False{$else}Event.Modifiers = [kWithAlt]{$endif};
  Result := True;
  { These go on as long as the key is held, as in chrome/browser/ui/accelerator_table.cc. }
  if (Key = 'f3') or HasMain and (Key = 'g') then
  begin
    if FWanted = '' then OpenFind
    else if HasShift then Find(kFindPrevious)
    else Find(kFindNext);
  end
  else if (kWithControl in Event.Modifiers) and (Key = 'tab') then
  begin
    if HasShift then SelectTab((FSelected + High(FTabs)) mod Length(FTabs))
    else SelectTab((FSelected + 1) mod Length(FTabs));
  end
  else if HasMain and (Key = 'pagedown') then SelectTab((FSelected + 1) mod Length(FTabs))
  else if HasMain and (Key = 'pageup') then SelectTab((FSelected + High(FTabs)) mod Length(FTabs))
  { All others are done once for each press. Otherwise somebody who holds Control and W a moment too long would lose one
    tab after the other. }
  else if Event.IsRepeat then Result := False
  else if HasMain and (Key = 't') then AddTab('')
  else if HasMain and ((Key = 'w') or (Key = 'f4')) then CloseTab(FSelected)
  else if HasMain and (Key = 'l') or IsAlt and (Key = 'd') or (Event.Modifiers = []) and
    (Key = 'f6') then
  begin
    FIsInToolbar := True;
    FToolbar.EditAddress;
  end
  else if HasMain and (Key = 'f') then OpenFind
  { the plus is often on a key that needs Shift, or is the one with the equals sign }
  else if HasMain and ((Key = '+') or (Key = '=')) then ChangeZoom(1)
  else if HasMain and (Key = '-') then ChangeZoom(-1)
  else if HasMain and (Key = '0') then ChangeZoom(0)
  else if HasMain and (Key = 'r') or (Key = 'f5') then Page.Frame.Reload
  else if IsAlt and (Key = 'arrowleft') then Page.Frame.Traverse(-1)
  else if IsAlt and (Key = 'arrowright') then Page.Frame.Traverse(1)
  {$ifdef DARWIN}
  else if HasMain and (Key = '[') then Page.Frame.Traverse(-1)
  else if HasMain and (Key = ']') then Page.Frame.Traverse(1)
  {$endif}
  else if HasMain and (Length(Key) = 1) and (Key[1] >= '1') and (Key[1] <= '8') then
    SelectTab(Ord(Key[1]) - Ord('1'))
  else if HasMain and (Key = '9') then SelectTab(High(FTabs))
  else if (Key = 'escape') and not FIsInToolbar and FTabs[FSelected].IsLoading then Obey(kGoStop, -1, '')
  else Result := False;
end;

{ Goes to the part of the window that it is over. }
procedure TBrowser.TakeMouse(const Event: TWindowEvent);
var
  WasFor: TPopupPurpose;
  Part, Other: TWebFrameWidget;
  Leave: TWindowEvent;

  procedure Give(Widget: TWebFrameWidget; const What: TWindowEvent);
  begin
    if Widget = FToolbar.Widget then Widget.Handle(What, 0, 0) else Widget.Handle(What, 0, kToolbarHeight);
  end;

  function IsWithin(const Area: TRect): Boolean;
  begin
    Result := (Event.X >= Area.X) and (Event.X < Area.Right) and (Event.Y >= Area.Y) and (Event.Y < Area.Bottom);
  end;

begin
  if (FPopup <> nil) and (FPressed = nil) then
  begin
    WasFor := FPurpose;
    if IsWithin(FPopup.Area) then
    begin
      FPopup.Handle(Event);
      FCursor := FPopup.Widget.Cursor;
    end
    { a press beside a list closes it and does nothing else }
    else if (Event.Kind = kMouseDown) and not FPopup.IsModal then ClosePopup;
    { while somebody looks for something the page can be used as always }
    if (FPopup <> nil) and (FPurpose <> kForFind) or (FPopup <> nil) and IsWithin(FPopup.Area) then Exit;
    if (FPopup = nil) and (WasFor <> kForFind) then Exit;
  end;
  Part := FPressed;
  if Part = nil then
    if Event.Y < kToolbarHeight then Part := FToolbar.Widget else Part := Page;
  { the wheel with Control makes the page larger or smaller }
  if (Event.Kind = kMouseWheel) and (Part = Page) and (Event.Modifiers = [kWithControl]) then
  begin
    if Event.DeltaY < 0 then ChangeZoom(1) else if Event.DeltaY > 0 then ChangeZoom(-1);
    Exit;
  end;
  if Part = Page then Other := FToolbar.Widget else Other := Page;
  { buttons for going back and forward that some mice have }
  if (Event.Kind = kMouseDown) and (Event.Button in [3, 4]) then
  begin
    if Event.Button = 3 then Page.Frame.Traverse(-1) else Page.Frame.Traverse(1);
    Exit;
  end;
  Leave := Default(TWindowEvent);
  Leave.Kind := kMouseLeave;
  Give(Other, Leave);
  if Event.Kind = kMouseDown then
  begin
    FPressed := Part;
    FIsInToolbar := Part = FToolbar.Widget;
  end;
  if Event.Kind = kMouseUp then FPressed := nil;
  Give(Part, Event);
  { a press on the toolbar beside the line leaves the keyboard with the page }
  if FTabs = nil then Exit;
  if FIsInToolbar and (FToolbar.Widget.Frame.Window.Document.FocusedElement = nil) then ToPage;
  if Event.Kind <> kMouseLeave then FCursor := Part.Cursor;
end;

{ A dead key writes nothing. The letter after it is changed. }
procedure TBrowser.TakeAccent(var Event: TWindowEvent);
begin
  if Event.Kind <> kKeyDown then Exit;
  if Event.Accent <> #0 then FAccent := Event.Accent
  else if FAccent <> #0 then
  begin
    { a key such as Shift is only on the way to the letter }
    if (Event.Key = 'Shift') or (Event.Key = 'AltGraph') or (Event.Key = 'CapsLock') then Exit;
    if (Length(Event.Key) = 1) and (Event.Modifiers * [kWithControl, kWithMeta] = []) then
      Event.Key := WithAccent(FAccent, Event.Key);
    FAccent := #0;
  end;
end;

{ With a page that is slow this ends before all of them are taken. The others wait for the next task, and before that
  unused objects are thrown away: each event may have made a whole layout. }
procedure TBrowser.TakeEvents;
const
  { microseconds }
  kLongEnough = 10000;
var
  Events: array of TWindowEvent;
  I: SizeInt;
  Start: Int64;
begin
  Start := PlatformMicros;
  Events := FEvents;
  FEvents := nil;
  for I := 0 to High(Events) do
  begin
    if FIsClosed then Exit;
    if (I > 0) and (PlatformMicros - Start > kLongEnough) then
    begin
      Delete(Events, 0, I);
      { what has come meanwhile is behind them }
      Insert(Events, FEvents, 0);
      Exit;
    end;
    case Events[I].Kind of
      kWindowClose: FIsClosed := True;
      kWindowSize: Layout;
      kWindowExposed:
        { if the size has changed since, all of it is about to be drawn anew }
        if (FPixels.Pixmap.Width = FWindow.Width) and (FPixels.Pixmap.Height = FWindow.Height) then
          FWindow.Show(FPixels.Pixmap.Pixels, FWindow.Width * 4, Events[I].Area);
      kWindowFocus, kWindowBlur: ;
      kKeyDown, kKeyUp:
      begin
        ShowCaret;
        TakeAccent(Events[I]);
        if (FPopup <> nil) and (FPurpose = kForFind) then TakeFindKey(Events[I])
        else if FPopup <> nil then FPopup.Handle(Events[I])
        else if not TakeShortcut(Events[I]) then
          if FIsInToolbar then FToolbar.Widget.Handle(Events[I], 0, 0) else Page.Handle(Events[I], 0, kToolbarHeight);
      end;
    else
      if Events[I].Kind = kMouseDown then ShowCaret;
      FromScreen(Events[I]);
      TakeMouse(Events[I]);
    end;
    if (FPopup <> nil) and FPopup.IsDone and not FPopup.IsModal then FinishPopup;
  end;
end;

{ Pages open and close others. Those that are new get a tab, and those that are closed lose theirs. }
procedure TBrowser.LookForPages;
var
  I, J: SizeInt;
  Tab: TTab;
  IsKnown: Boolean;
begin
  for I := High(FTabs) downto 0 do
    if FTabs[I].Widget.Frame.IsClosed then CloseTab(I);
  if FIsClosed then Exit;
  for I := 0 to High(Pages.Obj.Frames) do
  begin
    IsKnown := False;
    for J := 0 to High(FTabs) do IsKnown := IsKnown or (FTabs[J].Widget.Frame = Pages.Obj.Frames[I]);
    if IsKnown then Continue;
    Tab := TTab.Create;
    Tab.Widget := TWebFrameWidget.Create(Pages.Obj.Frames[I]);
    { beside the one that has opened it }
    Insert(Tab, FTabs, FSelected + 1);
    if Pages.Obj.Frames[I].IsInBackground then
    begin
      Tab.Widget.ScreenScale := FScale;
      Tab.Widget.Resize(FWidth, FHeight - kToolbarHeight);
    end
    else
      SelectTab(FSelected + 1);
  end;
end;

{ One bit for each tab, below a one that says how many there are. With more than 63 tabs the first ones fall out. }
function TBrowser.LoadingState: QWord;
var
  Tab: TTab;
begin
  Result := 1;
  for Tab in FTabs do
    Result := Result shl 1 or QWord(Ord(Tab.IsLoading));
end;

{ Tells the toolbar and the window how all is now. }
procedure TBrowser.ShowState;
var
  Look: TToolbarLook;
  I: SizeInt;
  History: TObject;
  Title: UnicodeString;
begin
  FShownLoading := LoadingState;
  Look := Default(TToolbarLook);
  SetLength(Look.Tabs, Length(FTabs));
  for I := 0 to High(FTabs) do
  begin
    FTabs[I].FindIcon;
    FindZoom(FTabs[I].Widget);
    Look.Tabs[I].Title := FTabs[I].Title;
    Look.Tabs[I].Icon := FTabs[I].Icon;
    Look.Tabs[I].IsLoading := FTabs[I].IsLoading;
  end;
  Look.Selected := FSelected;
  Look.Address := FTabs[FSelected].Address;
  History := Page.Frame.History;
  if History <> nil then
  begin
    Look.CanGoBack := Page.Frame.History.Index > 0;
    Look.CanGoForward := Page.Frame.History.Index < Page.Frame.History.Count - 1;
  end;
  FToolbar.Show(Look);
  Title := FTabs[FSelected].Title;
  if Title <> FTitle then
  begin
    FTitle := Title;
    FWindow.SetTitle(Title + ' - BLAISE');
  end;
end;

function TBrowser.TimeToPaint: Int64;
begin
  if (FTabs = nil) or not Page.NeedsPaint and not FToolbar.Widget.NeedsPaint and
    ((FPopup = nil) or not FPopup.Widget.NeedsPaint) and ((FNote = nil) or not FNote.Widget.NeedsPaint) then Exit(-1);
  Result := FNextPaint - PlatformMicros;
  if Result < 0 then Result := 0;
end;

function TBrowser.PartWithCaret: TWebFrameWidget;
var
  Window: TDOMWindow;
begin
  if FTabs = nil then Exit(nil);
  if (FPopup <> nil) and FPopup.HasField then Exit(FPopup.Widget);
  if FIsInToolbar then Result := FToolbar.Widget else Result := Page;
  { it may be in a frame within the page }
  Window := FocusedWindow;
  if (Window = nil) or (Window.Document = nil) or (Window.Document.FocusedElement = nil) or
    not ShowsCaret(Window.Document.FocusedElement) then Result := nil;
end;

procedure TBrowser.ShowCaret;
begin
  if IsCaretHidden and (PartWithCaret <> nil) then PartWithCaret.Invalidate;
  IsCaretHidden := False;
  FNextBlink := PlatformMicros + kBlink;
end;

{ On and off, but not on a computer that has enough to do with drawing already. }
procedure TBrowser.Blink;
begin
  if PartWithCaret = nil then
  begin
    IsCaretHidden := False;
    FNextBlink := 0;
    Exit;
  end;
  if FNextBlink = 0 then FNextBlink := PlatformMicros + kBlink;
  if PlatformMicros < FNextBlink then Exit;
  FNextBlink := PlatformMicros + kBlink;
  if FTook > kBlink div 10 then
  begin
    if not IsCaretHidden then Exit;
    IsCaretHidden := False;
  end
  else IsCaretHidden := not IsCaretHidden;
  PartWithCaret.Invalidate;
end;

function TBrowser.TimeToStep: Int64;

  procedure WaitUntil(Time: Int64);
  var
    Left: Int64;
  begin
    Left := Time - PlatformMicros;
    if Left < 0 then Left := 0;
    if (Result < 0) or (Left < Result) then Result := Left;
  end;

begin
  Result := TimeToPaint;
  if Result = 0 then Exit;
  { The end of loading often changes nothing in the page itself, but the toolbar shows it. }
  if LoadingState <> FShownLoading then Exit(0);
  if FNextBlink <> 0 then WaitUntil(FNextBlink);
  { news that are seen go after a while, and those that are new have to be shown }
  if (FNews <> '') and (FNoteText = FNews) then WaitUntil(FNoteUntil)
  else if FNews <> '' then Result := 0;
end;

procedure TBrowser.Paint;
const
  { microseconds: there are never more than 60 pictures in a second }
  kFrame = 16000;
var
  Start, Took: Int64;
  IsNew: Boolean;

  { True if it was drawn }
  function PaintPart(Widget: TWebFrameWidget; const Area: TRect): Boolean;
  var
    Place: TRect;
  begin
    Result := Widget.NeedsPaint and (Area.Height > 0) and (Area.Width > 0);
    if not Result then Exit;
    Place := OnScreen(Area);
    { a list or a line of text may be new, and does not know yet what the screen is like }
    Widget.ScreenScale := FScale;
    Widget.Paint(FPixels.Pixmap.Subset(TSkIRect.MakeXYWH(Place.X, Place.Y, Place.Width, Place.Height)));
  end;

begin
  Start := PlatformMicros;
  if PaintPart(FToolbar.Widget, TRect.Create(0, 0, FWidth, kToolbarHeight)) then
    ShowOnScreen(TRect.Create(0, 0, FWidth, kToolbarHeight));
  { What lies on the page is drawn again after it, and both go to the window at once, so that nothing flickers. }
  IsNew := PaintPart(Page, PageArea);
  if IsNew then
  begin
    if FPopup <> nil then FPopup.Widget.Invalidate;
    if FNote <> nil then FNote.Widget.Invalidate;
  end;
  if (FNote <> nil) and PaintPart(FNote.Widget, FNote.Area) and not IsNew then ShowOnScreen(FNote.Area);
  if (FPopup <> nil) and PaintPart(FPopup.Widget, FPopup.Area) and not IsNew then ShowOnScreen(FPopup.Area);
  if IsNew then ShowOnScreen(PageArea);
  Took := PlatformMicros - Start;
  FTook := Took;
  FNextPaint := Start + kFrame;
  { what takes long is not done all the time while a page is still being read }
  if Page.Frame.Window.Stage < TLoadStage.kLoaded then FNextPaint := FNextPaint + 3 * Took;
end;

procedure TBrowser.Step;
begin
  TakeEvents;
  if FIsClosed then Exit;
  LookForPages;
  if FIsClosed then Exit;
  Blink;
  UpdateNote;
  if (TimeToPaint = 0) or (LoadingState <> FShownLoading) then
  begin
    ShowState;
    Paint;
  end;
  FWindow.SetCursor(FCursor);
end;

procedure TBrowser.Run;
var
  Poll: TPlatformPoll;
begin
  Poll := Default(TPlatformPoll);
  Poll.Socket := FWindow.Socket;
  Poll.WantRead := True;
  NetworkContext.Session.Others := [Poll];
  WaitForPages := OnWaitForNetwork;
  OnWaitForNetwork := WaitForAll;
  FWindow.OnHeld := WhileHeld;
  OnIsNetworkBusy := WindowIsOpen;
  Layout;
  while not FIsClosed do
  begin
    RunTask;
    WatchMemory;
  end;
  StopDownloads;
  SaveProfile(True);
end;

end.
