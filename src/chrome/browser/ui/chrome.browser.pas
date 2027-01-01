{ chrome.browser - the window of the browser with all that is in it: the tabs and the toolbar, and the page of the tab
  that is chosen. In place of Chromium 150's chrome/browser/ui/browser.*, tabs/tab_strip_model.* and
  views/frame/browser_view.*. Copyright 2012 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  The pages themselves are in other processes, see content.web_contents. The browser gets their pictures, and tells them
  what somebody does with the mouse and the keyboard. Only the toolbar and what lies on a page, such as a menu, are made
  here, with the same means as a page. All happens in one queue of tasks. While it waits for the network, for the pages
  or for the time of the next task, it also waits for the window, and what somebody does there becomes a task too. }
unit chrome.browser;

{$mode delphi}{$H+}

interface

uses
  gfx.geometry, skia.pixmap, skia.rect, ui.platform_window, blink.heap, blink.event_loop, blink.text_finder,
  blink.web_frame_widget, chrome.popup, chrome.popup_contents, chrome.toolbar, content.page_host,
  content.page_messages, content.web_contents;

type
  { What the popup that is open is for. A page asks for all but the last three }
  TPopupPurpose = (kForNothing, kForList, kForMenu, kForColor, kForDay, kForFiles, kForAnswer, kForFind, kForForget);

  { a part of the window that gets what the mouse does }
  TWindowPart = (kNoPart, kOnToolbar, kOnPage, kOnPopup);

  { one tab of the window }
  TTab = record
    Contents: TWebContents;
    { its small picture as the page has sent it, and as an address for the toolbar }
    Icon: RawByteString;
    IconUrl: UnicodeString;
    { it could not be thrown away when memory was short }
    HasRefused: Boolean;
    { it is to go as soon as nothing is being done with it }
    IsClosing: Boolean;
  end;

  TBrowser = class(TGarbageCollected)
  private
    FWindow: TPlatformWindow;
    { what has come from it and was not looked at yet }
    FEvents: array of TWindowEvent;
    { The toolbar and the page, without what lies on them. If something does, FOver is what is seen: the page with that
      }
    FPixels, FOver: TSkBitmap;
    { something in it is new, and the window does not show it yet }
    FIsPageNew: Boolean;
    { Everything below here is measured in the pixels of a style sheet, of which each has FScale pixels of the screen.
      Only FPixels, FOver and FWindow are in pixels of the screen. }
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
    FPressed: TWindowPart;
    { which part it was over the last time }
    FMouseIn: TWindowPart;
    FCursor: TWindowCursor;
    { the toolbar does not show yet what is new in a tab }
    FHasNews: Boolean;
    { how many times a tab was selected }
    FSelections: LongInt;
    { when WatchMemory looks again }
    FLooksAgainAt: Int64;
    { what pages were asked to forget: see TToPage.kForget }
    FForgets: LongInt;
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
    { what lies on top of the page, or nil. Its answer goes to FAsker, which is the place of a page }
    FPopup: TPopup;
    FPurpose: TPopupPurpose;
    FAsker: TPagePlace;
    FQuestion: TPageQuestion;
    { of the chooser for files: the folder that is shown, and what is chosen so far }
    FFolder: RawByteString;
    FChosen: array of RawByteString;
    { what the page says that the tab shows has ended }
    FNotice: TPopup;
    { what was looked for last }
    FWanted: UnicodeString;
    { the month that is shown, and the day of the page }
    FYear, FMonth: LongInt;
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
    procedure FindZoom(Tab: TWebContents);
    { how much room it has }
    function ViewWith(Zoom: Double): TPageView;
    { without the toolbar }
    function PageArea: TRect;
    procedure ShowPopup(Popup: TPopup; Purpose: TPopupPurpose);
    procedure ClosePopup;
    { an area of the page in the window }
    function InWindow(const Area: TRect): TRect;
    { somebody has chosen something in it, or has closed it }
    procedure FinishPopup;
    procedure ShowMonth;
    { opens the line for looking for something in the page }
    procedure OpenFind;
    { goes to the next place where it is, or to another one }
    procedure Find(Way: TFindWay);
    { a key while that line is open }
    procedure TakeFindKey(const Event: TWindowEvent);
    procedure DoMenu(const Command: UnicodeString);
    { shows a folder to choose a file from. If the field takes several, the list stays until all are chosen }
    procedure ShowFolder;
    { something in it was chosen }
    procedure TakeFile(const Name: UnicodeString);
    procedure GiveFiles;
    { alert and the like: shows what the page of this tab asks, if it does }
    procedure ShowQuestion;
    { keeps the line at the lower edge as it should be }
    procedure UpdateNote;
    { says that for some seconds }
    procedure Announce(const Text: UnicodeString);
    function Page: TWebContents;
    function IndexOf(Tab: TWebContents): LongInt;
    procedure Insert_(Tab: TWebContents; Index: LongInt);
    procedure Layout;
    procedure ReadWindow;
    procedure WhileHeld;
    procedure TakeAccent(var Event: TWindowEvent);
    procedure TakeEvents;
    procedure TakeMouse(const Event: TWindowEvent);
    { a key that means something for the browser itself. False: it is for the page }
    function TakeShortcut(const Event: TWindowEvent): Boolean;
    procedure Obey(Command: TToolbarCommand; Number: LongInt; const Text: UnicodeString);
    { those that have closed }
    procedure RemoveTabs;
    procedure ShowState;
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
    { what the tabs say }
    procedure TabChanged(Tab: TWebContents);
    procedure TabArrived(Tab: TWebContents);
    procedure TabPainted(Tab: TWebContents; const Picture: TSkPixmap);
    procedure TabChoice(Tab: TWebContents; const Question: TPageQuestion);
    procedure TabAsks(Tab: TWebContents);
    procedure TabFound(Tab: TWebContents; Index, Count: LongInt);
    procedure TabClosed(Tab: TWebContents);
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
  Math, SysUtils, base.base64, base.strings.string_view, blaise.platform, url.gurl, net.net_errors, net.stream_socket,
  network.url_loader, ui.keycode_converter, blink.autofocus, blink.clipboard_commands, blink.core_initializer,
  blink.dom, blink.focus_controller, blink.form_controls, blink.fragment_painter, blink.image_encoder,
  blink.local_frame, blink.scrollbar, blink.string_functions, blink.unified_heap, v8.heap,
  components.autocomplete_input, chrome.download_manager, chrome.downloads, chrome.profile,
    content.child_process_security_policy;

