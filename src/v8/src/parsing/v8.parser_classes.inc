{ TParser: classes }

{ no function has a number yet }
procedure TParser.StartClassInfo(out Info: TClassInfo);
begin
  FillChar(Info, SizeOf(Info), 0);
  Info.StaticElementsFunctionId := -1;
  Info.InstanceMembersFunctionId := -1;
end;

{ static fields and static blocks are run by a function of their own, as are the fields of each object. Id is the number
  that it gets, which may be from before the name of the first member, if that is computed }
function TParser.EnsureStaticElementsScope(var Info: TClassInfo; Start, Id: LongInt): TDeclarationScope;
var
  Kind: TFunctionKind;
begin
  if Info.StaticElementsScope = nil then
  begin
    Kind := TFunctionKind.kClassStaticInitializerFunction;
    { the order of the two is needed to find them again when they are compiled
      later }
    if Info.InstanceMembersScope <> nil then
      Kind := TFunctionKind.kClassStaticInitializerFunctionPrecededByMember;
    Info.StaticElementsScope := NewFunctionScope(Kind);
    Info.StaticElementsScope.LanguageMode := TLanguageMode.kStrict;
    Info.StaticElementsScope.StartPosition := Start;
    Info.StaticElementsFunctionId := Id;
    GetNextInfoId;
  { takes the number, whichever was given }
  end;
  Result := Info.StaticElementsScope;
end;

{ the same for the fields of each object }
function TParser.EnsureInstanceMembersScope(var Info: TClassInfo; Start, Id: LongInt): TDeclarationScope;
var
  Kind: TFunctionKind;
begin
  if Info.InstanceMembersScope = nil then
  begin
    { the kind says what comes before it }
    Kind := TFunctionKind.kClassMembersInitializerFunction;
    if Info.StaticElementsScope <> nil then
      Kind := TFunctionKind.kClassMembersInitializerFunctionPrecededByStatic;
    Info.InstanceMembersScope := NewFunctionScope(Kind);
    Info.InstanceMembersScope.LanguageMode := TLanguageMode.kStrict;
    Info.InstanceMembersScope.StartPosition := Start;
    Info.InstanceMembersFunctionId := Id;
    GetNextInfoId;
  end;
  Result := Info.InstanceMembersScope;
end;

{ class where a value is expected }
function TParser.ParseClassExpression: TExpression;
var
  Start: LongInt;
  Name: TAstRawString;
  NameLocation: TScriptLocation;
  IsStrictReserved: Boolean;
begin
  Consume(TToken.kClass);
  Start := Position;
  Name := FStrings[TAstString.kEmptyString];
  IsStrictReserved := False;
  NameLocation := TScriptLocation.Invalid;
  { class A }
  if PeekAnyIdentifier then
  begin
    Name := ParseAndClassifyIdentifier(Next);
    NameLocation := FScanner.Current.Location;
    IsStrictReserved := IsStrictReservedWord(FScanner.Current.Token);
  end;
  Result := ParseClassLiteral(Name, NameLocation, IsStrictReserved, Start);
end;

{ a name, which has to be allowed, and what comes behind it }
function TParser.ParseClassLiteral(Name: TAstRawString; const NameLocation: TScriptLocation;
  NameIsStrictReserved: Boolean; ClassTokenPosition: LongInt): TExpression;
var
  SavedScope, SavedObjectLiteralScope: TScope;
begin
  if not Name.IsEmpty then
  begin
    { all of a class is strict }
    if NameIsStrictReserved then
    begin
      ReportMessageAt(NameLocation, TMessageTemplate.kUnexpectedStrictReserved);
      Exit(FNodes.FailureExpression);
    end;
    if IsEvalOrArguments(Name) then
    begin
      ReportMessageAt(NameLocation, TMessageTemplate.kStrictEvalArguments);
      Exit(FNodes.FailureExpression);
    end;
  end;
  SavedScope := FScope;
  SavedObjectLiteralScope := FObjectLiteralScope;
  { the class has a scope of its own, for its name and its private names }
  FScope := TClassScope.Create(FScope, Name.IsEmpty);
  FObjectLiteralScope := nil;
  Result := ParseClassLiteralWithin(TClassScope(FScope), Name, ClassTokenPosition);
  FObjectLiteralScope := SavedObjectLiteralScope;
  FScope := SavedScope;
