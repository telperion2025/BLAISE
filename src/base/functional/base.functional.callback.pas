{ base.functional.callback - procedures to be called later. Stands for
  base/functional/callback.h, bind.h, callback_helpers.h, base/barrier_closure.h
  and base/cancelable_callback.h, Chromium 150.0.7871.323. Copyright 2012 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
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

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch functionreferences}{$modeswitch anonymousfunctions}

interface

uses base.memory.weak_ptr;

type
  { with nothing given to it, and no result }
  TClosure = reference to procedure;
  { what is given to it has the kinds A, B and C }
  TCallback<A> = reference to procedure(Arg: A);
  TCallback<A, B> = reference to procedure(Arg1: A; Arg2: B);
  TCallback<A, B, C> = reference to procedure(Arg1: A; Arg2: B; Arg3: C);
  { with a result }
  TGetter<R> = reference to function: R;
  TFunction<A, R> = reference to function(Arg: A): R;

  { calls it at the end of the procedure that has this variable }
  TScopedClosureRunner = record
  private
    { what is to be called, or nil }
    FClosure: TClosure;
    { at the end of the variable it is called; that there are two of it is not
      allowed }
    class operator Finalize(var X: TScopedClosureRunner);
    class operator Copy(constref Source: TScopedClosureRunner; var Dest: TScopedClosureRunner);
  public
    { instead of the one there is, which is not called }
    procedure ReplaceClosure(const Closure: TClosure);
    { calls it now, and not at the end }
    procedure RunAndReset;
    { gives it away; it is not called }
    function Release: TClosure;
    { is there still something to call? }
    function HasClosure: Boolean; inline;
    { what this one has is called now, and then it takes what Other has }
    procedure MoveFrom(var Other: TScopedClosureRunner);
  end;

  { hands out callbacks that do nothing any more once it is cancelled or freed }
  TCancelableClosure = class
  private
    { without it, the callbacks that were handed out do nothing }
    FFactory: TWeakPtrFactory;
    FClosure: TClosure;
    { a new callback for each time that it is asked for; nil once it is
      cancelled }
    function GetCallback: TClosure;
  public
    constructor Create(const Closure: TClosure);
    { also frees what the closure keeps alive }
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
{ for where a callback is needed, but nothing is to happen }
function DoNothing: TClosure;
{ Calls Done when what it returns has been called NumClosures times. With 0 it
  is called at once }
function BarrierClosure(NumClosures: SizeInt; const Done: TClosure): TClosure;

implementation

uses base.strings.string_view;

procedure RunOnce(var Closure: TClosure);
var C: TClosure;
begin
  { out of the variable before the call: Closure may itself free the object that
    the variable is in, or set the variable again }
  C := Closure;
  Closure := nil;
  { calling nothing is a mistake of the caller }
  CHECK(Assigned(C));
  C();
end;

function BindWeak(const Ref: TWeakReference; const Closure: TClosure): TClosure;
var R: TWeakReference; C: TClosure;
begin
  { variables of its own, since a procedure without a name cannot keep
    parameters that are const }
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
  { both live on in the closure that is returned, and all copies of it share the
    same Left }
  D := Done;
  Left := NumClosures;
  if Left = 0 then RunOnce(D);
  Result := procedure
    begin
      { one call more than was said }
      CHECK(Left <> 0);
      { it may be called by several threads: only the one that comes to 0 goes
        on }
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
  { RunOnce sets it to nil, so at the end it is not called again }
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
  { what is there would otherwise be lost without having been called }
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
  { all callbacks that were handed out look at the same flag }
  FFactory.InvalidateWeakPtrs;
  FClosure := nil;
end;

function TCancelableClosure.IsCancelled: Boolean;
begin
  { Cancel is the only one that takes the closure away }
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
  { with a weak reference, so that a callback that lives longer than this object
    does nothing }
  else Result := BindWeak(FFactory.GetRef, FClosure);
end;

end.
