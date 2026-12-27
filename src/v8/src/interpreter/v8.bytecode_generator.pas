{ v8.bytecode_generator - compiles the syntax tree of a function to bytecode. After Chromium 150's
  v8/src/interpreter/bytecode-generator.*, control-flow-builders.*, prototype-assignment-sequence-builder.*. Copyright
  2015 the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here:
  - The generator is also what writes the bytecodes, instead of having it.
  - What the original does in the destructors of its scopes is done where they end.
  - No counting of how often blocks run, nothing for the debugger to look at private names. Experimental bytecodes, for
    private fields and for of, are not made.
  - It gives lists of constants, which are made into objects later. }
unit v8.bytecode_generator;

{$mode delphi}{$H+}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.ast, v8.ast_value_factory, v8.bytecode_array_builder, v8.bytecode_array_writer, v8.bytecode_register_optimizer,
  v8.bytecodes, v8.feedback_vector, v8.globals, v8.message_template, v8.modules, v8.regexp_flags, v8.runtime, v8.token,
  v8.zone;

type
  { a variable or function that is made before a script begins }
  TTopLevelDeclaration = record
    { of a variable that is not in a module }
    Name: TAstRawString;
    { nil for a variable }
    FunctionLiteral: TFunctionLiteral;
    ClosureSlot: LongInt;
    { of the export of a module, or 0 }
    ModuleIndex: LongInt;
  end;

  TTopLevelDeclarations = class(TZoneObject)
  public
    Items: TZoneList<TTopLevelDeclaration>;
  end;

  TPrototypeAssignment = record
    Name: TAstRawString;
    { a literal or a function }
    Value: TExpression;
  end;

  { several X.prototype.name = value, one behind the other }
  TPrototypeAssignments = class(TZoneObject)
  private
    FVariable: TVariable;
    FHoleCheckMode: THoleCheckMode;
    FNames: TPlaceMap;
  public
    Items: TZoneList<TPrototypeAssignment>;
  end;

  { an eval, and the scope that it finds variables in }
  TEvalCall = record
    ScopeInfoIndex: LongInt;
    Scope: TScope;
  end;

  TBytecodeGenerator = class(TBytecodeArrayBuilder)
  private type
    TIteratorType = (kNormal, kAsync);
    TTestFallthrough = (kThen, kElse, kNone);

    TResultKind = (kEffect, kValue, kValueAsPropertyKey, kTest);
    PResultScope = ^TResultScope;
    { what the value of an expression is for }
    TResultScope = record
      Outer: PResultScope;
      Kind: TResultKind;
      TypeHint: TTypeHint;
      FirstRegister: TRegister;
      { of a test }
      IsConsumed: Boolean;
      Fallthrough: TTestFallthrough;
      ThenLabels, ElseLabels: TBytecodeLabels;
    end;

    TContextScope = class(TZoneObject)
      Scope: TScope;
      Outer: TContextScope;
      Reg: TRegister;
      Depth: LongInt;
    end;

    { what break, continue, return and exceptions do }
    TCommand = (kBreak, kContinue, kReturn, kAsyncReturn, kRethrow);

    { a command that is left for the end of a finally }
    TDeferredCommand = record
      Command: TCommand;
      Statement: TStatement;
    end;

    { their tokens are their numbers in the list. The first is to throw again }
    TDeferredCommands = class(TZoneObject)
      Items: TZoneList<TDeferredCommand>;
      Token, Value, Message: TRegister;
      ReturnToken, AsyncReturnToken: LongInt;
      IsFallthroughNeeded: Boolean;
    end;

    TLoop = class(TZoneObject)
      Header: TBytecodeLoopHeader;
      BreakLabels, ContinueLabels, EndLabels: TBytecodeLabels;
      Position: LongInt;
      Parent: TLoop;
      constructor Create(APosition: LongInt);
    end;

    TControlKind = (kTopLevel, kBreakable, kIteration, kTryCatch, kTryFinally, kDerivedConstructor);
    TControlScope = class(TZoneObject)
      Kind: TControlKind;
      Outer: TControlScope;
      Context: TContextScope;
      { these are of some kinds only }
      Statement: TStatement;
      BreakLabels, ContinueLabels: TBytecodeLabels;
      { variables that are known to have a value on all ways to the end }
      HoleChecks: QWord;
      Commands: TDeferredCommands;
      FinallyLabels: TBytecodeLabels;
      ResultRegister: TRegister;
    end;

    TForInScope = class(TZoneObject)
      Outer: TForInScope;
      Each: TVariable;
      EnumIndex, CacheType: TRegister;
    end;

    TIterator = record
      IteratorType: TIteratorType;
      Obj, Next: TRegister;
    end;

    { the left side of an assignment, once all before the value has been done }
    TAssignmentTarget = record
      AssignType: TAssignType;
      { of what is no property, and of private methods }
      Expression: TExpression;
      ObjectExpression: TExpression;
      Obj, Key: TRegister;
      Name: TAstRawString;
      SuperArguments: TRegisterList;
    end;

    TAccessor<T> = record
      Key: TLiteral;
      Getter, Setter: T;
    end;

    { getters and setters of the same name belong together }
    TAccessorTable<T> = record
    private
      FPlaces: TPlaceMap;
    public
      Items: TZoneList<TAccessor<T>>;
      procedure Init;
      function LookupOrInsert(Key: TLiteral): TZoneList<TAccessor<T>>.P;
    end;

    { the places for feedback that several bytecodes share }
    TSlotCacheKind = (kStoreGlobalSloppy, kStoreGlobalStrict, kSetNamedStrict, kSetNamedSloppy, kLoadProperty,
      kLoadSuperProperty, kLoadGlobalNotInsideTypeof, kLoadGlobalInsideTypeof);

    TBody = procedure is nested;
    TCatchBody = procedure(Context: TRegister) is nested;
    TFinallyBody = procedure(Token, Value, Message: TRegister) is nested;
  private
    FFunction: TFunctionLiteral;
    FStrings: TAstValueFactory;
    FClosureScope: TDeclarationScope;
    FCurrentScope: TScope;
    FSpec: TFeedbackVectorSpec;
    FStackLimit: PtrUInt;
    FHasStackOverflow: Boolean;
    FResult: PResultScope;
    FContext: TContextScope;
    FControl: TControlScope;
    FLoop: TLoop;
    FLoopDepth: LongInt;
    FForIn: TForInScope;
    FCatchPrediction: TCatchPrediction;
    { bits of variables that were asked for a value, and which these are }
    FHoleChecks: QWord;
    FHoleCheckVariables: TZoneList<TVariable>;
    FNullLabels: TBytecodeLabels;
    FNewTargetOrGenerator, FDisposables: TRegister;
    FGeneratorTable: TBytecodeJumpTable;
    FSuspendCount: LongInt;
    FSlots: array[TSlotCacheKind] of TPlaceMap;
    FDeclarations: TTopLevelDeclarations;
    FEagerFunctions: TZoneList<TFunctionLiteral>;
    FEvalCalls: TZoneList<TEvalCall>;

    { --- scopes --- }
    procedure EnterResult(out Scope: TResultScope; Kind: TResultKind);
    procedure LeaveResult;
    { the new context is in the accumulator }
    procedure EnterContext(Scope: TScope; OuterRegister: TRegister = kInvalidRegister);
    procedure LeaveContext;
    { the context that has the variables of Scope: its register, and how much further out it is }
    procedure FindContext(Scope: TScope; out Reg: TRegister; out Depth: LongInt);
    function EnterControl(Kind: TControlKind): TControlScope;
    procedure LeaveControl;
    procedure PopContextOf(Control: TControlScope);
    function Execute(Control: TControlScope; Command: TCommand; Statement: TStatement; Position: LongInt): Boolean;
    procedure Perform(Command: TCommand; Statement: TStatement = nil; Position: LongInt = kNoSourcePosition);
    procedure RecordCommand(Commands: TDeferredCommands; Command: TCommand; Statement: TStatement);
    procedure ApplyDeferredCommands(Commands: TDeferredCommands);
    procedure EnterLoop(Loop: TLoop);
    { jumps to its beginning }
    procedure LeaveLoop;
    procedure BuildTryCatch(TryBody: TBody; CatchBody: TCatchBody; Prediction: TCatchPrediction);
    procedure BuildTryFinally(TryBody: TBody; FinallyBody: TFinallyBody; Prediction: TCatchPrediction);
    { using }
    procedure BuildDisposeScope(Body: TBody; HasAwaitUsing: Boolean);
    { ends the innermost one of ?. }
    procedure BuildOptionalChain(Body: TBody);

    { --- feedback --- }
    function NewSlot(Kind: TFeedbackSlotKind): LongInt; inline;
    function NewStoreSlot: LongInt;
    function NewKeyedStoreSlot: LongInt;
    function NewClosureSlot(Literal: TFunctionLiteral): LongInt;
    function CachedSlot(Cache: TSlotCacheKind; Index: LongInt; Node: Pointer; Kind: TFeedbackSlotKind): LongInt;
    function LoadGlobalSlot(Variable: TVariable; IsInsideTypeof: Boolean): LongInt;
    function LoadNamedSlot(Obj: TExpression; Name: TAstRawString): LongInt;
    function StoreNamedSlot(Obj: TExpression; Name: TAstRawString): LongInt;

    { --- the function --- }
    function LanguageMode: TLanguageMode; inline;
    function FunctionKind: TFunctionKind; inline;
    procedure AllocateTopLevelRegisters;
    procedure GenerateBody;
    procedure GenerateBodyPrologue;
    procedure GenerateDerivedConstructorBody;
    procedure GenerateAsyncFunctionBody;
    procedure GenerateAsyncGeneratorFunctionBody;
    procedure GenerateStatements(Start: LongInt = 0);
    procedure GenerateStatementsWithoutReturn(Start: LongInt = 0);
    function BuildInitializationBlockForParameters: Boolean;
    procedure BuildGeneratorObjectVariableInitialization;
    procedure BuildReturn(Position: LongInt);
    procedure BuildAsyncReturn(Position: LongInt);
    procedure VisitArgumentsObject(Variable: TVariable);
    procedure VisitRestArguments(Variable: TVariable);
    procedure VisitThisFunctionVariable(Variable: TVariable);
    procedure VisitNewTargetVariable(Variable: TVariable);
    procedure VisitModuleNamespaceImports;
    procedure BuildDeclareCall(Id: TRuntimeFunctionId);
    procedure VisitModuleDeclarations;
    procedure VisitGlobalDeclarations;
    procedure VisitDeclarations(Scope: TScope);
    procedure BuildNewLocalActivationContext;
    procedure BuildLocalActivationContextInitialization;
    procedure BuildNewLocalBlockContext(Scope: TScope);
    procedure BuildNewLocalWithContext(Scope: TScope);
    procedure BuildNewLocalCatchContext(Scope: TScope);

    { --- visiting --- }
    procedure Visit(Node: TAstNode);
    function VisitForAccumulatorValue(Node: TExpression): TTypeHint;
    function VisitForAccumulatorValueAsPropertyKey(Node: TExpression): TTypeHint;
    { in a part that is not always reached }
    function VisitForAccumulatorValueInBranch(Node: TExpression): TTypeHint;
    function VisitForRegisterValue(Node: TExpression): TRegister; overload;
    procedure VisitForRegisterValue(Node: TExpression; Target: TRegister); overload;
    procedure VisitAndPushIntoList(Node: TExpression; var List: TRegisterList);
    procedure VisitForEffect(Node: TExpression);
    procedure VisitForTest(Node: TExpression; ThenLabels, ElseLabels: TBytecodeLabels; Fallthrough: TTestFallthrough);
    procedure VisitForNullishTest(Node: TExpression; ThenLabels, NextLabels, ElseLabels: TBytecodeLabels);
    procedure VisitInSameTest(Node: TExpression);
    procedure BuildTest(Mode: TToBooleanMode; ThenLabels, ElseLabels: TBytecodeLabels; Fallthrough: TTestFallthrough);
    procedure VisitInScope(Node: TStatement; Scope: TScope);

    { --- statements --- }
    procedure VisitStatements(const Statements: TStatementList; Start: LongInt = 0);
    function IsPrototypeAssignment(Statement: TStatement; var Assignments: TPrototypeAssignments): Boolean;
    procedure VisitPrototypeAssignments(Assignments: TPrototypeAssignments);
    procedure VisitVariableDeclaration(Node: TVariableDeclaration);
    procedure VisitFunctionDeclaration(Node: TFunctionDeclaration);
    procedure VisitBlock(Node: TBlock);
    procedure VisitBlockStatements(Node: TBlock);
    procedure VisitIfStatement(Node: TIfStatement);
    procedure VisitReturnStatement(Node: TReturnStatement);
    procedure VisitWithStatement(Node: TWithStatement);
    procedure VisitSwitchStatement(Node: TSwitchStatement);
    procedure VisitIterationBody(Node: TIterationStatement; Loop: TLoop);
    procedure VisitDoWhileStatement(Node: TDoWhileStatement);
    procedure VisitWhileStatement(Node: TWhileStatement);
    procedure VisitForStatement(Node: TForStatement);
    procedure VisitForInStatement(Node: TForInStatement);
    procedure VisitForOfStatement(Node: TForOfStatement);
    procedure VisitTryCatchStatement(Node: TTryCatchStatement);
    procedure VisitTryFinallyStatement(Node: TTryFinallyStatement);
    procedure VisitInitializeClassMembersStatement(Node: TInitializeClassMembersStatement);
    procedure VisitInitializeClassStaticElementsStatement(Node: TInitializeClassStaticElementsStatement);

    { --- functions, classes, objects, arrays --- }
    procedure AddToEagerFunctions(Literal: TFunctionLiteral);
    procedure VisitFunctionLiteral(Node: TFunctionLiteral);
    procedure VisitClassLiteral(Node: TClassLiteral; Name: TRegister = kInvalidRegister);
    procedure BuildPrivateMembers(Node: TClassLiteral; var Accessors: TAccessorTable<TClassLiteralProperty>);
    procedure BuildClassLiteral(Node: TClassLiteral; Name: TRegister);
    procedure BuildClassProperty(Prop: TClassLiteralProperty);
    procedure BuildPrivateBrandInitialization(Receiver: TRegister; Brand: TVariable);
    procedure BuildInstanceMemberInitialization(Constructor_, Instance: TRegister);
    procedure VisitLiteralAccessor(Prop: TLiteralProperty; Target: TRegister);
    procedure BuildLoadPropertyKey(Prop: TLiteralProperty; Target: TRegister);
    procedure VisitLiteral(Node: TLiteral);
    procedure VisitObjectLiteral(Node: TObjectLiteral);
    procedure VisitArrayLiteral(Node: TArrayLiteral);
    { Node is nil if they are arguments }
    procedure BuildCreateArrayLiteral(const Elements: TExpressionList; Node: TArrayLiteral);
    procedure BuildFillArrayWithIterator(const Iterator: TIterator; Arr, Index, Value: TRegister; ValueSlot, IndexSlot,
      ElementSlot: LongInt);
    procedure VisitTemplateLiteral(Node: TTemplateLiteral);

    { --- variables and assignments --- }
    procedure RememberHoleCheck(Variable: TVariable);
    function NeedsHoleCheck(Variable: TVariable; Mode: THoleCheckMode): Boolean;
    procedure BuildThrowIfHole(Variable: TVariable);
    procedure BuildVariableLoad(Variable: TVariable; Mode: THoleCheckMode; IsInsideTypeof: Boolean = False);
    procedure BuildVariableLoadForValue(Variable: TVariable; Mode: THoleCheckMode; IsInsideTypeof: Boolean = False);
    procedure BuildThisLoad;
    procedure BuildVariableAssignment(Variable: TVariable; Op: TToken; Mode: THoleCheckMode;
      HoistingMode: TLookupHoistingMode = TLookupHoistingMode.kNormal);
    procedure BuildStoreGlobal(Variable: TVariable);
    { keep the accumulator, if its value is needed afterwards }
    function SaveResult: TRegister;
    procedure RestoreResult(Reg: TRegister);
    procedure BuildSetNamedProperty(ObjectExpression: TExpression; Obj: TRegister; Name: TAstRawString);
    procedure BuildLoadKeyedProperty(Obj: TRegister; Slot: LongInt);
    function LoadSuperArguments(Prop: TProperty; Count: LongInt): TRegisterList;
    function PrepareAssignment(Node: TExpression; PreservesAccumulator: Boolean = False): TAssignmentTarget;
    procedure BuildAssignment(const Target: TAssignmentTarget; Op: TToken; HoistingMode: TLookupHoistingMode);
    procedure BuildFinalizeIteration(const Iterator: TIterator; Done, Token: TRegister);
    procedure BuildDestructuringArray(Pattern: TArrayLiteral; Op: TToken; HoistingMode: TLookupHoistingMode);
    procedure BuildDestructuringObject(Pattern: TObjectLiteral; Op: TToken; HoistingMode: TLookupHoistingMode);
    procedure VisitAssignment(Node: TAssignment);
    procedure VisitCompoundAssignment(Node: TCompoundAssignment);
    procedure VisitCountOperation(Node: TCountOperation);

    { --- expressions --- }
    procedure BuildSuspendPoint(Position: LongInt);
    procedure BuildAwait(Position: LongInt = kNoSourcePosition);
    procedure VisitYield(Node: TSuspend);
    procedure VisitYieldStar(Node: TSuspend);
    procedure BuildGetIterator(IteratorType: TIteratorType);
    function GetIterator(Next, Obj: TRegister; IteratorType: TIteratorType): TIterator; overload;
    function GetIterator(IteratorType: TIteratorType): TIterator; overload;
    procedure BuildIteratorNext(const Iterator: TIterator; Target: TRegister);
    procedure BuildCallIteratorMethod(Iterator: TRegister; Name: TAstRawString; const Arguments: TRegisterList;
      IfCalled: TBytecodeLabel; IfNotCalled: TBytecodeLabels);
    procedure BuildIteratorClose(const Iterator: TIterator; Position: LongInt);
    procedure VisitProperty(Node: TProperty);
    procedure VisitPropertyLoad(Obj: TRegister; Prop: TProperty);
    procedure VisitSuperPropertyLoad(Prop: TProperty; Receiver: TRegister = kInvalidRegister);
    procedure BuildNewError(Function_: TRuntimeFunctionId; Template: TMessageTemplate; Name: TAstRawString);
    procedure BuildInvalidPropertyAccess(Template: TMessageTemplate; Prop: TProperty);
    procedure BuildPrivateBrandCheck(Prop: TProperty; Obj: TRegister);
    procedure BuildPrivateGetterAccess(Obj, AccessorPair: TRegister);
    procedure BuildPrivateSetterAccess(Obj, AccessorPair, Value: TRegister);
    procedure BuildPrivateMethodIn(Name: TVariable; Obj: TExpression);
    procedure VisitArguments(const Arguments: TExpressionList; var List: TRegisterList);
    procedure VisitCall(Node: TCall);
    procedure VisitCallSuper(Node: TCall);
    procedure VisitCallNew(Node: TCallNew);
    procedure VisitSuperCallForwardArgs(Node: TSuperCallForwardArgs);
    procedure BuildGetSuperConstructor(ThisFunction, NewTarget, Target: TRegister; IsDone: TBytecodeLabel);
    procedure BuildInitializationAfterSuperCall(ThisFunction, Instance: TRegister);
    procedure VisitCallRuntime(Node: TCallRuntime);
    procedure VisitImportCall(Node: TImportCallExpression);
    procedure VisitForTypeOfValue(Node: TExpression);
    procedure VisitNot(Node: TUnaryOperation);
    procedure VisitDelete(Node: TUnaryOperation);
    procedure VisitUnaryOperation(Node: TUnaryOperation);
    procedure VisitCompareOperation(Node: TCompareOperation);
    procedure BuildCompareNil(Op: TToken; Value: TNilValue);
    procedure VisitArithmetic(Node: TBinaryOperation);
    procedure VisitBinaryOperation(Node: TBinaryOperation);
    procedure VisitNaryOperation(Node: TNaryOperation);
    procedure VisitNaryArithmetic(Node: TNaryOperation);
    procedure VisitLogicalTestPart(Op: TToken; Node: TExpression; ThenLabels, ElseLabels: TBytecodeLabels);
    { true if what comes behind it is never reached }
    function VisitLogicalPart(Op: TToken; Node: TExpression; EndLabels: TBytecodeLabels): Boolean;
    procedure VisitLogical(Op: TToken; First: TExpression; const Others: TZoneList<TNaryOperationEntry>;
      Second: TExpression);
    procedure VisitConditional(Node: TConditional);
    procedure VisitConditionalChain(Node: TConditionalChain);
  public
    { StackLimit is the lowest address that the stack may reach }
    constructor Create(AFunction: TFunctionLiteral; AStrings: TAstValueFactory; AStackLimit: PtrUInt);
    { False if the function is nested too deeply }
    function Generate: Boolean;
    property Spec: TFeedbackVectorSpec read FSpec;
    property FunctionLiteral: TFunctionLiteral read FFunction;
    { where new.target or the generator is put when the function is called, or kInvalidRegister }
    property NewTargetOrGenerator: TRegister read FNewTargetOrGenerator;
    { functions within this one that are to be compiled now too }
    property EagerFunctions: TZoneList<TFunctionLiteral> read FEagerFunctions;
    property EvalCalls: TZoneList<TEvalCall> read FEvalCalls;
  end;