const
  { microseconds that a caret is seen, and is not seen }
  kBlink = 500000;
  { microseconds without anything to do in which the memory may be cleaned up }
  kEnoughToCollect = 2000;
  { bytes: a page gets no file that is larger }
  kLargestFile = 512 * 1024 * 1024;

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

{ Waits for the network, the pages and the window at once. The first to have something ends it. }
procedure WaitForAll(Micros: Int64);
var
  Task: TBrowserTask;
  Browser: TBrowser;
  Poll: TPlatformPoll;
  I: SizeInt;

  procedure AtMost(Left: Int64);
  begin
    if (Left >= 0) and ((Micros < 0) or (Left < Micros)) then Micros := Left;
  end;

begin
  Browser := Current.Obj;
  { Something may have come while the window was asked for something else. The network does not know of that. }
  Browser.ReadWindow;
  if Browser.FEvents <> nil then Micros := 0;
  SaveProfile;
  if not Browser.FHasTask then AtMost(Browser.TimeToStep);
  { what pages want to have remembered is written even if nothing else happens }
  AtMost(TimeToSaveProfile);
  AtMost(TimeToStepPages);
  for I := 0 to High(Browser.FTabs) do AtMost(Browser.FTabs[I].Contents.TimeToStep);
  if HasMoreOfDownloads then Micros := 0;
  { A good moment to clean up the memory, if no task waits for what this brings. After it the time is another one, so
    all is asked again. }
  if ((Micros < 0) or (Micros >= kEnoughToCollect)) and (TasksRunning = 0) and CollectBothWhenIdle then Micros := 0;
  Poll := Default(TPlatformPoll);
  Poll.Socket := Browser.FWindow.Socket;
  Poll.WantRead := True;
  NetworkContext.Session.Others := [Poll] + PollsOfPageProcesses;
  WaitForPages(Micros);
  StepDownloads;
  StepPageProcesses;
  for I := High(Browser.FTabs) downto 0 do Browser.FTabs[I].Contents.Step;
  Browser.ReadWindow;
  if Browser.FHasTask or (Browser.FEvents = nil) and (Browser.TimeToStep <> 0) then Exit;
  Task := TBrowserTask.Create;
  Task.Browser := Browser;
  Browser.FHasTask := True;
  PostTask(Task);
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

{ The page that asks is named, so that nobody takes its words for those of the browser. }
function NameOfPage(Tab: TWebContents): UnicodeString;
var
  Url: TGURL;
begin
  Url := TGURL.Create(SV(UTF8Encode(Tab.State.Address)));
  Result := UTF8Decode(Url.Host);
  if Url.HasPort then Result := Result + ':' + UTF8Decode(Url.Port);
  if Result = '' then Result := 'This page';
  if Tab.Current.Asking.IsPart then Result := 'A part of this page (' + Result + ')';
end;

{ A page has opened another one }
procedure TakePlace(Place: TPagePlace; IsInBackground: Boolean);
var
  Tab: TWebContents;
begin
  Tab := TWebContents.Create(Current.Obj.ViewWith(1), Place);
  { beside the one that has opened it }
  Current.Obj.Insert_(Tab, Current.Obj.FSelected + 1);
  if not IsInBackground then Current.Obj.SelectTab(Current.Obj.FSelected + 1);
end;

procedure TellNews(const Text: UnicodeString);
begin
  Current.Obj.Announce(Text);
end;

{ Pages are shown larger or smaller by their host, as in Chromium. }
function HostOf(Tab: TWebContents): RawByteString;
begin
  Result := TGURL.Create(SV(UTF8Encode(Tab.Address))).Host;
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
  ShowsScrollbars := True;
  ReadClipboard := TextOfClipboard;
  WriteClipboard := SetTextOfClipboard;
  OnReadText := TextOfClipboard;
  OnWriteText := SetTextOfClipboard;
  OnNewPlace := TakePlace;
  OnPageNews := TellNews;
  OnTabChanged := TabChanged;
  OnTabArrived := TabArrived;
  OnTabPainted := TabPainted;
  OnTabChoice := TabChoice;
  OnTabAsks := TabAsks;
  OnTabFound := TabFound;
  OnTabClosed := TabClosed;
  OnDownloadNews := TellNews;
  TakeDownloads;
  FToolbar := TToolbar.Create;
  FToolbar.OnCommand := Obey;
end;

procedure TBrowser.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FToolbar);
  Visitor.Trace(FPopup);
  Visitor.Trace(FNote);
  Visitor.Trace(FNotice);
end;

function TBrowser.Page: TWebContents;
begin
  Result := FTabs[FSelected].Contents;
end;

function TBrowser.IndexOf(Tab: TWebContents): LongInt;
begin
  Result := High(FTabs);
  while (Result >= 0) and (FTabs[Result].Contents <> Tab) do Dec(Result);
