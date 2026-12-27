{ TParser: modules, and whole scripts }

function TParser.Module: TSourceTextModuleDescriptor;
begin
  Result := FScope.AsModuleScope.Module;
end;

{ like a list of statements, but with import and export }
procedure TParser.ParseModuleItemList(var Body: TStatementList);
var
  Statement: TStatement;
begin
  while Peek <> TToken.kEos do
  begin
    Statement := ParseModuleItem;
    if Statement = nil then
      Exit;
    if not Statement.IsEmptyStatement then
      Body.Add(Statement);
  end;
end;

{ one statement of a module }
function TParser.ParseModuleItem: TStatement;
begin
  if Peek = TToken.kExport then
    Exit(ParseExportDeclaration);
  { import(...) and import.meta are expressions }
  if (Peek = TToken.kImport) and not (PeekAhead in [TToken.kLeftParen, TToken.kPeriod]) then
  begin
    ParseImportDeclaration;
    Exit(FNodes.EmptyStatement);
  end;
  Result := ParseStatementListItem;
end;

{ the string that says which module it is }
function TParser.ParseModuleSpecifier: TAstRawString;
begin
  Expect(TToken.kString);
  Result := GetSymbol;
end;

{ --- import --- }

{ what comes behind with, such as the type of the module }
function TParser.ParseImportAttributes: TImportAttributes;
var
  Key: TAstRawString;
  Location: TScriptLocation;
begin
  Result := TImportAttributes.Create;
  if not Check(TToken.kWith) then
    Exit;
  Expect(TToken.kLeftBrace);
  while Peek <> TToken.kRightBrace do
  begin
    if Check(TToken.kString) then
      Key := GetSymbol
    else
      Key := ParsePropertyName;
    Location := FScanner.Current.Location;
    Expect(TToken.kColon);
    Expect(TToken.kString);
    Location.Stop := EndPosition;
    { no key may be there twice }
    if not Result.Add(Key, GetSymbol, Location) then
    begin
      ReportMessageAt(Location, TMessageTemplate.kImportAttributesDuplicateKey, Key.Text);
      Break;
    end;
    if Peek = TToken.kRightBrace then
      Break;
    if not Check(TToken.kComma) then
    begin
      ReportUnexpectedToken(Next);
      Break;
    end;
  end;
  Expect(TToken.kRightBrace);
end;

{ a list of names in braces }
function TParser.ParseNamedImports(out List: TZoneList<TNamedImport>): Boolean;
var
  Import: TNamedImport;
begin
  List.Clear;
  Expect(TToken.kLeftBrace);
  while Peek <> TToken.kRightBrace do
  begin
    Import.ImportName := ParseExportSpecifierName;
    { without as both names are the same }
    Import.LocalName := Import.ImportName;
    Import.Location := FScanner.Current.Location;
    if CheckContextualKeyword(FStrings[TAstString.kAsString]) then
      Import.LocalName := ParsePropertyName;
    { the local name has to be allowed as one of a variable }
    if not IsValidIdentifier(FScanner.Current.Token, TLanguageMode.kStrict, False, FInfo.IsModule) then
    begin
      ReportMessage(TMessageTemplate.kUnexpectedReserved);
      Exit(False);
    end;
    if IsEvalOrArguments(Import.LocalName) then
    begin
      ReportMessage(TMessageTemplate.kStrictEvalArguments);
      Exit(False);
    end;
    { it is a variable that cannot be changed from here }
    DeclareUnboundVariable(Import.LocalName, TVariableMode.kConst, TInitializationFlag.kNeedsInitialization,
      Position);
    List.Add(Import);
    if Peek = TToken.kRightBrace then
      Break;
    Expect(TToken.kComma);
  end;
  Expect(TToken.kRightBrace);
  Result := True;
end;

