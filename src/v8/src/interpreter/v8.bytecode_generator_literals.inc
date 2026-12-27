{ functions, classes, objects, arrays and other literals. A part of v8.bytecode_generator }

const
  { how a property gets its value }
  kSetFunctionName = 1;
  kNoPropertyAttributes = 0;

{ functions in brackets are likely to be called at once, so they are compiled at once }
procedure TBytecodeGenerator.AddToEagerFunctions(Literal: TFunctionLiteral);
begin
  if Literal.ShouldEagerCompile then
    FEagerFunctions.Add(Literal);
end;

{ a function that is made each time it is reached }
procedure TBytecodeGenerator.VisitFunctionLiteral(Node: TFunctionLiteral);
var
  Entry, Flags: LongInt;
begin
  Flags := 0;
  if Node.Pretenure then
    { made to stay: straight to the old part of the memory, in V8 }
    Flags := kPretenured
  else if FClosureScope.IsFunctionScope then
    Flags := kFastNewClosure;
  Entry := Constants.InsertNewNode(TConstantKind.kFunction, Node);
  Emit(TBytecode.kCreateClosure, [Entry, NewClosureSlot(Node), Flags]);
  AddToEagerFunctions(Node);
end;

{ the getter or setter, or null }
procedure TBytecodeGenerator.VisitLiteralAccessor(Prop: TLiteralProperty; Target: TRegister);
begin
  if Prop <> nil then
    VisitForRegisterValue(Prop.Value, Target)
  else
  begin
    Emit(TBytecode.kLdaNull);
    StoreRegister(Target);
  end;
end;

{ the name of a property, computed if need be }
procedure TBytecodeGenerator.BuildLoadPropertyKey(Prop: TLiteralProperty; Target: TRegister);
begin
  if Prop.Key.IsStringLiteral then
    LoadString(TLiteral(Prop.Key).AsRawString)
  else
  begin
    VisitForAccumulatorValue(Prop.Key);
    Emit(TBytecode.kToName);
  end;
  StoreRegister(Target);
end;

{ --- classes --- }

{ a class. Its scope has the name of the class and the private names }
procedure TBytecodeGenerator.VisitClassLiteral(Node: TClassLiteral; Name: TRegister);
var
  Outer: TScope;
  Info: TBytecodeSourceInfo;
  HasInfo: Boolean;
begin
  Outer := FCurrentScope;
  FCurrentScope := Node.Scope;
  if Node.Scope.NeedsContext then
  begin
    { making the context is not what the position is of }
    HasInfo := PopPosition(Node.Scope.StartPosition, Info);
    BuildNewLocalBlockContext(Node.Scope);
    EnterContext(Node.Scope);
    if HasInfo then
      PushPosition(Info);
    BuildClassLiteral(Node, Name);
    LeaveContext;
  end
  else
    BuildClassLiteral(Node, Name);
  FCurrentScope := Outer;
end;

{ makes the private names and methods, and collects the accessors in pairs }
procedure TBytecodeGenerator.BuildPrivateMembers(Node: TClassLiteral;
  var Accessors: TAccessorTable<TClassLiteralProperty>);
var
  I: LongInt;
  Prop: TClassLiteralProperty;
  Mark, Name: TRegister;
begin
  for I := 0 to Node.PrivateMembers.Count - 1 do
  begin
    Prop := Node.PrivateMembers[I];
    Mark := Allocator.Next;
    case Prop.Kind of
      { a private field is a property with a symbol that nobody else can get at }
      TClassLiteralPropertyKind.FIELD:
        begin
          Name := NewRegister;
          VisitForRegisterValue(Prop.Key, Name);
          LoadString(TLiteral(Prop.Key).AsRawString);
          StoreRegister(Name);
          CallRuntime(TRuntime.kCreatePrivateNameSymbol, Name);
          BuildVariableAssignment(Prop.PrivateNameVariable, TToken.kInit, THoleCheckMode.kElided);
        end;
      { a private method is only a function in a variable }
      TClassLiteralPropertyKind.METHOD:
        begin
          VisitForAccumulatorValue(Prop.Value);
          BuildVariableAssignment(Prop.PrivateNameVariable, TToken.kInit, THoleCheckMode.kElided);
        end;
      { a getter and a setter of the same name are one variable }
      TClassLiteralPropertyKind.GETTER: Accessors.LookupOrInsert(TLiteral(Prop.Key)).Getter := Prop;
      TClassLiteralPropertyKind.SETTER: Accessors.LookupOrInsert(TLiteral(Prop.Key)).Setter := Prop;
    end;
    Allocator.ReleaseRegisters(Mark);
  end;
