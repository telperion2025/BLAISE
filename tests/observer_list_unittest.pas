{ observer_list_unittest - tests of base.observer_list. Ported from
  base/observer_list_unittest.cc, Chromium 150.0.7871.323. Copyright 2012 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  What is not here: CheckedObserverListTest and the other kind of list of each
  test, as there is one kind only; Notify; CreatedAndUsedOnDifferentThreads,
  since nothing here has threads yet; and what the first two tests do with
  copies of iterators, which a loop in Pascal does not have. }
unit observer_list_unittest;

{$mode delphi}{$H+}{$scopedenums on}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses base.observer_list, blaise.testing;

type
  { one that wants to know when something happens }
  TFoo = class
    procedure Observe(X: LongInt); virtual; abstract;
  end;

  TFooList = TObserverList<TFoo>;

  { counts what it is told }
  TAdder = class(TFoo)
    Total, Scaler: LongInt;
    constructor Create(AScaler: LongInt);
    procedure Observe(X: LongInt); override;
  end;

  { removes others, or itself }
  TDisrupter = class(TFoo)
    List: TFooList;
    Doomed: TFoo;
    RemoveSelf: Boolean;
    constructor Create(AList: TFooList; ADoomed: TFoo; ARemoveSelf: Boolean);
    procedure Observe(X: LongInt); override;
  end;

  { adds another one while the list is being gone through }
  TAddInObserve = class(TFoo)
    List: TFooList;
    ToAdd: TFoo;
    procedure Observe(X: LongInt); override;
  end;

  { empties the list while it is being gone through, and then adds one }
  TAddInClearObserve = class(TFoo)
    List: TFooList;
    Added: Boolean;
    Adder: TAdder;
    destructor Destroy; override;
    procedure Observe(X: LongInt); override;
  end;

  { frees the list while it is being gone through }
  TListDestructor = class(TFoo)
    List: TFooList;
    procedure Observe(X: LongInt); override;
  end;

  { four of them, that count up and down by turns }
  TFour = record
    A, B, C, D: TAdder;
    procedure Make;
    procedure Done;
    procedure Check(WA, WB, WC, WD: LongInt);
  end;

constructor TAdder.Create(AScaler: LongInt);
begin
  inherited Create;
  Scaler := AScaler;
end;

procedure TAdder.Observe(X: LongInt);
begin
  { so that some go up and some go down }
  Inc(Total, X * Scaler);
end;

constructor TDisrupter.Create(AList: TFooList; ADoomed: TFoo; ARemoveSelf: Boolean);
begin
  inherited Create;
  List := AList;
  Doomed := ADoomed;
  RemoveSelf := ARemoveSelf;
end;

procedure TDisrupter.Observe(X: LongInt);
begin
  if RemoveSelf then List.RemoveObserver(Self);
  if Doomed <> nil then List.RemoveObserver(Doomed);
end;

procedure TAddInObserve.Observe(X: LongInt);
begin
  if ToAdd <> nil then List.AddObserver(ToAdd);
  ToAdd := nil;
end;

destructor TAddInClearObserve.Destroy;
begin
  Adder.Free;
  inherited;
end;

procedure TAddInClearObserve.Observe(X: LongInt);
begin
  List.Clear;
  List.AddObserver(Adder);
  Added := True;
end;

procedure TListDestructor.Observe(X: LongInt);
begin
  { all others are not told any more }
  List.Free;
  List := nil;
end;

procedure TFour.Make;
begin
  A := TAdder.Create(1);
  B := TAdder.Create(-1);
  C := TAdder.Create(1);
  D := TAdder.Create(-1);
end;

procedure TFour.Done;
begin
  A.Free;
  B.Free;
  C.Free;
  D.Free;
end;

procedure TFour.Check(WA, WB, WC, WD: LongInt);
begin
  EXPECT_EQ(WA, A.Total, 'a');
  EXPECT_EQ(WB, B.Total, 'b');
  EXPECT_EQ(WC, C.Total, 'c');
  EXPECT_EQ(WD, D.Total, 'd');
end;

{ tells all of them }
procedure ObserveAll(List: TFooList; X: LongInt);
var O: TFoo;
begin
  for O in List do O.Observe(X);
end;

