{ blink.optional - a value that may be missing. Takes the place of std::optional
  in Blink. Written for this port. Copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE.

  A new one has no value. A value turns into one by itself; None takes the place
  of std::nullopt. }
unit blink.optional;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

type
  TOptional<T> = record
  public type
    PT = ^T;
  private
    FValue: T;
    FHasValue: Boolean;
    function GetValue: T; inline;
    procedure SetValue(const Value: T); inline;
  public
    class operator Initialize(var O: TOptional<T>);
    class operator Implicit(const Value: T): TOptional<T>; inline;
    class operator Equal(const A, B: TOptional<T>): Boolean;
    class operator NotEqual(const A, B: TOptional<T>): Boolean;
    class function None: TOptional<T>; static;
    procedure Reset;
    function ValueOr(const Other: T): T;
    { the value where it is }
    function Ptr: PT; inline;
    property HasValue: Boolean read FHasValue;
    property Value: T read GetValue write SetValue;
  end;

implementation

uses blink.vector;

{ A value that may be missing. It begins as missing. }
class operator TOptional<T>.Initialize(var O: TOptional<T>);
begin
  O.FHasValue := False;
end;

function TOptional<T>.GetValue: T;
begin
  Assert(FHasValue, 'TOptional');
  Result := FValue;
end;

procedure TOptional<T>.SetValue(const Value: T);
begin
  FValue := Value;
  FHasValue := True;
end;

class operator TOptional<T>.Implicit(const Value: T): TOptional<T>;
begin
  Result.FValue := Value;
  Result.FHasValue := True;
end;

class operator TOptional<T>.Equal(const A, B: TOptional<T>): Boolean;
begin
  if A.FHasValue <> B.FHasValue then Exit(False);
  Result := not A.FHasValue or SameValue<T>(A.FValue, B.FValue);
end;

class operator TOptional<T>.NotEqual(const A, B: TOptional<T>): Boolean;
begin
  Result := not (A = B);
end;

class function TOptional<T>.None: TOptional<T>;
begin
  Result.FValue := Default(T);
  Result.FHasValue := False;
end;

procedure TOptional<T>.Reset;
begin
  FValue := Default(T);
  FHasValue := False;
end;

{ The value, or Other if there is none. }
function TOptional<T>.ValueOr(const Other: T): T;
begin
  if FHasValue then Result := FValue else Result := Other;
end;

{ For changing a part of it in place. }
function TOptional<T>.Ptr: PT;
begin
  Assert(FHasValue, 'TOptional');
  Result := @FValue;
end;

end.
