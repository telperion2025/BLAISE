{ v8.interpreter - runs bytecode, and calls functions. After Chromium 150's v8/src/interpreter/interpreter.*,
  interpreter-generator.cc, interpreter-assembler.*, v8/src/builtins/<processor>/builtins-<processor>.cc (calls),
  v8/src/execution/execution.cc and v8/src/builtins/proxy-apply.tq and proxy-construct.tq. Copyright 2015 the V8 project
  authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: V8 makes a piece of machine code for each bytecode when it is built. This is a loop with a
  case, and scripts that call each other stay in it. }
unit v8.interpreter;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$modeswitch nestedprocvars}{$macro on}{$Q-}{$R-}{$goto on}
{$excessprecision off}{$minfpconstprec 64}
{ operands of the three sizes }
{$warn 6018 off}

interface

uses
  v8.objects;

{ of a generator that waits. Value is what yield gives there, and Mode one of the three below. The result is what it
  yields, or returns once it is closed }
function ResumeGenerator(Generator, Value: TTagged; Mode: LongInt): TTagged;
{ with a context of its own. For scripts and what eval compiles }
function CallWithContext(Function_, Receiver, Context: TTagged): TTagged;
{ sets what v8.execution has }
procedure InitializeInterpreter;

const
  kResumeNext = 0;
  kResumeReturn = 1;
  kResumeThrow = 2;

implementation

uses
  v8.bytecode_array_builder, v8.bytecodes, v8.builtins, v8.compiler, v8.contexts, v8.execution, v8.feedback_vector,
    v8.frames, v8.globals,
  v8.ic, v8.isolate, v8.iterator, v8.js_objects, v8.message_template, v8.messages, v8.object_, v8.roots, v8.runtime,
  v8.runtime_functions, v8.runtime_literals, v8.runtime_object, v8.runtime_scopes, v8.string_;

{ --- operands --- }

{ Operands without a sign, of 1, 2 or 4 bytes. They need not lie at even addresses. }
function U1(P: PByte): LongInt; inline;
begin
  Result := P^;
end;

function U2(P: PByte): LongInt; inline;
begin
  Result := unaligned(PWord(P)^);
end;

function U4(P: PByte): LongInt; inline;
begin
  Result := unaligned(PLongInt(P)^);
end;

{ Registers and small numbers, which have a sign. }
function R1(P: PByte): PtrInt; inline;
begin
  Result := PShortInt(P)^;
end;

function R2(P: PByte): PtrInt; inline;
begin
  Result := unaligned(PSmallInt(P)^);
end;

function R4(P: PByte): PtrInt; inline;
begin
  Result := unaligned(PLongInt(P)^);
end;

{ --- frames --- }

{ whether a store may not fail in silence. A class in a sloppy function is strict }
function IsStrictStore(Base: PTagged; Slot: LongInt): Boolean; inline;
begin
  Result := TFeedbackSlotKind(PByteArray(At(Shared(JSFunction(Base[kFrameClosure]).Shared).FeedbackMetadata)).
    Bytes[4 + Slot]) in [TFeedbackSlotKind.kStoreGlobalStrict, TFeedbackSlotKind.kSetNamedStrict,
    TFeedbackSlotKind.kSetKeyedStrict];
end;


{ A class can only be used with new. The error is one of the realm that the class is from. }
procedure ThrowClassConstructorCalled(Callee: TTagged);
begin
  CurrentNativeContext := FunctionRealm(Callee);
  if StringLength(FunctionName(Callee)) = 0 then
    ThrowTypeError(TMessageTemplate.kAnonymousConstructorNonCallable);
  ThrowTypeError(TMessageTemplate.kConstructorNonCallable, FunctionName(Callee));
end;

{ Callee has bytecode. ValueTop is where it goes. NewTarget is what its register gets }
procedure PushFrame(var S: TActivation; Callee, Receiver, NewTarget: TTagged; Args: PTagged; Count, Link: LongInt);
var
  F: PSharedFunctionInfo;
  Code: PBytecodeArray;
  Feedback: PFixedArray;
  Base, P: PTagged;
  I, Slots: LongInt;
