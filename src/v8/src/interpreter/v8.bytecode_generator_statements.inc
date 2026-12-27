{ statements and declarations. A part of v8.bytecode_generator }

procedure TBytecodeGenerator.VisitVariableDeclaration(Node: TVariableDeclaration);
var
  Variable: TVariable;
  Name: TRegister;
begin
  Variable := Node.Variable;
  if not Variable.IsUsed then
    Exit;
  if Variable.Location = TVariableLocation.LOOKUP then
  begin
    Name := NewRegister;
    LoadString(Variable.Name);
    StoreRegister(Name);
    CallRuntime(TRuntime.kDeclareEvalVar, Name);
    Exit;
  end;
  if not Variable.BindingNeedsInit then
    Exit;
  LoadTheHole;
  case Variable.Location of
    TVariableLocation.LOCAL: StoreRegister(Variable.Index);
    TVariableLocation.PARAMETER: StoreRegister(RegisterOfParameter(Variable.Index + 1));
    TVariableLocation.REPL_GLOBAL, TVariableLocation.CONTEXT: StoreContextSlot(FContext.Reg, Variable, 0);
  else
    Assert(False);
  end;
end;

procedure TBytecodeGenerator.VisitFunctionDeclaration(Node: TFunctionDeclaration);
var
  Variable: TVariable;
  Arguments: TRegisterList;
begin
  Variable := Node.Variable;
  if not Variable.IsUsed then
    Exit;
  case Variable.Location of
    TVariableLocation.PARAMETER, TVariableLocation.LOCAL:
      begin
        VisitFunctionLiteral(Node.FunctionLiteral);
        BuildVariableAssignment(Variable, TToken.kInit, THoleCheckMode.kElided);
      end;
    TVariableLocation.REPL_GLOBAL, TVariableLocation.CONTEXT:
      begin
        VisitFunctionLiteral(Node.FunctionLiteral);
        StoreContextSlot(FContext.Reg, Variable, 0);
      end;
    TVariableLocation.LOOKUP:
      begin
        Arguments := NewRegisterList(2);
        LoadString(Variable.Name);
        StoreRegister(Arguments[0]);
        VisitFunctionLiteral(Node.FunctionLiteral);
        StoreRegister(Arguments[1]);
        CallRuntime(TRuntime.kDeclareEvalFunction, Arguments);
      end;
  else
    Assert(False);
  end;
end;

procedure TBytecodeGenerator.VisitBlock(Node: TBlock);

  procedure Body;
  begin
    VisitBlockStatements(Node);
  end;

var
  Outer: TScope;
  HasContext: Boolean;
begin
  if Node.Scope = nil then
  begin
    VisitBlockStatements(Node);
    Exit;
  end;
  Outer := FCurrentScope;
  FCurrentScope := Node.Scope;
  HasContext := Node.Scope.NeedsContext;
  if HasContext then
  begin
    BuildNewLocalBlockContext(Node.Scope);
    EnterContext(Node.Scope);
  end;
  if Node.Scope.HasUsingDeclaration or Node.Scope.HasAwaitUsingDeclaration then
    BuildDisposeScope(Body, Node.Scope.HasAwaitUsingDeclaration)
  else
    VisitBlockStatements(Node);
  if HasContext then
    LeaveContext;
  FCurrentScope := Outer;
end;

procedure TBytecodeGenerator.VisitBlockStatements(Node: TBlock);
var
  Control: TControlScope;
begin
  if Node.Scope <> nil then
    VisitDeclarations(Node.Scope);
  if not Node.IsBreakable then
  begin
    VisitStatements(Node.Statements);
    Exit;
  end;
  Control := EnterControl(TControlKind.kBreakable);
  Control.Statement := Node;
  Control.BreakLabels := TBytecodeLabels.Create;
  VisitStatements(Node.Statements);
  FHoleChecks := FHoleChecks and Control.HoleChecks;
  LeaveControl;
  Bind(Control.BreakLabels);
end;

function TBytecodeGenerator.IsPrototypeAssignment(Statement: TStatement;
  var Assignments: TPrototypeAssignments): Boolean;
