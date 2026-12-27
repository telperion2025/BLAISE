{ v8.builtins_reflect - Reflect and Proxy. After Chromium 150's v8/src/builtins/builtins-reflect.cc, reflect.tq,
  proxy-constructor.tq, proxy-revocable.tq and proxy-revoke.tq. Copyright 2016 the V8 project authors. Pascal version
  copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What proxies do is in v8.js_objects. }
unit v8.builtins_reflect;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallReflect;
procedure InstallProxy;

implementation

uses
  v8.builtins, v8.contexts, v8.execution, v8.install, v8.isolate, v8.iterator, v8.js_objects, v8.message_template,
  v8.messages, v8.object_, v8.objects, v8.roots, v8.string_;

{ --- Reflect --- }

{ all of them want an object as the first argument }
function Target(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  Result := A[0];
  if not IsReceiver(Result) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, InternalizeAscii(Method));
end;

function ReflectDefineProperty(const A: TArguments): TTagged;
var
  V: TTagged;
  K: TPropertyKey;
  D: TPropertyDescriptor;
begin
  V := Target(A, 'Reflect.defineProperty');
  K := ToPropertyKey(A[1]);
  ToPropertyDescriptor(A[2], D);
  { unlike with Object, a failure is an answer and no error }
  Result := ToBoolean_(DefineOwnProperty(V, K, D, TShouldThrow.kDontThrow));
end;

function ReflectDeleteProperty(const A: TArguments): TTagged;
var
  V: TTagged;
begin
  V := Target(A, 'Reflect.deleteProperty');
  Result := ToBoolean_(DeleteProperty(V, ToPropertyKey(A[1]), TShouldThrow.kDontThrow));
end;

function ReflectApply(const A: TArguments): TTagged;
var
  List: TTagged;
begin
  if not IsCallable(A[0]) then
    ThrowTargetNonFunction('Function.prototype.apply', A[0]);
  List := ListFromArrayLike(A[2]);
  Result := CallFunction(A[0], A[1], @FixedArray(List).Items, FixedArray(List).Length);
end;

function ReflectConstruct(const A: TArguments): TTagged;
var
  List, NewTarget: TTagged;
begin
  if not IsConstructor(A[0]) then
    ThrowTypeError(TMessageTemplate.kNotConstructor, A[0]);
  { what new.target is. It can be another one than the function that is called }
  NewTarget := A[0];
  if A.Count > 2 then
    NewTarget := A[2];
  if not IsConstructor(NewTarget) then
    ThrowTypeError(TMessageTemplate.kNotConstructor, NewTarget);
  List := ListFromArrayLike(A[1]);
  Result := ConstructFunction(A[0], @FixedArray(List).Items, FixedArray(List).Length, NewTarget);
end;

function ReflectGet(const A: TArguments): TTagged;
var
  V, Receiver: TTagged;
begin
  V := Target(A, 'Reflect.get');
  { what is before the dot for a getter. It can be another one than the object }
  Receiver := V;
  if A.Count > 2 then
    Receiver := A[2];
  Result := GetProperty(V, ToPropertyKey(A[1]), Receiver);
end;

function ReflectGetOwnPropertyDescriptor(const A: TArguments): TTagged;
var
  V: TTagged;
  D: TPropertyDescriptor;
begin
  V := Target(A, 'Reflect.getOwnPropertyDescriptor');
  if GetOwnPropertyDescriptor(V, ToPropertyKey(A[1]), D) then
    Result := FromPropertyDescriptor(D)
  else
    Result := UndefinedValue;
end;

function ReflectGetPrototypeOf(const A: TArguments): TTagged;
begin
  Result := GetPrototypeOf(Target(A, 'Reflect.getPrototypeOf'));
end;

function ReflectHas(const A: TArguments): TTagged;
var
  V: TTagged;
begin
  V := Target(A, 'Reflect.has');
  Result := ToBoolean_(HasProperty(V, ToPropertyKey(A[1])));
end;

function ReflectIsExtensible(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsExtensible(Target(A, 'Reflect.isExtensible')));
end;

{ with symbols, and also those that for in does not show }
function ReflectOwnKeys(const A: TArguments): TTagged;
var
  Keys: TTagged;