{ import in all its forms }
procedure TParser.ParseImportDeclaration;
var
  Start, I: LongInt;
  SpecifierLocation, DefaultLocation, NamespaceLocation: TScriptLocation;
  Specifier, DefaultName, NamespaceName: TAstRawString;
  Attributes: TImportAttributes;
  HasNames: Boolean;
  Names: TZoneList<TNamedImport>;
begin
  Start := PeekPosition;
  Expect(TToken.kImport);
  { import "x" only runs the module }
  if Peek = TToken.kString then
  begin
    SpecifierLocation := FScanner.Following.Location;
    Specifier := ParseModuleSpecifier;
    Attributes := ParseImportAttributes;
    ExpectSemicolon;
    Module.AddEmptyImport(Specifier, Attributes, SpecifierLocation);
    Exit;
  end;

  DefaultName := nil;
  NamespaceName := nil;
  HasNames := False;
  { import a from "x" }
  if not (Peek in [TToken.kMul, TToken.kLeftBrace]) then
  begin
    DefaultName := ParseNonRestrictedIdentifier;
    DefaultLocation := FScanner.Current.Location;
    DeclareUnboundVariable(DefaultName, TVariableMode.kConst, TInitializationFlag.kNeedsInitialization, Start);
  end;
  if (DefaultName = nil) or Check(TToken.kComma) then
    case Peek of
      { import * as a from "x" }
      TToken.kMul:
        begin
          Consume(TToken.kMul);
          ExpectContextualKeyword(FStrings[TAstString.kAsString]);
          NamespaceName := ParseNonRestrictedIdentifier;
          NamespaceLocation := FScanner.Current.Location;
          DeclareUnboundVariable(NamespaceName, TVariableMode.kConst, TInitializationFlag.kCreatedInitialized,
            Start);
        end;
      { a list of names }
      TToken.kLeftBrace:
        HasNames := ParseNamedImports(Names);
    else
      ReportUnexpectedToken(FScanner.Current.Token);
      Exit;
    end;
  ExpectContextualKeyword(FStrings[TAstString.kFromString]);
  SpecifierLocation := FScanner.Following.Location;
  Specifier := ParseModuleSpecifier;
  Attributes := ParseImportAttributes;
  ExpectSemicolon;

  { now that the module is known, all names are noted }
  if NamespaceName <> nil then
    Module.AddStarImport(NamespaceName, Specifier, TModuleImportPhase.kEvaluation, Attributes, NamespaceLocation,
      SpecifierLocation);
  if DefaultName <> nil then
    Module.AddImport(FStrings[TAstString.kDefaultString], DefaultName, Specifier, TModuleImportPhase.kEvaluation,
      Attributes, DefaultLocation, SpecifierLocation);
  if not HasNames then
    Exit;
  { an empty list only runs the module }
  if Names.Count = 0 then
    Module.AddEmptyImport(Specifier, Attributes, SpecifierLocation);
  for I := 0 to Names.Count - 1 do
    Module.AddImport(Names[I].ImportName, Names[I].LocalName, Specifier, TModuleImportPhase.kEvaluation, Attributes,
      Names[I].Location, SpecifierLocation);
end;

{ --- export --- }

{ names must be valid text: no half of a character }
function HasUnpairedSurrogate(const Text: UnicodeString): Boolean;
var
  I: LongInt;
begin
  I := 1;
  while I <= Length(Text) do
  begin
    case Ord(Text[I]) of
      { the first half needs a second }
      $D800..$DBFF:
        begin
          if (I = Length(Text)) or (Ord(Text[I + 1]) and $FC00 <> $DC00) then
            Exit(True);
          Inc(I);
        end;
      { a second half alone }
      $DC00..$DFFF:
        Exit(True);
    end;
    Inc(I);
  end;
  Result := False;
end;

{ a name or a string }
function TParser.ParseExportSpecifierName: TAstRawString;
var
  Token: TToken;