{ one of them removes another before it is told }
procedure BasicTest;
var List: TFooList; F: TFour; E: TAdder; Evil: TDisrupter; O: TFoo;
begin
  List := TFooList.Create;
  for O in List do EXPECT_TRUE(False, 'there is nobody');
  F.Make;
  E := TAdder.Create(-1);
  Evil := TDisrupter.Create(List, F.C, False);
  List.AddObserver(F.A);
  { only those that were added are in it }
  List.AddObserver(F.B);
  EXPECT_TRUE(List.HasObserver(F.A));
  EXPECT_FALSE(List.HasObserver(F.C));
  EXPECT_FALSE(List.HasObserver(nil));
  ObserveAll(List, 10);
  List.AddObserver(Evil);
  List.AddObserver(F.C);
  List.AddObserver(F.D);
  { is not in the list }
  List.RemoveObserver(E);
  ObserveAll(List, 10);
  { the third one was removed in time }
  F.Check(20, -20, 0, -10);
  EXPECT_EQ(0, E.Total);
  List.Free;
  F.Done;
  E.Free;
  Evil.Free;
end;

{ what was removed goes only when nobody goes through the list }
procedure CompactsWhenNoActiveIterator;
var List: TFooList; F: TFour; O: TFoo; N: LongInt;
begin
  List := TFooList.Create;
  F.Make;
  List.AddObserver(F.A);
  List.AddObserver(F.B);
  EXPECT_FALSE(List.Empty);
  N := 0;
  for O in List do
  begin
    Inc(N);
    { the one whose turn it is }
    List.RemoveObserver(F.A);
    EXPECT_FALSE(List.HasObserver(F.A));
    if O = F.A then EXPECT_FALSE(List.Empty)
    else
    begin
      List.RemoveObserver(F.B);
      EXPECT_FALSE(List.HasObserver(F.B));
      { nobody is left, although the loop still runs }
      EXPECT_TRUE(List.Empty);
    end;
  end;
  EXPECT_EQ(2, N);
  EXPECT_TRUE(List.Empty);
  List.AddObserver(F.A);
  List.AddObserver(F.B);
  EXPECT_FALSE(List.Empty);
  List.Clear;
  EXPECT_TRUE(List.Empty);
  List.AddObserver(F.A);
  List.AddObserver(F.B);
  N := 0;
  for O in List do
  begin
    Inc(N);
    { no others follow after that }
    List.Clear;
    EXPECT_TRUE(List.Empty);
  end;
  EXPECT_EQ(1, N);
  EXPECT_TRUE(List.Empty);
  List.Free;
  F.Done;
end;

{ one removes itself, and the rest are told all the same }
procedure DisruptSelf;
var List: TFooList; F: TFour; Evil: TDisrupter;
begin
  List := TFooList.Create;
  F.Make;
  Evil := TDisrupter.Create(List, nil, True);
  List.AddObserver(F.A);
  List.AddObserver(F.B);
  ObserveAll(List, 10);
  List.AddObserver(Evil);
  List.AddObserver(F.C);
  List.AddObserver(F.D);
  ObserveAll(List, 10);
  F.Check(20, -20, 10, -10);
  List.Free;
  F.Done;
  Evil.Free;
end;

{ Where in the list the disrupter is, whom it removes (0 is itself), what is
  observed each time, and what the four have at the end }
procedure Disrupt(Position, Doomed, X, Y, WA, WB, WC, WD: LongInt);
var List: TFooList; F: TFour; Evil: TDisrupter; All: array[1..4] of TAdder; I: LongInt;
begin
  List := TFooList.Create;
  F.Make;
  All[1] := F.A;
  All[2] := F.B;
  All[3] := F.C;
  All[4] := F.D;
  Evil := TDisrupter.Create(List, nil, Doomed = 0);
  { 0 is for itself, as Create was told }
  if Doomed > 0 then Evil.Doomed := All[Doomed];
  for I := 1 to 5 do
  begin
    if I = Position then List.AddObserver(Evil);
    if I <= 4 then List.AddObserver(All[I]);
  end;
  ObserveAll(List, X);
  ObserveAll(List, Y);
  F.Check(WA, WB, WC, WD);
  List.Free;
  F.Done;
  Evil.Free;
end;

{ the one before it, which was told already the first time }
procedure DisruptBefore;
begin
  Disrupt(3, 2, 10, 10, 20, -10, 20, -20);
end;

procedure StdIteratorRemoveItself;
begin
  Disrupt(3, 0, 1, 10, 11, -11, 11, -11);
end;

procedure StdIteratorRemoveBefore;
begin
  Disrupt(3, 2, 1, 10, 11, -1, 11, -11);
end;

procedure StdIteratorRemoveAfter;
begin
  Disrupt(3, 3, 1, 10, 11, -11, 0, -11);
