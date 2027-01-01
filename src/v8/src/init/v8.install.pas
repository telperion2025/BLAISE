{ v8.install - makes built-in functions and puts them where they belong. After the helpers at the top of Chromium 150's
  v8/src/init/bootstrapper.cc. Copyright 2014 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see licences/v8.txt. }
unit v8.install;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.builtins, v8.contexts, v8.dictionary;

{ --- functions --- }

{ one that cannot be called with new }
function NewBuiltinFunction(Name: TTagged; Code: TBuiltin; Length: LongInt): TTagged;
{ the same for functions that are made while scripts run. Id is that of RegisterBuiltin }
function NewBuiltinClosure(Id: LongInt; Name: TTagged; Length, FieldCount: LongInt): TTagged;
{ and for constructors. Objects that it makes have a header of Size bytes }
function NewConstructorClosure(Id: LongInt; Name: TTagged; Length, FieldCount: LongInt; Prototype: TTagged;
  InstanceType: TInstanceType; Size, InObjectCount: LongInt): TTagged;
{ for functions that do nothing but call another one }
procedure HideInStacks(Function_: TTagged);
{ what the stack of an error calls it }
procedure SetNameInStacks(Function_: TTagged; Name: PAnsiChar);
{ a value that belongs to one of those }
function ClosureSlot(Function_: TTagged; Index: LongInt): PTagged; inline;

{ --- properties of V --- }

function InstallFunction(V: TTagged; Name: PAnsiChar; Code: TBuiltin; Length: LongInt;
  Attributes: LongInt = kDontEnum): TTagged; overload;
{ under a symbol. Name is what the function is called }
function InstallFunction(V, Symbol: TTagged; Name: PAnsiChar; Code: TBuiltin; Length: LongInt;
  Attributes: LongInt = kDontEnum): TTagged; overload;
{ Setter may be nil }
procedure InstallAccessor(V: TTagged; Name: PAnsiChar; Getter: TBuiltin; Setter: TBuiltin = nil); overload;
procedure InstallAccessor(V, Symbol: TTagged; Name: PAnsiChar; Getter: TBuiltin); overload;
{ that nobody can change }
procedure InstallConstant(V: TTagged; Name: PAnsiChar; Value: TTagged);
procedure InstallValue(V: TTagged; Name: PAnsiChar; Value: TTagged; Attributes: LongInt = kDontEnum);
procedure InstallToStringTag(V: TTagged; Name: PAnsiChar);
{ get [Symbol.species] }
procedure InstallSpecies(V: TTagged);

{ --- constructors --- }

{ Its objects have a header of Size bytes. The prototype gets its property constructor. V is where it is found, or 0 }
function InstallConstructor(V: TTagged; Name: PAnsiChar; Code: TBuiltin; Length: LongInt; Prototype: TTagged;
  InstanceType: TInstanceType = TInstanceType.JS_OBJECT; Size: LongInt = kJSObjectHeaderSize;
  InObjectCount: LongInt = 4): TTagged;
function InstallConstructorWithoutPrototype(V: TTagged; Name: PAnsiChar; Code: TBuiltin;
  Length: LongInt): TTagged;
{ one whose prototype is another constructor, as for typed arrays and errors }
procedure SetConstructorParent(Function_, Parent: TTagged);
{ the global object }
function Global: TTagged; inline;
{ of ACCESSOR_INFO }
function NewNativeInfo(Name: TTagged; Id: LongInt): TTagged;

implementation

uses
  v8.compiler, v8.globals, v8.isolate, v8.js_objects, v8.map, v8.roots, v8.string_;

{ What this unit adds things to: the global object, which holds the names that scripts can use without anything before
  them. }
function Global: TTagged;
begin
  Result := Native(TNativeSlot.sGlobalObject);
end;

{ For a property that looks like a plain value but is worked out when somebody reads it, as the length of an array. }
function NewNativeInfo(Name: TTagged; Id: LongInt): TTagged;
begin
  Result := NewStruct(TInstanceType.ACCESSOR_INFO);
  PAccessorInfo(At(Result)).Name := Name;
  PAccessorInfo(At(Result)).Id := Smi(Id);
