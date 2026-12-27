{ generators, iterators, properties, calls and operators. A part of v8.bytecode_generator }

{ --- generators and iterators --- }

{ where a generator stops and later goes on: all registers are saved in its object, and
  brought back }
procedure TBytecodeGenerator.BuildSuspendPoint(Position: LongInt);
var
  Id: LongInt;
  Registers: TRegisterList;
begin
  if RemainderOfBlockIsDead then
    Exit;
  { the table at the start of the function leads to each of these places by its number }
  Id := FSuspendCount;
  Inc(FSuspendCount);
  Registers := Allocator.AllLive;
  SetExpressionPosition(Position);
  Emit(TBytecode.kSuspendGenerator, [FNewTargetOrGenerator, Registers.First, Registers.Count, Id]);
  Bind(FGeneratorTable, Id);
  Emit(TBytecode.kResumeGenerator, [FNewTargetOrGenerator, Registers.First, Registers.Count]);
end;

{ await: hands the promise over and stops. Then either the value is there, or the error is
  thrown }
procedure TBytecodeGenerator.BuildAwait(Position: LongInt);
var
  Mark, Input, ResumeMode: TRegister;
  Arguments: TRegisterList;
  GoOn: TBytecodeLabel;
begin
  Mark := Allocator.Next;
  Arguments := NewRegisterList(2);
  MoveRegister(FNewTargetOrGenerator, Arguments[0]);
  StoreRegister(Arguments[1]);
  if IsAsyncGeneratorFunction(FunctionKind) then
    CallRuntime(TRuntime.kInlineAsyncGeneratorAwait, Arguments)
  else
    CallRuntime(TRuntime.kInlineAsyncFunctionAwait, Arguments);
  Allocator.ReleaseRegisters(Mark);
  BuildSuspendPoint(Position);
  Input := NewRegister;
  ResumeMode := NewRegister;
  GoOn := TBytecodeLabel.Create;
  StoreRegister(Input);
  CallRuntime(TRuntime.kInlineGeneratorGetResumeMode, FNewTargetOrGenerator);
  StoreRegister(ResumeMode);
  { how it was woken up: with a value or with an error }
  LoadSmi(kGeneratorNext);
  CompareReference(ResumeMode);
  JumpIfTrue(TToBooleanMode.kAlreadyBoolean, GoOn);
  LoadRegister(Input);
  Emit(TBytecode.kReThrow);
  Bind(GoOn);
  LoadRegister(Input);
end;

{ yield. The caller can go on with next(), throw() or return() }
procedure TBytecodeGenerator.VisitYield(Node: TSuspend);
var
  IsAsync: Boolean;
  Mark, Input: TRegister;
  Arguments: TRegisterList;
  Table: TBytecodeJumpTable;
begin
  SetExpressionPosition(Node.Position);
  VisitForAccumulatorValue(Node.Expression);
  IsAsync := IsAsyncGeneratorFunction(FunctionKind);
  { the first one only ends the beginning, and gives nothing }
  if FSuspendCount > 0 then
  begin
    Mark := Allocator.Next;
    Arguments := NewRegisterList(2);
    if IsAsync then
    begin
      MoveRegister(FNewTargetOrGenerator, Arguments[0]);
      StoreRegister(Arguments[1]);
      CallRuntime(TRuntime.kInlineAsyncGeneratorYieldWithAwait, Arguments);
    end
    else
    { a generator gives an object with value and done }
    begin
      StoreRegister(Arguments[0]);
      LoadFalse;
      StoreRegister(Arguments[1]);
      CallRuntime(TRuntime.kInlineCreateIterResultObject, Arguments);
    end;
    Allocator.ReleaseRegisters(Mark);
  end;
  BuildSuspendPoint(Node.Position);
  { the caller had no way to do anything but next() }
  if Node.OnAbruptResume = TOnAbruptResume.kNoControl then
    Exit;

  Input := NewRegister;
  StoreRegister(Input);
  { three ways to go on }
  CallRuntime(TRuntime.kInlineGeneratorGetResumeMode, FNewTargetOrGenerator);
  Table := NewJumpTable(2 + Ord(IsAsync), kGeneratorNext);
  SwitchOnSmi(Table);
  if IsAsync then
  begin
    { the await in it has failed }
    SetExpressionPosition(Node.Position);
    LoadRegister(Input);
    Emit(TBytecode.kReThrow);
    Bind(Table, kGeneratorThrow);
  end;
  { throw(): as if the yield had thrown }
  SetExpressionPosition(Node.Position);
  LoadRegister(Input);
  Emit(TBytecode.kThrow);

  { return(): finally blocks still run }
  Bind(Table, kGeneratorReturn);
  LoadRegister(Input);
  if IsAsync then
    Perform(TCommand.kAsyncReturn)
  else
    Perform(TCommand.kReturn);

  { next(): its argument is the value of the yield }
  Bind(Table, kGeneratorNext);
  LoadRegister(Input);
end;

{ yield* other: all that comes goes through to the other iterator and back }
procedure TBytecodeGenerator.VisitYieldStar(Node: TSuspend);
var
  IteratorType: TIteratorType;
  Output, ResumeMode, Input, Mark: TRegister;
  Iterator: TIterator;
  { the iterator and what it is given }
  Pair: TRegisterList;

  { as return does }
  procedure ReturnValue;
  begin
    if IteratorType = TIteratorType.kAsync then
      Perform(TCommand.kAsyncReturn)
    else
      Perform(TCommand.kReturn);
  end;

  { gives on what came: a value, a return or an exception }
  procedure PassOn;
  var
    AfterSwitch, NoMethod: TBytecodeLabels;
    Table: TBytecodeJumpTable;
  begin
    AfterSwitch := TBytecodeLabels.Create;
    Table := NewJumpTable(2, 1);
    LoadRegister(ResumeMode);
    SwitchOnSmi(Table);
    { next() }
    CallProperty(Iterator.Next, Pair, NewSlot(TFeedbackSlotKind.kCall));
    Jump(AfterSwitch.New);

    { return(): without such a method, only this generator ends }
    Bind(Table, kGeneratorReturn);
    NoMethod := TBytecodeLabels.Create;
    BuildCallIteratorMethod(Iterator.Obj, FStrings[TAstString.kReturnString], Pair, AfterSwitch.New, NoMethod);
    Bind(NoMethod);
    LoadRegister(Input);
    if IteratorType = TIteratorType.kAsync then
      BuildAwait(Node.Position);
    ReturnValue;

    { throw(): without such a method it is an error, but the iterator is closed first }
    Bind(Table, kGeneratorThrow);
    NoMethod := TBytecodeLabels.Create;
    BuildCallIteratorMethod(Iterator.Obj, FStrings[TAstString.kThrowString], Pair, AfterSwitch.New, NoMethod);
    Bind(NoMethod);
    BuildIteratorClose(Iterator, Node.Position);
    CallRuntime(TRuntime.kThrowThrowMethodMissing);
    Bind(AfterSwitch);
  end;

  { the object of the other iterator is given on as it is }
  procedure GiveValueOut;
  var
    Inner: TRegister;
    Arguments: TRegisterList;
  begin
    if IteratorType = TIteratorType.kNormal then
    begin
      LoadRegister(Output);
      Exit;
    end;
    { an async generator has to unpack it and pack it again }
    Inner := Allocator.Next;
    EmitNamed(TBytecode.kGetNamedProperty, Output, FStrings[TAstString.kValueString],
      NewSlot(TFeedbackSlotKind.kLoadProperty));
    Arguments := NewRegisterList(3);
    MoveRegister(FNewTargetOrGenerator, Arguments[0]);
    StoreRegister(Arguments[1]);
    LoadFalse;
    StoreRegister(Arguments[2]);
    CallRuntime(TRuntime.kInlineAsyncGeneratorResolve, Arguments);
    Allocator.ReleaseRegisters(Inner);
  end;

var
  Loop: TLoop;
  IsObject, IsValue: TBytecodeLabel;
  Value: TRegister;