end;

{ extends and all members }
function TParser.ParseClassLiteralWithin(ClassScope: TClassScope; Name: TAstRawString;
  ClassTokenPosition: LongInt): TExpression;
var
  Info: TClassInfo;
  Mark: LongInt;
  Within: TExpressionScope;
  Unresolvable: TVariableProxy;
  ShouldSaveClassVariable: Boolean;
  Declaration: TVariableDeclaration;
begin
  RaiseLanguageMode(TLanguageMode.kStrict);
  StartClassInfo(Info);
  Info.IsAnonymous := Name.IsEmpty;
  ClassScope.StartPosition := ClassTokenPosition;
  { extends may not use private names of this class }
  if Check(TToken.kExtends) then
  begin
    ClassScope.IsParsingHeritage := True;
    Mark := FNames.Enter;
    Within.EnterExpression(Self);
    Info.Extends := ParseLeftHandSideExpression;
    Within.ValidateExpression;
    Within.Leave;
    FNames.Leave(Mark);
    ClassScope.IsParsingHeritage := False;
  end;
  { the members }
  Expect(TToken.kLeftBrace);
  ParseClassLiteralBody(Info, Name, ClassTokenPosition, TToken.kRightBrace);
  if HasError then
    Exit(FNodes.FailureExpression);
  CheckStrictOctalLiteral(ClassScope.StartPosition, ClassScope.EndPosition);
  { private names that no class around has are errors }
  Unresolvable := ClassScope.ResolvePrivateNamesPartially;
  if Unresolvable <> nil then
  begin
    ReportMessageAt(TScriptLocation.Create(Unresolvable.Position, Unresolvable.Position + 1),
      TMessageTemplate.kInvalidPrivateFieldResolution, Unresolvable.Name.Text);
    Exit(FNodes.FailureExpression);
  end;
  { for private methods }
  if Info.RequiresBrand then
    ClassScope.DeclareBrandVariable(FStrings, False, kNoSourcePosition);
  { super is used, so methods need to know where they are }
  if ClassScope.NeedsHomeObject then
  begin
    Info.HomeObjectVariable := ClassScope.DeclareHomeObjectVariable(FStrings);
    Info.StaticHomeObjectVariable := ClassScope.DeclareStaticHomeObjectVariable(FStrings);
  end;
  { static private methods need the class to compare with }
  ShouldSaveClassVariable := ClassScope.ShouldSaveClassVariable;
  { a class without a name may still need a variable for itself }
  if not Info.IsAnonymous or ShouldSaveClassVariable then
  begin
    ClassScope.ScopeName := Name;
    ClassScope.DeclareClassVariable(FStrings, Name, ClassTokenPosition);
    Declaration := TVariableDeclaration.Create(ClassTokenPosition);
    Declaration.Variable := ClassScope.ClassVariable;
    ClassScope.Declarations.Add(Declaration);
    if ShouldSaveClassVariable then
    { functions within use it, so it lives longer than the stack }
    begin
      ClassScope.ClassVariable.SetIsUsed;
      ClassScope.ClassVariable.ForceContextAllocation;
    end;
  end;
  Result := RewriteClassLiteral(ClassScope, Name, Info, ClassTokenPosition);
end;

{ up to the closing brace }
procedure TParser.ParseClassLiteralBody(var Info: TClassInfo; Name: TAstRawString; ClassTokenPosition: LongInt;
  EndToken: TToken);
var
  ExpectedArguments, Mark: LongInt;
  HasExtends, IsGood: Boolean;
  Element: TClassLiteralStaticElement;