end;

procedure StdIteratorRemoveAfterFront;
begin
  Disrupt(2, 1, 1, 10, 1, -11, 11, -11);
end;

procedure StdIteratorRemoveBeforeBack;
begin
  Disrupt(4, 4, 1, 10, 11, -11, 11, 0);
end;

procedure StdIteratorRemoveFront;
begin
  Disrupt(1, 0, 1, 10, 11, -11, 11, -11);
end;

procedure StdIteratorRemoveBack;
begin
  Disrupt(5, 0, 1, 10, 11, -11, 11, -11);
end;

{ with this policy those that are added during the loop must wait for the next
  one }
procedure Existing;
var List: TFooList; F: TFour; B: TAddInObserve;
begin
  List := TFooList.Create(TObserverListPolicy.ExistingOnly);
  F.Make;
  B := TAddInObserve.Create;
  B.List := List;
  B.ToAdd := F.C;
  List.AddObserver(F.A);
  List.AddObserver(B);
  ObserveAll(List, 1);
  EXPECT_TRUE(B.ToAdd = nil);
  { was added, but not told }
  EXPECT_EQ(0, F.C.Total);
  ObserveAll(List, 1);
  EXPECT_EQ(1, F.C.Total);
  List.Free;
  F.Done;
  B.Free;
end;

{ the new one is told at once, or only the next time }
procedure ClearNotify(Policy: TObserverListPolicy; Wanted: LongInt);
var List: TFooList; A: TAddInClearObserve;
begin
  List := TFooList.Create(Policy);
  A := TAddInClearObserve.Create;
  A.List := List;
  A.Adder := TAdder.Create(1);
  List.AddObserver(A);
  ObserveAll(List, 1);
  EXPECT_TRUE(A.Added);
  EXPECT_EQ(Wanted, A.Adder.Total);
  List.Free;
  A.Free;
end;

procedure ClearNotifyAll;
begin
  ClearNotify(TObserverListPolicy.All, 1);
end;

procedure ClearNotifyExistingOnly;
begin
  ClearNotify(TObserverListPolicy.ExistingOnly, 0);
end;

{ the loop has to notice that its list is gone }
procedure IteratorOutlivesList;
var List: TFooList; A: TListDestructor;
begin
  List := TFooList.Create;
  A := TListDestructor.Create;
  A.List := List;
  List.AddObserver(A);
  { there is no list any more when the loop goes on }
  ObserveAll(List, 0);
  EXPECT_TRUE(A.List = nil);
  A.Free;
end;

{ all four are told once }
procedure BasicStdIterator;
var List: TFooList; F: TFour;
begin
  List := TFooList.Create;
  ObserveAll(List, 10);
  F.Make;
  List.AddObserver(F.A);
  List.AddObserver(F.B);
  List.AddObserver(F.C);
  List.AddObserver(F.D);
  ObserveAll(List, 1);
  F.Check(1, -1, 1, -1);
  List.Free;
  F.Done;
end;

{ a loop within a loop, for a list that allows it }
procedure NestedLoop;
var List: TFooList; F: TFour; Evil: TDisrupter; O: TFoo;
begin
  List := TFooList.Create(TObserverListPolicy.All, True);
  F.Make;
  Evil := TDisrupter.Create(List, nil, True);
  List.AddObserver(Evil);
  List.AddObserver(F.A);
  List.AddObserver(F.B);
  List.AddObserver(F.C);
  List.AddObserver(F.D);
  for O in List do
  begin
    O.Observe(10);
    ObserveAll(List, 1);
  end;
  { once 10, and 1 for each of the five outer rounds }
  F.Check(15, -15, 15, -15);
  List.Free;
  F.Done;
  Evil.Free;
end;

{ two disrupters remove themselves; the list is not compact in the inner loop }
procedure NotCompact(AddLater: Boolean; WA, WB: LongInt);
var List: TFooList; F: TFour; Evil1, Evil2: TDisrupter; O: TFoo;
begin
  List := TFooList.Create(TObserverListPolicy.All, True);
  F.Make;
  Evil2 := TDisrupter.Create(List, nil, True);
  Evil1 := TDisrupter.Create(List, Evil2, True);
  List.AddObserver(Evil1);
  List.AddObserver(Evil2);
  if not AddLater then
  begin
    List.AddObserver(F.A);
    List.AddObserver(F.B);
  end;
  for O in List do
  begin
    O.Observe(10);
    ObserveAll(List, 1);
    { the list is empty at this moment }
    if AddLater then
    begin
      List.AddObserver(F.A);
      List.AddObserver(F.B);
      AddLater := False;
    end;
  end;
  F.Check(WA, WB, 0, 0);
  List.Free;
  F.Done;
  Evil1.Free;
  Evil2.Free;