begin
  { what the other iterator gave, and how this generator was woken up }
  Output := NewRegister;
  ResumeMode := NewRegister;
  if IsAsyncGeneratorFunction(FunctionKind) then
    IteratorType := TIteratorType.kAsync
  else
    IteratorType := TIteratorType.kNormal;

  Mark := Allocator.Next;
  Pair := NewRegisterList(2);
  { the first call is next(undefined) }
  VisitForAccumulatorValue(Node.Expression);
  Iterator := GetIterator(NewRegister, Pair[0], IteratorType);
  Input := Pair[1];
  LoadUndefined;
  StoreRegister(Input);
  LoadSmi(kGeneratorNext);
  StoreRegister(ResumeMode);

  { until the other one is done }
  Loop := TLoop.Create(kNoSourcePosition);
  EnterLoop(Loop);
  PassOn;
  if IteratorType = TIteratorType.kAsync then
    BuildAwait(Node.Position);
  IsObject := TBytecodeLabel.Create;
  StoreRegister(Output);
  { what an iterator gives has to be an object }
  Jump(IsObject, TBytecode.kJumpIfJSReceiver);
  CallRuntime(TRuntime.kThrowIteratorResultNotAnObject, Output);
  Bind(IsObject);
  EmitNamed(TBytecode.kGetNamedProperty, Output, FStrings[TAstString.kDoneString],
    NewSlot(TFeedbackSlotKind.kLoadProperty));
  { done }
  JumpIfTrue(TToBooleanMode.kConvertToBoolean, Loop.BreakLabels.New);
  GiveValueOut;
  BuildSuspendPoint(Node.Position);
  StoreRegister(Input);
  CallRuntime(TRuntime.kInlineGeneratorGetResumeMode, FNewTargetOrGenerator);
  StoreRegister(ResumeMode);
  Bind(Loop.ContinueLabels);
  LeaveLoop;
  Bind(Loop.BreakLabels);
  Allocator.ReleaseRegisters(Mark);

  { it is done, or was told to be }
  IsValue := TBytecodeLabel.Create;
  Value := NewRegister;
  EmitNamed(TBytecode.kGetNamedProperty, Output, FStrings[TAstString.kValueString],
    NewSlot(TFeedbackSlotKind.kLoadProperty));
  StoreRegister(Value);
  { after return() this function returns too }
  LoadSmi(kGeneratorReturn);
  CompareReference(ResumeMode);
  JumpIfFalse(TToBooleanMode.kAlreadyBoolean, IsValue);
  LoadRegister(Value);
  ReturnValue;
  Bind(IsValue);
  LoadRegister(Value);
end;

{ the iterator of the object in the accumulator }
procedure TBytecodeGenerator.BuildGetIterator(IteratorType: TIteratorType);
var
  Mark, Obj, Method: TRegister;
  Slot: LongInt;
  IsSync, Done: TBytecodeLabel;
begin
  Mark := Allocator.Next;
  Obj := NewRegister;
  if IteratorType = TIteratorType.kNormal then
  begin
    Slot := NewSlot(TFeedbackSlotKind.kLoadProperty);
    StoreRegister(Obj);
    { one bytecode loads the method and calls it }
    Emit(TBytecode.kGetIterator, [Obj, Slot, NewSlot(TFeedbackSlotKind.kCall)]);
  end
  else
  begin
    Method := NewRegister;
    IsSync := TBytecodeLabel.Create;
    Done := TBytecodeLabel.Create;
    StoreRegister(Obj);
    { first Symbol.asyncIterator, and if there is none Symbol.iterator }
    Emit(TBytecode.kGetNamedProperty, [Obj, Constants.InsertSingleton(TConstantKind.kAsyncIteratorSymbol),
      NewSlot(TFeedbackSlotKind.kLoadProperty)]);
    Jump(IsSync, TBytecode.kJumpIfUndefinedOrNull);
    StoreRegister(Method);
    CallProperty(Method, One(Obj), NewSlot(TFeedbackSlotKind.kCall));
    Jump(Done, TBytecode.kJumpIfJSReceiver);
    CallRuntime(TRuntime.kThrowSymbolAsyncIteratorInvalid);
    Bind(IsSync);
    Emit(TBytecode.kGetNamedProperty, [Obj, Constants.InsertSingleton(TConstantKind.kIteratorSymbol),
      NewSlot(TFeedbackSlotKind.kLoadProperty)]);
    StoreRegister(Method);
    CallProperty(Method, One(Obj), NewSlot(TFeedbackSlotKind.kCall));
    StoreRegister(Method);
    { wrapped, so that it gives promises }
    CallRuntime(TRuntime.kInlineCreateAsyncFromSyncIterator, Method);
    Bind(Done);
  end;
  Allocator.ReleaseRegisters(Mark);
end;

{ also loads its method next once, as the language wants }
function TBytecodeGenerator.GetIterator(Next, Obj: TRegister; IteratorType: TIteratorType): TIterator;
begin
  BuildGetIterator(IteratorType);
  StoreRegister(Obj);
  EmitNamed(TBytecode.kGetNamedProperty, Obj, FStrings[TAstString.kNextString],
    NewSlot(TFeedbackSlotKind.kLoadProperty));
  StoreRegister(Next);
  Result.IteratorType := IteratorType;
  Result.Obj := Obj;
  Result.Next := Next;
end;

function TBytecodeGenerator.GetIterator(IteratorType: TIteratorType): TIterator;
var
  Next: TRegister;
begin
  Next := NewRegister;
  Result := GetIterator(Next, NewRegister, IteratorType);
end;

{ calls next(), and checks that an object comes back }
procedure TBytecodeGenerator.BuildIteratorNext(const Iterator: TIterator; Target: TRegister);
var
  IsObject: TBytecodeLabel;
begin
  CallProperty(Iterator.Next, One(Iterator.Obj), NewSlot(TFeedbackSlotKind.kCall));
  if Iterator.IteratorType = TIteratorType.kAsync then
    BuildAwait;
  IsObject := TBytecodeLabel.Create;
  StoreRegister(Target);
  Jump(IsObject, TBytecode.kJumpIfJSReceiver);
  CallRuntime(TRuntime.kThrowIteratorResultNotAnObject, Target);
  Bind(IsObject);
end;

{ calls a method if it is there }
procedure TBytecodeGenerator.BuildCallIteratorMethod(Iterator: TRegister; Name: TAstRawString;
  const Arguments: TRegisterList; IfCalled: TBytecodeLabel; IfNotCalled: TBytecodeLabels);
var
  Method: TRegister;
begin
  Method := NewRegister;
  EmitNamed(TBytecode.kGetNamedProperty, Iterator, Name, NewSlot(TFeedbackSlotKind.kLoadProperty));
  Jump(IfNotCalled.New, TBytecode.kJumpIfUndefinedOrNull);
  StoreRegister(Method);
  CallProperty(Method, Arguments, NewSlot(TFeedbackSlotKind.kCall));
  Jump(IfCalled);
  Allocator.ReleaseRegister(Method);
end;

{ calls return(), and checks that an object comes back }
procedure TBytecodeGenerator.BuildIteratorClose(const Iterator: TIterator; Position: LongInt);
var
  Mark, Value: TRegister;
  Done: TBytecodeLabels;
  IfCalled: TBytecodeLabel;
begin
  Mark := Allocator.Next;
  Done := TBytecodeLabels.Create;
  IfCalled := TBytecodeLabel.Create;
  BuildCallIteratorMethod(Iterator.Obj, FStrings[TAstString.kReturnString], One(Iterator.Obj), IfCalled, Done);
  Bind(IfCalled);
  if Iterator.IteratorType = TIteratorType.kAsync then
    BuildAwait(Position);
  Jump(Done.New, TBytecode.kJumpIfJSReceiver);
  Value := NewRegister;
  StoreRegister(Value);
  CallRuntime(TRuntime.kThrowIteratorResultNotAnObject, Value);
  Allocator.ReleaseRegisters(Mark);
  Bind(Done);
end;

{ --- properties --- }

procedure TBytecodeGenerator.VisitProperty(Node: TProperty);
begin
  if Node.IsSuperAccess then
    VisitPropertyLoad(kInvalidRegister, Node)
  else
    VisitPropertyLoad(VisitForRegisterValue(Node.Obj), Node);
end;

{ obj.name, obj[key] and the private ones, with obj in a register }
procedure TBytecodeGenerator.VisitPropertyLoad(Obj: TRegister; Prop: TProperty);
var
  Name: TAstRawString;
  Key: TRegister;