end;

{ --- functions --- }

{ For a function whose code is Pascal. Id says which one, and stands where others have their bytecode. Length is what
  the property of the same name tells scripts. }
function NewShared(Id: LongInt; Name: TTagged; Length: LongInt): TTagged;
var
  P: PSharedFunctionInfo;
begin
  Result := NewSharedFunctionInfo(Name, Smi(Id), TFunctionKind.kNormalFunction);
  P := At(Result);
  P.Length := Length;
  P.FormalParameterCount := Length;
  P.Flags := [TSharedFlag.kIsStrict, TSharedFlag.kIsNative, TSharedFlag.kHasBeenCompiled];
end;

{ Unlike a function written in JavaScript it has no prototype, and cannot be called with new. }
function NewBuiltinFunction(Name: TTagged; Code: TBuiltin; Length: LongInt): TTagged;
begin
  Result := NewFunctionWithMap(Native(TNativeSlot.sBuiltinFunctionMap), NewShared(RegisterBuiltin(Code), Name, Length),
    CurrentNativeContext, 0);
end;

{ Error.stack does not show it then. }
procedure HideInStacks(Function_: TTagged);
begin
  Exclude(Shared(JSFunction(Function_).Shared).Flags, TSharedFlag.kIsNative);
end;

{ Such as "Array.map", where the function itself is only called "map". }
procedure SetNameInStacks(Function_: TTagged; Name: PAnsiChar);
begin
  Shared(JSFunction(Function_).Shared).InferredName := InternalizeAscii(Name);
end;

{ A function that remembers something, in FieldCount places. Resolving functions of promises are of this kind. }
function NewBuiltinClosure(Id: LongInt; Name: TTagged; Length, FieldCount: LongInt): TTagged;
begin
  Result := NewFunctionWithMap(Native(TNativeSlot.sBuiltinFunctionMap), NewShared(Id, Name, Length),
    CurrentNativeContext, 0);
  HideInStacks(Result);
  { no bytecode ever looks there }
  JSFunction(Result).FeedbackCell := NewFixedArray(FieldCount);
end;

{ One of these places. }
function ClosureSlot(Function_: TTagged; Index: LongInt): PTagged;
begin
  Result := @FixedArray(JSFunction(Function_).FeedbackCell).Items[Index];
end;

{ --- properties --- }

{ Name is both the property and what the function is called. }
function InstallFunction(V: TTagged; Name: PAnsiChar; Code: TBuiltin; Length, Attributes: LongInt): TTagged;
var
  N: TTagged;
begin
  N := InternalizeAscii(Name);
  Result := NewBuiltinFunction(N, Code, Length);
  AddProperty(V, ToPropertyKey(N), Result, Attributes);
end;

function InstallFunction(V, Symbol: TTagged; Name: PAnsiChar; Code: TBuiltin; Length,
  Attributes: LongInt): TTagged;
begin
  Result := NewBuiltinFunction(InternalizeAscii(Name), Code, Length);
  AddProperty(V, KeyOfName(Symbol), Result, Attributes);
end;

{ The two functions are called "get x" and "set x", as the standard has it. Without a setter, writing to it does
  nothing, or throws in strict mode. }
procedure InstallAccessor(V: TTagged; Name: PAnsiChar; Getter, Setter: TBuiltin);
var
  A, B: TTagged;
begin
  A := NewBuiltinFunction(InternalizeAscii(PAnsiChar('get ' + RawByteString(Name))), Getter, 0);
  B := UndefinedValue;
  if Assigned(Setter) then
    B := NewBuiltinFunction(InternalizeAscii(PAnsiChar('set ' + RawByteString(Name))), Setter, 1);
  AddProperty(V, KeyOfName(InternalizeAscii(Name)), NewAccessorPair(A, B), kDontEnum, True);
end;

procedure InstallAccessor(V, Symbol: TTagged; Name: PAnsiChar; Getter: TBuiltin);
begin
  AddProperty(V, KeyOfName(Symbol), NewAccessorPair(NewBuiltinFunction(InternalizeAscii(PAnsiChar('get ' +
    RawByteString(Name))), Getter, 0),
    UndefinedValue), kDontEnum, True);
