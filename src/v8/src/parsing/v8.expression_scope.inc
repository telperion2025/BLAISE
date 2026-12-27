{ TExpressionScope and TAccumulationScope }

procedure TPossibleError.Clear;
begin
  Location := TScriptLocation.Invalid;
  Message := TMessageTemplate.kNone;
end;

{ the first error in the text is the one to be shown }
procedure TPossibleError.Keep(const ALocation: TScriptLocation; AMessage: TMessageTemplate);
begin
  if Location.IsValid then
    Exit;
  Location := ALocation;
  Message := AMessage;
end;

{ --- beginning and end --- }

{ begins an expression or a declaration, and makes it the innermost one }
procedure TExpressionScope.Enter(AParser: TParser; AKind: TExpressionScopeKind);
begin
  Parser := AParser;
  Parent := AParser.FExpressionScope;
  Kind := AKind;
  HasPossibleParameterInChain := CanBeParameterDeclaration or (Parent <> nil) and Parent.HasPossibleParameterInChain;
  HasPossibleArrowParameterInChain := IsArrowHead or (Parent <> nil) and Parent.HasPossibleArrowParameterInChain;
  { only as long as it is one expression within the other }
  HasAsyncArrowInChain := (AKind = TExpressionScopeKind.kMaybeAsyncArrowParameterDeclaration) or
    (Parent <> nil) and Parent.CanBeExpression and Parent.HasAsyncArrowInChain;
  { its variables are on top of the list of the parser }
  First := AParser.FTrackedVariables.Count;
  Stop := First;
  Errors[TExpressionErrorKind.kExpression].Clear;
  Errors[TExpressionErrorKind.kPattern].Clear;
  DeclarationError.Clear;
  AParser.FExpressionScope := @Self;
end;

{ what can only be an expression }
procedure TExpressionScope.EnterExpression(AParser: TParser);
begin
  Enter(AParser, TExpressionScopeKind.kExpression);
end;

{ what is in brackets: it is an arrow function if => comes behind it }
procedure TExpressionScope.EnterArrowHead(AParser: TParser; AFunctionKind: TFunctionKind;
  AFunctionLiteralId: LongInt);
begin
  { with async more is forbidden }
  if AFunctionKind = TFunctionKind.kArrowFunction then
    Enter(AParser, TExpressionScopeKind.kMaybeArrowParameterDeclaration)
  else
    Enter(AParser, TExpressionScopeKind.kMaybeAsyncArrowParameterDeclaration);
  FunctionLiteralId := AFunctionLiteralId;
  { until something else than a plain name comes }
  HasSimpleParameterList := True;
  UsesThis := False;
  AParser.FNextArrowFunction.StrictParameterError.Clear;
end;

{ the parameters of a function that is certainly one }
procedure TExpressionScope.EnterParameters(AParser: TParser);
begin
  Enter(AParser, TExpressionScopeKind.kParameterDeclaration);
end;

{ var, let or const }
procedure TExpressionScope.EnterVariables(AParser: TParser; AMode: TVariableMode; ANames: PAstStringList);
begin
  if IsLexicalVariableMode(AMode) then
    Enter(AParser, TExpressionScopeKind.kLexicalDeclaration)
  else
    Enter(AParser, TExpressionScopeKind.kVarDeclaration);
  Mode := AMode;
  Names := ANames;
  { where the declaration is written, while the parser may go into others }
  Scope := AParser.FScope;
end;

{ its variables are done with }
procedure TExpressionScope.Leave;
begin
  Parser.FTrackedVariables.Rewind(First);
  Parser.FExpressionScope := Parent;
end;

{ --- what it is --- }

{ the kinds are in an order that makes these questions simple }
function TExpressionScope.CanBeExpression: Boolean;
begin
  Result := Kind <= TExpressionScopeKind.kMaybeAsyncArrowParameterDeclaration;
end;

