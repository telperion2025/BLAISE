{ base.observer_list - a list of objects that want to be told of something, and
  that may come and go while it is told. Ported from base/observer_list.h,
  Chromium 150.0.7871.323. Copyright 2011 The Chromium Authors; Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  Whoever is removed is not told any more, whoever is added is told at the end,
  and the list itself may be freed meanwhile:

    for Observer in FObservers do Observer.WidgetClosed(Self);

  What is different here:
  - It is the original's Unchecked kind: an observer must remove itself before
    it is freed. CheckedObserver is not here yet.
  - In place of Notify there is only the loop. A loop within another over the
    same list needs Reentrant: for Observer in FObservers.Reentrant do. }
unit base.observer_list;

{$mode delphi}{$H+}{$scopedenums on}

interface

type
  TObserverListPolicy = (
    { those that are added while the others are told, are told as well }
    All,
    ExistingOnly);

  { T is a class, or an interface that does not count }
  TObserverList<T> = class
  public type
    { a loop frees it at its end }
    TEnumerator = class
    private
      { nil once the list is gone }
      FList: TObserverList<T>;
      FIndex, FMaxIndex: SizeInt;
      { others over the same list }
      FNext: TEnumerator;
      function GetCurrent: T;
    public
      constructor Create(List: TObserverList<T>; Reentrant: Boolean);
      destructor Destroy; override;
      function MoveNext: Boolean;
      property Current: T read GetCurrent;
    end;

    TReentrantRange = record
      List: TObserverList<T>;
      function GetEnumerator: TEnumerator;
    end;
  private
    { those that were removed while there is a loop are nil until it ends }
    FObservers: array of T;
    FSize, FCount: SizeInt;
    FPolicy: TObserverListPolicy;
    FAllowReentrancy: Boolean;
    FLive: TEnumerator;
    function IndexOf(Observer: T): SizeInt;
    procedure Compact;
  public
    constructor Create(Policy: TObserverListPolicy = TObserverListPolicy.All; AllowReentrancy: Boolean = False);
    destructor Destroy; override;
    { only once each }
    procedure AddObserver(Observer: T);
    { it need not be there }
    procedure RemoveObserver(Observer: T);
    function HasObserver(Observer: T): Boolean;
    procedure Clear;
    function Empty: Boolean; inline;
    function GetEnumerator: TEnumerator;
    function Reentrant: TReentrantRange;
  end;

implementation

uses base.strings.string_view;

{ ----------------------------------------------------- TEnumerator --- }

constructor TObserverList<T>.TEnumerator.Create(List: TObserverList<T>; Reentrant: Boolean);
begin
  inherited Create;
  CHECK(Reentrant or List.FAllowReentrancy or (List.FLive = nil));
  FList := List;
  FIndex := -1;
  if List.FPolicy = TObserverListPolicy.All then FMaxIndex := High(SizeInt) else FMaxIndex := List.FSize;
  FNext := List.FLive;
  List.FLive := Self;
end;

destructor TObserverList<T>.TEnumerator.Destroy;
var P: ^TEnumerator;
begin
  if FList <> nil then
  begin
    P := @FList.FLive;
    while P^ <> Self do P := @P^.FNext;
    P^ := FNext;
    if FList.FLive = nil then FList.Compact;
  end;
  inherited;
end;

function TObserverList<T>.TEnumerator.MoveNext: Boolean;
begin
  if FList = nil then Exit(False);
  repeat
    Inc(FIndex);
    if (FIndex >= FList.FSize) or (FIndex >= FMaxIndex) then
    begin
      { there may be more the next time }
      Dec(FIndex);
      Exit(False);
    end;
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
  if FSize = FCount then Exit;
  N := 0;
  for I := 0 to FSize - 1 do
    if PPointer(@FObservers[I])^ <> nil then
    begin
      FObservers[N] := FObservers[I];
      Inc(N);
    end;
  FSize := N;
end;

procedure TObserverList<T>.AddObserver(Observer: T);
begin
  CHECK((PPointer(@Observer)^ <> nil) and not HasObserver(Observer));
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
  FObservers[I] := T(nil);
  Dec(FCount);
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