const
  { places in the context of V8 for functions that calls with ... in the middle use }
  kReflectApplyIndex = 8;
  kReflectConstructIndex = 9;

  { how a generator goes on }
  kGeneratorNext = 0;
  kGeneratorReturn = 1;
  kGeneratorThrow = 2;

  { more variables than this in a context need a runtime function }
  kMaximumFunctionContextSlots = 32763;

implementation

type
  TRuntime = TRuntimeFunctionId;

const
  { nothing is known to be there }
  kNoHoleChecks: QWord = QWord(-1);
  kSwitchTableSpreadThreshold = 3;
  kSwitchTableMinCases = 6;
  kMinimumPrototypeAssignments = 2;
  kFirstContextSlot = 2;

function ModeOf(Hint: TTypeHint): TToBooleanMode; inline;
begin
  if Hint = kBooleanHint then
    Result := TToBooleanMode.kAlreadyBoolean
  else
    Result := TToBooleanMode.kConvertToBoolean;
end;

function IsString(Hint: TTypeHint): Boolean; inline;
begin
  Result := Hint or kStringHint = kStringHint;
end;

function One(Reg: TRegister): TRegisterList; inline;
begin
  Result := TRegisterList.Create(Reg, 1);
end;

{ --- lists --- }

constructor TBytecodeGenerator.TLoop.Create(APosition: LongInt);
begin
  Position := APosition;
  BreakLabels := TBytecodeLabels.Create;
  ContinueLabels := TBytecodeLabels.Create;
  EndLabels := TBytecodeLabels.Create;
