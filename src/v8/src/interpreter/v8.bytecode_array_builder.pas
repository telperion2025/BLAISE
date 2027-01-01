{ v8.bytecode_array_builder - writes one bytecode after the other, with the registers and constants that they need.
  After Chromium 150's v8/src/interpreter/bytecode-array-builder.*, bytecode-label.*, interpreter-intrinsics.*.
  Copyright 2015 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt.
  What is different here: Emit writes any bytecode that needs nothing else. The original has a method for each. }
unit v8.bytecode_array_builder;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast, v8.ast_value_factory, v8.bytecode_array_writer, v8.bytecode_register_optimizer, v8.bytecodes, v8.globals,
  v8.runtime, v8.token, v8.zone;

type
  { runtime functions that have a bytecode for them }
  TIntrinsicId = (kAsyncFunctionAwait, kAsyncFunctionEnter, kAsyncFunctionReject, kAsyncFunctionResolve,
    kAsyncGeneratorAwait, kAsyncGeneratorReject, kAsyncGeneratorResolve, kAsyncGeneratorYieldWithAwait,
    kCreateJSGeneratorObject, kGeneratorGetResumeMode, kGeneratorClose, kGetImportMetaObject, kCopyDataProperties,
    kCopyDataPropertiesWithExcludedPropertiesOnStack, kCreateIterResultObject, kCreateAsyncFromSyncIterator);

  { is it already true or false? }
  TToBooleanMode = (kConvertToBoolean, kAlreadyBoolean);

  { where several jumps go to }
  TBytecodeLabels = class(TZoneObject)
  private
    FLabels: TZoneList<TBytecodeLabel>;
    { True once Bind has given all of them the same place }
    FIsBound: Boolean;
  public
    { one more jump to the same place; Bind gives all of them their target }
    function New: TBytecodeLabel;
    function IsEmpty: Boolean; inline;
    property IsBound: Boolean read FIsBound;
  end;

  TBytecodeArrayBuilder = class(TRegisterTransferWriter)
  private
    FConstants: TConstantArrayBuilder;
    FWriter: TBytecodeArrayWriter;
    FAllocator: TBytecodeRegisterAllocator;
    { leaves out loads and moves that change nothing, and calls EmitLdar, EmitStar and EmitMov for those that must
      be }
    FOptimizer: TBytecodeRegisterOptimizer;
    { the latest place in the script that no bytecode has yet, and one that was due for a move which may never be
      written }
    FLatest, FDeferred: TBytecodeSourceInfo;
    { with how many registers at most a function is called: so much must be free on the stack }
    FMaxArguments: LongInt;
    { how many so far can throw }
    FThrowingCount: LongInt;
    { the place for this bytecode, if it needs one; then it is used up }
    function TakePosition(Code: TBytecode): TBytecodeSourceInfo;
    procedure DeferPosition(Code: TBytecode);
    procedure AttachDeferredPosition(var Node: TBytecodeNode);
    procedure WriteNode(var Node: TBytecodeNode);
    { a bytecode with the optimizer asked about each of its registers }
    procedure MakeNode(out Node: TBytecodeNode; Code: TBytecode; const Operands: array of LongInt);
    function GetRemainderOfBlockIsDead: Boolean; inline;
  public
    { ParameterCount with the receiver }
    constructor Create(ParameterCount, LocalCount: LongInt);
    { the optimizer has decided that these are needed }
    procedure EmitLdar(Input: TRegister); override;
    procedure EmitStar(Output: TRegister); override;
    procedure EmitMov(Input, Output: TRegister); override;

    { registers are given as they are, lists by their first one }
    procedure Emit(Code: TBytecode; const Operands: array of LongInt); overload;
    procedure Emit(Code: TBytecode); overload;
    { with the number of the constant that has this name before the last operand, the place for feedback }
    procedure EmitNamed(Code: TBytecode; Reg: TRegister; Name: TAstRawString; Slot: LongInt);

    { "load" is into the accumulator, "store" from there }
    procedure LoadRegister(Reg: TRegister);
    procedure StoreRegister(Reg: TRegister);
    procedure MoveRegister(Source, Target: TRegister);
    procedure LoadSmi(Value: LongInt);
    procedure LoadNumber(Value: Double);
    procedure LoadString(Value: TAstRawString);
    procedure LoadConstant(Entry: LongInt); inline;
    procedure LoadUndefined; inline;
    procedure LoadTheHole; inline;
    procedure LoadTrue; inline;
    procedure LoadFalse; inline;
    { the constant with this string }
    function EntryOf(Name: TAstRawString): LongInt; inline;
    procedure LoadGlobal(Name: TAstRawString; Slot: LongInt; IsInsideTypeof: Boolean);
    { Depth contexts further out than the one in Context }
    procedure LoadContextSlot(Context: TRegister; Variable: TVariable; Depth: LongInt);
    procedure StoreContextSlot(Context: TRegister; Variable: TVariable; Depth: LongInt);

    { the accumulator is the right side }
    procedure BinaryOperation(Op: TToken; Left: TRegister; Slot: LongInt);
    procedure BinaryOperationSmi(Op: TToken; Right, Slot: LongInt);
    procedure UnaryOperation(Op: TToken; Slot: LongInt);
    procedure LogicalNot(Mode: TToBooleanMode);
    { Slot is only for instanceof and in }
    procedure CompareOperation(Op: TToken; Left: TRegister; Slot: LongInt = 0);
    procedure CompareReference(Left: TRegister); inline;
    procedure CompareNil(Op: TToken; Nil_: TNilValue);

    { the first of Arguments is the receiver }
    procedure CallProperty(Callable: TRegister; const Arguments: TRegisterList; Slot: LongInt);
    { undefined is the receiver, and is not among Arguments }
    procedure CallUndefinedReceiver(Callable: TRegister; const Arguments: TRegisterList; Slot: LongInt);
    procedure CallRuntime(Id: TRuntimeFunctionId; const Arguments: TRegisterList); overload;
    procedure CallRuntime(Id: TRuntimeFunctionId; Argument: TRegister); overload;
    procedure CallRuntime(Id: TRuntimeFunctionId); overload;

    procedure Bind(ALabel: TBytecodeLabel); overload;
    procedure Bind(Labels: TBytecodeLabels); overload;
    procedure Bind(JumpTable: TBytecodeJumpTable; CaseValue: LongInt); overload;
    { the place to which JumpLoop goes back }
    procedure BindLoopHeader(out LoopHeader: TBytecodeLoopHeader);
    { also with a condition, but one without operands }
    procedure Jump(ALabel: TBytecodeLabel; Code: TBytecode = TBytecode.kJump);
    procedure JumpIfTrue(Mode: TToBooleanMode; ALabel: TBytecodeLabel);
    procedure JumpIfFalse(Mode: TToBooleanMode; ALabel: TBytecodeLabel);
    procedure JumpIfNil(ALabel: TBytecodeLabel; Op: TToken; Nil_: TNilValue);
    procedure JumpIfNotNil(ALabel: TBytecodeLabel; Op: TToken; Nil_: TNilValue);
    procedure JumpIfForInDone(ALabel: TBytecodeLabel; Index, CacheLength: TRegister);
    { back to LoopHeader. LoopDepth says how many loops are around it, for the decision to compile it better while
      it runs }
    procedure JumpLoop(const LoopHeader: TBytecodeLoopHeader; LoopDepth, Position, Slot: LongInt);
    { for a jump by number: Size places to go to, for the numbers from Base on }
    function NewJumpTable(Size, Base: LongInt): TBytecodeJumpTable;
    procedure TrimJumpTable(JumpTable: TBytecodeJumpTable; Size: LongInt);
    procedure SwitchOnSmi(JumpTable: TBytecodeJumpTable);
    { where a generator goes on, by the number it was stopped with. Falls through if it has not begun }
    procedure SwitchOnGeneratorState(Generator: TRegister; JumpTable: TBytecodeJumpTable);

    { a handler catches what is thrown between begin and end, and goes on at the mark }
    function NewHandler: LongInt; inline;
    procedure MarkHandler(Handler: LongInt; Prediction: TCatchPrediction);
    procedure MarkTryBegin(Handler: LongInt; Context: TRegister);
    procedure MarkTryEnd(Handler: LongInt);
    { nothing in its region can throw }
    procedure DropHandler(Handler: LongInt); inline;

    { where in the script the next bytecode comes from. -1 changes nothing. Expressions give way to statements }
    procedure SetStatementPosition(Position: LongInt; IsBreakable: Boolean = True);
    procedure SetExpressionPosition(Position: LongInt);
    procedure SetFunctionStartPosition(Position: LongInt);
    { one at Start or later is taken away, and can be put back }
    function PopPosition(Start: LongInt; out Info: TBytecodeSourceInfo): Boolean;
    procedure PushPosition(const Info: TBytecodeSourceInfo);

    function NewRegister: TRegister; inline;
    function NewRegisterList(Count: LongInt): TRegisterList; inline;
    procedure UpdateMaxArguments(Count: LongInt); inline;
    { all that is still to be written, at the end }
    procedure Finish; virtual;
    function RegisterCount: LongInt;

    property Allocator: TBytecodeRegisterAllocator read FAllocator;
    property Optimizer: TBytecodeRegisterOptimizer read FOptimizer;
    property Constants: TConstantArrayBuilder read FConstants;
    property Writer: TBytecodeArrayWriter read FWriter;
    property MaxArguments: LongInt read FMaxArguments;
    property ThrowingCount: LongInt read FThrowingCount;
    property RemainderOfBlockIsDead: Boolean read GetRemainderOfBlockIsDead;
  end;