begin
  Token := Next;
  if IsPropertyName(Token) then
    Exit(GetSymbol);
  if Token = TToken.kString then
  begin
    Result := GetSymbol;
    if not HasUnpairedSurrogate(Result.Text) then
      Exit;
    ReportMessage(TMessageTemplate.kInvalidModuleExportName);
  end
  else
    ReportUnexpectedToken(Token);
  Result := FStrings[TAstString.kEmptyString];
end;

{ a list of names in braces }
procedure TParser.ParseExportClause(out List: TZoneList<TExportClauseData>; out ReservedLocation,
  StringLocation: TScriptLocation);
var
  Token: TToken;
  Data: TExportClauseData;
begin
  List.Clear;
  { these are only allowed if there is a from }
  ReservedLocation := TScriptLocation.Invalid;
  StringLocation := TScriptLocation.Invalid;
  Expect(TToken.kLeftBrace);
  while Peek <> TToken.kRightBrace do
  begin
    Token := Peek;
    Data.LocalName := ParseExportSpecifierName;
    Data.Location := FScanner.Current.Location;
    { the first one is remembered, as only what comes later decides if it is an
      error }
    if not StringLocation.IsValid and (Token = TToken.kString) then
      StringLocation := Data.Location
    else if not ReservedLocation.IsValid and
      not IsValidIdentifier(Token, TLanguageMode.kStrict, False, FInfo.IsModule) then
      ReservedLocation := Data.Location;
    Data.ExportName := Data.LocalName;
    if CheckContextualKeyword(FStrings[TAstString.kAsString]) then
    begin
      Data.ExportName := ParseExportSpecifierName;
      Data.Location.Stop := EndPosition;
    end;
    List.Add(Data);
    if Peek = TToken.kRightBrace then
      Break;
    if not Check(TToken.kComma) then
    begin
      ReportUnexpectedToken(Next);
      Break;
    end;
  end;
  Expect(TToken.kRightBrace);
end;

{ names in braces, with or without from }
function TParser.ParseExportList: TStatement;
var
  List: TZoneList<TExportClauseData>;
  ReservedLocation, StringLocation, SpecifierLocation: TScriptLocation;
  Specifier: TAstRawString;
  Attributes: TImportAttributes;
  I: LongInt;
begin
  Result := FNodes.EmptyStatement;
  ParseExportClause(List, ReservedLocation, StringLocation);
  { with from, nothing of it is seen in this module }
  if CheckContextualKeyword(FStrings[TAstString.kFromString]) then
  begin
    SpecifierLocation := FScanner.Following.Location;
    Specifier := ParseModuleSpecifier;
    Attributes := ParseImportAttributes;
    ExpectSemicolon;
    if List.Count = 0 then
      Module.AddEmptyImport(Specifier, Attributes, SpecifierLocation);
    for I := 0 to List.Count - 1 do
      Module.AddExport(List[I].LocalName, List[I].ExportName, Specifier, Attributes, List[I].Location,
        SpecifierLocation);
    Exit;
  end;
  { without from, these must be variables of this module }
  if ReservedLocation.IsValid then
  begin
    ReportMessageAt(ReservedLocation, TMessageTemplate.kUnexpectedReserved);
    Exit(nil);
  end;
  if StringLocation.IsValid then
  begin
    ReportMessageAt(StringLocation, TMessageTemplate.kModuleExportNameWithoutFromClause);
    Exit(nil);
  end;
  ExpectSemicolon;
  for I := 0 to List.Count - 1 do
    Module.AddExport(List[I].LocalName, List[I].ExportName, List[I].Location);
end;

{ export * as x from "y"  is  import * as .ns-export0 from "y", and that goes out as x }
procedure TParser.ParseExportStar;
var
  Start: LongInt;
  Location, SpecifierLocation: TScriptLocation;
  Specifier, ExportName, LocalName: TAstRawString;
  Attributes: TImportAttributes;
  Number: UnicodeString;
