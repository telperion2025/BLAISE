{ variables, and what is assigned to. A part of v8.bytecode_generator }

{ notes that the variable has a value from here on, so that it need not be
  checked again }
procedure TBytecodeGenerator.RememberHoleCheck(Variable: TVariable);
const
  kMaximumIndex = 64;
begin
  if Variable.HoleCheckBitmapIndex = 0 then
  begin
    { there are 64 bits, and only so many variables can have one; others are
      checked each time }
    if FHoleCheckVariables.Count + 1 = kMaximumIndex then
      Exit;
    FHoleCheckVariables.Add(Variable);
    Variable.HoleCheckBitmapIndex := FHoleCheckVariables.Count;
  end;
  FHoleChecks := FHoleChecks or (QWord(1) shl Variable.HoleCheckBitmapIndex);
end;

{ is it still possible that a let, const or class is read before its line was
  reached? }
function TBytecodeGenerator.NeedsHoleCheck(Variable: TVariable; Mode: THoleCheckMode): Boolean;
begin
  Result := (Mode = THoleCheckMode.kRequired) and
    ((Variable.HoleCheckBitmapIndex = 0) or
    (FHoleChecks and (QWord(1) shl Variable.HoleCheckBitmapIndex) = 0));
end;

{ throws if the accumulator has the hole, the mark of a variable without a
  value }
procedure TBytecodeGenerator.BuildThrowIfHole(Variable: TVariable);
begin
  if Variable.IsThis then
    Emit(TBytecode.kThrowSuperNotCalledIfHole)
  else
    Emit(TBytecode.kThrowReferenceErrorIfHole, [EntryOf(Variable.Name)]);
  RememberHoleCheck(Variable);
end;

{ brings the value of a variable into the accumulator, wherever it lives }
procedure TBytecodeGenerator.BuildVariableLoad(Variable: TVariable; Mode: THoleCheckMode; IsInsideTypeof: Boolean);

  { the place is only known when the script runs, because of a with or an eval
    in between }
  procedure LoadLookupSlot;
  const
    kContextCodes: array[Boolean] of TBytecode = (TBytecode.kLdaLookupContextSlotNoCell,
      TBytecode.kLdaLookupContextSlotNoCellInsideTypeof);
    kGlobalCodes: array[Boolean] of TBytecode = (TBytecode.kLdaLookupGlobalSlot,
      TBytecode.kLdaLookupGlobalSlotInsideTypeof);
    kCodes: array[Boolean] of TBytecode = (TBytecode.kLdaLookupSlot, TBytecode.kLdaLookupSlotInsideTypeof);
    kFeedbackKinds: array[Boolean] of TFeedbackSlotKind = (TFeedbackSlotKind.kLoadGlobalNotInsideTypeof,
      TFeedbackSlotKind.kLoadGlobalInsideTypeof);
  var
    Local: TVariable;
    Slot: LongInt;
  begin
    case Variable.Mode of
      TVariableMode.kDynamicLocal:
        begin
          { unless an eval has added one, it is this variable of an outer
            function }
          Local := Variable.LocalIfNotShadowed;
          Emit(kContextCodes[IsInsideTypeof], [EntryOf(Variable.Name), Local.Index,
            FContext.Scope.ContextChainLength(Local.Scope)]);
          if NeedsHoleCheck(Local, Mode) then
            BuildThrowIfHole(Local);
        end;
      TVariableMode.kDynamicGlobal:
        { unless an eval has added one, it is a global variable }
        begin
          Slot := NewSlot(kFeedbackKinds[IsInsideTypeof]);
          Emit(kGlobalCodes[IsInsideTypeof], [EntryOf(Variable.Name), Slot,
            FCurrentScope.ContextChainLengthUntilOutermostSloppyEval]);
        end;
    else
      Emit(kCodes[IsInsideTypeof], [EntryOf(Variable.Name)]);
    end;
  end;

var
  Context: TRegister;
  Depth: LongInt;
  IsImmutable: Boolean;
begin
  case Variable.Location of
    TVariableLocation.LOCAL, TVariableLocation.PARAMETER:
      begin
        if Variable.Location = TVariableLocation.LOCAL then
          LoadRegister(Variable.Index)
        else
          { parameter 0 is the receiver }
          LoadRegister(RegisterOfParameter(Variable.Index + 1));
        if NeedsHoleCheck(Variable, Mode) then
          BuildThrowIfHole(Variable);
      end;
    TVariableLocation.UNALLOCATED:
      { nobody can change the global undefined }
      if Variable.Name = FStrings[TAstString.kUndefinedString] then
        LoadUndefined
      else
        LoadGlobal(Variable.Name, LoadGlobalSlot(Variable, IsInsideTypeof), IsInsideTypeof);
    TVariableLocation.CONTEXT:
      begin
        FindContext(Variable.Scope, Context, Depth);
        { a value that never changes may still be in a register from the last
          time }
        IsImmutable := Variable.MaybeAssigned = TMaybeAssignedFlag.kNotAssigned;
        if IsImmutable and Optimizer.IsVariableInRegister(Variable, kAccumulatorRegister) then
          Exit;
        LoadContextSlot(Context, Variable, Depth);
        if NeedsHoleCheck(Variable, Mode) then
          BuildThrowIfHole(Variable);
        if IsImmutable then
          Optimizer.SetVariableInRegister(Variable, kAccumulatorRegister);
      end;
    TVariableLocation.LOOKUP: LoadLookupSlot;
    TVariableLocation.MODULE:
      begin
        { of an import or export }
        Emit(TBytecode.kLdaModuleVariable, [Variable.Index, FContext.Scope.ContextChainLength(Variable.Scope)]);
        if NeedsHoleCheck(Variable, Mode) then
          BuildThrowIfHole(Variable);
      end;
    TVariableLocation.REPL_GLOBAL:
      LoadGlobal(Variable.Name, LoadGlobalSlot(Variable, IsInsideTypeof), IsInsideTypeof);
  end;