end;

procedure TBytecodeGenerator.TAccessorTable<T>.Init;
begin
  FillChar(Self, SizeOf(Self), 0);
end;

function TBytecodeGenerator.TAccessorTable<T>.LookupOrInsert(Key: TLiteral): TZoneList<TAccessor<T>>.P;
var
  Bits: QWord;
  Number: Double;
  Place: LongInt;
  Accessor: TAccessor<T>;
begin
  if Key.LiteralType = TLiteralType.kString then
    Bits := PtrUInt(Key.AsRawString)
  else
  begin
    Number := Key.AsNumber;
    Bits := PQWord(@Number)^;
  end;
  Place := FPlaces.Find(Bits);
  if Place < 0 then
  begin
    Place := Items.Count;
    FillChar(Accessor, SizeOf(Accessor), 0);
    Accessor.Key := Key;
    Items.Add(Accessor);
    FPlaces.Add(Bits, Place);
  end;
  Result := Items.At(Place);
end;

{ --- scopes --- }

procedure TBytecodeGenerator.EnterResult(out Scope: TResultScope; Kind: TResultKind);
begin
  Scope.Outer := FResult;
  Scope.Kind := Kind;
  Scope.TypeHint := kUnknownHint;
  Scope.FirstRegister := Allocator.Next;
  Scope.IsConsumed := False;
  FResult := @Scope;
end;

procedure TBytecodeGenerator.LeaveResult;
begin
  Allocator.ReleaseRegisters(FResult.FirstRegister);
  FResult := FResult.Outer;
end;

procedure TBytecodeGenerator.EnterContext(Scope: TScope; OuterRegister: TRegister);
var
  Context: TContextScope;
begin
  Context := TContextScope.Create;
  Context.Scope := Scope;
  Context.Outer := FContext;
  Context.Reg := kContextRegister;
  if FContext <> nil then
  begin
    Context.Depth := FContext.Depth + 1;
    if OuterRegister = kInvalidRegister then
      OuterRegister := NewRegister;
    FContext.Reg := OuterRegister;
    Emit(TBytecode.kPushContext, [OuterRegister]);
  end;
  FContext := Context;
end;

procedure TBytecodeGenerator.LeaveContext;
begin
  if FContext.Outer <> nil then
  begin
    Emit(TBytecode.kPopContext, [FContext.Outer.Reg]);
    FContext.Outer.Reg := FContext.Reg;
  end;
  FContext := FContext.Outer;
end;

procedure TBytecodeGenerator.FindContext(Scope: TScope; out Reg: TRegister; out Depth: LongInt);
var
  Context: TContextScope;
  I: LongInt;
begin
  Depth := FContext.Scope.ContextChainLength(Scope);
  Reg := FContext.Reg;
  if Depth > FContext.Depth then
    Exit;
  Context := FContext;
  for I := 1 to Depth do
    Context := Context.Outer;
  Reg := Context.Reg;
  Depth := 0;
end;

function TBytecodeGenerator.EnterControl(Kind: TControlKind): TControlScope;
begin
  Result := TControlScope.Create;
  Result.Kind := Kind;
  Result.Outer := FControl;
  Result.Context := FContext;
  Result.HoleChecks := kNoHoleChecks;
  FControl := Result;
end;

procedure TBytecodeGenerator.LeaveControl;
begin
  FControl := FControl.Outer;
end;

procedure TBytecodeGenerator.PopContextOf(Control: TControlScope);
begin
  if FContext <> Control.Context then
    Emit(TBytecode.kPopContext, [Control.Context.Reg]);
end;

function TBytecodeGenerator.Execute(Control: TControlScope; Command: TCommand; Statement: TStatement;
  Position: LongInt): Boolean;
begin
  Result := False;
  case Control.Kind of
    TControlKind.kTopLevel:
      begin
        Result := True;
        case Command of
          TCommand.kReturn: BuildReturn(Position);
          TCommand.kAsyncReturn: BuildAsyncReturn(Position);
          TCommand.kRethrow: Emit(TBytecode.kReThrow);
        else
          Assert(False);
        end;
      end;
    TControlKind.kBreakable:
      if (Command = TCommand.kBreak) and (Statement = Control.Statement) then
      begin
        Control.HoleChecks := Control.HoleChecks and FHoleChecks;
        PopContextOf(Control);
        Jump(Control.BreakLabels.New);
        Result := True;
      end;
    TControlKind.kIteration:
      if Statement = Control.Statement then
        case Command of
          TCommand.kBreak:
            begin
              PopContextOf(Control);
              Jump(Control.BreakLabels.New);
              Result := True;
            end;
          TCommand.kContinue:
            begin
              Control.HoleChecks := Control.HoleChecks and FHoleChecks;
              PopContextOf(Control);
              Jump(Control.ContinueLabels.New);
              Result := True;
            end;
        end;
    TControlKind.kTryCatch:
      if Command = TCommand.kRethrow then
      begin
        Emit(TBytecode.kReThrow);
        Result := True;
      end;
    TControlKind.kTryFinally:
      begin
        PopContextOf(Control);
        RecordCommand(Control.Commands, Command, Statement);
        Jump(Control.FinallyLabels.New);
        Result := True;
      end;
    TControlKind.kDerivedConstructor:
      if Command = TCommand.kReturn then
      begin
        PopContextOf(Control);
        SetStatementPosition(Position);
        StoreRegister(Control.ResultRegister);
        Jump(Control.BreakLabels.New);
        Result := True;
      end;
  end;