end;

{ the runtime makes the class from the constructor, the parent, and a list of names and
  functions }
procedure TBytecodeGenerator.BuildClassLiteral(Node: TClassLiteral; Name: TRegister);
var
  Entry, I, Slot: LongInt;
  Constructor_, Brand, Mark, Boilerplate, ConstructorArgument, SuperClass, Key, Initializer: TRegister;
  Accessors: TAccessorTable<TClassLiteralProperty>;
  Arguments: TRegisterList;
  Prop, Getter, Setter: TClassLiteralProperty;
  Done: TBytecodeLabel;
begin
  Entry := Constants.InsertNewNode(TConstantKind.kClassBoilerplate, Node);
  VisitDeclarations(Node.Scope);
  Constructor_ := NewRegister;
  { the mark that objects with private methods get }
  if Node.Scope.Brand <> nil then
  begin
    Brand := NewRegister;
    if Node.Scope.ClassVariable <> nil then
      LoadString(Node.Scope.ClassVariable.Name)
    else
      LoadString(FStrings[TAstString.kAnonymousString]);
    StoreRegister(Brand);
    CallRuntime(TRuntime.kCreatePrivateBrandSymbol, Brand);
    Allocator.ReleaseRegister(Brand);
    BuildVariableAssignment(Node.Scope.Brand, TToken.kInit, THoleCheckMode.kElided);
  end;
  Accessors.Init;
  BuildPrivateMembers(Node, Accessors);

  Mark := Allocator.Next;
  Arguments := Allocator.NewGrowableRegisterList;
  Boilerplate := Allocator.GrowRegisterList(Arguments);
  ConstructorArgument := Allocator.GrowRegisterList(Arguments);
  SuperClass := Allocator.GrowRegisterList(Arguments);
  { the hole: no parent at all, unlike extends null }
  if Node.Extends = nil then
    LoadTheHole
  else
    VisitForAccumulatorValue(Node.Extends);
  StoreRegister(SuperClass);
  VisitFunctionLiteral(Node.ConstructorFunction);
  StoreRegister(Constructor_);
  MoveRegister(Constructor_, ConstructorArgument);
  LoadConstant(Entry);
  StoreRegister(Boilerplate);
  { in the order they are written, as names can be computed }
  for I := 0 to Node.PublicMembers.Count - 1 do
  begin
    Prop := Node.PublicMembers[I];
    if Prop.IsComputedName then
    begin
      Key := Allocator.GrowRegisterList(Arguments);
      SetStatementPosition(Prop.Key.Position);
      BuildLoadPropertyKey(Prop, Key);
      if Prop.IsStatic then
      begin
        { static ["prototype"] is only known now }
        Done := TBytecodeLabel.Create;
        LoadString(FStrings[TAstString.kPrototypeString]);
        CompareOperation(TToken.kEqStrict, Key);
        JumpIfFalse(TToBooleanMode.kAlreadyBoolean, Done);
        CallRuntime(TRuntime.kThrowStaticPrototypeError);
        Bind(Done);
      end;
      if Prop.Kind = TClassLiteralPropertyKind.FIELD then
      begin
        { the name of a field is computed once, but used for each object }
        LoadRegister(Key);
        BuildVariableAssignment(Prop.ComputedNameVariable, TToken.kInit, THoleCheckMode.kElided);
      end;
    end;
    { fields are made by the functions that initialize }
    if Prop.Kind <> TClassLiteralPropertyKind.FIELD then
      VisitForRegisterValue(Prop.Value, Allocator.GrowRegisterList(Arguments));
  end;
  CallRuntime(TRuntime.kDefineClass, Arguments);
  Allocator.ReleaseRegisters(Mark);

  { the prototype is in the accumulator }
  if Node.HomeObject <> nil then
    BuildVariableAssignment(Node.HomeObject, TToken.kInit, THoleCheckMode.kElided);
  if Node.StaticHomeObject <> nil then
  begin
    LoadRegister(Constructor_);
    BuildVariableAssignment(Node.StaticHomeObject, TToken.kInit, THoleCheckMode.kElided);
  end;
  { the name of the class within the class }
  if (Node.Scope.ClassVariable <> nil) and Node.Scope.ClassVariable.IsUsed then
  begin
    LoadRegister(Constructor_);
    BuildVariableAssignment(Node.Scope.ClassVariable, TToken.kInit, THoleCheckMode.kElided);
  end;

  { private accessors }
  for I := 0 to Accessors.Items.Count - 1 do
  begin
    Mark := Allocator.Next;
    Arguments := NewRegisterList(2);
    Getter := Accessors.Items[I].Getter;
    Setter := Accessors.Items[I].Setter;
    VisitLiteralAccessor(Getter, Arguments[0]);
    VisitLiteralAccessor(Setter, Arguments[1]);
    CallRuntime(TRuntime.kCreatePrivateAccessors, Arguments);
    if Getter = nil then
      Getter := Setter;
    BuildVariableAssignment(Getter.PrivateNameVariable, TToken.kInit, THoleCheckMode.kElided);
    Allocator.ReleaseRegisters(Mark);
  end;

  { the function that makes the fields hangs on the constructor, under a symbol }
  if Node.InstanceMembersInitializerFunction <> nil then
  begin
    VisitForAccumulatorValue(Node.InstanceMembersInitializerFunction);
    Slot := NewStoreSlot;
    Emit(TBytecode.kSetNamedProperty, [Constructor_, Constants.InsertSingleton(TConstantKind.kClassFieldsSymbol),
      Slot]);
    LoadRegister(Constructor_);
  end;

  { static fields and blocks run now, with the class as this }
  if Node.StaticInitializer <> nil then
  begin
    Mark := Allocator.Next;
    if Name <> kInvalidRegister then
    begin
      { static parts can already ask for the name }
      Arguments := NewRegisterList(2);
      MoveRegister(Constructor_, Arguments[0]);
      MoveRegister(Name, Arguments[1]);
      CallRuntime(TRuntime.kSetFunctionName, Arguments);
      Allocator.ReleaseRegisters(Mark);
    end;
    Arguments := NewRegisterList(1);
    Initializer := VisitForRegisterValue(Node.StaticInitializer);
    MoveRegister(Constructor_, Arguments[0]);
    CallProperty(Initializer, Arguments, NewSlot(TFeedbackSlotKind.kCall));
    Allocator.ReleaseRegisters(Mark);
  end;
  LoadRegister(Constructor_);