end;

{ like BuildVariableLoad, for code whose own result is not a value }
procedure TBytecodeGenerator.BuildVariableLoadForValue(Variable: TVariable; Mode: THoleCheckMode;
  IsInsideTypeof: Boolean);
var
  Scope: TResultScope;
begin
  EnterResult(Scope, TResultKind.kValue);
  BuildVariableLoad(Variable, Mode, IsInsideTypeof);
  LeaveResult;
end;

{ this of the function that is around, as arrow functions have none of their
  own }
procedure TBytecodeGenerator.BuildThisLoad;
var
  Scope: TDeclarationScope;
begin
  Scope := FClosureScope.GetReceiverScope;
  { there is none before super() }
  if IsDerivedConstructor(Scope.FunctionKind) then
    BuildVariableLoad(Scope.Receiver, THoleCheckMode.kRequired)
  else
    BuildVariableLoad(Scope.Receiver, THoleCheckMode.kElided);
end;

{ gives a variable the value in the accumulator. Op tells the first value from a
  later one }
procedure TBytecodeGenerator.BuildVariableAssignment(Variable: TVariable; Op: TToken; Mode: THoleCheckMode;
  HoistingMode: TLookupHoistingMode);
var
  IsImmutable: Boolean;

  function NeedsCheck: Boolean;
  begin
    { super() may only be called once }
    Result := NeedsHoleCheck(Variable, Mode) or
      (Variable.IsThis and (Variable.Mode = TVariableMode.kConst) and (Op = TToken.kInit));
  end;

  { the old value is in the accumulator }
  procedure CheckOldValue(NewValue: TRegister);
  begin
    if Variable.IsThis then
      Emit(TBytecode.kThrowSuperAlreadyCalledIfNotHole)
    else
      BuildThrowIfHole(Variable);
    LoadRegister(NewValue);
  end;

  { what comes with the first value }
  procedure Initialize;
  var
    Arguments: TRegisterList;
  begin
    if THoleInitialization.kHasHoleCheckUseInSameClosureScope in Variable.HoleInitialization then
      RememberHoleCheck(Variable);
    { using: its object is to be disposed of at the end of the block }
    if not (Variable.Mode in [TVariableMode.kUsing, TVariableMode.kAwaitUsing]) then
      Exit;
    Arguments := NewRegisterList(2);
    MoveRegister(FDisposables, Arguments[0]);
    StoreRegister(Arguments[1]);
    if Variable.Mode = TVariableMode.kUsing then
      CallRuntime(TRuntime.kAddDisposableValue, Arguments)
    else
      CallRuntime(TRuntime.kAddAsyncDisposableValue, Arguments);
  end;

  { the variable is one that cannot be changed }
  procedure ThrowImmutable;
  begin
    case Variable.Mode of
      TVariableMode.kUsing: CallRuntime(TRuntime.kThrowUsingAssignError);
      TVariableMode.kAwaitUsing: CallRuntime(TRuntime.kThrowAwaitUsingAssignError);
    else
      CallRuntime(TRuntime.kThrowConstAssignError);
    end;
  end;

var
  Mark, Target, Value: TRegister;
  Depth, Flags: LongInt;
  Arguments: TRegisterList;
