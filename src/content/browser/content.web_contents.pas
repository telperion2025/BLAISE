{ content.web_contents - what a tab of the browser shows: one page after the other, each in the process of its site. In
  place of Chromium 150's content/browser/web_contents/web_contents_impl.*, renderer_host/navigation_controller_impl.*
  and renderer_host/render_frame_host_manager.*. Copyright 2012-2025 The Chromium Authors. Pascal version copyright (c)
  2026 telperion2025. BSD licence, see LICENSE.

  The history of a tab is cut into pieces. Each is a TPagePlace, and as long as somebody stays on the same site there is
  only one. The process knows the entries within its piece, and goes back and forward there without asking. From one
  piece to the next only the browser leads. The pages of all pieces but the present one rest in their processes, or the
  processes are gone already and only the list of the entries is left.

  A page that is on its way to a tab from another process is not seen until it is there. So long the old one stays, and
  can be used. }
unit content.web_contents;

{$mode delphi}{$H+}

interface

uses
  skia.pixmap, blink.fetcher, blink.local_frame, blink.text_finder, blink.v8_binding, content.page_host,
  content.page_messages, url.gurl;

type
  { how the page that is on its way changes the history }
  TArrival = (kArrivesBehind, kArrivesInstead, kArrivesAgain);

  { what waits until the present page agrees to go }
  TWish = (kWishNothing, kWishAddress, kWishHistory, kWishReload, kWishClose);

  TWebContents = class(TPageClient)
  private
    FPlaces: array of TPagePlace;
    FCurrent: LongInt;
    { on its way. With kArrivesAgain it is a piece of the history already }
    FComing: TPagePlace;
    FArrival: TArrival;
    { Places that no history leads to, but scripts still know them as the window that they have opened }
    FGhosts: array of TPagePlace;
    FWish: TWish;
    FWishUrl: TGURL;
    FIsWishOfPerson: Boolean;
    FWishDelta: LongInt;
    FWishSince: Int64;
    FView: TPageView;
    FIsShown, FHasFocus: Boolean;
    { an address that somebody has asked for, until its page is there }
    FAsked: UnicodeString;
    { something was ordered, and the page has not said anything since }
    FIsWaiting: Boolean;
    { sessionStorage: by origin }
    FSession: array of record
      Key: UnicodeString;
      Keys, Values: TNameArray;
    end;
    { its process has ended without being told to }
    FIsCrashed: Boolean;
    { of a page that was thrown away because memory was short }
    FIsDiscarded: Boolean;
    function IndexOf(Place: TPagePlace): LongInt;
    function ProcessFor(const Site: RawByteString): TPageProcess;
    procedure DropComing;
    procedure DropPlace(Index: LongInt);
    procedure DropFrom(Index: LongInt);
    procedure Arrive;
    { True if the page is asked first, and the wish is done when it agrees }
    function HasToAsk(Wish: TWish): Boolean;
    procedure DoWish;
    procedure GoNow(const Url: TGURL; IsOfPerson: Boolean);
    procedure TraverseNow(Delta: LongInt);
    procedure ReloadNow;
    procedure CloseNow;
    { makes a new process show an entry of a piece whose own one is gone }
    procedure BringBack(Index, Entry: LongInt);
    { tells the page that is seen how much there is before and after it }
    procedure TellAround;
    { the same for one that is on its way. FArrival says where it will be }
    procedure TellPlace(Place: TPagePlace);
    procedure Changed;
  protected
    procedure StateChanged(Place: TPagePlace; const Before: TPageState); override;
    procedure Moved(Place: TPagePlace; const Request: TFetchRequest; const Answer: TFetched); override;
    procedure NothingCame(Place: TPagePlace); override;
    procedure Painted(Place: TPagePlace; const Picture: TSkPixmap); override;
    procedure WantsChoice(Place: TPagePlace; const Question: TPageQuestion); override;
    procedure Asks(Place: TPagePlace); override;
    procedure MayLeave(Place: TPagePlace; IsFine: Boolean); override;
    procedure GoesBeyond(Place: TPagePlace; Delta: LongInt); override;
    procedure Found(Place: TPagePlace; Index, Count: LongInt); override;
    procedure Closed(Place: TPagePlace); override;
    procedure Crashed(Place: TPagePlace); override;
    procedure GetSession(const Key: UnicodeString; out Keys, Values: TNameArray); override;
    procedure PutSession(const Key: UnicodeString; const Keys, Values: TNameArray); override;
  public
    { which selection of a tab it was that showed this one last, counted from the beginning }
    Shown: LongInt;
    { an empty tab }
    constructor Create(const View: TPageView); overload;
    { for a page that another one has opened }
    constructor Create(const View: TPageView; Place: TPagePlace); overload;
    destructor Destroy; override;
    { IsOfPerson: False if a page has written that address, and the person has only chosen it }
    procedure Navigate(const Url: TGURL; IsOfPerson: Boolean = True);
    { back or forward }
    procedure Traverse(Delta: LongInt);
    procedure Reload;
    procedure Stop;
    { the page may ask to stay. When it goes, OnClosed says so }
    procedure Close;
    procedure SetView(const View: TPageView);
    procedure SetShown(Value: Boolean);
    { has the page the keyboard? }
    procedure SetFocus(Value: Boolean);
    { Ends the page to get memory back. It is loaded again when it is shown. False if something would be lost }
    function Discard: Boolean;
    { looks whether something has taken too long }
    procedure Step;
    function TimeToStep: Int64;
    { The place of the page that is seen. Events go straight to it }
    function Current: TPagePlace;
    { of the page, as it says itself }
    function State: TPageState;
    { for the address line. What was asked for stays there until its page is there }
    function Address: UnicodeString;
    function IsLoading: Boolean;
    function CanGoBack: Boolean;
    function CanGoForward: Boolean;
    { its process does not answer }
    function IsHung: Boolean;
    property IsCrashed: Boolean read FIsCrashed;
    property IsDiscarded: Boolean read FIsDiscarded;
    property View: TPageView read FView;
    property HasFocus: Boolean read FHasFocus;
  end;