begin
  F := Shared(JSFunction(Callee).Shared);
  if F.FunctionData = 0 then
    CompileShared(JSFunction(Callee).Shared);
  Code := At(F.FunctionData);
  if (JSFunction(Callee).FeedbackCell <> 0) and (PFeedbackCell(At(JSFunction(Callee).FeedbackCell)).Value <> 0) then
    Feedback := At(PFeedbackCell(At(JSFunction(Callee).FeedbackCell)).Value)
  else
    Feedback := EnsureFeedback(Callee);
  { Parameters that were not given are undefined. Those beyond the formal ones are kept too, for "arguments". }
  Slots := F.FormalParameterCount;
  if Slots < Count then
    Slots := Count;
  if ValueTop + Slots + kFrameFixedSize + Code.RegisterCount > ValueLimit then
    ThrowRangeError(TMessageTemplate.kStackOverflow);
  if not (TSharedFlag.kIsStrict in F.Flags) and not IsReceiver(Receiver) then
  begin
    { a function that is not strict always has an object }
    if Receiver <> TheHoleValue then
      if IsNullOrUndefined(Receiver) then
        Receiver := NativeOf(MapOf(Callee).NativeContext, TNativeSlot.sGlobalProxy)
      else
      begin
        CurrentNativeContext := MapOf(Callee).NativeContext;
        Receiver := ToObject(Receiver);
      end;
  end;
  { nothing below throws }
  P := ValueTop;
  { The last argument goes first, so that the first one is next to the frame. }
  for I := Slots - 1 downto Count do
  begin
    P^ := UndefinedValue;
    Inc(P);
  end;
  for I := Count - 1 downto 0 do
  begin
    P^ := Args[I];
    Inc(P);
  end;
  Base := P + kFrameFixedSize;
  Base[kFrameReceiver] := Receiver;
  Base[kFrameAccumulator] := 0;
  Base[kFrameLink] := Smi(Link);
  Base[kFrameContext] := JSFunction(Callee).Context;
  Base[kFrameClosure] := Callee;
  Base[kFrameArgumentCount] := Smi(Count);
  Base[kFrameBytecode] := TaggedOf(Code);
  Base[kFrameOffset] := 0;
  Base[kFrameFeedback] := TaggedOf(Feedback);
  FillDWord(Base[0], Code.RegisterCount, UndefinedValue);
  if Code.NewTargetOrGenerator <> kNoNewTargetRegister then
    Base[Code.NewTargetOrGenerator] := NewTarget;
  ValueTop := Base + Code.RegisterCount;
  S.Base := Base;
  S.PC := @Code.Bytes[0];
  CurrentNativeContext := MapOf(Callee).NativeContext;
end;

{ --- calls --- }

{ Calls a function that is written in Pascal. It gets an entry in the chain of activations, which stack traces show. }
function CallBuiltin(Callee, Receiver, NewTarget: TTagged; Args: PTagged; Count: LongInt): TTagged;
var
  A: TArguments;
  S: TActivation;
  Native_: TTagged;
begin
  CheckStack;
  S.Previous := CurrentFrame;
  S.Base := nil;
  S.Callee := Callee;
  S.Receiver := Receiver;
  S.IsConstruct := NewTarget <> UndefinedValue;
  A.Callee := Callee;
  A.Receiver := Receiver;
  A.NewTarget := NewTarget;
  A.Items := Args;
  A.Count := Count;
  Native_ := CurrentNativeContext;
  CurrentFrame := @S;
  CurrentNativeContext := MapOf(Callee).NativeContext;
  Result := Builtins[SmiValue(Shared(JSFunction(Callee).Shared).FunctionData)](A);
  CurrentNativeContext := Native_;
  CurrentFrame := S.Previous;
end;

{ Args of a bound function, and then these }
function JoinArguments(Bound: TTagged; Args: PTagged; Count: LongInt): TTagged;
var
  First: PFixedArray;