begin
  HasExtends := Info.Extends <> nil;
  { a class is made by a call with all of its members }
  ExpectedArguments := 3;
  while Peek <> EndToken do
  begin
    { a lonely ; is allowed }
    if Check(TToken.kSemicolon) then
      Continue;
    { a static block }
    if (Peek = TToken.kStatic) and (PeekAhead = TToken.kLeftBrace) then
    begin
      Element.ClassProperty := nil;
      Element.StaticBlock := ParseClassStaticBlock(Info);
      Info.StaticElements.Add(Element);
      Continue;
    end;
    { a function in it gets its name from what is around it }
    Mark := FNames.Enter;
    IsGood := ParseClassMember(Info, Name, ClassTokenPosition, HasExtends, ExpectedArguments);
    FNames.Leave(Mark);
    if not IsGood then
      Exit;
  end;
  Expect(EndToken);
  FScope.EndPosition := EndPosition;
end;

{ one method, accessor or field }
function TParser.ParseClassMember(var Info: TClassInfo; Name: TAstRawString; ClassTokenPosition: LongInt;
  HasExtends: Boolean; var ExpectedArguments: LongInt): Boolean;
var
  Each: TParsePropertyInfo;
  Member: TClassLiteralProperty;
  HadConstructor, IsField: Boolean;
begin
  HadConstructor := Info.HasSeenConstructor;
  Each.Start(True, nil);
  Member := ParseClassPropertyDefinition(Info, Each, HasExtends);
  if HasError then
    Exit(False);
  if Each.IsStatic and Each.IsComputedName then
    Info.HasStaticComputedNames := True;
  IsField := Member.Kind = TClassLiteralPropertyKind.FIELD;
  Result := True;
  { private ones have variables instead of properties }
  if Each.IsPrivate then
  begin
    if not IsField then
      if Each.IsStatic then
        Info.HasStaticPrivateMethodsOrAccessors := True
      else
        Info.RequiresBrand := True;
    DeclarePrivateClassMember(Each.Name, Member, Each.IsStatic, Info);
    FNames.Infer;
    Exit;
  end;
  { a name is one argument for the runtime, and a function another }
  if Each.IsComputedName then
    Inc(ExpectedArguments);
  if not IsField then
    Inc(ExpectedArguments);
  if ExpectedArguments > kMaxArguments then
  begin
    ReportMessageAt(TScriptLocation.Create(ClassTokenPosition, Position), TMessageTemplate.kTooManyArguments);
    Exit(False);
  end;
  if IsField then
  begin
    if Each.IsComputedName then
      Inc(Info.ComputedFieldCount);
    DeclarePublicClassField(Member, Each.IsStatic, Each.IsComputedName, Info);
  end
  else
    { the constructor is no member }
    DeclarePublicClassMethod(Name, Member, not HadConstructor and Info.HasSeenConstructor, Info);
  FNames.Infer;
end;

{ a block that runs once, when the class is made }
function TParser.ParseClassStaticBlock(var Info: TClassInfo): TBlock;
var
  Initializer, BlockScope: TDeclarationScope;
  State: TFunctionState;
  SavedExpressionScope: PExpressionScope;
  SavedAcceptIn: Boolean;
begin
  Consume(TToken.kStatic);
  Initializer := EnsureStaticElementsScope(Info, Position, PeekNextInfoId);
  { it is like a function without a name }
  EnterFunction(State, Initializer);
  SavedExpressionScope := FExpressionScope;
  FExpressionScope := nil;
  SavedAcceptIn := FAcceptIn;
  FAcceptIn := True;
  { each has its own var }
  BlockScope := NewVarBlockScope;
  Result := ParseBlock(nil, BlockScope);
  CheckConflictingVarDeclarations(BlockScope);
  Initializer.EndPosition := EndPosition;
  FAcceptIn := SavedAcceptIn;
  FExpressionScope := SavedExpressionScope;
  { back in the class }
  LeaveFunction(State);
end;

{ static or something else may be the name itself }
function TParser.ParseCurrentSymbolAsClassFieldOrMethod(var Info: TParsePropertyInfo; out Name: TExpression): Boolean;
begin
  Result := Peek in [TToken.kLeftParen, TToken.kAssign, TToken.kSemicolon, TToken.kRightBrace];
  if not Result then
    Exit;
  if Peek = TToken.kLeftParen then
    Info.Kind := TParsePropertyKind.kMethod;
  Info.Name := GetSymbol;
  Name := TLiteral.CreateString(Info.Name, Position);