end;

procedure NonCompactList;
begin
  NotCompact(False, 13, -13);
end;

procedure BecomesEmptyThanNonEmpty;
begin
  NotCompact(True, 12, -12);
end;

{ the last one adds another, which is still told }
procedure AddObserverInTheLastObserve;
var List: TFooList; A: TAddInObserve; B: TAdder;
begin
  List := TFooList.Create;
  A := TAddInObserve.Create;
  B := TAdder.Create(-1);
  A.List := List;
  A.ToAdd := B;
  List.AddObserver(A);
  ObserveAll(List, 10);
  EXPECT_EQ(-10, B.Total);
  List.Free;
  A.Free;
  B.Free;
end;

{ a loop within a loop is a mistake, unless the list allows it }
procedure NonReentrantObserverList;
var List: TFooList; A: TAdder;

  procedure Nested;
  var O: TFoo;
  begin
    for O in List do ObserveAll(List, 1);
  end;

begin
  List := TFooList.Create;
  A := TAdder.Create(1);
  List.AddObserver(A);
  EXPECT_CHECK_DEATH(Nested);
  EXPECT_EQ(0, A.Total);
  A.Free;
end;

{ this one allows it }
procedure ReentrantObserverList;
var List: TFooList; A: TAdder; O: TFoo;
begin
  List := TFooList.Create(TObserverListPolicy.All, True);
  A := TAdder.Create(1);
  List.AddObserver(A);
  for O in List do ObserveAll(List, 1);
  EXPECT_EQ(1, A.Total);
  List.Free;
  A.Free;
end;

{ or only this one loop may do it }
procedure GetReentrantRange;
var List: TFooList; A: TAdder; O, P: TFoo;
begin
  List := TFooList.Create;
  A := TAdder.Create(1);
  List.AddObserver(A);
  for O in List do
    for P in List.Reentrant do P.Observe(1);
  EXPECT_EQ(1, A.Total);
  List.Free;
  A.Free;
end;

procedure RegisterTests;
begin
  TEST('ObserverListTest', 'BasicTest', BasicTest);
  TEST('ObserverListTest', 'CompactsWhenNoActiveIterator', CompactsWhenNoActiveIterator);
  TEST('ObserverListTest', 'DisruptSelf', DisruptSelf);
  TEST('ObserverListTest', 'DisruptBefore', DisruptBefore);
  TEST('ObserverListTest', 'Existing', Existing);
  TEST('ObserverListTest', 'ClearNotifyAll', ClearNotifyAll);
  TEST('ObserverListTest', 'ClearNotifyExistingOnly', ClearNotifyExistingOnly);
  TEST('ObserverListTest', 'IteratorOutlivesList', IteratorOutlivesList);
  TEST('ObserverListTest', 'BasicStdIterator', BasicStdIterator);
  TEST('ObserverListTest', 'StdIteratorRemoveItself', StdIteratorRemoveItself);
  TEST('ObserverListTest', 'StdIteratorRemoveBefore', StdIteratorRemoveBefore);
  TEST('ObserverListTest', 'StdIteratorRemoveAfter', StdIteratorRemoveAfter);
  TEST('ObserverListTest', 'StdIteratorRemoveAfterFront', StdIteratorRemoveAfterFront);
  TEST('ObserverListTest', 'StdIteratorRemoveBeforeBack', StdIteratorRemoveBeforeBack);
  TEST('ObserverListTest', 'StdIteratorRemoveFront', StdIteratorRemoveFront);
  TEST('ObserverListTest', 'StdIteratorRemoveBack', StdIteratorRemoveBack);
  TEST('ObserverListTest', 'NestedLoop', NestedLoop);
  TEST('ObserverListTest', 'NonCompactList', NonCompactList);
  TEST('ObserverListTest', 'BecomesEmptyThanNonEmpty', BecomesEmptyThanNonEmpty);
  TEST('ObserverListTest', 'AddObserverInTheLastObserve', AddObserverInTheLastObserve);
  TEST('ObserverListTest', 'NonReentrantObserverList', NonReentrantObserverList);
  TEST('ObserverListTest', 'ReentrantObserverList', ReentrantObserverList);
  TEST('ObserverListTest', 'GetReentrantRange', GetReentrantRange);
end;

end.