var
  { What the window wants to know of its tabs. Something that the toolbar shows is another one }
  OnTabChanged: procedure(Tab: TWebContents) of object;
  { another page is in the tab than before }
  OnTabArrived: procedure(Tab: TWebContents) of object;
  OnTabPainted: procedure(Tab: TWebContents; const Picture: TSkPixmap) of object;
  OnTabChoice: procedure(Tab: TWebContents; const Question: TPageQuestion) of object;
  { Current.Asking is new }
  OnTabAsks: procedure(Tab: TWebContents) of object;
  OnTabFound: procedure(Tab: TWebContents; Index, Count: LongInt) of object;
  { It has no page any more, and wants to be freed: but not at once, as this comes from within it }
  OnTabClosed: procedure(Tab: TWebContents) of object;

implementation

uses
  Math, SysUtils, base.strings.string_view, blaise.platform, content.child_process_security_policy, net.net_errors;

const
  { microseconds that a page has to say whether it may be left }
  kWishLasts = 5 * 1000000;

{ --- the pieces of the history --- }

constructor TWebContents.Create(const View: TPageView);
begin
  inherited Create;
  FView := View;
  { it belongs to whatever comes first }
  FPlaces := [ProcessFor('').NewPlace(Self, View, False, False)];
end;

constructor TWebContents.Create(const View: TPageView; Place: TPagePlace);
begin
  inherited Create;
  FView := View;
  FPlaces := [Place];
  Place.Client := Self;
  Place.SetView(View);
end;

destructor TWebContents.Destroy;
var
  I: SizeInt;
begin
  DropComing;
  for I := 0 to High(FPlaces) do FPlaces[I].Free;
  for I := 0 to High(FGhosts) do FGhosts[I].Free;
  inherited;
end;

{ There is always an answer. If no process can be started, its places show nothing, and are told that it has ended. }
function TWebContents.ProcessFor(const Site: RawByteString): TPageProcess;
begin
  Result := ProcessForSite(Site);
  if Result <> nil then Exit;
  Result := TPageProcess.Create;
  Result.Lock.Site := Site;