end;

{ a member, whose kind is only known after its name }
function TParser.ParseClassPropertyDefinition(var ClassInfo: TClassInfo; var Info: TParsePropertyInfo;
  HasExtends: Boolean): TClassLiteralProperty;
var
  NextInfoId, PropertyStart, NameStart, Stop: LongInt;
  NameToken: TToken;
  Name, Value: TExpression;
  Kind: TFunctionKind;
  HasMembers, IsGetter: Boolean;

  function ParseMethod: TFunctionLiteral;
  begin
    { a method has no name of its own that could clash }
    Result := ParseFunctionLiteral(Info.Name, FScanner.Current.Location,
      TFunctionNameValidity.kSkipFunctionNameCheck, Kind, NameStart, TFunctionSyntaxKind.kAccessorOrMethod,
      LanguageMode);
  end;

begin
  NextInfoId := PeekNextInfoId;
  NameToken := Peek;
  PropertyStart := PeekPosition;
  NameStart := PropertyStart;
  { static may be a name too }
  if NameToken = TToken.kStatic then
  begin
    Consume(TToken.kStatic);
    NameStart := PeekPosition;
    if not ParseCurrentSymbolAsClassFieldOrMethod(Info, Name) then
    begin
      Info.IsStatic := True;
      Name := ParseProperty(Info);
    end;
  end
  else
    Name := ParseProperty(Info);
  { what is it? }
  case Info.Kind of
    TParsePropertyKind.kAssign, TParsePropertyKind.kClassField, TParsePropertyKind.kShorthandOrClassField,
      TParsePropertyKind.kNotSet:
      begin
        { a field }
        if Info.IsComputedName then
        begin
          { functions in the name have taken the number that the initializer must have }
          if Info.IsStatic then
            HasMembers := ClassInfo.StaticElementsScope <> nil
          else
            HasMembers := ClassInfo.InstanceMembersScope <> nil;
          if not HasError and (NextInfoId <> PeekNextInfoId) and not HasMembers then
            Reindex(Name);
        end
        else
          CheckClassFieldName(Info.Name, Info.IsStatic);
        { = value, or undefined }
        Value := ParseMemberInitializer(ClassInfo, PropertyStart, NextInfoId, Info.IsStatic);
        ExpectSemicolon;
        Info.Kind := TParsePropertyKind.kClassField;
        Result := TClassLiteralProperty.Create(Name, Value, TClassLiteralPropertyKind.FIELD, Info.IsStatic,
          Info.IsComputedName, Info.IsPrivate);
        SetFunctionNameFromProperty(Result, Info.Name);
      end;
    { a method }
    TParsePropertyKind.kMethod:
      begin
        if not Info.IsComputedName then
          CheckClassMethodName(Info.Name, TParsePropertyKind.kMethod, Info.FunctionFlags, Info.IsStatic,
            ClassInfo.HasSeenConstructor);
        Kind := MethodKindFor(Info.IsStatic, Info.FunctionFlags);
        { the constructor, which has rules of its own }
        if not Info.IsStatic and (Info.Name = FStrings[TAstString.kConstructorString]) then
        begin
          ClassInfo.HasSeenConstructor := True;
          if HasExtends then
            Kind := TFunctionKind.kDerivedConstructor
          else
            Kind := TFunctionKind.kBaseConstructor;
        end;
        Value := ParseMethod;
        Result := TClassLiteralProperty.Create(Name, Value, TClassLiteralPropertyKind.METHOD, Info.IsStatic,
          Info.IsComputedName, Info.IsPrivate);
        SetFunctionNameFromProperty(Result, Info.Name);
      end;
    { get or set }
    TParsePropertyKind.kAccessorGetter, TParsePropertyKind.kAccessorSetter:
      begin
        IsGetter := Info.Kind = TParsePropertyKind.kAccessorGetter;
        if not Info.IsComputedName then
        begin
          CheckClassMethodName(Info.Name, Info.Kind, [], Info.IsStatic, ClassInfo.HasSeenConstructor);
          Name := TLiteral.CreateString(Info.Name, Name.Position);
        end;
        if IsGetter then
        begin
          Kind := TFunctionKind.kGetterFunction;
          if Info.IsStatic then
            Kind := TFunctionKind.kStaticGetterFunction;
          Result := TClassLiteralProperty.Create(Name, ParseMethod, TClassLiteralPropertyKind.GETTER, Info.IsStatic,
            Info.IsComputedName, Info.IsPrivate);
          SetFunctionNameFromProperty(Result, Info.Name, FStrings[TAstString.kGetSpaceString]);
        end
        else
        begin
          Kind := TFunctionKind.kSetterFunction;
          if Info.IsStatic then
            Kind := TFunctionKind.kStaticSetterFunction;
          Result := TClassLiteralProperty.Create(Name, ParseMethod, TClassLiteralPropertyKind.SETTER, Info.IsStatic,
            Info.IsComputedName, Info.IsPrivate);
          SetFunctionNameFromProperty(Result, Info.Name, FStrings[TAstString.kSetSpaceString]);
        end;
      end;
  else
    { it is nothing that can be there }
    Stop := Name.Position;
    if Stop = -1 then
      Stop := NameStart;
    ReportUnexpectedTokenAt(TScriptLocation.Create(NameStart, Stop), NameToken);
    Result := nil;
  end;
