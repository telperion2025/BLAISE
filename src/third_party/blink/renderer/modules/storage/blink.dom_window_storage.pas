{ blink.dom_window_storage - localStorage and sessionStorage: texts that a script leaves for later. After
  modules/storage of Blink, Chromium 150.0.7871.323. Copyright 2009, 2012 The Chromium Authors, 2008, 2009 Apple Inc.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE, and licences/blink-apple.txt.
  What is different here: Chromium keeps localStorage in a data base of its own, LevelDB, and in another process. Here
  the program that shows the pages says where the texts come from and takes them again: see chrome.profile. Without
  that they last as long as the program. }
unit blink.dom_window_storage;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.local_frame;

type
  { There is one for each origin, and for sessionStorage one for each origin in each page that the person has opened. }
  TStorageArea = class(TGarbageCollected)
  public
    { In a part of a page of another site, the site of the page is behind it. So a site that has a part in many pages
      cannot find out that it is the same person who reads them. }
    Origin: UnicodeString;
    { something has been changed since it was saved }
    IsChanged: Boolean;
    { whose session it is of, or nil }
    Page: TFrame;
    { In the order in which they were put in. }
    Keys, Values: TNameArray;
    procedure Trace(Visitor: TVisitor); override;
    { -1 if it is not there }
    function Find(const Key: UnicodeString): LongInt;
  end;

  { What a script sees as localStorage or sessionStorage. Each window has its own two objects, but they look at the same
    area. }
  TStorage = class(TScriptWrappable)
  private
    procedure Tell(const Key, Before, After: UnicodeString; HasBefore, HasAfter, IsAll: Boolean);
  public
    Window: TDOMWindow;
    Area: TStorageArea;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
    { False if there is no more room }
    function Put(const Key, Value: UnicodeString): Boolean;
    procedure Remove(const Key: UnicodeString);
    procedure Clear;
  end;

{ a page that another one opens begins with a copy of its session }
procedure CopySession(Source, Target: TFrame);
procedure RegisterStorage;

type
  TSaveLocalArea = procedure(const Origin: UnicodeString; const Keys, Values: TNameArray);
  TSaveSessionArea = procedure(Page: TFrame; const Origin: UnicodeString; const Keys, Values: TNameArray);

var
  { What is there of localStorage from the last time. Asked for once for each origin, when a page wants to know. }
  LoadLocalArea: procedure(const Origin: UnicodeString; out Keys, Values: TNameArray) = nil;
  { The same for sessionStorage of a page. In a page process the browser has it, as the next page in the same tab may be
    one of another process. nil in one that keeps all to itself }
  LoadSessionArea: procedure(Page: TFrame; const Origin: UnicodeString; out Keys, Values: TNameArray) = nil;

{ There is something in localStorage that SaveLocalStorage has not handed out yet. }
function HasLocalStorageChanges: Boolean;
{ Hands out what has changed since the last time. }
procedure SaveLocalStorage(Save: TSaveLocalArea);
{ the same for sessionStorage. Only if there is LoadSessionArea does it know what has changed }
function HasSessionChanges: Boolean;
procedure SaveSessions(Save: TSaveSessionArea);
{ asks LoadSessionArea again for all areas of this page, as others may have changed them meanwhile }
procedure RefreshSession(Page: TFrame);
{ For the browser, whose pages are in other processes: what they get, and what they have changed. SaveLocalStorage then
  hands out the latter as if it had been changed here }
procedure GetLocalArea(const Origin: UnicodeString; out Keys, Values: TNameArray);
procedure PutLocalArea(const Origin: UnicodeString; const Keys, Values: TNameArray);
{ Empties all of localStorage, also for the pages that are open. Pages are not told. }
procedure ClearLocalStorage;

implementation

uses
  url.gurl, net.cookie_monster, blink.event, blink.event_loop, blink.idl, blink.cookie_jar;

const
  { characters }
  kRoom = 5 * 1024 * 1024;

type
  { All areas that there are. }
  TAreas = class(TGarbageCollected)
  public
    List: array of TStorageArea;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { Tells one window that another one has changed something. }
  TStorageTask = class(TTask)
  public
    Target: TStorage;
    Event: TEvent;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

var
  Areas: TPersistent<TAreas>;
  AreAnyChanged: Boolean;
  AreSessionsChanged: Boolean;

procedure TAreas.Trace(Visitor: TVisitor);
var
  A: TStorageArea;
begin
  inherited Trace(Visitor);
  for A in List do
    Visitor.Trace(A);
end;

procedure TStorageArea.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Page);
end;

{ There are few of them in most pages, so they are simply searched. }
function TStorageArea.Find(const Key: UnicodeString): LongInt;
begin
  for Result := 0 to High(Keys) do
    if Keys[Result] = Key then
      Exit;
  Result := -1;