end;

function TWebContents.Current: TPagePlace;
begin
  Result := FPlaces[FCurrent];
end;

function TWebContents.State: TPageState;
begin
  Result := Current.State;
end;

function TWebContents.IndexOf(Place: TPagePlace): LongInt;
begin
  Result := High(FPlaces);
  while (Result >= 0) and (FPlaces[Result] <> Place) do Dec(Result);
end;

procedure TWebContents.Changed;
begin
  if Assigned(OnTabChanged) then OnTabChanged(Self);
end;

{ Something else is wanted now. A piece of the history goes back to its rest. }
procedure TWebContents.DropComing;
var
  Old: TPagePlace;
begin
  Old := FComing;
  FComing := nil;
  if Old = nil then Exit;
  if IndexOf(Old) >= 0 then Old.Park(-1) else Old.Free;
end;

procedure TWebContents.DropPlace(Index: LongInt);
var
  Place: TPagePlace;
begin
  Place := FPlaces[Index];
  Delete(FPlaces, Index, 1);
  if FCurrent > Index then Dec(FCurrent);
  if FComing = Place then FComing := nil;
  { A script that has opened it holds it by a number below zero. It may still want to close it, or to send it elsewhere
    }
  if (Place.Id < 0) and (Place.Process <> nil) then
  begin
    if not Place.IsParked then Place.Park(0);
    Place.State := Default(TPageState);
    Insert(Place, FGhosts, Length(FGhosts));
  end
  else
    Place.Free;
end;

procedure TWebContents.DropFrom(Index: LongInt);
var
  I: LongInt;
begin
  for I := High(FPlaces) downto Index do DropPlace(I);
end;

{ The page that was on its way is there, and takes the place of the old one. }
procedure TWebContents.Arrive;
var
  Old, Place: TPagePlace;
  Stays: LongInt;
begin
  Old := Current;
  Place := FComing;
  FComing := nil;
  FIsCrashed := False;
  FIsDiscarded := False;
  FIsWaiting := False;
  FAsked := '';
  if Old.Asking.IsOpen then Old.Answer(False, '');
  Old.SetShown(False);
  { how much of the piece that is left stays }
  Stays := 0;
  if Old.State.HasPage or (Old.Process = nil) and Old.HasHistory then
    case FArrival of
      kArrivesBehind: Stays := Old.State.HistoryIndex + 1;
      kArrivesInstead: Stays := Old.State.HistoryIndex;
      kArrivesAgain: Stays := Old.State.HistoryCount;
    end;
  if FArrival = kArrivesAgain then
  begin
    FCurrent := IndexOf(Place);
    Old.Park(-1);
  end
  else
  begin
    { what one could have gone forward to is gone }
    if FArrival = kArrivesBehind then DropFrom(FCurrent + 1);
    if Stays > 0 then
    begin
      Old.Park(Stays);
      Old.State.HistoryCount := Stays;
      if Length(Old.History) > Stays then SetLength(Old.History, Stays);
      Inc(FCurrent);
    end
    else
      DropPlace(FCurrent);
    Insert(Place, FPlaces, FCurrent);
  end;
  Place.SetView(FView);
  if FIsShown then Place.SetShown(True);
  Place.SetFocus(FHasFocus);
  TellAround;
  if Assigned(OnTabArrived) then OnTabArrived(Self);
  Changed;
end;

{ history.length is that of the whole tab. }
procedure TWebContents.TellAround;
begin
  TellPlace(Current);
end;

{ How many entries there are before and after the piece }
procedure TWebContents.TellPlace(Place: TPagePlace);
var
  I, Index, Before, After: LongInt;
begin
  Before := 0;
  After := 0;
  Index := IndexOf(Place);
  if Index >= 0 then
  begin
    for I := 0 to High(FPlaces) do
      if I < Index then Inc(Before, FPlaces[I].State.HistoryCount)
      else if I > Index then Inc(After, FPlaces[I].State.HistoryCount);
  end
  else
  begin
    { a new one. It will come behind the present entry, or instead of it }
    for I := 0 to FCurrent - 1 do Inc(Before, FPlaces[I].State.HistoryCount);
    if Current.State.HasPage then Inc(Before, Current.State.HistoryIndex + Ord(FArrival = kArrivesBehind));
    if FArrival = kArrivesInstead then
      for I := FCurrent + 1 to High(FPlaces) do Inc(After, FPlaces[I].State.HistoryCount);
  end;
  Place.SetAround(Before, After);