end;

{ the value of a field, as part of the function that makes all of them }
function TParser.ParseMemberInitializer(var Info: TClassInfo; Start, Id: LongInt; IsStatic: Boolean): TExpression;
var
  Initializer: TDeclarationScope;
  State: TFunctionState;
  SavedExpressionScope: PExpressionScope;
begin
  SavedExpressionScope := FExpressionScope;
  FExpressionScope := nil;
  { static ones are made with the class, the others with each object }
  if IsStatic then
    Initializer := EnsureStaticElementsScope(Info, Start, Id)
  else
    Initializer := EnsureInstanceMembersScope(Info, Start, Id);
  { its value sees this, so it is parsed as if it stood in the function }
  if Check(TToken.kAssign) then
  begin
    EnterFunction(State, Initializer);
    Result := ParseAssignmentExpressionWithIn(True);
    LeaveFunction(State);
  end
  else
    { a field without a value }
    Result := FNodes.NewUndefinedLiteral(kNoSourcePosition);
  Initializer.EndPosition := EndPosition;
  FExpressionScope := SavedExpressionScope;
end;

{ some names are not allowed for some kinds of methods }
procedure TParser.CheckClassMethodName(Name: TAstRawString; Kind: TParsePropertyKind; Flags: TParseFunctionFlags;
  IsStatic: Boolean; var HasSeenConstructor: Boolean);
begin
  if Name = FStrings[TAstString.kPrivateConstructorString] then
    ReportMessage(TMessageTemplate.kConstructorIsPrivate)
  else if IsStatic then
  begin
    { it is there already, and cannot be replaced }
    if Name = FStrings[TAstString.kPrototypeString] then
      ReportMessage(TMessageTemplate.kStaticPrototype);
  end
  { constructor is only an ordinary method, and only once }
  else if Name = FStrings[TAstString.kConstructorString] then
  begin
    if TParseFunctionFlag.kIsGenerator in Flags then
      ReportMessage(TMessageTemplate.kConstructorIsGenerator)
    else if TParseFunctionFlag.kIsAsync in Flags then
      ReportMessage(TMessageTemplate.kConstructorIsAsync)
    else if Kind <> TParsePropertyKind.kMethod then
      ReportMessage(TMessageTemplate.kConstructorIsAccessor)
    else if HasSeenConstructor then
      ReportMessage(TMessageTemplate.kDuplicateConstructor)
    else
      HasSeenConstructor := True;
  end;
end;

{ the same for fields }
procedure TParser.CheckClassFieldName(Name: TAstRawString; IsStatic: Boolean);
begin
  if IsStatic and (Name = FStrings[TAstString.kPrototypeString]) then
    ReportMessage(TMessageTemplate.kStaticPrototype)
  else if (Name = FStrings[TAstString.kConstructorString]) or
    (Name = FStrings[TAstString.kPrivateConstructorString]) then
    ReportMessage(TMessageTemplate.kConstructorClassField);