var
  Assignment: TAssignment;
  Target, Prototype: TProperty;
  Name: TAstRawString;
  Variable: TVariable;
  Item: TPrototypeAssignment;
begin
  Result := False;
  if (Statement.NodeType <> TNodeType.kExpressionStatement) or
    not TExpressionStatement(Statement).Expression.IsAssignment then
    Exit;
  Assignment := TAssignment(TExpressionStatement(Statement).Expression);
  if (Assignment.Op <> TToken.kAssign) or
    not (Assignment.Value.IsLiteral or Assignment.Value.IsFunctionLiteral) or not Assignment.Target.IsProperty then
    Exit;
  Target := TProperty(Assignment.Target);
  if not Target.Key.IsPropertyName or not Target.Obj.IsProperty then
    Exit;
  Name := TLiteral(Target.Key).AsRawString;
  if (Name = FStrings[TAstString.kProtoString]) or (Name = FStrings[TAstString.kConstructorString]) then
    Exit;
  Prototype := TProperty(Target.Obj);
  if not Prototype.Key.IsStringLiteral or
    (TLiteral(Prototype.Key).AsRawString <> FStrings[TAstString.kPrototypeString]) or
    not Prototype.Obj.IsVariableProxy then
    Exit;
  Variable := TVariableProxy(Prototype.Obj).Variable;
  if not Variable.IsStackAllocated and not (Variable.IsContextSlot and
    (Variable.MaybeAssigned = TMaybeAssignedFlag.kNotAssigned)) then
    Exit;
  if Assignments = nil then
  begin
    Assignments := TPrototypeAssignments.Create;
    Assignments.FVariable := Variable;
    Assignments.FHoleCheckMode := TVariableProxy(Prototype.Obj).HoleCheckMode;
  end
  else if (Assignments.FVariable <> Variable) or (Assignments.FNames.Find(PtrUInt(Name)) >= 0) then
    Exit;
  Assignments.FNames.Add(PtrUInt(Name), 0);
  Item.Name := Name;
  Item.Value := Assignment.Value;
  Assignments.Items.Add(Item);
  Result := True;
end;

procedure TBytecodeGenerator.VisitPrototypeAssignments(Assignments: TPrototypeAssignments);
var
  Entry, FirstSlot, Slot, I: LongInt;
  Literal: TFunctionLiteral;
begin
  Entry := Constants.InsertNewNode(TConstantKind.kPrototypeAssignments, Assignments);
  FirstSlot := -1;
  for I := 0 to Assignments.Items.Count - 1 do
    if Assignments.Items[I].Value.IsFunctionLiteral then
    begin
      Literal := TFunctionLiteral(Assignments.Items[I].Value);
      Slot := NewClosureSlot(Literal);
      if FirstSlot < 0 then
        FirstSlot := Slot;
      AddToEagerFunctions(Literal);
    end;
  if FirstSlot < 0 then
    FirstSlot := 0;
  BuildVariableLoad(Assignments.FVariable, Assignments.FHoleCheckMode);
  Emit(TBytecode.kSetPrototypeProperties, [Entry, FirstSlot]);
end;

procedure TBytecodeGenerator.VisitStatements(const Statements: TStatementList; Start: LongInt);
var
  Next: LongInt;
  Mark: TRegister;
  Assignments: TPrototypeAssignments;
begin
  if RemainderOfBlockIsDead then
    Exit;
  while Start < Statements.Count do
  begin
    Assignments := nil;
    Next := Start;
    while (Next < Statements.Count) and IsPrototypeAssignment(Statements[Next], Assignments) do
      Inc(Next);
    if Next - Start >= kMinimumPrototypeAssignments then
    begin
      VisitPrototypeAssignments(Assignments);
      Start := Next;
      Continue;
    end;
    Mark := Allocator.Next;
    Visit(Statements[Start]);
    Allocator.ReleaseRegisters(Mark);
    if RemainderOfBlockIsDead then
      Exit;
    Inc(Start);
  end;
end;

