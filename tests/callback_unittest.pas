{ callback_unittest - tests of base.functional.callback. Ported from
  base/functional/callback_unittest.cc and callback_helpers_unittest.cc,
  base/cancelable_callback_unittest.cc and base/barrier_closure_unittest.cc,
  Chromium 150.0.7871.323. Copyright 2011 The Chromium Authors; Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is not here, since anonymous procedures take the place of Bind:
  - The other tests of callback_unittest.cc and callback_helpers_unittest.cc:
    they are about types, moving, IgnoreArgs, SplitOnceCallback and the like.
  - MoveOnlyType. }
unit callback_unittest;

{$mode delphi}{$H+}{$modeswitch functionreferences}{$modeswitch anonymousfunctions}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses base.memory.weak_ptr, base.functional.callback, blaise.testing;

type
  { sets a variable when it is freed }
  TDestructionIndicator = class(TInterfacedObject)
    Destructed: PBoolean;
    destructor Destroy; override;
  end;

  TCounter = class
    Factory: TWeakPtrFactory;
    Count: LongInt;
    procedure Increment;
  end;

  PLongInt = ^LongInt;

destructor TDestructionIndicator.Destroy;
begin
  Destructed^ := True;
  inherited;
end;

procedure TCounter.Increment;
begin
  Inc(Count);
end;

{ adds N to Count^ }
function Increment(Count: PLongInt; N: LongInt = 1): TClosure;
begin
  Result := procedure begin Inc(Count^, N); end;
end;

{ it has an object, which is freed with it }
function Owning(Destructed: PBoolean): TClosure;
var Owned: IInterface; Indicator: TDestructionIndicator;
begin
  Destructed^ := False;
  Indicator := TDestructionIndicator.Create;
  Indicator.Destructed := Destructed;
  Owned := Indicator;
  Result :=
    procedure
    begin
      EXPECT_TRUE(Owned <> nil);
    end;
end;

{ --------------------------------------------------------- callbacks --- }

{ a callback that may be called only once is empty afterwards }
procedure TestRunOnce;
var Count: LongInt; Closure: TClosure;

  procedure Again;
  begin
    RunOnce(Closure);
  end;

begin
  Count := 0;
  Closure := Increment(@Count);
  RunOnce(Closure);
  EXPECT_EQ(1, Count);
  EXPECT_FALSE(Assigned(Closure));
  { there is nothing to call any more }
  EXPECT_CHECK_DEATH(Again);
end;

{ one after the other, of which the first belongs to an object that may be
  gone }
procedure ThenAfterWeakPtr;
var Counter: TCounter; Count: LongInt; Chain: TClosure;
begin
  Count := 0;
  Counter := TCounter.Create;
  Chain := ThenRun(BindWeak(Counter.Factory.GetRef, Counter.Increment), Increment(@Count));
  Chain();
  EXPECT_EQ(1, Counter.Count);
  EXPECT_EQ(1, Count);
  { the second is still called when the object of the first is gone }
  Counter.Free;
  Chain();
  EXPECT_EQ(2, Count);
end;

{ ----------------------------------------------- ScopedClosureRunner --- }

{ an empty one has nothing to do }
procedure ScopedClosureRunnerHasClosure;
var Runner1, Runner2: TScopedClosureRunner;
begin
  EXPECT_FALSE(Runner1.HasClosure);
  Runner2.ReplaceClosure(DoNothing);
  EXPECT_TRUE(Runner2.HasClosure);
end;

{ it is called when the variable ends, whatever the reason }
procedure ScopedClosureRunnerExitScope;
var RunCount: LongInt;

  procedure Scope;
  var Runner: TScopedClosureRunner;
  begin
    Runner.ReplaceClosure(Increment(@RunCount));
    EXPECT_EQ(0, RunCount);
  end;

begin
  RunCount := 0;
  Scope;
  EXPECT_EQ(1, RunCount);
end;

{ it can be taken out, and is then not called by itself }
procedure ScopedClosureRunnerRelease;
var RunCount: LongInt; C: TClosure;

  procedure Scope;
  var Runner: TScopedClosureRunner;
  begin
    Runner.ReplaceClosure(Increment(@RunCount));
    C := Runner.Release;
    EXPECT_EQ(0, RunCount);
  end;

begin
  RunCount := 0;
  Scope;
  EXPECT_EQ(0, RunCount);
  C();
  EXPECT_EQ(1, RunCount);
end;

{ the one that is replaced is never called }
procedure ScopedClosureRunnerReplaceClosure;
var RunCount1, RunCount2: LongInt;

  procedure Scope;
  var Runner: TScopedClosureRunner;
  begin
    Runner.ReplaceClosure(Increment(@RunCount1));
    Runner.ReplaceClosure(Increment(@RunCount2));
    EXPECT_EQ(0, RunCount1);
    EXPECT_EQ(0, RunCount2);
  end;