end;

{ --- what the person wants --- }

function TWebContents.HasToAsk(Wish: TWish): Boolean;
begin
  Result := Current.State.MayAskToStay and (Current.Process <> nil) and not Current.Process.IsHung;
  FWish := kWishNothing;
  if not Result then Exit;
  FWish := Wish;
  FWishSince := PlatformMicros;
  Current.WantToLeave;
end;

procedure TWebContents.DoWish;
var
  Wish: TWish;
begin
  Wish := FWish;
  FWish := kWishNothing;
  case Wish of
    kWishAddress: GoNow(FWishUrl, FIsWishOfPerson);
    kWishHistory: TraverseNow(FWishDelta);
    kWishReload: ReloadNow;
    kWishClose: CloseNow;
  end;
end;

procedure TWebContents.Navigate(const Url: TGURL; IsOfPerson: Boolean);
begin
  { a script in the address line would act in the name of the page that is there }
  if not Url.IsValid or Url.SchemeIs('javascript') then Exit;
  FWishUrl := Url;
  FIsWishOfPerson := IsOfPerson;
  if not HasToAsk(kWishAddress) then GoNow(Url, IsOfPerson);
end;

procedure TWebContents.GoNow(const Url: TGURL; IsOfPerson: Boolean);
var
  Process: TPageProcess;
  Site, Safe: RawByteString;
begin
  DropComing;
  FAsked := UTF8Decode(Url.Spec);
  FIsWaiting := True;
  Site := SiteForUrl(Url);
  { Most addresses with http lead to the same with https. If there is a process for that, it can ask for both }
  if Url.SchemeIs('http') then
  begin
    Safe := SiteForUrl(TGURL.Create(SV('https' + Copy(RawByteString(Url.Spec), 5, Length(Url.Spec)))));
    if ProcessForSite(Safe) <> nil then Site := Safe;
  end;
  Process := Current.Process;
  { To another page of the same site, or from an empty tab. The page itself goes there then }
  if (Process <> nil) and not Process.IsHung and not FIsCrashed and ((Process.Lock.Site = Site) or
    (Process.Lock.Site = '') and not Current.State.HasPage and (ProcessForSite(Site) = nil)) then
  begin
    Current.Navigate(Url, IsOfPerson);
    Changed;
    Exit;
  end;
  Process := ProcessForSite(Site);
  { where an address of the network really leads is only known when the answer is there }
  if (Process = nil) and Url.SchemeIsHTTPOrHTTPS then Process := ProcessFor('')
  else if Process = nil then Process := ProcessFor(Site);
  FArrival := kArrivesBehind;
  FComing := Process.NewPlace(Self, FView, False, Current.State.IsOfScript);
  TellPlace(FComing);
  FComing.Navigate(Url, IsOfPerson);
  Changed;
end;

procedure TWebContents.Traverse(Delta: LongInt);
begin
  { within a piece the page asks by itself }
  if (Delta <> 0) and (Current.Process <> nil) and not Current.Process.IsHung and
    (Current.State.HistoryIndex + Delta >= 0) and
    (Current.State.HistoryIndex + Delta < Current.State.HistoryCount) then
  begin
    TraverseNow(Delta);
    Exit;
  end;
  FWishDelta := Delta;
  if not HasToAsk(kWishHistory) then TraverseNow(Delta);
end;

procedure TWebContents.TraverseNow(Delta: LongInt);
var
  Index, Entry: LongInt;