procedure TBytecodeGenerator.VisitIfStatement(Node: TIfStatement);
var
  ThenLabels, ElseLabels, EndLabels: TBytecodeLabels;
  Saved, Merged: QWord;
begin
  SetStatementPosition(Node.Position);
  if Node.Condition.ToBooleanIsTrue then
    Visit(Node.ThenStatement)
  else if Node.Condition.ToBooleanIsFalse then
  begin
    if Node.HasElseStatement then
      Visit(Node.ElseStatement);
  end
  else
  begin
    ThenLabels := TBytecodeLabels.Create;
    ElseLabels := TBytecodeLabels.Create;
    EndLabels := TBytecodeLabels.Create;
    VisitForTest(Node.Condition, ThenLabels, ElseLabels, TTestFallthrough.kThen);
    Saved := FHoleChecks;
    Bind(ThenLabels);
    Visit(Node.ThenStatement);
    Merged := FHoleChecks;
    FHoleChecks := Saved;
    if Node.HasElseStatement then
    begin
      Jump(EndLabels.New);
      Bind(ElseLabels);
      Visit(Node.ElseStatement);
    end;
    FHoleChecks := FHoleChecks and Merged;
    if not ElseLabels.IsBound then
      Bind(ElseLabels);
    Bind(EndLabels);
  end;
end;

procedure TBytecodeGenerator.VisitReturnStatement(Node: TReturnStatement);
var
  Position: LongInt;
begin
  SetStatementPosition(Node.Position);
  VisitForAccumulatorValue(Node.Expression);
  Position := Node.EndPosition;
  if Position = TReturnStatement.kFunctionLiteralReturnPosition then
    Position := FFunction.ReturnPosition;
  if Node.ReturnType <> TReturnType.kNormal then
    Perform(TCommand.kAsyncReturn, nil, Position)
  else
    Perform(TCommand.kReturn, nil, Position);
end;

procedure TBytecodeGenerator.VisitWithStatement(Node: TWithStatement);
begin
  SetStatementPosition(Node.Position);
  VisitForAccumulatorValue(Node.Expression);
  BuildNewLocalWithContext(Node.Scope);
  VisitInScope(Node.Statement, Node.Scope);
end;

{ is it a case for a jump table? }
function IsSmiCase(Node: TExpression; out Value: LongInt): Boolean;
begin
  Value := 0;
  Result := Node.IsSmiLiteral;
  if Result then
    Value := TLiteral(Node).SmiValue
  else if Node.IsNumberLiteral then
    { also -0 }
    Result := TLiteral(Node).AsNumber = 0;
end;

procedure TBytecodeGenerator.VisitSwitchStatement(Node: TSwitchStatement);
var
  { which case comes first for a number }
  Covered: TPlaceMap;
  CoveredCount, Lowest, Highest: LongInt;

  function FindCovered(ALabel: TExpression; out Value: LongInt): LongInt;
  begin
    Result := -1;
    if IsSmiCase(ALabel, Value) then
      Result := Covered.Find(LongWord(Value));
  end;

  function IsTableWorthIt: Boolean;
  var
    I, Value: LongInt;
  begin
    CoveredCount := 0;
    Lowest := High(LongInt);
    Highest := Low(LongInt);
    for I := 0 to Node.Cases.Count - 1 do
    begin
      if Node.Cases[I].CaseLabel = nil then
        Continue;
      if not Node.Cases[I].CaseLabel.IsLiteral then
        Break;
      if not IsSmiCase(Node.Cases[I].CaseLabel, Value) or (Covered.Find(LongWord(Value)) >= 0) then
        Continue;
      Covered.Add(LongWord(Value), I);
      Inc(CoveredCount);
      if Value < Lowest then
        Lowest := Value;
      if Value > Highest then
        Highest := Value;
    end;
    Result := (CoveredCount >= kSwitchTableMinCases) and
      (Int64(Highest) - Lowest + 1 < Int64(kSwitchTableSpreadThreshold) * Node.Cases.Count);
  end;