end;

{ one field, in the function that makes the fields. this is the object or the class }
procedure TBytecodeGenerator.BuildClassProperty(Prop: TClassLiteralProperty);
var
  Mark, Key: TRegister;
  IsNamedStore: Boolean;
  Flags: LongInt;
begin
  Mark := Allocator.Next;
  { a.name = value }
  SetExpressionPosition(Prop.Key.Position);
  IsNamedStore := Prop.Key.IsPropertyName and not Prop.IsComputedName and not Prop.IsPrivate;
  Key := kInvalidRegister;
  if not IsNamedStore then
  begin
    Key := NewRegister;
    { the name is in a variable since the class was made }
    if Prop.IsComputedName or Prop.IsPrivate then
    begin
      if Prop.IsComputedName then
        BuildVariableLoad(Prop.ComputedNameVariable, THoleCheckMode.kElided)
      else
        BuildVariableLoad(Prop.PrivateNameVariable, THoleCheckMode.kElided);
      StoreRegister(Key);
    end
    else
      VisitForRegisterValue(Prop.Key, Key);
  end;
  { the value }
  SetStatementPosition(Prop.Value.Position);
  if IsNamedStore then
  begin
    VisitForAccumulatorValue(Prop.Value);
    EmitNamed(TBytecode.kDefineNamedOwnProperty, kReceiverRegister, TLiteral(Prop.Key).AsRawString,
      NewSlot(TFeedbackSlotKind.kDefineNamedOwn));
  end
  else
  begin
    Flags := 0;
    { a class with static parts must know its name before they run }
    if Prop.NeedsSetFunctionName and Prop.Value.IsClassLiteral and
      (TClassLiteral(Prop.Value).StaticInitializer <> nil) then
      VisitClassLiteral(TClassLiteral(Prop.Value), Key)
    else
    begin
      VisitForAccumulatorValue(Prop.Value);
      if Prop.NeedsSetFunctionName then
        Flags := kSetFunctionName;
    end;
    Emit(TBytecode.kDefineKeyedOwnProperty, [kReceiverRegister, Key, Flags,
      NewSlot(TFeedbackSlotKind.kDefineKeyedOwn)]);
  end;
  Allocator.ReleaseRegisters(Mark);
end;

