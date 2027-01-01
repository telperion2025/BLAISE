{ base.auto_reset - a variable that gets its old value back at the end. Ported
  from base/auto_reset.h, Chromium 150.0.7871.323. Copyright 2011 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here: the end is that of the procedure that has the
  TAutoReset, not that of a block. Set_ does what the constructor does. }
unit base.auto_reset;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  { Restores a variable by itself, however the procedure is left: at its end,
    with Exit, or through an exception }
  TAutoReset<T> = record
  public type
    { where the variable is }
    PT = ^T;
  private
    { the variable to restore, or nil when there is nothing to do }
    FVariable: PT;
    { the value it gets back }
    FOriginal: T;
    { The compiler calls these three: when the record comes into being, when it
      ends, and when one is assigned to another }
    class operator Initialize(var X: TAutoReset<T>);
    class operator Finalize(var X: TAutoReset<T>);
    class operator Copy(constref Source: TAutoReset<T>; var Dest: TAutoReset<T>);
  public
    { gives the variable a new value until this one ends, is reset or gets
      another variable }
    procedure Set_(Variable: PT; const Value: T);
    { now }
    procedure Reset;
    { takes over what Other has to do }
    procedure MoveFrom(var Other: TAutoReset<T>);
  end;

implementation

class operator TAutoReset<T>.Initialize(var X: TAutoReset<T>);
begin
  X.FVariable := nil;
end;

class operator TAutoReset<T>.Finalize(var X: TAutoReset<T>);
begin
  X.Reset;
end;

class operator TAutoReset<T>.Copy(constref Source: TAutoReset<T>; var Dest: TAutoReset<T>);
begin
  { two would do it twice }
  RunError(204);
end;

procedure TAutoReset<T>.Set_(Variable: PT; const Value: T);
begin
  { what an earlier Set_ has changed is put right first }
  Reset;
  FVariable := Variable;
  { the old value has to be read before the new one is written }
  FOriginal := Variable^;
  Variable^ := Value;
end;

procedure TAutoReset<T>.Reset;
begin
  { with nothing set, or after a Reset, this does nothing, so it is safe to call
    it twice }
  if FVariable <> nil then FVariable^ := FOriginal;
  FVariable := nil;
end;

procedure TAutoReset<T>.MoveFrom(var Other: TAutoReset<T>);
begin
  { this one's own variable first, as in Set_ }
  Reset;
  FVariable := Other.FVariable;
  FOriginal := Other.FOriginal;
  { from now on only this one restores it }
  Other.FVariable := nil;
end;

end.
