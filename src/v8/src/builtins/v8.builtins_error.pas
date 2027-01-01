{ v8.builtins_error - Error and its relatives. After Chromium 150's v8/src/builtins/builtins-error.cc and
  suppressed-error.tq. Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/v8.txt. }
unit v8.builtins_error;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallErrors;

implementation

uses
  v8.objects, v8.builtins, v8.contexts, v8.dictionary, v8.install, v8.isolate, v8.iterator, v8.js_objects,
  v8.message_template, v8.messages, v8.object_, v8.roots, v8.string_;

function Finish(const A: TArguments; Error: TTagged): TTagged;
begin
  Result := Error;
  { the functions of classes that extend it are not of interest }
  if A.IsConstructCall and IsJSFunction(A.NewTarget) then
    CaptureErrorStack(Result, A.NewTarget)
  else
    CaptureErrorStack(Result, A.Callee);
end;

function ErrorConstructor(const A: TArguments): TTagged;
begin
  Result := Finish(A, ConstructError(A.Callee, A.NewTarget, A[0], A[1]));
end;

{ many errors in one, as Promise.any has them }
function AggregateErrorConstructor(const A: TArguments): TTagged;
var
  List: TTagged;
begin
  Result := ConstructError(A.Callee, A.NewTarget, A[1], A[2]);
  List := IterableToList(A[0]);
  SetOwnProperty(Result, KeyOfName(Str[sErrors]), NewArrayWithElements(List, FixedArray(List).Length), kDontEnum);
  Finish(A, Result);
end;

{ one error that came while another one was on its way }
function SuppressedErrorConstructor(const A: TArguments): TTagged;
begin
  Result := ConstructError(A.Callee, A.NewTarget, A[2], UndefinedValue);
  SetOwnProperty(Result, KeyOfName(Str[sError]), A[0], kDontEnum);
  SetOwnProperty(Result, KeyOfName(Str[sSuppressed]), A[1], kDontEnum);
  Finish(A, Result);
end;

function ErrorIsError(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(HasType(A[0], TInstanceType.JS_ERROR));
end;

{ any object can get a stack this way }
function ErrorCaptureStackTrace(const A: TArguments): TTagged;
var
  P: TOwnProperty;
begin
  if not IsReceiver(A[0]) then
    ThrowTypeError(TMessageTemplate.kInvalidArgument, A[0]);
  Result := UndefinedValue;
  { the property cannot be added }
  if not IsExtensible(A[0]) and not (HasType(A[0], TInstanceType.JS_ERROR) and
    GetOwn(A[0], KeyOfName(Str[sStack]), P)) then
    ThrowTypeError(TMessageTemplate.kDefineDisallowed, Str[sStack]);
  { a proxy has no place for it }
  if TypeOf(A[0]) = TInstanceType.JS_PROXY then
    Exit;
  { calls above this function are left out }
  if IsJSFunction(A[1]) then
    CaptureErrorStack(A[0], A[1])
  else
    CaptureErrorStack(A[0], A.Callee);
  SetOwnProperty(A[0], KeyOfName(Str[sStack]), Native(TNativeSlot.sErrorStackAccessors), kDontEnum, True);
end;

{ toString() of errors: the name, a colon and the message }
function ProtoToString(const A: TArguments): TTagged;
begin
  { any object will do, it need not be an error }
  if not IsReceiver(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, InternalizeAscii('Error.prototype.toString'),
      A.Receiver);
  Result := ErrorToString(A.Receiver);
end;

{ stack is an accessor, as the text is only made when somebody wants it }
function GetStack(const A: TArguments): TTagged;
var
  P: TOwnProperty;
  V: TTagged;
begin
  Result := UndefinedValue;
  V := A.Receiver;
  { objects that inherit from an error have it as well }
  while IsReceiver(V) and (TypeOf(V) <> TInstanceType.JS_PROXY) do
  begin
    if GetOwn(V, KeyOfName(Sym[yErrorStack]), P) then
      Exit(GetErrorStack(V));
    V := MapOf(V).Prototype;
  end;
end;

{ writing to stack puts a plain value in its place, and nothing is worked out any more }
function SetStack(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
  { a proxy has no stack of its own }
  if IsReceiver(A.Receiver) and (TypeOf(A.Receiver) <> TInstanceType.JS_PROXY) then
    SetOwnProperty(A.Receiver, KeyOfName(Sym[yErrorStack]), A[0], kDontEnum);
end;

{ makes Error and all that inherit from it }
procedure InstallErrors;
var
  Base, Getter, Setter: TTagged;

  function Install(Name: PAnsiChar; Slot: TNativeSlot; Code: TBuiltin; Length: LongInt): TTagged;
  var
    P: TTagged;
  begin
    { only the first one is Error. All others inherit from it }
    if Base = 0 then
    begin
      P := NewPlainObject;
      SetNative(TNativeSlot.sErrorPrototype, P);
    end
    else
      P := NewObjectWithPrototype(Native(TNativeSlot.sErrorPrototype));
    Result := InstallConstructor(Global, Name, Code, Length, P, TInstanceType.JS_ERROR);
    if Base <> 0 then
      { so that RangeError.isError works too }
      SetConstructorParent(Result, Base);
    InstallValue(P, 'name', InternalizeAscii(Name));
    InstallValue(P, 'message', EmptyString);
    SetNative(Slot, Result);
  end;

begin
  Base := 0;
  Base := Install('Error', TNativeSlot.sErrorFunction, ErrorConstructor, 1);
  InstallFunction(Base, 'captureStackTrace', ErrorCaptureStackTrace, 2);
  InstallFunction(Base, 'isError', ErrorIsError, 1);
  { how many calls are kept. A script can change this }
  AddProperty(Base, KeyOfName(Str[sStackTraceLimit]), Smi(10), kNoAttributes);
  SetNative(TNativeSlot.sErrorToString, InstallFunction(Native(TNativeSlot.sErrorPrototype), 'toString', ProtoToString,
    0));
  Getter := NewBuiltinFunction(Str[sStack], GetStack, 0);
  Setter := NewBuiltinFunction(Str[sStack], SetStack, 1);
  { they are not part of what a script has written }
  HideInStacks(Getter);
  HideInStacks(Setter);
  SetNative(TNativeSlot.sErrorStackAccessors, NewAccessorPair(Getter, Setter));
  { they differ in their names and in what their constructors take }
  Install('AggregateError', TNativeSlot.sAggregateErrorFunction, AggregateErrorConstructor, 2);
  Install('EvalError', TNativeSlot.sEvalErrorFunction, ErrorConstructor, 1);
  Install('RangeError', TNativeSlot.sRangeErrorFunction, ErrorConstructor, 1);
  Install('ReferenceError', TNativeSlot.sReferenceErrorFunction, ErrorConstructor, 1);
  Install('SyntaxError', TNativeSlot.sSyntaxErrorFunction, ErrorConstructor, 1);
  Install('TypeError', TNativeSlot.sTypeErrorFunction, ErrorConstructor, 1);
  Install('URIError', TNativeSlot.sURIErrorFunction, ErrorConstructor, 1);
  Install('SuppressedError', TNativeSlot.sSuppressedErrorFunction, SuppressedErrorConstructor, 3);
end;

end.