var
  Table: TBytecodeJumpTable;
  Control: TControlScope;
  Fallthrough, DefaultLabels: TBytecodeLabels;
  CaseLabels: TZoneList<TBytecodeLabel>;
  CaseLabel: TBytecodeLabel;
  CompareCount, DefaultCase, I, Place, Value, Number: LongInt;
  Mark, Tag, Scratch: TRegister;
  Saved, Before: QWord;
  IsBranch, IsSaved: Boolean;
begin
  FillChar(Covered, SizeOf(Covered), 0);
  CaseLabels.Clear;
  CompareCount := Node.Cases.Count;
  Table := nil;
  if IsTableWorthIt then
  begin
    Dec(CompareCount, CoveredCount);
    Table := NewJumpTable(Highest - Lowest + 1, Lowest);
  end;
  Control := EnterControl(TControlKind.kBreakable);
  Control.Statement := Node;
  Control.BreakLabels := TBytecodeLabels.Create;
  DefaultLabels := TBytecodeLabels.Create;
  DefaultCase := -1;
  IsBranch := False;

  SetStatementPosition(Node.Position);
  VisitForAccumulatorValue(Node.Tag);
  if Table <> nil then
  begin
    { it must be a small number }
    Fallthrough := TBytecodeLabels.Create;
    Mark := Allocator.Next;
    Scratch := NewRegister;
    Tag := NewRegister;
    StoreRegister(Tag);
    Emit(TBytecode.kTestTypeOf, [Ord(TTypeOfFlag.kNumber)]);
    JumpIfFalse(TToBooleanMode.kAlreadyBoolean, Fallthrough.New);
    LoadRegister(Tag);
    LoadSmi(kSmiMinValue);
    StoreRegister(Scratch);
    CompareOperation(TToken.kGreaterThanEq, Tag);
    JumpIfFalse(TToBooleanMode.kAlreadyBoolean, Fallthrough.New);
    LoadRegister(Tag);
    LoadSmi(kSmiMaxValue);
    StoreRegister(Scratch);
    CompareOperation(TToken.kLessThanEq, Tag);
    JumpIfFalse(TToBooleanMode.kAlreadyBoolean, Fallthrough.New);
    LoadRegister(Tag);
    BinaryOperationSmi(TToken.kBitOr, 0, NewSlot(TFeedbackSlotKind.kBinaryOp));
    StoreRegister(Scratch);
    CompareOperation(TToken.kEqStrict, Tag);
    JumpIfFalse(TToBooleanMode.kAlreadyBoolean, Fallthrough.New);
    LoadRegister(Scratch);
    SwitchOnSmi(Table);
    Bind(Fallthrough);
    for I := Lowest to Highest do
      if Covered.Find(LongWord(I)) < 0 then
        Bind(Table, I);
    if CompareCount <> 0 then
    begin
      IsBranch := True;
      LoadRegister(Tag);
    end;
    Allocator.ReleaseRegisters(Mark);
  end;

  if CompareCount <> 0 then
  begin
    Tag := NewRegister;
    StoreRegister(Tag);
    IsSaved := False;
    Saved := 0;
    for I := 0 to Node.Cases.Count - 1 do
      if Node.Cases[I].CaseLabel = nil then
        DefaultCase := I
      else if (Table = nil) or (FindCovered(Node.Cases[I].CaseLabel, Value) < 0) then
      begin
        { all but the first may never be computed }
        if IsBranch and not IsSaved then
        begin
          Saved := FHoleChecks;
          IsSaved := True;
        end;
        VisitForAccumulatorValue(Node.Cases[I].CaseLabel);
        CompareOperation(TToken.kEqStrict, Tag);
        CaseLabel := TBytecodeLabel.Create;
        CaseLabels.Add(CaseLabel);
        JumpIfTrue(TToBooleanMode.kAlreadyBoolean, CaseLabel);
        IsBranch := True;
      end;
    if IsSaved then
      FHoleChecks := Saved;
    Allocator.ReleaseRegister(Tag);
  end;
  if DefaultCase >= 0 then
    Jump(DefaultLabels.New)
  else
    Jump(Control.BreakLabels.New);

  Number := 0;
  Before := FHoleChecks;
  for I := 0 to Node.Cases.Count - 1 do
  begin
    if I = DefaultCase then
      Bind(DefaultLabels)
    else
    begin
      Place := -1;
      if Table <> nil then
        Place := FindCovered(Node.Cases[I].CaseLabel, Value);
      if Place = I then
        Bind(Table, Value)
      else if Place < 0 then
      begin
        Bind(CaseLabels[Number]);
        Inc(Number);
      end;
    end;
    VisitStatements(Node.Cases[I].Statements);
    Control.HoleChecks := Control.HoleChecks and FHoleChecks;
    FHoleChecks := Before;
  end;
  if DefaultCase >= 0 then
    FHoleChecks := Control.HoleChecks;
  LeaveControl;
  Bind(Control.BreakLabels);