begin
  RunCount1 := 0;
  RunCount2 := 0;
  Scope;
  EXPECT_EQ(0, RunCount1);
  EXPECT_EQ(1, RunCount2);
end;

{ and RunAndResetNull }
procedure ScopedClosureRunnerRunAndResetNonNull;
var RunCount: LongInt;

  procedure Scope;
  var Runner: TScopedClosureRunner;
  begin
    Runner.RunAndReset;
    Runner.ReplaceClosure(Increment(@RunCount));
    EXPECT_EQ(0, RunCount);
    Runner.RunAndReset;
    EXPECT_EQ(1, RunCount);
  end;

begin
  RunCount := 0;
  Scope;
  EXPECT_EQ(1, RunCount);
end;

{ one takes over what the other had to do }
procedure ScopedClosureRunnerMoveAssignment;
var RunCount1, RunCount2: LongInt;

  procedure Inner(var Runner: TScopedClosureRunner);
  var Runner2: TScopedClosureRunner;
  begin
    Runner2.ReplaceClosure(Increment(@RunCount2));
    { its own one is called now, and the other later }
    Runner.MoveFrom(Runner2);
    EXPECT_EQ(1, RunCount1);
    EXPECT_EQ(0, RunCount2);
  end;

  procedure Outer;
  var Runner: TScopedClosureRunner;
  begin
    Runner.ReplaceClosure(Increment(@RunCount1));
    { the inner one is gone, and has called nothing }
    Inner(Runner);
    EXPECT_EQ(1, RunCount1);
    EXPECT_EQ(0, RunCount2);
  end;

begin
  RunCount1 := 0;
  RunCount2 := 0;
  Outer;
  EXPECT_EQ(1, RunCount1);
  EXPECT_EQ(1, RunCount2);
end;

{ ------------------------------------------------- CancelableClosure --- }

{ a callback that somebody else has can be made to do nothing }
procedure Cancel;
var Count: LongInt; Cancelable: TCancelableClosure; Callback: TClosure;
begin
  Count := 0;
  Cancelable := TCancelableClosure.Create(Increment(@Count));
  Callback := Cancelable.Callback;
  Callback();
  EXPECT_EQ(1, Count);
  Callback();
  EXPECT_EQ(2, Count);
  Cancelable.Cancel;
  Callback();
  EXPECT_EQ(2, Count);
  Cancelable.Free;
end;

{ all callbacks that were given out, and those that are asked for later }
procedure MultipleCancel;
var Count: LongInt; Cancelable: TCancelableClosure; Callback1, Callback2, Callback3: TClosure;
begin
  Count := 0;
  Cancelable := TCancelableClosure.Create(Increment(@Count));
  Callback1 := Cancelable.Callback;
  Callback2 := Cancelable.Callback;
  Cancelable.Cancel;
  Callback1();
  Callback2();
  EXPECT_EQ(0, Count);
  Cancelable.Cancel;
  Callback3 := Cancelable.Callback;
  EXPECT_FALSE(Assigned(Callback3));
  Cancelable.Free;
end;

{ when the object is gone, its callbacks do nothing }
procedure CallbackCanceledOnDestruction;
var Count: LongInt; Cancelable: TCancelableClosure; Callback: TClosure;
begin
  Count := 0;
  Cancelable := TCancelableClosure.Create(Increment(@Count));
  Callback := Cancelable.Callback;
  Callback();
  EXPECT_EQ(1, Count);
  Cancelable.Free;
  Callback();
  EXPECT_EQ(1, Count);
end;

{ what belongs to the callback is freed at once, not only at the end }
procedure CancelDropsCallback;
var Cancelable: TCancelableClosure; Destructed: Boolean;

  { what it is made from is let go of at the end of this }
  procedure Make;
  begin
    Cancelable := TCancelableClosure.Create(Owning(@Destructed));
  end;

begin
  Make;
  EXPECT_FALSE(Cancelable.IsCancelled);
  EXPECT_FALSE(Destructed);
  Cancelable.Cancel;
  EXPECT_TRUE(Cancelable.IsCancelled);
  EXPECT_TRUE(Destructed);
  Cancelable.Free;
end;