function FindIntrinsic(Id: TRuntimeFunctionId; out Intrinsic: TIntrinsicId): Boolean;

const
  { what InvokeIntrinsic runs }
  kIntrinsicFunctions: array[TIntrinsicId] of TRuntimeFunctionId = (TRuntimeFunctionId.kInlineAsyncFunctionAwait,
    TRuntimeFunctionId.kInlineAsyncFunctionEnter, TRuntimeFunctionId.kInlineAsyncFunctionReject,
    TRuntimeFunctionId.kInlineAsyncFunctionResolve, TRuntimeFunctionId.kInlineAsyncGeneratorAwait,
    TRuntimeFunctionId.kInlineAsyncGeneratorReject, TRuntimeFunctionId.kInlineAsyncGeneratorResolve,
    TRuntimeFunctionId.kInlineAsyncGeneratorYieldWithAwait, TRuntimeFunctionId.kInlineCreateJSGeneratorObject,
    TRuntimeFunctionId.kInlineGeneratorGetResumeMode, TRuntimeFunctionId.kInlineGeneratorClose,
    TRuntimeFunctionId.kInlineGetImportMetaObject, TRuntimeFunctionId.kInlineCopyDataProperties,
    TRuntimeFunctionId.kInlineCopyDataPropertiesWithExcludedPropertiesOnStack,
    TRuntimeFunctionId.kInlineCreateIterResultObject, TRuntimeFunctionId.kInlineCreateAsyncFromSyncIterator);