end;

procedure TBytecodeGenerator.Perform(Command: TCommand; Statement: TStatement; Position: LongInt);
var
  Control: TControlScope;
begin
  Control := FControl;
  while not Execute(Control, Command, Statement, Position) do
    Control := Control.Outer;
end;

procedure TBytecodeGenerator.RecordCommand(Commands: TDeferredCommands; Command: TCommand; Statement: TStatement);

  function NewToken: LongInt;
  var
    Item: TDeferredCommand;
  begin
    Result := Commands.Items.Count;
    Item.Command := Command;
    Item.Statement := Statement;
    Commands.Items.Add(Item);
  end;

var
  Token: LongInt;
begin
  case Command of
    TCommand.kReturn:
      begin
        if Commands.ReturnToken < 0 then
          Commands.ReturnToken := NewToken;
        Token := Commands.ReturnToken;
      end;
    TCommand.kAsyncReturn:
      begin
        if Commands.AsyncReturnToken < 0 then
          Commands.AsyncReturnToken := NewToken;
        Token := Commands.AsyncReturnToken;
      end;
    TCommand.kRethrow:
      Token := kRethrowToken;
  else
    Token := NewToken;
  end;
  if Command >= TCommand.kReturn then
    StoreRegister(Commands.Value);
  LoadSmi(Token);
  StoreRegister(Commands.Token);
  { something must be there, so that nothing old is kept }
  if Command < TCommand.kReturn then
    StoreRegister(Commands.Value);
  if Command = TCommand.kRethrow then
  begin
    LoadTheHole;
    Emit(TBytecode.kSetPendingMessage);
    StoreRegister(Commands.Message);
  end;
end;

procedure TBytecodeGenerator.ApplyDeferredCommands(Commands: TDeferredCommands);

  procedure Apply(Token: LongInt);
  begin
    if Commands.Items[Token].Command = TCommand.kRethrow then
    begin
      LoadRegister(Commands.Message);
      Emit(TBytecode.kSetPendingMessage);
    end;
    if Commands.Items[Token].Command >= TCommand.kReturn then
      LoadRegister(Commands.Value);
    Perform(Commands.Items[Token].Command, Commands.Items[Token].Statement);
  end;

  procedure SkipUnless(Token: LongInt; ALabel: TBytecodeLabel);
  begin
    LoadSmi(Token);
    CompareReference(Commands.Token);
    JumpIfFalse(TToBooleanMode.kAlreadyBoolean, ALabel);
  end;

var
  Fallthrough, Last: TBytecodeLabel;
  Table: TBytecodeJumpTable;
  Base, I: LongInt;
begin
  Fallthrough := TBytecodeLabel.Create;
  if Commands.Items.Count = 1 then
  begin
    if Commands.IsFallthroughNeeded then
      SkipUnless(0, Fallthrough);
    Apply(0);
  end
  else
  begin
    Base := Ord(not Commands.IsFallthroughNeeded);
    if Commands.Items.Count - Base = 1 then
    begin
      { a jump table would not be worth it }
      Last := TBytecodeLabel.Create;
      SkipUnless(0, Last);
      Apply(0);
      Bind(Last);
      Apply(1);
    end
    else
    begin
      Table := NewJumpTable(Commands.Items.Count - Base, Base);
      LoadRegister(Commands.Token);
      SwitchOnSmi(Table);
      if Commands.IsFallthroughNeeded then
      begin
        Jump(Fallthrough);
        Bind(Table, 0);
      end;
      Apply(0);
      for I := 1 to Commands.Items.Count - 1 do
      begin
        Bind(Table, I);
        Apply(I);
      end;
    end;
  end;
  if Commands.IsFallthroughNeeded then
    Bind(Fallthrough);
end;

procedure TBytecodeGenerator.EnterLoop(Loop: TLoop);
begin
  BindLoopHeader(Loop.Header);
  Loop.Parent := FLoop;
  FLoop := Loop;
  Inc(FLoopDepth);
end;

procedure TBytecodeGenerator.LeaveLoop;
var
  Loop: TLoop;
  Slot, Depth: LongInt;
begin
  Loop := FLoop;
  Dec(FLoopDepth);
  FLoop := Loop.Parent;
  Bind(Loop.EndLabels);
  if (FLoop <> nil) and (FLoop.Header.Offset = Loop.Header.Offset) then
    { both begin at the same place, which only one may jump back to }
    Jump(FLoop.EndLabels.New)
  else
  begin
    Slot := NewSlot(TFeedbackSlotKind.kJumpLoop);
    Depth := FLoopDepth;
    if Depth > kMaxOsrUrgency - 1 then
      Depth := kMaxOsrUrgency - 1;
    JumpLoop(Loop.Header, Depth, Loop.Position, Slot);
  end;
end;

procedure TBytecodeGenerator.BuildTryCatch(TryBody: TBody; CatchBody: TCatchBody; Prediction: TCatchPrediction);
var
  Handler, Throwing: LongInt;
  Context: TRegister;
  Saved, Merged: QWord;
  Leave: TBytecodeLabel;
begin
  if RemainderOfBlockIsDead then
    Exit;
  Handler := NewHandler;
  Leave := TBytecodeLabel.Create;
  Context := NewRegister;
  MoveRegister(kContextRegister, Context);
  MarkTryBegin(Handler, Context);
  Throwing := ThrowingCount;
  Saved := FHoleChecks;
  EnterControl(TControlKind.kTryCatch);
  TryBody;
  Merged := FHoleChecks;
  FHoleChecks := Saved;
  LeaveControl;
  MarkTryEnd(Handler);
  if ThrowingCount = Throwing then
    { nothing can be caught }
    DropHandler(Handler)
  else
  begin
    Jump(Leave);
    MarkHandler(Handler, Prediction);
    CatchBody(Context);
    Bind(Leave);
    Merged := Merged and FHoleChecks;
  end;
  FHoleChecks := Merged;
end;

procedure TBytecodeGenerator.BuildTryFinally(TryBody: TBody; FinallyBody: TFinallyBody;
  Prediction: TCatchPrediction);
var
  Handler: LongInt;
  Context: TRegister;
  Commands: TDeferredCommands;
  Control: TControlScope;
  FinallyLabels: TBytecodeLabels;
  Saved: QWord;
  Rethrow: TDeferredCommand;
begin
  if RemainderOfBlockIsDead then
    Exit;
  Handler := NewHandler;
  FinallyLabels := TBytecodeLabels.Create;
  Commands := TDeferredCommands.Create;
  Commands.Token := NewRegister;
  Commands.Value := NewRegister;
  Commands.Message := NewRegister;
  Commands.ReturnToken := -1;
  Commands.AsyncReturnToken := -1;
  Rethrow.Command := TCommand.kRethrow;
  Rethrow.Statement := nil;
  Commands.Items.Add(Rethrow);
  LoadTheHole;
  StoreRegister(Commands.Message);

  Context := NewRegister;
  MoveRegister(kContextRegister, Context);
  MarkTryBegin(Handler, Context);
  Control := EnterControl(TControlKind.kTryFinally);
  Control.Commands := Commands;
  Control.FinallyLabels := FinallyLabels;
  Saved := FHoleChecks;
  TryBody;
  FHoleChecks := Saved;
  LeaveControl;
  MarkTryEnd(Handler);

  if not RemainderOfBlockIsDead then
  begin
    Commands.IsFallthroughNeeded := True;
    LoadSmi(kFallthroughToken);
    StoreRegister(Commands.Token);
    StoreRegister(Commands.Value);
  end;
  Jump(FinallyLabels.New);

  MarkHandler(Handler, Prediction);
  RecordCommand(Commands, TCommand.kRethrow, nil);
  Bind(FinallyLabels);
  FinallyBody(Commands.Token, Commands.Value, Commands.Message);
  ApplyDeferredCommands(Commands);
end;

procedure TBytecodeGenerator.BuildDisposeScope(Body: TBody; HasAwaitUsing: Boolean);
const
  kAllSync = 0;
  kAtLeastOneAsync = 1;
var
  Stack: TRegister;

  procedure Dispose(Token, Value, Message: TRegister; Resources: LongInt);
  var
    Arguments: TRegisterList;
  begin
    Arguments := NewRegisterList(5);
    MoveRegister(Stack, Arguments[0]);
    MoveRegister(Token, Arguments[1]);
    MoveRegister(Value, Arguments[2]);
    MoveRegister(Message, Arguments[3]);
    LoadSmi(Resources);
    StoreRegister(Arguments[4]);
    CallRuntime(TRuntime.kDisposeDisposableStack, Arguments);
  end;

  procedure AwaitIt;
  begin
    BuildAwait;
  end;

  procedure CatchIt(Context: TRegister);
  var
    Arguments: TRegisterList;
  begin
    Arguments := NewRegisterList(3);
    MoveRegister(FDisposables, Arguments[0]);
    StoreRegister(Arguments[1]);
    LoadTheHole;
    Emit(TBytecode.kSetPendingMessage);
    StoreRegister(Arguments[2]);
    CallRuntime(TRuntime.kHandleExceptionsInDisposeDisposableStack, Arguments);
    StoreRegister(Stack);
  end;

  procedure AtEnd(Token, Value, Message: TRegister);
  var
    Mark, Promise: TRegister;
    Loop: TLoop;
  begin
    if not HasAwaitUsing then
    begin
      Stack := FDisposables;
      Dispose(Token, Value, Message, kAllSync);
      Exit;
    end;
    Promise := NewRegister;
    Stack := NewRegister;
    MoveRegister(FDisposables, Stack);
    Loop := TLoop.Create(kNoSourcePosition);
    EnterLoop(Loop);
    Mark := Allocator.Next;
    Dispose(Token, Value, Message, kAtLeastOneAsync);
    Allocator.ReleaseRegisters(Mark);
    { true once there are no more }
    StoreRegister(Promise);
    LoadTrue;
    CompareReference(Promise);
    JumpIfTrue(TToBooleanMode.kConvertToBoolean, Loop.BreakLabels.New);
    LoadRegister(Promise);
    BuildTryCatch(AwaitIt, CatchIt, FCatchPrediction);
    Bind(Loop.ContinueLabels);
    LeaveLoop;
    Bind(Loop.BreakLabels);
  end;

