{ base.auto_reset - a variable that gets its old value back at the end. Ported
  from base/auto_reset.h, Chromium 150.0.7871.323. Copyright 2011 The Chromium
  Authors; Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  LICENSE.

  What is different here: the end is that of the procedure that has the
  TAutoReset, not that of a block. Set_ does what the constructor does. }
unit base.auto_reset;

{$mode delphi}{$H+}

interface

type
  TAutoReset<T> = record
  public type
    PT = ^T;
  private
    FVariable: PT;
    FOriginal: T;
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
  Reset;
  FVariable := Variable;
  FOriginal := Variable^;
  Variable^ := Value;
end;

procedure TAutoReset<T>.Reset;
begin
  if FVariable <> nil then FVariable^ := FOriginal;
  FVariable := nil;
end;

procedure TAutoReset<T>.MoveFrom(var Other: TAutoReset<T>);
begin
  Reset;
  FVariable := Other.FVariable;
  FOriginal := Other.FOriginal;
  Other.FVariable := nil;
end;

end.