implementation

function FindIntrinsic(Id: TRuntimeFunctionId; out Intrinsic: TIntrinsicId): Boolean;
var
  Candidate: TIntrinsicId;
begin
  Intrinsic := Low(TIntrinsicId);
  { there are only a few, so one after the other will do }
  for Candidate := Low(TIntrinsicId) to High(TIntrinsicId) do
    if kIntrinsicFunctions[Candidate] = Id then
    begin
      Intrinsic := Candidate;
      Exit(True);
    end;
  Result := False;
end;

{ --- TBytecodeLabels --- }

function TBytecodeLabels.New: TBytecodeLabel;
begin
  Result := TBytecodeLabel.Create;
  FLabels.Add(Result);
end;

function TBytecodeLabels.IsEmpty: Boolean;
begin
  Result := FLabels.Count = 0;
end;

{ --- TBytecodeArrayBuilder --- }

constructor TBytecodeArrayBuilder.Create(ParameterCount, LocalCount: LongInt);
begin
  FConstants := TConstantArrayBuilder.Create;
  FWriter := TBytecodeArrayWriter.Create(FConstants);
  FAllocator := TBytecodeRegisterAllocator.Create(LocalCount);
  { the optimizer writes through this object, so both need each other }
  FOptimizer := TBytecodeRegisterOptimizer.Create(FAllocator, LocalCount, ParameterCount, Self);
end;

function TBytecodeArrayBuilder.GetRemainderOfBlockIsDead: Boolean;
begin
  Result := FWriter.RemainderOfBlockIsDead;
end;

{ --- writing --- }

function TBytecodeArrayBuilder.TakePosition(Code: TBytecode): TBytecodeSourceInfo;
begin
  { that of an expression is only needed where something can happen }
  if FLatest.IsStatement or FLatest.IsExpression and (not IsWithoutExternalSideEffects(Code) or
    IsJumpIfToBoolean(Code)) then
  begin
    Result := FLatest;
    FLatest.Invalidate;
  end
  else
  begin
    Result := Default(TBytecodeSourceInfo);
    Result.Invalidate;
  end;
end;

procedure TBytecodeArrayBuilder.DeferPosition(Code: TBytecode);
var
  Info: TBytecodeSourceInfo;
begin
  Info := TakePosition(Code);
  if Info.IsValid then
    FDeferred := Info;
end;

procedure TBytecodeArrayBuilder.AttachDeferredPosition(var Node: TBytecodeNode);
begin
  if not FDeferred.IsValid then
    Exit;
  { the bytecode has no place of its own, so it gets the one that waits }
  if not Node.SourceInfo.IsValid then
    Node.SourceInfo := FDeferred
  else if FDeferred.IsStatement and Node.SourceInfo.IsExpression then
    { its own place, but one where a debugger can stop, as the lost one was }
    Node.SourceInfo.MakeStatement(Node.SourceInfo.Position);
  FDeferred.Invalidate;
end;