end;

procedure TStorageTask.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Target);
  Visitor.Trace(Event);
end;

{ The page may be gone by now. }
procedure TStorageTask.Run;
begin
  if Target.Window.IsShown then
    Target.Window.DispatchEvent(Event);
end;

{ The area for an origin. It is made if it is not there, and those of closed pages are thrown away on the way. }
function AreaOf(const Origin: UnicodeString; Page: TFrame): TStorageArea;
var
  A: TStorageArea;
  I, Count: LongInt;
begin
  if Areas.Obj = nil then
    Areas.Obj := TAreas.Create;
  Count := 0;
  Result := nil;
  with Areas.Obj do
  begin
    for I := 0 to High(List) do
    begin
      A := List[I];
      { of pages that are gone }
      if (A.Page <> nil) and A.Page.IsClosed then
        Continue;
      List[Count] := A;
      Inc(Count);
      if (A.Page = Page) and (A.Origin = Origin) then
        Result := A;
    end;
    SetLength(List, Count);
    if Result = nil then
    begin
      Result := TStorageArea.Create;
      Result.Origin := Origin;
      Result.Page := Page;
      if (Page = nil) and Assigned(LoadLocalArea) then LoadLocalArea(Origin, Result.Keys, Result.Values);
      if (Page <> nil) and Assigned(LoadSessionArea) then
        LoadSessionArea(Page, Origin, Result.Keys, Result.Values);
      Insert(Result, List, Count);
    end;
  end;
end;

function HasLocalStorageChanges: Boolean;
begin
  Result := AreAnyChanged;
end;

procedure SaveLocalStorage(Save: TSaveLocalArea);
var
  A: TStorageArea;
begin
  AreAnyChanged := False;
  if Areas.Obj = nil then Exit;
  for A in Areas.Obj.List do
    if A.IsChanged and (A.Page = nil) then
    begin
      A.IsChanged := False;
      Save(A.Origin, A.Keys, A.Values);
    end;
end;

function HasSessionChanges: Boolean;
begin
  Result := AreSessionsChanged;
end;

procedure SaveSessions(Save: TSaveSessionArea);
var
  A: TStorageArea;
begin
  AreSessionsChanged := False;
  if Areas.Obj = nil then Exit;
  for A in Areas.Obj.List do
    if A.IsChanged and (A.Page <> nil) then
    begin
      A.IsChanged := False;
      if not A.Page.IsClosed then Save(A.Page, A.Origin, A.Keys, A.Values);
    end;
end;

procedure RefreshSession(Page: TFrame);
var
  A: TStorageArea;
begin
  if (Areas.Obj = nil) or not Assigned(LoadSessionArea) then Exit;
  for A in Areas.Obj.List do
    if A.Page = Page then LoadSessionArea(Page, A.Origin, A.Keys, A.Values);
end;

procedure GetLocalArea(const Origin: UnicodeString; out Keys, Values: TNameArray);
var
  A: TStorageArea;
begin
  A := AreaOf(Origin, nil);
  Keys := A.Keys;
  Values := A.Values;
end;

procedure PutLocalArea(const Origin: UnicodeString; const Keys, Values: TNameArray);
var
  A: TStorageArea;
begin
  A := AreaOf(Origin, nil);
  A.Keys := Keys;
  A.Values := Values;
  A.IsChanged := True;
  AreAnyChanged := True;
end;

procedure ClearLocalStorage;
var
  A: TStorageArea;
begin
  AreAnyChanged := False;
  if Areas.Obj = nil then Exit;
  for A in Areas.Obj.List do
    if A.Page = nil then
    begin
      A.Keys := nil;
      A.Values := nil;
      A.IsChanged := False;
    end;
end;

{ From here on the two sessions go their own ways. }
procedure CopySession(Source, Target: TFrame);
var
  A, B: TStorageArea;
begin
  if Areas.Obj = nil then
    Exit;
  for A in Copy(Areas.Obj.List) do
    if A.Page = Source.Top then
    begin
      B := AreaOf(A.Origin, Target.Top);
      B.Keys := Copy(A.Keys);
      B.Values := Copy(A.Values);
      B.IsChanged := True;
      AreSessionsChanged := True;
    end;
end;

procedure TStorage.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
  Visitor.Trace(Area);
end;

function TStorage.IdlInterface: LongInt;
begin
  Result := iStorage;
end;

{ The origin of a window, and behind it the site of the page in the address line if that is another one. }
function StorageKeyOf(Window: TDOMWindow): UnicodeString;
var
  Asker: TCookieAsker;