end;

{ As Math.PI, which nobody can change. }
procedure InstallConstant(V: TTagged; Name: PAnsiChar; Value: TTagged);
begin
  AddProperty(V, KeyOfName(InternalizeAscii(Name)), Value, kDontEnum or kDontDelete or kReadOnly);
end;

procedure InstallValue(V: TTagged; Name: PAnsiChar; Value: TTagged; Attributes: LongInt);
begin
  AddProperty(V, KeyOfName(InternalizeAscii(Name)), Value, Attributes);
end;

{ What Object.prototype.toString() puts between its brackets: "[object Map]". }
procedure InstallToStringTag(V: TTagged; Name: PAnsiChar);
begin
  AddProperty(V, KeyOfName(Sym[yToStringTag]), InternalizeAscii(Name), kDontEnum or kReadOnly);
end;

{ The getter of Symbol.species. }
function ReturnReceiver(const A: TArguments): TTagged;
begin
  Result := A.Receiver;
end;

{ Tells methods such as map() which class to make the result with. Classes that descend from this one can answer
  differently. }
procedure InstallSpecies(V: TTagged);
begin
  InstallAccessor(V, Sym[ySpecies], '[Symbol.species]', ReturnReceiver);
end;

{ --- constructors --- }

{ A function that can be called with new, together with its prototype and the map that new objects begin with. }
function NewConstructor(Shared_, Prototype: TTagged; InstanceType: TInstanceType; Size,
  InObjectCount: LongInt): TTagged;
var
  Map: TTagged;
begin
  Result := NewFunctionWithMap(Native(TNativeSlot.sBuiltinConstructorMap), Shared_, CurrentNativeContext, 0);
  MakePrototypeMap(Prototype);
  Map := NewMap(InstanceType, Size, InObjectCount, Prototype);
  PMap(At(Map)).ConstructorOrBackPointer := Result;
  JSFunction(Result).PrototypeOrInitialMap := Map;
  AddProperty(Prototype, KeyOfName(Str[sConstructor]), Result, kDontEnum);
end;

{ Both at once: a constructor that remembers something, as that of a class of Blink. }
function NewConstructorClosure(Id: LongInt; Name: TTagged; Length, FieldCount: LongInt; Prototype: TTagged;
  InstanceType: TInstanceType; Size, InObjectCount: LongInt): TTagged;
begin
  Result := NewConstructor(NewShared(Id, Name, Length), Prototype, InstanceType, Size, InObjectCount);
  HideInStacks(Result);
  JSFunction(Result).FeedbackCell := NewFixedArray(FieldCount);
end;

function InstallConstructor(V: TTagged; Name: PAnsiChar; Code: TBuiltin; Length: LongInt; Prototype: TTagged;
  InstanceType: TInstanceType; Size, InObjectCount: LongInt): TTagged;
begin
  Result := NewConstructor(NewShared(RegisterBuiltin(Code), InternalizeAscii(Name), Length), Prototype, InstanceType,
    Size, InObjectCount);
  if V <> 0 then
    AddProperty(V, KeyOfName(InternalizeAscii(Name)), Result, kDontEnum);
end;

{ For Proxy, the only one that has none. }
function InstallConstructorWithoutPrototype(V: TTagged; Name: PAnsiChar; Code: TBuiltin;
  Length: LongInt): TTagged;
begin
  Result := NewFunctionWithMap(Native(TNativeSlot.sBuiltinConstructorWithoutPrototypeMap),
    NewShared(RegisterBuiltin(Code), InternalizeAscii(Name), Length), CurrentNativeContext, 0);
  AddProperty(V, KeyOfName(InternalizeAscii(Name)), Result, kDontEnum);
end;

{ Constructors inherit from each other as well: Int8Array has from() because its parent %TypedArray% has it. }
procedure SetConstructorParent(Function_, Parent: TTagged);
begin
  JSFunction(Function_).Map := MapWithPrototype(JSFunction(Function_).Map, Parent);
end;

end.