procedure TBytecodeArrayBuilder.WriteNode(var Node: TBytecodeNode);
begin
  AttachDeferredPosition(Node);
  { only these can throw: BuildTryCatch counts them }
  if not IsWithoutExternalSideEffects(Node.Code) then
    Inc(FThrowingCount);
  FWriter.Write(Node);
end;

procedure TBytecodeArrayBuilder.EmitLdar(Input: TRegister);
var
  Node: TBytecodeNode;
begin
  Node.Init(TBytecode.kLdar);
  Node.SetOperand(0, RegisterToOperand(Input));
  WriteNode(Node);
end;

procedure TBytecodeArrayBuilder.EmitStar(Output: TRegister);
var
  Node: TBytecodeNode;
begin
  { the first sixteen registers have a bytecode each, which needs no operand. They are numbered downwards }
  if (Output >= 0) and (Output <= 15) then
    Node.Init(TBytecode(Ord(TBytecode.kStar0) - Output))
  else
  begin
    Node.Init(TBytecode.kStar);
    Node.SetOperand(0, RegisterToOperand(Output));
  end;
  WriteNode(Node);
end;

procedure TBytecodeArrayBuilder.EmitMov(Input, Output: TRegister);
var
  Node: TBytecodeNode;
begin
  Node.Init(TBytecode.kMov);
  Node.SetOperand(0, RegisterToOperand(Input));
  Node.SetOperand(1, RegisterToOperand(Output));
  WriteNode(Node);
end;

procedure TBytecodeArrayBuilder.MakeNode(out Node: TBytecodeNode; Code: TBytecode;
  const Operands: array of LongInt);
var
  I, Value: LongInt;
begin
  Assert(Length(Operands) = OperandCount(Code));
  { first of all, as this can write moves that belong before it }
  FOptimizer.PrepareForBytecode(Code);
  Node.Init(Code);
  Node.SourceInfo := TakePosition(Code);
  for I := 0 to High(Operands) do
  begin
    Value := Operands[I];
    { a register that is read may be another one now that has the same value, and one that is written must be ready
      for that }
    case kBytecodes[Code].Operands[I] of
      TOperandType.kReg:
        Value := FOptimizer.GetInputRegister(Value);
      { how many there are is the operand behind it }
      TOperandType.kRegList:
        Value := FOptimizer.GetInputRegisters(Value, Operands[I + 1]);
      TOperandType.kRegPair:
        Value := FOptimizer.GetInputRegisters(Value, 2);
      TOperandType.kRegOut, TOperandType.kRegInOut:
        FOptimizer.PrepareOutputRegister(Value);
      TOperandType.kRegOutList:
        FOptimizer.PrepareOutputRegisters(Value, Operands[I + 1]);
      TOperandType.kRegOutPair:
        FOptimizer.PrepareOutputRegisters(Value, 2);
      TOperandType.kRegOutTriple:
        FOptimizer.PrepareOutputRegisters(Value, 3);
    end;
    if IsRegisterOperand(kBytecodes[Code].Operands[I]) then
      Value := RegisterToOperand(Value);
    Node.SetOperand(I, Value);
  end;
end;

procedure TBytecodeArrayBuilder.Emit(Code: TBytecode; const Operands: array of LongInt);
var
  Node: TBytecodeNode;
begin
  MakeNode(Node, Code, Operands);
  WriteNode(Node);
end;

procedure TBytecodeArrayBuilder.Emit(Code: TBytecode);
begin
  Emit(Code, []);
end;

procedure TBytecodeArrayBuilder.EmitNamed(Code: TBytecode; Reg: TRegister; Name: TAstRawString; Slot: LongInt);
begin
  Emit(Code, [Reg, EntryOf(Name), Slot]);
end;

{ --- loading and storing --- }

procedure TBytecodeArrayBuilder.LoadRegister(Reg: TRegister);
begin
  { the optimizer may leave the load out; then the next bytecode gets the place in the script }
  DeferPosition(TBytecode.kLdar);
  FOptimizer.DoLdar(Reg);
end;

procedure TBytecodeArrayBuilder.StoreRegister(Reg: TRegister);
begin
  DeferPosition(TBytecode.kStar);
  FOptimizer.DoStar(Reg);
end;

procedure TBytecodeArrayBuilder.MoveRegister(Source, Target: TRegister);
begin
  DeferPosition(TBytecode.kMov);
  FOptimizer.DoMov(Source, Target);
end;

procedure TBytecodeArrayBuilder.LoadSmi(Value: LongInt);
begin
  if Value = 0 then
    Emit(TBytecode.kLdaZero)
  else
    Emit(TBytecode.kLdaSmi, [Value]);
end;

procedure TBytecodeArrayBuilder.LoadNumber(Value: Double);
begin
  { -0 is no Smi }
  if (Value >= -1073741824) and (Value <= 1073741823) and (Trunc(Value) = Value) and
    ((Value <> 0) or (PInt64(@Value)^ = 0)) then
    LoadSmi(Trunc(Value))
  else
    LoadConstant(FConstants.InsertNumber(Value));