begin
  First := FixedArray(PJSBoundFunction(At(Bound)).BoundArguments);
  Result := NewFixedArray(First.Length + Count);
  if First.Length > 0 then
    Move(First.Items[0], FixedArray(Result).Items[0], First.Length * kTaggedSize);
  if Count > 0 then
    Move(Args^, FixedArray(Result).Items[First.Length], Count * kTaggedSize);
end;

{ The arguments as an array. }
function ListOf(Args: PTagged; Count: LongInt): TTagged;
begin
  Result := NewFixedArray(Count);
  if Count > 0 then
    Move(Args^, FixedArray(Result).Items[0], Count * kTaggedSize);
end;

{ undefined if the proxy has none }
function ProxyTrap(Proxy: TTagged; Name: PAnsiChar; out Handler, Target: TTagged): TTagged;
begin
  CheckStack;
  { looking for the function may revoke the proxy }
  Handler := PJSProxy(At(Proxy)).Handler;
  Target := PJSProxy(At(Proxy)).Target;
  if Handler = NullValue then
    ThrowTypeError(TMessageTemplate.kProxyRevoked, InternalizeAscii(Name));
  Result := GetMethod(Handler, KeyOfName(InternalizeAscii(Name)));
end;

{ whoever is called in the end. True if a frame was pushed: then the interpreter goes on in it. Otherwise
  S.Accumulator has the result }
function Enter(var S: TActivation; Callee, Receiver: TTagged; Args: PTagged; Count, Link: LongInt): Boolean;
var
  F: PSharedFunctionInfo;
  Trap, Handler: TTagged;
  Three: array[0..2] of TTagged;
begin
  repeat
    if Callee and 1 <> 0 then
      case TypeOf(Callee) of
        TInstanceType.JS_FUNCTION:
          begin
            F := Shared(JSFunction(Callee).Shared);
            if IsClassConstructor(TFunctionKind(F.Kind)) then
              ThrowClassConstructorCalled(Callee);
            if (F.FunctionData and 1 = 0) and ((F.FunctionData <> 0) or (F.Script = 0)) then
            begin
              S.Accumulator := CallBuiltin(Callee, Receiver, UndefinedValue, Args, Count);
              Exit(False);
            end;
            PushFrame(S, Callee, Receiver, UndefinedValue, Args, Count, Link);
            Exit(True);
          end;
        { From bind(): the function behind it is called, with the arguments that were given to bind() first. }
        TInstanceType.JS_BOUND_FUNCTION:
          begin
            if FixedArray(PJSBoundFunction(At(Callee)).BoundArguments).Length > 0 then
            begin
              S.List := JoinArguments(Callee, Args, Count);
              Args := @FixedArray(S.List).Items[0];
              Count := FixedArray(S.List).Length;
            end;
            Receiver := PJSBoundFunction(At(Callee)).BoundThis;
            Callee := PJSBoundFunction(At(Callee)).Target;
            Continue;
          end;
        TInstanceType.JS_PROXY:
          if IsCallable(Callee) then
          begin
            Trap := ProxyTrap(Callee, 'apply', Handler, Three[0]);
            if Trap = UndefinedValue then
            begin
              Callee := Three[0];
              Continue;
            end;
            Three[1] := Receiver;
            Three[2] := ListOf(Args, Count);
            Three[2] := NewArrayWithElements(Three[2], Count);
            S.Accumulator := CallFunction(Trap, Handler, @Three[0], 3);
            Exit(False);
          end;
        TInstanceType.JS_API_OBJECT, TInstanceType.JS_SPECIAL_API_OBJECT:
          if IsCallable(Callee) then
          begin
            Callee := PJSApiObject(At(Callee)).CallHandler;
            Continue;
          end;
      end;
    ThrowCalledNonCallable(Callee);
  until False;
  Result := False;
end;

{ The same for new. The new object is made here, except for a class that extends another: there super() makes it. }
function EnterConstruct(var S: TActivation; Callee, NewTarget: TTagged; Args: PTagged; Count, Link: LongInt): Boolean;
var
  F: PSharedFunctionInfo;
  Trap, Handler, Receiver: TTagged;
  Three: array[0..2] of TTagged;