begin
  Result := Window.Origin;
  { Without a sandbox IsNobodys has let it through. }
  if Window.IsOfFile then Result := 'file://';
  if (Window.Frame = nil) or (Window.Frame.Parent = nil) then Exit;
  Asker := CookieAskerOf(Window);
  if not Asker.TopPage.IsValid or (Asker.TopSite <> SiteOf(Asker.Initiator)) then
    Result := Result + '^' + UTF8Decode(Asker.TopSite);
end;

{ The object of a window. A script always gets the same one. }
function StorageOf(Window: TDOMWindow; IsLocal: Boolean): TStorage;
const
  kNames: array[Boolean] of UnicodeString = ('sessionStorage', 'localStorage');
var
  Page: TFrame;
begin
  Result := TStorage(Window.Parts[kNames[IsLocal]]);
  if Result <> nil then
    Exit;
  Page := nil;
  { A session belongs to the outermost page, with all frames in it. }
  if not IsLocal then
    Page := Window.Frame.Top;
  Result := TStorage.Create;
  Result.Window := Window;
  Result.Area := AreaOf(StorageKeyOf(Window), Page);
  Window.Parts[kNames[IsLocal]] := Result;
end;

{ Sends the event storage to every other window that has the same area. The window that has changed it gets none. }
procedure TStorage.Tell(const Key, Before, After: UnicodeString; HasBefore, HasAfter, IsAll: Boolean);
var
  Url: UnicodeString;

  { Looks at a frame and all within it. }
  procedure Go(F: TFrame);
  var
    Other: TStorage;
    Task: TStorageTask;
    E: TEvent;
    Child: TFrame;
  begin
    Other := nil;
    { A page without an origin has no storage. }
    if not F.Window.IsNobodys then
      Other := StorageOf(F.Window, Area.Page = nil);
    if (Other <> nil) and (Other <> Self) and (Other.Area = Area) then
    begin
      E := TEvent.CreateOf(iStorageEvent, 'storage', False, False);
      E.IsTrusted := True;
      { If all is cleared, the event has no key. }
      if not IsAll then
        E.Fields.PutText('key', Key);
      if HasBefore then
        E.Fields.PutText('oldValue', Before);
      if HasAfter then
        E.Fields.PutText('newValue', After);
      E.Fields.PutText('url', Url);
      E.Fields.PutObj('storageArea', Other);
      Task := TStorageTask.Create;
      Task.Target := Other;
      Task.Event := E;
      PostTask(Task);
    end;
    for Child in F.Children do
      Go(Child);
  end;

var
  F: TFrame;
begin
  Area.IsChanged := True;
  if Area.Page = nil then
    AreAnyChanged := True
  else
    AreSessionsChanged := True;
  Url := Window.Document.Url;
  { All pages that are open. }
  for F in Pages.Obj.Frames do
    Go(F);
end;

{ Puts in a text or replaces one. }
function TStorage.Put(const Key, Value: UnicodeString): Boolean;
var
  I, Total: LongInt;
  Before: UnicodeString;
begin
  Total := Length(Key) + Length(Value);
  { All others, to see whether there is room. }
  for I := 0 to High(Area.Keys) do
    if Area.Keys[I] <> Key then
      Inc(Total, Length(Area.Keys[I]) + Length(Area.Values[I]));
  Result := Total <= kRoom;
  if not Result then
    Exit;
  I := Area.Find(Key);
  Before := '';
  if I >= 0 then
  begin
    Before := Area.Values[I];
    { Nothing has changed, so nobody is told. }
    if Before = Value then
      Exit;
    Area.Values[I] := Value;
  end
  else
  begin
    Insert(Key, Area.Keys, Length(Area.Keys));
    Insert(Value, Area.Values, Length(Area.Values));
  end;
  Tell(Key, Before, Value, I >= 0, True, False);
end;

{ Nothing happens if there is no such key. }
procedure TStorage.Remove(const Key: UnicodeString);
var
  I: LongInt;
  Before: UnicodeString;
begin
  I := Area.Find(Key);
  if I < 0 then
    Exit;
  Before := Area.Values[I];
  Delete(Area.Keys, I, 1);
  Delete(Area.Values, I, 1);
  Tell(Key, Before, '', True, False, False);
end;

{ Empties the area. Others are only told if there was something in it. }
procedure TStorage.Clear;
begin
  if Area.Keys = nil then
    Exit;
  Area.Keys := nil;
  Area.Values := nil;
  Tell('', '', '', False, False, True);
end;

{ --- for scripts --- }

{ The object that a script calls. }
function This(C: TCall): TStorage; inline;
begin
  Result := TStorage(C.This);
end;

{ window.localStorage and window.sessionStorage. }
procedure GetStorage(C: TCall);
var
  W: TDOMWindow;
  Name, Why: UnicodeString;