begin
  { a?.b: undefined or null ends the whole chain }
  if Prop.IsOptionalChainLink then
  begin
    LoadRegister(Obj);
    Jump(FNullLabels.New, TBytecode.kJumpIfUndefinedOrNull);
  end;
  case TProperty.GetAssignType(Prop) of
    TAssignType.NAMED_PROPERTY:
      begin
        SetExpressionPosition(Prop.Position);
        Name := TLiteral(Prop.Key).AsRawString;
        EmitNamed(TBytecode.kGetNamedProperty, Obj, Name, LoadNamedSlot(Prop.Obj, Name));
      end;
    TAssignType.KEYED_PROPERTY:
      begin
        VisitForAccumulatorValueAsPropertyKey(Prop.Key);
        SetExpressionPosition(Prop.Position);
        BuildLoadKeyedProperty(Obj, NewSlot(TFeedbackSlotKind.kLoadKeyed));
      end;
    TAssignType.NAMED_SUPER_PROPERTY, TAssignType.KEYED_SUPER_PROPERTY: VisitSuperPropertyLoad(Prop);
    { there is no getter }
    TAssignType.PRIVATE_SETTER_ONLY:
      begin
        BuildPrivateBrandCheck(Prop, Obj);
        BuildInvalidPropertyAccess(TMessageTemplate.kInvalidPrivateGetterAccess, Prop);
      end;
    TAssignType.PRIVATE_GETTER_ONLY, TAssignType.PRIVATE_GETTER_AND_SETTER:
      { the getter is called }
      begin
        Key := VisitForRegisterValue(Prop.Key);
        BuildPrivateBrandCheck(Prop, Obj);
        BuildPrivateGetterAccess(Obj, Key);
      end;
    TAssignType.PRIVATE_METHOD:
      { a private method is no property: it is in a variable of the class }
      begin
        BuildPrivateBrandCheck(Prop, Obj);
        VisitForAccumulatorValue(Prop.Key);
      end;
  else
    Assert(False);
  end;
end;

{ super.name and super[key]. The receiver of a call is this, which can be kept }
procedure TBytecodeGenerator.VisitSuperPropertyLoad(Prop: TProperty; Receiver: TRegister);
var
  Mark, This: TRegister;
  Name: TAstRawString;
  Slot: LongInt;
  Arguments: TRegisterList;
begin
  Mark := Allocator.Next;
  if TProperty.GetAssignType(Prop) = TAssignType.NAMED_SUPER_PROPERTY then
  begin
    This := NewRegister;
    { the property is looked for in the prototype of the home object, but a getter sees
      this }
    BuildThisLoad;
    StoreRegister(This);
    BuildVariableLoad(TSuperPropertyReference(Prop.Obj).HomeObject.Variable, THoleCheckMode.kElided);
    SetExpressionPosition(Prop.Position);
    Name := TLiteral(Prop.Key).AsRawString;
    Slot := CachedSlot(TSlotCacheKind.kLoadSuperProperty, 0, Name, TFeedbackSlotKind.kLoadProperty);
    EmitNamed(TBytecode.kGetNamedPropertyFromSuper, This, Name, Slot);
  end
  else
  begin
    Arguments := LoadSuperArguments(Prop, 3);
    This := Arguments[0];
    SetExpressionPosition(Prop.Position);
    CallRuntime(TRuntime.kLoadKeyedFromSuper, Arguments);
  end;
  if Receiver <> kInvalidRegister then
    MoveRegister(This, Receiver);
  Allocator.ReleaseRegisters(Mark);
end;

{ makes an error with a message and throws it }
procedure TBytecodeGenerator.BuildNewError(Function_: TRuntimeFunctionId; Template: TMessageTemplate;
  Name: TAstRawString);
var
  Mark: TRegister;
  Arguments: TRegisterList;
begin
  Mark := Allocator.Next;
  Arguments := NewRegisterList(2);
  LoadSmi(Ord(Template));
  StoreRegister(Arguments[0]);
  LoadString(Name);
  StoreRegister(Arguments[1]);
  CallRuntime(Function_, Arguments);
  Emit(TBytecode.kThrow);
  Allocator.ReleaseRegisters(Mark);
end;

procedure TBytecodeGenerator.BuildInvalidPropertyAccess(Template: TMessageTemplate; Prop: TProperty);
begin
  BuildNewError(TRuntime.kNewTypeError, Template, TVariableProxy(Prop.Key).Name);
end;

{ throws if the object was not made by the class that has the private member }
procedure TBytecodeGenerator.BuildPrivateBrandCheck(Prop: TProperty; Obj: TRegister);
var
  Name: TVariable;
  Scope: TClassScope;
  IsRight: TBytecodeLabel;
begin
  Name := TVariableProxy(Prop.Key).Variable;
  Scope := Name.Scope.AsClassScope;
  SetExpressionPosition(Prop.Position);
  if not Name.IsStatic then
  begin
    { throws if there is no such property }
    BuildVariableLoadForValue(Scope.Brand, THoleCheckMode.kElided);
    Emit(TBytecode.kGetKeyedProperty, [Obj, NewSlot(TFeedbackSlotKind.kLoadKeyed)]);
  end
  else if Scope.ClassVariable = nil then
    BuildNewError(TRuntime.kNewError, TMessageTemplate.kInvalidUnusedPrivateStaticMethodAccessedByDebugger,
      Name.Name)
  else
  { a static one is only in the class itself }
  begin
    BuildVariableLoadForValue(Scope.ClassVariable, THoleCheckMode.kElided);
    IsRight := TBytecodeLabel.Create;
    CompareReference(Obj);
    JumpIfTrue(TToBooleanMode.kAlreadyBoolean, IsRight);
    BuildNewError(TRuntime.kNewTypeError, TMessageTemplate.kInvalidPrivateBrandStatic, Scope.ClassVariable.Name);
    Bind(IsRight);
  end;
end;

{ the runtime takes the getter from the pair, which is then called like a method }
procedure TBytecodeGenerator.BuildPrivateGetterAccess(Obj, AccessorPair: TRegister);
var
  Mark, Accessor: TRegister;
  Arguments: TRegisterList;
begin
  Mark := Allocator.Next;
  Accessor := NewRegister;
  Arguments := NewRegisterList(1);
  CallRuntime(TRuntime.kLoadPrivateGetter, AccessorPair);
  StoreRegister(Accessor);
  MoveRegister(Obj, Arguments[0]);
  CallProperty(Accessor, Arguments, NewSlot(TFeedbackSlotKind.kCall));
  Allocator.ReleaseRegisters(Mark);
end;

{ the same with the setter }
procedure TBytecodeGenerator.BuildPrivateSetterAccess(Obj, AccessorPair, Value: TRegister);
var
  Mark, Accessor: TRegister;
  Arguments: TRegisterList;
begin
  Mark := Allocator.Next;
  Accessor := NewRegister;
  Arguments := NewRegisterList(2);
  CallRuntime(TRuntime.kLoadPrivateSetter, AccessorPair);
  StoreRegister(Accessor);
  MoveRegister(Obj, Arguments[0]);
  MoveRegister(Value, Arguments[1]);
  CallProperty(Accessor, Arguments, NewSlot(TFeedbackSlotKind.kCall));
  Allocator.ReleaseRegisters(Mark);
end;