begin
  Keys := OwnPropertyKeys(Target(A, 'Reflect.ownKeys'), [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  Result := NewArrayWithElements(Keys, FixedArray(Keys).Length);
end;

function ReflectPreventExtensions(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(PreventExtensions(Target(A, 'Reflect.preventExtensions'), TShouldThrow.kDontThrow));
end;

function ReflectSet(const A: TArguments): TTagged;
var
  V, Receiver: TTagged;
  K: TPropertyKey;
begin
  V := Target(A, 'Reflect.set');
  { a setter sees this one }
  Receiver := V;
  if A.Count > 3 then
    Receiver := A[3];
  K := ToPropertyKey(A[1]);
  Result := ToBoolean_(SetProperty(V, K, A[2], Receiver, TShouldThrow.kDontThrow));
end;

function ReflectSetPrototypeOf(const A: TArguments): TTagged;
var
  V: TTagged;
begin
  V := Target(A, 'Reflect.setPrototypeOf');
  if not IsReceiver(A[1]) and (A[1] <> NullValue) then
    ThrowTypeError(TMessageTemplate.kProtoObjectOrNull, A[1]);
  Result := ToBoolean_(SetPrototypeOf(V, A[1], TShouldThrow.kDontThrow));
end;

procedure InstallReflect;
var
  V: TTagged;
begin
  V := NewPlainObject;
  InstallValue(Global, 'Reflect', V);
  InstallFunction(V, 'defineProperty', ReflectDefineProperty, 3);
  InstallFunction(V, 'deleteProperty', ReflectDeleteProperty, 2);
  SetNative(TNativeSlot.sReflectApply, InstallFunction(V, 'apply', ReflectApply, 3));
  SetNative(TNativeSlot.sReflectConstruct, InstallFunction(V, 'construct', ReflectConstruct, 2));
  { calls through these two do not show in a stack }
  HideInStacks(Native(TNativeSlot.sReflectApply));
  HideInStacks(Native(TNativeSlot.sReflectConstruct));
  InstallFunction(V, 'get', ReflectGet, 2);
  InstallFunction(V, 'getOwnPropertyDescriptor', ReflectGetOwnPropertyDescriptor, 2);
  InstallFunction(V, 'getPrototypeOf', ReflectGetPrototypeOf, 1);
  InstallFunction(V, 'has', ReflectHas, 2);
  InstallFunction(V, 'isExtensible', ReflectIsExtensible, 1);
  InstallFunction(V, 'ownKeys', ReflectOwnKeys, 1);
  InstallFunction(V, 'preventExtensions', ReflectPreventExtensions, 1);
  InstallFunction(V, 'set', ReflectSet, 3);
  InstallFunction(V, 'setPrototypeOf', ReflectSetPrototypeOf, 2);
  InstallToStringTag(V, 'Reflect');
end;

{ --- Proxy --- }

var
  RevokeId: LongInt = -1;

function MakeProxy(const A: TArguments): TTagged;
begin
  { a proxy needs an object behind it, and one that knows what to do instead }
  if not IsReceiver(A[0]) or not IsReceiver(A[1]) then
    ThrowTypeError(TMessageTemplate.kProxyNonObject);
  Result := NewProxy(A[0], A[1]);
end;

function ProxyConstructor(const A: TArguments): TTagged;
begin
  if not A.IsConstructCall then
    ThrowTypeError(TMessageTemplate.kConstructorNotFunction, InternalizeAscii('Proxy'));
  Result := MakeProxy(A);
end;

{ whatever is done with the proxy from now on is an error }
function ProxyRevoke(const A: TArguments): TTagged;
var
  Slot: PTagged;
begin
  Slot := ClosureSlot(A.Callee, 0);
  if Slot^ <> NullValue then
  begin
    PJSProxy(At(Slot^)).Handler := NullValue;
    PJSProxy(At(Slot^)).Target := NullValue;
    { the function can be called again, but there is nothing left to do }
    Slot^ := NullValue;
  end;
  Result := UndefinedValue;
end;

function ProxyRevocable(const A: TArguments): TTagged;
var
  Proxy, Revoke: TTagged;
begin
  Proxy := MakeProxy(A);
  Revoke := NewBuiltinClosure(RevokeId, EmptyString, 0, 1);
  ClosureSlot(Revoke, 0)^ := Proxy;
  Result := NewPlainObject;
  AddProperty(Result, KeyOfName(Str[sProxy]), Proxy, 0);
  AddProperty(Result, KeyOfName(Str[sRevoke]), Revoke, 0);
end;

procedure InstallProxy;
var
  F: TTagged;
begin
  if RevokeId < 0 then
    RevokeId := RegisterBuiltin(ProxyRevoke);
  F := InstallConstructorWithoutPrototype(Global, 'Proxy', ProxyConstructor, 2);
  SetNative(TNativeSlot.sProxyFunction, F);
  InstallFunction(F, 'revocable', ProxyRevocable, 2);
end;

end.