begin
  if not IsConstructor(Callee) then
    ThrowNotConstructor(Callee);
  repeat
    case TypeOf(Callee) of
      TInstanceType.JS_FUNCTION:
        begin
          F := Shared(JSFunction(Callee).Shared);
          if (F.FunctionData and 1 = 0) and ((F.FunctionData <> 0) or (F.Script = 0)) then
          begin
            S.Accumulator := CallBuiltin(Callee, TheHoleValue, NewTarget, Args, Count);
            Exit(False);
          end;
          Receiver := TheHoleValue;
          if not IsDerivedConstructor(TFunctionKind(F.Kind)) then
            Receiver := NewObjectFromConstructor(Callee, NewTarget);
          { something may have thrown before it has a frame }
          PushFrame(S, Callee, Receiver, NewTarget, Args, Count, Link or kLinkIsConstruct);
          Exit(True);
        end;
      TInstanceType.JS_BOUND_FUNCTION:
        begin
          if FixedArray(PJSBoundFunction(At(Callee)).BoundArguments).Length > 0 then
          begin
            S.List := JoinArguments(Callee, Args, Count);
            Args := @FixedArray(S.List).Items[0];
            Count := FixedArray(S.List).Length;
          end;
          { new.target is never the bound function itself. }
          if NewTarget = Callee then
            NewTarget := PJSBoundFunction(At(Callee)).Target;
          Callee := PJSBoundFunction(At(Callee)).Target;
        end;
      TInstanceType.JS_PROXY:
        begin
          Trap := ProxyTrap(Callee, 'construct', Handler, Three[0]);
          if Trap = UndefinedValue then
          begin
            Callee := Three[0];
            Continue;
          end;
          Three[1] := ListOf(Args, Count);
          Three[1] := NewArrayWithElements(Three[1], Count);
          Three[2] := NewTarget;
          S.Accumulator := CallFunction(Trap, Handler, @Three[0], 3);
          if not IsReceiver(S.Accumulator) then
            ThrowTypeError(TMessageTemplate.kProxyConstructNonObject, S.Accumulator);
          Exit(False);
        end;
    else
      ThrowNotConstructor(Callee);
    end;
  until False;
  Result := False;
end;

{ the same from a frame. Size is how long the bytecode is that calls }
function PrepareCall(var S: TActivation; Callee, Receiver: TTagged; Args: PTagged; Count, Size: LongInt): Boolean;
begin
  S.Base[kFrameOffset] := Smi(S.PC - PByte(@FrameBytecode(S.Base).Bytes[0]));
  Result := Enter(S, Callee, Receiver, Args, Count, Size shl kLinkLengthShift or LongInt(S.Base - ValueStack));
end;

function PrepareConstruct(var S: TActivation; Callee, NewTarget: TTagged; Args: PTagged; Count, Size: LongInt): Boolean;
begin
  S.Base[kFrameOffset] := Smi(S.PC - PByte(@FrameBytecode(S.Base).Bytes[0]));
  Result := EnterConstruct(S, Callee, NewTarget, Args, Count, Size shl kLinkLengthShift or
    LongInt(S.Base - ValueStack));
end;

{ --- the loop --- }

{ Runs the bytecode until the frame that was entered from Pascal returns. Calls from script to script stay in this loop,
  so they do not use the stack of the processor. }
procedure Run(var S: TActivation);
label
  Reload, Return_;
var
  PC: PByte;
  { Regs has them as bytecode numbers them }
  Base, Regs, Constants, Feedback, Slot: PTagged;
  Acc, A: TTagged;
  Value, Link: LongInt;
  Wide: Int64;
