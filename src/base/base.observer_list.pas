{ base.observer_list - a list of objects that want to be told of something, and
  that may come and go while it is told. Ported from base/observer_list.h,
  Chromium 150.0.7871.323. Copyright 2011 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Whoever is removed is not told any more, whoever is added is told at the end,
  and the list itself may be freed meanwhile:

    for Observer in FObservers do Observer.WidgetClosed(Self);

  What is different here:
  - It is the original's Unchecked kind: an observer must remove itself before
    it is freed. CheckedObserver is not here yet.
  - In place of Notify there is only the loop. A loop within another over the
    same list needs Reentrant: for Observer in FObservers.Reentrant do. }
unit base.observer_list;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

type
  TObserverListPolicy = (
    { those that are added while the others are told, are told as well }
    All,
    { those that are added meanwhile have to wait for the next time }
    ExistingOnly);

  { T is a class, or an interface that does not count }
  TObserverList<T> = class
  public type
    { a loop frees it at its end }
    TEnumerator = class
    private
      { nil once the list is gone }
      FList: TObserverList<T>;
      { the place of Current, and the one at which to stop }
      FIndex, FMaxIndex: SizeInt;
      { others over the same list }
      FNext: TEnumerator;
      function GetCurrent: T;
    public
      { Reentrant says that another loop may be running already }
      constructor Create(List: TObserverList<T>; Reentrant: Boolean);
      destructor Destroy; override;
      function MoveNext: Boolean;
      property Current: T read GetCurrent;
    end;

    { what a second loop within the first goes over }
    TReentrantRange = record
      List: TObserverList<T>;
      function GetEnumerator: TEnumerator;
    end;
  private
    { those that were removed while there is a loop are nil until it ends }
    FObservers: array of T;
    { FSize is how many places are in use, FCount how many of them are not nil.
      They differ only while there is a loop }
    FSize, FCount: SizeInt;
    FPolicy: TObserverListPolicy;
    { may every loop run within another? }
    FAllowReentrancy: Boolean;
    { the loop that began last; the others follow by FNext }
    FLive: TEnumerator;
    { the place, or -1 }
    function IndexOf(Observer: T): SizeInt;
    { closes the gaps that RemoveObserver and Clear have left }
    procedure Compact;
  public
    constructor Create(Policy: TObserverListPolicy = TObserverListPolicy.All; AllowReentrancy: Boolean = False);
    destructor Destroy; override;
    { only once each }
    procedure AddObserver(Observer: T);
    { it need not be there }
    procedure RemoveObserver(Observer: T);
    function HasObserver(Observer: T): Boolean;
    { removes all. If there is a loop it ends }
    procedure Clear;
    function Empty: Boolean; inline;
    { for "for ... in" }
    function GetEnumerator: TEnumerator;
    { the same list for a loop that runs within another }
    function Reentrant: TReentrantRange;
  end;

implementation

uses base.strings.string_view;

{ ----------------------------------------------------- TEnumerator --- }

constructor TObserverList<T>.TEnumerator.Create(List: TObserverList<T>; Reentrant: Boolean);
begin
  inherited Create;
  { a loop within a loop is most often a mistake, so it has to be said that it
    is meant }
  CHECK(Reentrant or List.FAllowReentrancy or (List.FLive = nil));
  FList := List;
  FIndex := -1;
  { with ExistingOnly it ends where the list ends now }
  if List.FPolicy = TObserverListPolicy.All then FMaxIndex := High(SizeInt) else FMaxIndex := List.FSize;
  { goes in front of the loops that are running }
  FNext := List.FLive;
  List.FLive := Self;
end;

destructor TObserverList<T>.TEnumerator.Destroy;
var P: ^TEnumerator;
begin
  { nil if the list was freed during the loop }
  if FList <> nil then
  begin
    { take this one out of the chain. P is where the pointer to it is kept, so
      the first needs no case of its own }
    P := @FList.FLive;
    while P^ <> Self do P := @P^.FNext;
    P^ := FNext;
    { the last loop has ended, so nothing depends on the places any more }
    if FList.FLive = nil then FList.Compact;
  end;
  inherited;