end;

{ --- members --- }

{ fields of objects and static ones go to different lists }
procedure TParser.AddInstanceFieldOrStaticElement(Member: TClassLiteralProperty; var Info: TClassInfo;
  IsStatic: Boolean);
var
  Element: TClassLiteralStaticElement;
begin
  if not IsStatic then
  begin
    Info.InstanceFields.Add(Member);
    Exit;
  end;
  Element.ClassProperty := Member;
  Element.StaticBlock := nil;
  Info.StaticElements.Add(Element);
end;

{ a variable that no script can see, but that a function within the class uses }
function TParser.CreateSyntheticContextVariableProxy(Scope: TClassScope; const Info: TClassInfo;
  Name: TAstRawString; IsStatic: Boolean): TVariableProxy;
begin
  if Scope.IsFromScopeInfo then
  begin
    { the class is there already, and only the function that sets its members is made }
    if IsStatic then
      Exit(Info.StaticElementsScope.NewUnresolved(Name, Position));
    Exit(Info.InstanceMembersScope.NewUnresolved(Name, Position));
  end;
  { it lives in the context of the class }
  Result := DeclareBoundVariable(Name, TVariableMode.kConst, kNoSourcePosition);
  Result.Variable.ForceContextAllocation;
end;

{ the variable of a private name }
function TParser.CreatePrivateNameVariable(Scope: TClassScope; Mode: TVariableMode; IsStatic: Boolean;
  Name: TAstRawString): TVariableProxy;
var
  Variable: TVariable;
  WasAdded: Boolean;
begin
  Variable := Scope.DeclarePrivateName(Name, Mode, IsStatic, WasAdded);
  { get and set may be there once each, anything else only once }
  if not WasAdded then
    ReportMessage(TMessageTemplate.kVarRedeclaration, Variable.Name.Text);
  Result := TVariableProxy.Create(Variable, Position);
end;

{ a field that everybody can see }
procedure TParser.DeclarePublicClassField(Member: TClassLiteralProperty; IsStatic, IsComputedName: Boolean;
  var Info: TClassInfo);
var
  Number: UnicodeString;
begin
  AddInstanceFieldOrStaticElement(Member, Info, IsStatic);
  if not IsComputedName then
    Exit;
  { the name is found out once, and kept in a variable }
  Str(Info.ComputedFieldCount, Number);
  Member.SetComputedNameProxy(CreateSyntheticContextVariableProxy(FScope.AsClassScope, Info,
    FStrings.GetString('.class-field-' + Number), IsStatic));
  Info.PublicMembers.Add(Member);
end;

{ a method that everybody can see, or the constructor }
procedure TParser.DeclarePublicClassMethod(ClassName: TAstRawString; Member: TClassLiteralProperty;
  IsConstructor: Boolean; var Info: TClassInfo);
begin
  if IsConstructor then
  begin
    Info.ConstructorFunction := TFunctionLiteral(Member.Value);
    if ClassName <> nil then
      Info.ConstructorFunction.RawName := FStrings.NewConsString(ClassName)
    else
      Info.ConstructorFunction.RawName := nil;
  end
  else
    Info.PublicMembers.Add(Member);
end;