end;

procedure TBrowser.Insert_(Tab: TWebContents; Index: LongInt);
var
  New_: TTab;
begin
  New_ := Default(TTab);
  New_.Contents := Tab;
  Insert(New_, FTabs, EnsureRange(Index, 0, Length(FTabs)));
  FHasNews := True;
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
var
  Source: PByte;
begin
  Source := FPixels.Pixmap.Pixels;
  if ((FPopup <> nil) or (FNote <> nil)) and (Area.Y >= kToolbarHeight) then Source := FOver.Pixmap.Pixels;
  FWindow.Show(Source, FWindow.Width * 4, OnScreen(Area));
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
      if Page.View.Zoom >= kZooms[J] then I := J;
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
  for J := 0 to High(FTabs) do FindZoom(FTabs[J].Contents);
  Announce(UnicodeString(IntToStr(Round(kZooms[I] * 100))) + ' %');
end;

procedure TBrowser.FindZoom(Tab: TWebContents);
var
  I: LongInt;
  Host: RawByteString;
  Zoom: Double;
begin
  Zoom := 1;
  if FZooms <> nil then
  begin
    Host := HostOf(Tab);
    for I := 0 to High(FZooms) do
      if FZooms[I].Host = Host then Zoom := FZooms[I].Zoom;
  end;
  Tab.SetView(ViewWith(Zoom));
end;

function TBrowser.ViewWith(Zoom: Double): TPageView;
var
  Area: TRect;
begin
  Area := OnScreen(PageArea);
  Result.Width := Max(1, PageArea.Width);
  Result.Height := Max(1, PageArea.Height);
  Result.ScreenWidth := Max(1, Area.Width);
  Result.ScreenHeight := Max(1, Area.Height);
  Result.Scale := FScale;
  Result.Zoom := Zoom;
end;

procedure TBrowser.ShowPopup(Popup: TPopup; Purpose: TPopupPurpose);
begin
  ClosePopup;
  FPopup := Popup;
  FPurpose := Purpose;
  FAsker := Page.Current;
end;

procedure TBrowser.ClosePopup;
begin
  if FPopup = nil then Exit;
  if FPressed = kOnPopup then FPressed := kNoPart;
  FPopup := nil;
  FPurpose := kForNothing;
  FAsker := nil;
  FIsPageNew := True;
end;

function TBrowser.InWindow(const Area: TRect): TRect;
begin
  Result := TRect.Create(EnsureRange(Area.X, 0, FWidth), EnsureRange(Area.Y, 0, FHeight - kToolbarHeight) +
    kToolbarHeight, EnsureRange(Area.Width, 1, FWidth), EnsureRange(Area.Height, 1, FHeight));
end;

procedure TBrowser.ShowMonth;
var
  Chosen: LongInt;
begin
  Chosen := 0;
  if (FQuestion.Year = FYear) and (FQuestion.Month = FMonth) then Chosen := FQuestion.Day;
  ShowPopup(TPopup.CreateMonth(FYear, FMonth, Chosen), kForDay);
  FPopup.PlaceBeside(InWindow(FQuestion.Area), PageArea, False);
end;

{ --- what the tabs say --- }

procedure TBrowser.TabChanged(Tab: TWebContents);
begin
  FHasNews := True;
end;

{ Another page: what lay on the old one goes. }
procedure TBrowser.TabArrived(Tab: TWebContents);
begin
  FHasNews := True;
  if (FTabs <> nil) and (Tab = Page) and (FPurpose <> kForFind) and (FPurpose <> kForForget) then ClosePopup;
end;

procedure TBrowser.TabPainted(Tab: TWebContents; const Picture: TSkPixmap);
var
  Place: TRect;
  Row, Bytes: PtrInt;
begin
  if (FTabs = nil) or (Tab <> Page) then Exit;
  { The window may be larger or smaller by now. The next picture will be right. }
  Place := OnScreen(PageArea);
  Bytes := Min(Place.Width, Picture.Width) * 4;
  for Row := 0 to Min(Place.Height, Picture.Height) - 1 do
    Move((Picture.Pixels + Row * PtrInt(Picture.RowBytes))^,
      (FPixels.Pixmap.Pixels + (Place.Y + Row) * PtrInt(FPixels.Pixmap.RowBytes) + Place.X * 4)^, Bytes);
  FNotice := nil;
  FIsPageNew := True;
end;

{ A list, a menu, a month or something else to choose from, beside a place in the page. }
procedure TBrowser.TabChoice(Tab: TWebContents; const Question: TPageQuestion);
var
  About: TMenuTarget;
  Anchor: TRect;
begin
  if (FTabs = nil) or (Tab <> Page) or (FPopup <> nil) and FPopup.IsModal then Exit;
  Anchor := InWindow(Question.Area);
  case Question.Question of
    kFromList:
      begin
        ShowPopup(TPopup.CreateList(Question.Items), kForList);
        FPopup.PlaceBeside(Anchor, PageArea, True);
      end;
    kFromMenu:
      begin
        About := Question.Menu;
        { of the whole tab, and not only of what the process knows }
        About.CanGoBack := Tab.CanGoBack;
        About.CanGoForward := Tab.CanGoForward;
        ShowPopup(TPopup.CreateList(ItemsOfMenu(About)), kForMenu);
        FPopup.PlaceBeside(Anchor, PageArea, False);
      end;
    kFromColors:
      begin
        ShowPopup(TPopup.CreateList(ItemsOfColors(Question.Color), '', True), kForColor);
        FPopup.PlaceBeside(Anchor, PageArea, False);
      end;
    kFromMonth:
      begin
        FQuestion := Question;
        FYear := Question.Year;
        FMonth := Question.Month;
        ShowMonth;
      end;
    kFromFiles:
      begin
        FChosen := nil;
        FFolder := PlatformHome;
        if FFolder = '' then FFolder := '/';
        FQuestion := Question;
        ShowFolder;
      end;
  end;
  FQuestion := Question;
