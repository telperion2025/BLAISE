{ base.run_loop - does what is in the queue, until it is told to stop. Ported
  from base/run_loop.h and .cc, Chromium 150.0.7871.323. Copyright 2012 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE.

    Loop := TRunLoop.Create;
    Loader.Start(Loop.QuitClosure);
    Loop.Run;
    Loop.Free;

  What is different here: no threads yet, so Quit is always called from within
  the loop's own thread; and no timeouts, which are for tests. }
unit base.run_loop;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses base.functional.callback, base.memory.weak_ptr, base.observer_list;

type
  TRunLoop = class;

  { of loops within a task of another loop }
  TNestingObserver = class
    procedure OnBeginNestedRunLoop; virtual; abstract;
    procedure OnExitNestedRunLoop; virtual;
  end;

  { has the queue, and does the work for all loops: there is one }
  TRunLoopDelegate = class
  private
    FLoops: array of TRunLoop;
    FObservers: TObserverList<TNestingObserver>;
    FBound: Boolean;
  protected
    { is the innermost loop to end now that there is nothing to do? }
    function ShouldQuitWhenIdle: Boolean;
    { until Quit; without tasks if they are not allowed }
    procedure Run(TasksAllowed: Boolean); virtual; abstract;
    { ends the Run that was begun last, after the task that is running }
    procedure Quit; virtual; abstract;
  public
    constructor Create;
    destructor Destroy; override;
  end;

  TRunLoopType = (
    { within a task it does no other tasks, only what the system wants }
    Default,
    { within a task it does others as well. The task that begins it must be
      prepared for anything to have happened after it }
    NestableTasksAllowed);

  TRunLoop = class
  private
    FDelegate: TRunLoopDelegate;
    FType: TRunLoopType;
    FRunCalled, FRunning, FQuitCalled, FQuitWhenIdle, FQuitWhenIdleCalled: Boolean;
    FFactory: TWeakPtrFactory;
    function BeforeRun: Boolean;
    procedure AfterRun;
  public
    { There must be a delegate, such as TSingleThreadTaskExecutor }
    constructor Create(Kind: TRunLoopType = TRunLoopType.Default);
    destructor Destroy; override;
    { until Quit. Only once }
    procedure Run;
    { Until there is nothing to do right now. May be called again, as long as
      neither Quit nor QuitWhenIdle was }
    procedure RunUntilIdle;
    procedure Quit;
    procedure QuitWhenIdle;
    { these do nothing once the loop is freed }
    function QuitClosure: TClosure;
    function QuitWhenIdleClosure: TClosure;
    function AnyQuitCalled: Boolean;
    property Running: Boolean read FRunning;
  end;

{ is there any loop, or one within a task of another? }
function IsRunLoopRunning: Boolean;
function IsRunLoopNested: Boolean;
procedure RegisterRunLoopDelegate(Delegate: TRunLoopDelegate);
procedure AddNestingObserver(Observer: TNestingObserver);
procedure RemoveNestingObserver(Observer: TNestingObserver);

implementation

uses base.strings.string_view;

var
  TheDelegate: TRunLoopDelegate = nil;

procedure TNestingObserver.OnExitNestedRunLoop;
begin
end;

{ ------------------------------------------------ TRunLoopDelegate --- }

constructor TRunLoopDelegate.Create;
begin
  inherited Create;
  FObservers := TObserverList<TNestingObserver>.Create;
end;

destructor TRunLoopDelegate.Destroy;
begin
  CHECK(Length(FLoops) = 0);
  if FBound then TheDelegate := nil;
  FObservers.Free;
  inherited;
end;

function TRunLoopDelegate.ShouldQuitWhenIdle: Boolean;
begin
  Result := FLoops[High(FLoops)].FQuitWhenIdle;
end;

procedure RegisterRunLoopDelegate(Delegate: TRunLoopDelegate);
begin
  CHECK((TheDelegate = nil) and not Delegate.FBound);
  TheDelegate := Delegate;
  Delegate.FBound := True;
end;

function IsRunLoopRunning: Boolean;
begin
  Result := (TheDelegate <> nil) and (TheDelegate.FLoops <> nil);
end;

function IsRunLoopNested: Boolean;
begin
  Result := (TheDelegate <> nil) and (Length(TheDelegate.FLoops) > 1);
end;

procedure AddNestingObserver(Observer: TNestingObserver);
begin
  CHECK(TheDelegate <> nil);
  TheDelegate.FObservers.AddObserver(Observer);
end;

procedure RemoveNestingObserver(Observer: TNestingObserver);
begin
  CHECK(TheDelegate <> nil);
  TheDelegate.FObservers.RemoveObserver(Observer);
end;

{ -------------------------------------------------------- TRunLoop --- }

constructor TRunLoop.Create(Kind: TRunLoopType);
begin
  inherited Create;
  CHECK(TheDelegate <> nil);
  FDelegate := TheDelegate;
  FType := Kind;
end;

destructor TRunLoop.Destroy;
begin
  CHECK(not FRunning);
  inherited;
end;

function TRunLoop.BeforeRun: Boolean;
var N: SizeInt; Observer: TNestingObserver;
begin
  CHECK(not FRunCalled);
  FRunCalled := True;
  { it was quit before it began }
  if FQuitCalled then Exit(False);
  N := Length(FDelegate.FLoops);
  SetLength(FDelegate.FLoops, N + 1);
  FDelegate.FLoops[N] := Self;
  if N > 0 then
    for Observer in FDelegate.FObservers do Observer.OnBeginNestedRunLoop;
  FRunning := True;
  Result := True;
end;

procedure TRunLoop.AfterRun;
var N: SizeInt; Observer: TNestingObserver;
begin
  FRunning := False;
  N := High(FDelegate.FLoops);
  CHECK(FDelegate.FLoops[N] = Self);
  SetLength(FDelegate.FLoops, N);
  if N = 0 then Exit;
  for Observer in FDelegate.FObservers do Observer.OnExitNestedRunLoop;
  { the outer one was told to end while this one ran }
  if FDelegate.FLoops[N - 1].FQuitCalled then FDelegate.Quit;
end;

procedure TRunLoop.Run;
begin
  if not BeforeRun then Exit;
  try
    FDelegate.Run((Length(FDelegate.FLoops) = 1) or (FType = TRunLoopType.NestableTasksAllowed));
  finally
    AfterRun;
  end;
end;

procedure TRunLoop.RunUntilIdle;
begin
  FQuitWhenIdle := True;
  Run;
  if AnyQuitCalled then Exit;
  FQuitWhenIdle := False;
  FRunCalled := False;
end;

procedure TRunLoop.Quit;
begin
  FQuitCalled := True;
  { if there is one within it, that must end first }
  if FRunning and (FDelegate.FLoops[High(FDelegate.FLoops)] = Self) then FDelegate.Quit;
end;

procedure TRunLoop.QuitWhenIdle;
begin
  FQuitWhenIdle := True;
  FQuitWhenIdleCalled := True;
end;

function TRunLoop.QuitClosure: TClosure;
begin
  Result := BindWeak(FFactory.GetRef, Quit);
end;

function TRunLoop.QuitWhenIdleClosure: TClosure;
begin
  Result := BindWeak(FFactory.GetRef, QuitWhenIdle);
end;

function TRunLoop.AnyQuitCalled: Boolean;
begin
  Result := FQuitCalled or FQuitWhenIdleCalled;
end;

end.