begin
  Index := FCurrent;
  Entry := Current.State.HistoryIndex + Delta;
  while Entry < 0 do
  begin
    Dec(Index);
    if Index < 0 then Exit;
    Inc(Entry, FPlaces[Index].State.HistoryCount);
  end;
  while Entry >= FPlaces[Index].State.HistoryCount do
  begin
    Dec(Entry, FPlaces[Index].State.HistoryCount);
    Inc(Index);
    if Index > High(FPlaces) then Exit;
  end;
  DropComing;
  FAsked := '';
  FIsWaiting := True;
  if (FPlaces[Index].Process = nil) or FPlaces[Index].Process.IsHung then BringBack(Index, Entry)
  else if Index = FCurrent then Current.Traverse(Delta)
  else
  begin
    FArrival := kArrivesAgain;
    FComing := FPlaces[Index];
    TellPlace(FComing);
    FComing.ReturnTo(Entry);
  end;
  Changed;
end;

procedure TWebContents.BringBack(Index, Entry: LongInt);
var
  Old, Place: TPagePlace;
  Process: TPageProcess;
  Site: RawByteString;
  Error: LongInt;
begin
  Old := FPlaces[Index];
  if not Old.HasHistory or (Entry < 0) or (Entry > High(Old.History)) then
  begin
    { it has ended before it could tell anything. What is left is its address }
    FIsWaiting := False;
    if Old.State.Address = '' then Exit;
    if Index <> FCurrent then Exit;
    Site := SiteForUrl(TGURL.Create(SV(UTF8Encode(Old.State.Address))));
  end
  else
    Site := SiteForUrl(TGURL.Create(SV(UTF8Encode(Old.History[Entry].Url))));
  Process := ProcessFor(Site);
  Place := Process.NewPlace(Self, FView, False, Old.State.IsOfScript);
  Place.State.HistoryCount := Old.State.HistoryCount;
  Place.State.HistoryIndex := Entry;
  FPlaces[Index] := Place;
  TellPlace(Place);
  if Old.HasHistory then
  begin
    { something that was sent is not sent once more without being asked: it could buy the same thing twice }
    Error := 0;
    if Old.History[Entry].Request.Method <> 'GET' then Error := ERR_CACHE_MISS;
    Place.Restore(Old.History, Entry, Error);
  end
  else
    Place.Navigate(TGURL.Create(SV(UTF8Encode(Old.State.Address))), True);
  Old.Free;
  if Index <> FCurrent then
  begin
    FArrival := kArrivesAgain;
    FComing := Place;
    Exit;
  end;
  { there is nothing that it could be seen instead of }
  FIsCrashed := False;
  FIsDiscarded := False;
  if FIsShown then Place.SetShown(True);
  Place.SetFocus(FHasFocus);
  if Assigned(OnTabArrived) then OnTabArrived(Self);
end;

procedure TWebContents.Reload;
begin
  { a page that can answer asks by itself }
  ReloadNow;
end;

procedure TWebContents.ReloadNow;
begin
  if (Current.Process <> nil) and not Current.Process.IsHung then
  begin
    { what was asked for last did not come yet }
    if (FComing <> nil) and (FAsked <> '') then GoNow(TGURL.Create(SV(UTF8Encode(FAsked))), True)
    else
    begin
      FIsWaiting := True;
      Current.Reload;
    end;
  end
  else if not Current.HasHistory and (FAsked <> '') then GoNow(TGURL.Create(SV(UTF8Encode(FAsked))), True)
  else
  begin
    DropComing;
    FIsWaiting := True;
    BringBack(FCurrent, Current.State.HistoryIndex);
  end;
  Changed;
end;

procedure TWebContents.Stop;
begin
  DropComing;
  FAsked := '';
  FIsWaiting := False;
  FWish := kWishNothing;
  Current.Stop;
  Changed;
end;

procedure TWebContents.Close;
begin
  if not HasToAsk(kWishClose) then CloseNow;
end;

procedure TWebContents.CloseNow;
begin
  if Assigned(OnTabClosed) then OnTabClosed(Self);
end;

{ --- how it is shown --- }

procedure TWebContents.SetView(const View: TPageView);
begin
  FView := View;
  Current.SetView(View);
  if FComing <> nil then FComing.SetView(View);
end;

procedure TWebContents.SetShown(Value: Boolean);
begin
  if FIsShown = Value then Exit;
  FIsShown := Value;
  Current.SetShown(Value);
  if Value and FIsDiscarded then ReloadNow;