end;

procedure TBrowser.TabAsks(Tab: TWebContents);
begin
  if (FTabs = nil) or (Tab <> Page) then Exit;
  if FPopup <> nil then ClosePopup;
  ShowQuestion;
end;

procedure TBrowser.TabFound(Tab: TWebContents; Index, Count: LongInt);
begin
  if (FTabs <> nil) and (Tab = Page) and (FPurpose = kForFind) then FPopup.ShowCount(Index, Count);
end;

{ It is freed later, as this comes from within it. }
procedure TBrowser.TabClosed(Tab: TWebContents);
var
  Index: LongInt;
begin
  Index := IndexOf(Tab);
  if Index < 0 then Exit;
  FTabs[Index].IsClosing := True;
  FHasNews := True;
end;

{ The page stands still until this is answered. The toolbar can be used, also to go to another tab. Then the question is
  shown again when somebody comes back. }
procedure TBrowser.ShowQuestion;
var
  Popup: TPopup;
  Title: UnicodeString;
begin
  if not Page.Current.Asking.IsOpen then
  begin
    if FPurpose = kForAnswer then ClosePopup;
    Exit;
  end;
  if FPopup <> nil then Exit;
  Title := NameOfPage(Page) + ' says';
  with Page.Current.Asking do
    case Kind of
      kAskAlert: Popup := TPopup.CreateQuestion(kTelling, Title, Text, '', 'OK', '');
      kAskConfirm: Popup := TPopup.CreateQuestion(kAsking, Title, Text, '', 'OK', 'Cancel');
      kAskPrompt: Popup := TPopup.CreateQuestion(kWriting, Title, Text, Fallback, 'OK', 'Cancel');
    else
      Popup := TPopup.CreateQuestion(kAsking, 'Leave this page?', 'Changes that you made may not be saved.', '',
        'Leave', 'Stay');
    end;
  ShowPopup(Popup, kForAnswer);
  Popup.PlaceAtTop(PageArea);
  { a button that is held is for the page before the question }
  if FPressed = kOnPage then
  begin
    FPressed := kNoPart;
    Page.Current.ReleaseMouse;
  end;
  if not FIsInToolbar then Popup.Enter;
end;

procedure TBrowser.OpenFind;
begin
  if (FPopup = nil) or (FPurpose <> kForFind) then
  begin
    ShowPopup(TPopup.CreateFind(FWanted), kForFind);
    FPopup.PlaceInCorner(PageArea);
  end;
  { what was there before is marked, so that it goes as soon as somebody writes }
  FPopup.Enter;
end;

procedure TBrowser.Find(Way: TFindWay);
begin
  if (FPopup <> nil) and (FPurpose = kForFind) then FWanted := FPopup.Text;
  { the answer comes to TabFound }
  Page.Current.Find(FWanted, Way);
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
    Page.Current.SendEvent(Event)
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
  Choice, Written: UnicodeString;
  Purpose: TPopupPurpose;
  Asker: TPagePlace;
begin
  Choice := FPopup.Choice;
  Written := FPopup.Written;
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
  Asker := FAsker;
  ClosePopup;
  if Purpose = kForForget then
  begin
    if Choice <> 'yes' then Exit;
    ForgetProfile;
    ForgetPageStorage;
    Exit;
  end;
  { another page is there by now }
  if Asker <> Page.Current then Exit;
  if Purpose = kForAnswer then
  begin
    { for the page, "yes" to a question about leaving is that it may stay }
    if Asker.Asking.Kind = kAskToStay then Asker.Answer(Choice <> 'yes', '') else Asker.Answer(Choice = 'yes', Written);
    Exit;
  end;
  if Choice = '' then Exit;
  case Purpose of
    kForList, kForColor: Asker.Choose(FQuestion.Number, Choice);
    kForMenu: DoMenu(Choice);
    kForFiles: TakeFile(Choice);
    kForDay:
      if (Choice = 'back') or (Choice = 'on') then
      begin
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
        Asker.Choose(FQuestion.Number, UnicodeString(Format('%.4d-%.2d-%.2d', [FYear, FMonth,
          StrToIntDef(string(Choice), 1)])));
  end;
end;

procedure TBrowser.DoMenu(const Command: UnicodeString);

  { behind this one }
  procedure OpenBeside(const Address: UnicodeString);
  var
    Url: TGURL;
    Tab: TWebContents;
  begin
    Url := TGURL.Create(SV(UTF8Encode(Address)));
    { the same rule as for a link that is clicked }
    if Url.SchemeIsFile and (Page.Current.Process.Lock.Site <> kSiteOfFiles) then Exit;
    Tab := TWebContents.Create(ViewWith(1));
    Insert_(Tab, FSelected + 1);
    { a page has written this address, and may have had something in mind with it }
    Tab.Navigate(Url, False);
  end;

begin
  if Command = 'back' then Page.Traverse(-1)
  else if Command = 'forward' then Page.Traverse(1)
  else if Command = 'reload' then Page.Reload
  else if Command = 'link' then OpenBeside(FQuestion.Menu.Link)
  else if Command = 'copylink' then FWindow.SetClipboardText(FQuestion.Menu.Link)
  else if Command = 'image' then OpenBeside(FQuestion.Menu.Image)
  else if Command = 'copyimage' then FWindow.SetClipboardText(FQuestion.Menu.Image)
  else if Command = 'forget' then
  begin
    { it cannot be undone, so it asks first }
    ShowPopup(TPopup.CreateQuestion(kAsking, 'Delete cookies and stored data',
      'You will be signed out of all pages, and they forget your settings.', '', 'Delete', 'Cancel'), kForForget);
    FPopup.PlaceAtTop(PageArea);
  end
  else Page.Current.Command(Command);