function TExpressionScope.CanBeDeclaration: Boolean;
begin
  Result := Kind >= TExpressionScopeKind.kMaybeArrowParameterDeclaration;
end;

function TExpressionScope.CanBeParameterDeclaration: Boolean;
begin
  Result := (Kind >= TExpressionScopeKind.kMaybeArrowParameterDeclaration) and
    (Kind <= TExpressionScopeKind.kParameterDeclaration);
end;

function TExpressionScope.IsCertainlyDeclaration: Boolean;
begin
  Result := Kind >= TExpressionScopeKind.kParameterDeclaration;
end;

function TExpressionScope.IsArrowHead: Boolean;
begin
  Result := (Kind = TExpressionScopeKind.kMaybeArrowParameterDeclaration) or
    (Kind = TExpressionScopeKind.kMaybeAsyncArrowParameterDeclaration);
end;

{ --- variables --- }

{ a name in the text. In an expression it is a use, in a declaration it becomes
  a variable }
function TExpressionScope.NewVariable(Name: TAstRawString; Position: LongInt): TVariableProxy;
var
  Variable, Masking: TVariable;
  Each: TScope;
  PassedThroughWith: Boolean;
  Tracked: TTrackedVariable;
begin
  Result := TVariableProxy.Create(Name, Position);
  if CanBeExpression then
  begin
    { the parameters of an arrow function are none that is to be looked for }
    if not CanBeDeclaration then
      Parser.FScope.AddUnresolved(Result);
    Tracked.Proxy := Result;
    Tracked.InitializerPosition := kNoSourcePosition;
    Parser.FTrackedVariables.Add(Tracked);
    Inc(Stop);
    Exit;
  end;
  Variable := Declare(Name, Position);
  if Kind = TExpressionScopeKind.kVarDeclaration then
  begin
    { var x = 1 in a catch (x) assigns to the x of the catch, and in a with perhaps to one of its object }
    PassedThroughWith := False;
    Each := Parser.FScope;
    while not Each.IsDeclarationScope do
    begin
      if Each.IsWithScope then
        PassedThroughWith := True
      else if Each.IsCatchScope then
      begin
        { only the catch declares names this way }
        Masking := Each.LookupLocal(Name);
        if Masking <> nil then
        begin
          Result.SetIsAssigned;
          { what the with has is only known at run time, so look for it then }
          if PassedThroughWith then
            Break;
          Result.BindTo(Masking);
          Masking.SetMaybeAssigned;
          Exit;
        end;
      end;
      Each := Each.OuterScope;
    end;
    { it has to be looked for by name }
    if PassedThroughWith then
    begin
      Parser.FScope.AddUnresolved(Result);
      Exit;
    end;
  end;
  Result.BindTo(Variable, Kind <> TExpressionScopeKind.kParameterDeclaration);
end;

{ makes the variable, and complains where that is not allowed }
function TExpressionScope.Declare(Name: TAstRawString; Position: LongInt): TVariable;
const
  kMaxNumFunctionLocals = 1 shl 23 - 1;
var
  WasAdded: Boolean;
begin
  { a parameter may be there twice in old code, which is remembered }
  if Kind = TExpressionScopeKind.kParameterDeclaration then
  begin
    Result := Parser.DeclareVariable(Name, TVariableKind.PARAMETER_VARIABLE, TVariableMode.kVar,
      DefaultInitializationFlag(TVariableMode.kVar), Parser.FScope, WasAdded, Position);
    if not WasAdded then
      DeclarationError.Keep(TScriptLocation.Create(Position, Position + Name.Length), TMessageTemplate.kParamDupe);
    Exit;
  end;
  Result := Parser.DeclareVariable(Name, TVariableKind.NORMAL_VARIABLE, Mode, DefaultInitializationFlag(Mode), Scope,
    WasAdded, Position);
  if WasAdded and (Scope.Variables.Count > kMaxNumFunctionLocals) then
    { there is no room for more in bytecode }
    Parser.ReportMessage(TMessageTemplate.kTooManyVariables);
  if Names <> nil then
    Names.Add(Name);
  { let let = 1 would be too confusing }
  if Kind = TExpressionScopeKind.kLexicalDeclaration then
  begin
    if Name = Parser.FStrings[TAstString.kLetString] then
      Parser.ReportMessageAt(TScriptLocation.Create(Position, Position + Name.Length),
        TMessageTemplate.kLetInLexicalBinding);
  end
  else if Parser.FFunctionState.LoopNestingDepth > 0 then
    { it may have been assigned to the time before }
    Result.SetMaybeAssigned;