{ a member with a name that begins with # }
procedure TParser.DeclarePrivateClassMember(Name: TAstRawString; Member: TClassLiteralProperty; IsStatic: Boolean;
  var Info: TClassInfo);
const
  kModes: array[TClassLiteralPropertyKind] of TVariableMode = (TVariableMode.kPrivateMethod,
    TVariableMode.kPrivateGetterOnly, TVariableMode.kPrivateSetterOnly, TVariableMode.kConst);
var
  Proxy: TVariableProxy;
  Iterator: TPrivateNameScopeIterator;
  Start: LongInt;
begin
  { fields are made with the others }
  if Member.Kind = TClassLiteralPropertyKind.FIELD then
    AddInstanceFieldOrStaticElement(Member, Info, IsStatic);
  Info.PrivateMembers.Add(Member);
  { the class is there already }
  if FScope.IsFromScopeInfo then
  begin
    Iterator.Start(FScope);
    Proxy := TVariableProxy.Create(Name, Position);
    Iterator.AddUnresolvedPrivateName(Proxy);
  end
  { methods and accessors know what they are by the kind of variable }
  else
  begin
    Proxy := CreatePrivateNameVariable(FScope.AsClassScope, kModes[Member.Kind], IsStatic, Name);
    { it cannot be used before that }
    Start := Member.Value.Position;
    if Start = kNoSourcePosition then
      Start := Member.Key.Position;
    Proxy.Variable.InitializerPosition := Start;
  end;
  Member.SetPrivateNameProxy(Proxy);
end;

{ --- the class --- }

{ the function that sets the fields has only one statement, that does all }
function TParser.CreateInitializerFunction(ClassName: TAstRawString; Scope: TDeclarationScope; Id: LongInt;
  Statement: TStatement): TFunctionLiteral;
var
  Body: TStatementList;
begin
  Body.Clear;
  Body.Add(Statement);
  Result := NewFunctionLiteral(ClassName, Scope, Body, 0, 0, 0, False, TFunctionSyntaxKind.kAccessorOrMethod, True,
    Scope.StartPosition, False, Id);
  Scope.ScopeName := ClassName;
end;

{ for the class itself }
function TParser.CreateStaticElementsInitializer(Name: TAstRawString; const Info: TClassInfo): TFunctionLiteral;
begin
  Result := CreateInitializerFunction(Name, Info.StaticElementsScope, Info.StaticElementsFunctionId,
    TInitializeClassStaticElementsStatement.Create(Info.StaticElements, kNoSourcePosition));
end;

{ for each object }
function TParser.CreateInstanceMembersInitializer(Name: TAstRawString; const Info: TClassInfo): TFunctionLiteral;
begin
  Result := CreateInitializerFunction(Name, Info.InstanceMembersScope, Info.InstanceMembersFunctionId,
    TInitializeClassMembersStatement.Create(Info.InstanceFields, kNoSourcePosition));
end;

{ puts everything together }
function TParser.RewriteClassLiteral(ClassScope: TClassScope; Name: TAstRawString; var Info: TClassInfo;
  APosition: LongInt): TExpression;
var
  StaticInitializer, MembersInitializer: TFunctionLiteral;
begin
  { without a constructor it gets the usual one }
  if Info.ConstructorFunction = nil then
    Info.ConstructorFunction := DefaultConstructor(Name, Info.Extends <> nil, APosition);
  { the name has a value once the class is complete }
  if not Name.IsEmpty then
    ClassScope.ClassVariable.InitializerPosition := ClassScope.EndPosition;
  StaticInitializer := nil;
  if Info.StaticElementsScope <> nil then
    StaticInitializer := CreateStaticElementsInitializer(Name, Info);
  MembersInitializer := nil;
  if Info.InstanceMembersScope <> nil then
  begin
    MembersInitializer := CreateInstanceMembersInitializer(Name, Info);
    { the constructor calls the function, and makes room for the fields }
    Info.ConstructorFunction.RequiresInstanceMembersInitializer := True;
    Info.ConstructorFunction.AddExpectedProperties(Info.InstanceFields.Count);
  end;
  if Info.RequiresBrand then
    { the constructor puts the mark on the object }
    Info.ConstructorFunction.Scope.ClassScopeHasPrivateBrand := True;
  if Info.HasStaticPrivateMethodsOrAccessors then
    Info.ConstructorFunction.HasStaticPrivateMethodsOrAccessors := True;
  Result := TClassLiteral.Create(ClassScope, Info.Extends, Info.ConstructorFunction, Info.PublicMembers,
    Info.PrivateMembers, StaticInitializer, MembersInitializer, APosition, ClassScope.EndPosition,
    Info.HasStaticComputedNames, Info.IsAnonymous, Info.HomeObjectVariable, Info.StaticHomeObjectVariable);
  FNames.AddFunction(Info.ConstructorFunction);
end;