end;

procedure TBrowser.ShowFolder;
var
  Popup: TPopup;
begin
  if FQuestion.IsForMany then
    Popup := TPopup.CreateList(ItemsOfFolder(FFolder, FChosen), 'Choose files in ' + UTF8Decode(FFolder))
  else
    Popup := TPopup.CreateList(ItemsOfFolder(FFolder, []), 'Choose a file in ' + UTF8Decode(FFolder));
  Popup.IsModal := True;
  ShowPopup(Popup, kForFiles);
  Popup.PlaceAtTop(PageArea);
end;

procedure TBrowser.TakeFile(const Name: UnicodeString);
var
  Path: RawByteString;
  I: SizeInt;
  WasThere: Boolean;
begin
  if Name = './' then
  begin
    GiveFiles;
    Exit;
  end;
  if Name = '../' then FFolder := FolderAround(FFolder)
  else
  begin
    Path := FileInFolder(FFolder, UTF8Encode(Name));
    if Path[Length(Path)] = '/' then FFolder := Copy(Path, 1, Length(Path) - 1)
    else
    begin
      { to choose one again takes it out }
      WasThere := False;
      for I := High(FChosen) downto 0 do
        if FChosen[I] = Path then
        begin
          Delete(FChosen, I, 1);
          WasThere := True;
        end;
      if not WasThere then Insert(Path, FChosen, Length(FChosen));
      if not FQuestion.IsForMany then
      begin
        GiveFiles;
        Exit;
      end;
    end;
  end;
  ShowFolder;
end;

{ The page gets the names and what is in the files, but not where they are. }
procedure TBrowser.GiveFiles;
var
  Names, Kinds: array of UnicodeString;
  Files: TArray<RawByteString>;
  I: SizeInt;
begin
  SetLength(Names, Length(FChosen));
  SetLength(Kinds, Length(FChosen));
  SetLength(Files, Length(FChosen));
  for I := 0 to High(FChosen) do
  begin
    Names[I] := UTF8Decode(NameOfPath(FChosen[I]));
    Kinds[I] := MimeTypeOfFile(FChosen[I]);
    if not PlatformFile(FChosen[I], kLargestFile, Files[I]) then
    begin
      Announce('The file ' + Names[I] + ' cannot be read.');
      Exit;
    end;
  end;
  Page.Current.GiveFiles(FQuestion.Number, Names, Kinds, Files);
end;

procedure TBrowser.Announce(const Text: UnicodeString);
begin
  FNews := Text;
  FNoteUntil := PlatformMicros + 6000000;
end;

procedure TBrowser.UpdateNote;
var
  Text: UnicodeString;
begin
  Text := '';
  if (FNews <> '') and (PlatformMicros < FNoteUntil) then Text := FNews
  else
  begin
    FNews := '';
    if (FPopup = nil) and (FTabs <> nil) then
      if Page.IsHung then Text := 'This page does not answer. You can wait, close it, or go elsewhere.'
      else if not FIsInToolbar and (FMouseIn = kOnPage) then Text := Page.Current.Link;
  end;
  if Text = FNoteText then Exit;
  FNoteText := Text;
  FIsPageNew := True;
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
  begin
    FPixels.Allocate(FWindow.Width, FWindow.Height);
    { white until the page has drawn itself }
    FillChar(FPixels.Pixmap.Pixels^, PtrUInt(FPixels.Pixmap.RowBytes) * FWindow.Height, 255);
    FNotice := nil;
  end;
  FToolbar.Widget.ScreenScale := FScale;
  FToolbar.Widget.Resize(FWidth, kToolbarHeight);
  if FTabs <> nil then FindZoom(Page);
  FIsPageNew := True;
  FToolbar.Widget.Invalidate;
end;

procedure TBrowser.AddTab(const Address: RawByteString);
begin
  Insert_(TWebContents.Create(ViewWith(1)), Length(FTabs));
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
  Place: TRect;
begin
  if (Index < 0) or (Index > High(FTabs)) then Exit;
  if FPopup <> nil then ClosePopup;
  if FPressed = kOnPage then FPressed := kNoPart;
  { first the page that was seen hears that it is not any more, and then the new one }
  for I := 0 to High(FTabs) do
    if I <> Index then
    begin
      FTabs[I].Contents.SetFocus(False);
      FTabs[I].Contents.SetShown(False);
    end;
  if Index <> FSelected then FToolbar.ResetAddress;
  FSelected := Index;
  Inc(FSelections);
  Page.Shown := FSelections;
  FNotice := nil;
  { the old page must not be seen under the name of the new one }
  if FPixels.Pixmap.Pixels <> nil then
  begin
    Place := OnScreen(PageArea);
    for I := Place.Y to Place.Bottom - 1 do
      FillChar((FPixels.Pixmap.Pixels + PtrInt(I) * PtrInt(FPixels.Pixmap.RowBytes) + Place.X * 4)^, Place.Width * 4,
        255);
  end;
  ToPage;
  FHasNews := True;
  Layout;
  Page.SetShown(True);
end;