{ puts the mark of the class on an object, for its private methods }
procedure TBytecodeGenerator.BuildPrivateBrandInitialization(Receiver: TRegister; Brand: TVariable);
var
  Context, Reg: TRegister;
  Depth, Slot: LongInt;
  Arguments: TRegisterList;
begin
  BuildVariableLoad(Brand, THoleCheckMode.kElided);
  FindContext(Brand.Scope, Context, Depth);
  if Depth = 0 then
  begin
    Reg := NewRegister;
    Slot := NewSlot(TFeedbackSlotKind.kDefineKeyedOwn);
    StoreRegister(Reg);
    { with the context as its value, the class can be found again }
    LoadRegister(Context);
    Emit(TBytecode.kDefineKeyedOwnProperty, [Receiver, Reg, 0, Slot]);
  end
  { the class is not the one directly around: the runtime goes there }
  else
  begin
    Arguments := NewRegisterList(4);
    StoreRegister(Arguments[1]);
    MoveRegister(Receiver, Arguments[0]);
    MoveRegister(FContext.Reg, Arguments[2]);
    LoadSmi(Depth);
    StoreRegister(Arguments[3]);
    CallRuntime(TRuntime.kAddPrivateBrand, Arguments);
  end;
end;

{ calls the function that makes the fields, if the class has one }
procedure TBytecodeGenerator.BuildInstanceMemberInitialization(Constructor_, Instance: TRegister);
var
  Arguments: TRegisterList;
  Initializer: TRegister;
  Slot: LongInt;
  Done: TBytecodeLabel;
begin
  Arguments := NewRegisterList(1);
  Initializer := NewRegister;
  Slot := NewSlot(TFeedbackSlotKind.kLoadProperty);
  Done := TBytecodeLabel.Create;
  Emit(TBytecode.kGetNamedProperty, [Constructor_, Constants.InsertSingleton(TConstantKind.kClassFieldsSymbol),
    Slot]);
  Jump(Done, TBytecode.kJumpIfUndefined);
  StoreRegister(Initializer);
  MoveRegister(Instance, Arguments[0]);
  CallProperty(Initializer, Arguments, NewSlot(TFeedbackSlotKind.kCall));
  Bind(Done);
end;

{ --- literals --- }

{ a number, a string, true, null and the like }
procedure TBytecodeGenerator.VisitLiteral(Node: TLiteral);
begin
  { nobody wants it }
  if FResult.Kind = TResultKind.kEffect then
    Exit;
  case Node.LiteralType of
    TLiteralType.kSmi: LoadSmi(Node.SmiValue);
    TLiteralType.kHeapNumber: LoadNumber(Node.AsNumber);
    TLiteralType.kUndefined: LoadUndefined;
    TLiteralType.kBoolean:
      begin
        if Node.BooleanValue then
          LoadTrue
        else
          LoadFalse;
        FResult.TypeHint := kBooleanHint;
      end;
    TLiteralType.kNull: Emit(TBytecode.kLdaNull);
    TLiteralType.kTheHole: LoadTheHole;
    TLiteralType.kString:
      begin
        LoadString(Node.AsRawString);
        FResult.TypeHint := kInternalizedStringHint;
      end;
    TLiteralType.kConsString:
      LoadConstant(Constants.InsertNode(TConstantKind.kConsString, Node.AsConsString));
    { the original makes a new one for each that is written }
    TLiteralType.kBigInt: LoadConstant(Constants.InsertNode(TConstantKind.kBigInt, Node));
  end;
end;

{ an object. What is constant comes with a copy of a model; the rest is stored one by
  one }