end;

procedure TBytecodeGenerator.VisitIterationBody(Node: TIterationStatement; Loop: TLoop);
var
  Control: TControlScope;
begin
  Control := EnterControl(TControlKind.kIteration);
  Control.Statement := Node;
  Control.BreakLabels := Loop.BreakLabels;
  Control.ContinueLabels := Loop.ContinueLabels;
  Visit(Node.Body);
  FHoleChecks := FHoleChecks and Control.HoleChecks;
  LeaveControl;
  Bind(Loop.ContinueLabels);
end;

procedure TBytecodeGenerator.VisitDoWhileStatement(Node: TDoWhileStatement);
var
  Loop: TLoop;
  Again: TBytecodeLabels;
  Saved: QWord;
begin
  Loop := TLoop.Create(Node.Position);
  Saved := FHoleChecks;
  if Node.Condition.ToBooleanIsFalse then
  begin
    VisitIterationBody(Node, Loop);
    FHoleChecks := Saved;
  end
  else
  begin
    EnterLoop(Loop);
    VisitIterationBody(Node, Loop);
    FHoleChecks := Saved;
    if not Node.Condition.ToBooleanIsTrue then
    begin
      SetStatementPosition(Node.Condition.Position);
      Again := TBytecodeLabels.Create;
      if Loop.BreakLabels.IsEmpty then
        VisitForTest(Node.Condition, Again, Loop.BreakLabels, TTestFallthrough.kThen)
      else
      begin
        VisitForTest(Node.Condition, Again, Loop.BreakLabels, TTestFallthrough.kThen);
        FHoleChecks := Saved;
      end;
      Bind(Again);
    end;
    LeaveLoop;
  end;
  Bind(Loop.BreakLabels);
end;

procedure TBytecodeGenerator.VisitWhileStatement(Node: TWhileStatement);
var
  Loop: TLoop;
  Body: TBytecodeLabels;
  Saved: QWord;
begin
  if Node.Condition.ToBooleanIsFalse then
    Exit;
  Loop := TLoop.Create(Node.Position);
  EnterLoop(Loop);
  if not Node.Condition.ToBooleanIsTrue then
  begin
    SetStatementPosition(Node.Condition.Position);
    Body := TBytecodeLabels.Create;
    VisitForTest(Node.Condition, Body, Loop.BreakLabels, TTestFallthrough.kThen);
    Bind(Body);
  end;
  Saved := FHoleChecks;
  VisitIterationBody(Node, Loop);
  FHoleChecks := Saved;
  LeaveLoop;
  Bind(Loop.BreakLabels);
end;

procedure TBytecodeGenerator.VisitForStatement(Node: TForStatement);
var
  Loop: TLoop;
  Body: TBytecodeLabels;
  Saved: QWord;