begin
  Start := Position;
  Consume(TToken.kMul);
  Location := FScanner.Current.Location;
  ExportName := nil;
  LocalName := nil;
  { without a name, all names of the other module go out }
  if CheckContextualKeyword(FStrings[TAstString.kAsString]) then
  begin
    ExportName := ParseExportSpecifierName;
    Location := FScanner.Current.Location;
    Str(FNamespaceExportCount, Number);
    Inc(FNamespaceExportCount);
    LocalName := FStrings.GetString('.ns-export' + Number);
    DeclareUnboundVariable(LocalName, TVariableMode.kConst, TInitializationFlag.kCreatedInitialized, Start);
  end;
  ExpectContextualKeyword(FStrings[TAstString.kFromString]);
  SpecifierLocation := FScanner.Following.Location;
  Specifier := ParseModuleSpecifier;
  Attributes := ParseImportAttributes;
  ExpectSemicolon;
  if ExportName = nil then
  begin
    Module.AddStarExport(Specifier, Attributes, Location, SpecifierLocation);
    Exit;
  end;
  Module.AddStarImport(LocalName, Specifier, TModuleImportPhase.kEvaluation, Attributes, TScriptLocation.Invalid,
    SpecifierLocation);
  Module.AddExport(LocalName, ExportName, Location);
end;

{ export default }
function TParser.ParseExportDefault: TStatement;
var
  DefaultLocation: TScriptLocation;
  Names: TAstStringList;

  { a value. It gets a variable with a name that no script can use }
  function ParseValue: TStatement;
  var
    Start: LongInt;
    Value: TExpression;
    Proxy: TVariableProxy;
  begin
    Start := Position;
    Value := ParseAssignmentExpressionWithIn(True);
    SetFunctionName(Value, FStrings[TAstString.kDefaultString]);
    Names.Add(FStrings[TAstString.kDotDefaultString]);
    Proxy := DeclareBoundVariable(Names[0], TVariableMode.kConst, Start);
    Proxy.Variable.InitializerPosition := Position;
    Result := IgnoreCompletion(TExpressionStatement.Create(FNodes.NewAssignment(TToken.kInit, Proxy, Value,
      kNoSourcePosition), kNoSourcePosition));
    ExpectSemicolon;
  end;

begin
  Expect(TToken.kDefault);
  DefaultLocation := FScanner.Current.Location;
  Names.Clear;
  { functions and classes may have a name }
  if Peek = TToken.kFunction then
    Result := ParseHoistableDeclaration(@Names, True)
  else if Peek = TToken.kClass then
  begin
    Consume(TToken.kClass);
    Result := ParseClassDeclaration(@Names, True);
  end
  { async function, on one line }
  else if (Peek = TToken.kAsync) and (PeekAhead = TToken.kFunction) and
    not FScanner.HasLineTerminatorAfterNext then
  begin
    Consume(TToken.kAsync);
    Result := ParseAsyncFunctionDeclaration(@Names, True);
  end
  else
    Result := ParseValue;
  if (Result <> nil) and (Names.Count > 0) then
    Module.AddExport(Names[0], FStrings[TAstString.kDefaultString], DefaultLocation);
end;

{ export in all its forms }
function TParser.ParseExportDeclaration: TStatement;
var
  Location: TScriptLocation;
  Names: TAstStringList;
  I: LongInt;
begin
  Expect(TToken.kExport);
  Location := FScanner.Following.Location;
  Names.Clear;
  { what comes behind it is declared as usual, and its names are collected }
  case Peek of
    TToken.kDefault:
      Exit(ParseExportDefault);
    TToken.kMul:
      begin
        ParseExportStar;
        Exit(FNodes.EmptyStatement);
      end;
    TToken.kLeftBrace:
      Exit(ParseExportList);
    TToken.kFunction:
      Result := ParseHoistableDeclaration(@Names, False);
    TToken.kClass:
      begin
        Consume(TToken.kClass);
        Result := ParseClassDeclaration(@Names, False);
      end;
    TToken.kVar, TToken.kLet, TToken.kConst:
      Result := ParseVariableStatement(TVariableDeclarationContext.kStatementListItem, @Names);
  { async function }
  else
    if not Check(TToken.kAsync) or (Peek <> TToken.kFunction) or FScanner.HasLineTerminatorBeforeNext then
    begin
      ReportUnexpectedToken(FScanner.Current.Token);
      Exit(nil);
    end;
    Result := ParseAsyncFunctionDeclaration(@Names, False);
  end;
  Location.Stop := EndPosition;
  for I := 0 to Names.Count - 1 do
    Module.AddExport(Names[I], Names[I], Location);