end;

procedure TBytecodeArrayBuilder.LoadString(Value: TAstRawString);
begin
  LoadConstant(EntryOf(Value));
end;

procedure TBytecodeArrayBuilder.LoadConstant(Entry: LongInt);
begin
  Emit(TBytecode.kLdaConstant, [Entry]);
end;

procedure TBytecodeArrayBuilder.LoadUndefined;
begin
  Emit(TBytecode.kLdaUndefined, []);
end;

procedure TBytecodeArrayBuilder.LoadTheHole;
begin
  Emit(TBytecode.kLdaTheHole, []);
end;

procedure TBytecodeArrayBuilder.LoadTrue;
begin
  Emit(TBytecode.kLdaTrue, []);
end;

procedure TBytecodeArrayBuilder.LoadFalse;
begin
  Emit(TBytecode.kLdaFalse, []);
end;

function TBytecodeArrayBuilder.EntryOf(Name: TAstRawString): LongInt;
begin
  Result := FConstants.InsertNode(TConstantKind.kRawString, Name);
end;

procedure TBytecodeArrayBuilder.LoadGlobal(Name: TAstRawString; Slot: LongInt; IsInsideTypeof: Boolean);
begin
  if IsInsideTypeof then
    Emit(TBytecode.kLdaGlobalInsideTypeof, [EntryOf(Name), Slot])
  else
    Emit(TBytecode.kLdaGlobal, [EntryOf(Name), Slot]);
end;

procedure TBytecodeArrayBuilder.LoadContextSlot(Context: TRegister; Variable: TVariable; Depth: LongInt);
var
  IsCurrent: Boolean;
begin
  IsCurrent := (Context = kContextRegister) and (Depth = 0);
  { one that never changes can be remembered by the compiler }
  if Variable.MaybeAssigned = TMaybeAssignedFlag.kNotAssigned then
    if IsCurrent then
      Emit(TBytecode.kLdaImmutableCurrentContextSlot, [Variable.Index])
    else
      Emit(TBytecode.kLdaImmutableContextSlot, [Context, Variable.Index, Depth])
  else if IsCurrent then
    Emit(TBytecode.kLdaCurrentContextSlotNoCell, [Variable.Index])
  else
    Emit(TBytecode.kLdaContextSlotNoCell, [Context, Variable.Index, Depth]);
end;

procedure TBytecodeArrayBuilder.StoreContextSlot(Context: TRegister; Variable: TVariable; Depth: LongInt);
begin
  if (Context = kContextRegister) and (Depth = 0) then
    Emit(TBytecode.kStaCurrentContextSlotNoCell, [Variable.Index])
  else
    Emit(TBytecode.kStaContextSlotNoCell, [Context, Variable.Index, Depth]);
end;

{ --- operators --- }

procedure TBytecodeArrayBuilder.BinaryOperation(Op: TToken; Left: TRegister; Slot: LongInt);
var
  Code: TBytecode;
begin
  case Op of
    TToken.kAdd: Code := TBytecode.kAdd;
    TToken.kSub: Code := TBytecode.kSub;
    TToken.kMul: Code := TBytecode.kMul;
    TToken.kDiv: Code := TBytecode.kDiv;
    TToken.kMod: Code := TBytecode.kMod;
    TToken.kExp: Code := TBytecode.kExp;
    TToken.kBitOr: Code := TBytecode.kBitwiseOr;
    TToken.kBitXor: Code := TBytecode.kBitwiseXor;
    TToken.kBitAnd: Code := TBytecode.kBitwiseAnd;
    TToken.kShl: Code := TBytecode.kShiftLeft;
    TToken.kSar: Code := TBytecode.kShiftRight;
  else
    Assert(Op = TToken.kShr);
    Code := TBytecode.kShiftRightLogical;
  end;
  Emit(Code, [Left, Slot]);
end;

procedure TBytecodeArrayBuilder.BinaryOperationSmi(Op: TToken; Right, Slot: LongInt);
var
  Code: TBytecode;
begin
  case Op of
    TToken.kAdd: Code := TBytecode.kAddSmi;
    TToken.kSub: Code := TBytecode.kSubSmi;
    TToken.kMul: Code := TBytecode.kMulSmi;
    TToken.kDiv: Code := TBytecode.kDivSmi;
    TToken.kMod: Code := TBytecode.kModSmi;
    TToken.kExp: Code := TBytecode.kExpSmi;
    TToken.kBitOr: Code := TBytecode.kBitwiseOrSmi;
    TToken.kBitXor: Code := TBytecode.kBitwiseXorSmi;
    TToken.kBitAnd: Code := TBytecode.kBitwiseAndSmi;
    TToken.kShl: Code := TBytecode.kShiftLeftSmi;
    TToken.kSar: Code := TBytecode.kShiftRightSmi;
  else
    Assert(Op = TToken.kShr);
    Code := TBytecode.kShiftRightLogicalSmi;
  end;
  Emit(Code, [Right, Slot]);