{ #name in obj, for methods and accessors, which are no properties }
procedure TBytecodeGenerator.BuildPrivateMethodIn(Name: TVariable; Obj: TExpression);
var
  Scope: TClassScope;
  Reg: TRegister;
  IsObject: TBytecodeLabel;
  Arguments: TRegisterList;
begin
  Scope := Name.Scope.AsClassScope;
  if not Name.IsStatic then
  { the mark of the class is a property, so ask for that }
  begin
    BuildVariableLoadForValue(Scope.Brand, THoleCheckMode.kElided);
    Reg := NewRegister;
    StoreRegister(Reg);
    VisitForAccumulatorValue(Obj);
    SetExpressionPosition(Obj.Position);
    CompareOperation(TToken.kIn, Reg, NewSlot(TFeedbackSlotKind.kHasKeyed));
    FResult.TypeHint := kBooleanHint;
  end
  else if Scope.ClassVariable = nil then
    BuildNewError(TRuntime.kNewError, TMessageTemplate.kInvalidUnusedPrivateStaticMethodAccessedByDebugger,
      Name.Name)
  else
  begin
    { what is not an object cannot be asked }
    VisitForAccumulatorValue(Obj);
    Reg := NewRegister;
    StoreRegister(Reg);
    IsObject := TBytecodeLabel.Create;
    Jump(IsObject, TBytecode.kJumpIfJSReceiver);
    Arguments := NewRegisterList(3);
    StoreRegister(Arguments[2]);
    LoadSmi(Ord(TMessageTemplate.kInvalidInOperatorUse));
    StoreRegister(Arguments[0]);
    LoadString(Name.Name);
    StoreRegister(Arguments[1]);
    CallRuntime(TRuntime.kNewTypeError, Arguments);
    Emit(TBytecode.kThrow);
    Bind(IsObject);
    { a static one is only in the class itself }
    BuildVariableLoadForValue(Scope.ClassVariable, THoleCheckMode.kElided);
    CompareReference(Reg);
  end;
end;

{ --- calls --- }

{ puts the arguments into registers, one behind the other }
procedure TBytecodeGenerator.VisitArguments(const Arguments: TExpressionList; var List: TRegisterList);
var
  I: LongInt;
begin
  UpdateMaxArguments(Arguments.Count);
  for I := 0 to Arguments.Count - 1 do
    VisitAndPushIntoList(Arguments[I], List);
end;

{ a call. What is to be done depends on how the function is written, as that decides about
  this }
procedure TBytecodeGenerator.VisitCall(Node: TCall);
var
  CallType: TCallType;
  UsesReflectApply, IsReceiverUndefined: Boolean;
  Arguments: TRegisterList;
  Callee: TRegister;

  { this is undefined. Often the bytecode says so, and then it needs no register }
  procedure PrepareUndefinedReceiver;
  begin
    IsReceiverUndefined := Node.SpreadPosition = TSpreadPosition.kNoSpread;
    if IsReceiverUndefined then
      Exit;
    LoadUndefined;
    StoreRegister(Allocator.GrowRegisterList(Arguments));
  end;

  { a?.b(): the object of the last property is this }
  procedure LoadPropertyInChain;
  var
    Prop: TProperty;
  begin
    Prop := TProperty(TOptionalChain(Node.Expression).Expression);
    VisitAndPushIntoList(Prop.Obj, Arguments);
    VisitPropertyLoad(Arguments.Last, Prop);
  end;

  { the function within a with can be a method of its object }
  procedure LoadFromLookupSlot;
  var
    Receiver, Mark, Name: TRegister;
    Pair: TRegisterList;
  begin
    Receiver := Allocator.GrowRegisterList(Arguments);
    Mark := Allocator.Next;
    Name := NewRegister;
    Pair := NewRegisterList(2);
    LoadString(TVariableProxy(Node.Expression).Variable.Name);
    StoreRegister(Name);
    UpdateMaxArguments(1);
    Emit(TBytecode.kCallRuntimeForPair, [Ord(TRuntime.kLoadLookupSlotForCall), Name, 1, Pair.First]);
    MoveRegister(Pair[0], Callee);
    MoveRegister(Pair[1], Receiver);
    Allocator.ReleaseRegisters(Mark);
  end;

  { the function, and its receiver into the first register of the list }
  procedure LoadCallee;
  var
    Prop: TProperty;
    Receiver: TRegister;
    Scope: TResultScope;
  begin
    case CallType of
      TCallType.NAMED_PROPERTY_CALL, TCallType.KEYED_PROPERTY_CALL, TCallType.PRIVATE_CALL:
        begin
          Prop := TProperty(Node.Expression);
          VisitAndPushIntoList(Prop.Obj, Arguments);
          EnterResult(Scope, TResultKind.kValue);
          VisitPropertyLoad(Arguments.Last, Prop);
          StoreRegister(Callee);
          LeaveResult;
        end;
      { a global variable is not a property here }
      TCallType.GLOBAL_CALL:
        begin
          PrepareUndefinedReceiver;
          BuildVariableLoadForValue(TVariableProxy(Node.Expression).Variable,
            TVariableProxy(Node.Expression).HoleCheckMode);
          StoreRegister(Callee);
        end;
      TCallType.WITH_CALL: LoadFromLookupSlot;
      TCallType.OTHER_CALL:
        begin
          PrepareUndefinedReceiver;
          VisitForRegisterValue(Node.Expression, Callee);
        end;
      TCallType.NAMED_SUPER_PROPERTY_CALL, TCallType.KEYED_SUPER_PROPERTY_CALL:
        begin
          Receiver := Allocator.GrowRegisterList(Arguments);
          VisitSuperPropertyLoad(TProperty(Node.Expression), Receiver);
          StoreRegister(Callee);
        end;
    else
      { (a?.b)() }
      BuildOptionalChain(LoadPropertyInChain);
      StoreRegister(Callee);
    end;
  end;

  { eval may be another function, which then is called like any other }
  procedure ResolveEval;
  var
    Mark: TRegister;
    List: TRegisterList;
    Slot: LongInt;
    Scope: TScope;
    Call: TEvalCall;
  begin
    Mark := Allocator.Next;
    List := NewRegisterList(6);
    { the first argument is the text, if eval is the real one }
    if UsesReflectApply then
    begin
      Slot := NewSlot(TFeedbackSlotKind.kLoadKeyed);
      LoadSmi(0);
      Emit(TBytecode.kGetKeyedProperty, [Arguments[2], Slot]);
      StoreRegister(List[1]);
    end
    else
      MoveRegister(Arguments[Ord(not IsReceiverUndefined)], List[1]);
    { the scope is kept for the text, which can see all variables here }
    Scope := FCurrentScope;
    if not Scope.NeedsContext then
      Scope := Scope.GetOuterScopeWithContext;
    if Scope <> nil then
    begin
      Call.ScopeInfoIndex := Node.EvalScopeInfoIndex;
      Call.Scope := Scope;
      FEvalCalls.Add(Call);
    end;
    MoveRegister(Callee, List[0]);
    MoveRegister(kClosureRegister, List[2]);
    LoadSmi(Ord(LanguageMode));
    StoreRegister(List[3]);
    LoadSmi(Node.EvalScopeInfoIndex);
    StoreRegister(List[4]);
    LoadSmi(Node.Position);
    StoreRegister(List[5]);
    CallRuntime(TRuntime.kResolvePossiblyDirectEval, List);
    StoreRegister(Callee);
    Allocator.ReleaseRegisters(Mark);
  end;

begin
  CallType := Node.GetCallType;
  if CallType = TCallType.SUPER_CALL then
  begin
    VisitCallSuper(Node);
    Exit;
  end;
  { with a ... in the middle, the arguments become an array and Reflect.apply is called }
  UsesReflectApply := (Node.SpreadPosition = TSpreadPosition.kHasNonFinalSpread) or
    ((Node.SpreadPosition = TSpreadPosition.kHasFinalSpread) and Node.IsPossiblyEval and (Node.Arguments.Count > 0));
  IsReceiverUndefined := False;
  Arguments := Allocator.NewGrowableRegisterList;
  Callee := Allocator.GrowRegisterList(Arguments);
  LoadCallee;
  { a?.(): nothing more is done for undefined or null }
  if Node.IsOptionalChainLink then
  begin
    LoadRegister(Callee);
    Jump(FNullLabels.New, TBytecode.kJumpIfUndefinedOrNull);
  end;
  if UsesReflectApply then
  begin
    BuildCreateArrayLiteral(Node.Arguments, nil);
    StoreRegister(Allocator.GrowRegisterList(Arguments));
  end
  else
  begin
    { the function itself is not in the list of arguments }
    Arguments := Arguments.PopLeft;
    VisitArguments(Node.Arguments, Arguments);
  end;
  if Node.IsPossiblyEval and (Node.Arguments.Count > 0) then
    ResolveEval;

  { the best bytecode for this kind of call }
  SetExpressionPosition(Node.Position);
  if UsesReflectApply then
    Emit(TBytecode.kCallJSRuntime, [kReflectApplyIndex, Arguments.First, Arguments.Count])
  else if Node.SpreadPosition = TSpreadPosition.kHasFinalSpread then
    Emit(TBytecode.kCallWithSpread, [Callee, Arguments.First, Arguments.Count, NewSlot(TFeedbackSlotKind.kCall)])
  else if CallType in [TCallType.NAMED_PROPERTY_CALL, TCallType.KEYED_PROPERTY_CALL] then
    CallProperty(Callee, Arguments, NewSlot(TFeedbackSlotKind.kCall))
  else if IsReceiverUndefined then
    CallUndefinedReceiver(Callee, Arguments, NewSlot(TFeedbackSlotKind.kCall))
  else
    Emit(TBytecode.kCallAnyReceiver, [Callee, Arguments.First, Arguments.Count, NewSlot(TFeedbackSlotKind.kCall)]);
end;

{ which constructor super() calls: the prototype of the class }
procedure TBytecodeGenerator.BuildGetSuperConstructor(ThisFunction, NewTarget, Target: TRegister;
  IsDone: TBytecodeLabel);
var
  Pair: TRegisterList;
begin
  if IsDerivedConstructor(FunctionKind) then
  begin
    { constructors that nobody wrote do nothing, and are passed by }
    Pair := NewRegisterList(2);
    Emit(TBytecode.kFindNonDefaultConstructorOrConstruct, [ThisFunction, NewTarget, Pair.First]);
    MoveRegister(Pair[1], Target);
    LoadRegister(Pair[0]);
    { none of them was written: the object is there already }
    JumpIfTrue(TToBooleanMode.kAlreadyBoolean, IsDone);
  end
  else
  begin
    LoadRegister(ThisFunction);
    Emit(TBytecode.kGetSuperConstructor, [Target]);
  end;
  Emit(TBytecode.kThrowIfNotSuperConstructor, [Target]);
end;

{ after super() has made the object, it becomes this and gets its private methods and
  fields }
procedure TBytecodeGenerator.BuildInitializationAfterSuperCall(ThisFunction, Instance: TRegister);
var
  Scope: TDeclarationScope;
begin
  { one that nobody wrote uses no this }
  if not IsDefaultConstructor(FunctionKind) then
  begin
    LoadRegister(Instance);
    BuildVariableAssignment(FClosureScope.GetReceiverScope.Receiver, TToken.kInit, THoleCheckMode.kRequired);
  end;
  Scope := FClosureScope.GetConstructorScope;
  { private methods come first, as fields may use them }
  if Scope.ClassScopeHasPrivateBrand then
    BuildPrivateBrandInitialization(Instance, Scope.OuterScope.AsClassScope.Brand);
  { from within an arrow function or eval nothing is known about the class }
  if FFunction.RequiresInstanceMembersInitializer or not IsDerivedConstructor(FunctionKind) then
    BuildInstanceMemberInitialization(ThisFunction, Instance);
end;

{ super(...) }
procedure TBytecodeGenerator.VisitCallSuper(Node: TCall);
var
  Super: TSuperCallReference;
  Mark, Inner, ThisFunction, NewTarget, Instance: TRegister;
  Arguments: TRegisterList;
  Done: TBytecodeLabel;
  Code: TBytecode;
begin
  Mark := Allocator.Next;
  Super := TSuperCallReference(Node.Expression);
  ThisFunction := VisitForRegisterValue(Super.ThisFunctionVariable);
  { first the constructor, later what it made }
  Instance := NewRegister;
  Done := TBytecodeLabel.Create;
  Inner := Allocator.Next;
  { with a ... in the middle, Reflect.construct gets an array }
  if Node.SpreadPosition = TSpreadPosition.kHasNonFinalSpread then
  begin
    Arguments := One(Instance);
    BuildCreateArrayLiteral(Node.Arguments, nil);
    StoreRegister(Allocator.GrowRegisterList(Arguments));
    NewTarget := Allocator.GrowRegisterList(Arguments);
    VisitForRegisterValue(Super.NewTargetVariable, NewTarget);
    BuildGetSuperConstructor(ThisFunction, NewTarget, Instance, Done);
    Emit(TBytecode.kCallJSRuntime, [kReflectConstructIndex, Arguments.First, Arguments.Count]);
  end
  else
  begin
    Arguments := Allocator.NewGrowableRegisterList;
    VisitArguments(Node.Arguments, Arguments);
    NewTarget := NewRegister;
    VisitForRegisterValue(Super.NewTargetVariable, NewTarget);
    BuildGetSuperConstructor(ThisFunction, NewTarget, Instance, Done);
    { the accumulator has new.target }
    LoadRegister(NewTarget);
    SetExpressionPosition(Node.Position);
    Code := TBytecode.kConstruct;
    if Node.SpreadPosition = TSpreadPosition.kHasFinalSpread then
      Code := TBytecode.kConstructWithSpread;
    Emit(Code, [Instance, Arguments.First, Arguments.Count, NewSlot(TFeedbackSlotKind.kCall)]);
  end;
  { from both ways the object is in Instance }
  Allocator.ReleaseRegisters(Inner);
  StoreRegister(Instance);
  Bind(Done);
  BuildInitializationAfterSuperCall(ThisFunction, Instance);
  LoadRegister(Instance);
  Allocator.ReleaseRegisters(Mark);
end;

{ the constructor that nobody wrote: super(...args), but without making an array }
procedure TBytecodeGenerator.VisitSuperCallForwardArgs(Node: TSuperCallForwardArgs);
var
  Mark, ThisFunction, NewTarget, Instance: TRegister;
  Done: TBytecodeLabel;
begin
  Mark := Allocator.Next;
  ThisFunction := VisitForRegisterValue(Node.Expression.ThisFunctionVariable);
  NewTarget := VisitForRegisterValue(Node.Expression.NewTargetVariable);
  Instance := NewRegister;
  Done := TBytecodeLabel.Create;
  BuildGetSuperConstructor(ThisFunction, NewTarget, Instance, Done);
  LoadRegister(NewTarget);
  SetExpressionPosition(Node.Position);
  Emit(TBytecode.kConstructForwardAllArgs, [Instance, NewSlot(TFeedbackSlotKind.kCall)]);
  StoreRegister(Instance);
  Bind(Done);
  BuildInitializationAfterSuperCall(ThisFunction, Instance);
  LoadRegister(Instance);
  Allocator.ReleaseRegisters(Mark);
end;

{ new }
procedure TBytecodeGenerator.VisitCallNew(Node: TCallNew);
var
  Arguments: TRegisterList;
  Constructor_: TRegister;
  Code: TBytecode;
begin
  Arguments := Allocator.NewGrowableRegisterList;
  VisitAndPushIntoList(Node.Expression, Arguments);
  { with a ... in the middle, Reflect.construct gets an array }
  if Node.SpreadPosition = TSpreadPosition.kHasNonFinalSpread then
  begin
    BuildCreateArrayLiteral(Node.Arguments, nil);
    SetExpressionPosition(Node.Position);
    StoreRegister(Allocator.GrowRegisterList(Arguments));
    Emit(TBytecode.kCallJSRuntime, [kReflectConstructIndex, Arguments.First, Arguments.Count]);
    Exit;
  end;
  Constructor_ := Arguments.First;
  Arguments := Arguments.PopLeft;
  VisitArguments(Node.Arguments, Arguments);
  { it is new.target too }
  SetExpressionPosition(Node.Position);
  LoadRegister(Constructor_);
  Code := TBytecode.kConstruct;
  if Node.SpreadPosition = TSpreadPosition.kHasFinalSpread then
    Code := TBytecode.kConstructWithSpread;
  Emit(Code, [Constructor_, Arguments.First, Arguments.Count, NewSlot(TFeedbackSlotKind.kCall)]);
end;

{ %Name() in the scripts that come with V8 and in tests }
procedure TBytecodeGenerator.VisitCallRuntime(Node: TCallRuntime);
var
  Arguments: TRegisterList;
begin
  Arguments := Allocator.NewGrowableRegisterList;
  VisitArguments(Node.Arguments, Arguments);
  CallRuntime(Node.FunctionId, Arguments);
end;

{ import(name, options) }
procedure TBytecodeGenerator.VisitImportCall(Node: TImportCallExpression);
var
  Arguments: TRegisterList;
begin
  Arguments := NewRegisterList(3 + Ord(Node.ImportOptions <> nil));
  MoveRegister(kClosureRegister, Arguments[0]);
  VisitForRegisterValue(Node.Specifier, Arguments[1]);
  LoadSmi(Ord(Node.Phase));
  StoreRegister(Arguments[2]);
  if Node.ImportOptions <> nil then
    VisitForRegisterValue(Node.ImportOptions, Arguments[3]);
  CallRuntime(TRuntime.kDynamicImportCall, Arguments);
end;

{ --- operators --- }

{ typeof x, where x may not be there }
procedure TBytecodeGenerator.VisitForTypeOfValue(Node: TExpression);
begin
  { an unknown variable does not throw here }
  if Node.IsVariableProxy then
    BuildVariableLoadForValue(TVariableProxy(Node).Variable, TVariableProxy(Node).HoleCheckMode, True)
  else
    VisitForAccumulatorValue(Node);
end;

{ then for else }
procedure InvertTest(var Scope: TBytecodeGenerator.TResultScope);
var
  Labels: TBytecodeLabels;
begin
  Labels := Scope.ThenLabels;
  Scope.ThenLabels := Scope.ElseLabels;
  Scope.ElseLabels := Labels;
  case Scope.Fallthrough of
    TBytecodeGenerator.TTestFallthrough.kThen: Scope.Fallthrough := TBytecodeGenerator.TTestFallthrough.kElse;
    TBytecodeGenerator.TTestFallthrough.kElse: Scope.Fallthrough := TBytecodeGenerator.TTestFallthrough.kThen;
  end;
end;

{ in a condition nothing is computed: only the two ways change places }
procedure TBytecodeGenerator.VisitNot(Node: TUnaryOperation);
begin
  case FResult.Kind of
    TResultKind.kEffect: VisitForEffect(Node.Expression);
    TResultKind.kTest:
      begin
        InvertTest(FResult^);
        VisitInSameTest(Node.Expression);
      end;
  else
    { !!x }
    if (Node.Expression.NodeType = TNodeType.kUnaryOperation) and
      (TUnaryOperation(Node.Expression).Op = TToken.kNot) then
    begin
      if ModeOf(VisitForAccumulatorValue(TUnaryOperation(Node.Expression).Expression)) =
        TToBooleanMode.kConvertToBoolean then
        Emit(TBytecode.kToBoolean);
    end
    else
      LogicalNot(ModeOf(VisitForAccumulatorValue(Node.Expression)));
    FResult.TypeHint := kBooleanHint;
  end;
end;

{ delete }
procedure TBytecodeGenerator.VisitDelete(Node: TUnaryOperation);

  { with the key in the accumulator }
  procedure DeleteFrom(Obj: TRegister);
  begin
    if LanguageMode = TLanguageMode.kSloppy then
      Emit(TBytecode.kDeletePropertySloppy, [Obj])
    else
      Emit(TBytecode.kDeletePropertyStrict, [Obj]);
  end;

  { delete a?.b }
  procedure DeleteInChain(Prop: TProperty);
  var
    Previous: TBytecodeLabels;
    Done: TBytecodeLabel;
    Obj: TRegister;
    Saved: QWord;
  begin
    { what is checked behind ?. may never be reached, so forget it afterwards }
    Done := TBytecodeLabel.Create;
    Previous := FNullLabels;
    FNullLabels := TBytecodeLabels.Create;
    Saved := FHoleChecks;
    VisitForAccumulatorValue(Prop.Obj);
    if Prop.IsOptionalChainLink then
      Jump(FNullLabels.New, TBytecode.kJumpIfUndefinedOrNull);
    Obj := NewRegister;
    StoreRegister(Obj);
    if Prop.IsOptionalChainLink then
      VisitForAccumulatorValueInBranch(Prop.Key)
    else
      VisitForAccumulatorValue(Prop.Key);
    DeleteFrom(Obj);
    Jump(Done);
    Bind(FNullLabels);
    { nothing was there to be deleted }
    LoadTrue;
    Bind(Done);
    FHoleChecks := Saved;
    FNullLabels := Previous;
  end;

var
  Target: TExpression;
  Prop: TProperty;
  Reg: TRegister;
begin
  Target := Node.Expression;
  if Target.IsProperty then
  begin
    Prop := TProperty(Target);
    { delete super.x is always an error }
    if Prop.IsSuperAccess then
    begin
      VisitForEffect(Prop.Key);
      CallRuntime(TRuntime.kThrowUnsupportedSuperError);
    end
    else
    begin
      Reg := VisitForRegisterValue(Prop.Obj);
      VisitForAccumulatorValue(Prop.Key);
      DeleteFrom(Reg);
    end;
  end
  { a variable }
  else if (Target.NodeType = TNodeType.kOptionalChain) and TOptionalChain(Target).Expression.IsProperty then
    DeleteInChain(TProperty(TOptionalChain(Target).Expression))
  else if Target.IsVariableProxy and not TVariableProxy(Target).IsNewTarget then
    case TVariableProxy(Target).Variable.Location of
      TVariableLocation.UNALLOCATED, TVariableLocation.LOOKUP:
        begin
          { it may be a property of the global object or of the one of a with }
          Reg := NewRegister;
          LoadString(TVariableProxy(Target).Variable.Name);
          StoreRegister(Reg);
          CallRuntime(TRuntime.kDeleteLookupSlot, Reg);
        end;
    else
      { one that was declared stays }
      LoadFalse;
    end
  else
  begin
    { something else: computed, and always true }
    VisitForEffect(Target);
    LoadTrue;
  end;
end;

{ !, typeof, void, delete, +, -, ~ }
procedure TBytecodeGenerator.VisitUnaryOperation(Node: TUnaryOperation);
begin
  case Node.Op of
    TToken.kNot: VisitNot(Node);
    TToken.kTypeOf:
      begin
        VisitForTypeOfValue(Node.Expression);
        Emit(TBytecode.kTypeOf, [NewSlot(TFeedbackSlotKind.kTypeOf)]);
        FResult.TypeHint := kInternalizedStringHint;
      end;
    TToken.kVoid:
      begin
        VisitForEffect(Node.Expression);
        LoadUndefined;
      end;
    TToken.kDelete: VisitDelete(Node);
  else
    VisitForAccumulatorValue(Node.Expression);
    SetExpressionPosition(Node.Position);
    UnaryOperation(Node.Op, NewSlot(TFeedbackSlotKind.kBinaryOp));
  end;
end;

{ a comparison with null or undefined. In a condition it is part of the jump }
procedure TBytecodeGenerator.BuildCompareNil(Op: TToken; Value: TNilValue);
begin
  if FResult.Kind <> TResultKind.kTest then
  begin
    CompareNil(Op, Value);
    Exit;
  end;
  case FResult.Fallthrough of
    TTestFallthrough.kThen: JumpIfNotNil(FResult.ElseLabels.New, Op, Value);
    TTestFallthrough.kElse: JumpIfNil(FResult.ThenLabels.New, Op, Value);
    TTestFallthrough.kNone:
      begin
        JumpIfNil(FResult.ThenLabels.New, Op, Value);
        Jump(FResult.ElseLabels.New);
      end;
  end;
  FResult.IsConsumed := True;
end;

{ typeof x == "number", and what shorter scripts have for typeof x == "undefined": typeof x > "u" }
function IsTypeofCompare(Node: TCompareOperation; Strings: TAstValueFactory; out Value: TExpression;
  out Flag: TTypeOfFlag; out IsNegated: Boolean): Boolean;
const
  kNames: array[TTypeOfFlag.kNumber..TTypeOfFlag.kObject] of TAstString = (TAstString.kNumberString,
    TAstString.kStringString, TAstString.kSymbolString, TAstString.kBooleanString, TAstString.kBigintString,
    TAstString.kUndefinedString, TAstString.kFunctionString, TAstString.kObjectString);

  { one side is typeof, the other a string }
  function Check(TypeOf, Text: TExpression; Greater, Less: TToken): Boolean;
  var
    Name: TAstRawString;
    Candidate: TTypeOfFlag;
  begin
    Result := False;
    if (TypeOf.NodeType <> TNodeType.kUnaryOperation) or (TUnaryOperation(TypeOf).Op <> TToken.kTypeOf) or
      not Text.IsStringLiteral then
      Exit;
    Value := TUnaryOperation(TypeOf).Expression;
    Name := TLiteral(Text).AsRawString;
    if IsEqualityOp(Node.Op) then
    begin
      { an unknown name is never equal, but typeof is still computed }
      Flag := TTypeOfFlag.kOther;
      for Candidate := Low(kNames) to High(kNames) do
        if Name = Strings[kNames[Candidate]] then
          Flag := Candidate;
      Exit(True);
    end;
    { only "u", as undefined is the only name that comes behind it }
    if (Name.Length <> 1) or (Name.FirstCharacter <> 'u') then
      Exit;
    Flag := TTypeOfFlag.kUndefined;
    IsNegated := Node.Op = Less;
    Result := IsNegated or (Node.Op = Greater);
  end;

begin
  Value := nil;
  Flag := TTypeOfFlag.kOther;
  IsNegated := False;
  Result := Check(Node.Left, Node.Right, TToken.kGreaterThan, TToken.kLessThan) or
    Check(Node.Right, Node.Left, TToken.kLessThan, TToken.kGreaterThan);
end;

{ ==, <, in, instanceof and the like. The usual ones have shorter bytecode }
procedure TBytecodeGenerator.VisitCompareOperation(Node: TCompareOperation);
var
  Value: TExpression;
  Literal: TLiteral;
  Flag: TTypeOfFlag;
  IsNegated: Boolean;
  Reg: TRegister;
  Slot: LongInt;
begin
  if IsTypeofCompare(Node, FStrings, Value, Flag, IsNegated) then
  begin
    VisitForTypeOfValue(Value);
    SetExpressionPosition(Node.Position);
    if Flag = TTypeOfFlag.kOther then
      LoadFalse
    else
    begin
      Emit(TBytecode.kTestTypeOf, [Ord(Flag)]);
      if IsNegated then
        if FResult.Kind = TResultKind.kTest then
          InvertTest(FResult^)
        else
          LogicalNot(TToBooleanMode.kAlreadyBoolean);
    end;
  end
  { x === true }
  else if Node.IsLiteralStrictCompareBoolean(Value, Literal) then
  begin
    VisitForAccumulatorValue(Value);
    SetExpressionPosition(Node.Position);
    Reg := NewRegister;
    StoreRegister(Reg);
    { it has to be the very same object }
    if Literal.BooleanValue then
      LoadTrue
    else
      LoadFalse;
    CompareReference(Reg);
  end
  else if Node.IsLiteralCompareUndefined(Value) then
  begin
    VisitForAccumulatorValue(Value);
    SetExpressionPosition(Node.Position);
    BuildCompareNil(Node.Op, TNilValue.kUndefinedValue);
  end
  else if Node.IsLiteralCompareNull(Value) then
  begin
    VisitForAccumulatorValue(Value);
    SetExpressionPosition(Node.Position);
    BuildCompareNil(Node.Op, TNilValue.kNullValue);
  end
  else if Node.IsLiteralCompareEqualVariable(Value, Literal) and TVariableProxy(Value).IsResolved and
    TVariableProxy(Value).Variable.IsStackLocal and
    (Optimizer.GetTypeHint(TVariableProxy(Value).Variable.Index) = kInternalizedStringHint) then
  begin
    { of these there is only one with the same characters }
    LoadString(Literal.AsRawString);
    CompareReference(TVariableProxy(Value).Variable.Index);
  end
  else
  begin
    { #name in obj }
    if (Node.Op = TToken.kIn) and Node.Left.IsPrivateName and
      IsPrivateMethodOrAccessorVariableMode(TVariableProxy(Node.Left).Variable.Mode) then
    begin
      BuildPrivateMethodIn(TVariableProxy(Node.Left).Variable, Node.Right);
      Exit;
    end;
    { any other }
    Reg := VisitForRegisterValue(Node.Left);
    VisitForAccumulatorValue(Node.Right);
    SetExpressionPosition(Node.Position);
    Slot := 0;
    if Node.Op = TToken.kIn then
      Slot := NewSlot(TFeedbackSlotKind.kHasKeyed)
    else if Node.Op = TToken.kInstanceOf then
      Slot := NewSlot(TFeedbackSlotKind.kInstanceOf);
    CompareOperation(Node.Op, Reg, Slot);
  end;
  FResult.TypeHint := kBooleanHint;
end;

{ + - * / and the like }
procedure TBytecodeGenerator.VisitArithmetic(Node: TBinaryOperation);
const
  kLeftIsStringConstant = 0;
  kRightIsStringConstant = 1;
var
  Slot, Variant_, Number: LongInt;
  Other: TExpression;
  LeftHint, RightHint: TTypeHint;
  Left: TRegister;
begin
  { "a" + i as the name of a property will come again }
  Variant_ := -1;
  if (Node.Op = TToken.kAdd) and (FResult.Kind = TResultKind.kValueAsPropertyKey) then
    if Node.Left.IsStringLiteral then
      Variant_ := kLeftIsStringConstant
    else if Node.Right.IsStringLiteral then
      Variant_ := kRightIsStringConstant;
  if Variant_ >= 0 then
    Slot := NewSlot(TFeedbackSlotKind.kStringAddAndInternalize)
  else
    Slot := NewSlot(TFeedbackSlotKind.kBinaryOp);

  { one side is a small number, which is part of the bytecode }
  if Node.IsSmiLiteralOperation(Other, Number) then
  begin
    LeftHint := VisitForAccumulatorValue(Other);
    SetExpressionPosition(Node.Position);
    BinaryOperationSmi(Node.Op, Number, Slot);
    if (Node.Op = TToken.kAdd) and IsString(LeftHint) then
      FResult.TypeHint := kStringHint;
    Exit;
  end;
  LeftHint := VisitForAccumulatorValue(Node.Left);
  Left := NewRegister;
  StoreRegister(Left);
  RightHint := VisitForAccumulatorValue(Node.Right);
  { a string and anything give a string }
  if (Node.Op = TToken.kAdd) and (IsString(LeftHint) or IsString(RightHint)) then
    FResult.TypeHint := kStringHint;
  SetExpressionPosition(Node.Position);
  if Variant_ >= 0 then
    Emit(TBytecode.kAdd_StringConstant_Internalize, [Left, Slot, Variant_])
  else
    BinaryOperation(Node.Op, Left, Slot);
end;

{ a + b + c + d, which the parser has put together }
procedure TBytecodeGenerator.VisitNaryArithmetic(Node: TNaryOperation);
var
  Hint: TTypeHint;
  I: LongInt;
  Mark, Left: TRegister;
begin
  Hint := VisitForAccumulatorValue(Node.First);
  for I := 0 to Node.Subsequent.Count - 1 do
  begin
    Mark := Allocator.Next;
    if Node.Subsequent[I].Expression.IsSmiLiteral then
    begin
      SetExpressionPosition(Node.Subsequent[I].OpPosition);
      BinaryOperationSmi(Node.Op, TLiteral(Node.Subsequent[I].Expression).SmiValue,
        NewSlot(TFeedbackSlotKind.kBinaryOp));
    end
    else
    begin
      Left := NewRegister;
      StoreRegister(Left);
      if IsString(VisitForAccumulatorValue(Node.Subsequent[I].Expression)) then
        Hint := kStringHint;
      SetExpressionPosition(Node.Subsequent[I].OpPosition);
      BinaryOperation(Node.Op, Left, NewSlot(TFeedbackSlotKind.kBinaryOp));
    end;
    Allocator.ReleaseRegisters(Mark);
  end;
  if IsString(Hint) and (Node.Op = TToken.kAdd) then
    FResult.TypeHint := kStringHint;
end;

{ the comma, the logical operators, and arithmetic }
procedure TBytecodeGenerator.VisitBinaryOperation(Node: TBinaryOperation);
var
  Others: TZoneList<TNaryOperationEntry>;
begin
  case Node.Op of
    TToken.kComma:
      begin
        { only the right side counts }
        VisitForEffect(Node.Left);
        SetStatementPosition(Node.Right.Position);
        Visit(Node.Right);
      end;
    { one operand behind the other is a list of many here }
    TToken.kOr, TToken.kAnd, TToken.kNullish:
      begin
        Others.Clear;
        VisitLogical(Node.Op, Node.Left, Others, Node.Right);
      end;
  else
    VisitArithmetic(Node);
  end;
end;

{ the same for more than two operands }
procedure TBytecodeGenerator.VisitNaryOperation(Node: TNaryOperation);
var
  I: LongInt;
begin
  case Node.Op of
    TToken.kComma:
      begin
        VisitForEffect(Node.First);
        for I := 0 to Node.Subsequent.Count - 2 do
        begin
          SetStatementPosition(Node.Subsequent[I].Expression.Position);
          VisitForEffect(Node.Subsequent[I].Expression);
        end;
        I := Node.Subsequent.Count - 1;
        SetStatementPosition(Node.Subsequent[I].Expression.Position);
        Visit(Node.Subsequent[I].Expression);
      end;
    TToken.kOr, TToken.kAnd, TToken.kNullish: VisitLogical(Node.Op, Node.First, Node.Subsequent, nil);
  else
    VisitNaryArithmetic(Node);
  end;
end;

{ one operand of && || ?? in a condition: jumps as soon as the result is known }
procedure TBytecodeGenerator.VisitLogicalTestPart(Op: TToken; Node: TExpression; ThenLabels,
  ElseLabels: TBytecodeLabels);
var
  Next: TBytecodeLabels;
begin
  Next := TBytecodeLabels.Create;
  case Op of
    TToken.kOr: VisitForTest(Node, ThenLabels, Next, TTestFallthrough.kElse);
    TToken.kAnd: VisitForTest(Node, Next, ElseLabels, TTestFallthrough.kThen);
  else
    VisitForNullishTest(Node, ThenLabels, Next, ElseLabels);
  end;
  Bind(Next);
end;

{ one operand of && || ?? where the value is wanted. True if those behind it can never be
  reached }
function TBytecodeGenerator.VisitLogicalPart(Op: TToken; Node: TExpression; EndLabels: TBytecodeLabels): Boolean;
var
  IsSkipped: Boolean;
  Mode: TToBooleanMode;
  IsNil: TBytecodeLabel;
begin
  { constants are known now }
  case Op of
    TToken.kOr:
      begin
        Result := Node.ToBooleanIsTrue;
        IsSkipped := Node.ToBooleanIsFalse;
      end;
    TToken.kAnd:
      begin
        Result := Node.ToBooleanIsFalse;
        IsSkipped := Node.ToBooleanIsTrue;
      end;
  else
    Result := Node.IsLiteralButNotNullOrUndefined;
    IsSkipped := Node.IsNullOrUndefinedLiteral;
  end;
  { it can never be the result }
  if IsSkipped and not Result then
    Exit;
  Mode := ModeOf(VisitForAccumulatorValue(Node));
  if Result then
    Bind(EndLabels)
  else
    case Op of
      TToken.kOr: JumpIfTrue(Mode, EndLabels.New);
      TToken.kAnd: JumpIfFalse(Mode, EndLabels.New);
    else
      IsNil := TBytecodeLabel.Create;
      Jump(IsNil, TBytecode.kJumpIfUndefinedOrNull);
      Jump(EndLabels.New);
      Bind(IsNil);
    end;
end;

{ all three operators, with two operands or with more }
procedure TBytecodeGenerator.VisitLogical(Op: TToken; First: TExpression;
  const Others: TZoneList<TNaryOperationEntry>; Second: TExpression);

  { is it known before it is computed? }
  function IsKnownInTest: Boolean;
  begin
    Result := True;
    case Op of
      TToken.kOr:
        if First.ToBooleanIsTrue then
          Jump(FResult.ThenLabels.New)
        else if (Second <> nil) and First.ToBooleanIsFalse and Second.ToBooleanIsFalse then
          Jump(FResult.ElseLabels.New)
        else
          Result := False;
      TToken.kAnd:
        if First.ToBooleanIsFalse then
          Jump(FResult.ElseLabels.New)
        else if (Second <> nil) and First.ToBooleanIsTrue and Second.ToBooleanIsTrue then
          Jump(FResult.ThenLabels.New)
        else
          Result := False;
    else
      if First.IsLiteralButNotNullOrUndefined and First.ToBooleanIsTrue then
        Jump(FResult.ThenLabels.New)
      else if (Second <> nil) and First.IsNullOrUndefinedLiteral and Second.IsNullOrUndefinedLiteral then
        Jump(FResult.ElseLabels.New)
      else
        Result := False;
    end;
  end;

var
  I: LongInt;
  Last: TExpression;
  EndLabels, ThenLabels, ElseLabels: TBytecodeLabels;
  Fallthrough: TTestFallthrough;
  Saved: QWord;
begin
  { the last operand decides if no other has }
  Last := Second;
  if Last = nil then
    Last := Others[Others.Count - 1].Expression;
  if FResult.Kind = TResultKind.kTest then
  begin
    if not IsKnownInTest then
    begin
      ThenLabels := FResult.ThenLabels;
      ElseLabels := FResult.ElseLabels;
      Fallthrough := FResult.Fallthrough;
      VisitLogicalTestPart(Op, First, ThenLabels, ElseLabels);
      { only the first is always computed, so forget what the others have checked }
      Saved := FHoleChecks;
      for I := 0 to Others.Count - 2 do
        VisitLogicalTestPart(Op, Others[I].Expression, ThenLabels, ElseLabels);
      VisitForTest(Last, ThenLabels, ElseLabels, Fallthrough);
      FHoleChecks := Saved;
    end;
    FResult.IsConsumed := True;
    Exit;
  { the value is wanted }
  end;
  EndLabels := TBytecodeLabels.Create;
  if VisitLogicalPart(Op, First, EndLabels) then
    Exit;
  Saved := FHoleChecks;
  for I := 0 to Others.Count - 2 do
    if VisitLogicalPart(Op, Others[I].Expression, EndLabels) then
    begin
      FHoleChecks := Saved;
      Exit;
    end;
  { the last one is the result if no other was }
  VisitForAccumulatorValue(Last);
  FHoleChecks := Saved;
  Bind(EndLabels);
end;

{ a ? b : c }
procedure TBytecodeGenerator.VisitConditional(Node: TConditional);
var
  ThenLabels, ElseLabels, EndLabels: TBytecodeLabels;
  Saved, Merged: QWord;
begin
  { the condition is a constant }
  if Node.Condition.ToBooleanIsTrue then
    VisitForAccumulatorValue(Node.ThenExpression)
  else if Node.Condition.ToBooleanIsFalse then
    VisitForAccumulatorValue(Node.ElseExpression)
  else
  begin
    ThenLabels := TBytecodeLabels.Create;
    ElseLabels := TBytecodeLabels.Create;
    EndLabels := TBytecodeLabels.Create;
    VisitForTest(Node.Condition, ThenLabels, ElseLabels, TTestFallthrough.kThen);
    Bind(ThenLabels);
    Saved := FHoleChecks;
    VisitForAccumulatorValue(Node.ThenExpression);
    Merged := FHoleChecks;
    { each way only knows of its own checks }
    FHoleChecks := Saved;
    Jump(EndLabels.New);
    Bind(ElseLabels);
    VisitForAccumulatorValue(Node.ElseExpression);
    { behind both only what both have checked is sure }
    FHoleChecks := FHoleChecks and Merged;
    Bind(EndLabels);
  end;
end;

{ a ? b : c ? d : e and so on, without going deeper each time }
procedure TBytecodeGenerator.VisitConditionalChain(Node: TConditionalChain);
var
  EndLabels, ThenLabels, ElseLabels: TBytecodeLabels;
  I: LongInt;
  Saved, Merged: QWord;
  IsElseReached: Boolean;
begin
  EndLabels := TBytecodeLabels.Create;
  Merged := kNoHoleChecks;
  IsElseReached := True;
  for I := 0 to Node.Entries.Count - 1 do
    if Node.Entries[I].Condition.ToBooleanIsTrue then
    begin
      { nothing behind this one can be reached }
      IsElseReached := False;
      VisitForAccumulatorValue(Node.Entries[I].ThenExpression);
      Merged := Merged and FHoleChecks;
      Break;
    end
    else if Node.Entries[I].Condition.ToBooleanIsFalse then
      Merged := Merged and FHoleChecks
    else
    begin
      ThenLabels := TBytecodeLabels.Create;
      ElseLabels := TBytecodeLabels.Create;
      VisitForTest(Node.Entries[I].Condition, ThenLabels, ElseLabels, TTestFallthrough.kThen);
      Saved := FHoleChecks;
      Bind(ThenLabels);
      VisitForAccumulatorValue(Node.Entries[I].ThenExpression);
      { what the condition checked is in both }
      Merged := Merged and FHoleChecks and Saved;
      FHoleChecks := Saved;
      Jump(EndLabels.New);
      Bind(ElseLabels);
    end;
  if IsElseReached then
    VisitForAccumulatorValue(Node.ElseExpression);
  FHoleChecks := Merged;
  Bind(EndLabels);
end;