procedure TBytecodeGenerator.VisitObjectLiteral(Node: TObjectLiteral);
var
  InnerContext, OuterContext, Literal: TRegister;
  IsInside: Boolean;
  Outer: TScope;

  { functions with super are made within the context that has the object }
  procedure SetInside(Value: Boolean);
  begin
    if (Node.HomeObject = nil) or (IsInside = Value) then
      Exit;
    IsInside := Value;
    if Value then
    begin
      LoadRegister(InnerContext);
      Outer := FCurrentScope;
      FCurrentScope := Node.HomeObject.Scope;
      EnterContext(Node.HomeObject.Scope, OuterContext);
    end
    else
    begin
      LeaveContext;
      FCurrentScope := Outer;
    end;
  end;

  { __proto__: value }
  procedure SetPrototype(Prop: TObjectLiteralProperty);
  var
    Arguments: TRegisterList;
  begin
    { the model has it already }
    if Prop.IsNullPrototype then
      Exit;
    Arguments := NewRegisterList(2);
    MoveRegister(Literal, Arguments[0]);
    SetInside(False);
    SetExpressionPosition(Prop.Value.Position);
    VisitForRegisterValue(Prop.Value, Arguments[1]);
    CallRuntime(TRuntime.kInternalSetPrototype, Arguments);
  end;

  { one before the first name that is computed }
  procedure DefineWithKnownName(Prop: TObjectLiteralProperty);
  var
    Key: TRegister;
  begin
    Key := kInvalidRegister;
    if not Prop.Key.IsStringLiteral then
    begin
      Key := NewRegister;
      SetExpressionPosition(Prop.Key.Position);
      VisitForRegisterValue(Prop.Key, Key);
    end;
    SetInside(Prop.Value.IsConciseMethodDefinition);
    SetExpressionPosition(Prop.Value.Position);
    if not Prop.EmitStore then
    begin
      VisitForEffect(Prop.Value);
      Exit;
    end;
    VisitForAccumulatorValue(Prop.Value);
    if Prop.Key.IsStringLiteral then
      EmitNamed(TBytecode.kDefineNamedOwnProperty, Literal, TLiteral(Prop.Key).AsRawString,
        NewSlot(TFeedbackSlotKind.kDefineNamedOwn))
    else
      Emit(TBytecode.kDefineKeyedOwnProperty, [Literal, Key, 0, NewSlot(TFeedbackSlotKind.kDefineKeyedOwn)]);
  end;

  { a property that is defined as it comes, with a name that may be computed }
  procedure Define(Prop: TObjectLiteralProperty);
  var
    Key: TRegister;
    Flags: LongInt;
    IsMethod: Boolean;
  begin
    IsMethod := Prop.Value.IsConciseMethodDefinition or Prop.Value.IsAccessorFunctionDefinition;
    if Prop.IsComputedName then
      SetInside(False);
    Key := NewRegister;
    BuildLoadPropertyKey(Prop, Key);
    SetInside(IsMethod);
    SetExpressionPosition(Prop.Value.Position);
    Flags := 0;
    { a class with static parts must know its name before they run }
    if Prop.NeedsSetFunctionName and Prop.Value.IsClassLiteral and
      (TClassLiteral(Prop.Value).StaticInitializer <> nil) then
      VisitClassLiteral(TClassLiteral(Prop.Value), Key)
    else
    begin
      if Prop.NeedsSetFunctionName then
        Flags := kSetFunctionName;
      VisitForAccumulatorValue(Prop.Value);
    end;
    Emit(TBytecode.kDefineKeyedOwnPropertyInLiteral, [Literal, Key, Flags,
      NewSlot(TFeedbackSlotKind.kDefineKeyedOwnPropertyInLiteral)]);
  end;

  { get and set, one by one, as they could be overwritten in between }
  procedure DefineAccessor(Prop: TObjectLiteralProperty);
  var
    Arguments: TRegisterList;
  begin
    if Prop.IsComputedName then
      SetInside(False);
    Arguments := NewRegisterList(4);
    MoveRegister(Literal, Arguments[0]);
    BuildLoadPropertyKey(Prop, Arguments[1]);
    SetInside(True);
    SetExpressionPosition(Prop.Value.Position);
    VisitForRegisterValue(Prop.Value, Arguments[2]);
    LoadSmi(kNoPropertyAttributes);
    StoreRegister(Arguments[3]);
    if Prop.Kind = TObjectLiteralPropertyKind.GETTER then
      CallRuntime(TRuntime.kDefineGetterPropertyUnchecked, Arguments)
    else
      CallRuntime(TRuntime.kDefineSetterPropertyUnchecked, Arguments);
  end;

  { ...value }
  procedure CopyFrom(Prop: TObjectLiteralProperty);
  var
    Arguments: TRegisterList;
  begin
    Arguments := NewRegisterList(2);
    MoveRegister(Literal, Arguments[0]);
    SetExpressionPosition(Prop.Value.Position);
    SetInside(False);
    VisitForRegisterValue(Prop.Value, Arguments[1]);
    CallRuntime(TRuntime.kInlineCopyDataProperties, Arguments);
  end;

var
  Flags, I, K, Entry: LongInt;
  IsClone: Boolean;
  Mark, Source: TRegister;
  Prop: TObjectLiteralProperty;
  Accessors: TAccessorTable<TObjectLiteralProperty>;
  Arguments: TRegisterList;