end;

{ the last name that came is assigned to, as in x = 1 }
procedure TExpressionScope.MarkIdentifierAsAssigned;
begin
  if CanBeExpression and (Stop > First) then
    Parser.FTrackedVariables[Stop - 1].Proxy.SetIsAssigned;
end;

{ variables get the end of their first value, as they cannot be used before it }
function TExpressionScope.SetInitializers(Index, Position: LongInt): LongInt;
var
  I: LongInt;
begin
  if not CanBeExpression then
    Exit(Index);
  { there are none }
  if Stop = First then
    Exit(0);
  I := Stop - 1;
  while (I >= First + Index) and (Parser.FTrackedVariables[I].InitializerPosition = kNoSourcePosition) do
  begin
    Parser.FTrackedVariables.At(I).InitializerPosition := Position;
    Dec(I);
  end;
  Result := Stop - First - 1;
end;

{ --- errors --- }

{ there is no way that this is right, so the script has an error }
procedure TExpressionScope.Report(const Location: TScriptLocation; Message: TMessageTemplate);
begin
  Parser.ReportMessageAt(Location, Message);
end;

{ now it is known what it is, so the error counts }
procedure TExpressionScope.Validate(Which: TExpressionErrorKind);
begin
  if Errors[Which].Location.IsValid then
    Report(Errors[Which].Location, Errors[Which].Message);
end;

{ it was [a, b] = c: so errors of an array do not count }
procedure TExpressionScope.ValidateAsPattern(Expression: TExpression; Start, AStop: LongInt);
begin
  if not CanBeExpression then
    Exit;
  ValidatePattern(Expression, Start, AStop);
  Errors[TExpressionErrorKind.kExpression].Clear;
end;

{ it was an array: so errors of a pattern do not count }
procedure TExpressionScope.ValidateAsExpression;
begin
  if not CanBeExpression then
    Exit;
  Validate(TExpressionErrorKind.kExpression);
  Errors[TExpressionErrorKind.kPattern].Clear;
end;

{ for example await in the parameters of an async arrow function }
procedure TExpressionScope.RecordAsyncArrowParametersError(const Location: TScriptLocation;
  Message: TMessageTemplate);
var
  Each: PExpressionScope;
begin
  if not CanBeExpression or not HasAsyncArrowInChain then
    Exit;
  { each of them that is around }
  Each := @Self;
  while Each <> nil do
  begin
    if Each.Kind = TExpressionScopeKind.kMaybeAsyncArrowParameterDeclaration then
    begin
      Each.DeclarationError.Location := Location;
      Each.DeclarationError.Message := Message;
    end;
    Each := Each.Parent;
  end;
end;

{ yield and await may not be in the value that a parameter has by default }
procedure TExpressionScope.RecordParameterInitializerError(const Location: TScriptLocation;
  Message: TMessageTemplate);
var
  Each: PExpressionScope;
begin
  Each := @Self;
  { a certain function is around at the latest there }
  while Each.Kind <> TExpressionScopeKind.kParameterDeclaration do
  begin
    if not HasPossibleParameterInChain then
      Exit;
    if Each.CanBeParameterDeclaration then
    begin
      Each.DeclarationError.Location := Location;
      Each.DeclarationError.Message := Message;
    end;
    Each := Each.Parent;
    if Each = nil then
      Exit;
  end;
  Report(Location, Message);
