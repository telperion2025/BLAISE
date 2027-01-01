{ v8.isolate - what there is once while scripts run: the context, what was thrown, and the stacks. After Chromium 150's
  v8/src/execution/isolate.*, stack-guard.* and v8/src/api/api-inl.h. Copyright 2012 the V8 project authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: V8's functions of C++ hand back nothing if there was an error, and each of those that called
  them has to do so too. Its bytecode and its built-in functions in Torque unwind the stack instead, and that is what
  all do here: Throw goes straight to the innermost TryRun. What is on the way does not get to clean up, so no function
  that calls something that can throw may have strings or dynamic arrays of Pascal meanwhile. }
unit v8.isolate;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.message_template;

type
  TErrorKind = (kError, kEvalError, kRangeError, kReferenceError, kSyntaxError, kTypeError, kURIError, kAggregateError,
    kSuppressedError);

  TNestedProcedure = procedure is nested;
  { makes the object and throws it. Arguments are 0 if they are not there }
  TErrorThrower = procedure(Kind: TErrorKind; Template: TMessageTemplate; A, B, C: TTagged);

const
  { words of the stack of values }
  kValueStackSize = 256 * 1024;

var
  { of the function that runs }
  CurrentContext: TTagged;
  { NATIVE_CONTEXT of the function that runs }
  CurrentNativeContext: TTagged;
  { what TryRun caught last }
  CaughtException: TTagged;
  { what a script threw last, from which function, and where in its bytecode }
  ThrownValue, ThrownFrom: TTagged;
  ThrownOffset: LongInt;
  { of the interpreter: grows upwards. What is from ValueTop on is free }
  ValueStack, ValueTop, ValueLimit: PTagged;
  { what runs: PActivation of v8.frames, or nil }
  CurrentFrame: Pointer;
  { the arrays that Array.prototype.join is busy with: PJoined of v8.builtins_array, or nil }
  InnermostJoin: Pointer;
  ThrowErrorObject: TErrorThrower;
  { somebody wants the script to end, which it cannot catch }
  IsTerminating: Boolean;

{ goes to the innermost TryRun. Never comes back }
procedure Throw(V: TTagged);
{ throws CaughtException once more }
procedure Rethrow;
procedure ThrowError(Kind: TErrorKind; Template: TMessageTemplate; A: TTagged = kNoArgument;
  B: TTagged = kNoArgument; C: TTagged = kNoArgument);
procedure ThrowTypeError(Template: TMessageTemplate; A: TTagged = kNoArgument; B: TTagged = kNoArgument;
  C: TTagged = kNoArgument);
procedure ThrowRangeError(Template: TMessageTemplate; A: TTagged = kNoArgument; B: TTagged = kNoArgument;
  C: TTagged = kNoArgument);
{ False if something was thrown: see CaughtException. The context and the frames are then as before }
function TryRun(P: TNestedProcedure): Boolean;
{ whether anybody would catch it }
function IsInTry: Boolean; inline;

{ throws if the stack is nearly full. For functions that may call themselves }
procedure CheckStack; inline;
function IsStackLow: Boolean; inline;
procedure InitializeStacks;
{ the lowest address that the stack should reach }
function StackLimitAddress: PtrUInt;

implementation

uses
  v8.heap;

type
  PEntry = ^TEntry;
  TEntry = record
    Buffer: jmp_buf;
    Previous: PEntry;
    Context, NativeContext: TTagged;
    Top: PTagged;
    Frame, Joining: Pointer;
  end;

var
  Innermost: PEntry;
  StackLimit: PtrUInt;

{ V8 unwinds the frames of its own stack itself. Here a longjmp does it: everything between the throw and the TryRun is
  left as it is, without any "finally" of Pascal being run. }
procedure Throw(V: TTagged);
var
  Entry: PEntry;
begin
  Entry := Innermost;
  if Entry = nil then
  begin
    WriteLn(StdErr, 'an exception that nobody catches');
    Dump_Stack(StdErr, Get_Frame);
    Halt(133);
  end;
  CaughtException := V;
  Innermost := Entry.Previous;
  CurrentContext := Entry.Context;
  CurrentNativeContext := Entry.NativeContext;
  ValueTop := Entry.Top;
  CurrentFrame := Entry.Frame;
  InnermostJoin := Entry.Joining;
  longjmp(Entry.Buffer, 1);
end;

procedure Rethrow;
begin
  Throw(CaughtException);
end;

{ v8.messages puts the maker of the objects into ThrowErrorObject, since it is itself built on this unit. }
procedure ThrowError(Kind: TErrorKind; Template: TMessageTemplate; A, B, C: TTagged);
begin
  ThrowErrorObject(Kind, Template, A, B, C);
end;

procedure ThrowTypeError(Template: TMessageTemplate; A, B, C: TTagged);
begin
  ThrowErrorObject(TErrorKind.kTypeError, Template, A, B, C);
end;

procedure ThrowRangeError(Template: TMessageTemplate; A, B, C: TTagged);
begin
  ThrowErrorObject(TErrorKind.kRangeError, Template, A, B, C);
end;

{ Entry lives in this frame, and Innermost forms a chain from it to those further out. }
function TryRun(P: TNestedProcedure): Boolean;
var
  Entry: TEntry;
begin
  Entry.Previous := Innermost;
  Entry.Context := CurrentContext;
  Entry.NativeContext := CurrentNativeContext;
  Entry.Top := ValueTop;
  Entry.Frame := CurrentFrame;
  Entry.Joining := InnermostJoin;
  if setjmp(Entry.Buffer) <> 0 then
    Exit(False);
  Innermost := @Entry;
  P();
  Innermost := Entry.Previous;
  Result := True;
end;

function IsInTry: Boolean;
begin
  Result := Innermost <> nil;
end;

{ The stack grows downward, so the address of a local variable says how far it has come. }
function IsStackLow: Boolean;
var
  Here: LongInt;
begin
  Result := PtrUInt(@Here) < StackLimit;
end;

procedure CheckStack;
begin
  if IsStackLow then
    ThrowRangeError(TMessageTemplate.kStackOverflow);
end;

function StackLimitAddress: PtrUInt;
begin
  Result := StackLimit;
end;

{ Two stacks: that of the processor, of which only the limit is set, and the one for the values of the interpreter. }
procedure InitializeStacks;
var
  Size: PtrUInt;
begin
  if ValueStack <> nil then
    Exit;
  { what is left is for functions that do not ask }
  Size := StackLength;
  if Size > 984 * 1024 + 256 * 1024 then
    Size := 984 * 1024 + 256 * 1024;
  StackLimit := PtrUInt(StackTop) - Size + 256 * 1024;
  ValueStack := GetMem(kValueStackSize * kTaggedSize);
  ValueTop := ValueStack;
  { errors need some too }
  ValueLimit := ValueStack + kValueStackSize - 4096;
  SetValueStack(ValueStack, @ValueTop);
  RegisterRoots(@CurrentContext, 1);
  RegisterRoots(@CurrentNativeContext, 1);
  RegisterRoots(@CaughtException, 1);
  RegisterRoots(@ThrownValue, 2);
end;

end.