begin
  Node.InitDepthAndFlags;
  { the empty object }
  if Node.IsEmptyObjectLiteral then
  begin
    Emit(TBytecode.kCreateEmptyObjectLiteral);
    Exit;
  end;
  IsInside := False;
  Outer := nil;
  InnerContext := kInvalidRegister;
  OuterContext := kInvalidRegister;
  { methods with super need a variable with the object }
  if Node.HomeObject <> nil then
  begin
    InnerContext := NewRegister;
    OuterContext := NewRegister;
    BuildNewLocalBlockContext(Node.HomeObject.Scope);
    StoreRegister(InnerContext);
  end;
  Flags := Node.ComputeFlags;
  if Node.IsFastCloningSupported then
    Flags := Flags or kFastCloneSupported;
  Literal := NewRegister;
  I := 0;
  IsClone := Node.Properties[0].Kind = TObjectLiteralPropertyKind.SPREAD;
  if IsClone then
  begin
    { begins with ..., so begin with a copy of that }
    Mark := Allocator.Next;
    Source := VisitForRegisterValue(Node.Properties[0].Value);
    Emit(TBytecode.kCloneObject, [Source, Flags, NewSlot(TFeedbackSlotKind.kCloneObject)]);
    StoreRegister(Literal);
    Allocator.ReleaseRegisters(Mark);
    I := 1;
  end
  else
  begin
    { there is nothing constant in it }
    if Node.BoilerplatePropertyCount = 0 then
      Entry := Constants.InsertSingleton(TConstantKind.kEmptyObjectBoilerplate)
    else
      Entry := Constants.InsertNewNode(TConstantKind.kObjectBoilerplate, Node);
    Emit(TBytecode.kCreateObjectLiteral, [Entry, NewSlot(TFeedbackSlotKind.kLiteral), Flags]);
    StoreRegister(Literal);
  end;

  Accessors.Init;
  while I < Node.Properties.Count do
  begin
    Prop := Node.Properties[I];
    if Prop.IsComputedName then
      Break;
    Inc(I);
    { it is in the model }
    if not IsClone and Prop.IsCompileTimeValue then
      Continue;
    Mark := Allocator.Next;
    case Prop.Kind of
      TObjectLiteralPropertyKind.CONSTANT, TObjectLiteralPropertyKind.MATERIALIZED_LITERAL,
      TObjectLiteralPropertyKind.COMPUTED: DefineWithKnownName(Prop);
      TObjectLiteralPropertyKind.PROTOTYPE: SetPrototype(Prop);
      TObjectLiteralPropertyKind.GETTER:
        if Prop.EmitStore then
          Accessors.LookupOrInsert(TLiteral(Prop.Key)).Getter := Prop;
      TObjectLiteralPropertyKind.SETTER:
        if Prop.EmitStore then
          Accessors.LookupOrInsert(TLiteral(Prop.Key)).Setter := Prop;
    else
      Assert(False);
    end;
    Allocator.ReleaseRegisters(Mark);
  end;

  { accessors with known names, both of a pair at once }
  SetInside(True);
  for K := 0 to Accessors.Items.Count - 1 do
  begin
    Mark := Allocator.Next;
    Arguments := NewRegisterList(5);
    MoveRegister(Literal, Arguments[0]);
    VisitForRegisterValue(Accessors.Items[K].Key, Arguments[1]);
    VisitLiteralAccessor(Accessors.Items[K].Getter, Arguments[2]);
    VisitLiteralAccessor(Accessors.Items[K].Setter, Arguments[3]);
    LoadSmi(kNoPropertyAttributes);
    StoreRegister(Arguments[4]);
    CallRuntime(TRuntime.kDefineAccessorPropertyUnchecked, Arguments);
    Allocator.ReleaseRegisters(Mark);
  end;

  { from the first computed name on all are made one after the other }
  while I < Node.Properties.Count do
  begin
    Prop := Node.Properties[I];
    Inc(I);
    { now the order counts }
    Mark := Allocator.Next;
    if Prop.IsPrototype then
      SetPrototype(Prop)
    else
      case Prop.Kind of
        TObjectLiteralPropertyKind.CONSTANT, TObjectLiteralPropertyKind.MATERIALIZED_LITERAL,
        TObjectLiteralPropertyKind.COMPUTED: Define(Prop);
        TObjectLiteralPropertyKind.GETTER, TObjectLiteralPropertyKind.SETTER: DefineAccessor(Prop);
        TObjectLiteralPropertyKind.SPREAD: CopyFrom(Prop);
      else
        Assert(False);
      end;
    Allocator.ReleaseRegisters(Mark);
  end;

  { the object is there: now methods can find it }
  if Node.HomeObject <> nil then
  begin
    SetInside(True);
    LoadRegister(Literal);
    BuildVariableAssignment(Node.HomeObject, TToken.kInit, THoleCheckMode.kElided);
  end;
  SetInside(False);
  LoadRegister(Literal);