{ For computers with little memory, such as a Raspberry Pi with 1 GB, and for days with very many tabs. In three steps,
  after how much is in use once all unused objects are gone:
  from a quarter of the memory on, pages that nobody sees lose their boxes and pictures, which are made anew when
  somebody looks at them; from two fifths on, pages that were kept for going back go, and then the tabs that were not
  looked at for longest, one after the other, which are loaded again when they are selected; and from three fifths on
  the page that is shown gives way to one that says why. That is bad, but if the system has none left, the program ends
  with all that is in it. Chromium does all of this too, see its "discards" and "Aw, Snap!". }
procedure TBrowser.WatchMemory;

  { Of the browser and all pages, without the space between things, which grows as well. So the limits above are lower
    than one could think. }
  function Share: Double;
  var
    Process: TPageProcess;
    All: Int64;
  begin
    All := Int64(GetFPCHeapStatus.CurrHeapUsed) + Int64(HeapMapped);
    for Process in PageProcesses do Inc(All, Process.Memory);
    Result := All / MemoryOfMachine;
  end;

const
  kHideAt = 0.25;
  kDiscardAt = 0.4;
  kGiveUpAt = 0.6;
  { microseconds: a page needs a moment to give something back, and to say so }
  kPause = 2 * 1000 * 1000;
var
  Process: TPageProcess;
  Oldest, I: LongInt;
  Now_: Double;
begin
  if (MemoryOfMachine <= 0) or (PlatformMicros < FLooksAgainAt) then Exit;
  FLooksAgainAt := PlatformMicros + kPause;
  Now_ := Share;
  if Now_ < kHideAt then
  begin
    FForgets := 0;
    Exit;
  end;
  { each step only once, until there is enough again }
  if FForgets < 1 then
  begin
    FForgets := 1;
    for Process in PageProcesses do Process.Forget(1);
    Exit;
  end;
  if Now_ < kDiscardAt then Exit;
  if FForgets < 2 then
  begin
    FForgets := 2;
    for Process in PageProcesses do Process.Forget(2);
    Exit;
  end;
  { the one that was not looked at for longest and can be loaded again }
  repeat
    Oldest := -1;
    for I := 0 to High(FTabs) do
      if (I <> FSelected) and not FTabs[I].Contents.IsDiscarded and not FTabs[I].HasRefused and
        ((Oldest < 0) or (FTabs[I].Contents.Shown < FTabs[Oldest].Contents.Shown)) then Oldest := I;
    if Oldest < 0 then Break;
    if FTabs[Oldest].Contents.Discard then
    begin
      FHasNews := True;
      Exit;
    end;
    { it has something that would be lost. It is asked again the next time }
    FTabs[Oldest].HasRefused := True;
  until False;
  for I := 0 to High(FTabs) do FTabs[I].HasRefused := False;
  if (Now_ >= kGiveUpAt) and not Page.State.IsOfError then Page.Current.GiveUp(ERR_OUT_OF_MEMORY);
end;

procedure TBrowser.CloseTab(Index: LongInt);
begin
  if (Index < 0) or (Index > High(FTabs)) or FTabs[Index].IsClosing then Exit;
  { the page may ask to stay, and has to be seen for that }
  if FTabs[Index].Contents.State.MayAskToStay and (Index <> FSelected) then SelectTab(Index);
  FTabs[Index].Contents.Close;
end;

procedure TBrowser.Open(const Address: RawByteString);
begin
  if Address = '' then Exit;
  Page.Navigate(TGURL.Create(SV(Address)));
end;

{ Gives the keyboard to the page. }
procedure TBrowser.ToPage;
begin
  FIsInToolbar := False;
  { nothing here has the keyboard then. The page is told in Step }
  SetFocusedElement(FToolbar.Widget.Frame.Window.Document, nil);
  SetFocusedWindow(nil);
end;

{ What somebody has done with the toolbar. }
procedure TBrowser.Obey(Command: TToolbarCommand; Number: LongInt; const Text: UnicodeString);
begin
  case Command of
    kGoBack: Page.Traverse(-1);
    kGoForward: Page.Traverse(1);
    kGoReload: Page.Reload;
    kGoStop: Page.Stop;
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
  else if HasMain and (Key = 'r') or (Key = 'f5') then Page.Reload
  else if IsAlt and (Key = 'arrowleft') then Page.Traverse(-1)
  else if IsAlt and (Key = 'arrowright') then Page.Traverse(1)
  {$ifdef DARWIN}
  else if HasMain and (Key = '[') then Page.Traverse(-1)
  else if HasMain and (Key = ']') then Page.Traverse(1)
  {$endif}
  else if HasMain and (Length(Key) = 1) and (Key[1] >= '1') and (Key[1] <= '8') then
    SelectTab(Ord(Key[1]) - Ord('1'))
  else if HasMain and (Key = '9') then SelectTab(High(FTabs))
  else if (Key = 'escape') and not FIsInToolbar and Page.IsLoading then Obey(kGoStop, -1, '')
  else Result := False;
end;

{ Goes to the part of the window that it is over. }
procedure TBrowser.TakeMouse(const Event: TWindowEvent);
var
  WasFor: TPopupPurpose;
  Part: TWindowPart;
  Leave: TWindowEvent;

  procedure Give(To_: TWindowPart; const What: TWindowEvent);
  var
    Moved: TWindowEvent;
  begin
    case To_ of
      kOnToolbar: FToolbar.Widget.Handle(What, 0, 0);
      kOnPopup: if FPopup <> nil then FPopup.Handle(What);
      kOnPage:
        begin
          { for the page, its own corner is the first place }
          Moved := What;
          Moved.Y := What.Y - kToolbarHeight;
          Page.Current.SendEvent(Moved);
        end;
    end;
  end;

  function IsWithin(const Area: TRect): Boolean;
  begin
    Result := (Event.X >= Area.X) and (Event.X < Area.Right) and (Event.Y >= Area.Y) and (Event.Y < Area.Bottom);
  end;

