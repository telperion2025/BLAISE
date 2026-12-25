{ base.functional.callback - procedures to be called later. Stands for
  base/functional/callback.h, bind.h, callback_helpers.h, base/barrier_closure.h
  and base/cancelable_callback.h, Chromium 150.0.7871.323. Copyright 2012 The
  Chromium Authors; Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE.

  What is different here: Pascal has this in the language, as references to
  procedures. A procedure, a method, and one without a name that is written
  where it is needed can all be given to them. So there is no Bind:

    BindOnce(&TThing::Load, Unretained(this), Url)
    procedure begin Load(Url) end

  It keeps the variables themselves that it uses, not what they were, until the
  last reference to it is gone. A variable of a loop has to be given to a
  function that makes the procedure, or all of them see its last value.

  A callback that is run once is not another kind. To make sure, use RunOnce,
  which forgets it before it is called. }
unit base.functional.callback;

{$mode delphi}{$H+}{$modeswitch functionreferences}{$modeswitch anonymousfunctions}

interface

uses base.memory.weak_ptr;

type
  TClosure = reference to procedure;
  TCallback<A> = reference to procedure(Arg: A);
  TCallback<A, B> = reference to procedure(Arg1: A; Arg2: B);
  TCallback<A, B, C> = reference to procedure(Arg1: A; Arg2: B; Arg3: C);
  { with a result }
  TGetter<R> = reference to function: R;
  TFunction<A, R> = reference to function(Arg: A): R;

  { calls it at the end of the procedure that has this variable }
  TScopedClosureRunner = record
  private
    FClosure: TClosure;
    class operator Finalize(var X: TScopedClosureRunner);
    class operator Copy(constref Source: TScopedClosureRunner; var Dest: TScopedClosureRunner);
  public
    { instead of the one there is, which is not called }
    procedure ReplaceClosure(const Closure: TClosure);
    procedure RunAndReset;
    { gives it away; it is not called }
    function Release: TClosure;
    function HasClosure: Boolean; inline;
    procedure MoveFrom(var Other: TScopedClosureRunner);
  end;

  { hands out callbacks that do nothing any more once it is cancelled or freed }
  TCancelableClosure = class
  private
    FFactory: TWeakPtrFactory;
    FClosure: TClosure;
    function GetCallback: TClosure;
  public
    constructor Create(const Closure: TClosure);
    procedure Cancel;
    function IsCancelled: Boolean;
    { cancels what there is, and begins again with another }
    procedure Reset(const Closure: TClosure);
    property Callback: TClosure read GetCallback;
  end;

{ calls it, after setting it to nil. It must be there }
procedure RunOnce(var Closure: TClosure);
{ only calls it while the object is there: BindWeak(FFactory.GetRef, Load) }
function BindWeak(const Ref: TWeakReference; const Closure: TClosure): TClosure;
{ both, one after the other }
function ThenRun(const First, Second: TClosure): TClosure;
function DoNothing: TClosure;
{ Calls Done when what it returns has been called NumClosures times. With 0 it
  is called at once }
function BarrierClosure(NumClosures: SizeInt; const Done: TClosure): TClosure;

implementation

uses base.strings.string_view;

procedure RunOnce(var Closure: TClosure);
var C: TClosure;
begin
  C := Closure;
  Closure := nil;
  CHECK(Assigned(C));
  C();
end;

function BindWeak(const Ref: TWeakReference; const Closure: TClosure): TClosure;
var R: TWeakReference; C: TClosure;
begin
  R := Ref;
  C := Closure;
  Result := procedure
    begin
      if R.IsValid then C();
    end;
end;

function ThenRun(const First, Second: TClosure): TClosure;
var A, B: TClosure;
begin
  CHECK(Assigned(First) and Assigned(Second));
  A := First;
  B := Second;
  Result := procedure
    begin
      A();
      B();
    end;
end;

function DoNothing: TClosure;
begin
  Result := procedure
    begin
    end;
end;

function BarrierClosure(NumClosures: SizeInt; const Done: TClosure): TClosure;
var Left: SizeInt; D: TClosure;
begin
  CHECK(NumClosures >= 0);
  D := Done;
  Left := NumClosures;
  if Left = 0 then RunOnce(D);
  Result := procedure
    begin
      CHECK(Left <> 0);
      if InterlockedDecrement64(Left) = 0 then RunOnce(D);
    end;
end;

{ --------------------------------------------- TScopedClosureRunner --- }

class operator TScopedClosureRunner.Finalize(var X: TScopedClosureRunner);
begin
  X.RunAndReset;
end;

class operator TScopedClosureRunner.Copy(constref Source: TScopedClosureRunner; var Dest: TScopedClosureRunner);
begin
  { two would call it twice }
  RunError(204);
end;

procedure TScopedClosureRunner.ReplaceClosure(const Closure: TClosure);
begin
  FClosure := Closure;
end;

procedure TScopedClosureRunner.RunAndReset;
begin
  if Assigned(FClosure) then RunOnce(FClosure);
end;

function TScopedClosureRunner.Release: TClosure;
begin
  Result := FClosure;
  FClosure := nil;
end;

function TScopedClosureRunner.HasClosure: Boolean;
begin
  Result := Assigned(FClosure);
end;

procedure TScopedClosureRunner.MoveFrom(var Other: TScopedClosureRunner);
begin
  RunAndReset;
  FClosure := Other.Release;
end;

{ ----------------------------------------------- TCancelableClosure --- }

constructor TCancelableClosure.Create(const Closure: TClosure);
begin
  inherited Create;
  FClosure := Closure;
end;

procedure TCancelableClosure.Cancel;
begin
  FFactory.InvalidateWeakPtrs;
  FClosure := nil;
end;

function TCancelableClosure.IsCancelled: Boolean;
begin
  Result := not Assigned(FClosure);
end;

procedure TCancelableClosure.Reset(const Closure: TClosure);
begin
  CHECK(Assigned(Closure));
  Cancel;
  FClosure := Closure;
end;

function TCancelableClosure.GetCallback: TClosure;
begin
  if IsCancelled then Result := nil
  else Result := BindWeak(FFactory.GetRef, FClosure);
end;

end.