var
  Mark, Previous: TRegister;
begin
  Mark := Allocator.Next;
  Previous := FDisposables;
  FDisposables := NewRegister;
  CallRuntime(TRuntime.kInitializeDisposableStack);
  StoreRegister(FDisposables);
  if HasAwaitUsing then
    if FFunction.Scope.IsReplModeScope then
      FCatchPrediction := TCatchPrediction.UNCAUGHT_ASYNC_AWAIT
    else
      FCatchPrediction := TCatchPrediction.ASYNC_AWAIT;
  BuildTryFinally(Body, AtEnd, FCatchPrediction);
  FDisposables := Previous;
  Allocator.ReleaseRegisters(Mark);
end;

procedure TBytecodeGenerator.BuildOptionalChain(Body: TBody);
var
  Previous: TBytecodeLabels;
  Done: TBytecodeLabel;
  Saved: QWord;
begin
  Done := TBytecodeLabel.Create;
  Previous := FNullLabels;
  FNullLabels := TBytecodeLabels.Create;
  Saved := FHoleChecks;
  Body;
  Jump(Done);
  Bind(FNullLabels);
  LoadUndefined;
  Bind(Done);
  FHoleChecks := Saved;
  FNullLabels := Previous;
end;

{ --- feedback --- }

function TBytecodeGenerator.NewSlot(Kind: TFeedbackSlotKind): LongInt;
begin
  Result := FSpec.AddSlot(Kind);
end;

function TBytecodeGenerator.NewStoreSlot: LongInt;
begin
  if LanguageMode = TLanguageMode.kStrict then
    Result := NewSlot(TFeedbackSlotKind.kSetNamedStrict)
  else
    Result := NewSlot(TFeedbackSlotKind.kSetNamedSloppy);
end;

function TBytecodeGenerator.NewKeyedStoreSlot: LongInt;
begin
  if LanguageMode = TLanguageMode.kStrict then
    Result := NewSlot(TFeedbackSlotKind.kSetKeyedStrict)
  else
    Result := NewSlot(TFeedbackSlotKind.kSetKeyedSloppy);
end;

function TBytecodeGenerator.NewClosureSlot(Literal: TFunctionLiteral): LongInt;
begin
  { with the receiver }
  Result := FSpec.AddClosure(Literal.ParameterCount + 1);
end;

function TBytecodeGenerator.CachedSlot(Cache: TSlotCacheKind; Index: LongInt; Node: Pointer;
  Kind: TFeedbackSlotKind): LongInt;
var
  Key: QWord;
begin
  { in case of a million variables two may share one, which does no harm }
  Key := (QWord(PtrUInt(Node)) shr 3) or (QWord(LongWord(Index + 1)) shl 44);
  Result := FSlots[Cache].Find(Key);
  if Result >= 0 then
    Exit;
  Result := NewSlot(Kind);
  FSlots[Cache].Add(Key, Result);
end;

function TBytecodeGenerator.LoadGlobalSlot(Variable: TVariable; IsInsideTypeof: Boolean): LongInt;
begin
  if IsInsideTypeof then
    Result := CachedSlot(TSlotCacheKind.kLoadGlobalInsideTypeof, 0, Variable,
      TFeedbackSlotKind.kLoadGlobalInsideTypeof)
  else
    Result := CachedSlot(TSlotCacheKind.kLoadGlobalNotInsideTypeof, 0, Variable,
      TFeedbackSlotKind.kLoadGlobalNotInsideTypeof);
end;

function TBytecodeGenerator.LoadNamedSlot(Obj: TExpression; Name: TAstRawString): LongInt;
begin
  { the same property of the same variable }
  if Obj.IsVariableProxy then
    Result := CachedSlot(TSlotCacheKind.kLoadProperty, TVariableProxy(Obj).Variable.Index, Name,
      TFeedbackSlotKind.kLoadProperty)
  else
    Result := NewSlot(TFeedbackSlotKind.kLoadProperty);
end;

function TBytecodeGenerator.StoreNamedSlot(Obj: TExpression; Name: TAstRawString): LongInt;
begin
  if not Obj.IsVariableProxy then
    Result := NewStoreSlot
  else if LanguageMode = TLanguageMode.kStrict then
    Result := CachedSlot(TSlotCacheKind.kSetNamedStrict, TVariableProxy(Obj).Variable.Index, Name,
      TFeedbackSlotKind.kSetNamedStrict)
  else
    Result := CachedSlot(TSlotCacheKind.kSetNamedSloppy, TVariableProxy(Obj).Variable.Index, Name,
      TFeedbackSlotKind.kSetNamedSloppy);
end;

{ --- the function --- }

constructor TBytecodeGenerator.Create(AFunction: TFunctionLiteral; AStrings: TAstValueFactory;
  AStackLimit: PtrUInt);
begin
  inherited Create(AFunction.Scope.ParameterCount + 1, AFunction.Scope.StackSlotCount);
  FFunction := AFunction;
  FStrings := AStrings;
  FClosureScope := AFunction.Scope;
  FCurrentScope := AFunction.Scope;
  FStackLimit := AStackLimit;
  FSpec := TFeedbackVectorSpec.Create;
  FDeclarations := TTopLevelDeclarations.Create;
  FNewTargetOrGenerator := kInvalidRegister;
  FDisposables := kInvalidRegister;
  FCatchPrediction := TCatchPrediction.UNCAUGHT;
end;

function TBytecodeGenerator.LanguageMode: TLanguageMode;
begin
  Result := FCurrentScope.LanguageMode;
end;

function TBytecodeGenerator.FunctionKind: TFunctionKind;
begin
  Result := FFunction.Kind;
end;

function TBytecodeGenerator.Generate: Boolean;
var
  I: LongInt;
begin
  EnterContext(FClosureScope);
  EnterControl(TControlKind.kTopLevel);
  AllocateTopLevelRegisters;
  SetFunctionStartPosition(FFunction.StartPosition);
  if FFunction.CanSuspend then
  begin
    { how often it really stops is known at the end }
    FGeneratorTable := NewJumpTable(FFunction.SuspendCount, 0);
    SwitchOnGeneratorState(FNewTargetOrGenerator, FGeneratorTable);
  end;
  if FClosureScope.NeedsContext and not FClosureScope.IsScriptScope and not FClosureScope.IsModuleScope then
  begin
    BuildNewLocalActivationContext;
    EnterContext(FClosureScope);
    BuildLocalActivationContextInitialization;
    GenerateBody;
    LeaveContext;
  end
  else
    GenerateBody;
  for I := 0 to FHoleCheckVariables.Count - 1 do
    FHoleCheckVariables[I].HoleCheckBitmapIndex := 0;
  if FFunction.CanSuspend then
    TrimJumpTable(FGeneratorTable, FSuspendCount);
  LeaveControl;
  LeaveContext;
  { the original gives them their places when it makes the constants }
  for I := 0 to FDeclarations.Items.Count - 1 do
    if FDeclarations.Items[I].FunctionLiteral <> nil then
      FDeclarations.Items.At(I).ClosureSlot := NewClosureSlot(FDeclarations.Items[I].FunctionLiteral);
  Finish;
  Result := not FHasStackOverflow;
end;

procedure TBytecodeGenerator.AllocateTopLevelRegisters;
var
  Variable: TVariable;
begin
  if IsResumableFunction(FunctionKind) then
    Variable := FClosureScope.GeneratorObjectVariable
  else
    Variable := FClosureScope.NewTargetVariable;
  if Variable = nil then
    Exit;
  if Variable.Location = TVariableLocation.LOCAL then
    FNewTargetOrGenerator := Variable.Index
  else
    FNewTargetOrGenerator := NewRegister;
end;

procedure TBytecodeGenerator.GenerateBody;
var
  Start: LongInt;
begin
  GenerateBodyPrologue;
  if IsBaseConstructor(FunctionKind) then
  begin
    if FFunction.Scope.ClassScopeHasPrivateBrand then
      BuildPrivateBrandInitialization(kReceiverRegister, FFunction.Scope.OuterScope.AsClassScope.Brand);
    if FFunction.RequiresInstanceMembersInitializer then
      BuildInstanceMemberInitialization(kClosureRegister, kReceiverRegister);
    GenerateStatements;
  end
  else if FunctionKind = TFunctionKind.kDerivedConstructor then
    GenerateDerivedConstructorBody
  else if IsAsyncGeneratorFunction(FunctionKind) then
    GenerateAsyncGeneratorFunctionBody
  else if IsAsyncFunction(FunctionKind) or (FunctionKind = TFunctionKind.kModuleWithTopLevelAwait) then
    GenerateAsyncFunctionBody
  else
  begin
    Start := Ord(BuildInitializationBlockForParameters);
    if IsResumableFunction(FunctionKind) then
      BuildGeneratorObjectVariableInitialization;
    GenerateStatements(Start);
  end;