begin
  W := TDOMWindow(C.This);
  C.ReturnNull;
  if W.Frame = nil then
    Exit;
  Name := UnicodeString(C.Member.Name);
  { A page without an origin may not leave anything behind. The message says why it has none. }
  if W.IsNobodys then
  begin
    Why := 'Access is denied for this document.';
    if TSandboxFlag.kOrigin in W.Sandbox then
      Why := 'The document is sandboxed and lacks the ''allow-same-origin'' flag.'
    else if W.Document.Url[1] = 'd' then
      Why := 'Storage is disabled inside ''data:'' URLs.';
    C.Throw(TDOMExceptionCode.kSecurityError, 'Failed to read the ''' + Name + ''' property from ''Window'': ' + Why);
    Exit;
  end;
  C.Return(StorageOf(W, C.Member.Code <> WindowSessionStorage_sessionStorage));
end;

procedure GetLength(C: TCall); begin C.ReturnInt(Length(This(C).Area.Keys)); end;

{ key(): the name at a place, or null. }
procedure GetKey(C: TCall);
var
  I: Int64;
begin
  I := C.Int(0);
  if (I >= 0) and (I < Length(This(C).Area.Keys)) then
    C.ReturnText(This(C).Area.Keys[I])
  else
    C.ReturnNull;
end;

{ getItem(): null if there is none. }
procedure GetItem(C: TCall);
var
  I: LongInt;
begin
  I := This(C).Area.Find(C.Text(0));
  if I >= 0 then
    C.ReturnText(This(C).Area.Values[I])
  else
    C.ReturnNull;
end;

{ setItem(), and also storage.name = 'text'. }
procedure SetItem(C: TCall);
begin
  if not This(C).Put(C.Text(0), C.Text(1)) then
    C.Throw(TDOMExceptionCode.kQuotaExceededError, 'Setting the value of ''' + C.Text(0) + ''' exceeded the quota.');
end;

procedure RemoveItem(C: TCall); begin This(C).Remove(C.Text(0)); end;
procedure ClearAll(C: TCall); begin This(C).Clear; end;

{ storage.name: what is not there goes on to the functions of the object. }
procedure GetNamed(C: TCall);
var
  I: LongInt;
begin
  I := This(C).Area.Find(C.Text(0));
  if I >= 0 then
    C.ReturnText(This(C).Area.Values[I])
  else
    C.IsMissing := True;
end;

{ delete storage.name. }
procedure DeleteNamed(C: TCall);
begin
  C.IsMissing := This(C).Area.Find(C.Text(0)) < 0;
  This(C).Remove(C.Text(0));
end;

{ The names that a script finds when it goes through the object. }
function NamesOf(Obj: TScriptWrappable): TNameArray;
begin
  Result := Copy(TStorage(Obj).Area.Keys);
end;

{ --- what the person does --- }

type
  { navigator.userActivation: whether the person has done something in the page, such as a click. Some things are only
    allowed then. }
  TUserActivation = class(TScriptWrappable)
  public
    Window: TDOMWindow;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

procedure TUserActivation.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Window);
end;

function TUserActivation.IdlInterface: LongInt;
begin
  Result := iUserActivation;
end;

{ Always the same object for a window. }
procedure GetActivation(C: TCall);
var
  W: TDOMWindow;
  A: TUserActivation;
begin
  W := WindowOfRealm(C.Realm);
  A := TUserActivation(W.Parts['userActivation']);
  if A = nil then
  begin
    A := TUserActivation.Create;
    A.Window := W;
    W.Parts['userActivation'] := A;
  end;
  C.Return(A);
end;

{ Has the person ever done anything here? }
procedure GetHasBeen(C: TCall); begin C.ReturnFlag(TUserActivation(C.This).Window.WasActive); end;
{ Has the person just done something? }
procedure GetIsActive(C: TCall); begin C.ReturnFlag(IsActive(TUserActivation(C.This).Window)); end;

{ What storage.name does cannot be said in the tables, so there are functions for it. }
procedure RegisterStorage;
var
  H: PSpecialHandlers;
begin
  Getter(WindowLocalStorage_localStorage, GetStorage);
  Getter(WindowSessionStorage_sessionStorage, GetStorage);
  Getter(Storage_length, GetLength);
  Method(Storage_key, GetKey);
  Method(Storage_getItem, GetItem);
  Method(Storage_setItem, SetItem);
  Method(Storage_removeItem, RemoveItem);
  Method(Storage_clear, ClearAll);
  H := SpecialHandlers(iStorage);
  H.Named := GetNamed;
  H.SetNamed := SetItem;
  H.DeleteNamed := DeleteNamed;
  H.Names := NamesOf;
  Getter(Navigator_userActivation, GetActivation);
  Getter(UserActivation_hasBeenActive, GetHasBeen);
  Getter(UserActivation_isActive, GetIsActive);
end;

end.
