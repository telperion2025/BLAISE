{ v8.execution - calling functions of scripts. After Chromium 150's v8/src/execution/execution.*. Copyright 2014 the V8
  project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.execution;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

var
  { The interpreter sets these. Arguments are one behind the other, without the receiver. They throw if it cannot be
    called }
  CallFunction: function(Callee, Receiver: TTagged; Args: PTagged; Count: LongInt): TTagged;
  ConstructFunction: function(Callee: TTagged; Args: PTagged; Count: LongInt; NewTarget: TTagged): TTagged;

{ short ways for those with few arguments }
function Call(Callee, Receiver: TTagged): TTagged; overload; inline;
function Call(Callee, Receiver, A: TTagged): TTagged; overload; inline;
function Call(Callee, Receiver, A, B: TTagged): TTagged; overload; inline;
function Call(Callee, Receiver, A, B, C: TTagged): TTagged; overload;
function Call(Callee, Receiver, A, B, C, D: TTagged): TTagged; overload;
function Construct(Callee: TTagged; const Args: array of TTagged): TTagged; overload;

{ the interpreter needs units that call functions, so it cannot be used here. It puts its own ones into the two
  variables }
implementation

function Call(Callee, Receiver: TTagged): TTagged;
begin
  Result := CallFunction(Callee, Receiver, nil, 0);
end;

function Call(Callee, Receiver, A: TTagged): TTagged;
begin
  { arguments lie one behind the other, so one of them is simply its address }
  Result := CallFunction(Callee, Receiver, @A, 1);
end;

function Call(Callee, Receiver, A, B: TTagged): TTagged;
var
  Args: array[0..1] of TTagged;
begin
  Args[0] := A;
  Args[1] := B;
  Result := CallFunction(Callee, Receiver, @Args[0], 2);
end;

function Call(Callee, Receiver, A, B, C: TTagged): TTagged;
var
  Args: array[0..2] of TTagged;
begin
  Args[0] := A;
  Args[1] := B;
  Args[2] := C;
  Result := CallFunction(Callee, Receiver, @Args[0], 3);
end;

function Call(Callee, Receiver, A, B, C, D: TTagged): TTagged;
var
  Args: array[0..3] of TTagged;
begin
  Args[0] := A;
  Args[1] := B;
  Args[2] := C;
  Args[3] := D;
  Result := CallFunction(Callee, Receiver, @Args[0], 4);
end;

function Construct(Callee: TTagged; const Args: array of TTagged): TTagged;
begin
  { there is no first one that could be pointed to }
  if Length(Args) = 0 then
    Exit(ConstructFunction(Callee, nil, 0, Callee));
  { new.target is the function itself }
  Result := ConstructFunction(Callee, @Args[0], Length(Args), Callee);
end;

end.