end;

procedure TBytecodeGenerator.GenerateBodyPrologue;
begin
  VisitArgumentsObject(FClosureScope.Arguments);
  VisitRestArguments(FClosureScope.RestParameter);
  VisitThisFunctionVariable(FClosureScope.FunctionVariable);
  VisitThisFunctionVariable(FClosureScope.ThisFunctionVariable);
  VisitNewTargetVariable(FClosureScope.NewTargetVariable);
  if FClosureScope.IsScriptScope then
    VisitGlobalDeclarations
  else if FClosureScope.IsModuleScope then
    VisitModuleDeclarations
  else
    VisitDeclarations(FClosureScope);
  VisitModuleNamespaceImports;
end;

procedure TBytecodeGenerator.GenerateDerivedConstructorBody;
var
  Check, ReturnThis: TBytecodeLabels;
  Control: TControlScope;
  Value: TRegister;
  Saved: QWord;
begin
  { what is returned must be an object, or else this }
  Check := TBytecodeLabels.Create;
  Value := NewRegister;
  Control := EnterControl(TControlKind.kDerivedConstructor);
  Control.ResultRegister := Value;
  Control.BreakLabels := Check;
  Saved := FHoleChecks;
  GenerateStatementsWithoutReturn;
  FHoleChecks := Saved;
  if Check.IsEmpty then
  begin
    if not RemainderOfBlockIsDead then
    begin
      BuildThisLoad;
      BuildReturn(FFunction.ReturnPosition);
    end;
  end
  else
  begin
    ReturnThis := TBytecodeLabels.Create;
    if not RemainderOfBlockIsDead then
      Jump(ReturnThis.New);
    Bind(Check);
    LoadRegister(Value);
    Jump(ReturnThis.New, TBytecode.kJumpIfUndefined);
    BuildReturn(FFunction.ReturnPosition);
    Bind(ReturnThis);
    BuildThisLoad;
    BuildReturn(FFunction.ReturnPosition);
  end;
  LeaveControl;
end;

procedure TBytecodeGenerator.GenerateAsyncFunctionBody;
var
  Outer: TCatchPrediction;

  procedure TryIt;
  begin
    GenerateStatements;
    FCatchPrediction := Outer;
  end;

  procedure Reject(Context: TRegister);
  var
    Arguments: TRegisterList;
  begin
    Arguments := NewRegisterList(2);
    MoveRegister(FNewTargetOrGenerator, Arguments[0]);
    StoreRegister(Arguments[1]);
    if not FFunction.Scope.IsReplModeScope then
    begin
      LoadTheHole;
      Emit(TBytecode.kSetPendingMessage);
    end;
    CallRuntime(TRuntime.kInlineAsyncFunctionReject, Arguments);
    BuildReturn(kNoSourcePosition);
  end;

begin
  BuildGeneratorObjectVariableInitialization;
  Outer := FCatchPrediction;
  if FFunction.Scope.IsReplModeScope then
    FCatchPrediction := TCatchPrediction.UNCAUGHT_ASYNC_AWAIT
  else
    FCatchPrediction := TCatchPrediction.ASYNC_AWAIT;
  BuildTryCatch(TryIt, Reject, FCatchPrediction);
end;

procedure TBytecodeGenerator.GenerateAsyncGeneratorFunctionBody;
var
  Start: LongInt;

  procedure TryIt;
  begin
    GenerateStatements(Start);
  end;

  procedure Reject(Context: TRegister);
  var
    Mark: TRegister;
    Arguments: TRegisterList;
  begin
    Mark := Allocator.Next;
    Arguments := NewRegisterList(2);
    MoveRegister(FNewTargetOrGenerator, Arguments[0]);
    StoreRegister(Arguments[1]);
    LoadTheHole;
    Emit(TBytecode.kSetPendingMessage);
    CallRuntime(TRuntime.kInlineAsyncGeneratorReject, Arguments);
    Perform(TCommand.kReturn);
    Allocator.ReleaseRegisters(Mark);
  end;

  procedure TryAll;
  begin
    BuildTryCatch(TryIt, Reject, FCatchPrediction);
  end;

  procedure Close(Token, Value, Message: TRegister);
  var
    Argument: TRegister;
  begin
    Argument := NewRegister;
    MoveRegister(FNewTargetOrGenerator, Argument);
    CallRuntime(TRuntime.kInlineGeneratorClose, Argument);
    Allocator.ReleaseRegister(Argument);
  end;

begin
  FCatchPrediction := TCatchPrediction.ASYNC_AWAIT;
  Start := Ord(BuildInitializationBlockForParameters);
  BuildGeneratorObjectVariableInitialization;
  BuildTryFinally(TryAll, Close, FCatchPrediction);
end;

procedure TBytecodeGenerator.GenerateStatements(Start: LongInt);
begin
  GenerateStatementsWithoutReturn(Start);
  if RemainderOfBlockIsDead then
    Exit;
  LoadUndefined;
  if IsAsyncFunction(FunctionKind) or (FunctionKind = TFunctionKind.kModuleWithTopLevelAwait) then
    Perform(TCommand.kAsyncReturn, nil, FFunction.ReturnPosition)
  else
    Perform(TCommand.kReturn, nil, FFunction.ReturnPosition);
end;

procedure TBytecodeGenerator.GenerateStatementsWithoutReturn(Start: LongInt);

  procedure Body;
  begin
    VisitStatements(FFunction.Body, Start);
  end;

begin
  if FClosureScope.HasUsingDeclaration or FClosureScope.HasAwaitUsingDeclaration then
    BuildDisposeScope(Body, FClosureScope.HasAwaitUsingDeclaration)
  else
    Body;
end;

function TBytecodeGenerator.BuildInitializationBlockForParameters: Boolean;
var
  Mark: TRegister;
begin
  Result := (FFunction.Body.Count > 0) and (FFunction.Body[0].NodeType = TNodeType.kBlock) and
    TBlock(FFunction.Body[0]).IsInitializationBlockForParameters;
  if not Result then
    Exit;
  Mark := Allocator.Next;
  VisitBlockStatements(TBlock(FFunction.Body[0]));
  Allocator.ReleaseRegisters(Mark);
end;

procedure TBytecodeGenerator.BuildGeneratorObjectVariableInitialization;
var
  Mark: TRegister;
  Arguments: TRegisterList;
begin
  Mark := Allocator.Next;
  Arguments := NewRegisterList(2);
  MoveRegister(kClosureRegister, Arguments[0]);
  MoveRegister(kReceiverRegister, Arguments[1]);
  if IsAsyncFunction(FunctionKind) and not IsAsyncGeneratorFunction(FunctionKind) or
    (FunctionKind = TFunctionKind.kModuleWithTopLevelAwait) then
    CallRuntime(TRuntime.kInlineAsyncFunctionEnter, Arguments)
  else
    CallRuntime(TRuntime.kInlineCreateJSGeneratorObject, Arguments);
  StoreRegister(FNewTargetOrGenerator);
  if FClosureScope.GeneratorObjectVariable.Location <> TVariableLocation.LOCAL then
    BuildVariableAssignment(FClosureScope.GeneratorObjectVariable, TToken.kInit, THoleCheckMode.kElided);
  Allocator.ReleaseRegisters(Mark);
end;

procedure TBytecodeGenerator.BuildReturn(Position: LongInt);
begin
  SetStatementPosition(Position);
  Emit(TBytecode.kReturn);
end;

procedure TBytecodeGenerator.BuildAsyncReturn(Position: LongInt);
var
  Mark: TRegister;
  Arguments: TRegisterList;
  IsGenerator: Boolean;
begin
  Mark := Allocator.Next;
  IsGenerator := IsAsyncGeneratorFunction(FunctionKind);
  Arguments := NewRegisterList(2 + Ord(IsGenerator));
  MoveRegister(FNewTargetOrGenerator, Arguments[0]);
  StoreRegister(Arguments[1]);
  if IsGenerator then
  begin
    { it is done }
    LoadTrue;
    StoreRegister(Arguments[2]);
    CallRuntime(TRuntime.kInlineAsyncGeneratorResolve, Arguments);
  end
  else
    CallRuntime(TRuntime.kInlineAsyncFunctionResolve, Arguments);
  BuildReturn(Position);
  Allocator.ReleaseRegisters(Mark);
end;

procedure TBytecodeGenerator.VisitArgumentsObject(Variable: TVariable);
begin
  if Variable = nil then
    Exit;
  if FClosureScope.GetArgumentsType = TCreateArgumentsType.kMappedArguments then
    Emit(TBytecode.kCreateMappedArguments)
  else
    Emit(TBytecode.kCreateUnmappedArguments);
  BuildVariableAssignment(Variable, TToken.kAssign, THoleCheckMode.kElided);
end;

procedure TBytecodeGenerator.VisitRestArguments(Variable: TVariable);
begin
  if Variable = nil then
    Exit;
  Emit(TBytecode.kCreateRestParameter);
  BuildVariableAssignment(Variable, TToken.kAssign, THoleCheckMode.kElided);
end;