end;

{ this in the parameters of arrow functions, which take it from outside }
procedure TExpressionScope.RecordThisUse;
var
  Each: PExpressionScope;
begin
  Each := @Self;
  while Each <> nil do
  begin
    if Each.IsArrowHead then
      Each.UsesThis := True;
    Each := Each.Parent;
  end;
end;

{ what cannot be on the left of = }
procedure TExpressionScope.RecordPatternError(const Location: TScriptLocation; Message: TMessageTemplate);
begin
  if IsCertainlyDeclaration then
    Report(Location, Message)
  else
    Errors[TExpressionErrorKind.kPattern].Keep(Location, Message);
end;

{ names that are only forbidden if the function is strict, which its body may
  say }
procedure TExpressionScope.RecordStrictModeParameterError(const Location: TScriptLocation;
  Message: TMessageTemplate);
begin
  if not CanBeParameterDeclaration then
    Exit;
  { strict already }
  if Kind = TExpressionScopeKind.kParameterDeclaration then
  begin
    if Parser.IsStrict then
      Report(Location, Message)
    else
    begin
      Parser.FParameters.StrictError.Location := Location;
      Parser.FParameters.StrictError.Message := Message;
    end;
  end
  { it may still become an arrow function }
  else
  begin
    Parser.FNextArrowFunction.StrictParameterError.Location := Location;
    Parser.FNextArrowFunction.StrictParameterError.Message := Message;
  end;
end;

{ what cannot be a parameter or a variable }
procedure TExpressionScope.RecordDeclarationError(const Location: TScriptLocation; Message: TMessageTemplate);
begin
  if not CanBeDeclaration then
    Exit;
  if IsCertainlyDeclaration then
    Report(Location, Message)
  else
  begin
    DeclarationError.Location := Location;
    DeclarationError.Message := Message;
  end;
end;

{ what cannot be an expression, such as a = 1 within the brackets of an object }
procedure TExpressionScope.RecordExpressionError(const Location: TScriptLocation; Message: TMessageTemplate);
begin
  if CanBeExpression then
    Errors[TExpressionErrorKind.kExpression].Keep(Location, Message);
end;

{ arrow functions have other rules if there is more than plain names }
procedure TExpressionScope.RecordNonSimpleParameter;
begin
  if IsArrowHead then
    HasSimpleParameterList := False;
end;

{ --- the end of an expression --- }

{ how it ends: as an expression }
procedure TExpressionScope.ValidateExpression;
begin
  Validate(TExpressionErrorKind.kExpression);
end;

{ how it ends: as a pattern, which assigns to all in it }
procedure TExpressionScope.ValidatePattern(Expression: TExpression; Start, AStop: LongInt);
var
  I: LongInt;
begin
  Validate(TExpressionErrorKind.kPattern);
  { ([a]) = 1 is not allowed }
  if Expression.IsParenthesized then
    Report(TScriptLocation.Create(Start, AStop), TMessageTemplate.kInvalidDestructuringTarget);
  for I := First to Stop - 1 do
    Parser.FTrackedVariables[I].Proxy.SetIsAssigned;
end;

{ for (x in y): x must be something that can be assigned to }
function TExpressionScope.ValidateAndRewriteReference(Expression: TExpression; Start, AStop: LongInt): TExpression;
begin
  if Parser.IsAssignableIdentifier(Expression) then
  begin
    MarkIdentifierAsAssigned;
    Exit(Expression);
  end;
  { a.b or a[b], whose parts are expressions }
  if Expression.IsProperty then
  begin
    ValidateExpression;
    Exit(Expression);
  end;
  Result := Parser.RewriteInvalidReferenceExpression(Expression, Start, AStop, TMessageTemplate.kInvalidLhsInFor,
    False);
end;

{ how it ends: it was only an expression in brackets }
procedure TExpressionScope.ValidateNoArrowHead;
var
  I: LongInt;