end;

{ --- the whole script --- }

{ the scopes around: the one of the script, and for functions and eval those
  from before }
procedure TParser.InitializeScopeChain;
var
  Mode: TREPLMode;
  Scope: TScope;
begin
  Mode := TREPLMode.kNo;
  if FInfo.IsReplMode then
    Mode := TREPLMode.kYes;
  FInfo.ScriptScope := TDeclarationScope.CreateScriptScope(FStrings, Mode);
  FOriginalScope := FInfo.ScriptScope;
  if FInfo.OuterScopeInfo = nil then
    Exit;
  { they are made again from what is known since the script around was
    compiled }
  FOriginalScope := TScope.DeserializeScopeChain(FInfo.OuterScopeInfo, FInfo.ScriptScope, FStrings);
  FOriginalScope.GetReceiverScope.DeserializeReceiver(FStrings);
  Scope := FOriginalScope;
  { what is around decides if some words are allowed }
  while Scope <> nil do
  begin
    if Scope.IsModuleScope then
      FHasModuleInScopeChain := True
    else if Scope.IsFunctionScope and IsGeneratorFunction(Scope.AsDeclarationScope.FunctionKind) then
      FHasGeneratorInScopeChain := True;
    Scope := Scope.OuterScope;
  end;
end;

{ a script, a module, the text of an eval or what is typed into the console }
function TParser.DoParseProgram: TFunctionLiteral;
var
  Outer: TScope;
  Scope: TDeclarationScope;
  State: TFunctionState;
  Body: TStatementList;
  Start: LongInt;
