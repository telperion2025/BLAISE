{ statements and declarations. A part of v8.bytecode_generator }

{ var and let: only those that need something before their value comes }
procedure TBytecodeGenerator.VisitVariableDeclaration(Node: TVariableDeclaration);
var
  Variable: TVariable;
  Name: TRegister;
begin
  Variable := Node.Variable;
  if not Variable.IsUsed then
    Exit;
  { a var within eval belongs to the function around it }
  if Variable.Location = TVariableLocation.LOOKUP then
  begin
    Name := NewRegister;
    LoadString(Variable.Name);
    StoreRegister(Name);
    CallRuntime(TRuntime.kDeclareEvalVar, Name);
    Exit;
  end;
  { let and const have the hole until their line is reached }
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

{ functions are there from the start of their block }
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
    { within eval }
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

{ a block, with a scope and a context of its own if it needs them }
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
  { only if functions within use its variables }
  if HasContext then
  begin
    BuildNewLocalBlockContext(Node.Scope);
    EnterContext(Node.Scope);
  end;
  { its objects have to be disposed of at the end }
  if Node.Scope.HasUsingDeclaration or Node.Scope.HasAwaitUsingDeclaration then
    BuildDisposeScope(Body, Node.Scope.HasAwaitUsingDeclaration)
  else
    VisitBlockStatements(Node);
  if HasContext then
    LeaveContext;
  FCurrentScope := Outer;
end;

{ the declarations first, then the statements. A break may lead out }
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
  { behind it only what each way has checked is sure }
  FHoleChecks := FHoleChecks and Control.HoleChecks;
  LeaveControl;
  Bind(Control.BreakLabels);
end;

{ A.prototype.name = function ... : V8 stores many of these at once }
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
  { only values that change nothing while they are computed }
  if (Assignment.Op <> TToken.kAssign) or
    not (Assignment.Value.IsLiteral or Assignment.Value.IsFunctionLiteral) or not Assignment.Target.IsProperty then
    Exit;
  Target := TProperty(Assignment.Target);
  if not Target.Key.IsPropertyName or not Target.Obj.IsProperty then
    Exit;
  Name := TLiteral(Target.Key).AsRawString;
  { these two do more than to store }
  if (Name = FStrings[TAstString.kProtoString]) or (Name = FStrings[TAstString.kConstructorString]) then
    Exit;
  Prototype := TProperty(Target.Obj);
  if not Prototype.Key.IsStringLiteral or
    (TLiteral(Prototype.Key).AsRawString <> FStrings[TAstString.kPrototypeString]) or
    not Prototype.Obj.IsVariableProxy then
    Exit;
  Variable := TVariableProxy(Prototype.Obj).Variable;
  { the variable must stay the same }
  if not Variable.IsStackAllocated and not (Variable.IsContextSlot and
    (Variable.MaybeAssigned = TMaybeAssignedFlag.kNotAssigned)) then
    Exit;
  if Assignments = nil then
  begin
    Assignments := TPrototypeAssignments.Create;
    Assignments.FVariable := Variable;
    Assignments.FHoleCheckMode := TVariableProxy(Prototype.Obj).HoleCheckMode;
  end
  { all of the same variable, and no name twice }
  else if (Assignments.FVariable <> Variable) or (Assignments.FNames.Find(PtrUInt(Name)) >= 0) then
    Exit;
  Assignments.FNames.Add(PtrUInt(Name), 0);
  Item.Name := Name;
  Item.Value := Assignment.Value;
  Assignments.Items.Add(Item);
  Result := True;
end;

{ the values are in one constant, from which the runtime takes them }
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

{ one after the other, as long as they can be reached }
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
    { how many in a row are of the kind for one bytecode? }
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
    { no register outlives its statement }
    Allocator.ReleaseRegisters(Mark);
    { behind return and the like nothing is reached }
    if RemainderOfBlockIsDead then
      Exit;
    Inc(Start);
  end;
end;

{ if. A constant condition leaves only one way }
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
    { each way only knows of its own checks }
    FHoleChecks := Saved;
    if Node.HasElseStatement then
    begin
      Jump(EndLabels.New);
      Bind(ElseLabels);
      Visit(Node.ElseStatement);
    end;
    { behind both only what both have checked is sure }
    FHoleChecks := FHoleChecks and Merged;
    if not ElseLabels.IsBound then
      Bind(ElseLabels);
    Bind(EndLabels);
  end;
end;

{ return }
procedure TBytecodeGenerator.VisitReturnStatement(Node: TReturnStatement);
var
  Position: LongInt;