begin
  Part := FPressed;
  if Part = kNoPart then
  begin
    if Event.Y < kToolbarHeight then Part := kOnToolbar else Part := kOnPage;
    if FPopup <> nil then
    begin
      WasFor := FPurpose;
      if IsWithin(FPopup.Area) then Part := kOnPopup
      { a press beside a list closes it and does nothing else }
      else if (Event.Kind = kMouseDown) and not FPopup.IsModal and (WasFor <> kForFind) then
      begin
        ClosePopup;
        Exit;
      end
      { While somebody looks for something the page can be used as always. All else keeps the page from the mouse. The
        toolbar stays free for whoever wants to go away from a page that asks again and again. }
      else if (Part = kOnPage) and (WasFor <> kForFind) then Part := kNoPart;
    end;
  end;
  if Part <> FMouseIn then
  begin
    Leave := Default(TWindowEvent);
    Leave.Kind := kMouseLeave;
    if FMouseIn <> kOnPopup then Give(FMouseIn, Leave);
    FMouseIn := Part;
  end;
  if Part = kNoPart then
  begin
    FCursor := Default(TWindowCursor);
    Exit;
  end;
  { the wheel with Control makes the page larger or smaller }
  if (Event.Kind = kMouseWheel) and (Part = kOnPage) and (Event.Modifiers = [kWithControl]) then
  begin
    if Event.DeltaY < 0 then ChangeZoom(1) else if Event.DeltaY > 0 then ChangeZoom(-1);
    Exit;
  end;
  { buttons for going back and forward that some mice have }
  if (Event.Kind = kMouseDown) and (Event.Button in [3, 4]) then
  begin
    if Event.Button = 3 then Page.Traverse(-1) else Page.Traverse(1);
    Exit;
  end;
  if Event.Kind = kMouseDown then
  begin
    FPressed := Part;
    if Part = kOnToolbar then FIsInToolbar := True
    else if (Part = kOnPage) and FIsInToolbar then ToPage;
  end;
  if Event.Kind = kMouseUp then FPressed := kNoPart;
  Give(Part, Event);
  { a press on the toolbar beside the line leaves the keyboard with the page }
  if FTabs = nil then Exit;
  if FIsInToolbar and (FToolbar.Widget.Frame.Window.Document.FocusedElement = nil) then ToPage;
  if Event.Kind = kMouseLeave then FMouseIn := kNoPart;
  if Part = kOnToolbar then FCursor := FToolbar.Widget.Cursor
  else if (Part = kOnPopup) and (FPopup <> nil) then FCursor := FPopup.Widget.Cursor;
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
        begin
          FWindow.Show(FPixels.Pixmap.Pixels, FWindow.Width * 4, Events[I].Area);
          if (FPopup <> nil) or (FNote <> nil) then FIsPageNew := True;
        end;
      kWindowFocus, kWindowBlur: ;
      kKeyDown, kKeyUp:
      begin
        ShowCaret;
        TakeAccent(Events[I]);
        if (FPopup <> nil) and (FPurpose = kForFind) then TakeFindKey(Events[I])
        else if (FPopup <> nil) and not (FIsInToolbar and FPopup.IsModal) then FPopup.Handle(Events[I])
        else if not TakeShortcut(Events[I]) then
          if FIsInToolbar then FToolbar.Widget.Handle(Events[I], 0, 0) else Page.Current.SendEvent(Events[I]);
      end;
    else
      if Events[I].Kind = kMouseDown then ShowCaret;
      FromScreen(Events[I]);
      TakeMouse(Events[I]);
    end;
    if (FPopup <> nil) and FPopup.IsDone then FinishPopup;
  end;
end;

{ Those whose pages have gone. }
procedure TBrowser.RemoveTabs;
var
  I: LongInt;
  Contents: TWebContents;
begin
  for I := High(FTabs) downto 0 do
  begin
    if not FTabs[I].IsClosing then Continue;
    if (I = FSelected) and (FPopup <> nil) then ClosePopup;
    Contents := FTabs[I].Contents;
    Delete(FTabs, I, 1);
    Contents.Free;
    if FTabs = nil then
    begin
      FIsClosed := True;
      Exit;
    end;
    if FSelected > I then Dec(FSelected)
    else if FSelected = I then
    begin
      FSelected := Min(I, High(FTabs));
      FToolbar.ResetAddress;
      SelectTab(FSelected);
    end;
  end;
end;

{ The small picture of a page as an address. The page has only sent its pixels, so that nobody can bring anything to the
  toolbar that would have to be read there. }
function AddressOfIcon(const Icon: RawByteString): UnicodeString;
var
  Pixels: TSkPixmap;
begin
  if Length(Icon) <> kIconSize * kIconSize * 4 then Exit('');
  Pixels := Default(TSkPixmap);
  Pixels.Pixels := PByte(PAnsiChar(Icon));
  Pixels.Width := kIconSize;
  Pixels.Height := kIconSize;
  Pixels.RowBytes := kIconSize * 4;
  Pixels.Format := kSkN32;
  Result := UnicodeString('data:image/png;base64,' + Base64Encode(SV(EncodeImage(Pixels, kPngEncoding, 1))));
end;

{ Tells the toolbar and the window how all is now. }
procedure TBrowser.ShowState;
var
  Look: TToolbarLook;
  I: SizeInt;
  Title: UnicodeString;
  Contents: TWebContents;