end;

procedure TWebContents.SetFocus(Value: Boolean);
begin
  if FHasFocus = Value then Exit;
  FHasFocus := Value;
  Current.SetFocus(Value);
end;

function TWebContents.Discard: Boolean;
begin
  Result := not FIsShown and (FComing = nil) and (Current.Process <> nil) and Current.HasHistory and
    Current.State.CanComeBack and not Current.State.IsLoading and (Current.Id > 0);
  if not Result then Exit;
  Current.LetGo;
  FIsDiscarded := True;
end;

function TWebContents.Address: UnicodeString;
begin
  { also if the process ended before the first page was there: then this is what Reload asks for again }
  if (FAsked <> '') and (IsLoading or FIsCrashed and not Current.State.HasPage) then Exit(FAsked);
  Result := Current.State.Address;
end;

function TWebContents.IsLoading: Boolean;
begin
  Result := (FComing <> nil) or not FIsCrashed and not FIsDiscarded and (FIsWaiting or Current.State.IsLoading);
end;

function TWebContents.CanGoBack: Boolean;
begin
  Result := (FCurrent > 0) or (Current.State.HistoryIndex > 0);
end;

function TWebContents.CanGoForward: Boolean;
begin
  Result := (FCurrent < High(FPlaces)) or (Current.State.HistoryIndex < Current.State.HistoryCount - 1);
end;

function TWebContents.IsHung: Boolean;
begin
  Result := (Current.Process <> nil) and Current.Process.IsHung;
end;

{ --- what the places say --- }

procedure TWebContents.StateChanged(Place: TPagePlace; const Before: TPageState);
begin
  if Place = FComing then
  begin
    if Place.State.HasPage then Arrive;
    Exit;
  end;
  if Place <> Current then
  begin
    { one that rests may have fewer entries now }
    if IndexOf(Place) >= 0 then TellAround;
    Exit;
  end;
  FIsWaiting := False;
  if (FComing = nil) and (not Place.State.IsLoading or (Place.State.Address <> Before.Address)) then FAsked := '';
  { a new entry in this piece: those after it are gone }
  if (Place.State.Pushes > Before.Pushes) and Before.HasPage and (High(FPlaces) > FCurrent) then
  begin
    DropFrom(FCurrent + 1);
    TellAround;
  end;
  Changed;
end;

{ Its answer is of another site, so another process has to show it. }
procedure TWebContents.Moved(Place: TPagePlace; const Request: TFetchRequest; const Answer: TFetched);
var
  Arrival: TArrival;
  New_: TPagePlace;
  Site: RawByteString;
begin
  { what was on its way in a piece of the history goes on being that. All else is a new page }
  Arrival := FArrival;
  if Place <> FComing then
  begin
    Arrival := kArrivesBehind;
    if (Place = Current) and (TNavigationKind(EnsureRange(Request.Kind, 0, Ord(High(TNavigationKind)))) in
      [TNavigationKind.kReplace, TNavigationKind.kReload]) then Arrival := kArrivesInstead;
  end
  else if Arrival = kArrivesAgain then Arrival := kArrivesBehind;
  Site := SiteForUrl(Answer.Url);
  New_ := ProcessFor(Site).NewPlace(Self, FView, False, Current.State.IsOfScript);
  FArrival := Arrival;
  TellPlace(New_);
  New_.TakeAnswer(Request, Answer);
  { the one that has only asked is not needed any more }
  if (Place = FComing) and (IndexOf(Place) < 0) then
  begin
    FComing := nil;
    Place.Free;
  end
  else
    DropComing;
  FComing := New_;
  Changed;
end;

procedure TWebContents.NothingCame(Place: TPagePlace);
begin
  if Place = FComing then DropComing
  else if Place <> Current then Exit;
  FAsked := '';
  FIsWaiting := False;
  Changed;
end;

procedure TWebContents.Painted(Place: TPagePlace; const Picture: TSkPixmap);
begin
  if (Place = Current) and FIsShown and Assigned(OnTabPainted) then OnTabPainted(Self, Picture);