begin
  if Node.Init <> nil then
    Visit(Node.Init);
  if (Node.Condition <> nil) and Node.Condition.ToBooleanIsFalse then
    Exit;
  Loop := TLoop.Create(Node.Position);
  EnterLoop(Loop);
  if (Node.Condition <> nil) and not Node.Condition.ToBooleanIsTrue then
  begin
    SetStatementPosition(Node.Condition.Position);
    Body := TBytecodeLabels.Create;
    VisitForTest(Node.Condition, Body, Loop.BreakLabels, TTestFallthrough.kThen);
    Bind(Body);
  end;
  Saved := FHoleChecks;
  VisitIterationBody(Node, Loop);
  if Node.Next <> nil then
  begin
    SetStatementPosition(Node.Next.Position);
    Visit(Node.Next);
  end;
  FHoleChecks := Saved;
  LeaveLoop;
  Bind(Loop.BreakLabels);
end;

procedure TBytecodeGenerator.VisitForInStatement(Node: TForInStatement);
var
  NothingLabel: TBytecodeLabel;
  Slot: LongInt;
  Outer: TScope;
  Receiver, Index: TRegister;
  Triple: TRegisterList;
  Loop: TLoop;
  Saved: QWord;
  Effect: TResultScope;
  Target: TAssignmentTarget;
  ForIn: TForInScope;
begin
  if Node.Subject.IsNullOrUndefinedLiteral then
    Exit;
  NothingLabel := TBytecodeLabel.Create;
  Slot := NewSlot(TFeedbackSlotKind.kForIn);
  SetStatementPosition(Node.Subject.Position);
  Outer := FCurrentScope;
  if Node.SubjectScope <> nil then
    FCurrentScope := Node.SubjectScope;
  VisitForAccumulatorValue(Node.Subject);
  FCurrentScope := Outer;
  Jump(NothingLabel, TBytecode.kJumpIfUndefinedOrNull);
  Receiver := NewRegister;
  Emit(TBytecode.kToObject, [Receiver]);

  { the cache, its names and how many they are }
  Triple := NewRegisterList(3);
  Emit(TBytecode.kForInEnumerate, [Receiver]);
  Emit(TBytecode.kForInPrepare, [Triple.First, Slot]);
  Index := NewRegister;
  LoadSmi(0);
  StoreRegister(Index);

  Loop := TLoop.Create(Node.Position);
  EnterLoop(Loop);
  Saved := FHoleChecks;
  SetStatementPosition(Node.Each.Position, False);
  JumpIfForInDone(Loop.BreakLabels.New, Index, Triple[2]);
  Emit(TBytecode.kForInNext, [Receiver, Index, Triple.First, Slot]);
  Jump(Loop.ContinueLabels.New, TBytecode.kJumpIfUndefined);

  EnterResult(Effect, TResultKind.kEffect);
  SetStatementPosition(Node.Each.Position);
  Target := PrepareAssignment(Node.Each, True);
  SetExpressionPosition(Node.Each.Position);
  BuildAssignment(Target, TToken.kAssign, TLookupHoistingMode.kNormal);
  LeaveResult;

  ForIn := TForInScope.Create;
  ForIn.Outer := FForIn;
  ForIn.EnumIndex := Index;
  ForIn.CacheType := Triple[0];
  if Node.Each.IsVariableProxy and TVariableProxy(Node.Each).Variable.IsStackLocal then
  begin
    ForIn.Each := TVariableProxy(Node.Each).Variable;
    Optimizer.SetVariableInRegister(ForIn.Each, ForIn.Each.Index);
  end;
  FForIn := ForIn;
  VisitIterationBody(Node, Loop);
  Emit(TBytecode.kForInStep, [Index]);
  FForIn := ForIn.Outer;
  FHoleChecks := Saved;
  LeaveLoop;
  Bind(Loop.BreakLabels);
  Bind(NothingLabel);
end;