end;

{ [...] }
procedure TBytecodeGenerator.VisitArrayLiteral(Node: TArrayLiteral);
begin
  Node.InitDepthAndFlags;
  BuildCreateArrayLiteral(Node.Values, Node);
end;

{ puts all that an iterator still has at the end of an array }
procedure TBytecodeGenerator.BuildFillArrayWithIterator(const Iterator: TIterator; Arr, Index, Value: TRegister;
  ValueSlot, IndexSlot, ElementSlot: LongInt);
var
  Loop: TLoop;
begin
  { until the iterator is done }
  Loop := TLoop.Create(kNoSourcePosition);
  EnterLoop(Loop);
  BuildIteratorNext(Iterator, Value);
  EmitNamed(TBytecode.kGetNamedProperty, Value, FStrings[TAstString.kDoneString],
    NewSlot(TFeedbackSlotKind.kLoadProperty));
  JumpIfTrue(TToBooleanMode.kConvertToBoolean, Loop.BreakLabels.New);
  EmitNamed(TBytecode.kGetNamedProperty, Value, FStrings[TAstString.kValueString], ValueSlot);
  Emit(TBytecode.kStaInArrayLiteral, [Arr, Index, ElementSlot]);
  { the place for the next one }
  LoadRegister(Index);
  UnaryOperation(TToken.kInc, IndexSlot);
  StoreRegister(Index);
  Bind(Loop.ContinueLabels);
  LeaveLoop;
  Bind(Loop.BreakLabels);
end;

{ an array. Node is nil for the arguments of a call }
procedure TBytecodeGenerator.BuildCreateArrayLiteral(const Elements: TExpressionList; Node: TArrayLiteral);
var
  ElementSlot, IndexSlot, LengthSlot: LongInt;

  { one place for all, which is taken when it is first needed }
  function Shared(var Slot: LongInt; Kind: TFeedbackSlotKind): LongInt;
  begin
    if Slot < 0 then
      Slot := NewSlot(Kind);
    Result := Slot;
  end;

  procedure Increment;
  begin
    UnaryOperation(TToken.kInc, Shared(IndexSlot, TFeedbackSlotKind.kBinaryOp));
  end;

var
  Mark, Inner, Arr, Index, Value: TRegister;
  I, FirstSpread, Flags, Entry, ValueSlot, Slot, K: LongInt;
  Element: TExpression;
  Iterator: TIterator;