end;

procedure TBytecodeArrayBuilder.UnaryOperation(Op: TToken; Slot: LongInt);
var
  Code: TBytecode;
begin
  case Op of
    TToken.kInc: Code := TBytecode.kInc;
    TToken.kDec: Code := TBytecode.kDec;
    TToken.kAdd: Code := TBytecode.kToNumber;
    TToken.kSub: Code := TBytecode.kNegate;
  else
    Assert(Op = TToken.kBitNot);
    Code := TBytecode.kBitwiseNot;
  end;
  Emit(Code, [Slot]);
end;

procedure TBytecodeArrayBuilder.LogicalNot(Mode: TToBooleanMode);
begin
  if Mode = TToBooleanMode.kAlreadyBoolean then
    Emit(TBytecode.kLogicalNot)
  else
    Emit(TBytecode.kToBooleanLogicalNot);
end;

procedure TBytecodeArrayBuilder.CompareOperation(Op: TToken; Left: TRegister; Slot: LongInt);
var
  Code: TBytecode;
begin
  case Op of
    TToken.kEq: Code := TBytecode.kTestEqual;
    TToken.kEqStrict: Code := TBytecode.kTestEqualStrict;
    TToken.kLessThan: Code := TBytecode.kTestLessThan;
    TToken.kGreaterThan: Code := TBytecode.kTestGreaterThan;
    TToken.kLessThanEq: Code := TBytecode.kTestLessThanOrEqual;
    TToken.kGreaterThanEq: Code := TBytecode.kTestGreaterThanOrEqual;
    TToken.kInstanceOf: Code := TBytecode.kTestInstanceOf;
  else
    Assert(Op = TToken.kIn);
    Code := TBytecode.kTestIn;
  end;
  Emit(Code, [Left, Slot]);
end;

procedure TBytecodeArrayBuilder.CompareReference(Left: TRegister);
begin
  Emit(TBytecode.kTestReferenceEqual, [Left]);
end;

procedure TBytecodeArrayBuilder.CompareNil(Op: TToken; Nil_: TNilValue);
begin
  { == null is also true for undefined, and for document.all }
  if Op = TToken.kEq then
    Emit(TBytecode.kTestUndetectable)
  else if Nil_ = TNilValue.kUndefinedValue then
    Emit(TBytecode.kTestUndefined)
  else
    Emit(TBytecode.kTestNull);
end;

{ --- calls --- }

procedure TBytecodeArrayBuilder.CallProperty(Callable: TRegister; const Arguments: TRegisterList; Slot: LongInt);
begin
  { with few arguments there is a bytecode for just that many: no list is needed, and it is faster }
  case Arguments.Count of
    1: Emit(TBytecode.kCallProperty0, [Callable, Arguments[0], Slot]);
    2: Emit(TBytecode.kCallProperty1, [Callable, Arguments[0], Arguments[1], Slot]);
    3: Emit(TBytecode.kCallProperty2, [Callable, Arguments[0], Arguments[1], Arguments[2], Slot]);
  else
    Emit(TBytecode.kCallProperty, [Callable, Arguments.First, Arguments.Count, Slot]);
  end;
end;

procedure TBytecodeArrayBuilder.CallUndefinedReceiver(Callable: TRegister; const Arguments: TRegisterList;
  Slot: LongInt);
begin
  case Arguments.Count of
    0: Emit(TBytecode.kCallUndefinedReceiver0, [Callable, Slot]);
    1: Emit(TBytecode.kCallUndefinedReceiver1, [Callable, Arguments[0], Slot]);
    2: Emit(TBytecode.kCallUndefinedReceiver2, [Callable, Arguments[0], Arguments[1], Slot]);
  else
    Emit(TBytecode.kCallUndefinedReceiver, [Callable, Arguments.First, Arguments.Count, Slot]);
  end;
end;

procedure TBytecodeArrayBuilder.CallRuntime(Id: TRuntimeFunctionId; const Arguments: TRegisterList);
var
  Intrinsic: TIntrinsicId;
begin
  UpdateMaxArguments(Arguments.Count);
  { it has a bytecode of its own, which is faster than a call }
  if FindIntrinsic(Id, Intrinsic) then
    Emit(TBytecode.kInvokeIntrinsic, [Ord(Intrinsic), Arguments.First, Arguments.Count])
  else
    Emit(TBytecode.kCallRuntime, [Ord(Id), Arguments.First, Arguments.Count]);