begin
  FHasNews := False;
  Look := Default(TToolbarLook);
  SetLength(Look.Tabs, Length(FTabs));
  for I := 0 to High(FTabs) do
  begin
    Contents := FTabs[I].Contents;
    FindZoom(Contents);
    if FTabs[I].Icon <> Contents.State.Icon then
    begin
      FTabs[I].Icon := Contents.State.Icon;
      FTabs[I].IconUrl := AddressOfIcon(FTabs[I].Icon);
    end;
    Title := Contents.State.Title;
    if Title = '' then Title := TitleForAddress(UTF8Encode(Contents.Address));
    if Title = '' then Title := 'New tab';
    Look.Tabs[I].Title := Title;
    Look.Tabs[I].Icon := FTabs[I].IconUrl;
    Look.Tabs[I].IsLoading := Contents.IsLoading;
  end;
  Look.Selected := FSelected;
  Look.Address := Page.Address;
  Look.CanGoBack := Page.CanGoBack;
  Look.CanGoForward := Page.CanGoForward;
  FToolbar.Show(Look);
  Title := Look.Tabs[FSelected].Title;
  if Title <> FTitle then
  begin
    FTitle := Title;
    FWindow.SetTitle(Title + ' - BLAISE');
  end;
  if Page.IsCrashed and (FNotice = nil) then
  begin
    FNotice := TPopup.CreateNotice('This page has ended', 'Something went wrong in it, so it was stopped. The other ' +
      'pages are not concerned. To load it again, press the round arrow above.');
    FIsPageNew := True;
  end;
end;

function TBrowser.TimeToPaint: Int64;
begin
  if (FTabs = nil) or not FIsPageNew and not FToolbar.Widget.NeedsPaint and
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
  { the caret of a page is drawn by its process }
  if FIsInToolbar then Result := FToolbar.Widget else Exit(nil);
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
  if FHasNews then Exit(0);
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
  Start: Int64;
  Place: TRect;
  Row: PtrInt;

  procedure PaintPart(Widget: TWebFrameWidget; const Area: TRect; const Target: TSkBitmap);
  var
    Place: TRect;
  begin
    Place := OnScreen(Area);
    if (Place.Width <= 0) or (Place.Height <= 0) then Exit;
    { a list or a line of text may be new, and does not know yet what the screen is like }
    Widget.ScreenScale := FScale;
    Widget.Paint(Target.Pixmap.Subset(TSkIRect.MakeXYWH(Place.X, Place.Y, Place.Width, Place.Height)));
  end;

begin
  Start := PlatformMicros;
  if FToolbar.Widget.NeedsPaint then
  begin
    PaintPart(FToolbar.Widget, TRect.Create(0, 0, FWidth, kToolbarHeight), FPixels);
    ShowOnScreen(TRect.Create(0, 0, FWidth, kToolbarHeight));
  end;
  { in place of a page that is not there any more }
  if (FNotice <> nil) and FIsPageNew then
  begin
    FNotice.PlaceOver(PageArea);
    FNotice.Widget.Invalidate;
    PaintPart(FNotice.Widget, PageArea, FPixels);
  end;
  if (FPopup <> nil) or (FNote <> nil) then
  begin
    { What lies on the page is drawn onto a copy of it, and all goes to the window at once, so that nothing flickers. }
    if (FOver.Pixmap.Width <> FWindow.Width) or (FOver.Pixmap.Height <> FWindow.Height) then
    begin
      FOver.Allocate(FWindow.Width, FWindow.Height);
      FIsPageNew := True;
    end;
    if FIsPageNew then
    begin
      Place := OnScreen(PageArea);
      Row := Place.Y * PtrInt(FPixels.Pixmap.RowBytes);
      Move((FPixels.Pixmap.Pixels + Row)^, (FOver.Pixmap.Pixels + Row)^,
        PtrInt(Place.Height) * PtrInt(FPixels.Pixmap.RowBytes));
      if FNote <> nil then FNote.Widget.Invalidate;
      if FPopup <> nil then FPopup.Widget.Invalidate;
    end;
    if (FNote <> nil) and FNote.Widget.NeedsPaint then
    begin
      PaintPart(FNote.Widget, FNote.Area, FOver);
      if not FIsPageNew then ShowOnScreen(FNote.Area);
    end;
    if (FPopup <> nil) and FPopup.Widget.NeedsPaint then
    begin
      PaintPart(FPopup.Widget, FPopup.Area, FOver);
      if not FIsPageNew then ShowOnScreen(FPopup.Area);
    end;
  end;
  if FIsPageNew then ShowOnScreen(PageArea);
  FIsPageNew := False;
  FTook := PlatformMicros - Start;
  FNextPaint := Start + kFrame;
end;

procedure TBrowser.Step;
begin
  TakeEvents;
  if FIsClosed then Exit;
  RemoveTabs;
  if FIsClosed then Exit;
  ShowQuestion;
  { a list goes with the page that has asked for it }
  if (FPopup <> nil) and not (FPurpose in [kForFind, kForForget]) and (FAsker <> Page.Current) then ClosePopup;
  Page.SetFocus(not FIsInToolbar and ((FPopup = nil) or not FPopup.HasField));
  if FMouseIn = kOnPage then FCursor := Page.Current.Cursor;
  Blink;
  UpdateNote;
  if FHasNews then ShowState;
  if TimeToPaint = 0 then Paint;
  FWindow.SetCursor(FCursor);
end;

procedure TBrowser.Run;
begin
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
  while FTabs <> nil do
  begin
    FTabs[High(FTabs)].Contents.Free;
    SetLength(FTabs, High(FTabs));
  end;
  StopDownloads;
  { what pages have stored in their last moment is there after this }
  StopPageProcesses;
  SaveProfile(True);
end;

end.
