{ v8.builtins_function - Function, and its relatives for generators and asynchronous functions. After Chromium 150's
  v8/src/builtins/builtins-function.cc, function.tq and builtins-function-gen.cc. Copyright 2016 the V8 project authors.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt. }
unit v8.builtins_function;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

procedure InstallFunctionFunction;
procedure InstallGlobalEval;

implementation

uses
  v8.builtins, v8.compiler, v8.contexts, v8.dictionary, v8.execution, v8.frames, v8.globals, v8.install, v8.isolate,
    v8.iterator,
  v8.js_objects, v8.map, v8.message_template, v8.messages, v8.object_, v8.roots, v8.runtime_functions, v8.string_;

{ all arguments but the last one are parameters, and that is what it does }
function CreateDynamicFunction(const A: TArguments; Token: PAnsiChar): TTagged;
var
  B: TStringBuilder;
  I, ParametersEnd: LongInt;
  Source, NewTarget, Prototype, V: TTagged;
begin
  B.Init(64);
  B.AddChar(Ord('('));
  B.AddAscii(Token);
  B.AddAscii(' anonymous(');
  for I := 0 to A.Count - 2 do
  begin
    if I > 0 then
      B.AddChar(Ord(','));
    B.AddString(ToString(A[I]));
  end;
  B.AddChar(10);
  ParametersEnd := B.Count;
  B.AddAscii(') {'#10);
  if A.Count > 0 then
    B.AddString(ToString(A[A.Count - 1]));
  B.AddAscii(#10'})');
  Source := B.Finish;
  V := CompileEval(Source, 0, JSFunction(Native(TNativeSlot.sFunctionPrototype)).Shared,
    v8.compiler.TLanguageMode.kSloppy, 0,
    ParametersEnd);
  Result := Call(NewFunction(V, CurrentNativeContext, 0), Native(TNativeSlot.sGlobalProxy));
  Include(Shared(JSFunction(Result).Shared).Flags, TSharedFlag.kNameShouldPrintAsAnonymous);
  NewTarget := A.NewTarget;
  if not A.IsConstructCall or (NewTarget = A.Callee) then
    Exit;
  { a class that extends Function }
  Prototype := PMap(At(DerivedMap(A.Callee, NewTarget))).Prototype;
  JSFunction(Result).Map := MapWithPrototype(JSFunction(Result).Map, Prototype);
end;

function FunctionConstructor(const A: TArguments): TTagged;
begin
  Result := CreateDynamicFunction(A, 'function');
end;

function GeneratorFunctionConstructor(const A: TArguments): TTagged;
begin
  Result := CreateDynamicFunction(A, 'function*');
end;

function AsyncFunctionConstructor(const A: TArguments): TTagged;
begin
  Result := CreateDynamicFunction(A, 'async function');
end;

function AsyncGeneratorFunctionConstructor(const A: TArguments): TTagged;
begin
  Result := CreateDynamicFunction(A, 'async function*');
end;

function ProtoCall(const A: TArguments): TTagged;
begin
  if A.Count > 1 then
    Result := CallFunction(A.Receiver, A[0], A.Items + 1, A.Count - 1)
  else
    Result := CallFunction(A.Receiver, A[0], nil, 0);
end;

function ProtoApply(const A: TArguments): TTagged;
var
  List: TTagged;
begin
  if not IsCallable(A.Receiver) then
    ThrowTargetNonFunction('Function.prototype.apply', A.Receiver);
  if IsNullOrUndefined(A[1]) then
    Exit(CallFunction(A.Receiver, A[0], nil, 0));
  List := ListFromArrayLike(A[1]);
  Result := CallFunction(A.Receiver, A[0], @FixedArray(List).Items[0], FixedArray(List).Length);
end;

function ProtoBind(const A: TArguments): TTagged;
var
  Target, Name, Bound, Map: TTagged;
  P: PJSBoundFunction;
  Length: Double;
  I: LongInt;
begin
  Target := A.Receiver;
  if not IsCallable(Target) then
    ThrowTypeError(TMessageTemplate.kFunctionBind);
  Map := Native(TNativeSlot.sBoundFunctionMap);
  if IsConstructor(Target) then
    Map := Native(TNativeSlot.sBoundConstructorMap);
  Map := MapWithPrototype(Map, GetPrototypeOf(Target));
  Bound := EmptyFixedArray;
  if A.Count > 1 then
  begin
    Bound := NewFixedArray(A.Count - 1);
    for I := 1 to A.Count - 1 do
      FixedArray(Bound).Items[I - 1] := A[I];
  end;
  Result := NewJSObjectFromMap(Map);
  P := At(Result);
  P.Target := Target;
  P.BoundThis := A[0];
  P.BoundArguments := Bound;
  Length := 0;
  if HasOwnProperty(Target, KeyOfName(Str[sLength])) then
  begin
    Name := GetProperty(Target, Str[sLength]);
    if IsNumber(Name) then
    begin
      Length := DoubleToInteger(NumberValue(Name)) - FixedArray(Bound).Length;
      if not (Length > 0) then
        Length := 0;
    end;
  end;
  AddProperty(Result, KeyOfName(Str[sLength]), NewNumber(Length), kDontEnum or kReadOnly);
  Name := GetProperty(Target, Str[sName]);
  if not IsString(Name) then
    Name := EmptyString;
  AddProperty(Result, KeyOfName(Str[sName]), Concat(Str[sBound], Name), kDontEnum or kReadOnly);
end;

function ProtoToString(const A: TArguments): TTagged;
begin
  if IsJSFunction(A.Receiver) then
    Exit(FunctionSource(A.Receiver));
  if not IsCallable(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kNotGeneric, InternalizeAscii('Function.prototype.toString'), Str[sFunction]);
  Result := InternalizeAscii('function () { [native code] }');
end;

{ --- f.arguments and f.caller --- }

procedure CheckLegacy(V: TTagged);
var
  F: PSharedFunctionInfo;
begin
  if HasType(V, TInstanceType.JS_FUNCTION) then
  begin
    F := Shared(JSFunction(V).Shared);
    if (TFunctionKind(F.Kind) = TFunctionKind.kNormalFunction) and (F.Flags * [TSharedFlag.kIsStrict,
      TSharedFlag.kIsNative] = [])
      then
      Exit;
  end;
  ThrowTypeError(TMessageTemplate.kStrictPoisonPill);
end;

{ the innermost call of the function that has not ended, if there is one }
function FindFrame(F: TTagged; out Frame: TFrameIterator): Boolean;
begin
  Frame.Init;
  while not Frame.IsDone do
  begin
    if (Frame.Function_ = F) and (Frame.Base <> nil) then
      Exit(True);
    Frame.Advance;
  end;
  Result := False;
end;

function GetArguments(const A: TArguments): TTagged;
var
  Frame: TFrameIterator;
begin
  CheckLegacy(A.Receiver);
  if not FindFrame(A.Receiver, Frame) then
    Exit(NullValue);
  Result := NewJSObjectFromMap(Native(TNativeSlot.sSloppyArgumentsMap));
  JSObject(Result).Fields[0] := Smi(FrameArgumentCount(Frame.Base));
  JSObject(Result).Fields[1] := A.Receiver;
  JSObject(Result).Fields[2] := Native(TNativeSlot.sArrayProtoValues);
  JSObject(Result).Elements := FrameArguments(Frame.Base, 0);
end;

function GetCaller(const A: TArguments): TTagged;
var
  Frame: TFrameIterator;
  F: PSharedFunctionInfo;
begin
  CheckLegacy(A.Receiver);
  Result := NullValue;
  if not FindFrame(A.Receiver, Frame) then
    Exit;
  repeat
    Frame.Advance;
    if Frame.IsDone then
      Exit;
  until (JSFunction(Frame.Function_).Context and 1 <> 0) and
    not (TSharedFlag.kIsToplevel in Shared(JSFunction(Frame.Function_).Shared).Flags) and
    (NativeContextOf(JSFunction(Frame.Function_).Context) = CurrentNativeContext);
  F := Shared(JSFunction(Frame.Function_).Shared);
  if not (TSharedFlag.kIsStrict in F.Flags) then
    Result := Frame.Function_;
end;

function SetLegacy(const A: TArguments): TTagged;
begin
  CheckLegacy(A.Receiver);
  Result := UndefinedValue;
end;

function ProtoHasInstance(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(OrdinaryHasInstance(A.Receiver, A[0]));
end;

function InstallRelative(Name: PAnsiChar; Code: TBuiltin; Prototype, FunctionSlot: TNativeSlot;
  ObjectPrototype: TNativeSlot): TTagged;
var
  P: TTagged;
begin
  { not a property of the global object }
  P := Native(Prototype);
  Result := InstallConstructor(0, Name, Code, 1, P);
  SetNative(FunctionSlot, Result);
  SetConstructorParent(Result, Native(TNativeSlot.sFunctionFunction));
  InstallToStringTag(P, Name);
  SetOwnProperty(P, KeyOfName(Str[sConstructor]), Result, kDontEnum or kReadOnly);
  if ObjectPrototype = TNativeSlot.sLast then
    Exit;
  { these two know each other }
  AddProperty(P, KeyOfName(Str[sPrototype]), Native(ObjectPrototype), kDontEnum or kReadOnly);
  AddProperty(Native(ObjectPrototype), KeyOfName(Str[sConstructor]), P, kDontEnum or kReadOnly);
end;

procedure InstallFunctionFunction;
var
  F, P: TTagged;
begin
  P := Native(TNativeSlot.sFunctionPrototype);
  F := InstallConstructor(Global, 'Function', FunctionConstructor, 1, P);
  SetNative(TNativeSlot.sFunctionFunction, F);
  HideInStacks(InstallFunction(P, 'apply', ProtoApply, 2));
  InstallFunction(P, 'bind', ProtoBind, 1);
  HideInStacks(InstallFunction(P, 'call', ProtoCall, 1));
  InstallFunction(P, 'toString', ProtoToString, 0);
  InstallAccessor(P, 'arguments', GetArguments, SetLegacy);
  InstallAccessor(P, 'caller', GetCaller, SetLegacy);
  SetNative(TNativeSlot.sFunctionHasInstance, InstallFunction(P, Sym[yHasInstance], '[Symbol.hasInstance]',
    ProtoHasInstance, 1, kDontEnum or kDontDelete or kReadOnly));

  InstallRelative('GeneratorFunction', GeneratorFunctionConstructor, TNativeSlot.sGeneratorFunctionPrototype,
    TNativeSlot.sGeneratorFunction, TNativeSlot.sGeneratorPrototype);
  InstallRelative('AsyncGeneratorFunction', AsyncGeneratorFunctionConstructor,
    TNativeSlot.sAsyncGeneratorFunctionPrototype, TNativeSlot.sAsyncGeneratorFunction,
    TNativeSlot.sAsyncGeneratorPrototype);
  InstallRelative('AsyncFunction', AsyncFunctionConstructor, TNativeSlot.sAsyncFunctionPrototype,
    TNativeSlot.sAsyncFunctionFunction, TNativeSlot.sLast);
end;

{ when it is not called by its name: it sees nothing but global variables }
function GlobalEval(const A: TArguments): TTagged;
begin
  Result := A[0];
  if IsString(Result) then
    Result := Call(NewEvalFunction(Result, CurrentNativeContext, 0, False, 0), NativeOf(CurrentNativeContext,
      TNativeSlot.sGlobalProxy));
end;

procedure InstallGlobalEval;
begin
  SetNative(TNativeSlot.sGlobalEval, InstallFunction(Global, 'eval', GlobalEval, 1));
end;

end.