begin
  SetStatementPosition(Node.Position);
  VisitForAccumulatorValue(Node.Expression);
  Position := Node.EndPosition;
  if Position = TReturnStatement.kFunctionLiteralReturnPosition then
    Position := FFunction.ReturnPosition;
  { the promise of the function gets the value }
  if Node.ReturnType <> TReturnType.kNormal then
    Perform(TCommand.kAsyncReturn, nil, Position)
  else
    Perform(TCommand.kReturn, nil, Position);
end;

{ with: a context that has the object, in which names are looked for first }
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

{ switch: a table for small numbers, and comparisons for all others }
procedure TBytecodeGenerator.VisitSwitchStatement(Node: TSwitchStatement);
var
  { which case comes first for a number }
  Covered: TPlaceMap;
  CoveredCount, Lowest, Highest: LongInt;

  { the first case with this number, if the table has it }
  function FindCovered(ALabel: TExpression; out Value: LongInt): LongInt;
  begin
    Result := -1;
    if IsSmiCase(ALabel, Value) then
      Result := Covered.Find(LongWord(Value));
  end;

  { enough numbers that are not too far apart }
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
      { behind one that is computed no order can be kept }
      if not Node.Cases[I].CaseLabel.IsLiteral then
        Break;
      { only the first of two equal ones counts }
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
    { not too small for a small number }
    LoadRegister(Tag);
    LoadSmi(kSmiMinValue);
    StoreRegister(Scratch);
    CompareOperation(TToken.kGreaterThanEq, Tag);
    JumpIfFalse(TToBooleanMode.kAlreadyBoolean, Fallthrough.New);
    { not too large either }
    LoadRegister(Tag);
    LoadSmi(kSmiMaxValue);
    StoreRegister(Scratch);
    CompareOperation(TToken.kLessThanEq, Tag);
    JumpIfFalse(TToBooleanMode.kAlreadyBoolean, Fallthrough.New);
    { and without a fraction }
    LoadRegister(Tag);
    BinaryOperationSmi(TToken.kBitOr, 0, NewSlot(TFeedbackSlotKind.kBinaryOp));
    StoreRegister(Scratch);
    CompareOperation(TToken.kEqStrict, Tag);
    JumpIfFalse(TToBooleanMode.kAlreadyBoolean, Fallthrough.New);
    { now the number leads to its case }
    LoadRegister(Scratch);
    SwitchOnSmi(Table);
    Bind(Fallthrough);
    { the numbers in between lead to the comparisons }
    for I := Lowest to Highest do
      if Covered.Find(LongWord(I)) < 0 then
        Bind(Table, I);
    { not all cases are in the table }
    if CompareCount <> 0 then
    begin
      IsBranch := True;
      LoadRegister(Tag);
    end;
    Allocator.ReleaseRegisters(Mark);
  end;

  { the cases that the table does not have, in their order }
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
  { no case fits }
  if DefaultCase >= 0 then
    Jump(DefaultLabels.New)
  else
    Jump(Control.BreakLabels.New);

  { the statements. Without break one case runs into the next }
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
      { from the table }
      if Place = I then
        Bind(Table, Value)
      { from its comparison }
      else if Place < 0 then
      begin
        Bind(CaseLabels[Number]);
        Inc(Number);
      end;
    end;
    VisitStatements(Node.Cases[I].Statements);
    { each case can be entered from the switch, so none knows what others have
      checked }
    Control.HoleChecks := Control.HoleChecks and FHoleChecks;
    FHoleChecks := Before;
  end;
  if DefaultCase >= 0 then
    FHoleChecks := Control.HoleChecks;
  LeaveControl;
  Bind(Control.BreakLabels);
end;

{ the body of any loop, with break and continue }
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

{ do while }
procedure TBytecodeGenerator.VisitDoWhileStatement(Node: TDoWhileStatement);
var
  Loop: TLoop;
  Again: TBytecodeLabels;
  Saved: QWord;
begin
  Loop := TLoop.Create(Node.Position);
  Saved := FHoleChecks;
  { it runs once }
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
    { the test is at the end, before the jump back }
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

{ while }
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
  { the test is at the start }
  if not Node.Condition.ToBooleanIsTrue then
  begin
    SetStatementPosition(Node.Condition.Position);
    Body := TBytecodeLabels.Create;
    VisitForTest(Node.Condition, Body, Loop.BreakLabels, TTestFallthrough.kThen);
    Bind(Body);
  end;
  { the body may never run, so forget what it has checked }
  Saved := FHoleChecks;
  VisitIterationBody(Node, Loop);
  FHoleChecks := Saved;
  LeaveLoop;
  Bind(Loop.BreakLabels);