begin
  Mark := Allocator.Next;
  IsImmutable := (Variable.Mode in [TVariableMode.kConst, TVariableMode.kUsing, TVariableMode.kAwaitUsing]) and
    (Op <> TToken.kInit);
  case Variable.Location of
    TVariableLocation.PARAMETER, TVariableLocation.LOCAL:
      begin
        if Variable.Location = TVariableLocation.PARAMETER then
          Target := RegisterOfParameter(Variable.Index + 1)
        else
          Target := Variable.Index;
        { the new value has to wait while the old one is looked at }
        if NeedsCheck then
        begin
          Value := NewRegister;
          StoreRegister(Value);
          LoadRegister(Target);
          CheckOldValue(Value);
        end;
        if IsImmutable then
        begin
          { the name of a function expression is silently left as it is in old
            code }
          if Variable.ThrowOnConstAssignment(LanguageMode) then
            ThrowImmutable;
        end
        else
        begin
          if Op = TToken.kInit then
            Initialize;
          StoreRegister(Target);
        end;
      end;
    TVariableLocation.UNALLOCATED: BuildStoreGlobal(Variable);
    TVariableLocation.CONTEXT:
      begin
        FindContext(Variable.Scope, Target, Depth);
        if NeedsCheck then
        begin
          Value := NewRegister;
          StoreRegister(Value);
          LoadContextSlot(Target, Variable, Depth);
          CheckOldValue(Value);
        end;
        if IsImmutable then
        begin
          if Variable.ThrowOnConstAssignment(LanguageMode) then
            ThrowImmutable;
        end
        else
        begin
          if Op = TToken.kInit then
            Initialize;
          StoreContextSlot(Target, Variable, Depth);
        { the value stays in the accumulator, as an assignment has a value too }
        end;
      end;
    TVariableLocation.LOOKUP:
      begin
        Flags := Ord(LanguageMode);
        { a function in a block of old code becomes a var as well }
        if HoistingMode = TLookupHoistingMode.kLegacySloppy then
          Flags := Flags or kLookupHoisting;
        Emit(TBytecode.kStaLookupSlot, [EntryOf(Variable.Name), Flags]);
      end;
    TVariableLocation.MODULE:
      { imports cannot be changed from here }
      if IsImmutable then
        ThrowImmutable
      else
      begin
        Depth := FContext.Scope.ContextChainLength(Variable.Scope);
        if NeedsCheck then
        begin
          Value := NewRegister;
          StoreRegister(Value);
          Emit(TBytecode.kLdaModuleVariable, [Variable.Index, Depth]);
          CheckOldValue(Value);
        end;
        Emit(TBytecode.kStaModuleVariable, [Variable.Index, Depth]);
      end;
    TVariableLocation.REPL_GLOBAL:
      if Op = TToken.kInit then
      begin
        { in the console, let and const can be written again }
        Arguments := NewRegisterList(2);
        StoreRegister(Arguments[1]);
        LoadString(Variable.Name);
        StoreRegister(Arguments[0]);
        CallRuntime(TRuntime.kStoreGlobalNoHoleCheckForReplLetOrConst, Arguments);
      end
      else if Variable.Mode = TVariableMode.kConst then
        CallRuntime(TRuntime.kThrowConstAssignError)
      else
        BuildStoreGlobal(Variable);
  end;
  Allocator.ReleaseRegisters(Mark);
end;

{ keeps the accumulator, unless nobody wants the result }
function TBytecodeGenerator.SaveResult: TRegister;
begin
  Result := kInvalidRegister;
  if FResult.Kind = TResultKind.kEffect then
    Exit;
  Result := NewRegister;
  StoreRegister(Result);
end;

procedure TBytecodeGenerator.RestoreResult(Reg: TRegister);
begin
  if Reg <> kInvalidRegister then
    LoadRegister(Reg);
end;

{ to the global object }
procedure TBytecodeGenerator.BuildStoreGlobal(Variable: TVariable);
var
  Value: TRegister;
  Slot: LongInt;
begin
  Value := SaveResult;
  if LanguageMode = TLanguageMode.kStrict then
    Slot := CachedSlot(TSlotCacheKind.kStoreGlobalStrict, 0, Variable, TFeedbackSlotKind.kStoreGlobalStrict)
  else
    Slot := CachedSlot(TSlotCacheKind.kStoreGlobalSloppy, 0, Variable, TFeedbackSlotKind.kStoreGlobalSloppy);
  Emit(TBytecode.kStaGlobal, [EntryOf(Variable.Name), Slot]);
  RestoreResult(Value);
end;

{ to obj.name }
procedure TBytecodeGenerator.BuildSetNamedProperty(ObjectExpression: TExpression; Obj: TRegister;
  Name: TAstRawString);
var
  Value: TRegister;
begin
  Value := SaveResult;
  EmitNamed(TBytecode.kSetNamedProperty, Obj, Name, StoreNamedSlot(ObjectExpression, Name));
  RestoreResult(Value);
end;

{ obj[key], with the key in the accumulator }
procedure TBytecodeGenerator.BuildLoadKeyedProperty(Obj: TRegister; Slot: LongInt);
var
  Key: TVariable;
  ForIn: TForInScope;
{ for (k in o) o[k]: the loop knows already where the property is }
begin
  if FForIn <> nil then
  begin
    { the name that for in is at has its place in the cache }
    Key := Optimizer.PotentialVariableInRegister(kAccumulatorRegister);
    ForIn := FForIn;
    if Key = nil then
      ForIn := nil;
    while (ForIn <> nil) and (ForIn.Each <> Key) do
      ForIn := ForIn.Outer;
    if ForIn <> nil then
    begin
      Emit(TBytecode.kGetEnumeratedKeyedProperty, [Obj, ForIn.EnumIndex, ForIn.CacheType, Slot]);
      Exit;
    end;
  end;
  Emit(TBytecode.kGetKeyedProperty, [Obj, Slot]);
end;

{ what the runtime wants for super.name and super[key]: this, the home object
  and the key }