end;

procedure TBytecodeArrayBuilder.CallRuntime(Id: TRuntimeFunctionId; Argument: TRegister);
begin
  CallRuntime(Id, TRegisterList.Create(Argument, 1));
end;

procedure TBytecodeArrayBuilder.CallRuntime(Id: TRuntimeFunctionId);
begin
  { no arguments: any register will do as the first }
  CallRuntime(Id, TRegisterList.Create(0, 0));
end;

procedure TBytecodeArrayBuilder.UpdateMaxArguments(Count: LongInt);
begin
  if Count > FMaxArguments then
    FMaxArguments := Count;
end;

{ --- jumps --- }

procedure TBytecodeArrayBuilder.Bind(ALabel: TBytecodeLabel);
begin
  { nobody jumps here, so it is no place where anything changes }
  if not ALabel.HasJump then
    Exit;
  { whoever jumps here knows nothing of what the optimizer has kept back, or of what is in the accumulator }
  FOptimizer.Flush;
  FOptimizer.AccumulatorHint := kAnyHint;
  FWriter.BindLabel(ALabel);
end;

procedure TBytecodeArrayBuilder.Bind(Labels: TBytecodeLabels);
var
  I: LongInt;
begin
  Labels.FIsBound := True;
  for I := 0 to Labels.FLabels.Count - 1 do
    Bind(Labels.FLabels[I]);
end;

procedure TBytecodeArrayBuilder.Bind(JumpTable: TBytecodeJumpTable; CaseValue: LongInt);
begin
  FOptimizer.Flush;
  FOptimizer.AccumulatorHint := kAnyHint;
  FWriter.BindJumpTableEntry(JumpTable, CaseValue);
end;

procedure TBytecodeArrayBuilder.BindLoopHeader(out LoopHeader: TBytecodeLoopHeader);
begin
  FOptimizer.Flush;
  FOptimizer.AccumulatorHint := kAnyHint;
  FWriter.BindLoopHeader(LoopHeader);
end;

procedure TBytecodeArrayBuilder.Jump(ALabel: TBytecodeLabel; Code: TBytecode);
var
  Node: TBytecodeNode;
begin
  { 0 stands for the distance, which nobody knows yet }
  MakeNode(Node, Code, [0]);
  AttachDeferredPosition(Node);
  FWriter.WriteJump(Node, ALabel);
end;

procedure TBytecodeArrayBuilder.JumpIfTrue(Mode: TToBooleanMode; ALabel: TBytecodeLabel);
begin
  if Mode = TToBooleanMode.kAlreadyBoolean then
    Jump(ALabel, TBytecode.kJumpIfTrue)
  else
    Jump(ALabel, TBytecode.kJumpIfToBooleanTrue);
end;

procedure TBytecodeArrayBuilder.JumpIfFalse(Mode: TToBooleanMode; ALabel: TBytecodeLabel);
begin
  if Mode = TToBooleanMode.kAlreadyBoolean then
    Jump(ALabel, TBytecode.kJumpIfFalse)
  else
    Jump(ALabel, TBytecode.kJumpIfToBooleanFalse);
end;

procedure TBytecodeArrayBuilder.JumpIfNil(ALabel: TBytecodeLabel; Op: TToken; Nil_: TNilValue);
begin
  if Op = TToken.kEq then
  begin
    Emit(TBytecode.kTestUndetectable);
    Jump(ALabel, TBytecode.kJumpIfTrue);
  end
  else if Nil_ = TNilValue.kUndefinedValue then
    Jump(ALabel, TBytecode.kJumpIfUndefined)
  else
    Jump(ALabel, TBytecode.kJumpIfNull);
end;

procedure TBytecodeArrayBuilder.JumpIfNotNil(ALabel: TBytecodeLabel; Op: TToken; Nil_: TNilValue);
begin
  if Op = TToken.kEq then
  begin
    Emit(TBytecode.kTestUndetectable);
    Jump(ALabel, TBytecode.kJumpIfFalse);
  end
  else if Nil_ = TNilValue.kUndefinedValue then
    Jump(ALabel, TBytecode.kJumpIfNotUndefined)
  else
    Jump(ALabel, TBytecode.kJumpIfNotNull);
end;

procedure TBytecodeArrayBuilder.JumpIfForInDone(ALabel: TBytecodeLabel; Index, CacheLength: TRegister);
var
  Node: TBytecodeNode;
begin
  MakeNode(Node, TBytecode.kJumpIfForInDone, [0, Index, CacheLength]);
  AttachDeferredPosition(Node);
  FWriter.WriteJump(Node, ALabel);
end;

procedure TBytecodeArrayBuilder.JumpLoop(const LoopHeader: TBytecodeLoopHeader; LoopDepth, Position, Slot: LongInt);
var
  Node: TBytecodeNode;