begin
  Acc := S.Accumulator;
{ Also when a function is entered or left, for then all of these are others. }
Reload:
  Base := S.Base;
  Regs := Base + kRegisterFileStart;
  PC := S.PC;
  Constants := @FixedArray(FrameBytecode(Base).Constants).Items[0];
  Feedback := @FixedArray(Base[kFrameFeedback]).Items[1];
  repeat
    S.PC := PC;
    case TBytecode(PC^) of
      { This prefix says that the operands of the next bytecode have two bytes each. The handlers are written once and
        included three times, for each size of the operands. }
      TBytecode.kWide:
        begin
          Inc(PC);
          S.PC := PC;
          case TBytecode(PC^) of
{$define kZ:=2}
{$define UO:=U2}
{$define RO:=R2}
{$I v8.interpreter_handlers.inc}
          else
            RunError(216);
          end;
        end;
      TBytecode.kExtraWide:
        begin
          Inc(PC);
          S.PC := PC;
          case TBytecode(PC^) of
{$define kZ:=4}
{$define UO:=U4}
{$define RO:=R4}
{$I v8.interpreter_handlers.inc}
          else
            RunError(216);
          end;
        end;
{$define kZ:=1}
{$define UO:=U1}
{$define RO:=R1}
{$I v8.interpreter_handlers.inc}
    else
      RunError(216);
    end;
  until False;
{ A function has returned Acc. }
Return_:
  Link := SmiValue(Base[kFrameLink]);
  { After new, what is no object is replaced by the new object. }
  if (Link and kLinkIsConstruct <> 0) and not IsReceiver(Acc) then
  begin
    if (Acc <> UndefinedValue) and
      IsDerivedConstructor(TFunctionKind(Shared(JSFunction(Base[kFrameClosure]).Shared).Kind)) then
      Acc := TheHoleValue
    else
      Acc := Base[kFrameReceiver];
    if Acc = TheHoleValue then
    begin
      { it is thrown where new is }
      { Back into the function that called, behind the bytecode of the call. }
      if Link and kLinkIsEntry = 0 then
        CurrentNativeContext := MapOf(ValueStack[Link and kLinkBaseMask + kFrameClosure]).NativeContext;
      ThrowTypeError(TMessageTemplate.kDerivedConstructorReturnedNonObject);
    end;
  end;
  if Link and kLinkIsEntry = 0 then
  begin
    Base := ValueStack + Link and kLinkBaseMask;
    S.Base := Base;
    S.PC := PByte(@FrameBytecode(Base).Bytes[0]) + SmiValue(Base[kFrameOffset]) + Link shr kLinkLengthShift;
    ValueTop := Base + FrameBytecode(Base).RegisterCount;
    CurrentNativeContext := MapOf(Base[kFrameClosure]).NativeContext;
    goto Reload;
  end;
  S.Accumulator := Acc;
end;

{ where a frame goes on after something was thrown, or nil }
function FindHandler(Base: PTagged; Offset: LongInt): PHandlerEntry;
var
  Table: PByteArray;
  H: PHandlerEntry;
  I: LongInt;
begin
  Result := nil;
  Table := At(FrameBytecode(Base).Handlers);
  H := @Table.Bytes[0];
  for I := 1 to Table.Length div SizeOf(THandlerEntry) do
  begin
    { the inner ones come later }
    if (Offset >= H.Start) and (Offset < H.Stop) then
      Result := H;
    Inc(H);
  end;
end;

{ False if none of the functions in S catches it }
function Unwind(var S: TActivation): Boolean;
var
  Offset, Link: LongInt;
  H: PHandlerEntry;
begin
  if IsTerminating then
    Exit(False);
  { Goes from frame to frame until one has a handler for the place where it is. }
  Offset := S.PC - PByte(@FrameBytecode(S.Base).Bytes[0]);
  repeat
    H := FindHandler(S.Base, Offset);
    if H <> nil then
      Break;
    Link := SmiValue(S.Base[kFrameLink]);
    if Link and kLinkIsEntry <> 0 then
      Exit(False);
    S.Base := ValueStack + Link and kLinkBaseMask;
    Offset := SmiValue(S.Base[kFrameOffset]);
  until False;
  { It goes on there, with what was thrown in the accumulator. }
  S.PC := PByte(@FrameBytecode(S.Base).Bytes[0]) + H.Target;
  S.Base[kFrameContext] := S.Base[H.Context];
  S.Accumulator := CaughtException;
  ValueTop := S.Base + FrameBytecode(S.Base).RegisterCount;
  CurrentNativeContext := MapOf(S.Base[kFrameClosure]).NativeContext;
  Result := True;
