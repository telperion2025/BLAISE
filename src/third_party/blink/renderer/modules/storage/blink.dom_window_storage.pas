{ blink.dom_window_storage - localStorage and sessionStorage: texts that a script leaves for later. After
  modules/storage of Blink, Chromium 150.0.7871.323. Copyright 2009, 2012 The Chromium Authors, 2008, 2009 Apple Inc.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE, and licences/blink-apple.txt.
  What is different here: what is in localStorage lasts as long as the program. }
unit blink.dom_window_storage;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.script_wrappable, blink.v8_binding, blink.local_frame;

type
  { what all pages of an origin share }
  TStorageArea = class(TGarbageCollected)
  public
    Origin: UnicodeString;
    { whose session it is of, or nil }
    Page: TFrame;
    Keys, Values: TNameArray;
    procedure Trace(Visitor: TVisitor); override;
    { -1 if it is not there }
    function Find(const Key: UnicodeString): LongInt;
  end;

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

implementation

uses
  blink.event, blink.event_loop, blink.idl;

const
  { characters }
  kRoom = 5 * 1024 * 1024;

type
  TAreas = class(TGarbageCollected)
  public
    List: array of TStorageArea;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TStorageTask = class(TTask)
  public
    Target: TStorage;
    Event: TEvent;
    procedure Trace(Visitor: TVisitor); override;
    procedure Run; override;
  end;

var
  Areas: TPersistent<TAreas>;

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

procedure TStorageTask.Run;
begin
  if Target.Window.IsShown then
    Target.Window.DispatchEvent(Event);
end;

{ Page is nil for what does not end with a session }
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
      Insert(Result, List, Count);
    end;
  end;
end;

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

{ what localStorage or sessionStorage is in that window, which has an origin }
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
  if not IsLocal then
    Page := Window.Frame.Top;
  Result := TStorage.Create;
  Result.Window := Window;
  Result.Area := AreaOf(Window.Origin, Page);
  Window.Parts[kNames[IsLocal]] := Result;
end;

{ all other windows that see the same }
procedure TStorage.Tell(const Key, Before, After: UnicodeString; HasBefore, HasAfter, IsAll: Boolean);
var
  Url: UnicodeString;

  procedure Go(F: TFrame);
  var
    Other: TStorage;
    Task: TStorageTask;
    E: TEvent;
    Child: TFrame;
  begin
    Other := nil;
    if not F.Window.IsNobodys then
      Other := StorageOf(F.Window, Area.Page = nil);
    if (Other <> nil) and (Other <> Self) and (Other.Area = Area) then
    begin
      E := TEvent.CreateOf(iStorageEvent, 'storage', False, False);
      E.IsTrusted := True;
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
  Url := Window.Document.Url;
  for F in Pages.Obj.Frames do
    Go(F);
end;

function TStorage.Put(const Key, Value: UnicodeString): Boolean;
var
  I, Total: LongInt;
  Before: UnicodeString;
begin
  Total := Length(Key) + Length(Value);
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

procedure TStorage.Clear;
begin
  if Area.Keys = nil then
    Exit;
  Area.Keys := nil;
  Area.Values := nil;
  Tell('', '', '', False, False, True);
end;

{ --- for scripts --- }

function This(C: TCall): TStorage; inline;
begin
  Result := TStorage(C.This);
end;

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

procedure SetItem(C: TCall);
begin
  if not This(C).Put(C.Text(0), C.Text(1)) then
    C.Throw(TDOMExceptionCode.kQuotaExceededError, 'Setting the value of ''' + C.Text(0) + ''' exceeded the quota.');
end;

procedure RemoveItem(C: TCall); begin This(C).Remove(C.Text(0)); end;
procedure ClearAll(C: TCall); begin This(C).Clear; end;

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

procedure DeleteNamed(C: TCall);
begin
  C.IsMissing := This(C).Area.Find(C.Text(0)) < 0;
  This(C).Remove(C.Text(0));
end;

function NamesOf(Obj: TScriptWrappable): TNameArray;
begin
  Result := Copy(TStorage(Obj).Area.Keys);
end;

{ --- what the person does --- }

type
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

procedure GetHasBeen(C: TCall); begin C.ReturnFlag(TUserActivation(C.This).Window.WasActive); end;
procedure GetIsActive(C: TCall); begin C.ReturnFlag(IsActive(TUserActivation(C.This).Window)); end;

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