function TBytecodeGenerator.LoadSuperArguments(Prop: TProperty; Count: LongInt): TRegisterList;
begin
  Result := NewRegisterList(Count);
  BuildThisLoad;
  StoreRegister(Result[0]);
  BuildVariableLoad(TSuperPropertyReference(Prop.Obj).HomeObject.Variable, THoleCheckMode.kElided);
  StoreRegister(Result[1]);
  if TProperty.GetAssignType(Prop) = TAssignType.NAMED_SUPER_PROPERTY then
  begin
    LoadString(TLiteral(Prop.Key).AsRawString);
    StoreRegister(Result[2]);
  end
  else
    VisitForRegisterValue(Prop.Key, Result[2]);
end;

{ computes the left side, which comes before the right side. The accumulator can
  be kept }
function TBytecodeGenerator.PrepareAssignment(Node: TExpression; PreservesAccumulator: Boolean): TAssignmentTarget;
var
  Prop: TProperty;
  Saved: TRegister;
begin
  Prop := nil;
  { for a simple variable or a pattern there is nothing to do yet }
  if Node.IsProperty then
    Prop := TProperty(Node);
  FillChar(Result, SizeOf(Result), 0);
  Result.AssignType := TProperty.GetAssignType(Prop);
  Result.Expression := Node;
  if Prop = nil then
    Exit;
  Saved := kInvalidRegister;
  if PreservesAccumulator then
  begin
    Saved := NewRegister;
    StoreRegister(Saved);
  end;
  case Result.AssignType of
    TAssignType.NAMED_PROPERTY:
      { of a.b only a has to be computed }
      begin
        Result.Obj := VisitForRegisterValue(Prop.Obj);
        Result.ObjectExpression := Prop.Obj;
        Result.Name := TLiteral(Prop.Key).AsRawString;
      end;
    TAssignType.NAMED_SUPER_PROPERTY, TAssignType.KEYED_SUPER_PROPERTY:
      { the last one is for the value }
      Result.SuperArguments := LoadSuperArguments(Prop, 4);
  else
    { a[b] or a.#b }
    Result.Obj := VisitForRegisterValue(Prop.Obj);
    Result.Key := VisitForRegisterValue(Prop.Key);
  end;
  RestoreResult(Saved);
end;

{ at the end of a loop or a pattern: calls return() of an iterator that was not
  finished }
procedure TBytecodeGenerator.BuildFinalizeIteration(const Iterator: TIterator; Done, Token: TRegister);
var
  IsDone: TBytecodeLabels;

  { return() need not be there }
  procedure TryToClose;
  var
    Method, Value, Mark: TRegister;
  begin
    Method := NewRegister;
    EmitNamed(TBytecode.kGetNamedProperty, Iterator.Obj, FStrings[TAstString.kReturnString],
      NewSlot(TFeedbackSlotKind.kLoadProperty));
    Jump(IsDone.New, TBytecode.kJumpIfUndefinedOrNull);
    StoreRegister(Method);
    CallProperty(Method, One(Iterator.Obj), NewSlot(TFeedbackSlotKind.kCall));
    if Iterator.IteratorType = TIteratorType.kAsync then
      BuildAwait;
    Jump(IsDone.New, TBytecode.kJumpIfJSReceiver);
    Mark := Allocator.Next;
    Value := NewRegister;
    StoreRegister(Value);
    { what return() gives has to be an object }
    CallRuntime(TRuntime.kThrowIteratorResultNotAnObject, Value);
    Allocator.ReleaseRegisters(Mark);
  end;

  { an exception from there gives way to one that was there before }
  procedure Rethrow(Context: TRegister);
  var
    Suppress: TBytecodeLabel;
  begin
    StoreRegister(Context);
    { throw outranks: if the body has thrown, its exception goes on }
    Suppress := TBytecodeLabel.Create;
    LoadSmi(kRethrowToken);
    CompareReference(Token);
    JumpIfTrue(TToBooleanMode.kAlreadyBoolean, Suppress);
    LoadRegister(Context);
    Emit(TBytecode.kReThrow);
    Bind(Suppress);
  end;

var
  Mark: TRegister;
begin
  Mark := Allocator.Next;
  IsDone := TBytecodeLabels.Create;
  LoadRegister(Done);
  { if it is done there is nothing to close }
  JumpIfTrue(TToBooleanMode.kConvertToBoolean, IsDone.New);
  BuildTryCatch(TryToClose, Rethrow, FCatchPrediction);
  Allocator.ReleaseRegisters(Mark);
  Bind(IsDone);
end;

{ of [a = 1] or (a: b = 1), what is behind = }
function TakeDefaultValue(var Target: TExpression): TExpression;
begin
  Result := nil;
  if not Target.IsAssignment then
    Exit;
  Result := TAssignment(Target).Value;
  Target := TAssignment(Target).Target;
end;

{ [a, b = 1, ...c] = value }
procedure TBytecodeGenerator.BuildDestructuringArray(Pattern: TArrayLiteral; Op: TToken;
  HoistingMode: TLookupHoistingMode);
var
  Iterator: TIterator;
  Done, NextResult: TRegister;
  ValueSlot, DoneSlot: LongInt;

  { one element: asks the iterator for the next value }
  procedure AssignElement(Target: TExpression);
  var
    DefaultValue: TExpression;
    Prepared: TAssignmentTarget;
    IsDone: TBytecodeLabels;
    DoAssignment: TBytecodeLabel;
  begin
    DefaultValue := TakeDefaultValue(Target);
    SetExpressionPosition(Target.Position);
    Prepared := PrepareAssignment(Target);
    IsDone := TBytecodeLabels.Create;
    LoadRegister(Done);
    JumpIfTrue(TToBooleanMode.kConvertToBoolean, IsDone.New);
    { if next() throws, the iterator counts as done and is not closed }
    LoadTrue;
    StoreRegister(Done);
    BuildIteratorNext(Iterator, NextResult);
    EmitNamed(TBytecode.kGetNamedProperty, NextResult, FStrings[TAstString.kDoneString], DoneSlot);
    JumpIfTrue(TToBooleanMode.kConvertToBoolean, IsDone.New);
    { [, a]: passed over, but still fetched }
    if Target.IsTheHoleLiteral then
    begin
      LoadFalse;
      StoreRegister(Done);
      Bind(IsDone);
      Exit;
    end;
    EmitNamed(TBytecode.kGetNamedProperty, NextResult, FStrings[TAstString.kValueString], ValueSlot);
    StoreRegister(NextResult);
    LoadFalse;
    StoreRegister(Done);
    LoadRegister(NextResult);
    DoAssignment := TBytecodeLabel.Create;
    { the default is for undefined and for an iterator that has ended }
    if DefaultValue <> nil then
    begin
      Jump(DoAssignment, TBytecode.kJumpIfNotUndefined);
      Bind(IsDone);
      VisitForAccumulatorValueInBranch(DefaultValue);
    end
    else
    begin
      Jump(DoAssignment);
      Bind(IsDone);
      LoadUndefined;
    end;
    Bind(DoAssignment);
    BuildAssignment(Prepared, Op, HoistingMode);
  end;

  { ...rest: all that is left, as an array }
  procedure AssignRest(Spread: TSpread);
  var
    Mark, Arr, Index: TRegister;
    Prepared: TAssignmentTarget;
    IsDone: TBytecodeLabel;
    ElementSlot, IndexSlot: LongInt;
  begin
    Mark := Allocator.Next;
    IsDone := TBytecodeLabel.Create;
    SetExpressionPosition(Spread.Position);
    Prepared := PrepareAssignment(Spread.Expression);
    Arr := NewRegister;
    Emit(TBytecode.kCreateEmptyArrayLiteral, [NewSlot(TFeedbackSlotKind.kLiteral)]);
    StoreRegister(Arr);
    LoadRegister(Done);
    { with nothing left it is an empty one }
    JumpIfTrue(TToBooleanMode.kConvertToBoolean, IsDone);
    Index := NewRegister;
    LoadSmi(0);
    StoreRegister(Index);
    LoadTrue;
    StoreRegister(Done);
    ElementSlot := NewSlot(TFeedbackSlotKind.kStoreInArrayLiteral);
    IndexSlot := NewSlot(TFeedbackSlotKind.kBinaryOp);
    BuildFillArrayWithIterator(Iterator, Arr, Index, NextResult, ValueSlot, IndexSlot, ElementSlot);
    Bind(IsDone);
    LoadRegister(Arr);
    BuildAssignment(Prepared, Op, HoistingMode);
    Allocator.ReleaseRegisters(Mark);
  end;

  { one element after the other }
  procedure AssignAll;
  var
    I: LongInt;
  begin
    NextResult := NewRegister;
    ValueSlot := NewSlot(TFeedbackSlotKind.kLoadProperty);
    DoneSlot := NewSlot(TFeedbackSlotKind.kLoadProperty);
    for I := 0 to Pattern.Values.Count - 1 do
    begin
      if Pattern.Values[I].IsSpread then
      begin
        AssignRest(TSpread(Pattern.Values[I]));
        Break;
      end;
      AssignElement(Pattern.Values[I]);
    end;
  end;

  { closes the iterator, also after an exception }
  procedure AtEnd(Token, Value, Message: TRegister);
  begin
    BuildFinalizeIteration(Iterator, Done, Token);
  end;

var
  Mark, Value: TRegister;
begin
  Mark := Allocator.Next;
  { the value of the assignment is its right side, so it is kept }
  Value := NewRegister;
  StoreRegister(Value);
  Iterator := GetIterator(TIteratorType.kNormal);
  Done := NewRegister;
  LoadFalse;
  StoreRegister(Done);
  BuildTryFinally(AssignAll, AtEnd, TCatchPrediction.UNCAUGHT);
  if FResult.Kind <> TResultKind.kEffect then
    LoadRegister(Value);
  Allocator.ReleaseRegisters(Mark);
end;

{ takes an object apart: by name, with defaults, and with ... for all that is
  left }
procedure TBytecodeGenerator.BuildDestructuringObject(Pattern: TObjectLiteral; Op: TToken;
  HoistingMode: TLookupHoistingMode);
var
  Value: TRegister;
  { the object, and the names that ... leaves out }
  RestArguments: TRegisterList;

  { one property }
  procedure AssignProperty(Prop: TObjectLiteralProperty; Index: LongInt);
  var
    Target, DefaultValue: TExpression;
    Name: TAstRawString;
    Key: TRegister;
    Prepared: TAssignmentTarget;
    IsThere: TBytecodeLabel;
  begin
    Target := Prop.Value;
    DefaultValue := TakeDefaultValue(Target);
    SetExpressionPosition(Target.Position);
    Name := nil;
    Key := kInvalidRegister;
    if Prop.Kind <> TObjectLiteralPropertyKind.SPREAD then
    begin
      if Prop.Key.IsPropertyName then
        Name := TLiteral(Prop.Key).AsRawString;
      { ... has to know later which names were taken }
      if Pattern.HasRestProperty then
        Key := RestArguments[Index + 1]
      else if Name = nil then
        Key := NewRegister;
      if Key <> kInvalidRegister then
        if Prop.IsComputedName then
        begin
          { the name is made a string or symbol once, so that toString() is
            called only once }
          VisitForAccumulatorValue(Prop.Key);
          Emit(TBytecode.kToName);
          StoreRegister(Key);
        end
        else
          VisitForRegisterValue(Prop.Key, Key);
    end;
    Prepared := PrepareAssignment(Target);
    { a copy of all but the names in the list }
    if Prop.Kind = TObjectLiteralPropertyKind.SPREAD then
      CallRuntime(TRuntime.kInlineCopyDataPropertiesWithExcludedPropertiesOnStack, RestArguments)
    else if Name <> nil then
      EmitNamed(TBytecode.kGetNamedProperty, Value, Name, NewSlot(TFeedbackSlotKind.kLoadProperty))
    else
    begin
      LoadRegister(Key);
      Emit(TBytecode.kGetKeyedProperty, [Value, NewSlot(TFeedbackSlotKind.kLoadKeyed)]);
    end;
    if DefaultValue <> nil then
    begin
      { the default is only computed for undefined }
      IsThere := TBytecodeLabel.Create;
      Jump(IsThere, TBytecode.kJumpIfNotUndefined);
      VisitForAccumulatorValueInBranch(DefaultValue);
      Bind(IsThere);
    end;
    BuildAssignment(Prepared, Op, HoistingMode);
  end;

var
  Mark, Inner: TRegister;
  IsNil, IsNotNil: TBytecodeLabel;
  I: LongInt;
begin
  Mark := Allocator.Next;
  if Pattern.HasRestProperty then
  begin
    RestArguments := NewRegisterList(Pattern.Properties.Count);
    Value := RestArguments[0];
  end
  else
    Value := NewRegister;
  StoreRegister(Value);
  if (Pattern.Properties.Count = 0) or (Pattern.Properties[0].IsComputedName and
    (Pattern.Properties[0].Kind <> TObjectLiteralPropertyKind.SPREAD)) then
  begin
    { nothing else would ask the object for something first }
    IsNil := TBytecodeLabel.Create;
    IsNotNil := TBytecodeLabel.Create;
    Jump(IsNil, TBytecode.kJumpIfUndefinedOrNull);
    Jump(IsNotNil);
    Bind(IsNil);
    SetExpressionPosition(Pattern.Position);
    CallRuntime(TRuntime.kThrowPatternAssignmentNonCoercible, Value);
    Bind(IsNotNil);
  end;
  for I := 0 to Pattern.Properties.Count - 1 do
  begin
    Inner := Allocator.Next;
    AssignProperty(Pattern.Properties[I], I);
    Allocator.ReleaseRegisters(Inner);
  end;
  if FResult.Kind <> TResultKind.kEffect then
    LoadRegister(Value);
  Allocator.ReleaseRegisters(Mark);
end;

{ stores the accumulator in what PrepareAssignment has prepared }
procedure TBytecodeGenerator.BuildAssignment(const Target: TAssignmentTarget; Op: TToken;
  HoistingMode: TLookupHoistingMode);
var
  Slot: LongInt;
  Value: TRegister;
begin
  case Target.AssignType of
    TAssignType.NON_PROPERTY:
      { a pattern or a variable }
      case Target.Expression.NodeType of
        TNodeType.kObjectLiteral: BuildDestructuringObject(TObjectLiteral(Target.Expression), Op, HoistingMode);
        TNodeType.kArrayLiteral: BuildDestructuringArray(TArrayLiteral(Target.Expression), Op, HoistingMode);
      else
        BuildVariableAssignment(TVariableProxy(Target.Expression).Variable, Op,
          TVariableProxy(Target.Expression).HoleCheckMode, HoistingMode);
      end;
    TAssignType.NAMED_PROPERTY: BuildSetNamedProperty(Target.ObjectExpression, Target.Obj, Target.Name);
    TAssignType.KEYED_PROPERTY:
      begin
        Slot := NewKeyedStoreSlot;
        Value := SaveResult;
        Emit(TBytecode.kSetKeyedProperty, [Target.Obj, Target.Key, Slot]);
        RestoreResult(Value);
      end;
    TAssignType.NAMED_SUPER_PROPERTY, TAssignType.KEYED_SUPER_PROPERTY:
      begin
        { the value is the last argument of the runtime function }
        StoreRegister(Target.SuperArguments[3]);
        if Target.AssignType = TAssignType.NAMED_SUPER_PROPERTY then
          CallRuntime(TRuntime.kStoreToSuper, Target.SuperArguments)
        else
          CallRuntime(TRuntime.kStoreKeyedToSuper, Target.SuperArguments);
      end;
    TAssignType.PRIVATE_METHOD:
      { private methods cannot be changed }
      begin
        BuildPrivateBrandCheck(TProperty(Target.Expression), Target.Obj);
        BuildInvalidPropertyAccess(TMessageTemplate.kInvalidPrivateMethodWrite, TProperty(Target.Expression));
      end;
    TAssignType.PRIVATE_GETTER_ONLY:
      { no setter }
      begin
        BuildPrivateBrandCheck(TProperty(Target.Expression), Target.Obj);
        BuildInvalidPropertyAccess(TMessageTemplate.kInvalidPrivateSetterAccess, TProperty(Target.Expression));
      end;
    TAssignType.PRIVATE_SETTER_ONLY, TAssignType.PRIVATE_GETTER_AND_SETTER:
      begin
        Value := NewRegister;
        StoreRegister(Value);
        BuildPrivateBrandCheck(TProperty(Target.Expression), Target.Obj);
        BuildPrivateSetterAccess(Target.Obj, Target.Key, Value);
        if FResult.Kind <> TResultKind.kEffect then
          LoadRegister(Value);
      end;
  else
    Assert(False);
  end;
end;

{ a = b }
procedure TBytecodeGenerator.VisitAssignment(Node: TAssignment);
var
  Target: TAssignmentTarget;
begin
  Target := PrepareAssignment(Node.Target);
  VisitForAccumulatorValue(Node.Value);
  SetExpressionPosition(Node.Position);
  BuildAssignment(Target, Node.Op, Node.LookupHoistingMode);
end;

{ a += b, and a &&= b and the like, which may leave a alone }
procedure TBytecodeGenerator.VisitCompoundAssignment(Node: TCompoundAssignment);
var
  Target: TAssignmentTarget;
  Slot: LongInt;
  IsKept, IsNil: TBytecodeLabel;
  Old: TRegister;
  Op: TToken;
begin
  Target := PrepareAssignment(Node.Target);
  { the old value }
  case Target.AssignType of
    TAssignType.NON_PROPERTY:
      BuildVariableLoad(TVariableProxy(Node.Target).Variable, TVariableProxy(Node.Target).HoleCheckMode);
    TAssignType.NAMED_PROPERTY:
      EmitNamed(TBytecode.kGetNamedProperty, Target.Obj, Target.Name,
        LoadNamedSlot(Target.ObjectExpression, Target.Name));
    TAssignType.KEYED_PROPERTY:
      begin
        Slot := NewSlot(TFeedbackSlotKind.kLoadKeyed);
        LoadRegister(Target.Key);
        BuildLoadKeyedProperty(Target.Obj, Slot);
      end;
    { without the fourth register, which is for the new value }
    TAssignType.NAMED_SUPER_PROPERTY: CallRuntime(TRuntime.kLoadFromSuper, Target.SuperArguments.Truncate(3));
    TAssignType.KEYED_SUPER_PROPERTY: CallRuntime(TRuntime.kLoadKeyedFromSuper, Target.SuperArguments.Truncate(3));
  else
    BuildPrivateBrandCheck(TProperty(Node.Target), Target.Obj);
    case Target.AssignType of
      TAssignType.PRIVATE_METHOD: LoadRegister(Target.Key);
      TAssignType.PRIVATE_SETTER_ONLY:
        BuildInvalidPropertyAccess(TMessageTemplate.kInvalidPrivateGetterAccess, TProperty(Node.Target));
    else
      BuildPrivateGetterAccess(Target.Obj, Target.Key);
    end;
  end;

  Op := Node.BinaryOperation.Op;
  Slot := NewSlot(TFeedbackSlotKind.kBinaryOp);
  IsKept := TBytecodeLabel.Create;
  case Op of
    { ??= only assigns if the old value is undefined or null }
    TToken.kNullish:
      begin
        IsNil := TBytecodeLabel.Create;
        Jump(IsNil, TBytecode.kJumpIfUndefinedOrNull);
        Jump(IsKept);
        Bind(IsNil);
        VisitForAccumulatorValueInBranch(Node.Value);
      end;
    { ||= only assigns if it counts as false }
    TToken.kOr:
      begin
        JumpIfTrue(TToBooleanMode.kConvertToBoolean, IsKept);
        VisitForAccumulatorValueInBranch(Node.Value);
      end;
    { &&= only assigns if it counts as true }
    TToken.kAnd:
      begin
        JumpIfFalse(TToBooleanMode.kConvertToBoolean, IsKept);
        VisitForAccumulatorValueInBranch(Node.Value);
      end;
  else
    { a small number is part of the bytecode }
    if Node.Value.IsSmiLiteral then
      BinaryOperationSmi(Op, TLiteral(Node.Value).SmiValue, Slot)
    else
    begin
      Old := NewRegister;
      StoreRegister(Old);
      VisitForAccumulatorValue(Node.Value);
      BinaryOperation(Op, Old, Slot);
    end;
  end;
  SetExpressionPosition(Node.Position);
  BuildAssignment(Target, Node.Op, Node.LookupHoistingMode);
  Bind(IsKept);
end;

{ a++, --a and the like }
procedure TBytecodeGenerator.VisitCountOperation(Node: TCountOperation);
var
  Prop: TProperty;
  Target: TAssignmentTarget;
  IsPostfix: Boolean;
  Slot: LongInt;
  Old, Value: TRegister;

  { a private member that cannot be both read and written }
  procedure ThrowInvalid(Template: TMessageTemplate);
  begin
    Target.Obj := VisitForRegisterValue(Prop.Obj);
    BuildPrivateBrandCheck(Prop, Target.Obj);
    BuildInvalidPropertyAccess(Template, Prop);
  end;

begin
  Prop := nil;
  if Node.Expression.IsProperty then
    Prop := TProperty(Node.Expression);
  { a++ gives the old value, but nobody may want it }
  IsPostfix := not Node.IsPrefix and (FResult.Kind <> TResultKind.kEffect);
  case TProperty.GetAssignType(Prop) of
    TAssignType.PRIVATE_METHOD:
      begin
        ThrowInvalid(TMessageTemplate.kInvalidPrivateMethodWrite);
        Exit;
      end;
    TAssignType.PRIVATE_GETTER_ONLY:
      begin
        ThrowInvalid(TMessageTemplate.kInvalidPrivateSetterAccess);
        Exit;
      end;
    TAssignType.PRIVATE_SETTER_ONLY:
      begin
        ThrowInvalid(TMessageTemplate.kInvalidPrivateGetterAccess);
        Exit;
      end;
  end;
  { the order of registers is as in V8, so that bytecode can be compared }
  if TProperty.GetAssignType(Prop) = TAssignType.KEYED_PROPERTY then
  begin
    FillChar(Target, SizeOf(Target), 0);
    Target.AssignType := TAssignType.KEYED_PROPERTY;
    Target.Expression := Node.Expression;
    Target.Obj := VisitForRegisterValue(Prop.Obj);
    { here its register comes first }
    Target.Key := NewRegister;
    VisitForAccumulatorValue(Prop.Key);
    StoreRegister(Target.Key);
  end
  else
    Target := PrepareAssignment(Node.Expression);
  { the old value }
  case Target.AssignType of
    TAssignType.NON_PROPERTY:
      BuildVariableLoadForValue(TVariableProxy(Node.Expression).Variable,
        TVariableProxy(Node.Expression).HoleCheckMode);
    TAssignType.NAMED_PROPERTY:
      EmitNamed(TBytecode.kGetNamedProperty, Target.Obj, Target.Name,
        LoadNamedSlot(Target.ObjectExpression, Target.Name));
    TAssignType.KEYED_PROPERTY:
      Emit(TBytecode.kGetKeyedProperty, [Target.Obj, NewSlot(TFeedbackSlotKind.kLoadKeyed)]);
    TAssignType.NAMED_SUPER_PROPERTY: CallRuntime(TRuntime.kLoadFromSuper, Target.SuperArguments.Truncate(3));
    TAssignType.KEYED_SUPER_PROPERTY: CallRuntime(TRuntime.kLoadKeyedFromSuper, Target.SuperArguments.Truncate(3));
    TAssignType.PRIVATE_GETTER_AND_SETTER:
      begin
        BuildPrivateBrandCheck(Prop, Target.Obj);
        BuildPrivateGetterAccess(Target.Obj, Target.Key);
      end;
  else
    Assert(False);
  end;

  Slot := NewSlot(TFeedbackSlotKind.kBinaryOp);
  Old := kInvalidRegister;
  { the old value as a number, not as it was }
  if IsPostfix then
  begin
    Old := NewRegister;
    Emit(TBytecode.kToNumeric, [Slot]);
    StoreRegister(Old);
  end;
  UnaryOperation(Node.Op, Slot);
  SetExpressionPosition(Node.Position);
  if Target.AssignType = TAssignType.PRIVATE_GETTER_AND_SETTER then
  begin
    { that it is of the class is known already }
    Value := NewRegister;
    StoreRegister(Value);
    BuildPrivateSetterAccess(Target.Obj, Target.Key, Value);
    if FResult.Kind <> TResultKind.kEffect then
      LoadRegister(Value);
  end
  else
    BuildAssignment(Target, Node.Op, TLookupHoistingMode.kNormal);
  { the result is the old value }
  if IsPostfix then
    LoadRegister(Old);
end;