end;

{ for (;;) }
procedure TBytecodeGenerator.VisitForStatement(Node: TForStatement);
var
  Loop: TLoop;
  Body: TBytecodeLabels;
  Saved: QWord;
begin
  { only once }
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
  { continue leads here }
  if Node.Next <> nil then
  begin
    SetStatementPosition(Node.Next.Position);
    Visit(Node.Next);
  end;
  FHoleChecks := Saved;
  LeaveLoop;
  Bind(Loop.BreakLabels);
end;

{ for in: goes through the names of the properties }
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
  { there are none }
  if Node.Subject.IsNullOrUndefinedLiteral then
    Exit;
  NothingLabel := TBytecodeLabel.Create;
  Slot := NewSlot(TFeedbackSlotKind.kForIn);
  SetStatementPosition(Node.Subject.Position);
  Outer := FCurrentScope;
  { the variables of the loop can be seen here, but have no value yet }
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

  { one name after the other }
  Loop := TLoop.Create(Node.Position);
  EnterLoop(Loop);
  Saved := FHoleChecks;
  SetStatementPosition(Node.Each.Position, False);
  JumpIfForInDone(Loop.BreakLabels.New, Index, Triple[2]);
  Emit(TBytecode.kForInNext, [Receiver, Index, Triple.First, Slot]);
  { it was deleted meanwhile, so go on with the next }
  Jump(Loop.ContinueLabels.New, TBytecode.kJumpIfUndefined);

  { the name becomes the value of the variable }
  EnterResult(Effect, TResultKind.kEffect);
  SetStatementPosition(Node.Each.Position);
  Target := PrepareAssignment(Node.Each, True);
  SetExpressionPosition(Node.Each.Position);
  BuildAssignment(Target, TToken.kAssign, TLookupHoistingMode.kNormal);
  LeaveResult;

  { for o[k] in the body }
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

{ for of: goes through what an iterator gives. It is closed if the loop is left
  early }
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
    { done }
    JumpIfTrue(TToBooleanMode.kConvertToBoolean, Loop.BreakLabels.New);
    EmitNamed(TBytecode.kGetNamedProperty, NextResult, FStrings[TAstString.kValueString],
      NewSlot(TFeedbackSlotKind.kLoadProperty));
    StoreRegister(NextResult);
    { from here on the iterator has to be closed if anything throws }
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

  { closes the iterator }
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
    { the variables of the loop can be seen here, but have no value yet }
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

{ try with catch }
procedure TBytecodeGenerator.VisitTryCatchStatement(Node: TTryCatchStatement);
var
  Outer: TCatchPrediction;

  { what is thrown here is caught }
  procedure TryIt;
  begin
    Visit(Node.TryBlock);
    FCatchPrediction := Outer;
  end;

  { the exception is in the accumulator }
  procedure CatchIt(Context: TRegister);
  begin
    if Node.Scope <> nil then
    begin
      BuildNewLocalCatchContext(Node.Scope);
      StoreRegister(Context);
    end;
    { the exception was dealt with, so it need not be shown }
    if Node.ShouldClearException(Outer) then
    begin
      LoadTheHole;
      Emit(TBytecode.kSetPendingMessage);
    end;
    LoadRegister(Context);
    { catch (e) }
    if Node.Scope <> nil then
      VisitInScope(Node.CatchBlock, Node.Scope)
    { catch without a name }
    else
      VisitBlock(Node.CatchBlock);
  end;

begin
  Outer := FCatchPrediction;
  FCatchPrediction := Node.GetCatchPrediction(Outer);
  BuildTryCatch(TryIt, CatchIt, FCatchPrediction);
end;

{ try with finally }
procedure TBytecodeGenerator.VisitTryFinallyStatement(Node: TTryFinallyStatement);

  procedure TryIt;
  begin
    Visit(Node.TryBlock);
  end;

  { however the block was left }
  procedure AtEnd(Token, Value, Message: TRegister);
  begin
    Visit(Node.FinallyBlock);
  end;

begin
  BuildTryFinally(TryIt, AtEnd, FCatchPrediction);
end;

{ the fields of a new object }
procedure TBytecodeGenerator.VisitInitializeClassMembersStatement(Node: TInitializeClassMembersStatement);
var
  I: LongInt;
begin
  for I := 0 to Node.Fields.Count - 1 do
    BuildClassProperty(Node.Fields[I]);
end;

{ static fields and blocks, in the order they are written }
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