begin
  Mark := Allocator.Next;
  Arr := NewRegister;
  Index := NewRegister;
  { no slot yet }
  ElementSlot := -1;
  IndexSlot := -1;
  LengthSlot := -1;
  I := 0;
  if (Elements.Count > 0) and Elements[0].IsSpread then
  begin
    { [...a, b]: begin with the array that is made of a }
    VisitForAccumulatorValue(Elements[0]);
    SetExpressionPosition(TSpread(Elements[0]).Expression.Position);
    Emit(TBytecode.kCreateArrayFromIterable);
    StoreRegister(Arr);
    I := 1;
    if Elements.Count > 1 then
    begin
      { the next place }
      EmitNamed(TBytecode.kGetNamedProperty, Arr, FStrings[TAstString.kLengthString],
        NewSlot(TFeedbackSlotKind.kLoadProperty));
      StoreRegister(Index);
    end;
  end
  else
  begin
    if Node = nil then
    begin
      { arguments with ... in between }
      FirstSpread := -1;
      for K := 0 to Elements.Count - 1 do
        if Elements[K].IsSpread then
        begin
          FirstSpread := K;
          Break;
        end;
      Node := TArrayLiteral.Create(Elements, FirstSpread, kNoSourcePosition);
      Node.InitDepthAndFlags;
    end;
    Flags := Node.ComputeFlags;
    if Node.IsFastCloningSupported then
      Flags := Flags or kFastCloneSupported;
    { [] }
    if Elements.Count = 0 then
      Emit(TBytecode.kCreateEmptyArrayLiteral, [NewSlot(TFeedbackSlotKind.kLiteral)])
    else
    begin
      { the constant elements are in a model that is copied }
      Entry := Constants.InsertNewNode(TConstantKind.kArrayBoilerplate, Node);
      Emit(TBytecode.kCreateArrayLiteral, [Entry, NewSlot(TFeedbackSlotKind.kLiteral), Flags]);
    end;
    StoreRegister(Arr);
    FirstSpread := Node.FirstSpreadIndex;
    if FirstSpread < 0 then
      FirstSpread := Elements.Count;
    { up to the first ... the places are known }
    while I < FirstSpread do
    begin
      if not Elements[I].IsCompileTimeValue then
      begin
        LoadSmi(I);
        StoreRegister(Index);
        VisitForAccumulatorValue(Elements[I]);
        Emit(TBytecode.kStaInArrayLiteral, [Arr, Index, Shared(ElementSlot,
          TFeedbackSlotKind.kStoreInArrayLiteral)]);
      end;
      Inc(I);
    end;
    if I < Elements.Count then
    { from here on the place is counted }
    begin
      LoadSmi(I);
      StoreRegister(Index);
    end;
  end;

  { from the first ... on no number is known }
  while I < Elements.Count do
  begin
    Element := Elements[I];
    Inc(I);
    if Element.IsSpread then
    begin
      Inner := Allocator.Next;
      SetExpressionPosition(TSpread(Element).Expression.Position);
      VisitForAccumulatorValue(TSpread(Element).Expression);
      SetExpressionPosition(TSpread(Element).Expression.Position);
      Iterator := GetIterator(TIteratorType.kNormal);
      Value := NewRegister;
      ValueSlot := NewSlot(TFeedbackSlotKind.kLoadProperty);
      { the original has one more that it never uses }
      NewSlot(TFeedbackSlotKind.kLoadProperty);
      Slot := Shared(IndexSlot, TFeedbackSlotKind.kBinaryOp);
      BuildFillArrayWithIterator(Iterator, Arr, Index, Value, ValueSlot, Slot,
        Shared(ElementSlot, TFeedbackSlotKind.kStoreInArrayLiteral));
      Allocator.ReleaseRegisters(Inner);
    end
    else if not Element.IsTheHoleLiteral then
    begin
      VisitForAccumulatorValue(Element);
      Emit(TBytecode.kStaInArrayLiteral, [Arr, Index, Shared(ElementSlot,
        TFeedbackSlotKind.kStoreInArrayLiteral)]);
      LoadRegister(Index);
      { behind the last one nobody needs the place }
      if I < Elements.Count then
      begin
        Increment;
        StoreRegister(Index);
      end;
    end
    else
    begin
      { a hole at the end counts too }
      LoadRegister(Index);
      Increment;
      StoreRegister(Index);
      EmitNamed(TBytecode.kSetNamedProperty, Arr, FStrings[TAstString.kLengthString], Shared(LengthSlot,
        TFeedbackSlotKind.kSetNamedStrict));
    end;
  end;
  LoadRegister(Arr);
  Allocator.ReleaseRegisters(Mark);
end;

{ a template: one string after the other is added }
procedure TBytecodeGenerator.VisitTemplateLiteral(Node: TTemplateLiteral);
var
  Slot, I: LongInt;
  Last: TRegister;
  HasLast: Boolean;
begin
  Slot := NewSlot(TFeedbackSlotKind.kBinaryOp);
  Last := NewRegister;
  HasLast := False;
  SetExpressionPosition(Node.Position);
  for I := 0 to Node.Substitutions.Count - 1 do
  begin
    { what there is so far }
    if I <> 0 then
    begin
      StoreRegister(Last);
      HasLast := True;
    end;
    { the text before the value }
    if not Node.StringParts[I].IsEmpty then
    begin
      LoadString(Node.StringParts[I]);
      if HasLast then
        BinaryOperation(TToken.kAdd, Last, Slot);
      StoreRegister(Last);
      HasLast := True;
    end;
    { a value becomes a string, but a symbol throws }
    if not IsString(VisitForAccumulatorValue(Node.Substitutions[I])) then
      Emit(TBytecode.kToString);
    if HasLast then
      BinaryOperation(TToken.kAdd, Last, Slot);
    HasLast := False;
  end;
  { the text at the end }
  if not Node.StringParts[Node.StringParts.Count - 1].IsEmpty then
  begin
    StoreRegister(Last);
    LoadString(Node.StringParts[Node.StringParts.Count - 1]);
    BinaryOperation(TToken.kAdd, Last, Slot);
  end;
end;