end;

{ from a frame that is there until it returns }
function Interpret(var S: TActivation): TTagged;

  procedure RunIt;
  begin
    Run(S);
  end;

begin
  repeat
    CurrentFrame := @S;
    if TryRun(RunIt) then
      Break;
    if not Unwind(S) then
      Rethrow;
  until False;
  Result := S.Accumulator;
end;

{ Makes an activation: one stay in the interpreter, which can run many frames. }
procedure Begin_(var S: TActivation); inline;
begin
  CheckStack;
  S.Previous := CurrentFrame;
  S.Base := nil;
  S.Callee := UndefinedValue;
  S.Accumulator := UndefinedValue;
  S.List := 0;
end;

{ Calls anything from Pascal. This is what CallFunction does. }
function CallAny(Callee, Receiver: TTagged; Args: PTagged; Count: LongInt): TTagged;
var
  S: TActivation;
  Top: PTagged;
  Native_: TTagged;
begin
  Begin_(S);
  Top := ValueTop;
  Native_ := CurrentNativeContext;
  if Enter(S, Callee, Receiver, Args, Count, kLinkIsEntry) then
    Result := Interpret(S)
  else
    Result := S.Accumulator;
  CurrentFrame := S.Previous;
  ValueTop := Top;
  CurrentNativeContext := Native_;
end;

{ The same with new. }
function ConstructAny(Callee: TTagged; Args: PTagged; Count: LongInt; NewTarget: TTagged): TTagged;
var
  S: TActivation;
  Top: PTagged;
  Native_: TTagged;
begin
  Begin_(S);
  Top := ValueTop;
  Native_ := CurrentNativeContext;
  if EnterConstruct(S, Callee, NewTarget, Args, Count, kLinkIsEntry) then
    Result := Interpret(S)
  else
    Result := S.Accumulator;
  CurrentFrame := S.Previous;
  ValueTop := Top;
  CurrentNativeContext := Native_;
end;

{ Calls a function with another context than the one it was made in. eval and modules need it. }
function CallWithContext(Function_, Receiver, Context: TTagged): TTagged;
var
  S: TActivation;
  Top: PTagged;
  Native_: TTagged;
begin
  Begin_(S);
  Top := ValueTop;
  Native_ := CurrentNativeContext;
  PushFrame(S, Function_, Receiver, UndefinedValue, nil, 0, kLinkIsEntry);
  S.Base[kFrameContext] := Context;
  Result := Interpret(S);
  CurrentFrame := S.Previous;
  ValueTop := Top;
  CurrentNativeContext := Native_;
end;

{ Goes on in a generator. Its registers were put away when it gave up control, and its own bytecode takes them back. }
function ResumeGenerator(Generator, Value: TTagged; Mode: LongInt): TTagged;
var
  S: TActivation;
  Top: PTagged;
  Native_: TTagged;
  G: PJSGeneratorObject;
begin
  Begin_(S);
  Top := ValueTop;
  Native_ := CurrentNativeContext;
  G := At(Generator);
  PushFrame(S, G.Function_, G.Receiver, Generator, @FixedArray(G.ParametersAndRegisters).Items[0],
    Shared(JSFunction(G.Function_).Shared).FormalParameterCount, kLinkIsEntry);
  G.Input := Value;
  G.ResumeMode := Smi(Mode);
  Result := Interpret(S);
  CurrentFrame := S.Previous;
  ValueTop := Top;
  CurrentNativeContext := Native_;
end;

procedure InitializeInterpreter;
begin
  CallFunction := CallAny;
  ConstructFunction := ConstructAny;
  InitializeRuntimeFunctions;
end;

end.