procedure TBytecodeGenerator.VisitThisFunctionVariable(Variable: TVariable);
begin
  if Variable = nil then
    Exit;
  LoadRegister(kClosureRegister);
  BuildVariableAssignment(Variable, TToken.kInit, THoleCheckMode.kElided);
end;

procedure TBytecodeGenerator.VisitNewTargetVariable(Variable: TVariable);
begin
  { it is undefined in a function that can suspend, and in its register otherwise }
  if (Variable = nil) or IsResumableFunction(FunctionKind) or (Variable.Location = TVariableLocation.LOCAL) then
    Exit;
  LoadRegister(FNewTargetOrGenerator);
  BuildVariableAssignment(Variable, TToken.kInit, THoleCheckMode.kElided);
end;

procedure TBytecodeGenerator.VisitModuleNamespaceImports;
var
  Mark, Request: TRegister;
  Module: TSourceTextModuleDescriptor;
  Variable: TVariable;
  I: LongInt;
begin
  if not FClosureScope.IsModuleScope then
    Exit;
  Mark := Allocator.Next;
  Request := NewRegister;
  Module := FClosureScope.AsModuleScope.Module;
  for I := 0 to Module.NamespaceImports.Count - 1 do
  begin
    Variable := FClosureScope.LookupLocal(Module.NamespaceImports[I].LocalName);
    if not Variable.IsUsed then
      Continue;
    LoadSmi(Module.NamespaceImports[I].ModuleRequest);
    StoreRegister(Request);
    CallRuntime(TRuntime.kGetModuleNamespace, Request);
    BuildVariableAssignment(Variable, TToken.kInit, THoleCheckMode.kElided);
  end;
  Allocator.ReleaseRegisters(Mark);
end;

procedure TBytecodeGenerator.BuildDeclareCall(Id: TRuntimeFunctionId);
var
  Arguments: TRegisterList;
begin
  if FDeclarations.Items.Count = 0 then
    Exit;
  Arguments := NewRegisterList(2);
  LoadConstant(Constants.InsertNewNode(TConstantKind.kDeclarations, FDeclarations));
  StoreRegister(Arguments[0]);
  MoveRegister(kClosureRegister, Arguments[1]);
  CallRuntime(Id, Arguments);
end;

procedure TBytecodeGenerator.VisitModuleDeclarations;
var
  Mark, Inner: TRegister;
  I: LongInt;
  Declaration: TDeclaration;
  Item: TTopLevelDeclaration;
begin
  Mark := Allocator.Next;
  for I := 0 to FClosureScope.Declarations.Count - 1 do
  begin
    Declaration := FClosureScope.Declarations[I];
    if not Declaration.Variable.IsUsed then
      Continue;
    if Declaration.Variable.Location <> TVariableLocation.MODULE then
    begin
      Inner := Allocator.Next;
      Visit(Declaration);
      Allocator.ReleaseRegisters(Inner);
      Continue;
    end;
    FillChar(Item, SizeOf(Item), 0);
    Item.ModuleIndex := Declaration.Variable.Index;
    if Declaration.NodeType = TNodeType.kFunctionDeclaration then
    begin
      Item.FunctionLiteral := TFunctionDeclaration(Declaration).FunctionLiteral;
      AddToEagerFunctions(Item.FunctionLiteral);
      FDeclarations.Items.Add(Item);
    end
    else if Declaration.Variable.IsExport and Declaration.Variable.BindingNeedsInit then
      FDeclarations.Items.Add(Item);
  end;
  BuildDeclareCall(TRuntime.kDeclareModuleExports);
  Allocator.ReleaseRegisters(Mark);
end;

procedure TBytecodeGenerator.VisitGlobalDeclarations;
var
  Mark: TRegister;
  I: LongInt;
  Declaration: TDeclaration;
  Item: TTopLevelDeclaration;
begin
  Mark := Allocator.Next;
  for I := 0 to FClosureScope.Declarations.Count - 1 do
  begin
    Declaration := FClosureScope.Declarations[I];
    { let and const in the scope of the script are made with its context }
    if Declaration.Variable.Location <> TVariableLocation.UNALLOCATED then
      Continue;
    FillChar(Item, SizeOf(Item), 0);
    Item.Name := Declaration.Variable.Name;
    if Declaration.NodeType = TNodeType.kFunctionDeclaration then
    begin
      Item.FunctionLiteral := TFunctionDeclaration(Declaration).FunctionLiteral;
      AddToEagerFunctions(Item.FunctionLiteral);
    end;
    FDeclarations.Items.Add(Item);
  end;
  BuildDeclareCall(TRuntime.kDeclareGlobals);
  Allocator.ReleaseRegisters(Mark);
end;

procedure TBytecodeGenerator.VisitDeclarations(Scope: TScope);
var
  Mark: TRegister;
  I: LongInt;
begin
  Mark := Allocator.Next;
  for I := 0 to Scope.Declarations.Count - 1 do
  begin
    Visit(Scope.Declarations[I]);
    Allocator.ReleaseRegisters(Mark);
  end;
end;

procedure TBytecodeGenerator.BuildNewLocalActivationContext;
var
  Scope: TResultScope;
  Slots, Entry: LongInt;
  Argument: TRegister;
begin
  EnterResult(Scope, TResultKind.kValue);
  Slots := FClosureScope.HeapSlotCount - kFirstContextSlot;
  Entry := Constants.InsertNode(TConstantKind.kScope, FClosureScope);
  if Slots > kMaximumFunctionContextSlots then
  begin
    Argument := NewRegister;
    LoadConstant(Entry);
    StoreRegister(Argument);
    CallRuntime(TRuntime.kNewFunctionContext, Argument);
    Allocator.ReleaseRegister(Argument);
  end
  else if FClosureScope.IsEvalScope then
    Emit(TBytecode.kCreateEvalContext, [Entry, Slots])
  else
    Emit(TBytecode.kCreateFunctionContext, [Entry, Slots]);
  LeaveResult;
end;

procedure TBytecodeGenerator.BuildLocalActivationContextInitialization;
var
  I: LongInt;
begin
  if FClosureScope.HasThisDeclaration and FClosureScope.Receiver.IsContextSlot then
  begin
    LoadRegister(kReceiverRegister);
    StoreContextSlot(FContext.Reg, FClosureScope.Receiver, 0);
  end;
  for I := 0 to FClosureScope.ParameterCount - 1 do
    if FClosureScope.Parameters[I].IsContextSlot then
    begin
      LoadRegister(RegisterOfParameter(I + 1));
      StoreContextSlot(FContext.Reg, FClosureScope.Parameters[I], 0);
    end;
end;

procedure TBytecodeGenerator.BuildNewLocalBlockContext(Scope: TScope);
begin
  Emit(TBytecode.kCreateBlockContext, [Constants.InsertNode(TConstantKind.kScope, Scope)]);
end;

procedure TBytecodeGenerator.BuildNewLocalWithContext(Scope: TScope);
var
  Obj: TRegister;
begin
  Obj := NewRegister;
  Emit(TBytecode.kToObject, [Obj]);
  Emit(TBytecode.kCreateWithContext, [Obj, Constants.InsertNode(TConstantKind.kScope, Scope)]);
  Allocator.ReleaseRegister(Obj);
end;

procedure TBytecodeGenerator.BuildNewLocalCatchContext(Scope: TScope);
var
  Exception: TRegister;
begin
  Exception := NewRegister;
  StoreRegister(Exception);
  Emit(TBytecode.kCreateCatchContext, [Exception, Constants.InsertNode(TConstantKind.kScope, Scope)]);
  Allocator.ReleaseRegister(Exception);
end;

{ --- visiting --- }

procedure TBytecodeGenerator.Visit(Node: TAstNode);
var
  Here: Byte;

  procedure VisitChain;
  begin
    VisitForAccumulatorValue(TOptionalChain(Node).Expression);
  end;