procedure TBytecodeGenerator.VisitForOfStatement(Node: TForOfStatement);
var
  Iterator: TIterator;
  NextResult, Done: TRegister;

  procedure Body;
  var
    Loop: TLoop;
    Mark: TRegister;
    Target: TAssignmentTarget;
  begin
    Loop := TLoop.Create(Node.Position);
    EnterLoop(Loop);
    { if next() throws, it is not to be closed }
    LoadTrue;
    StoreRegister(Done);
    Mark := Allocator.Next;
    SetStatementPosition(Node.Each.Position, False);
    BuildIteratorNext(Iterator, NextResult);
    EmitNamed(TBytecode.kGetNamedProperty, NextResult, FStrings[TAstString.kDoneString],
      NewSlot(TFeedbackSlotKind.kLoadProperty));
    JumpIfTrue(TToBooleanMode.kConvertToBoolean, Loop.BreakLabels.New);
    EmitNamed(TBytecode.kGetNamedProperty, NextResult, FStrings[TAstString.kValueString],
      NewSlot(TFeedbackSlotKind.kLoadProperty));
    StoreRegister(NextResult);
    LoadFalse;
    StoreRegister(Done);
    SetStatementPosition(Node.Each.Position);
    Target := PrepareAssignment(Node.Each);
    LoadRegister(NextResult);
    BuildAssignment(Target, TToken.kAssign, TLookupHoistingMode.kNormal);
    Allocator.ReleaseRegisters(Mark);
    VisitIterationBody(Node, Loop);
    LeaveLoop;
    Bind(Loop.BreakLabels);
  end;

  procedure AtEnd(Token, Value, Message: TRegister);
  begin
    BuildFinalizeIteration(Iterator, Done, Token);
  end;

var
  Effect: TResultScope;
  Outer: TScope;
begin
  EnterResult(Effect, TResultKind.kEffect);
  SetStatementPosition(Node.Subject.Position);
  Outer := FCurrentScope;
  if Node.SubjectScope <> nil then
    FCurrentScope := Node.SubjectScope;
  VisitForAccumulatorValue(Node.Subject);
  FCurrentScope := Outer;
  if Node.IsAsync then
    Iterator := GetIterator(TIteratorType.kAsync)
  else
    Iterator := GetIterator(TIteratorType.kNormal);
  NextResult := NewRegister;
  Done := NewRegister;
  LoadFalse;
  StoreRegister(Done);
  BuildTryFinally(Body, AtEnd, FCatchPrediction);
  LeaveResult;
end;

procedure TBytecodeGenerator.VisitTryCatchStatement(Node: TTryCatchStatement);
var
  Outer: TCatchPrediction;

  procedure TryIt;
  begin
    Visit(Node.TryBlock);
    FCatchPrediction := Outer;
  end;

  procedure CatchIt(Context: TRegister);
  begin
    if Node.Scope <> nil then
    begin
      BuildNewLocalCatchContext(Node.Scope);
      StoreRegister(Context);
    end;
    if Node.ShouldClearException(Outer) then
    begin
      LoadTheHole;
      Emit(TBytecode.kSetPendingMessage);
    end;
    LoadRegister(Context);
    if Node.Scope <> nil then
      VisitInScope(Node.CatchBlock, Node.Scope)
    else
      VisitBlock(Node.CatchBlock);
  end;

begin
  Outer := FCatchPrediction;
  FCatchPrediction := Node.GetCatchPrediction(Outer);
  BuildTryCatch(TryIt, CatchIt, FCatchPrediction);
end;

procedure TBytecodeGenerator.VisitTryFinallyStatement(Node: TTryFinallyStatement);

  procedure TryIt;
  begin
    Visit(Node.TryBlock);
  end;

  procedure AtEnd(Token, Value, Message: TRegister);
  begin
    Visit(Node.FinallyBlock);
  end;

begin
  BuildTryFinally(TryIt, AtEnd, FCatchPrediction);
end;

procedure TBytecodeGenerator.VisitInitializeClassMembersStatement(Node: TInitializeClassMembersStatement);
var
  I: LongInt;
begin
  for I := 0 to Node.Fields.Count - 1 do
    BuildClassProperty(Node.Fields[I]);
end;

procedure TBytecodeGenerator.VisitInitializeClassStaticElementsStatement(
  Node: TInitializeClassStaticElementsStatement);
var
  I: LongInt;
begin
  for I := 0 to Node.Elements.Count - 1 do
    if Node.Elements[I].StaticBlock <> nil then
      VisitBlock(Node.Elements[I].StaticBlock)
    else
      BuildClassProperty(Node.Elements[I].ClassProperty);
end;
