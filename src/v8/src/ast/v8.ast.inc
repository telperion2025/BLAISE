{ v8.ast: the variables and the nodes of the syntax tree. After Chromium 150's v8/src/ast/variables.cc and ast.cc. }

{ a var is undefined from the beginning, a let must not be used before its declaration is reached }
function DefaultInitializationFlag(Mode: TVariableMode): TInitializationFlag;
begin
  if Mode = TVariableMode.kVar then
    Result := TInitializationFlag.kCreatedInitialized
  else
    Result := TInitializationFlag.kNeedsInitialization;
end;

{$push}{$Q-}{$R-}
{ mixes the bits of a number, so that numbers close to each other end up far apart }
function ComputeLongHash(Key: QWord): LongWord;
begin
  Key := not Key + Key shl 18;
  Key := Key xor Key shr 31;
  Key := Key * 21;
  Key := Key xor Key shr 11;
  Key := Key + Key shl 6;
  Key := Key xor Key shr 22;
  Result := LongWord(Key and $3FFFFFFF);
end;
{$pop}

{ --- TVariable --- }

constructor TVariable.Create(AScope: TScope; AName: TAstRawString; AMode: TVariableMode; AKind: TVariableKind;
  AInitializationFlag: TInitializationFlag; AMaybeAssigned: TMaybeAssignedFlag; AIsStatic: Boolean);
begin
  FScope := AScope;
  FName := AName;
  FLocalIfNotShadowed := nil;
  FIndex := -1;
  FInitializerPosition := kNoSourcePosition;
  FMode := AMode;
  FKind := AKind;
  FLocation := TVariableLocation.UNALLOCATED;
  FInitializationFlag := AInitializationFlag;
  FMaybeAssigned := AMaybeAssigned;
  FIsStatic := AIsStatic;
  FHasForcedContextAllocation := False;
  FIsUsed := False;
  FHoleInitialization := [];
  FHoleCheckState := THoleCheckState.kUncached;
  FHoleCheckBitmapIndex := 0;
end;

{ it must live in a context, as something may outlive the function }
procedure TVariable.ForceContextAllocation;
begin
  FHasForcedContextAllocation := True;
end;

procedure TVariable.SetIsUsed;
begin
  FIsUsed := True;
end;

procedure TVariable.ClearMaybeAssigned;
begin
  FMaybeAssigned := TMaybeAssignedFlag.kNotAssigned;
end;

procedure TVariable.SetMaybeAssigned;
begin
  { a const stays what it is }
  if IsImmutableLexicalVariableMode(FMode) or FName.IsPrivateName then
    Exit;
  { a dynamic one may mean this one }
  if (FLocalIfNotShadowed <> nil) and (FMaybeAssigned = TMaybeAssignedFlag.kNotAssigned) then
    FLocalIfNotShadowed.SetMaybeAssigned;
  FMaybeAssigned := TMaybeAssignedFlag.kMaybeAssigned;
end;

function TVariable.RequiresBrandCheck: Boolean;
begin
  Result := IsPrivateMethodOrAccessorVariableMode(FMode);
end;

function TVariable.IsUnallocated: Boolean;
begin
  Result := FLocation = TVariableLocation.UNALLOCATED;
end;

function TVariable.IsParameter: Boolean;
begin
  Result := FLocation = TVariableLocation.PARAMETER;
end;

function TVariable.IsStackLocal: Boolean;
begin
  Result := FLocation = TVariableLocation.LOCAL;
end;

function TVariable.IsStackAllocated: Boolean;
begin
  Result := IsParameter or IsStackLocal;
end;

function TVariable.IsContextSlot: Boolean;
begin
  Result := FLocation = TVariableLocation.CONTEXT;
end;

function TVariable.IsLookupSlot: Boolean;
begin
  Result := FLocation = TVariableLocation.LOOKUP;
end;

{ these are properties of window, or whatever the global object is }
function TVariable.IsGlobalObjectProperty: Boolean;
begin
  Result := (IsDynamicVariableMode(FMode) or (FMode = TVariableMode.kVar)) and (FScope <> nil) and
    FScope.IsScriptScope;
end;

function TVariable.IsReplGlobal: Boolean;
begin
  Result := FScope.IsReplModeScope and IsLexicalVariableMode(FMode);
end;

function TVariable.IsDynamic: Boolean;
begin
  Result := IsDynamicVariableMode(FMode);
end;

{ on the stack it is only marked if an analysis has found that somebody may look too early }
function TVariable.BindingNeedsInit: Boolean;
begin
  Result := (FHoleInitialization <> []) or
    not IsStackAllocated and (FInitializationFlag = TInitializationFlag.kNeedsInitialization);
end;

procedure TVariable.ForceHoleInitialization(Flags: THoleInitializations);
begin
  FHoleInitialization := FHoleInitialization + Flags;
end;

{ to the name of a function in itself nothing can be assigned, and old code is not told }
function TVariable.ThrowOnConstAssignment(LanguageMode: TLanguageMode): Boolean;
begin
  Result := (FKind <> TVariableKind.SLOPPY_FUNCTION_NAME_VARIABLE) or (LanguageMode = TLanguageMode.kStrict);
end;

function TVariable.IsThis: Boolean;
begin
  Result := FKind = TVariableKind.THIS_VARIABLE;
end;

function TVariable.IsSloppyBlockFunction: Boolean;
begin
  Result := FKind = TVariableKind.SLOPPY_BLOCK_FUNCTION_VARIABLE;
end;

function TVariable.HasLocalIfNotShadowed: Boolean;
begin
  Result := FLocalIfNotShadowed <> nil;
end;

{ this has the index before the first parameter }
function TVariable.IsReceiver: Boolean;
begin
  Result := FIndex = -1;
end;

function TVariable.IsExport: Boolean;
begin
  Result := FIndex > 0;
end;

{ its final place }
procedure TVariable.AllocateTo(ALocation: TVariableLocation; AIndex: LongInt);
begin
  FLocation := ALocation;
  FIndex := AIndex;
end;

{ with patterns and default values a parameter is like a let: it cannot be used too early }
procedure TVariable.MakeParameterNonSimple;
begin
  FMode := TVariableMode.kLet;
  FInitializationFlag := TInitializationFlag.kNeedsInitialization;
  FIsUsed := True;
end;

{ --- TVariableMap --- }

const
  { up to so many are looked through one by one }
  kMaxLinearVariables = 8;

function TVariableMap.GetItem(Index: LongInt): TVariable;
begin
  Result := FItems[Index];
end;

function TVariableMap.Count: LongInt;
begin
  Result := FItems.Count;
end;

{ the first free place from the one that the hash gives }
procedure TVariableMap.AddToTable(Index: LongInt);
var
  Place: LongWord;
begin
  Place := FItems[Index].FName.Hash and FTableMask;
  { 0 is free }
  while FTable[Place] <> 0 do
    Place := (Place + 1) and FTableMask;
  FTable[Place] := Index + 1;
end;

procedure TVariableMap.MakeTable;
var
  Size: LongWord;
  I: LongInt;
begin
  FTable := nil;
  { for a few names a table costs more than it saves }
  if FItems.Count <= kMaxLinearVariables then
    Exit;
  Size := 32;
  while Size < LongWord(FItems.Count) * 3 do
    Size := Size * 2;
  FTableMask := Size - 1;
  FTable := ActiveZone.Allocate(Size * SizeOf(LongInt));
  FillChar(FTable^, Size * SizeOf(LongInt), 0);
  for I := 0 to FItems.Count - 1 do
    AddToTable(I);
end;

{ names are the same if they are at the same address }
function TVariableMap.Lookup(Name: TAstRawString): TVariable;
var
  I: LongInt;
  Place: LongWord;
begin
  if FTable = nil then
  begin
    for I := 0 to FItems.Count - 1 do
      if FItems[I].FName = Name then
        Exit(FItems[I]);
    Exit(nil);
  end;
  Place := Name.Hash and FTableMask;
  while FTable[Place] <> 0 do
  begin
    Result := FItems[FTable[Place] - 1];
    if Result.FName = Name then
      Exit;
    Place := (Place + 1) and FTableMask;
  end;
  Result := nil;
end;

procedure TVariableMap.Add(Variable: TVariable);
var
  I: LongInt;
begin
  { replaces the old one }
  if Lookup(Variable.FName) <> nil then
  begin
    for I := 0 to FItems.Count - 1 do
      if FItems[I].FName = Variable.FName then
        FItems[I] := Variable;
    Exit;
  end;
  FItems.Add(Variable);
  { a third of the places stays free at least }
  if (FTable <> nil) and (LongWord(FItems.Count) * 3 <= (FTableMask + 1) * 2) then
    AddToTable(FItems.Count - 1)
  else
    MakeTable;
end;

function TVariableMap.Declare(Scope: TScope; Name: TAstRawString; Mode: TVariableMode; Kind: TVariableKind;
  InitializationFlag: TInitializationFlag; MaybeAssigned: TMaybeAssignedFlag; IsStatic: Boolean;
  out WasAdded: Boolean): TVariable;
begin
  Result := Lookup(Name);
  WasAdded := Result = nil;
  if not WasAdded then
    Exit;
  Result := TVariable.Create(Scope, Name, Mode, Kind, InitializationFlag, MaybeAssigned, IsStatic);
  Add(Result);
end;

{ all others are written over the same memory }
procedure TVariableMap.Remove(Variable: TVariable);
var
  Rest: TZoneList<TVariable>;
  I: LongInt;
begin
  Rest := FItems;
  Rest.Rewind(0);
  for I := 0 to FItems.Count - 1 do
    if FItems[I].FName <> Variable.FName then
      Rest.Add(FItems[I]);
  FItems := Rest;
  MakeTable;
end;

{ those that only stood for what was not found yet }
procedure TVariableMap.RemoveDynamic;
var
  Rest: TZoneList<TVariable>;
  I: LongInt;
begin
  Rest := FItems;
  Rest.Rewind(0);
  for I := 0 to FItems.Count - 1 do
    if not FItems[I].IsDynamic then
      Rest.Add(FItems[I]);
  FItems := Rest;
  MakeTable;
end;

{ --- TAstNode --- }

constructor TAstNode.Create(ANodeType: TNodeType; APosition: LongInt);
begin
  FNodeType := ANodeType;
  FPosition := APosition;
end;

function TAstNode.IsIterationStatement: Boolean;
begin
  Result := (FNodeType >= TNodeType.kDoWhileStatement) and (FNodeType <= TNodeType.kForOfStatement);
end;

function TAstNode.IsLiteral: Boolean;
begin
  Result := FNodeType = TNodeType.kLiteral;
end;

function TAstNode.IsProperty: Boolean;
begin
  Result := FNodeType = TNodeType.kProperty;
end;

function TAstNode.IsVariableProxy: Boolean;
begin
  Result := FNodeType = TNodeType.kVariableProxy;
end;

function TAstNode.IsAssignment: Boolean;
begin
  Result := FNodeType = TNodeType.kAssignment;
end;

function TAstNode.IsFunctionLiteral: Boolean;
begin
  Result := FNodeType = TNodeType.kFunctionLiteral;
end;

function TAstNode.IsClassLiteral: Boolean;
begin
  Result := FNodeType = TNodeType.kClassLiteral;
end;

function TAstNode.IsFailureExpression: Boolean;
begin
  Result := FNodeType = TNodeType.kFailureExpression;
end;

function TAstNode.IsSpread: Boolean;
begin
  Result := FNodeType = TNodeType.kSpread;
end;

function TAstNode.IsEmptyStatement: Boolean;
begin
  Result := FNodeType = TNodeType.kEmptyStatement;
end;

{ --- TExpression --- }

{ what can be assigned to }
function TExpression.IsValidReferenceExpression: Boolean;
begin
  Result := IsProperty or IsVariableProxy and not TVariableProxy(Self).FIsNewTarget;
end;

function TExpression.IsPrivateName: Boolean;
begin
  Result := IsVariableProxy and TVariableProxy(Self).FName.IsPrivateName;
end;

{ also right for texts and numbers: does it count as true? }
function TExpression.ToBooleanIsTrue: Boolean;
begin
  Result := IsLiteral and TLiteral(Self).ToBooleanIsTrue;
end;

function TExpression.ToBooleanIsFalse: Boolean;
begin
  Result := IsLiteral and not TLiteral(Self).ToBooleanIsTrue;
end;

function TExpression.IsPropertyName: Boolean;
begin
  Result := IsLiteral and TLiteral(Self).IsPropertyName;
end;

{ it can still get a name from what it is assigned to }
function TExpression.IsAnonymousFunctionDefinition: Boolean;
begin
  Result := IsFunctionLiteral and TFunctionLiteral(Self).IsAnonymousExpression or
    IsClassLiteral and TClassLiteral(Self).FIsAnonymousExpression;
end;

function TExpression.IsConciseMethodDefinition: Boolean;
begin
  Result := IsFunctionLiteral and IsConciseMethod(TFunctionLiteral(Self).Kind);
end;

function TExpression.IsAccessorFunctionDefinition: Boolean;
begin
  Result := IsFunctionLiteral and IsAccessorFunction(TFunctionLiteral(Self).Kind);
end;

function TExpression.IsSmiLiteral: Boolean;
begin
  Result := IsLiteral and (TLiteral(Self).FLiteralType = TLiteralType.kSmi);
end;

function TExpression.IsNumberLiteral: Boolean;
begin
  Result := IsLiteral and TLiteral(Self).IsNumber;
end;

function TExpression.IsStringLiteral: Boolean;
begin
  Result := IsLiteral and (TLiteral(Self).FLiteralType = TLiteralType.kString);
end;

function TExpression.IsConsStringLiteral: Boolean;
begin
  Result := IsLiteral and (TLiteral(Self).FLiteralType = TLiteralType.kConsString);
end;

function TExpression.IsNullLiteral: Boolean;
begin
  Result := IsLiteral and (TLiteral(Self).FLiteralType = TLiteralType.kNull);
end;

function TExpression.IsBooleanLiteral: Boolean;
begin
  Result := IsLiteral and (TLiteral(Self).FLiteralType = TLiteralType.kBoolean);
end;

function TExpression.IsTheHoleLiteral: Boolean;
begin
  Result := IsLiteral and (TLiteral(Self).FLiteralType = TLiteralType.kTheHole);
end;

function TExpression.IsUndefinedLiteral: Boolean;
var
  Proxy: TVariableProxy absolute Self;
begin
  if IsLiteral then
    Exit(TLiteral(Self).FLiteralType = TLiteralType.kUndefined);
  { the global undefined can only be told by its name }
  Result := IsVariableProxy and (Proxy.FVariable <> nil) and Proxy.FVariable.IsUnallocated and
    Proxy.FName.IsOneByteEqualTo('undefined');
end;

function TExpression.IsNullOrUndefinedLiteral: Boolean;
begin
  Result := IsNullLiteral or IsUndefinedLiteral;
end;

function TExpression.IsLiteralButNotNullOrUndefined: Boolean;
begin
  Result := IsLiteral and not IsNullOrUndefinedLiteral;
end;

{ can it be written down as data, without running anything? }
function TExpression.IsCompileTimeValue: Boolean;
begin
  Result := IsLiteral or (AsMaterializedLiteral <> nil) and AsMaterializedLiteral.IsSimple;
end;

function TExpression.IsPattern: Boolean;
begin
  Result := (FNodeType = TNodeType.kObjectLiteral) or (FNodeType = TNodeType.kArrayLiteral);
end;

{ the three kinds that make a new object each time }
function TExpression.AsMaterializedLiteral: TMaterializedLiteral;
begin
  if (FNodeType >= TNodeType.kRegExpLiteral) and (FNodeType <= TNodeType.kArrayLiteral) then
    Result := TMaterializedLiteral(Self)
  else
    Result := nil;
end;

procedure TExpression.MarkParenthesized;
begin
  FIsParenthesized := True;
end;

procedure TExpression.ClearParenthesized;
begin
  FIsParenthesized := False;
end;

{ --- statements --- }

{ a block has no position, as nothing of it can fail }
constructor TBlock.Create(AIgnoreCompletionValue: Boolean; AIsBreakable: Boolean);
begin
  inherited Create(TNodeType.kBlock, kNoSourcePosition);
  FIgnoreCompletionValue := AIgnoreCompletionValue;
  FIsBreakable := AIsBreakable;
end;

constructor TBlock.Create(AIgnoreCompletionValue: Boolean; const AStatements: TStatementList);
begin
  Create(AIgnoreCompletionValue);
  Statements := AStatements;
end;

{ gives the parameters their default values }
constructor TBlock.CreateForParameters(const AStatements: TStatementList);
begin
  Create(True, AStatements);
  FIsInitializationBlockForParameters := True;
end;

constructor TVariableDeclaration.Create(APosition: LongInt; ANestedScope: TScope);
begin
  inherited Create(TNodeType.kVariableDeclaration, APosition);
  FNestedScope := ANestedScope;
end;

constructor TFunctionDeclaration.Create(AFunction: TFunctionLiteral; APosition: LongInt);
begin
  inherited Create(TNodeType.kFunctionDeclaration, APosition);
  FFunction := AFunction;
end;

{ a loop is made before its parts, as break and continue within it refer to it }
constructor TDoWhileStatement.Create(APosition: LongInt);
begin
  inherited Create(TNodeType.kDoWhileStatement, APosition);
end;

procedure TDoWhileStatement.Initialize(ACondition: TExpression; ABody: TStatement);
begin
  FCondition := ACondition;
  FBody := ABody;
end;

constructor TWhileStatement.Create(APosition: LongInt);
begin
  inherited Create(TNodeType.kWhileStatement, APosition);
end;

procedure TWhileStatement.Initialize(ACondition: TExpression; ABody: TStatement);
begin
  FCondition := ACondition;
  FBody := ABody;
end;

constructor TForStatement.Create(APosition: LongInt);
begin
  inherited Create(TNodeType.kForStatement, APosition);
end;

procedure TForStatement.Initialize(AInit: TStatement; ACondition: TExpression; ANext, ABody: TStatement);
begin
  FInit := AInit;
  FCondition := ACondition;
  FNext := ANext;
  FBody := ABody;
end;

procedure TForEachStatement.Initialize(AEach, ASubject: TExpression; ABody: TStatement; ASubjectScope: TScope);
begin
  FEach := AEach;
  FSubject := ASubject;
  FBody := ABody;
  FSubjectScope := ASubjectScope;
end;

constructor TForInStatement.Create(APosition: LongInt);
begin
  inherited Create(TNodeType.kForInStatement, APosition);
end;

constructor TForOfStatement.Create(APosition: LongInt; AIsAsync: Boolean);
begin
  inherited Create(TNodeType.kForOfStatement, APosition);
  FIsAsync := AIsAsync;
end;

constructor TExpressionStatement.Create(AExpression: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kExpressionStatement, APosition);
  FExpression := AExpression;
end;

constructor TDebuggerStatement.Create(APosition: LongInt);
begin
  inherited Create(TNodeType.kDebuggerStatement, APosition);
end;

constructor TContinueStatement.Create(ATarget: TIterationStatement; APosition: LongInt);
begin
  inherited Create(TNodeType.kContinueStatement, APosition);
  FTarget := ATarget;
end;

constructor TBreakStatement.Create(ATarget: TBreakableStatement; APosition: LongInt);
begin
  inherited Create(TNodeType.kBreakStatement, APosition);
  FTarget := ATarget;
end;

constructor TReturnStatement.Create(AExpression: TExpression; AReturnType: TReturnType; APosition: LongInt;
  AEndPosition: LongInt);
begin
  inherited Create(TNodeType.kReturnStatement, APosition);
  FExpression := AExpression;
  FReturnType := AReturnType;
  FEndPosition := AEndPosition;
end;

constructor TWithStatement.Create(AScope: TScope; AExpression: TExpression; AStatement: TStatement;
  APosition: LongInt);
begin
  inherited Create(TNodeType.kWithStatement, APosition);
  FScope := AScope;
  FExpression := AExpression;
  FStatement := AStatement;
end;

constructor TCaseClause.Create(ALabel: TExpression; const AStatements: TStatementList);
begin
  FCaseLabel := ALabel;
  Statements := AStatements;
end;

constructor TSwitchStatement.Create(ATag: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kSwitchStatement, APosition);
  FTag := ATag;
end;

constructor TIfStatement.Create(ACondition: TExpression; AThenStatement, AElseStatement: TStatement;
  APosition: LongInt);
begin
  inherited Create(TNodeType.kIfStatement, APosition);
  FCondition := ACondition;
  FThenStatement := AThenStatement;
  FElseStatement := AElseStatement;
end;

function TIfStatement.HasThenStatement: Boolean;
begin
  Result := not FThenStatement.IsEmptyStatement;
end;

function TIfStatement.HasElseStatement: Boolean;
begin
  Result := not FElseStatement.IsEmptyStatement;
end;

{ the prediction is only for the debugger, which wants to know if somebody will catch it }
constructor TTryCatchStatement.Create(ATryBlock: TBlock; AScope: TScope; ACatchBlock: TBlock;
  ACatchPrediction: TCatchPrediction; APosition: LongInt);
begin
  inherited Create(TNodeType.kTryCatchStatement, APosition);
  FTryBlock := ATryBlock;
  FScope := AScope;
  FCatchBlock := ACatchBlock;
  FCatchPrediction := ACatchPrediction;
end;

function TTryCatchStatement.GetCatchPrediction(Outer: TCatchPrediction): TCatchPrediction;
begin
  { with no opinion of its own the one around decides }
  if FCatchPrediction = TCatchPrediction.UNCAUGHT then
    Result := Outer
  else
    Result := FCatchPrediction;
end;

function TTryCatchStatement.ShouldClearException(Outer: TCatchPrediction): Boolean;
begin
  Result := (FCatchPrediction <> TCatchPrediction.UNCAUGHT_ASYNC_AWAIT) and
    ((FCatchPrediction <> TCatchPrediction.UNCAUGHT) or (Outer <> TCatchPrediction.UNCAUGHT));
end;

function TTryCatchStatement.IsTryCatchForAsync: Boolean;
begin
  Result := FCatchPrediction = TCatchPrediction.ASYNC_AWAIT;
end;

constructor TTryFinallyStatement.Create(ATryBlock, AFinallyBlock: TBlock; APosition: LongInt);
begin
  inherited Create(TNodeType.kTryFinallyStatement, APosition);
  FTryBlock := ATryBlock;
  FFinallyBlock := AFinallyBlock;
end;

{ the statement is empty until it is known if a var is to be set }
constructor TSloppyBlockFunctionStatement.Create(APosition: LongInt; AVariable: TVariable; AInit: TToken;
  AStatement: TStatement);
begin
  inherited Create(TNodeType.kSloppyBlockFunctionStatement, APosition);
  FVariable := AVariable;
  FInit := AInit;
  FStatement := AStatement;
end;

function TSloppyBlockFunctionStatement.Scope: TScope;
begin
  Result := FVariable.FScope;
end;

function TSloppyBlockFunctionStatement.Name: TAstRawString;
begin
  Result := FVariable.FName;
end;

{ --- TLiteral --- }

{ a literal has only the field of its kind }
constructor TLiteral.CreateSmi(Value, APosition: LongInt);
begin
  inherited Create(TNodeType.kLiteral, APosition);
  FLiteralType := TLiteralType.kSmi;
  FSmi := Value;
end;

constructor TLiteral.CreateNumber(Value: Double; APosition: LongInt);
begin
  inherited Create(TNodeType.kLiteral, APosition);
  FLiteralType := TLiteralType.kHeapNumber;
  FNumber := Value;
end;

constructor TLiteral.CreateBigInt(Value: TAstRawString; APosition: LongInt);
begin
  inherited Create(TNodeType.kLiteral, APosition);
  FLiteralType := TLiteralType.kBigInt;
  FString := Value;
end;

constructor TLiteral.CreateString(Value: TAstRawString; APosition: LongInt);
begin
  inherited Create(TNodeType.kLiteral, APosition);
  FLiteralType := TLiteralType.kString;
  FString := Value;
end;

constructor TLiteral.CreateConsString(Value: TAstConsString; APosition: LongInt);
begin
  inherited Create(TNodeType.kLiteral, APosition);
  FLiteralType := TLiteralType.kConsString;
  FString := Value;
end;

constructor TLiteral.CreateBoolean(Value: Boolean; APosition: LongInt);
begin
  inherited Create(TNodeType.kLiteral, APosition);
  FLiteralType := TLiteralType.kBoolean;
  FBoolean := Value;
end;

{ the values that are there only once }
constructor TLiteral.CreateOddball(ALiteralType: TLiteralType; APosition: LongInt);
begin
  inherited Create(TNodeType.kLiteral, APosition);
  FLiteralType := ALiteralType;
end;

{ '1' is an element, 'a' is a name }
function TLiteral.IsPropertyName: Boolean;
var
  Index: LongWord;
begin
  Result := (FLiteralType = TLiteralType.kString) and not AsRawString.AsArrayIndex(Index);
end;

function TLiteral.IsNumber: Boolean;
begin
  Result := FLiteralType <= TLiteralType.kHeapNumber;
end;

function TLiteral.AsNumber: Double;
begin
  if FLiteralType = TLiteralType.kSmi then
    Result := FSmi
  else
    Result := FNumber;
end;

function TLiteral.AsRawString: TAstRawString;
begin
  Result := TAstRawString(FString);
end;

function TLiteral.AsConsString: TAstConsString;
begin
  Result := TAstConsString(FString);
end;

{ is it a whole number that fits, by its value or its text? }
function TLiteral.ToUint32(out Value: LongWord): Boolean;
begin
  Value := 0;
  case FLiteralType of
    TLiteralType.kString:
      Result := AsRawString.AsArrayIndex(Value);
    TLiteralType.kSmi:
      begin
        Result := FSmi >= 0;
        if Result then
          Value := LongWord(FSmi);
      end;
    TLiteralType.kHeapNumber:
      begin
        Result := (FNumber >= 0) and (FNumber <= High(LongWord)) and (Frac(FNumber) = 0);
        if Result then
          Value := LongWord(Trunc(FNumber));
        { -0 is another number than 0, but the same name }
      end;
  else
    Result := False;
  end;
end;

{ the highest number is no index of an array }
function TLiteral.AsArrayIndex(out Value: LongWord): Boolean;
begin
  Result := ToUint32(Value) and (Value <> High(LongWord));
end;

function TLiteral.ToBooleanIsTrue: Boolean;
var
  S: TAstRawString;
  I: LongInt;
begin
  case FLiteralType of
    TLiteralType.kSmi:
      Result := FSmi <> 0;
    TLiteralType.kHeapNumber:
      { not for NaN either }
      Result := (FNumber < 0) or (FNumber > 0);
    TLiteralType.kString:
      Result := not AsRawString.IsEmpty;
    TLiteralType.kConsString:
      Result := not AsConsString.IsEmpty;
    TLiteralType.kBoolean:
      Result := FBoolean;
    TLiteralType.kBigInt:
      begin
        S := AsRawString;
        I := 0;
        { 0x, 0o or 0b }
        if (S.Length > 1) and (S.Chars[0] = '0') then
          I := 2;
        { 0n is false, however many zeros there are }
        while (I < S.Length) and (S.Chars[I] = '0') do
          Inc(I);
        Result := I < S.Length;
      end;
  else
    Result := False;
  end;
end;

{ names that mean the same property get the same number }
function TLiteral.Hash: LongWord;
var
  Index: LongWord;
  Number: Double;
begin
  if AsArrayIndex(Index) then
    Exit(ComputeLongHash(Index));
  { the hash of a text is known already }
  if FLiteralType = TLiteralType.kString then
    Exit(AsRawString.Hash);
  Number := AsNumber;
  Result := ComputeLongHash(PQWord(@Number)^);
end;

{ 1 and '1' are the same name }
function TLiteral.Match(Other: TLiteral): Boolean;
var
  Index, OtherIndex: LongWord;
begin
  if AsArrayIndex(Index) then
    Exit(Other.AsArrayIndex(OtherIndex) and (Index = OtherIndex));
  Result := (FLiteralType = TLiteralType.kString) and (Other.FLiteralType = TLiteralType.kString) and
    (FString = Other.FString) or IsNumber and Other.IsNumber and (AsNumber = Other.AsNumber);
end;

{ --- the literals that make objects --- }

{ a regular expression is never simple, as it has to be compiled }
function TMaterializedLiteral.IsSimple: Boolean;
begin
  Result := IsPattern and TAggregateLiteral(Self).FIsSimple;
end;

function TMaterializedLiteral.NeedsInitialAllocationSite: Boolean;
begin
  Result := IsPattern and TAggregateLiteral(Self).FNeedsInitialAllocationSite;
end;

{ only arrays and objects have something in them }
procedure TMaterializedLiteral.InitDepthAndFlags;
begin
  if FNodeType = TNodeType.kArrayLiteral then
    TArrayLiteral(Self).InitDepthAndFlags
  else if FNodeType = TNodeType.kObjectLiteral then
    TObjectLiteral(Self).InitDepthAndFlags;
end;

constructor TRegExpLiteral.Create(APattern: TAstRawString; AFlags: TRegExpFlags; APosition: LongInt);
begin
  inherited Create(TNodeType.kRegExpLiteral, APosition);
  FPattern := APattern;
  FFlags := AFlags;
end;

function TAggregateLiteral.IsShallow: Boolean;
begin
  Result := FDepth = TLiteralDepth.kShallow;
end;

{ the numbers are those that the code in V8 expects }
function TAggregateLiteral.ComputeFlags(DisableMementos: Boolean): LongInt;
begin
  Result := 0;
  if IsShallow then
    Result := Result or kIsShallow;
  { mementos would remember where an object came from, and are of no use in code that runs once }
  if DisableMementos then
    Result := Result or kDisableMementos;
  if FNeedsInitialAllocationSite then
    Result := Result or kNeedsInitialAllocationSite;
end;

{ only a name that is computed is unknown while parsing }
function TLiteralProperty.NeedsSetFunctionName: Boolean;
begin
  Result := FIsComputedName and (FValue.IsAnonymousFunctionDefinition or FValue.IsConciseMethodDefinition or
    FValue.IsAccessorFunctionDefinition);
end;

constructor TObjectLiteralProperty.Create(AKey, AValue: TExpression; AKind: TObjectLiteralPropertyKind;
  AIsComputedName: Boolean);
begin
  FKey := AKey;
  FValue := AValue;
  FKind := AKind;
  FIsComputedName := AIsComputedName;
  { until the opposite is found out }
  FEmitStore := True;
  FIsFirstInstanceOfKey := True;
  FLastInstanceIndex := -1;
end;

{ what the value is decides how it gets into the object }
constructor TObjectLiteralProperty.Create(Factory: TAstValueFactory; AKey, AValue: TExpression;
  AIsComputedName: Boolean);
var
  AKind: TObjectLiteralPropertyKind;
begin
  { this one is not stored as a property, but says what the object inherits from }
  if not AIsComputedName and AKey.IsStringLiteral and
    (TLiteral(AKey).AsRawString = Factory[TAstString.kProtoString]) then
    AKind := TObjectLiteralPropertyKind.PROTOTYPE
  else if AValue.AsMaterializedLiteral <> nil then
    AKind := TObjectLiteralPropertyKind.MATERIALIZED_LITERAL
  else if AValue.IsLiteral then
    AKind := TObjectLiteralPropertyKind.CONSTANT
  else
    AKind := TObjectLiteralPropertyKind.COMPUTED;
  Create(AKey, AValue, AKind, AIsComputedName);
end;

function TObjectLiteralProperty.IsCompileTimeValue: Boolean;
begin
  Result := (FKind = TObjectLiteralPropertyKind.CONSTANT) or
    (FKind = TObjectLiteralPropertyKind.MATERIALIZED_LITERAL) and FValue.IsCompileTimeValue;
end;

function TObjectLiteralProperty.IsPrototype: Boolean;
begin
  Result := FKind = TObjectLiteralPropertyKind.PROTOTYPE;
end;

function TObjectLiteralProperty.IsNullPrototype: Boolean;
begin
  Result := IsPrototype and FValue.IsNullLiteral;
end;

constructor TObjectLiteral.Create(const AProperties: TZoneList<TObjectLiteralProperty>; ABoilerplatePropertyCount,
  APosition: LongInt; AHasRestProperty: Boolean; AHomeObject: TVariable);
begin
  inherited Create(TNodeType.kObjectLiteral, APosition);
  Properties := AProperties;
  FBoilerplatePropertyCount := ABoilerplatePropertyCount;
  FHasRestProperty := AHasRestProperty;
  FHomeObject := AHomeObject;
end;

{ if a name comes several times, only the last value can ever be seen }
procedure TObjectLiteral.CalculateEmitStore;
var
  { the property that was found last for a name, + 1, by the hashes of their names }
  Table: PLongInt;
  Mask, Place: LongWord;
  I, PreviousIndex, LastIndex: LongInt;
  Prop, Previous: TObjectLiteralProperty;
  Key: TLiteral;
  IsCandidate: Boolean;
  LastKind: TObjectLiteralPropertyKind;
begin
  if Properties.Count = 0 then
    Exit;
  { at least half of the table stays free }
  Mask := 8;
  while Mask < LongWord(Properties.Count) * 2 do
    Mask := Mask * 2;
  Table := ActiveZone.Allocate(Mask * SizeOf(LongInt));
  FillChar(Table^, Mask * SizeOf(LongInt), 0);
  Dec(Mask);
  { from the last to the first, so that the first one found is the one that counts }
  for I := Properties.Count - 1 downto 0 do
  begin
    Prop := Properties[I];
    { a computed name may be anything }
    if Prop.FIsComputedName or Prop.IsPrototype then
      Continue;
    Key := TLiteral(Prop.FKey);
    Place := Key.Hash and Mask;
    while (Table[Place] <> 0) and not Key.Match(TLiteral(Properties[Table[Place] - 1].FKey)) do
      Place := (Place + 1) and Mask;
    PreviousIndex := Table[Place] - 1;
    Table[Place] := I + 1;
    if PreviousIndex < 0 then
    begin
      Prop.FLastInstanceIndex := I;
      Continue;
    end;
    { A getter and a setter with the same name are both needed, if there is nothing else between the first of them and
      the end. }
    Previous := Properties[PreviousIndex];
    LastIndex := Previous.FLastInstanceIndex;
    { the one found before is the last one itself }
    if LastIndex = PreviousIndex then
      IsCandidate := Previous.FKind in [TObjectLiteralPropertyKind.GETTER, TObjectLiteralPropertyKind.SETTER]
    else
      IsCandidate := Previous.FIsComplementaryAccessorCandidate;
    LastKind := Properties[LastIndex].FKind;
    if not IsCandidate then
      { what is stored now is written over later in any case }
      Prop.FEmitStore := False
    else if not ((Prop.FKind = TObjectLiteralPropertyKind.GETTER) and (LastKind = TObjectLiteralPropertyKind.SETTER) or
      (Prop.FKind = TObjectLiteralPropertyKind.SETTER) and (LastKind = TObjectLiteralPropertyKind.GETTER)) then
    begin
      Prop.FEmitStore := False;
      if Prop.FKind = LastKind then
        Prop.FIsComplementaryAccessorCandidate := True;
    end;
    Previous.FIsFirstInstanceOfKey := False;
    Prop.FLastInstanceIndex := LastIndex;
  end;
end;

{ what is known of the object before the script runs }
procedure TObjectLiteral.InitDepthAndFlags;
var
  HasSeenPrototype: Boolean;
  I, J, PropertyCount: LongInt;
  Elements, MaxIndex, Index: LongWord;
  Prop: TObjectLiteralProperty;
  Inner: TMaterializedLiteral;
begin
  { it was done already }
  if FDepth <> TLiteralDepth.kUninitialized then
    Exit;
  FDepth := TLiteralDepth.kShallow;
  FIsSimple := True;
  FNeedsInitialAllocationSite := False;
  HasSeenPrototype := False;
  PropertyCount := 0;
  Elements := 0;
  MaxIndex := 0;
  { only up to the first name that has to be computed }
  for I := 0 to Properties.Count - 1 do
  begin
    Prop := Properties[I];
    if Prop.IsPrototype then
    begin
      HasSeenPrototype := True;
      if Prop.IsNullPrototype then
        { __proto__: null can be in the description }
        FHasNullPrototype := True
      else
        FIsSimple := False;
      Continue;
    end;
    { what comes from here on is added one by one }
    if PropertyCount = FBoilerplatePropertyCount then
    begin
      FIsSimple := False;
      if not HasSeenPrototype then
        for J := I to Properties.Count - 1 do
          if Properties[J].IsNullPrototype then
            FHasNullPrototype := True;
      Break;
    end;
    Inner := Prop.FValue.AsMaterializedLiteral;
    if Inner <> nil then
    begin
      Inner.InitDepthAndFlags;
      FDepth := TLiteralDepth.kNotShallow;
      if Inner.NeedsInitialAllocationSite then
        FNeedsInitialAllocationSite := True;
    end;
    { values that have to be computed leave a gap in the description }
    if not Prop.FValue.IsCompileTimeValue then
      FIsSimple := False;
    { elements are kept apart from other properties }
    if TLiteral(Prop.FKey).AsArrayIndex(Index) then
    begin
      if Index > MaxIndex then
        MaxIndex := Index;
      Inc(Elements);
    end;
    Inc(PropertyCount);
  end;
  FHasElements := Elements > 0;
  { many numbers with few gaps are kept in an array, others in a table }
  FFastElements := (MaxIndex <= 32) or (2 * Elements >= MaxIndex);
end;

function TObjectLiteral.EncodeLiteralType: LongInt;
begin
  Result := 0;
  if FFastElements then
    Result := Result or kFastElements;
  if FHasNullPrototype then
    Result := Result or kHasNullPrototype;
end;

function TObjectLiteral.ComputeFlags(DisableMementos: Boolean): LongInt;
begin
  Result := inherited ComputeFlags(DisableMementos) or EncodeLiteralType;
end;

function TObjectLiteral.IsEmpty: Boolean;
begin
  Result := Properties.Count = 0;
end;

{ can be made without any description }
function TObjectLiteral.IsEmptyObjectLiteral: Boolean;
begin
  Result := IsEmpty and not FHasNullPrototype;
end;

function TObjectLiteral.IsFastCloningSupported: Boolean;
begin
  { what is copied fast has its elements in one array, and shares it }
  Result := FFastElements and IsShallow and (Properties.Count <= kMaximumClonedShallowObjectProperties);
end;

constructor TArrayLiteral.Create(const AValues: TExpressionList; AFirstSpreadIndex, APosition: LongInt);
begin
  inherited Create(TNodeType.kArrayLiteral, APosition);
  Values := AValues;
  FFirstSpreadIndex := AFirstSpreadIndex;
end;

{ the narrowest kind of elements that has room for all values }
procedure TArrayLiteral.InitDepthAndFlags;
var
  I, ConstantCount: LongInt;
  IsHoley: Boolean;
  Element: TExpression;
  Inner: TMaterializedLiteral;
  Kind: TElementsKind;
begin
  if FDepth <> TLiteralDepth.kUninitialized then
    Exit;
  FDepth := TLiteralDepth.kShallow;
  { behind ... the number of elements is not known }
  FIsSimple := FFirstSpreadIndex < 0;
  FNeedsInitialAllocationSite := True;
  ConstantCount := FFirstSpreadIndex;
  if FIsSimple then
    ConstantCount := Values.Count;
  IsHoley := False;
  Kind := TElementsKind.PACKED_SMI_ELEMENTS;
  for I := 0 to ConstantCount - 1 do
  begin
    Element := Values[I];
    Inner := Element.AsMaterializedLiteral;
    if Inner <> nil then
    begin
      Inner.InitDepthAndFlags;
      FDepth := TLiteralDepth.kNotShallow;
    end;
    if not Element.IsCompileTimeValue then
      { what it is, is found out when it is there }
      FIsSimple := False
    else if not Element.IsLiteral then
      Kind := TElementsKind.PACKED_ELEMENTS
    else
      case TLiteral(Element).FLiteralType of
        { [a, , b] }
        TLiteralType.kTheHole: IsHoley := True;
        TLiteralType.kSmi: ;
        { small numbers and others together are all kept as Double }
        TLiteralType.kHeapNumber:
          if Kind = TElementsKind.PACKED_SMI_ELEMENTS then
            Kind := TElementsKind.PACKED_DOUBLE_ELEMENTS;
      else
        Kind := TElementsKind.PACKED_ELEMENTS;
      end;
  end;
  if IsHoley then
    Kind := GetHoleyElementsKind(Kind);
  FBoilerplateDescriptorKind := Kind;
end;

function TArrayLiteral.IsFastCloningSupported: Boolean;
begin
  Result := (FDepth <= TLiteralDepth.kShallow) and (Values.Count <= kMaximumClonedShallowArrayElements);
end;

{ --- expressions --- }

constructor TThisExpression.Create(APosition: LongInt);
begin
  inherited Create(TNodeType.kThisExpression, APosition);
end;

{ a use whose variable is known from the beginning }
constructor TVariableProxy.Create(AVariable: TVariable; APosition: LongInt);
begin
  Create(AVariable.FName, APosition);
  BindTo(AVariable);
end;

constructor TVariableProxy.Create(AName: TAstRawString; APosition: LongInt);
begin
  inherited Create(TNodeType.kVariableProxy, APosition);
  FName := AName;
  FHoleCheckMode := THoleCheckMode.kElided;
end;

function TVariableProxy.Location: TScriptLocation;
begin
  Result.Start := FPosition;
  Result.Stop := FPosition + FName.Length;
end;

{ the variable may not be known yet. Then it learns of it in BindTo }
procedure TVariableProxy.SetIsAssigned;
begin
  FIsAssigned := True;
  if FVariable <> nil then
    FVariable.SetMaybeAssigned;
end;

procedure TVariableProxy.ClearIsAssigned;
begin
  FIsAssigned := False;
end;

function TVariableProxy.IsResolved: Boolean;
begin
  Result := FVariable <> nil;
end;

procedure TVariableProxy.BindTo(AVariable: TVariable; MarkUsed: Boolean);
begin
  FVariable := AVariable;
  FName := AVariable.FName;
  if MarkUsed then
    AVariable.SetIsUsed;
  if FIsAssigned then
    AVariable.SetMaybeAssigned;
end;

constructor TOptionalChain.Create(AExpression: TExpression);
begin
  inherited Create(TNodeType.kOptionalChain, 0);
  FExpression := AExpression;
end;

constructor TProperty.Create(AObj, AKey: TExpression; APosition: LongInt; AIsOptionalChainLink: Boolean);
begin
  inherited Create(TNodeType.kProperty, APosition);
  FObj := AObj;
  FKey := AKey;
  FIsOptionalChainLink := AIsOptionalChainLink;
end;

function TProperty.IsSuperAccess: Boolean;
begin
  Result := FObj.FNodeType = TNodeType.kSuperPropertyReference;
end;

function TProperty.IsPrivateReference: Boolean;
begin
  Result := FKey.IsPrivateName;
end;

{ how it is read and written depends on what is behind the dot }
class function TProperty.GetAssignType(AProperty: TProperty): TAssignType;
begin
  if AProperty = nil then
    Exit(TAssignType.NON_PROPERTY);
  { a.#b, where b may be a field or a method }
  if AProperty.IsPrivateReference then
    case TVariableProxy(AProperty.FKey).FVariable.FMode of
      TVariableMode.kPrivateMethod: Exit(TAssignType.PRIVATE_METHOD);
      TVariableMode.kPrivateGetterOnly: Exit(TAssignType.PRIVATE_GETTER_ONLY);
      TVariableMode.kPrivateSetterOnly: Exit(TAssignType.PRIVATE_SETTER_ONLY);
      TVariableMode.kPrivateGetterAndSetter: Exit(TAssignType.PRIVATE_GETTER_AND_SETTER);
      TVariableMode.kDynamic: Exit(TAssignType.PRIVATE_DEBUG_DYNAMIC);
    else
      { a field with # is stored under a key that nobody else has }
      Exit(TAssignType.KEYED_PROPERTY);
    end;
  if AProperty.FKey.IsPropertyName then
    if AProperty.IsSuperAccess then
      Result := TAssignType.NAMED_SUPER_PROPERTY
    else
      Result := TAssignType.NAMED_PROPERTY
  else if AProperty.IsSuperAccess then
    Result := TAssignType.KEYED_SUPER_PROPERTY
  else
    Result := TAssignType.KEYED_PROPERTY;
end;

{ a ... at the end can be handed on as an array, others need more work }
constructor TCallBase.Create(ANodeType: TNodeType; AExpression: TExpression; const AArguments: TExpressionList;
  APosition: LongInt; HasSpread: Boolean);
var
  I: LongInt;
begin
  inherited Create(ANodeType, APosition);
  FExpression := AExpression;
  Arguments := AArguments;
  if not HasSpread then
    Exit;
  I := 0;
  while (I < Arguments.Count) and not Arguments[I].IsSpread do
    Inc(I);
  if I = Arguments.Count - 1 then
    FSpreadPosition := TSpreadPosition.kHasFinalSpread
  else
    FSpreadPosition := TSpreadPosition.kHasNonFinalSpread;
end;

constructor TCall.Create(AExpression: TExpression; const AArguments: TExpressionList; APosition: LongInt;
  HasSpread: Boolean; AEvalScopeInfoIndex: LongInt; AIsOptionalChainLink: Boolean);
begin
  inherited Create(TNodeType.kCall, AExpression, AArguments, APosition, HasSpread);
  FEvalScopeInfoIndex := AEvalScopeInfoIndex;
  FIsOptionalChainLink := AIsOptionalChainLink;
end;

{ the function gets the texts as an object and then the values }
constructor TCall.CreateTaggedTemplate(AExpression: TExpression; const AArguments: TExpressionList;
  APosition: LongInt);
begin
  inherited Create(TNodeType.kCall, AExpression, AArguments, APosition, False);
  FIsTaggedTemplate := True;
end;

function TCall.IsPossiblyEval: Boolean;
begin
  Result := FEvalScopeInfoIndex > 0;
end;

{ a.b() has to pass a as this, a() has not, so the kind of what is called matters }
function TCall.GetCallType: TCallType;
var
  Callee: TExpression;
  IsOptionalChain: Boolean;
begin
  Callee := FExpression;
  if Callee.IsVariableProxy then
  begin
    if TVariableProxy(Callee).FVariable.IsUnallocated then
      Exit(TCallType.GLOBAL_CALL);
    { within a with it may be a method of that object }
    if TVariableProxy(Callee).FVariable.IsLookupSlot and
      (TVariableProxy(Callee).FVariable.FMode = TVariableMode.kDynamic) then
      Exit(TCallType.WITH_CALL);
    Exit(TCallType.OTHER_CALL);
  end;
  if Callee.FNodeType = TNodeType.kSuperCallReference then
    Exit(TCallType.SUPER_CALL);
  IsOptionalChain := Callee.FNodeType = TNodeType.kOptionalChain;
  if IsOptionalChain then
    Callee := TOptionalChain(Callee).FExpression;
  if not Callee.IsProperty then
    Exit(TCallType.OTHER_CALL);
  if TProperty(Callee).IsPrivateReference then
  begin
    if IsOptionalChain then
      Exit(TCallType.PRIVATE_OPTIONAL_CHAIN_CALL);
    Exit(TCallType.PRIVATE_CALL);
  end;
  if TProperty(Callee).FKey.IsPropertyName then
  begin
    if TProperty(Callee).IsSuperAccess then
      Exit(TCallType.NAMED_SUPER_PROPERTY_CALL);
    if IsOptionalChain then
      Exit(TCallType.NAMED_OPTIONAL_CHAIN_PROPERTY_CALL);
    Exit(TCallType.NAMED_PROPERTY_CALL);
  end;
  if TProperty(Callee).IsSuperAccess then
    Exit(TCallType.KEYED_SUPER_PROPERTY_CALL);
  if IsOptionalChain then
    Exit(TCallType.KEYED_OPTIONAL_CHAIN_PROPERTY_CALL);
  Result := TCallType.KEYED_PROPERTY_CALL;
end;

constructor TCallNew.Create(AExpression: TExpression; const AArguments: TExpressionList; APosition: LongInt;
  HasSpread: Boolean);
begin
  inherited Create(TNodeType.kCallNew, AExpression, AArguments, APosition, HasSpread);
end;

constructor TSuperCallForwardArgs.Create(AExpression: TSuperCallReference; APosition: LongInt);
begin
  inherited Create(TNodeType.kSuperCallForwardArgs, APosition);
  FExpression := AExpression;
end;

constructor TCallRuntime.Create(AFunctionId: TRuntimeFunctionId; const AArguments: TExpressionList;
  APosition: LongInt);
begin
  inherited Create(TNodeType.kCallRuntime, APosition);
  FFunctionId := AFunctionId;
  Arguments := AArguments;
end;

constructor TUnaryOperation.Create(AOp: TToken; AExpression: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kUnaryOperation, APosition);
  FOp := AOp;
  FExpression := AExpression;
end;

constructor TBinaryOperation.Create(AOp: TToken; ALeft, ARight: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kBinaryOperation, APosition);
  FOp := AOp;
  FLeft := ALeft;
  FRight := ARight;
end;

{ a number on the right can be a part of the instruction }
function TBinaryOperation.IsSmiLiteralOperation(out Other: TExpression; out Value: LongInt): Boolean;
begin
  Result := True;
  Other := FLeft;
  Value := 0;
  if FRight.IsSmiLiteral then
    Value := TLiteral(FRight).FSmi
  { for these the order does not matter }
  else if (FOp in [TToken.kMul, TToken.kBitAnd, TToken.kBitOr, TToken.kBitXor]) and FLeft.IsSmiLiteral then
  begin
    Other := FRight;
    Value := TLiteral(FLeft).FSmi;
  end
  else
    Result := False;
end;

constructor TNaryOperation.Create(AOp: TToken; AFirst: TExpression);
begin
  inherited Create(TNodeType.kNaryOperation, AFirst.FPosition);
  FOp := AOp;
  FFirst := AFirst;
end;

procedure TNaryOperation.AddSubsequent(Expression: TExpression; OpPosition: LongInt);
var
  Entry: TNaryOperationEntry;
begin
  Entry.Expression := Expression;
  Entry.OpPosition := OpPosition;
  Subsequent.Add(Entry);
end;

constructor TCountOperation.Create(AOp: TToken; AIsPrefix: Boolean; AExpression: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kCountOperation, APosition);
  FOp := AOp;
  FIsPrefix := AIsPrefix;
  FExpression := AExpression;
end;

constructor TCompareOperation.Create(AOp: TToken; ALeft, ARight: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kCompareOperation, APosition);
  FOp := AOp;
  FLeft := ALeft;
  FRight := ARight;
end;

{ a === true needs no call, only one comparison }
function TCompareOperation.IsLiteralStrictCompareBoolean(out Other: TExpression; out Literal: TLiteral): Boolean;
begin
  Other := FRight;
  Literal := TLiteral(FLeft);
  if FOp <> TToken.kEqStrict then
    Exit(False);
  if FLeft.IsBooleanLiteral then
    Exit(True);
  Other := FLeft;
  Literal := TLiteral(FRight);
  Result := FRight.IsBooleanLiteral;
end;

function TCompareOperation.IsLiteralCompareUndefined(out Other: TExpression): Boolean;

  function IsUndefined(Expression: TExpression): Boolean;
  begin
    { undefined or void 0 }
    Result := Expression.IsUndefinedLiteral or (Expression.FNodeType = TNodeType.kUnaryOperation) and
      (TUnaryOperation(Expression).FOp = TToken.kVoid) and TUnaryOperation(Expression).FExpression.IsLiteral;
  end;

{ the constant may be on either side }
begin
  Other := FRight;
  if not IsEqualityOp(FOp) then
    Exit(False);
  if IsUndefined(FLeft) then
    Exit(True);
  Other := FLeft;
  Result := IsUndefined(FRight);
end;

function TCompareOperation.IsLiteralCompareNull(out Other: TExpression): Boolean;
begin
  Other := FRight;
  if not IsEqualityOp(FOp) then
    Exit(False);
  if FLeft.IsNullLiteral then
    Exit(True);
  Other := FLeft;
  Result := FRight.IsNullLiteral;
end;

{ a == 'text', where a may be typeof something }
function TCompareOperation.IsLiteralCompareEqualVariable(out Other: TExpression; out Literal: TLiteral): Boolean;
begin
  Other := FLeft;
  Literal := TLiteral(FRight);
  if not IsEqualityOp(FOp) then
    Exit(False);
  if FLeft.IsVariableProxy and FRight.IsStringLiteral then
    Exit(True);
  Other := FRight;
  Literal := TLiteral(FLeft);
  Result := FRight.IsVariableProxy and FLeft.IsStringLiteral;
end;

{ the position of ... and the one of what follows may both be needed }
constructor TSpread.Create(AExpression: TExpression; APosition, AExpressionPosition: LongInt);
begin
  inherited Create(TNodeType.kSpread, APosition);
  FExpression := AExpression;
  FExpressionPosition := AExpressionPosition;
end;

constructor TConditionalChain.Create(APosition: LongInt);
begin
  inherited Create(TNodeType.kConditionalChain, APosition);
end;

procedure TConditionalChain.AddChainEntry(Condition, ThenExpression: TExpression; ConditionPosition: LongInt);
var
  Entry: TConditionalChainEntry;
begin
  Entry.Condition := Condition;
  Entry.ThenExpression := ThenExpression;
  Entry.ConditionPosition := ConditionPosition;
  Entries.Add(Entry);
end;

constructor TConditional.Create(ACondition, AThenExpression, AElseExpression: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kConditional, APosition);
  FCondition := ACondition;
  FThenExpression := AThenExpression;
  FElseExpression := AElseExpression;
end;

{ the base of the plain and the compound one }
constructor TAssignment.Create(ANodeType: TNodeType; AOp: TToken; ATarget, AValue: TExpression; APosition: LongInt);
begin
  inherited Create(ANodeType, APosition);
  FOp := AOp;
  FTarget := ATarget;
  FValue := AValue;
end;

constructor TCompoundAssignment.Create(AOp: TToken; ATarget, AValue: TExpression; APosition: LongInt;
  ABinaryOperation: TBinaryOperation);
begin
  inherited Create(TNodeType.kCompoundAssignment, AOp, ATarget, AValue, APosition);
  FBinaryOperation := ABinaryOperation;
end;

{ a place where the function stops and may be continued later }
constructor TSuspend.Create(ANodeType: TNodeType; AExpression: TExpression; APosition: LongInt;
  AOnAbruptResume: TOnAbruptResume);
begin
  inherited Create(ANodeType, APosition);
  FExpression := AExpression;
  FOnAbruptResume := AOnAbruptResume;
end;

constructor TThrow.Create(AException: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kThrow, APosition);
  FException := AException;
end;

{ --- TFunctionLiteral --- }

constructor TFunctionLiteral.Create(AName: TAstConsString; Factory: TAstValueFactory; AScope: TDeclarationScope;
  const ABody: TStatementList; AExpectedPropertyCount, AParameterCount, AFunctionLength: LongInt;
  ASyntaxKind: TFunctionSyntaxKind; AHasDuplicateParameters, IsEager: Boolean; APosition: LongInt;
  AHasBraces: Boolean; AFunctionLiteralId: LongInt);
begin
  inherited Create(TNodeType.kFunctionLiteral, APosition);
  FRawName := AName;
  FInferredName := Factory.EmptyConsString;
  FScope := AScope;
  Body := ABody;
  FExpectedPropertyCount := AExpectedPropertyCount;
  FParameterCount := AParameterCount;
  FFunctionLength := AFunctionLength;
  FSyntaxKind := ASyntaxKind;
  FHasDuplicateParameters := AHasDuplicateParameters;
  FHasBraces := AHasBraces;
  FFunctionLiteralId := AFunctionLiteralId;
  FFunctionTokenPosition := kNoSourcePosition;
  { this is noted in the scope, as it knows more reasons for it }
  if IsEager then
    SetShouldEagerCompile;
end;

{ only used if there is no name of its own }
procedure TFunctionLiteral.SetInferredName(Value: TAstConsString);
begin
  FInferredName := Value;
  FScope.HasInferredFunctionName := True;
end;

function TFunctionLiteral.HasSharedName: Boolean;
begin
  Result := FRawName <> nil;
end;

function TFunctionLiteral.IsAnonymousExpression: Boolean;
begin
  Result := FSyntaxKind = TFunctionSyntaxKind.kAnonymousExpression;
end;

function TFunctionLiteral.IsToplevel: Boolean;
begin
  Result := FFunctionLiteralId = kFunctionLiteralIdTopLevel;
end;

function TFunctionLiteral.StartPosition: LongInt;
begin
  Result := FScope.FStartPosition;
end;

function TFunctionLiteral.EndPosition: LongInt;
begin
  Result := FScope.FEndPosition;
end;

{ the closing brace, if there is one }
function TFunctionLiteral.ReturnPosition: LongInt;
begin
  Result := EndPosition - Ord(FHasBraces);
  if Result < StartPosition then
    Result := StartPosition;
end;

function TFunctionLiteral.LanguageMode: TLanguageMode;
begin
  Result := FScope.FLanguageMode;
end;

function TFunctionLiteral.Kind: TFunctionKind;
begin
  Result := FScope.FFunctionKind;
end;

function TFunctionLiteral.CanSuspend: Boolean;
begin
  Result := FSuspendCount > 0;
end;

function TFunctionLiteral.AllowsLazyCompilation: Boolean;
begin
  Result := FScope.AllowsLazyCompilation;
end;

function TFunctionLiteral.ShouldEagerCompile: Boolean;
begin
  Result := FScope.ShouldEagerCompile;
end;

procedure TFunctionLiteral.SetShouldEagerCompile;
begin
  FScope.SetShouldEagerCompile;
end;

{ a guess of how many properties this gets, so that objects are made large enough }
procedure TFunctionLiteral.AddExpectedProperties(Count: LongInt);
begin
  Inc(FExpectedPropertyCount, Count);
end;

function TFunctionLiteral.DebugName: UnicodeString;
begin
  if (FRawName <> nil) and not FRawName.IsEmpty then
    Result := FRawName.Text
  else
    Result := FInferredName.Text;
end;

{ --- classes --- }

constructor TClassLiteralProperty.Create(AKey, AValue: TExpression; AKind: TClassLiteralPropertyKind; AIsStatic,
  AIsComputedName, AIsPrivate: Boolean);
begin
  FKey := AKey;
  FValue := AValue;
  FKind := AKind;
  FIsStatic := AIsStatic;
  FIsComputedName := AIsComputedName;
  FIsPrivate := AIsPrivate;
end;

{ the name of a field is computed once with the class, and kept in a variable for each object }
procedure TClassLiteralProperty.SetComputedNameProxy(Proxy: TVariableProxy);
begin
  FPrivateOrComputedNameProxy := Proxy;
end;

function TClassLiteralProperty.ComputedNameVariable: TVariable;
begin
  Result := FPrivateOrComputedNameProxy.FVariable;
end;

{ a.#b is a variable that has the key }
procedure TClassLiteralProperty.SetPrivateNameProxy(Proxy: TVariableProxy);
begin
  FPrivateOrComputedNameProxy := Proxy;
end;

function TClassLiteralProperty.PrivateNameVariable: TVariable;
begin
  Result := FPrivateOrComputedNameProxy.FVariable;
end;

constructor TInitializeClassMembersStatement.Create(const AFields: TClassPropertyList; APosition: LongInt);
begin
  inherited Create(TNodeType.kInitializeClassMembersStatement, APosition);
  Fields := AFields;
end;

constructor TInitializeClassStaticElementsStatement.Create(const AElements: TClassStaticElementList;
  APosition: LongInt);
begin
  inherited Create(TNodeType.kInitializeClassStaticElementsStatement, APosition);
  Elements := AElements;
end;

constructor TClassLiteral.Create(AScope: TClassScope; AExtends: TExpression; AConstructor: TFunctionLiteral;
  const APublicMembers, APrivateMembers: TClassPropertyList; AStaticInitializer,
  AInstanceMembersInitializer: TFunctionLiteral; AStartPosition, AEndPosition: LongInt; AHasStaticComputedNames,
  AIsAnonymousExpression: Boolean; AHomeObject, AStaticHomeObject: TVariable);
begin
  inherited Create(TNodeType.kClassLiteral, AStartPosition);
  FScope := AScope;
  FExtends := AExtends;
  FConstructor := AConstructor;
  PublicMembers := APublicMembers;
  PrivateMembers := APrivateMembers;
  FStaticInitializer := AStaticInitializer;
  FInstanceMembersInitializer := AInstanceMembersInitializer;
  FEndPosition := AEndPosition;
  FHasStaticComputedNames := AHasStaticComputedNames;
  FIsAnonymousExpression := AIsAnonymousExpression;
  FHomeObject := AHomeObject;
  FStaticHomeObject := AStaticHomeObject;
end;

constructor TSuperPropertyReference.Create(AHomeObject: TVariableProxy; APosition: LongInt);
begin
  inherited Create(TNodeType.kSuperPropertyReference, APosition);
  FHomeObject := AHomeObject;
end;

constructor TSuperCallReference.Create(ANewTargetVariable, AThisFunctionVariable: TVariableProxy; APosition: LongInt);
begin
  inherited Create(TNodeType.kSuperCallReference, APosition);
  FNewTargetVariable := ANewTargetVariable;
  FThisFunctionVariable := AThisFunctionVariable;
end;

{ --- the rest --- }

constructor TImportCallExpression.Create(ASpecifier: TExpression; APhase: TModuleImportPhase;
  AImportOptions: TExpression; APosition: LongInt);
begin
  inherited Create(TNodeType.kImportCallExpression, APosition);
  FSpecifier := ASpecifier;
  FPhase := APhase;
  FImportOptions := AImportOptions;
end;

{ it looks like an expression in brackets until => comes }
constructor TEmptyParentheses.Create(APosition: LongInt);
begin
  inherited Create(TNodeType.kEmptyParentheses, APosition);
  MarkParenthesized;
end;

constructor TGetTemplateObject.Create(const ACookedStrings, ARawStrings: TAstStringList; APosition: LongInt);
begin
  inherited Create(TNodeType.kGetTemplateObject, APosition);
  CookedStrings := ACookedStrings;
  RawStrings := ARawStrings;
end;

constructor TTemplateLiteral.Create(const AStringParts: TAstStringList; const ASubstitutions: TExpressionList;
  APosition: LongInt);
begin
  inherited Create(TNodeType.kTemplateLiteral, APosition);
  StringParts := AStringParts;
  Substitutions := ASubstitutions;
end;

{ --- TAstNodeFactory --- }

constructor TAstNodeFactory.Create;
begin
  FEmptyStatement := TStatement.Create(TNodeType.kEmptyStatement, kNoSourcePosition);
  FThisExpression := TThisExpression.Create(kNoSourcePosition);
  FFailureExpression := TExpression.Create(TNodeType.kFailureExpression, kNoSourcePosition);
end;

{ the only one, as this has no parts. So brackets from another use have to go }
function TAstNodeFactory.ThisExpression: TThisExpression;
begin
  FThisExpression.ClearParenthesized;
  Result := FThisExpression;
end;

function TAstNodeFactory.NewNumberLiteral(Number: Double; Position: LongInt): TLiteral;
const
  { of 31 bits }
  kMinSmi = -1073741824;
  kMaxSmi = 1073741823;
begin
  { NaN is not in that range, and -0 is no Smi }
  if (Number >= kMinSmi) and (Number <= kMaxSmi) and (Frac(Number) = 0) and
    ((Number <> 0) or (PQWord(@Number)^ = 0)) then
    Result := TLiteral.CreateSmi(Trunc(Number), Position)
  else
    Result := TLiteral.CreateNumber(Number, Position);
end;

function TAstNodeFactory.NewUndefinedLiteral(Position: LongInt): TLiteral;
begin
  Result := TLiteral.CreateOddball(TLiteralType.kUndefined, Position);
end;

{ also tells the variable that it is assigned to }
function TAstNodeFactory.NewAssignment(Op: TToken; Target, Value: TExpression; Position: LongInt): TAssignment;
begin
  if (Op <> TToken.kInit) and Target.IsVariableProxy then
    TVariableProxy(Target).SetIsAssigned;
  if (Op = TToken.kAssign) or (Op = TToken.kInit) then
    Result := TAssignment.Create(TNodeType.kAssignment, Op, Target, Value, Position)
  else
    { a += b is a = a + b, where a is evaluated only once }
    Result := TCompoundAssignment.Create(Op, Target, Value, Position,
      TBinaryOperation.Create(BinaryOpForAssignment(Op), Target, Value, Position + 1));
end;

function TAstNodeFactory.NewYield(Expression: TExpression; Position: LongInt;
  OnAbruptResume: TOnAbruptResume): TSuspend;
begin
  if Expression = nil then
    Expression := NewUndefinedLiteral(Position);
  Result := TSuspend.Create(TNodeType.kYield, Expression, Position, OnAbruptResume);
end;

function TAstNodeFactory.NewYieldStar(Expression: TExpression; Position: LongInt): TSuspend;
begin
  Result := TSuspend.Create(TNodeType.kYieldStar, Expression, Position, TOnAbruptResume.kNoControl);
end;

function TAstNodeFactory.NewAwait(Expression: TExpression; Position: LongInt): TSuspend;
begin
  if Expression = nil then
    Expression := NewUndefinedLiteral(Position);
  Result := TSuspend.Create(TNodeType.kAwait, Expression, Position, TOnAbruptResume.kOnExceptionThrow);
end;