end;

function TObserverList<T>.TEnumerator.MoveNext: Boolean;
begin
  { freed by one of those that were told }
  if FList = nil then Exit(False);
  { go on to the next that has not been removed. FSize is read again each time,
    since the list may have grown }
  repeat
    Inc(FIndex);
    if (FIndex >= FList.FSize) or (FIndex >= FMaxIndex) then
    begin
      { there may be more the next time }
      Dec(FIndex);
      Exit(False);
    end;
  { T is only known when the generic is used, and may be a class or an
    interface. Either is a pointer, so it is compared as one }
  until PPointer(@FList.FObservers[FIndex])^ <> nil;
  Result := True;
end;

function TObserverList<T>.TEnumerator.GetCurrent: T;
begin
  Result := FList.FObservers[FIndex];
end;

function TObserverList<T>.TReentrantRange.GetEnumerator: TEnumerator;
begin
  Result := TEnumerator.Create(List, True);
end;

{ --------------------------------------------------- TObserverList --- }

constructor TObserverList<T>.Create(Policy: TObserverListPolicy; AllowReentrancy: Boolean);
begin
  inherited Create;
  FPolicy := Policy;
  FAllowReentrancy := AllowReentrancy;
end;

destructor TObserverList<T>.Destroy;
begin
  { loops that are running must not touch the list again: MoveNext ends when
    FList is nil }
  while FLive <> nil do
  begin
    FLive.FList := nil;
    FLive := FLive.FNext;
  end;
  inherited;
end;

function TObserverList<T>.IndexOf(Observer: T): SizeInt;
begin
  for Result := 0 to FSize - 1 do
    if PPointer(@FObservers[Result])^ = PPointer(@Observer)^ then Exit;
  Result := -1;
end;

procedure TObserverList<T>.Compact;
var I, N: SizeInt;
begin
  { there are no gaps }
  if FSize = FCount then Exit;
  N := 0;
  for I := 0 to FSize - 1 do
    { move each that is left down to the first free place, which keeps the
      order }
    if PPointer(@FObservers[I])^ <> nil then
    begin
      FObservers[N] := FObservers[I];
      Inc(N);
    end;
  FSize := N;
end;

procedure TObserverList<T>.AddObserver(Observer: T);
begin
  { nil marks a gap, and nobody may be in the list twice }
  CHECK((PPointer(@Observer)^ <> nil) and not HasObserver(Observer));
  { grow to twice the size, so that adding many does not copy all of them each
    time }
  if FSize = Length(FObservers) then SetLength(FObservers, 4 + 2 * FSize);
  FObservers[FSize] := Observer;
  Inc(FSize);
  Inc(FCount);
end;

procedure TObserverList<T>.RemoveObserver(Observer: T);
var I: SizeInt;
begin
  if not HasObserver(Observer) then Exit;
  I := IndexOf(Observer);
  { only make a gap: a loop knows its place by number, and the ones behind must
    not move under it }
  FObservers[I] := T(nil);
  Dec(FCount);
  { without a loop it can be closed right now }
  if FLive = nil then Compact;
end;

function TObserverList<T>.HasObserver(Observer: T): Boolean;
begin
  Result := (PPointer(@Observer)^ <> nil) and (IndexOf(Observer) >= 0);
end;

procedure TObserverList<T>.Clear;
var I: SizeInt;
begin
  for I := 0 to FSize - 1 do FObservers[I] := T(nil);
  FCount := 0;
  { a loop still counts on FSize; it will run over the gaps, and close them at
    its end }
  if FLive = nil then FSize := 0;
end;

function TObserverList<T>.Empty: Boolean;
begin
  Result := FCount = 0;
end;

function TObserverList<T>.GetEnumerator: TEnumerator;
begin
  Result := TEnumerator.Create(Self, False);
end;

function TObserverList<T>.Reentrant: TReentrantRange;
begin
  Result.List := Self;
end;

end.