begin
  Parser.FNextArrowFunction.StrictParameterError.Clear;
  ValidateExpression;
  { nothing around it waits for the names }
  if (Parent = nil) or not Parent.CanBeExpression then
    Exit;
  { it can only be an expression, so its names are looked for }
  if not Parent.CanBeDeclaration then
    for I := First to Stop - 1 do
      Parser.FScope.AddUnresolved(Parser.FTrackedVariables[I].Proxy);
  { the names go to the one around it }
  Parent.Stop := Stop;
  First := Stop;
end;

{ how it ends: => came, so all names in it are parameters }
function TExpressionScope.ValidateAndCreateScope: TDeclarationScope;
var
  VariableMode: TVariableMode;
  Tracked: TTrackedVariable;
  WasAdded: Boolean;
  I: LongInt;
begin
  if Kind = TExpressionScopeKind.kMaybeAsyncArrowParameterDeclaration then
    Result := Parser.NewFunctionScope(TFunctionKind.kAsyncArrowFunction)
  else
    Result := Parser.NewFunctionScope(TFunctionKind.kArrowFunction);
  { it cannot be one }
  if DeclarationError.Location.IsValid then
  begin
    Report(DeclarationError.Location, DeclarationError.Message);
    Exit;
  end;
  { its parameters are patterns }
  Validate(TExpressionErrorKind.kPattern);
  { let, as a default value can use the parameters before it }
  if HasSimpleParameterList then
    VariableMode := TVariableMode.kVar
  else
  begin
    VariableMode := TVariableMode.kLet;
    Result.HasSimpleParameterList := False;
  end;
  for I := First to Stop - 1 do
  begin
    Tracked := Parser.FTrackedVariables[I];
    { they are declared, not assigned to }
    Tracked.Proxy.ClearIsAssigned;
    Parser.DeclareAndBindVariable(Tracked.Proxy, TVariableKind.PARAMETER_VARIABLE, VariableMode, Result, WasAdded,
      Tracked.InitializerPosition, not HasSimpleParameterList);
    if not WasAdded then
      Report(Tracked.Proxy.Location, TMessageTemplate.kParamDupe);
  end;
  { now it is known which function uses it }
  if UsesThis then
    Result.UsesThis;
end;

{ --- TAccumulationScope --- }

{ takes the errors that were there before, so that each expression begins
  without any }
procedure TAccumulationScope.Enter(AScope: PExpressionScope);
var
  Each: TExpressionErrorKind;
begin
  Scope := nil;
  if (AScope = nil) or not AScope.CanBeExpression then
    Exit;
  Scope := AScope;
  for Each := Low(TExpressionErrorKind) to High(TExpressionErrorKind) do
  begin
    Errors[Each] := Scope.Errors[Each];
    Scope.Errors[Each].Clear;
  end;
end;

{ after each expression: keeps the first error of each kind }
procedure TAccumulationScope.Accumulate;
var
  Each: TExpressionErrorKind;
begin
  if Scope = nil then
    Exit;
  for Each := Low(TExpressionErrorKind) to High(TExpressionErrorKind) do
  begin
    if not Errors[Each].Location.IsValid then
      Errors[Each] := Scope.Errors[Each];
    Scope.Errors[Each].Clear;
  end;
end;

{ this one is certainly an expression }
procedure TAccumulationScope.ValidateExpression;
begin
  if Scope = nil then
    Exit;
  Scope.ValidateExpression;
  Scope.Errors[TExpressionErrorKind.kPattern].Clear;
end;

{ the errors go back to where they belong }
procedure TAccumulationScope.Leave;
var
  Each: TExpressionErrorKind;
begin
  if Scope = nil then
    Exit;
  Accumulate;
  for Each := Low(TExpressionErrorKind) to High(TExpressionErrorKind) do
    if Errors[Each].Location.IsValid then
      Scope.Errors[Each] := Errors[Each];
end;
