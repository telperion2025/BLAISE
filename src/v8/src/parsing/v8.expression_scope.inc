{ TExpressionScope and TAccumulationScope }

procedure TPossibleError.Clear;
begin
  Location := TScriptLocation.Invalid;
  Message := TMessageTemplate.kNone;
end;

procedure TPossibleError.Keep(const ALocation: TScriptLocation; AMessage: TMessageTemplate);
begin
  if Location.IsValid then
    Exit;
  Location := ALocation;
  Message := AMessage;
end;

{ --- beginning and end --- }

procedure TExpressionScope.Enter(AParser: TParser; AKind: TExpressionScopeKind);
begin
  Parser := AParser;
  Parent := AParser.FExpressionScope;
  Kind := AKind;
  HasPossibleParameterInChain := CanBeParameterDeclaration or (Parent <> nil) and Parent.HasPossibleParameterInChain;
  HasPossibleArrowParameterInChain := IsArrowHead or (Parent <> nil) and Parent.HasPossibleArrowParameterInChain;
  HasAsyncArrowInChain := (AKind = TExpressionScopeKind.kMaybeAsyncArrowParameterDeclaration) or
    (Parent <> nil) and Parent.CanBeExpression and Parent.HasAsyncArrowInChain;
  First := AParser.FTrackedVariables.Count;
  Stop := First;
  Errors[TExpressionErrorKind.kExpression].Clear;
  Errors[TExpressionErrorKind.kPattern].Clear;
  DeclarationError.Clear;
  AParser.FExpressionScope := @Self;
end;

procedure TExpressionScope.EnterExpression(AParser: TParser);
begin
  Enter(AParser, TExpressionScopeKind.kExpression);
end;

procedure TExpressionScope.EnterArrowHead(AParser: TParser; AFunctionKind: TFunctionKind;
  AFunctionLiteralId: LongInt);
begin
  if AFunctionKind = TFunctionKind.kArrowFunction then
    Enter(AParser, TExpressionScopeKind.kMaybeArrowParameterDeclaration)
  else
    Enter(AParser, TExpressionScopeKind.kMaybeAsyncArrowParameterDeclaration);
  FunctionLiteralId := AFunctionLiteralId;
  HasSimpleParameterList := True;
  UsesThis := False;
  AParser.FNextArrowFunction.StrictParameterError.Clear;
end;

procedure TExpressionScope.EnterParameters(AParser: TParser);
begin
  Enter(AParser, TExpressionScopeKind.kParameterDeclaration);
end;

procedure TExpressionScope.EnterVariables(AParser: TParser; AMode: TVariableMode; ANames: PAstStringList);
begin
  if IsLexicalVariableMode(AMode) then
    Enter(AParser, TExpressionScopeKind.kLexicalDeclaration)
  else
    Enter(AParser, TExpressionScopeKind.kVarDeclaration);
  Mode := AMode;
  Names := ANames;
  Scope := AParser.FScope;
end;

procedure TExpressionScope.Leave;
begin
  Parser.FTrackedVariables.Rewind(First);
  Parser.FExpressionScope := Parent;
end;

{ --- what it is --- }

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
        Masking := Each.LookupLocal(Name);
        if Masking <> nil then
        begin
          Result.SetIsAssigned;
          if PassedThroughWith then
            Break;
          Result.BindTo(Masking);
          Masking.SetMaybeAssigned;
          Exit;
        end;
      end;
      Each := Each.OuterScope;
    end;
    if PassedThroughWith then
    begin
      Parser.FScope.AddUnresolved(Result);
      Exit;
    end;
  end;
  Result.BindTo(Variable, Kind <> TExpressionScopeKind.kParameterDeclaration);
end;

function TExpressionScope.Declare(Name: TAstRawString; Position: LongInt): TVariable;
const
  kMaxNumFunctionLocals = 1 shl 23 - 1;
var
  WasAdded: Boolean;
begin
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
    Parser.ReportMessage(TMessageTemplate.kTooManyVariables);
  if Names <> nil then
    Names.Add(Name);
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

procedure TExpressionScope.MarkIdentifierAsAssigned;
begin
  if CanBeExpression and (Stop > First) then
    Parser.FTrackedVariables[Stop - 1].Proxy.SetIsAssigned;
end;

function TExpressionScope.SetInitializers(Index, Position: LongInt): LongInt;
var
  I: LongInt;
begin
  if not CanBeExpression then
    Exit(Index);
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

procedure TExpressionScope.Report(const Location: TScriptLocation; Message: TMessageTemplate);
begin
  Parser.ReportMessageAt(Location, Message);