end;

procedure TWebContents.WantsChoice(Place: TPagePlace; const Question: TPageQuestion);
begin
  if (Place = Current) and FIsShown and Assigned(OnTabChoice) then OnTabChoice(Self, Question);
end;

procedure TWebContents.Asks(Place: TPagePlace);
begin
  { a page that nobody sees cannot ask anything }
  if (Place = Current) and FIsShown and Assigned(OnTabAsks) then OnTabAsks(Self) else Place.Answer(False, '');
end;

procedure TWebContents.MayLeave(Place: TPagePlace; IsFine: Boolean);
begin
  if (Place <> Current) or (FWish = kWishNothing) then Exit;
  if IsFine then DoWish else FWish := kWishNothing;
end;

procedure TWebContents.GoesBeyond(Place: TPagePlace; Delta: LongInt);
begin
  if Place = Current then Traverse(Delta);
end;

procedure TWebContents.Found(Place: TPagePlace; Index, Count: LongInt);
begin
  if (Place = Current) and Assigned(OnTabFound) then OnTabFound(Self, Index, Count);
end;

{ A script has closed its window. That is the whole tab, whatever is in it now. }
procedure TWebContents.Closed(Place: TPagePlace);
var
  I: SizeInt;
begin
  { it has no process any more, so nobody else can do this }
  if Place = FComing then
  begin
    DropComing;
    Exit;
  end;
  for I := High(FGhosts) downto 0 do
    if FGhosts[I] = Place then
    begin
      Delete(FGhosts, I, 1);
      Place.Free;
    end;
  CloseNow;
end;

procedure TWebContents.Crashed(Place: TPagePlace);
var
  I: SizeInt;
  Index: LongInt;
begin
  for I := High(FGhosts) downto 0 do
    if FGhosts[I] = Place then
    begin
      Delete(FGhosts, I, 1);
      Place.Free;
      Exit;
    end;
  if Place = FComing then
  begin
    { the page that was seen stays, if there is one }
    FComing := nil;
    FIsWaiting := False;
    if IndexOf(Place) < 0 then Place.Free;
    if not Current.State.HasPage then FIsCrashed := True;
    Changed;
    Exit;
  end;
  if Place = Current then
  begin
    FIsCrashed := True;
    FIsWaiting := False;
    FWish := kWishNothing;
    Changed;
    Exit;
  end;
  { it can be loaded again if its history is known }
  Index := IndexOf(Place);
  if (Index < 0) or Place.HasHistory then Exit;
  DropPlace(Index);
  TellAround;
  Changed;
end;

{ sessionStorage is that of the tab. Its pages may be in several processes, one after the other. }
procedure TWebContents.GetSession(const Key: UnicodeString; out Keys, Values: TNameArray);
var
  I: SizeInt;
begin
  Keys := nil;
  Values := nil;
  for I := 0 to High(FSession) do
    if FSession[I].Key = Key then
    begin
      Keys := FSession[I].Keys;
      Values := FSession[I].Values;
    end;
end;

procedure TWebContents.PutSession(const Key: UnicodeString; const Keys, Values: TNameArray);
const
  { so many origins }
  kMost = 1000;
var
  I: SizeInt;
begin
  I := 0;
  while (I < Length(FSession)) and (FSession[I].Key <> Key) do Inc(I);
  if I = Length(FSession) then
  begin
    if I >= kMost then Exit;
    SetLength(FSession, I + 1);
  end;
  FSession[I].Key := Key;
  FSession[I].Keys := Copy(Keys);
  FSession[I].Values := Copy(Values);
end;

{ --- what takes too long --- }

procedure TWebContents.Step;
begin
  if (FWish = kWishNothing) or Current.Asking.IsOpen then Exit;
  { a page that does not say anything cannot hold anybody }
  if PlatformMicros - FWishSince > kWishLasts then DoWish;
end;

function TWebContents.TimeToStep: Int64;
begin
  if (FWish = kWishNothing) or Current.Asking.IsOpen then Exit(-1);
  Result := Max(0, FWishSince + kWishLasts - PlatformMicros);
end;

end.
