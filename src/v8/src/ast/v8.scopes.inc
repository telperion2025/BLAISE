{ v8.ast: the scopes, and how variables are found and get their places. After Chromium 150's v8/src/ast/scopes.cc. }

const
  { in a context are first its description, and the one around it. A third is there if an eval can add to it, or if it
    is that of a module or of with }
  kMinContextSlots = 2;
  kMinContextExtendedSlots = 3;
  { how far from the beginning of its scope a variable can be so that its place in the script is kept }
  kMaxVariablePositionDistance = $FFFF;

{ --- TScope: making it --- }

{ begins as strict as the one around it }
constructor TScope.Create(AOuterScope: TScope; AScopeType: TScopeType);
begin
  FScopeType := AScopeType;
  SetDefaults;
  if AOuterScope = nil then
    Exit;
  FLanguageMode := AOuterScope.FLanguageMode;
  { behind extends the class itself cannot be seen yet }
  FPrivateNameLookupSkipsOuterClass := AOuterScope.IsClassScope and AOuterScope.AsClassScope.FIsParsingHeritage;
  AOuterScope.AddInnerScope(Self);
end;

{ one from an earlier compilation, whose variables are only made when somebody asks for them }
constructor TScope.CreateFrom(Info: TScopeInfo; AScopeType: TScopeType);
var
  WasAdded: Boolean;
begin
  FScopeType := AScopeType;
  FScopeInfo := Info;
  SetDefaults;
  FIsHoistedInContext := Info.IsHoistedInContext;
  { it has just this one variable }
  if AScopeType = TScopeType.CATCH_SCOPE then
  begin
    AllocateHeapSlot(Declare(Info.CatchVariable, TVariableMode.kVar, TVariableKind.NORMAL_VARIABLE,
      TInitializationFlag.kCreatedInitialized, Info.CatchVariableMaybeAssigned, WasAdded));
    Exit;
  end;
  FLanguageMode := Info.LanguageMode;
  FPrivateNameLookupSkipsOuterClass := Info.PrivateNameLookupSkipsOuterClass;
  FIsBlockScopeForObjectLiteral := (AScopeType = TScopeType.BLOCK_SCOPE) and Info.HasHomeObject;
end;

{ what is the same for all kinds }
procedure TScope.SetDefaults;
begin
  FStartPosition := kNoSourcePosition;
  FEndPosition := kNoSourcePosition;
  { with is always dynamic, others become so by an eval }
  FIsDynamicScope := FScopeType = TScopeType.WITH_SCOPE;
  FHeapSlotCount := ContextHeaderLength;
  FLanguageMode := TLanguageMode.kSloppy;
end;

{ from the innermost to the outermost, as each description only knows the one around it }
class function TScope.DeserializeScopeChain(Info: TScopeInfo; ScriptScope: TDeclarationScope;
  Factory: TAstValueFactory): TScope;
var
  Current, Outer: TScope;
begin
  Result := nil;
  Current := nil;
  while Info <> nil do
  begin
    case Info.ScopeType of
      { this one is there already. It only learns its description }
      TScopeType.SCRIPT_SCOPE, TScopeType.REPL_MODE_SCOPE:
        begin
          ScriptScope.FScopeInfo := Info;
          ScriptScope.FStartPosition := Info.StartPosition;
          ScriptScope.FEndPosition := Info.EndPosition;
          Break;
        end;
      TScopeType.CLASS_SCOPE:
        Outer := TClassScope.CreateFrom(Info, Factory);
      TScopeType.MODULE_SCOPE:
        Outer := TModuleScope.CreateFrom(Info);
      TScopeType.FUNCTION_SCOPE, TScopeType.EVAL_SCOPE:
        Outer := TDeclarationScope.CreateFrom(Info, Info.ScopeType);
    else
      if Info.IsDeclarationScope then
        Outer := TDeclarationScope.CreateFrom(Info, Info.ScopeType)
      else
        Outer := TScope.CreateFrom(Info, Info.ScopeType);
    end;
    { it is there for the search, but at run time it has nothing }
    if not Info.HasContext then
      Outer.FHeapSlotCount := 0;
    if Current <> nil then
      Outer.AddInnerScope(Current);
    Outer.FStartPosition := Info.StartPosition;
    Outer.FEndPosition := Info.EndPosition;
    Current := Outer;
    if Result = nil then
      Result := Current;
    Info := Info.Outer;
  end;
  { a function at the top of the script }
  if Result = nil then
    Exit(ScriptScope);
  ScriptScope.AddInnerScope(Current);
end;

{ the new one becomes the first in the list }
procedure TScope.AddInnerScope(Inner: TScope);
begin
  Inner.FSibling := FInnerScope;
  FInnerScope := Inner;
  Inner.FOuterScope := Self;
end;

{ the list has only one direction, so the one before it has to be looked for }
procedure TScope.RemoveInnerScope(Inner: TScope);
var
  Scope: TScope;
begin
  if Inner = FInnerScope then
  begin
    FInnerScope := Inner.FSibling;
    Exit;
  end;
  Scope := FInnerScope;
  while Scope <> nil do
  begin
    if Scope.FSibling = Inner then
    begin
      Scope.FSibling := Inner.FSibling;
      Exit;
    end;
    Scope := Scope.FSibling;
  end;
end;

{ a block without let or const is no scope at run time, so it need not be there }
function TScope.FinalizeBlockScope: TScope;
var
  Scope: TScope;
begin
  if (Variables.Count > 0) or FIsDeclarationScope and FSloppyEvalCanExtendVars then
    Exit(Self);
  FOuterScope.RemoveInnerScope(Self);
  { the scopes within it go to the one around it }
  if FInnerScope <> nil then
  begin
    { the last of them has to be found, to put the list of the outer one behind it }
    Scope := FInnerScope;
    repeat
      Scope.FOuterScope := FOuterScope;
      if FPrivateNameLookupSkipsOuterClass then
        Scope.FPrivateNameLookupSkipsOuterClass := True;
      if Scope.IsFunctionScope then
        Scope.FIsHoistedInContext := False;
      if Scope.FSibling = nil then
        Break;
      Scope := Scope.FSibling;
    until False;
    Scope.FSibling := FOuterScope.FInnerScope;
    FOuterScope.FInnerScope := FInnerScope;
    FInnerScope := nil;
  end;
  { so do the names that were used in it }
  FOuterScope.UnresolvedList.AddAll(UnresolvedList);
  UnresolvedList.Clear;
  if FInnerScopeCallsEval then
    { this must not get lost with the scope }
    FOuterScope.FInnerScopeCallsEval := True;
  FHeapSlotCount := 0;
  Result := nil;
end;

{ those in functions are run at another time, so they do not count }
procedure TScope.MarkUnresolvedVariablesAsInsideTryCatch;
var
  I: LongInt;
  Inner: TScope;
begin
  for I := 0 to UnresolvedList.Count - 1 do
    UnresolvedList[I].FIsInsideTryCatch := True;
  Inner := FInnerScope;
  while Inner <> nil do
  begin
    if not Inner.IsClosureScope then
      Inner.MarkUnresolvedVariablesAsInsideTryCatch;
    Inner := Inner.FSibling;
  end;
end;

{ --- TScope: what it is --- }

function TScope.AsDeclarationScope: TDeclarationScope;
begin
  Result := TDeclarationScope(Self);
end;

function TScope.AsModuleScope: TModuleScope;
begin
  Result := TModuleScope(Self);
end;

function TScope.AsClassScope: TClassScope;
begin
  Result := TClassScope(Self);
end;

function TScope.IsFromScopeInfo: Boolean;
begin
  Result := FScopeInfo <> nil;
end;

function TScope.IsEvalScope: Boolean;
begin
  Result := FScopeType = TScopeType.EVAL_SCOPE;
end;

function TScope.IsFunctionScope: Boolean;
begin
  Result := FScopeType = TScopeType.FUNCTION_SCOPE;
end;

function TScope.IsModuleScope: Boolean;
begin
  Result := FScopeType = TScopeType.MODULE_SCOPE;
end;

{ the first two kinds are those of a script }
function TScope.IsScriptScope: Boolean;
begin
  Result := FScopeType <= TScopeType.REPL_MODE_SCOPE;
end;

function TScope.IsCatchScope: Boolean;
begin
  Result := FScopeType = TScopeType.CATCH_SCOPE;
end;

{ what does not need a function of its own }
function TScope.IsBlockScope: Boolean;
begin
  Result := (FScopeType = TScopeType.BLOCK_SCOPE) or (FScopeType = TScopeType.CLASS_SCOPE);
end;

function TScope.IsWithScope: Boolean;
begin
  Result := FScopeType = TScopeType.WITH_SCOPE;
end;

{ a function, a script, a module or an eval }
function TScope.IsClosureScope: Boolean;
begin
  Result := FIsDeclarationScope and not IsBlockScope;
end;

function TScope.IsClassScope: Boolean;
begin
  Result := FScopeType = TScopeType.CLASS_SCOPE;
end;

function TScope.IsReplModeScope: Boolean;
begin
  Result := FScopeType = TScopeType.REPL_MODE_SCOPE;
end;

{ where the object is kept in which super looks for its members }
function TScope.IsHomeObjectScope: Boolean;
begin
  Result := IsClassScope or IsBlockScope and FIsBlockScopeForObjectLiteral;
end;

function TScope.IsConstructorScope: Boolean;
begin
  Result := FIsDeclarationScope and IsClassConstructor(AsDeclarationScope.FFunctionKind);
end;

function TScope.ForceContextForLanguageMode: Boolean;
begin
  { a block that is strict within what is not is so for eval too }
  Result := not IsFunctionScope and not IsScriptScope and (FLanguageMode > FOuterScope.FLanguageMode);
end;

{ a scope that has nothing in its context takes none }
function TScope.NeedsContext: Boolean;
begin
  Result := FHeapSlotCount > 0;
end;

function TScope.NeedsScopeInfo: Boolean;
begin
  Result := IsFunctionScope or NeedsContext;
end;

{ only a function can have parameters }
function TScope.HasSimpleParameters: Boolean;
var
  Scope: TDeclarationScope;
begin
  Scope := GetClosureScope;
  Result := not Scope.IsFunctionScope or Scope.FHasSimpleParameters;
end;

{ a field of a class has no arguments, although it is inside a function }
function TScope.ShouldBanArguments: Boolean;
begin
  Result := IsClassInitializerFunction(GetReceiverScope.FFunctionKind);
end;

{ the object of with, the module, or what an eval adds }
function TScope.HasContextExtensionSlot: Boolean;
begin
  Result := IsModuleScope or IsWithScope or FSloppyEvalCanExtendVars;
end;

function TScope.ContextHeaderLength: LongInt;
begin
  if HasContextExtensionSlot then
    Result := kMinContextExtendedSlots
  else
    Result := kMinContextSlots;
end;

{ without the name of the function, which is counted on its own }
function TScope.ContextLocalCount: LongInt;
begin
  if FHeapSlotCount = 0 then
    Exit(0);
  Result := FHeapSlotCount - ContextHeaderLength;
  if IsFunctionScope and (AsDeclarationScope.FFunctionVariable <> nil) and
    AsDeclarationScope.FFunctionVariable.IsContextSlot then
    Dec(Result);
end;

{ a number that tells it from all others, also in another compilation }
function TScope.UniqueIdInScript: LongInt;
begin
  if FScopeType <= TScopeType.MODULE_SCOPE then
    Exit(-2);
  if FIsWrappedFunction then
    Exit(-1);
  Result := FStartPosition;
  { such a constructor begins where its class does }
  if FIsDeclarationScope and IsDefaultConstructor(AsDeclarationScope.FFunctionKind) then
    Inc(Result);
end;

{ --- TScope: those around it --- }

{ Self and all scopes in it, each before those within it }
procedure TScope.ForEach(Callback: TScopeCallback);
var
  Scope: TScope;
begin
  Scope := Self;
  repeat
    if (Callback(Scope) = TScopeIteration.kDescend) and (Scope.FInnerScope <> nil) then
      Scope := Scope.FInnerScope
    { no further down, so to the next one, or up until there is a next one }
    else
    begin
      while Scope.FSibling = nil do
      begin
        if Scope = Self then
          Exit;
        Scope := Scope.FOuterScope;
      end;
      if Scope = Self then
        Exit;
      Scope := Scope.FSibling;
    end;
  until False;
end;

{ also true for itself }
function TScope.IsOuterScopeOf(Other: TScope): Boolean;
begin
  while (Other <> nil) and (Other <> Self) do
    Other := Other.FOuterScope;
  Result := Other <> nil;
end;

{ without a function between the two }
function TScope.IsOuterScopeUpToClosureScopeOf(Other: TScope): Boolean;
begin
  while (Other <> Self) and not Other.IsClosureScope do
    Other := Other.FOuterScope;
  Result := Other = Self;
end;

{ so many steps the program has to go at run time }
function TScope.ContextChainLength(Scope: TScope): LongInt;
var
  Current: TScope;
begin
  Result := 0;
  Current := Self;
  while Current <> Scope do
  begin
    if Current.NeedsContext then
      Inc(Result);
    Current := Current.FOuterScope;
  end;
end;

{ up to there a variable may have been added while running }
function TScope.ContextChainLengthUntilOutermostSloppyEval: LongInt;
var
  Current: TScope;
  Length: LongInt;
begin
  Result := 0;
  Length := 0;
  Current := Self;
  while Current <> nil do
  begin
    if Current.NeedsContext then
    begin
      Inc(Length);
      if Current.FIsDeclarationScope and Current.FSloppyEvalCanExtendVars then
        Result := Length;
    end;
    Current := Current.FOuterScope;
  end;
end;

function TScope.GetDeclarationScope: TDeclarationScope;
var
  Scope: TScope;
begin
  Scope := Self;
  while not Scope.FIsDeclarationScope do
    Scope := Scope.FOuterScope;
  Result := Scope.AsDeclarationScope;
end;

{ what a var in an eval belongs to in the end }
function TScope.GetNonEvalDeclarationScope: TDeclarationScope;
var
  Scope: TScope;
begin
  Scope := Self;
  while not Scope.FIsDeclarationScope or Scope.IsEvalScope do
    Scope := Scope.FOuterScope;
  Result := Scope.AsDeclarationScope;
end;

function TScope.GetClosureScope: TDeclarationScope;
var
  Scope: TScope;
begin
  Scope := Self;
  while not Scope.IsClosureScope do
    Scope := Scope.FOuterScope;
  Result := Scope.AsDeclarationScope;
end;

{ an arrow function has none of its own, so the search goes further out }
function TScope.GetReceiverScope: TDeclarationScope;
var
  Scope: TScope;
begin
  Scope := Self;
  while not Scope.IsScriptScope and
    not (Scope.FIsDeclarationScope and Scope.AsDeclarationScope.FHasThisDeclaration) do
    Scope := Scope.FOuterScope;
  Result := Scope.AsDeclarationScope;
end;

function TScope.GetHomeObjectScope: TScope;
begin
  Result := GetReceiverScope;
  { only a method can use super }
  if BindsSuper(TDeclarationScope(Result).FFunctionKind) then
    Result := Result.FOuterScope
  else
    Result := nil;
end;

{ for super(), which may be called in an arrow function or an eval }
function TScope.GetConstructorScope: TDeclarationScope;
var
  Scope: TScope;
begin
  Scope := Self;
  while (Scope <> nil) and not Scope.IsConstructorScope do
    Scope := Scope.FOuterScope;
  Result := TDeclarationScope(Scope);
end;

function TScope.GetScriptScope: TDeclarationScope;
var
  Scope: TScope;
begin
  Scope := Self;
  while not Scope.IsScriptScope do
    Scope := Scope.FOuterScope;
  Result := Scope.AsDeclarationScope;
end;

{ where the chain of contexts goes on }
function TScope.GetOuterScopeWithContext: TScope;
begin
  Result := FOuterScope;
  while (Result <> nil) and not Result.NeedsContext do
    Result := Result.FOuterScope;
end;

function TScope.ClosureFunctionKind: TFunctionKind;
begin
  if FScopeInfo <> nil then
    Result := FScopeInfo.FunctionKind
  else
    Result := GetClosureScope.FFunctionKind;
end;

{ it is always the first one }
function TScope.CatchVariable: TVariable;
begin
  Result := Variables[0];
end;

{ arrow functions within it use the same this, others have their own }
function TScope.HasThisReference: Boolean;
var
  Scope: TScope;
begin
  if FIsDeclarationScope and AsDeclarationScope.FHasThisReference then
    Exit(True);
  Scope := FInnerScope;
  while Scope <> nil do
  begin
    if not (Scope.FIsDeclarationScope and Scope.AsDeclarationScope.FHasThisDeclaration) and Scope.HasThisReference then
      Exit(True);
    Scope := Scope.FSibling;
  end;
  Result := False;
end;

{ --- TScope: declaring variables --- }

{ the variable of that name in this scope, new or old }
function TScope.Declare(Name: TAstRawString; Mode: TVariableMode; Kind: TVariableKind;
  InitializationFlag: TInitializationFlag; MaybeAssigned: TMaybeAssignedFlag; out WasAdded: Boolean): TVariable;
begin
  Result := Variables.Declare(Self, Name, Mode, Kind, InitializationFlag, MaybeAssigned, False, WasAdded);
  { at the end of the block something is to be done for these }
  if Mode = TVariableMode.kUsing then
    FHasUsingDeclaration := True
  else if Mode = TVariableMode.kAwaitUsing then
    FHasAwaitUsingDeclaration := True;
  if WasAdded then
    Locals.Add(Result);
end;

function TScope.LookupLocal(Name: TAstRawString): TVariable;
begin
  Result := Variables.Lookup(Name);
end;

{ either from this script or from the description }
function TScope.LookupInScopeOrScopeInfo(Name: TAstRawString; Cache: TScope): TVariable;
begin
  Result := Variables.Lookup(Name);
  if (Result = nil) and (FScopeInfo <> nil) then
    Result := LookupInScopeInfo(Name, Cache);
end;

{ Cache is where the variable is put, so that it is found faster the next time }
function TScope.LookupInScopeInfo(Name: TAstRawString; Cache: TScope): TVariable;
var
  Location: TVariableLocation;
  Index: LongInt;
  Found: TVariableLookupResult;
  WasAdded: Boolean;
begin
  if FScopeInfo = nil then
    Exit(nil);
  { most are in the context }
  Location := TVariableLocation.CONTEXT;
  Index := FScopeInfo.ContextSlotIndex(Name, Found);
  if Index < 0 then
  begin
    Index := 0;
    { exports and imports are not in the context, but in the module }
    if IsModuleScope then
    begin
      Location := TVariableLocation.MODULE;
      Index := FScopeInfo.ModuleIndex(Name, Found);
    end;
    if Index = 0 then
    begin
      { or it is the name of the function itself }
      Index := FScopeInfo.FunctionContextSlotIndex(Name);
      if Index < 0 then
        Exit(nil);
      AsDeclarationScope.DeclareFunctionVar(Name, Cache).AllocateTo(TVariableLocation.CONTEXT, Index);
      Exit(Cache.Variables.Lookup(Name));
    end;
  end;
  { there is one for it already }
  if IsClassScope and (FScopeInfo.SavedClassVariable = Name) then
  begin
    Result := AsClassScope.FClassVariable;
    Cache.Variables.Add(Result);
    Exit;
  end;
  Result := Cache.Variables.Declare(Self, Name, Found.Mode, TVariableKind.NORMAL_VARIABLE, Found.InitializationFlag,
    Found.MaybeAssigned, False, WasAdded);
  Result.AllocateTo(Location, Index);
  Result.FInitializerPosition := Found.InitializerPosition;
end;

{ a declaration in the script. IsAllowed becomes False if the name is taken }
function TScope.DeclareVariable(Declaration: TDeclaration; Name: TAstRawString; Mode: TVariableMode;
  Kind: TVariableKind; Init: TInitializationFlag; out WasAdded, IsRedefinition: Boolean;
  var IsAllowed: Boolean): TVariable;
begin
  { a var goes through blocks up to the function }
  if (Mode = TVariableMode.kVar) and not FIsDeclarationScope then
    Exit(GetDeclarationScope.DeclareVariable(Declaration, Name, Mode, Kind, Init, WasAdded, IsRedefinition,
      IsAllowed));
  IsRedefinition := False;
  Result := LookupLocal(Name);
  WasAdded := Result = nil;
  if WasAdded then
  begin
    if IsEvalScope and (FLanguageMode = TLanguageMode.kSloppy) and (Mode = TVariableMode.kVar) then
    begin
      { It goes to the function around the eval, when the script runs. }
      Result := NonLocal(Name, TVariableMode.kDynamic);
      Result.SetIsUsed;
    end
    else
      Result := Declare(Name, Mode, Kind, Init, TMaybeAssignedFlag.kNotAssigned, WasAdded);
  end
  else
  begin
    { var a; var a; is allowed, and the second one can give it a value }
    Result.SetMaybeAssigned;
    if IsLexicalVariableMode(Mode) or IsLexicalVariableMode(Result.FMode) then
    begin
      { Two functions with the same name in a block are allowed in sloppy mode. }
      IsAllowed := Result.IsSloppyBlockFunction and (Kind = TVariableKind.SLOPPY_BLOCK_FUNCTION_VARIABLE);
      IsRedefinition := IsAllowed;
    end;
  end;
  Declarations.Add(Declaration);
  Declaration.FVariable := Result;
end;

{ the same without a node, for functions in blocks and for simple names }
function TScope.DeclareVariableName(Name: TAstRawString; Mode: TVariableMode; out WasAdded: Boolean;
  Kind: TVariableKind): TVariable;
begin
  if (Mode = TVariableMode.kVar) and not FIsDeclarationScope then
    Exit(GetDeclarationScope.DeclareVariableName(Name, Mode, WasAdded, Kind));
  Result := Declare(Name, Mode, Kind, TInitializationFlag.kCreatedInitialized, TMaybeAssignedFlag.kNotAssigned,
    WasAdded);
  if not WasAdded then
  begin
    if (IsLexicalVariableMode(Mode) or IsLexicalVariableMode(Result.FMode)) and
      not (Result.IsSloppyBlockFunction and (Kind = TVariableKind.SLOPPY_BLOCK_FUNCTION_VARIABLE)) then
      Exit(nil);
    Result.SetMaybeAssigned;
  end;
  Result.SetIsUsed;
end;

{ the exception is there from the beginning }
function TScope.DeclareCatchVariableName(Name: TAstRawString): TVariable;
var
  WasAdded: Boolean;
begin
  Result := Declare(Name, TVariableMode.kVar, TVariableKind.NORMAL_VARIABLE, TInitializationFlag.kCreatedInitialized,
    TMaybeAssignedFlag.kNotAssigned, WasAdded);
  Result.SetIsUsed;
end;

{ where the methods find the object that they were written in, as they look for super from there }
function TScope.DeclareHomeObjectVariable(Factory: TAstValueFactory): TVariable;
var
  WasAdded: Boolean;
begin
  Result := Declare(Factory[TAstString.kDotHomeObjectString], TVariableMode.kConst, TVariableKind.NORMAL_VARIABLE,
    TInitializationFlag.kCreatedInitialized, TMaybeAssignedFlag.kNotAssigned, WasAdded);
  Result.SetIsUsed;
  { methods are other functions, so it has to be in the context }
  Result.ForceContextAllocation;
end;

function TScope.DeclareStaticHomeObjectVariable(Factory: TAstValueFactory): TVariable;
var
  WasAdded: Boolean;
begin
  Result := Declare(Factory[TAstString.kDotStaticHomeObjectString], TVariableMode.kConst,
    TVariableKind.NORMAL_VARIABLE, TInitializationFlag.kCreatedInitialized, TMaybeAssignedFlag.kNotAssigned, WasAdded);
  Result.SetIsUsed;
  Result.ForceContextAllocation;
end;

{ which variable it is can only be said once all scopes are known }
function TScope.NewUnresolved(Name: TAstRawString; Position: LongInt): TVariableProxy;
begin
  Result := TVariableProxy.Create(Name, Position);
  UnresolvedList.Add(Result);
end;

procedure TScope.AddUnresolved(Proxy: TVariableProxy);
begin
  UnresolvedList.Add(Proxy);
end;

{ it stays in the list, but is passed over }
procedure TScope.DeleteUnresolved(Proxy: TVariableProxy);
begin
  Proxy.FIsRemovedFromUnresolved := True;
end;

{ for the use of the parser and the generator of bytecode }
function TScope.NewTemporary(Name: TAstRawString): TVariable;
begin
  Result := NewTemporaryWith(Name, TMaybeAssignedFlag.kMaybeAssigned);
end;

function TScope.NewTemporaryWith(Name: TAstRawString; MaybeAssigned: TMaybeAssignedFlag): TVariable;
var
  Scope: TDeclarationScope;
begin
  { it goes to the function, so that it can be in a register }
  Scope := GetClosureScope;
  Result := TVariable.Create(Scope, Name, TVariableMode.kTemporary, TVariableKind.NORMAL_VARIABLE,
    TInitializationFlag.kCreatedInitialized);
  Scope.AddLocal(Result);
  if MaybeAssigned = TMaybeAssignedFlag.kMaybeAssigned then
    Result.SetMaybeAssigned;
end;

{ to find a name that would be there twice }
function TScope.FindVariableDeclaredIn(Scope: TScope; Limit: TVariableMode): TAstRawString;
var
  I: LongInt;
  Variable: TVariable;
begin
  for I := 0 to Scope.Variables.Count - 1 do
  begin
    Result := Scope.Variables[I].FName;
    Variable := LookupLocal(Result);
    if (Variable <> nil) and (Variable.FMode <= Limit) then
      Exit;
  end;
  Result := nil;
end;

{ there is an eval(...) here, which can use everything around it }
procedure TScope.RecordEvalCall;
var
  ReceiverScope: TDeclarationScope;
begin
  FCallsEval := True;
  { in strict code an eval has its own variables }
  if FLanguageMode = TLanguageMode.kSloppy then
    GetDeclarationScope.RecordDeclarationScopeEvalCall;
  RecordInnerScopeEvalCall;
  { eval can use super, so it must be there }
  ReceiverScope := GetReceiverScope;
  if BindsSuper(ReceiverScope.FFunctionKind) then
    ReceiverScope.RecordSuperPropertyUsage;
end;

{ all around it must keep their variables, as the eval may name them }
procedure TScope.RecordInnerScopeEvalCall;
var
  Scope: TScope;
begin
  FInnerScopeCallsEval := True;
  Scope := FOuterScope;
  { further out it is known already }
  while (Scope <> nil) and not Scope.FInnerScopeCallsEval do
  begin
    Scope.FInnerScopeCallsEval := True;
    Scope := Scope.FOuterScope;
  end;
end;

procedure TScope.ForceContextAllocationForParameters;
begin
  FHasForcedContextAllocationForParameters := True;
end;

{ --- TScope: finding variables --- }

{ a name that has to be looked for at run time }
function TScope.NonLocal(Name: TAstRawString; Mode: TVariableMode): TVariable;
var
  WasAdded: Boolean;
begin
  Result := Variables.Declare(Self, Name, Mode, TVariableKind.NORMAL_VARIABLE,
    TInitializationFlag.kCreatedInitialized, TMaybeAssignedFlag.kNotAssigned, False, WasAdded);
  Result.AllocateTo(TVariableLocation.LOOKUP, -1);
end;

{ no answer is possible while compiling }
procedure TScope.ForceDynamicLookup(Proxy: TVariableProxy);
begin
  Proxy.BindTo(NonLocal(Proxy.FName, TVariableMode.kDynamic));
end;

{ Those of an earlier compilation are found in the descriptions, and are kept in the innermost such scope,
  CacheScope. AccessPosition becomes the place of the function or eval in which it is used, once that is left: the
  variable has its value if it got it before that. }
class function TScope.Lookup(IsDeserialized: Boolean; Proxy: TVariableProxy; Scope: TScope;
  var AccessPosition: LongInt; CacheScope: TScope; ForceContextAllocation: Boolean): TVariable;
begin
  { the cache may have it from before }
  if IsDeserialized then
  begin
    Result := CacheScope.Variables.Lookup(Proxy.FName);
    if Result <> nil then
      Exit;
  end;
  repeat
    if IsDeserialized then
      Result := Scope.LookupInScopeInfo(Proxy.FName, CacheScope)
    else
    begin
      Result := Scope.LookupLocal(Proxy.FName);
      { used by a function within, so it has to outlive this one }
      if (Result <> nil) and ForceContextAllocation and not Result.IsDynamic then
        Result.ForceContextAllocation;
    end;
    if Result <> nil then
      Exit;
    if Scope.FOuterScope = nil then
      Break;
    { such a function is there from the start of the scope around it }
    if Scope.FIsHoistedInContext then
      AccessPosition := Scope.FOuterScope.FStartPosition
    { and an eval runs where it was called }
    else if Scope.IsEvalScope then
      AccessPosition := Scope.AsDeclarationScope.FEvalPosition;
    { at run time there may be a variable here that nobody knows of now }
    if Scope.FIsDynamicScope then
    begin
      if Scope.FIsDeclarationScope and Scope.FSloppyEvalCanExtendVars then
        Exit(LookupSloppyEval(Proxy, Scope, AccessPosition, CacheScope, ForceContextAllocation));
      if Scope.IsWithScope then
        Exit(LookupWith(Proxy, Scope, AccessPosition, CacheScope, ForceContextAllocation));
    end;
    { from here on it is used from another function }
    if Scope.IsFunctionScope then
      ForceContextAllocation := True;
    Scope := Scope.FOuterScope;
    { from here on there are only descriptions }
    if not IsDeserialized and (Scope.FScopeInfo <> nil) then
      Exit(Lookup(True, Proxy, Scope, AccessPosition, Scope, False));
  until False;
  { It is none of the script, so it is a property of the global object, or not there at all. }
  if not IsDeserialized then
    CacheScope := Scope;
  Result := Scope.AsDeclarationScope.DeclareDynamicGlobal(Proxy.FName, TVariableKind.NORMAL_VARIABLE, CacheScope);
end;

{ goes on behind a scope that may have more than is known }
class function TScope.LookupOutside(Proxy: TVariableProxy; Scope: TScope; var AccessPosition: LongInt;
  CacheScope: TScope; ForceContextAllocation: Boolean): TVariable;
begin
  Scope := Scope.FOuterScope;
  if Scope.FScopeInfo = nil then
    Result := Lookup(False, Proxy, Scope, AccessPosition, nil, ForceContextAllocation)
  else
    Result := Lookup(True, Proxy, Scope, AccessPosition, CacheScope, False);
end;

class function TScope.LookupWith(Proxy: TVariableProxy; Scope: TScope; var AccessPosition: LongInt;
  CacheScope: TScope; ForceContextAllocation: Boolean): TVariable;
var
  Variable: TVariable;
begin
  { The object of with may have a property of that name, or not: then it is Variable, which must be where it can be
    found then. }
  Variable := LookupOutside(Proxy, Scope, AccessPosition, CacheScope, ForceContextAllocation);
  { it can only be found by its name if it is in a context }
  if not Variable.IsDynamic and Variable.IsUnallocated then
  begin
    Variable.SetIsUsed;
    Variable.ForceContextAllocation;
    if Proxy.FIsAssigned then
      Variable.SetMaybeAssigned;
  end;
  if CacheScope <> nil then
  begin
    { the name now means the dynamic one }
    CacheScope.Variables.Remove(Variable);
    Scope := CacheScope;
  end;
  Result := Scope.NonLocal(Proxy.FName, TVariableMode.kDynamic);
  Result.FLocalIfNotShadowed := Variable;
end;

class function TScope.LookupSloppyEval(Proxy: TVariableProxy; Scope: TScope; var AccessPosition: LongInt;
  CacheScope: TScope; ForceContextAllocation: Boolean): TVariable;
var
  EntryCache: TScope;
  Variable: TVariable;
begin
  EntryCache := CacheScope;
  if CacheScope = nil then
    EntryCache := Scope.FOuterScope;
  Variable := LookupOutside(Proxy, Scope, AccessPosition, EntryCache, ForceContextAllocation);
  if CacheScope <> nil then
    Scope := CacheScope;
  { An eval may have made one of that name. If it did not, it is the one that is found now. }
  if Variable.IsGlobalObjectProperty then
    Variable := Scope.NonLocal(Proxy.FName, TVariableMode.kDynamicGlobal);
  if Variable.IsDynamic then
    Exit(Variable);
  if CacheScope <> nil then
    CacheScope.Variables.Remove(Variable);
  Result := Scope.NonLocal(Proxy.FName, TVariableMode.kDynamicLocal);
  Result.FLocalIfNotShadowed := Variable;
end;

{ Must it be asked whether the variable has a value yet where Proxy uses it? }
function TScope.UpdateNeedsHoleCheck(Variable: TVariable; Proxy: TVariableProxy; AccessPosition: LongInt): Boolean;

  { it is marked where it is used, and the variable as one that needs a mark for having no value }
  procedure SetNeedsHoleCheck(Target: TVariable; Flags: THoleInitializations);
  begin
    Proxy.FHoleCheckMode := THoleCheckMode.kRequired;
    if Target.FScope.FScopeInfo <> nil then
      Target.FHoleCheckState := THoleCheckState.kForce;
    Target.ForceHoleInitialization(Flags);
  end;

var
  Target: TVariable;
  IsSameClosureScope: Boolean;
begin
  Result := False;
  { found out before, for a variable from an earlier compilation }
  if Variable.FHoleCheckState = THoleCheckState.kSkip then
    Exit;
  if Variable.FHoleCheckState = THoleCheckState.kForce then
  begin
    Target := Variable;
    if Variable.FMode = TVariableMode.kDynamicLocal then
      Target := Variable.FLocalIfNotShadowed;
    SetNeedsHoleCheck(Target, [THoleInitialization.kHasHoleCheckUseInDifferentClosureScope]);
    Exit(True);
  end;
  { the eval may have added nothing, so the one behind it counts }
  if Variable.FMode = TVariableMode.kDynamicLocal then
  begin
    Result := UpdateNeedsHoleCheck(Variable.FLocalIfNotShadowed, Proxy, AccessPosition);
    if Result then
      Variable.FHoleCheckState := THoleCheckState.kForce
    else
      Variable.FHoleCheckState := THoleCheckState.kSkip;
    Exit;
  end;
  if Variable.FMode = TVariableMode.kDynamic then
  begin
    { It is asked when it is looked for, but the variable behind it must be marked. }
    if (Variable.FLocalIfNotShadowed <> nil) and
      UpdateNeedsHoleCheck(Variable.FLocalIfNotShadowed, Proxy, AccessPosition) then
      Proxy.FHoleCheckMode := THoleCheckMode.kElided;
    Exit;
  end;
  { it has a value from the start }
  if Variable.FInitializationFlag = TInitializationFlag.kCreatedInitialized then
    Exit;
  { another module may not have run yet }
  if (Variable.FLocation = TVariableLocation.MODULE) and not Variable.IsExport then
  begin
    SetNeedsHoleCheck(Variable, [THoleInitialization.kHasHoleCheckUseInDifferentClosureScope,
      THoleInitialization.kHasHoleCheckUseInSameClosureScope]);
    Exit(True);
  end;
  { within one function the order of the text tells more }
  IsSameClosureScope := Variable.FScope.IsOuterScopeUpToClosureScopeOf(Self);
  { it is used before the end of its declaration }
  if Variable.FInitializerPosition >= AccessPosition then
  begin
    if IsSameClosureScope then
      SetNeedsHoleCheck(Variable, [THoleInitialization.kHasHoleCheckUseInSameClosureScope])
    else
      SetNeedsHoleCheck(Variable, [THoleInitialization.kHasHoleCheckUseInDifferentClosureScope]);
    Exit(True);
  end;
  { Where it got its value would not be known when the function is compiled later. }
  if not IsSameClosureScope and
    (Variable.FInitializerPosition - Variable.FScope.FStartPosition >= kMaxVariablePositionDistance) then
  begin
    SetNeedsHoleCheck(Variable, [THoleInitialization.kHasHoleCheckUseInDifferentClosureScope]);
    Exit(True);
  end;
  if Variable.FScope.FScopeInfo <> nil then
    Variable.FHoleCheckState := THoleCheckState.kSkip;
end;

{ one that is never assigned to can be treated as a constant }
procedure TScope.UpdateVariableMaybeAssigned(Variable: TVariable; Proxy: TVariableProxy);
begin
  if Proxy.FIsAssigned then
    Variable.SetMaybeAssigned
  else if Proxy.FIsInsideTryCatch then
  begin
    { A generator that is resumed with an exception can leave a variable without its value. }
    while Variable.FLocalIfNotShadowed <> nil do
      Variable := Variable.FLocalIfNotShadowed;
    if not Variable.FScope.IsOuterScopeUpToClosureScopeOf(Self) and
      IsGeneratorFunction(Variable.FScope.ClosureFunctionKind) then
      Variable.SetMaybeAssigned;
  end;
end;

{ finds the variable that a name means }
procedure TScope.ResolveVariable(Proxy: TVariableProxy);
var
  AccessPosition: LongInt;
  Scope: TScope;
  Variable: TVariable;
begin
  AccessPosition := Proxy.FPosition;
  Scope := Self;
  { super begins at the class or object, not at the place of its use }
  if Proxy.FIsHomeObject then
    Scope := GetHomeObjectScope;
  if Proxy.FIsHomeObject and (Scope.FScopeInfo <> nil) then
    Variable := Lookup(True, Proxy, Scope, AccessPosition, Scope, False)
  else
    Variable := Lookup(False, Proxy, Scope, AccessPosition, nil, False);
  UpdateNeedsHoleCheck(Variable, Proxy, AccessPosition);
  Proxy.BindTo(Variable);
  UpdateVariableMaybeAssigned(Variable, Proxy);
end;

{ for this scope and all in it }
procedure TScope.ResolveVariablesRecursively;
var
  I: LongInt;
  Scope: TScope;
begin
  for I := 0 to UnresolvedList.Count - 1 do
    if not UnresolvedList[I].FIsRemovedFromUnresolved then
      ResolveVariable(UnresolvedList[I]);
  Scope := FInnerScope;
  while Scope <> nil do
  begin
    Scope.ResolveVariablesRecursively;
    Scope := Scope.FSibling;
  end;
end;

{ --- TScope: places for variables --- }

{ an eval might use or change any that has a name }
procedure TScope.MarkMaybeAssignedIfEval(Variable: TVariable);
begin
  if Variable.FName.IsEmpty or not FInnerScopeCallsEval then
    Exit;
  Variable.SetIsUsed;
  if not Variable.IsThis then
    Variable.SetMaybeAssigned;
end;

{ globals are properties of an object, and what nobody uses needs no place }
function TScope.MustAllocate(Variable: TVariable): Boolean;
begin
  Result := not Variable.IsGlobalObjectProperty and Variable.FIsUsed;
end;

{ a register is gone when the function returns, a context stays as long as somebody needs it }
function TScope.MustAllocateInContext(Variable: TVariable): Boolean;
begin
  { these are never used by another function }
  if Variable.FMode = TVariableMode.kTemporary then
    Exit(False);
  { of these other scripts and functions may know }
  if IsCatchScope or (IsScriptScope or IsEvalScope) and IsLexicalVariableMode(Variable.FMode) then
    Exit(True);
  Result := Variable.FHasForcedContextAllocation or FInnerScopeCallsEval;
end;

{ a block has no registers of its own, so they are counted by the function }
procedure TScope.AllocateStackSlot(Variable: TVariable);
begin
  if IsBlockScope then
    FOuterScope.GetDeclarationScope.AllocateStackSlot(Variable)
  else
  begin
    Variable.AllocateTo(TVariableLocation.LOCAL, FStackSlotCount);
    Inc(FStackSlotCount);
  end;
end;

{ the next place in the context }
procedure TScope.AllocateHeapSlot(Variable: TVariable);
begin
  Variable.AllocateTo(TVariableLocation.CONTEXT, FHeapSlotCount);
  Inc(FHeapSlotCount);
end;

{ a place for one that is no parameter }
procedure TScope.AllocateNonParameterLocal(Variable: TVariable);
begin
  if not Variable.IsUnallocated then
    Exit;
  { this can make it a used one }
  MarkMaybeAssignedIfEval(Variable);
  if not MustAllocate(Variable) then
    Exit;
  if MustAllocateInContext(Variable) then
    AllocateHeapSlot(Variable)
  else
    AllocateStackSlot(Variable);
end;

{ the order here is the order of the places }
procedure TScope.AllocateNonParameterLocalsAndDeclaredGlobals;
var
  I: LongInt;
begin
  if FIsDeclarationScope and AsDeclarationScope.IsArrowScope then
  begin
    { Temporary ones may have been made before it was known that it is one. They come last, so that the order does not
      depend on that. }
    for I := 0 to Locals.Count - 1 do
      if Locals[I].FMode <> TVariableMode.kTemporary then
        AllocateNonParameterLocal(Locals[I]);
    for I := 0 to Locals.Count - 1 do
      if Locals[I].FMode = TVariableMode.kTemporary then
        AllocateNonParameterLocal(Locals[I]);
  end
  else
    for I := 0 to Locals.Count - 1 do
      AllocateNonParameterLocal(Locals[I]);
  { at last the hidden ones of a function }
  if FIsDeclarationScope then
    AsDeclarationScope.AllocateLocals;
end;

{ all places for one scope. Those within it are next }
function AllocateVariablesOf(Scope: TScope): TScopeIteration;
begin
  { one more place, for what the eval adds }
  if Scope.FSloppyEvalCanExtendVars then
    Scope.FHeapSlotCount := kMinContextExtendedSlots;
  if Scope.FIsDeclarationScope then
  begin
    Scope.AsDeclarationScope.AllocateReceiver;
    if Scope.IsFunctionScope then
      Scope.AsDeclarationScope.AllocateParameterLocals;
  end;
  Scope.AllocateNonParameterLocalsAndDeclaredGlobals;
  { with nothing in it no context is made, unless something else needs it }
  if (Scope.FHeapSlotCount = Scope.ContextHeaderLength) and
    not (Scope.IsWithScope or Scope.IsModuleScope or Scope.ForceContextForLanguageMode or
    (Scope.IsFunctionScope or Scope.IsBlockScope) and Scope.FSloppyEvalCanExtendVars) then
    Scope.FHeapSlotCount := 0;
  Result := TScopeIteration.kDescend;
end;

procedure TScope.AllocateVariablesRecursively;
begin
  ForEach(@AllocateVariablesOf);
end;

{ in the console let and const can be declared again, so they are kept apart from others }
procedure TScope.RewriteReplGlobalVariables;
var
  Scope: TScope;
  I: LongInt;
begin
  if not GetScriptScope.IsReplModeScope then
    Exit;
  Scope := Self;
  while Scope <> nil do
  begin
    for I := 0 to Scope.Variables.Count - 1 do
      if Scope.Variables[I].IsReplGlobal then
        Scope.Variables[I].FLocation := TVariableLocation.REPL_GLOBAL;
    Scope := Scope.FOuterScope;
  end;
end;

{ --- TDeclarationScope --- }

{ a scope of a function, script, module or eval }
constructor TDeclarationScope.Create(AOuterScope: TScope; AScopeType: TScopeType; AFunctionKind: TFunctionKind);
begin
  inherited Create(AOuterScope, AScopeType);
  FFunctionKind := AFunctionKind;
  SetDeclarationDefaults;
end;

{ the same from an earlier compilation }
constructor TDeclarationScope.CreateFrom(Info: TScopeInfo; AScopeType: TScopeType);
begin
  inherited CreateFrom(Info, AScopeType);
  FFunctionKind := Info.FunctionKind;
  SetDeclarationDefaults;
  if IsEvalScope then
    FEvalPosition := Info.EvalPosition;
  if Info.SloppyEvalCanExtendVars then
  begin
    FSloppyEvalCanExtendVars := True;
    FIsDynamicScope := True;
  end;
  FClassScopeHasPrivateBrand := Info.ClassScopeHasPrivateBrand;
end;

{ the outermost one, which has no scope around it }
constructor TDeclarationScope.CreateScriptScope(Factory: TAstValueFactory; Mode: TREPLMode);
begin
  { the console can wait at the top, like an async function }
  if Mode = TREPLMode.kYes then
    Create(nil, TScopeType.REPL_MODE_SCOPE, TFunctionKind.kAsyncFunction)
  else
    Create(nil, TScopeType.SCRIPT_SCOPE);
  FReceiver := DeclareDynamicGlobal(Factory[TAstString.kThisString], TVariableKind.THIS_VARIABLE, Self);
end;

procedure TDeclarationScope.SetDeclarationDefaults;
begin
  FIsDeclarationScope := True;
  FHasSimpleParameters := True;
  { these have a this that is their own }
  FHasThisDeclaration := IsFunctionScope and not IsArrowScope or IsModuleScope;
  FEvalPosition := kNoSourcePosition;
end;

{ only needed if what is compiled now uses this }
procedure TDeclarationScope.DeserializeReceiver(Factory: TAstValueFactory);
begin
  if IsScriptScope then
    Exit;
  DeclareThis(Factory);
  FReceiver.AllocateTo(TVariableLocation.CONTEXT, FScopeInfo.ReceiverContextSlotIndex);
end;

{ the eval is directly in this function }
procedure TDeclarationScope.RecordDeclarationScopeEvalCall;
begin
  FCallsEval := True;
  { What an eval in these declares becomes global, or goes to a scope further out. }
  if IsScriptScope or IsEvalScope then
    Exit;
  FIsDynamicScope := True;
  FSloppyEvalCanExtendVars := True;
end;

{ the object or class has to keep itself for super }
procedure TDeclarationScope.RecordSuperPropertyUsage;
begin
  FUsesSuperProperty := True;
  GetHomeObjectScope.FNeedsHomeObject := True;
end;

{ it is a variable like any other, but does not stand in the list of names }
procedure TDeclarationScope.DeclareThis(Factory: TAstValueFactory);
begin
  if IsDerivedConstructor(FFunctionKind) then
  begin
    { it has no value until super() is called }
    FReceiver := TVariable.Create(Self, Factory[TAstString.kThisString], TVariableMode.kConst,
      TVariableKind.THIS_VARIABLE, TInitializationFlag.kNeedsInitialization);
    FReceiver.ForceHoleInitialization([THoleInitialization.kHasHoleCheckUseInDifferentClosureScope,
      THoleInitialization.kHasHoleCheckUseInSameClosureScope]);
  end
  else
    { in other functions it is there from the beginning }
    FReceiver := TVariable.Create(Self, Factory[TAstString.kThisString], TVariableMode.kVar,
      TVariableKind.THIS_VARIABLE, TInitializationFlag.kCreatedInitialized);
  Locals.Add(FReceiver);
end;

{ each function has one, unless it is an arrow function }
procedure TDeclarationScope.DeclareArguments(Factory: TAstValueFactory);
var
  WasAdded: Boolean;
begin
  if FArguments <> nil then
    Exit;
  FArguments := Declare(Factory[TAstString.kArgumentsString], TVariableMode.kVar, TVariableKind.NORMAL_VARIABLE,
    TInitializationFlag.kCreatedInitialized, TMaybeAssignedFlag.kNotAssigned, WasAdded);
  { let arguments hides it }
  if not WasAdded and IsLexicalVariableMode(FArguments.FMode) and FHasSimpleParameters then
    FArguments := nil;
end;

{ what each function has that is no arrow function }
procedure TDeclarationScope.DeclareDefaultFunctionVariables(Factory: TAstValueFactory);
var
  WasAdded: Boolean;
begin
  DeclareThis(Factory);
  { the value of new.target }
  FNewTarget := Declare(Factory[TAstString.kDotNewTargetString], TVariableMode.kConst,
    TVariableKind.NORMAL_VARIABLE, TInitializationFlag.kCreatedInitialized, TMaybeAssignedFlag.kNotAssigned, WasAdded);
  { super() has to know which constructor it is in }
  if BindsSuper(FFunctionKind) then
    FThisFunction := Declare(Factory[TAstString.kDotThisFunctionString], TVariableMode.kConst,
      TVariableKind.NORMAL_VARIABLE, TInitializationFlag.kCreatedInitialized, TMaybeAssignedFlag.kNotAssigned,
      WasAdded);
end;

{ the name in let a = function b(), which only b itself can use }
function TDeclarationScope.DeclareFunctionVar(Name: TAstRawString; Cache: TScope): TVariable;
var
  Kind: TVariableKind;
begin
  if Cache = nil then
    Cache := Self
  { it was made for another use of the name }
  else if FFunctionVariable <> nil then
    Exit(FFunctionVariable);
  Kind := TVariableKind.NORMAL_VARIABLE;
  { in old code an assignment to it is ignored }
  if FLanguageMode = TLanguageMode.kSloppy then
    Kind := TVariableKind.SLOPPY_FUNCTION_NAME_VARIABLE;
  FFunctionVariable := TVariable.Create(Self, Name, TVariableMode.kConst, Kind,
    TInitializationFlag.kCreatedInitialized);
  { the eval may add one with this name }
  if FSloppyEvalCanExtendVars then
    Cache.NonLocal(Name, TVariableMode.kDynamic)
  else
    Cache.Variables.Add(FFunctionVariable);
  Result := FFunctionVariable;
end;

{ the object by which a generator goes on where it was }
function TDeclarationScope.DeclareGeneratorObjectVar(Name: TAstRawString): TVariable;
begin
  Result := NewTemporaryWith(Name, TMaybeAssignedFlag.kNotAssigned);
  FGeneratorObject := Result;
  Result.SetIsUsed;
end;

{ the variable is declared already, but not that it is a parameter }
function TDeclarationScope.DeclareParameter(Name: TAstRawString; Mode: TVariableMode; IsRest: Boolean;
  Factory: TAstValueFactory; Position: LongInt): TVariable;
begin
  { a pattern has no name, so it gets a hidden variable }
  if Mode = TVariableMode.kTemporary then
    Result := NewTemporary(Name)
  else
    Result := LookupLocal(Name);
  FHasRest := IsRest;
  Result.FInitializerPosition := Position;
  Parameters.Add(Result);
  { .length does not count the one with ... }
  if not IsRest then
    Inc(FParameterCount);
  if Name = Factory[TAstString.kArgumentsString] then
    FHasArgumentsParameter := True;
end;

{ a name that nobody has declared, until the program runs }
function TDeclarationScope.DeclareDynamicGlobal(Name: TAstRawString; Kind: TVariableKind; Cache: TScope): TVariable;
var
  WasAdded: Boolean;
begin
  Result := Cache.Variables.Declare(Self, Name, TVariableMode.kDynamicGlobal, Kind,
    TInitializationFlag.kCreatedInitialized, TMaybeAssignedFlag.kNotAssigned, False, WasAdded);
end;

{ it is only known at the end if it is also a var }
procedure TDeclarationScope.DeclareSloppyBlockFunction(Statement: TSloppyBlockFunctionStatement);
begin
  FSloppyBlockFunctions.Add(Statement);
end;

{ Annex B.3.2 of the standard: a function in a block is also a var of the function around it, unless there would be an
  error if var stood there instead. }
procedure TDeclarationScope.HoistSloppyBlockFunctions;
var
  ParameterScope, EndScope, QueryScope: TScope;
  I: LongInt;
  Statement: TSloppyBlockFunctionStatement;
  Name: TAstRawString;
  Variable: TVariable;
  ShouldHoist, WasAdded, IsRedefinition, IsAllowed: Boolean;
  Target: TVariableProxy;
  Assignment: TAssignment;
begin
  if FSloppyBlockFunctions.Count = 0 then
    Exit;
  { with patterns the parameters are in a scope of their own }
  ParameterScope := Self;
  if not HasSimpleParameters then
    ParameterScope := FOuterScope;
  { the search ends at the function }
  EndScope := GetNonEvalDeclarationScope.FOuterScope;
  for I := 0 to FSloppyBlockFunctions.Count - 1 do
  begin
    Statement := FSloppyBlockFunctions[I];
    Name := Statement.Name;
    Variable := ParameterScope.LookupLocal(Name);
    { the parameter would lose its value otherwise }
    if (Variable <> nil) and (Variable.FKind = TVariableKind.PARAMETER_VARIABLE) then
      Continue;
    { is there a let or const of that name on the way? }
    QueryScope := Statement.Scope.FOuterScope;
    repeat
      Variable := QueryScope.LookupInScopeOrScopeInfo(Name, QueryScope);
      ShouldHoist := (Variable = nil) or not IsLexicalVariableMode(Variable.FMode) or Variable.IsSloppyBlockFunction;
      QueryScope := QueryScope.FOuterScope;
    until not ShouldHoist or (QueryScope = EndScope);
    if not ShouldHoist then
      Continue;
    { there can be no conflict any more }
    IsAllowed := True;
    Variable := DeclareVariable(TVariableDeclaration.Create(Statement.FPosition), Name, TVariableMode.kVar,
      TVariableKind.NORMAL_VARIABLE, TInitializationFlag.kCreatedInitialized, WasAdded, IsRedefinition, IsAllowed);
    { when the block is run, the var gets the function too }
    Target := TVariableProxy.Create(Variable);
    if Statement.FInit <> TToken.kInit then
      Target.SetIsAssigned;
    Assignment := TAssignment.Create(TNodeType.kAssignment, Statement.FInit, Target,
      TVariableProxy.Create(Statement.FVariable), Statement.FPosition);
    Assignment.FLookupHoistingMode := TLookupHoistingMode.kLegacySloppy;
    Statement.FStatement := TExpressionStatement.Create(Assignment, Statement.FPosition);
  end;
end;

function TDeclarationScope.CheckConflictingVarDeclarations: TDeclaration;
var
  I: LongInt;
  Current, EndScope: TScope;
  Other: TVariable;
begin
  { var in a block with a let of the same name }
  for I := 0 to Declarations.Count - 1 do
  begin
    Result := Declarations[I];
    if (Result.FNodeType <> TNodeType.kVariableDeclaration) or (TVariableDeclaration(Result).FNestedScope = nil) or
      not (Result.FVariable.FMode in [TVariableMode.kVar, TVariableMode.kDynamic]) then
      Continue;
    Current := TVariableDeclaration(Result).FNestedScope;
    repeat
      { the name of an exception is allowed }
      if not Current.IsCatchScope and (Current.LookupLocal(Result.FVariable.FName) <> nil) then
        Exit;
      Current := Current.FOuterScope;
    until Current = Self;
  end;
  { only such an eval gives its var to the function around }
  if not IsEvalScope or (FLanguageMode <> TLanguageMode.kSloppy) then
    Exit(nil);
  { a var of an eval with a let around the eval }
  EndScope := FOuterScope.GetNonEvalDeclarationScope.FOuterScope;
  for I := 0 to Declarations.Count - 1 do
  begin
    Result := Declarations[I];
    if IsLexicalVariableMode(Result.FVariable.FMode) then
      Continue;
    Current := FOuterScope;
    repeat
      Other := Current.LookupInScopeOrScopeInfo(Result.FVariable.FName, Current);
      if (Other <> nil) and not Current.IsCatchScope then
      begin
        if IsLexicalVariableMode(Other.FMode) then
          Exit;
        { it may be hidden from now on }
        if Current.FSloppyEvalCanExtendVars then
          Current.AsDeclarationScope.FFunctionVariable := nil;
        Break;
      end;
      Current := Current.FOuterScope;
    until Current = EndScope;
  end;
  Result := nil;
end;

{ once a pattern or a default value is found }
procedure TDeclarationScope.MakeParametersNonSimple;
var
  I: LongInt;
begin
  FHasSimpleParameters := False;
  for I := 0 to Variables.Count - 1 do
    if Variables[I].FKind = TVariableKind.PARAMETER_VARIABLE then
      Variables[I].MakeParameterNonSimple;
end;

procedure TDeclarationScope.AddLocal(Variable: TVariable);
begin
  Locals.Add(Variable);
end;

{ when it turns out that what was read are the parameters of an arrow function }
procedure TDeclarationScope.TakeUnresolvedReferencesFromParent;
begin
  UnresolvedList.AddAll(FOuterScope.UnresolvedList);
  FOuterScope.UnresolvedList.Clear;
end;

function TDeclarationScope.IsArrowScope: Boolean;
begin
  Result := IsFunctionScope and IsArrowFunction(FFunctionKind);
end;

{ may it wait until it is called? }
function TDeclarationScope.AllowsLazyCompilation: Boolean;
begin
  { these are found through their class, and cannot be parsed alone }
  Result := not FForceEagerCompilation and not IsClassInitializerFunction(FFunctionKind);
end;

{ there is no reason to wait }
function TDeclarationScope.ShouldEagerCompile: Boolean;
begin
  Result := FForceEagerCompilation or FShouldEagerCompile;
end;

procedure TDeclarationScope.SetShouldEagerCompile;
begin
  FShouldEagerCompile := True;
end;

{ also all around it, as they have to be compiled for that }
procedure TDeclarationScope.ForceEagerCompilation;
var
  Scope: TDeclarationScope;
begin
  Scope := Self;
  while not Scope.IsScriptScope do
  begin
    Scope.FForceEagerCompilation := True;
    Scope := Scope.FOuterScope.GetClosureScope;
  end;
  Scope.FForceEagerCompilation := True;
end;

{ in old code arguments[0] and the first parameter are the same variable }
function TDeclarationScope.GetArgumentsType: TCreateArgumentsType;
begin
  if (FLanguageMode = TLanguageMode.kSloppy) and FHasSimpleParameters then
    Result := TCreateArgumentsType.kMappedArguments
  else
    Result := TCreateArgumentsType.kUnmappedArguments;
end;

{ it is always the last one }
function TDeclarationScope.RestParameter: TVariable;
begin
  if FHasRest then
    Result := Parameters.Last
  else
    Result := nil;
end;

{ an arrow function or eval uses the this of the function around it }
procedure TDeclarationScope.UsesThis;
begin
  FHasThisReference := True;
  GetReceiverScope.FReceiver.ForceContextAllocation;
end;

{ up to the first one that knows it already }
procedure TDeclarationScope.RecordNeedsPrivateNameContextChainRecalc;
var
  Scope: TDeclarationScope;
begin
  Scope := Self;
  while not Scope.FNeedsPrivateNameContextChainRecalc do
  begin
    Scope.FNeedsPrivateNameContextChainRecalc := True;
    if Scope.FOuterScope = nil then
      Exit;
    Scope := Scope.FOuterScope.GetClosureScope;
  end;
end;

{ asks if the class is passed over, for a scope that comes after one without context }
function RecalcPrivateNameContextChainOf(Scope: TScope): TScopeIteration;
var
  Outer: TScope;
begin
  Outer := Scope.FOuterScope;
  if Outer = nil then
    Exit(TScopeIteration.kDescend);
  { at run time that scope is not there, so what it knows has to be kept here }
  if not Outer.NeedsContext then
    Scope.FPrivateNameLookupSkipsOuterClass := Outer.FPrivateNameLookupSkipsOuterClass;
  { a function that is compiled later is asked then }
  if not Scope.IsFunctionScope or Scope.AsDeclarationScope.ShouldEagerCompile then
    Result := TScopeIteration.kDescend
  else
    Result := TScopeIteration.kContinue;
end;

procedure TDeclarationScope.RecalcPrivateNameContextChain;
begin
  ForEach(@RecalcPrivateNameContextChainOf);
end;

{ await at the top makes it a module that others have to wait for }
procedure TDeclarationScope.SetModuleHasToplevelAwait;
begin
  FFunctionKind := TFunctionKind.kModuleWithTopLevelAwait;
end;

{ names become variables, and variables get their places }
function TDeclarationScope.Analyze(Errors: TPendingCompilationErrorHandler): Boolean;
var
  Classes: TPrivateNameScopeIterator;
begin
  if IsEvalScope and (FLanguageMode = TLanguageMode.kSloppy) then
  begin
    { for all others the parser has done it }
    HoistSloppyBlockFunctions;
    { these were there only to find the same name twice }
    Variables.RemoveDynamic;
  end;
  SetShouldEagerCompile;
  if IsModuleScope then
    AsModuleScope.AllocateModuleVariables;
  Classes.Start(Self);
  { names with # first, as only for them something can be missing }
  if not Classes.Done and not Classes.Scope.ResolvePrivateNames(Errors) then
    Exit(False);
  { all are found before one gets a place, as a use in a function decides where it goes }
  ResolveVariablesRecursively;
  AllocateVariablesRecursively;
  RewriteReplGlobalVariables;
  Result := True;
end;

{ what the function is called with }
procedure TDeclarationScope.AllocateParameterLocals;
var
  HasMappedArguments: Boolean;
  I: LongInt;
begin
  HasMappedArguments := False;
  if FArguments <> nil then
  begin
    MarkMaybeAssignedIfEval(FArguments);
    { a parameter called arguments hides the object }
    if MustAllocate(FArguments) and not FHasArgumentsParameter then
      HasMappedArguments := GetArgumentsType = TCreateArgumentsType.kMappedArguments
    else
      FArguments := nil;
  end;
  { From the last to the first, so that the last of several with the same name has the place. }
  for I := FParameterCount - 1 downto 0 do
  begin
    if FArguments <> nil then
    { the object needs the values of all parameters }
    begin
      Parameters[I].SetIsUsed;
      { a change of arguments[0] has to be seen here, and the other way round }
      if HasMappedArguments then
      begin
        Parameters[I].SetMaybeAssigned;
        Parameters[I].ForceContextAllocation;
      end;
    end;
    AllocateParameter(Parameters[I], I);
  end;
end;

{ a place in the context, or none, as the caller has put it on the stack }
procedure TDeclarationScope.AllocateParameter(Variable: TVariable; Index: LongInt);
begin
  MarkMaybeAssignedIfEval(Variable);
  if not Variable.IsUnallocated then
    Exit;
  if FHasForcedContextAllocationForParameters or MustAllocateInContext(Variable) then
    AllocateHeapSlot(Variable)
  else
    Variable.AllocateTo(TVariableLocation.PARAMETER, Index);
end;

{ this is the parameter before the first one }
procedure TDeclarationScope.AllocateReceiver;
begin
  if FHasThisDeclaration then
    AllocateParameter(FReceiver, -1);
end;

{ those that nobody uses are left out }
procedure TDeclarationScope.AllocateLocals;
begin
  if FFunctionVariable <> nil then
  begin
    MarkMaybeAssignedIfEval(FFunctionVariable);
    if MustAllocate(FFunctionVariable) then
      AllocateNonParameterLocal(FFunctionVariable)
    else
      FFunctionVariable := nil;
  end;
  if FNewTarget <> nil then
  begin
    MarkMaybeAssignedIfEval(FNewTarget);
    if not MustAllocate(FNewTarget) then
      FNewTarget := nil;
  end;
  if FThisFunction <> nil then
  begin
    MarkMaybeAssignedIfEval(FThisFunction);
    if not MustAllocate(FThisFunction) then
      FThisFunction := nil;
  end;
end;

{ --- TModuleScope --- }

{ a module is always strict, and its this is undefined }
constructor TModuleScope.Create(ScriptScope: TDeclarationScope; Factory: TAstValueFactory);
begin
  inherited Create(ScriptScope, TScopeType.MODULE_SCOPE, TFunctionKind.kModule);
  FModule := TSourceTextModuleDescriptor.Create;
  FLanguageMode := TLanguageMode.kStrict;
  DeclareThis(Factory);
end;

constructor TModuleScope.CreateFrom(Info: TScopeInfo);
begin
  inherited CreateFrom(Info, TScopeType.MODULE_SCOPE);
  FLanguageMode := TLanguageMode.kStrict;
end;

{ it can be used by others from now on }
function TModuleScope.UseVariable(Name: TAstRawString): Boolean;
var
  Variable: TVariable;
begin
  Variable := LookupLocal(Name);
  Result := Variable <> nil;
  if Result then
    Variable.SetIsUsed;
end;

{ what goes in and out is kept in the module, not in the context }
procedure TModuleScope.AllocateModuleVariables;
var
  I: LongInt;
begin
  for I := 0 to FModule.RegularImports.Count - 1 do
    LookupLocal(FModule.RegularImports[I].LocalName).AllocateTo(TVariableLocation.MODULE,
      FModule.RegularImports[I].CellIndex);
  for I := 0 to FModule.RegularExports.Count - 1 do
    LookupLocal(FModule.RegularExports[I].LocalName).AllocateTo(TVariableLocation.MODULE,
      FModule.RegularExports[I].CellIndex);
end;

{ --- TClassScope --- }

{ all in a class is strict }
constructor TClassScope.Create(AOuterScope: TScope; IsAnonymous: Boolean);
begin
  inherited Create(AOuterScope, TScopeType.CLASS_SCOPE);
  FLanguageMode := TLanguageMode.kStrict;
  FIsAnonymousClass := IsAnonymous;
end;

constructor TClassScope.CreateFrom(Info: TScopeInfo; Factory: TAstValueFactory);
begin
  inherited CreateFrom(Info, TScopeType.CLASS_SCOPE);
  FLanguageMode := TLanguageMode.kStrict;
  { methods with # need it, so it is looked up at once }
  if Info.ClassScopeHasPrivateBrand then
    FBrand := LookupInScopeInfo(Factory[TAstString.kDotBrandString], Self);
  if Info.SavedClassVariable <> nil then
    DeclareClassVariable(Factory, Info.SavedClassVariable, Info.EndPosition).AllocateTo(TVariableLocation.CONTEXT,
      Info.SavedClassVariableIndex);
end;

{ a member whose name begins with # }
function TClassScope.DeclarePrivateName(Name: TAstRawString; Mode: TVariableMode; IsStatic: Boolean;
  out WasAdded: Boolean): TVariable;
begin
  Result := PrivateNames.Declare(Self, Name, Mode, TVariableKind.NORMAL_VARIABLE,
    TInitializationFlag.kNeedsInitialization, TMaybeAssignedFlag.kNotAssigned, IsStatic, WasAdded);
  if WasAdded then
  begin
    Locals.Add(Result);
    if Result.FIsStatic and IsPrivateMethodOrAccessorVariableMode(Result.FMode) then
      FHasStaticPrivateMethods := True;
  end
  { a getter and a setter with the same name are one variable }
  else if ((Result.FMode = TVariableMode.kPrivateGetterOnly) and (Mode = TVariableMode.kPrivateSetterOnly) or
    (Result.FMode = TVariableMode.kPrivateSetterOnly) and (Mode = TVariableMode.kPrivateGetterOnly)) and
    (Result.FIsStatic = IsStatic) then
  begin
    WasAdded := True;
    Result.FMode := TVariableMode.kPrivateGetterAndSetter;
  end;
  { the methods that use it are other functions }
  Result.ForceContextAllocation;
end;

{ of a class that was compiled before }
function TClassScope.LookupPrivateNameInScopeInfo(Name: TAstRawString): TVariable;
var
  Index: LongInt;
  Found: TVariableLookupResult;
  WasAdded: Boolean;
begin
  Index := FScopeInfo.ContextSlotIndex(Name, Found);
  if Index < 0 then
    Exit(nil);
  Result := DeclarePrivateName(Name, Found.Mode, Found.IsStatic, WasAdded);
  Result.AllocateTo(TVariableLocation.CONTEXT, Index);
end;

{ in this class, or in one around it }
function TClassScope.LookupPrivateName(Proxy: TVariableProxy): TVariable;
var
  Classes: TPrivateNameScopeIterator;
begin
  Classes.Start(Self);
  while not Classes.Done do
  begin
    Result := Classes.Scope.PrivateNames.Lookup(Proxy.FName);
    if (Result = nil) and (Classes.Scope.FScopeInfo <> nil) then
      Result := Classes.Scope.LookupPrivateNameInScopeInfo(Proxy.FName);
    if Result <> nil then
      Exit;
    Classes.Next;
  end;
  Result := nil;
end;

{ when no class can come any more }
function TClassScope.ResolvePrivateNames(Errors: TPendingCompilationErrorHandler): Boolean;
var
  I: LongInt;
  Proxy: TVariableProxy;
  Variable: TVariable;
begin
  for I := 0 to UnresolvedPrivateNames.Count - 1 do
  begin
    Proxy := UnresolvedPrivateNames[I];
    Variable := LookupPrivateName(Proxy);
    if Variable = nil then
    begin
      Errors.ReportMessageAt(Proxy.Location.Start, Proxy.Location.Stop,
        TMessageTemplate.kInvalidPrivateFieldResolution, Proxy.FName.Text);
      Exit(False);
    end;
    Proxy.BindTo(Variable);
  end;
  UnresolvedPrivateNames.Clear;
  Result := True;
end;

{ the names that this class has. Others may belong to a class around it }
function TClassScope.ResolvePrivateNamesPartially: TVariableProxy;
var
  Outer: TPrivateNameScopeIterator;
  I: LongInt;
  Variable: TVariable;
begin
  { the class after this one }
  Outer.Start(Self);
  Outer.Next;
  for I := 0 to UnresolvedPrivateNames.Count - 1 do
  begin
    Result := UnresolvedPrivateNames[I];
    Variable := PrivateNames.Lookup(Result.FName);
    { it is one of this class }
    if Variable <> nil then
    begin
      Variable.SetIsUsed;
      Result.BindTo(Variable);
      { for these the class itself is compared, so it has to be kept }
      if Variable.FIsStatic and IsPrivateMethodOrAccessorVariableMode(Variable.FMode) then
        FHasExplicitStaticPrivateMethodsAccess := True;
    end
    else if Outer.Done then
      { nobody else can have it }
      Exit
    else
      Outer.AddUnresolvedPrivateName(Result);
  end;
  UnresolvedPrivateNames.Clear;
  Result := nil;
end;

{ by it an object proves that the constructor of this class has made it }
function TClassScope.DeclareBrandVariable(Factory: TAstValueFactory; IsStatic: Boolean; Position: LongInt): TVariable;
var
  WasAdded: Boolean;
begin
  Result := Declare(Factory[TAstString.kDotBrandString], TVariableMode.kConst, TVariableKind.NORMAL_VARIABLE,
    TInitializationFlag.kNeedsInitialization, TMaybeAssignedFlag.kNotAssigned, WasAdded);
  Result.FIsStatic := IsStatic;
  Result.ForceContextAllocation;
  Result.SetIsUsed;
  Result.FInitializerPosition := Position;
  FBrand := Result;
end;

{ the class by its name, for use within it }
function TClassScope.DeclareClassVariable(Factory: TAstValueFactory; Name: TAstRawString;
  Position: LongInt): TVariable;
var
  WasAdded: Boolean;
begin
  { a class without a name needs one here that no script can write }
  if Name.IsEmpty then
    Name := Factory.OneCharacterString(Ord('.'));
  Result := Declare(Name, TVariableMode.kConst, TVariableKind.NORMAL_VARIABLE,
    TInitializationFlag.kNeedsInitialization, TMaybeAssignedFlag.kNotAssigned, WasAdded);
  Result.FInitializerPosition := Position;
  FClassVariable := Result;
end;

{ an eval may use such a method, but nobody can see that yet }
function TClassScope.ShouldSaveClassVariable: Boolean;
begin
  Result := FHasExplicitStaticPrivateMethodsAccess or FHasStaticPrivateMethods and FInnerScopeCallsEval;
end;

{ --- TPrivateNameScopeIterator --- }

{ begins with the class of this scope, if it can use its names }
procedure TPrivateNameScopeIterator.Start(Scope: TScope);
begin
  FStart := Scope;
  FCurrent := Scope;
  FSkippedAnyScopes := False;
  if not Scope.IsClassScope or Scope.AsClassScope.FIsParsingHeritage then
    Next;
end;

{ to the next one further out }
procedure TPrivateNameScopeIterator.Next;
var
  Inner: TScope;
begin
  Inner := FCurrent;
  FCurrent := Inner.FOuterScope;
  while FCurrent <> nil do
  begin
    if FCurrent.IsClassScope then
    begin
      { behind extends of this class its names are not known yet }
      if not Inner.FPrivateNameLookupSkipsOuterClass then
        Exit;
      { the scopes at run time have to know this, too }
      FSkippedAnyScopes := True;
    end;
    Inner := FCurrent;
    FCurrent := Inner.FOuterScope;
  end;
end;

function TPrivateNameScopeIterator.Done: Boolean;
begin
  Result := FCurrent = nil;
end;

function TPrivateNameScopeIterator.Scope: TClassScope;
begin
  Result := TClassScope(FCurrent);
end;

{ left for the class around, which knows more at its end }
procedure TPrivateNameScopeIterator.AddUnresolvedPrivateName(Proxy: TVariableProxy);
begin
  if Done then
  begin
    { it can be found only by the debugger }
    FStart.ForceDynamicLookup(Proxy);
    Exit;
  end;
  Scope.UnresolvedPrivateNames.Add(Proxy);
  { Between a class and what is behind extends there may be scopes that will have no context. }
  if FSkippedAnyScopes then
    FStart.GetClosureScope.RecordNeedsPrivateNameContextChainRecalc;
end;

{ --- TScopeSnapshot --- }

{ remembers the ends of the lists. What is behind them later has come since then }
procedure TScopeSnapshot.Start(Scope: TScope);
begin
  FOuterScope := Scope;
  FDeclarationScope := Scope.GetDeclarationScope;
  FTopInnerScope := Scope.FInnerScope;
  FTopUnresolved := Scope.UnresolvedList.Count;
  FTopLocal := Scope.GetClosureScope.Locals.Count;
  FCallsEval := Scope.FCallsEval;
  FSloppyEvalCanExtendVars := FDeclarationScope.FSloppyEvalCanExtendVars;
  { from here on both only say what was found since Start }
  Scope.FCallsEval := False;
  FDeclarationScope.FSloppyEvalCanExtendVars := False;
end;

{ moves all of that into the new scope }
procedure TScopeSnapshot.Reparent(NewParent: TDeclarationScope);
var
  Inner, Last: TScope;
  I: LongInt;
  Closure: TDeclarationScope;
begin
  { NewParent was added last, so that what was added since Start is behind it. }
  Inner := NewParent.FSibling;
  { there are functions among the parameters }
  if Inner <> FTopInnerScope then
  begin
    NewParent.FInnerScope := Inner;
    Last := nil;
    while Inner <> FTopInnerScope do
    begin
      Inner.FOuterScope := NewParent;
      if Inner.FInnerScopeCallsEval then
        NewParent.FInnerScopeCallsEval := True;
      Last := Inner;
      Inner := Inner.FSibling;
    end;
    { the lists of the two scopes are separated here }
    Last.FSibling := nil;
    NewParent.FSibling := FTopInnerScope;
  end;
  for I := FTopUnresolved to FOuterScope.UnresolvedList.Count - 1 do
    NewParent.UnresolvedList.Add(FOuterScope.UnresolvedList[I]);
  if FTopUnresolved < FOuterScope.UnresolvedList.Count then
    { they belong to the new one now }
    FOuterScope.UnresolvedList.Rewind(FTopUnresolved);
  { temporary variables }
  Closure := FOuterScope.GetClosureScope;
  for I := FTopLocal to Closure.Locals.Count - 1 do
  begin
    Closure.Locals[I].FScope := NewParent;
    NewParent.Locals.Add(Closure.Locals[I]);
  end;
  if FTopLocal < Closure.Locals.Count then
    Closure.Locals.Rewind(FTopLocal);
  { an eval in a parameter }
  if FOuterScope.FCallsEval then
  begin
    NewParent.RecordEvalCall;
    FOuterScope.FCallsEval := False;
    FDeclarationScope.FSloppyEvalCanExtendVars := False;
    FDeclarationScope.FIsDynamicScope := False;
  end;
end;

{ the names in a try that is just being parsed }
procedure TScopeSnapshot.MarkUnresolvedVariablesAsInsideTryCatch;
var
  I: LongInt;
  Inner: TScope;
begin
  for I := FTopUnresolved to FOuterScope.UnresolvedList.Count - 1 do
    FOuterScope.UnresolvedList[I].FIsInsideTryCatch := True;
  Inner := FOuterScope.FInnerScope;
  while Inner <> FTopInnerScope do
  begin
    if not Inner.IsClosureScope then
      Inner.MarkUnresolvedVariablesAsInsideTryCatch;
    Inner := Inner.FSibling;
  end;
end;

{ what was so before is so again }
procedure TScopeSnapshot.Finish;
begin
  if FSloppyEvalCanExtendVars then
  begin
    FDeclarationScope.FIsDynamicScope := True;
    FDeclarationScope.FSloppyEvalCanExtendVars := True;
  end;
  if FCallsEval then
    FOuterScope.FCallsEval := True;
end;