end;

procedure TExpressionScope.Validate(Which: TExpressionErrorKind);
begin
  if Errors[Which].Location.IsValid then
    Report(Errors[Which].Location, Errors[Which].Message);
end;

procedure TExpressionScope.ValidateAsPattern(Expression: TExpression; Start, AStop: LongInt);
begin
  if not CanBeExpression then
    Exit;
  ValidatePattern(Expression, Start, AStop);
  Errors[TExpressionErrorKind.kExpression].Clear;
end;

procedure TExpressionScope.ValidateAsExpression;
begin
  if not CanBeExpression then
    Exit;
  Validate(TExpressionErrorKind.kExpression);
  Errors[TExpressionErrorKind.kPattern].Clear;
end;

procedure TExpressionScope.RecordAsyncArrowParametersError(const Location: TScriptLocation;
  Message: TMessageTemplate);
var
  Each: PExpressionScope;
begin
  if not CanBeExpression or not HasAsyncArrowInChain then
    Exit;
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

procedure TExpressionScope.RecordParameterInitializerError(const Location: TScriptLocation;
  Message: TMessageTemplate);
var
  Each: PExpressionScope;
begin
  Each := @Self;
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

procedure TExpressionScope.RecordPatternError(const Location: TScriptLocation; Message: TMessageTemplate);
begin
  if IsCertainlyDeclaration then
    Report(Location, Message)
  else
    Errors[TExpressionErrorKind.kPattern].Keep(Location, Message);
end;

procedure TExpressionScope.RecordStrictModeParameterError(const Location: TScriptLocation;
  Message: TMessageTemplate);
begin
  if not CanBeParameterDeclaration then
    Exit;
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
  else
  begin
    Parser.FNextArrowFunction.StrictParameterError.Location := Location;
    Parser.FNextArrowFunction.StrictParameterError.Message := Message;
  end;
end;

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

procedure TExpressionScope.RecordExpressionError(const Location: TScriptLocation; Message: TMessageTemplate);
begin
  if CanBeExpression then
    Errors[TExpressionErrorKind.kExpression].Keep(Location, Message);
end;

procedure TExpressionScope.RecordNonSimpleParameter;
begin
  if IsArrowHead then
    HasSimpleParameterList := False;
end;

{ --- the end of an expression --- }

procedure TExpressionScope.ValidateExpression;
begin
  Validate(TExpressionErrorKind.kExpression);
end;

procedure TExpressionScope.ValidatePattern(Expression: TExpression; Start, AStop: LongInt);
var
  I: LongInt;
begin
  Validate(TExpressionErrorKind.kPattern);
  if Expression.IsParenthesized then
    Report(TScriptLocation.Create(Start, AStop), TMessageTemplate.kInvalidDestructuringTarget);
  for I := First to Stop - 1 do
    Parser.FTrackedVariables[I].Proxy.SetIsAssigned;
end;

function TExpressionScope.ValidateAndRewriteReference(Expression: TExpression; Start, AStop: LongInt): TExpression;
begin
  if Parser.IsAssignableIdentifier(Expression) then
  begin
    MarkIdentifierAsAssigned;
    Exit(Expression);
  end;
  if Expression.IsProperty then
  begin
    ValidateExpression;
    Exit(Expression);
  end;
  Result := Parser.RewriteInvalidReferenceExpression(Expression, Start, AStop, TMessageTemplate.kInvalidLhsInFor,
    False);
end;

procedure TExpressionScope.ValidateNoArrowHead;
var
  I: LongInt;
begin
  Parser.FNextArrowFunction.StrictParameterError.Clear;
  ValidateExpression;
  if (Parent = nil) or not Parent.CanBeExpression then
    Exit;
  if not Parent.CanBeDeclaration then
    for I := First to Stop - 1 do
      Parser.FScope.AddUnresolved(Parser.FTrackedVariables[I].Proxy);
  Parent.Stop := Stop;
  First := Stop;
end;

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
  if DeclarationError.Location.IsValid then
  begin
    Report(DeclarationError.Location, DeclarationError.Message);
    Exit;
  end;
  Validate(TExpressionErrorKind.kPattern);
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
  if UsesThis then
    Result.UsesThis;
end;

{ --- TAccumulationScope --- }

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

procedure TAccumulationScope.ValidateExpression;
begin
  if Scope = nil then
    Exit;
  Scope.ValidateExpression;
  Scope.Errors[TExpressionErrorKind.kPattern].Clear;
end;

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