begin
  if Position <> kNoSourcePosition then
    { of the loop, not of what is written last. Statements must not hide it }
    FLatest.ForceExpression(Position);
  MakeNode(Node, TBytecode.kJumpLoop, [0, LoopDepth, Slot]);
  AttachDeferredPosition(Node);
  { a loop looks for interrupts, and that can throw }
  Inc(FThrowingCount);
  FWriter.WriteJumpLoop(Node, LoopHeader);
end;

function TBytecodeArrayBuilder.NewJumpTable(Size, Base: LongInt): TBytecodeJumpTable;
begin
  Result := TBytecodeJumpTable.Create(FConstants.InsertJumpTable(Size), Size, Base);
end;

procedure TBytecodeArrayBuilder.TrimJumpTable(JumpTable: TBytecodeJumpTable; Size: LongInt);
begin
  if Size <> JumpTable.Size then
    { fewer than there was room for }
    FWriter.PatchJumpTableSize(JumpTable, Size);
end;

procedure TBytecodeArrayBuilder.SwitchOnSmi(JumpTable: TBytecodeJumpTable);
var
  Node: TBytecodeNode;
begin
  MakeNode(Node, TBytecode.kSwitchOnSmiNoFeedback, [JumpTable.Constant, JumpTable.Size, JumpTable.Base]);
  AttachDeferredPosition(Node);
  FWriter.WriteSwitch(Node, JumpTable);
end;

procedure TBytecodeArrayBuilder.SwitchOnGeneratorState(Generator: TRegister; JumpTable: TBytecodeJumpTable);
var
  Node: TBytecodeNode;
begin
  MakeNode(Node, TBytecode.kSwitchOnGeneratorState, [Generator, JumpTable.Constant, JumpTable.Size]);
  AttachDeferredPosition(Node);
  FWriter.WriteSwitch(Node, JumpTable);
end;

{ --- handlers --- }

function TBytecodeArrayBuilder.NewHandler: LongInt;
begin
  Result := FWriter.NewHandler;
end;

procedure TBytecodeArrayBuilder.MarkHandler(Handler: LongInt; Prediction: TCatchPrediction);
begin
  FWriter.BindHandlerTarget(Handler, Prediction);
end;

procedure TBytecodeArrayBuilder.MarkTryBegin(Handler: LongInt; Context: TRegister);
begin
  { the handler must find all registers as they were }
  FOptimizer.Flush;
  FWriter.BindTryRegionStart(Handler, Context);
end;

procedure TBytecodeArrayBuilder.MarkTryEnd(Handler: LongInt);
begin
  FOptimizer.AccumulatorHint := kAnyHint;
  FWriter.BindTryRegionEnd(Handler);
end;

procedure TBytecodeArrayBuilder.DropHandler(Handler: LongInt);
begin
  FWriter.DropHandler(Handler);
end;

{ --- positions --- }

procedure TBytecodeArrayBuilder.SetStatementPosition(Position: LongInt; IsBreakable: Boolean);
begin
  if Position <> kNoSourcePosition then
    FLatest.MakeStatement(Position, IsBreakable);
end;

procedure TBytecodeArrayBuilder.SetExpressionPosition(Position: LongInt);
begin
  { a statement is worth more: a debugger stops there }
  if (Position <> kNoSourcePosition) and not FLatest.IsStatement then
    FLatest.MakeExpression(Position);
end;

procedure TBytecodeArrayBuilder.SetFunctionStartPosition(Position: LongInt);
begin
  { for errors before the first bytecode, such as a full stack }
  FWriter.SetFunctionEntryPosition(Position);
  FLatest.ForceExpression(Position);
end;

function TBytecodeArrayBuilder.PopPosition(Start: LongInt; out Info: TBytecodeSourceInfo): Boolean;
begin
  Info := FLatest;
  { only one that came after Start has begun }
  Result := FLatest.IsValid and (FLatest.Position >= Start);
  if Result then
    FLatest.Invalidate;
end;

procedure TBytecodeArrayBuilder.PushPosition(const Info: TBytecodeSourceInfo);
begin
  FLatest := Info;
end;

{ --- registers --- }

function TBytecodeArrayBuilder.NewRegister: TRegister;
begin
  Result := FAllocator.NewRegister;
end;

function TBytecodeArrayBuilder.NewRegisterList(Count: LongInt): TRegisterList;
begin
  Result := FAllocator.NewRegisterList(Count);
end;

procedure TBytecodeArrayBuilder.Finish;
begin
  FOptimizer.Flush;
end;

function TBytecodeArrayBuilder.RegisterCount: LongInt;
begin
  Result := FOptimizer.Maximum + 1;
end;

end.