{ another callback takes its place }
procedure Reset;
var Count: LongInt; Cancelable: TCancelableClosure; Callback, Callback2: TClosure;
begin
  Count := 0;
  Cancelable := TCancelableClosure.Create(Increment(@Count));
  Callback := Cancelable.Callback;
  Callback();
  Callback();
  EXPECT_EQ(2, Count);
  Cancelable.Reset(Increment(@Count, 3));
  EXPECT_FALSE(Cancelable.IsCancelled);
  { the old one is there, but does nothing }
  Callback();
  EXPECT_EQ(2, Count);
  Callback2 := Cancelable.Callback;
  Callback2();
  EXPECT_EQ(5, Count);
  Cancelable.Free;
end;

{ without a callback it counts as cancelled }
procedure IsNull;
var Count: LongInt; Cancelable: TCancelableClosure;
begin
  Count := 0;
  Cancelable := TCancelableClosure.Create(nil);
  EXPECT_TRUE(Cancelable.IsCancelled);
  Cancelable.Reset(Increment(@Count));
  EXPECT_FALSE(Cancelable.IsCancelled);
  Cancelable.Cancel;
  EXPECT_TRUE(Cancelable.IsCancelled);
  Cancelable.Free;
end;

{ ---------------------------------------------------- BarrierClosure --- }

{ none to wait for: it is called at once }
procedure RunImmediatelyForZeroClosures;
var Count: LongInt; Barrier: TClosure;

  procedure Call;
  begin
    Barrier();
  end;

begin
  Count := 0;
  Barrier := BarrierClosure(0, Increment(@Count));
  EXPECT_EQ(1, Count);
  { ChecksIfCalledForZeroClosures }
  EXPECT_TRUE(Assigned(Barrier));
  EXPECT_CHECK_DEATH(Call);
end;

{ only the last of them calls it }
procedure RunAfterNumClosures;
var Count: LongInt; Barrier: TClosure;
begin
  Count := 0;
  Barrier := BarrierClosure(2, Increment(@Count));
  EXPECT_EQ(0, Count);
  Barrier();
  EXPECT_EQ(0, Count);
  Barrier();
  EXPECT_EQ(1, Count);
end;

{ what is called at the end is let go of as soon as it was called }
procedure ReleasesDoneClosureWhenDone;
var Destructed: Boolean; Barrier: TClosure;

  procedure Make;
  begin
    Barrier := BarrierClosure(1, Owning(@Destructed));
  end;

begin
  Make;
  EXPECT_FALSE(Destructed);
  Barrier();
  EXPECT_TRUE(Destructed);
end;

var
  KeptBarrier: TClosure;

procedure DropBarrier;
begin
  KeptBarrier := nil;
end;

{ what is called at the end frees the barrier that calls it }
procedure KeepingClosureAliveUntilDone;
begin
  KeptBarrier := BarrierClosure(1, DropBarrier);
  KeptBarrier();
  EXPECT_FALSE(Assigned(KeptBarrier));
end;

procedure RegisterTests;
begin
  TEST('CallbackTest', 'RunOnce', TestRunOnce);
  TEST('CallbackTest', 'ThenAfterWeakPtr', ThenAfterWeakPtr);
  TEST('CallbackHelpersTest', 'ScopedClosureRunnerHasClosure', ScopedClosureRunnerHasClosure);
  TEST('CallbackHelpersTest', 'ScopedClosureRunnerExitScope', ScopedClosureRunnerExitScope);
  TEST('CallbackHelpersTest', 'ScopedClosureRunnerRelease', ScopedClosureRunnerRelease);
  TEST('CallbackHelpersTest', 'ScopedClosureRunnerReplaceClosure', ScopedClosureRunnerReplaceClosure);
  TEST('CallbackHelpersTest', 'ScopedClosureRunnerRunAndResetNonNull', ScopedClosureRunnerRunAndResetNonNull);
  TEST('CallbackHelpersTest', 'ScopedClosureRunnerMoveAssignment', ScopedClosureRunnerMoveAssignment);
  TEST('CancelableCallbackTest', 'Cancel', Cancel);
  TEST('CancelableCallbackTest', 'MultipleCancel', MultipleCancel);
  TEST('CancelableCallbackTest', 'CallbackCanceledOnDestruction', CallbackCanceledOnDestruction);
  TEST('CancelableCallbackTest', 'CancelDropsCallback', CancelDropsCallback);
  TEST('CancelableCallbackTest', 'Reset', Reset);
  TEST('CancelableCallbackTest', 'IsNull', IsNull);
  TEST('BarrierClosureTest', 'RunImmediatelyForZeroClosures', RunImmediatelyForZeroClosures);
  TEST('BarrierClosureTest', 'RunAfterNumClosures', RunAfterNumClosures);
  TEST('BarrierClosureTest', 'ReleasesDoneClosureWhenDone', ReleasesDoneClosureWhenDone);
  TEST('BarrierClosureTest', 'KeepingClosureAliveUntilDone', KeepingClosureAliveUntilDone);
end;

end.