begin
  { the script itself is function 0 }
  FInfoId := kFunctionLiteralIdTopLevel;
  Outer := FOriginalScope;
  { eval has a scope of its own }
  if FInfo.IsEval then
  begin
    Scope := TDeclarationScope.Create(Outer, TScopeType.EVAL_SCOPE);
    Scope.EvalPosition := FInfo.EvalFromPosition;
    if Scope.EvalPosition < 0 then
      Scope.EvalPosition := 0;
  end
  else if FInfo.IsModule then
    Scope := TModuleScope.Create(FInfo.ScriptScope, FStrings)
  else
    Scope := Outer.AsDeclarationScope;
  Scope.StartPosition := 0;
  EnterFunction(State, Scope);
  Body.Clear;
  Start := FScanner.Current.Location.Start;
  if FInfo.IsModule then
  { a module is an async function at heart: it can wait }
  begin
    PrepareGeneratorVariables;
    Body.Add(TExpressionStatement.Create(BuildInitialYield, kNoSourcePosition));
    ParseModuleItemList(Body);
    { the first is there in any case }
    if State.SuspendCount > 1 then
      Scope.SetModuleHasToplevelAwait;
    if not HasError and not Module.Validate(Scope.AsModuleScope.UseVariable, FErrors) then
      FScanner.SetParserError;
  end
  { the body of a function whose parameters the program knows }
  else if FInfo.IsWrappedAsFunction then
    ParseWrapped(Body, Scope)
  else if FInfo.IsReplMode then
    ParseReplProgram(Body, Scope)
  else
  begin
    Scope.LanguageMode := FInfo.LanguageMode;
    ParseStatementList(Body, TToken.kEos);
  end;
  Scope.EndPosition := PeekPosition;
  { numbers such as 010 }
  if IsStrict then
    CheckStrictOctalLiteral(Start, EndPosition)
  else
    InsertSloppyBlockFunctionVarBindings(Scope);
  CheckConflictingVarDeclarations(Scope);
  { what the names of an eval mean is found out again each time }
  if FInfo.IsEval then
    Scope.Variables.RemoveDynamic;
  { for V8's own use }
  if FInfo.OnlySingleFunctionLiteral and ((Body.Count <> 1) or
    (Body[0].NodeType <> TNodeType.kExpressionStatement) or
    (TExpressionStatement(Body[0]).Expression.NodeType <> TNodeType.kFunctionLiteral)) then
    ReportMessage(TMessageTemplate.kSingleFunctionLiteral);
  Result := TFunctionLiteral.Create(FStrings.EmptyConsString, FStrings, Scope, Body, State.ExpectedPropertyCount, 0,
    0, TFunctionSyntaxKind.kAnonymousExpression, False, False, 0, False, kFunctionLiteralIdTopLevel);
  Result.SuspendCount := State.SuspendCount;
  LeaveFunction(State);
  FInfo.MaxInfoId := FInfoId;
  if HasError then
    Result := nil;
end;

{ the text becomes a function, and the script returns it }
procedure TParser.ParseWrapped(var Body: TStatementList; OuterScope: TDeclarationScope);
var
  State: TFunctionState;
  Func: TFunctionLiteral;
begin
  EnterFunction(State, OuterScope);
  Func := ParseFunctionLiteral(nil, TScriptLocation.Create(0, 0), TFunctionNameValidity.kSkipFunctionNameCheck,
    TFunctionKind.kNormalFunction, kNoSourcePosition, TFunctionSyntaxKind.kWrapped, TLanguageMode.kSloppy);
  Body.Add(TReturnStatement.Create(Func, TReturnType.kNormal, kNoSourcePosition));
  LeaveFunction(State);
end;

{ What is typed into the console is an async function. What it returns is in an object, as a promise would be waited
  for otherwise }
procedure TParser.ParseReplProgram(var Body: TStatementList; Scope: TDeclarationScope);
var
  Block: TBlock;
  Value: TExpression;
begin
  Scope.LanguageMode := FInfo.LanguageMode;
  PrepareGeneratorVariables;
  Block := TBlock.Create(True);
  ParseStatementList(Block.Statements, TToken.kEos);
  if HasError then
    Exit;
  { the value of the last statement }
  if not RewriteBody(FInfo, Scope, Block.Statements, Value) then
  begin
    SetStackOverflow;
    Exit;
  end;
  if Value = nil then
    Value := FNodes.NewUndefinedLiteral(kNoSourcePosition);
  Block.Statements.Add(TReturnStatement.Create(WrapReplResult(Value), TReturnType.kAsyncReturn, kNoSourcePosition));
  Body.Add(Block);
end;

{ an object with the value and without a prototype }
function TParser.WrapReplResult(Value: TExpression): TExpression;
var
  Properties: TZoneList<TObjectLiteralProperty>;
begin
  Properties.Clear;
  Properties.Add(TObjectLiteralProperty.Create(FStrings, TLiteral.CreateString(
    FStrings[TAstString.kDotReplResultString], kNoSourcePosition), Value, True));
  Properties.Add(TObjectLiteralProperty.Create(FStrings, TLiteral.CreateString(FStrings[TAstString.kProtoString],
    kNoSourcePosition),
    TLiteral.CreateOddball(TLiteralType.kNull, kNoSourcePosition), False));
  Result := TObjectLiteral.Create(Properties, 0, kNoSourcePosition, False, nil);
end;

{ --- one function of it --- }

{ a function that was already looked at, but is only compiled now }
function TParser.DoParseFunction(Start, Stop, Id: LongInt; Name: TAstRawString): TFunctionLiteral;
var
  State: TFunctionState;
begin
  FNames.PushEnclosingName(Name);
  { all numbers must come out as they did the first time }
  FInfoId := Id - 1;
  EnterFunction(State, FOriginalScope.GetClosureScope);
  FScope := FOriginalScope;
  if IsArrowFunction(FInfo.FunctionKind) then
    Result := ParseSingleArrowFunction(Start, Stop, Id)
  else if IsDefaultConstructor(FInfo.FunctionKind) then
    Result := DefaultConstructor(Name, IsDerivedConstructor(FInfo.FunctionKind), Start)
  else
    Result := ParseFunctionLiteral(Name, TScriptLocation.Invalid, TFunctionNameValidity.kSkipFunctionNameCheck,
      FInfo.FunctionKind, kNoSourcePosition, FInfo.FunctionSyntaxKind, FInfo.LanguageMode);
  LeaveFunction(State);
  FInfo.MaxInfoId := FInfoId;
  if HasError or (Result = nil) then
    Exit(nil);
  { what the class around has found out about its constructor }
  Result.RequiresInstanceMembersInitializer := FInfo.RequiresInstanceMembersInitializer;
  Result.Scope.ClassScopeHasPrivateBrand := FInfo.ClassScopeHasPrivateBrand;
  Result.HasStaticPrivateMethodsOrAccessors := FInfo.HasStaticPrivateMethodsOrAccessors;
end;

{ it has to be told from all else by its kind, as no word begins it }
function TParser.ParseSingleArrowFunction(Start, Stop, Id: LongInt): TFunctionLiteral;
var
  Scope: TDeclarationScope;
  SavedScope: TScope;
  Parameters, Saved: TFormalParameters;
  Within: TExpressionScope;
begin
  { async }
  if IsAsyncFunction(FInfo.FunctionKind) and (not Check(TToken.kAsync) or
    not (PeekAnyIdentifier or (Peek = TToken.kLeftParen))) then
    Exit(nil);
  GetNextInfoId;
  Scope := NewFunctionScope(FInfo.FunctionKind);
  Scope.LanguageMode := FInfo.LanguageMode;
  Scope.StartPosition := Start;
  Parameters := TFormalParameters.Create(Scope);
  SavedScope := FScope;
  Within.EnterParameters(Self);
  FScope := Scope;
  { (a, b) => }
  if Check(TToken.kLeftParen) then
  begin
    ParseFormalParameterList(Parameters);
    Expect(TToken.kRightParen);
  end
  { a => }
  else
  begin
    Saved := FParameters;
    FParameters := Parameters;
    ParseFormalParameter(Parameters);
    FParameters := Saved;
    DeclareFormalParameters(Parameters);
  end;
  Parameters.DuplicateLocation := Within.DeclarationError.Location;
  FScope := SavedScope;
  Within.Leave;
  Result := ParseArrowFunctionLiteral(Parameters, Id, False);
  { the stack may have been too small }
  if EndPosition <> Stop then
    Result := nil;
end;

{ The function that sets the members of a class has no text of its own: all of the class is read again }
function TParser.ParseClassForMemberInitialization(Id: LongInt; ClassName: TAstRawString): TFunctionLiteral;
var
  State: TFunctionState;
  Within: TExpressionScope;
  Info: TClassInfo;
  SavedObjectLiteralScope: TScope;
begin
  EnterFunction(State, FOriginalScope.GetDeclarationScope);
  Within.EnterExpression(Self);
  FScope := FOriginalScope;
  RaiseLanguageMode(TLanguageMode.kStrict);
  SavedObjectLiteralScope := FObjectLiteralScope;
  FObjectLiteralScope := nil;
  StartClassInfo(Info);
  Info.IsAnonymous := ClassName.IsEmpty;
  { this is only about its members, so what it extends does not matter }
  Info.Extends := TLiteral.CreateOddball(TLiteralType.kNull, kNoSourcePosition);
  { the other one, if it came first }
  if FInfo.FunctionKind = TFunctionKind.kClassMembersInitializerFunctionPrecededByStatic then
    EnsureStaticElementsScope(Info, kNoSourcePosition, -1)
  else if FInfo.FunctionKind = TFunctionKind.kClassStaticInitializerFunctionPrecededByMember then
    EnsureInstanceMembersScope(Info, kNoSourcePosition, -1);
  FInfoId := Id - 1;
  { the text begins behind the opening brace }
  ParseClassLiteralBody(Info, ClassName, kNoSourcePosition, TToken.kEos);
  Result := nil;
  if not HasError then
  begin
    { one of the two functions is wanted }
    if IsClassStaticInitializerFunction(FInfo.FunctionKind) then
      Result := CreateStaticElementsInitializer(ClassName, Info)
    else
      Result := CreateInstanceMembersInitializer(ClassName, Info);
    { names within the members were noted in the class }
    Result.Scope.TakeUnresolvedReferencesFromParent;
  end;
  FObjectLiteralScope := SavedObjectLiteralScope;
  Within.ValidateExpression;
  Within.Leave;
  LeaveFunction(State);
  FInfo.MaxInfoId := FInfoId;
  if HasError then
    Result := nil;
end;

{ --- the end --- }

{ what is done once all is parsed }
procedure TParser.PostProcess(Literal: TFunctionLiteral);
var
  Scope: TDeclarationScope;
  Value: TExpression;
  I: LongInt;
begin
  Scope := Literal.Scope;
  Scope.IsHoistedInContext := FInfo.IsHoistedInContext;
  FInfo.LanguageMode := Literal.LanguageMode;
  if Scope.IsScriptScope then
    { other scripts can use them }
    for I := 0 to Scope.Locals.Count - 1 do
    begin
      Scope.Locals[I].SetIsUsed;
      Scope.Locals[I].SetMaybeAssigned;
    end;
  { what a script or eval gives is the value of its last statement }
  if (Scope.IsScriptScope or Scope.IsEvalScope) and not Scope.IsReplModeScope and
    not RewriteBody(FInfo, Scope, Literal.Body, Value) then
  begin
    SetStackOverflow;
    Exit;
  end;
  { now each name finds its variable }
  if Scope.Analyze(FErrors) then
    FInfo.Literal := Literal;
end;

{ a script as a whole }
procedure TParser.ParseProgram;
var
  Literal: TFunctionLiteral;
begin
  ActiveZone := FInfo.Zone;
  FInfo.Literal := nil;
  InitializeScopeChain;
  FScanner.Initialize;
  Literal := DoParseProgram;
  FInfo.SourceUrl := FScanner.SourceUrl.Text;
  FInfo.SourceMappingUrl := FScanner.SourceMappingUrl.Text;
  { without it there is an error }
  if Literal <> nil then
    PostProcess(Literal);
end;

{ one function, which was left for later }
procedure TParser.ParseFunctionAlone(Start, Stop, Id: LongInt; const Name: UnicodeString);
var
  RawName: TAstRawString;
  Literal: TFunctionLiteral;
  SkipsClass: Boolean;
begin
  ActiveZone := FInfo.Zone;
  FInfo.Literal := nil;
  InitializeScopeChain;
  RawName := FStrings.GetString(Name);
  FScanner.InitializeRange(Start, Stop);
  if IsClassInitializerFunction(FInfo.FunctionKind) then
    Literal := ParseClassForMemberInitialization(Id, RawName)
  else
  begin
    { it stands behind extends, where the private names of that class cannot be
      seen }
    SkipsClass := FInfo.PrivateNameLookupSkipsOuterClass and FOriginalScope.IsClassScope;
    if SkipsClass then
      FOriginalScope.AsClassScope.IsParsingHeritage := True;
    Literal := DoParseFunction(Start, Stop, Id, RawName);
    if SkipsClass then
      FOriginalScope.AsClassScope.IsParsingHeritage := False;
  end;
  if Literal <> nil then
    PostProcess(Literal);
end;