begin
  if FHasStackOverflow then
    Exit;
  if PtrUInt(@Here) < FStackLimit then
  begin
    FHasStackOverflow := True;
    Exit;
  end;
  case Node.NodeType of
    TNodeType.kVariableDeclaration: VisitVariableDeclaration(TVariableDeclaration(Node));
    TNodeType.kFunctionDeclaration: VisitFunctionDeclaration(TFunctionDeclaration(Node));
    TNodeType.kDoWhileStatement: VisitDoWhileStatement(TDoWhileStatement(Node));
    TNodeType.kWhileStatement: VisitWhileStatement(TWhileStatement(Node));
    TNodeType.kForStatement: VisitForStatement(TForStatement(Node));
    TNodeType.kForInStatement: VisitForInStatement(TForInStatement(Node));
    TNodeType.kForOfStatement: VisitForOfStatement(TForOfStatement(Node));
    TNodeType.kBlock: VisitBlock(TBlock(Node));
    TNodeType.kSwitchStatement: VisitSwitchStatement(TSwitchStatement(Node));
    TNodeType.kExpressionStatement:
      begin
        SetStatementPosition(Node.Position);
        VisitForEffect(TExpressionStatement(Node).Expression);
      end;
    TNodeType.kEmptyStatement: ;
    TNodeType.kSloppyBlockFunctionStatement: Visit(TSloppyBlockFunctionStatement(Node).Statement);
    TNodeType.kIfStatement: VisitIfStatement(TIfStatement(Node));
    TNodeType.kContinueStatement:
      begin
        SetStatementPosition(Node.Position);
        Perform(TCommand.kContinue, TContinueStatement(Node).Target);
      end;
    TNodeType.kBreakStatement:
      begin
        SetStatementPosition(Node.Position);
        Perform(TCommand.kBreak, TBreakStatement(Node).Target);
      end;
    TNodeType.kReturnStatement: VisitReturnStatement(TReturnStatement(Node));
    TNodeType.kWithStatement: VisitWithStatement(TWithStatement(Node));
    TNodeType.kTryCatchStatement: VisitTryCatchStatement(TTryCatchStatement(Node));
    TNodeType.kTryFinallyStatement: VisitTryFinallyStatement(TTryFinallyStatement(Node));
    TNodeType.kDebuggerStatement:
      begin
        SetStatementPosition(Node.Position);
        Emit(TBytecode.kDebugger);
      end;
    TNodeType.kInitializeClassMembersStatement:
      VisitInitializeClassMembersStatement(TInitializeClassMembersStatement(Node));
    TNodeType.kInitializeClassStaticElementsStatement:
      VisitInitializeClassStaticElementsStatement(TInitializeClassStaticElementsStatement(Node));
    TNodeType.kRegExpLiteral:
      Emit(TBytecode.kCreateRegExpLiteral, [EntryOf(TRegExpLiteral(Node).Pattern),
        NewSlot(TFeedbackSlotKind.kLiteral), RegExpFlagsToInt(TRegExpLiteral(Node).Flags)]);
    TNodeType.kObjectLiteral: VisitObjectLiteral(TObjectLiteral(Node));
    TNodeType.kArrayLiteral: VisitArrayLiteral(TArrayLiteral(Node));
    TNodeType.kAssignment: VisitAssignment(TAssignment(Node));
    TNodeType.kAwait:
      begin
        SetExpressionPosition(Node.Position);
        VisitForAccumulatorValue(TSuspend(Node).Expression);
        BuildAwait(Node.Position);
      end;
    TNodeType.kBinaryOperation: VisitBinaryOperation(TBinaryOperation(Node));
    TNodeType.kNaryOperation: VisitNaryOperation(TNaryOperation(Node));
    TNodeType.kCall: VisitCall(TCall(Node));
    TNodeType.kSuperCallForwardArgs: VisitSuperCallForwardArgs(TSuperCallForwardArgs(Node));
    TNodeType.kCallNew: VisitCallNew(TCallNew(Node));
    TNodeType.kCallRuntime: VisitCallRuntime(TCallRuntime(Node));
    TNodeType.kClassLiteral: VisitClassLiteral(TClassLiteral(Node));
    TNodeType.kCompareOperation: VisitCompareOperation(TCompareOperation(Node));
    TNodeType.kCompoundAssignment: VisitCompoundAssignment(TCompoundAssignment(Node));
    TNodeType.kConditionalChain: VisitConditionalChain(TConditionalChain(Node));
    TNodeType.kConditional: VisitConditional(TConditional(Node));
    TNodeType.kCountOperation: VisitCountOperation(TCountOperation(Node));
    TNodeType.kFunctionLiteral: VisitFunctionLiteral(TFunctionLiteral(Node));
    TNodeType.kGetTemplateObject:
      begin
        SetExpressionPosition(Node.Position);
        Emit(TBytecode.kGetTemplateObject, [Constants.InsertNewNode(TConstantKind.kTemplateObject, Node),
          NewSlot(TFeedbackSlotKind.kLiteral)]);
      end;
    TNodeType.kImportCallExpression: VisitImportCall(TImportCallExpression(Node));
    TNodeType.kLiteral: VisitLiteral(TLiteral(Node));
    TNodeType.kOptionalChain: BuildOptionalChain(VisitChain);
    TNodeType.kProperty: VisitProperty(TProperty(Node));
    TNodeType.kSpread: Visit(TSpread(Node).Expression);
    TNodeType.kTemplateLiteral: VisitTemplateLiteral(TTemplateLiteral(Node));
    TNodeType.kThisExpression: BuildThisLoad;
    TNodeType.kThrow:
      begin
        VisitForAccumulatorValue(TThrow(Node).Exception);
        SetExpressionPosition(Node.Position);
        Emit(TBytecode.kThrow);
      end;
    TNodeType.kUnaryOperation: VisitUnaryOperation(TUnaryOperation(Node));
    TNodeType.kVariableProxy:
      begin
        SetExpressionPosition(Node.Position);
        BuildVariableLoad(TVariableProxy(Node).Variable, TVariableProxy(Node).HoleCheckMode);
      end;
    TNodeType.kYield: VisitYield(TSuspend(Node));
    TNodeType.kYieldStar: VisitYieldStar(TSuspend(Node));
  else
    Assert(False);
  end;
end;

function TBytecodeGenerator.VisitForAccumulatorValue(Node: TExpression): TTypeHint;
var
  Scope: TResultScope;
begin
  EnterResult(Scope, TResultKind.kValue);
  Visit(Node);
  Result := Scope.TypeHint;
  if Result <> kUnknownHint then
    Optimizer.AccumulatorHint := Result;
  LeaveResult;
end;

function TBytecodeGenerator.VisitForAccumulatorValueAsPropertyKey(Node: TExpression): TTypeHint;
var
  Scope: TResultScope;
begin
  EnterResult(Scope, TResultKind.kValueAsPropertyKey);
  Visit(Node);
  Result := Scope.TypeHint;
  if Result <> kUnknownHint then
    Optimizer.AccumulatorHint := Result;
  LeaveResult;
end;

function TBytecodeGenerator.VisitForAccumulatorValueInBranch(Node: TExpression): TTypeHint;
var
  Saved: QWord;
begin
  Saved := FHoleChecks;
  Result := VisitForAccumulatorValue(Node);
  FHoleChecks := Saved;
end;

function TBytecodeGenerator.VisitForRegisterValue(Node: TExpression): TRegister;
begin
  VisitForAccumulatorValue(Node);
  Result := NewRegister;
  StoreRegister(Result);
end;

procedure TBytecodeGenerator.VisitForRegisterValue(Node: TExpression; Target: TRegister);
var
  Scope: TResultScope;
begin
  EnterResult(Scope, TResultKind.kValue);
  Visit(Node);
  StoreRegister(Target);
  LeaveResult;
end;

procedure TBytecodeGenerator.VisitAndPushIntoList(Node: TExpression; var List: TRegisterList);
var
  Scope: TResultScope;
begin
  EnterResult(Scope, TResultKind.kValue);
  Visit(Node);
  LeaveResult;
  StoreRegister(Allocator.GrowRegisterList(List));
end;

procedure TBytecodeGenerator.VisitForEffect(Node: TExpression);
var
  Scope: TResultScope;
begin
  EnterResult(Scope, TResultKind.kEffect);
  Visit(Node);
  LeaveResult;
end;

procedure TBytecodeGenerator.BuildTest(Mode: TToBooleanMode; ThenLabels, ElseLabels: TBytecodeLabels;
  Fallthrough: TTestFallthrough);
begin
  case Fallthrough of
    TTestFallthrough.kThen: JumpIfFalse(Mode, ElseLabels.New);
    TTestFallthrough.kElse: JumpIfTrue(Mode, ThenLabels.New);
    TTestFallthrough.kNone:
      begin
        JumpIfTrue(Mode, ThenLabels.New);
        Jump(ElseLabels.New);
      end;
  end;
end;

procedure TBytecodeGenerator.VisitForTest(Node: TExpression; ThenLabels, ElseLabels: TBytecodeLabels;
  Fallthrough: TTestFallthrough);
var
  Scope: TResultScope;
begin
  EnterResult(Scope, TResultKind.kTest);
  Scope.ThenLabels := ThenLabels;
  Scope.ElseLabels := ElseLabels;
  Scope.Fallthrough := Fallthrough;
  Visit(Node);
  LeaveResult;
  if not Scope.IsConsumed then
    BuildTest(ModeOf(Scope.TypeHint), Scope.ThenLabels, Scope.ElseLabels, Scope.Fallthrough);
end;

procedure TBytecodeGenerator.VisitForNullishTest(Node: TExpression; ThenLabels, NextLabels,
  ElseLabels: TBytecodeLabels);
var
  Mode: TToBooleanMode;
begin
  Mode := ModeOf(VisitForAccumulatorValue(Node));
  if Mode <> TToBooleanMode.kAlreadyBoolean then
    Jump(NextLabels.New, TBytecode.kJumpIfUndefinedOrNull);
  BuildTest(Mode, ThenLabels, ElseLabels, TTestFallthrough.kNone);
end;

procedure TBytecodeGenerator.VisitInSameTest(Node: TExpression);
var
  Mark: TRegister;
begin
  Mark := Allocator.Next;
  Visit(Node);
  Allocator.ReleaseRegisters(Mark);
  if FResult.IsConsumed then
    Exit;
  BuildTest(ModeOf(FResult.TypeHint), FResult.ThenLabels, FResult.ElseLabels, FResult.Fallthrough);
  FResult.IsConsumed := True;
end;

procedure TBytecodeGenerator.VisitInScope(Node: TStatement; Scope: TScope);
var
  Outer: TScope;
begin
  Outer := FCurrentScope;
  FCurrentScope := Scope;
  EnterContext(Scope);
  Visit(Node);
  LeaveContext;
  FCurrentScope := Outer;
end;

{$I v8.bytecode_generator_statements.inc}
{$I v8.bytecode_generator_literals.inc}
{$I v8.bytecode_generator_assignments.inc}
{$I v8.bytecode_generator_expressions.inc}

end.
