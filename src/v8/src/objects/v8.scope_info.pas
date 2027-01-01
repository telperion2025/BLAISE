{ v8.scope_info - what is kept of a scope once its code is made: which variables are where in its context. After
  Chromium 150's v8/src/objects/scope-info.*, and module-request parts of source-text-module.*. Copyright 2015 the V8
  project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.scope_info;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.ast, v8.ast_value_factory, v8.globals, v8.zone, v8.token;

const
  { bits of its flags }
  kScopeIsDeclaration = 1;
  kScopeHasContext = 2;
  kScopeIsStrict = 4;
  kScopeEvalCanExtendVars = 8;
  kScopeHasPrivateBrand = 16;
  kScopeSkipsOuterClass = 32;
  kScopeHasHomeObject = 64;
  kScopeIsHoisted = 128;
  kScopeHasExtensionSlot = 256;
  kScopeHasSimpleParameters = 512;
  kScopeHasThis = 1024;
  kScopeAllocatesArguments = 2048;

  { places in what a module has }
  kModuleRequests = 0;
  kModuleSpecialExports = 1;
  kModuleRegularExports = 2;
  kModuleNamespaceImports = 3;
  kModuleRegularImports = 4;
  { and in an entry of it }
  kEntryExportName = 0;
  kEntryLocalName = 1;
  kEntryImportName = 2;
  kEntryModuleRequest = 3;
  kEntryCellIndex = 4;
  kEntryStart = 5;
  kEntryStop = 6;

type
  { values that the compiler has in objects of Pascal, where the garbage collector would not find them }
  THandles = record
    { from here on what is added belongs to a new group }
    class procedure Enter; static;
    { all of the innermost go }
    class procedure Leave; static;
    class function Add(V: TTagged): TTagged; static;
  end;

  { the same as an object for the parser }
  TTaggedScopeInfo = class(TScopeInfo)
  private
    FInfo: TTagged;
    FFactory: TAstValueFactory;
    procedure Fill(Bits: LongInt; out Found: TVariableLookupResult);
  public
    constructor Create(AInfo: TTagged; AFactory: TAstValueFactory);
    function ContextSlotIndex(Name: TAstRawString; out Found: TVariableLookupResult): LongInt; override;
    function ModuleIndex(Name: TAstRawString; out Found: TVariableLookupResult): LongInt; override;
    function FunctionContextSlotIndex(Name: TAstRawString): LongInt; override;
    property Info: TTagged read FInfo;
  end;

{ the string on the heap for one of the parser. It is made only once }
function StringOf(S: TAstRawString): TTagged; overload;
function StringOf(S: TAstConsString): TTagged; overload;
{ the other direction: the string of the parser for one on the heap }
function RawStringOf(Factory: TAstValueFactory; V: TTagged): TAstRawString;

{ Outer is SCOPE_INFO, or 0 }
function CreateScopeInfo(Scope: TScope; Outer: TTagged): TTagged;
{ a scope with nothing in it }
function EmptyScopeInfo(ScopeType: TScopeType): TTagged;
function ScopeInfoOf(V: TTagged): PScopeInfo; inline;
{ the slot of a variable in its context, or -1. Name is internalized }
function FindContextSlot(Info: PScopeInfo; Name: TTagged; out Mode: TVariableMode; out NeedsHoleCheck: Boolean):
  LongInt;
{ of the variable with this number in the lists }
function LocalMode(Info: PScopeInfo; Index: LongInt): TVariableMode; inline;
{ of a module: above 0 for an export, below for an import, or 0 }
function FindModuleVariable(Info: PScopeInfo; Name: TTagged; out Mode: TVariableMode): LongInt;
{ the parameter that it is, or -1 }
function ContextLocalParameter(Info: PScopeInfo; Index: LongInt): LongInt;
{ how many slots at the start of its context are not for variables }
function ContextHeaderLength(Info: PScopeInfo): LongInt; inline;

implementation

uses
  v8.roots, v8.heap, v8.string_, v8.modules, v8.char_predicates;

const
  { the mode is in the lowest four bits }
  kModeBits = 4;
  { it has to be initialized before it can be read, like let and const }
  kInitBit = 16;
  { something may be assigned to it later }
  kAssignedBit = 32;
  { it is a parameter. Then its number is above, and not a position }
  kParameterBit = 64;
  kStaticBit = 128;
  { where its initializer is, counted from the start of the scope }
  kPositionShift = 8;
  { this one stands for: not known, or too far away }
  kMaximumPosition = 65535;

var
  HandleList: TTagged;
  HandleCount: LongInt;
  { how many there were before each of those that are in progress }
  Marks: array of LongInt;
  IsRegistered: Boolean;

class procedure THandles.Enter;
begin
  if not IsRegistered then
  begin
    IsRegistered := True;
    RegisterRoots(@HandleList, 1);
  end;
  SetLength(Marks, Length(Marks) + 1);
  Marks[High(Marks)] := HandleCount;
{ remember where this group begins }
end;

class procedure THandles.Leave;
begin
  HandleCount := Marks[High(Marks)];
  SetLength(Marks, High(Marks));
  { nothing is left, so the list can go too }
  if HandleCount = 0 then
    HandleList := 0
  else
    { the rest must not keep anything alive }
    FillDWord(FixedArray(HandleList).Items[HandleCount], FixedArray(HandleList).Length - HandleCount, 0);
end;

class function THandles.Add(V: TTagged): TTagged;
begin
  Result := V;
  if HandleList = 0 then
    HandleList := NewFixedArrayOf(256, 0)
  { double the size when it is full }
  else if HandleCount = FixedArray(HandleList).Length then
    HandleList := CopyFixedArray(HandleList, HandleCount, HandleCount * 2);
  FixedArray(HandleList).Items[HandleCount] := V;
  Inc(HandleCount);
end;

function StringOf(S: TAstRawString): TTagged;
begin
  if S.Value = 0 then
    S.Value := THandles.Add(InternalizeTwoByte(S.Chars, S.Length));
  Result := TTagged(S.Value);
end;

function StringOf(S: TAstConsString): TTagged;
var
  I: LongInt;
begin
  { the parts are joined when somebody asks for the first time }
  if S.Value = 0 then
  begin
    Result := EmptyString;
    for I := 0 to S.Parts.Count - 1 do
      Result := Concat(Result, StringOf(S.Parts[I]));
    S.Value := THandles.Add(Internalize(Result));
  end;
  Result := TTagged(S.Value);
end;

function RawStringOf(Factory: TAstValueFactory; V: TTagged): TAstRawString;
var
  C: TChars;
  Small: array[0..63] of WideChar;
  Large: PWideChar;
  I: LongInt;
begin
  C := Chars(V);
  { it has two bytes for each character already, as the parser wants it }
  if not C.IsOneByte then
    Exit(Factory.GetString(C.Two, C.Length));
  if C.Length <= 64 then
    Large := @Small[0]
  else
    Large := GetMem(C.Length * 2);
  for I := 0 to C.Length - 1 do
    Large[I] := WideChar(C.One[I]);
  Result := Factory.GetString(Large, C.Length);
  if C.Length > 64 then
    FreeMem(Large);
end;

function ScopeInfoOf(V: TTagged): PScopeInfo;
begin
  Result := At(V);
end;

{ --- making one --- }

function VariableBits(Variable: TVariable; Scope: TScope): LongInt;
var
  Position: LongInt;
begin
  { mode, flags and position in one small number }
  Result := Ord(Variable.Mode);
  if Variable.InitializationFlag = TInitializationFlag.kNeedsInitialization then
    Result := Result or kInitBit;
  if Variable.MaybeAssigned = TMaybeAssignedFlag.kMaybeAssigned then
    Result := Result or kAssignedBit;
  if Variable.IsStatic then
    Result := Result or kStaticBit;
  Position := kMaximumPosition;
  if Variable.InitializerPosition <> kNoSourcePosition then
  begin
    { relative to the scope, so that the numbers are small }
    Position := Variable.InitializerPosition - Scope.StartPosition;
    if Position < 0 then
      Position := 0;
    if Position > kMaximumPosition then
      Position := kMaximumPosition;
  end;
  Result := Result or Position shl kPositionShift;
end;

function NameOrUndefined(S: TAstRawString): TTagged; inline;
begin
  if S = nil then
    Result := UndefinedValue
  else
    Result := StringOf(S);
end;

function CreateModuleInfo(Module: TSourceTextModuleDescriptor): TTagged;

  { the seven values of one import or export }
  function Entry(E: TModuleEntry): TTagged;
  begin
    Result := NewArrayOf([NameOrUndefined(E.ExportName), NameOrUndefined(E.LocalName), NameOrUndefined(E.ImportName),
      Smi(E.ModuleRequest), Smi(E.CellIndex), Smi(E.Location.Start), Smi(E.Location.Stop)]);
  end;

  function Entries(const List: TZoneList<TModuleEntry>): TTagged;
  var
    I: LongInt;
  begin
    Result := NewFixedArray(List.Count);
    for I := 0 to List.Count - 1 do
      FixedArray(Result).Items[I] := Entry(List[I]);
  end;

  { the modules that it asks for, with their attributes }
  function Requests: TTagged;
  var
    I, J: LongInt;
    R: TAstModuleRequest;
    Attributes: TTagged;
  begin
    Result := NewFixedArray(Module.ModuleRequests.Count);
    for I := 0 to Module.ModuleRequests.Count - 1 do
    begin
      R := Module.ModuleRequests[I];
      Attributes := EmptyFixedArray;
      if R.Attributes <> nil then
      begin
        { keys and values in turn }
        Attributes := NewFixedArray(R.Attributes.Items.Count * 2);
        for J := 0 to R.Attributes.Items.Count - 1 do
        begin
          FixedArray(Attributes).Items[J * 2] := StringOf(R.Attributes.Items[J].Key);
          FixedArray(Attributes).Items[J * 2 + 1] := StringOf(R.Attributes.Items[J].Value);
        end;
      end;
      { the index decides the place, as the list may be in another order }
      FixedArray(Result).Items[R.Index] := NewArrayOf([StringOf(R.Specifier), Smi(Ord(R.Phase)), Attributes,
        Smi(R.Position)]);
    end;
  end;

begin
  Result := NewArrayOf([Requests, Entries(Module.SpecialExports), Entries(Module.RegularExports),
    Entries(Module.NamespaceImports), Entries(Module.RegularImports)]);
end;

function CreateScopeInfo(Scope: TScope; Outer: TTagged): TTagged;
var
  P: PScopeInfo;
  I, Count, Slot, Header, Flags, ModuleCount: LongInt;
  Variable: TVariable;
  D: TDeclarationScope;
begin
  { nothing may collect it while it is filled }
  Result := THandles.Add(NewStruct(TInstanceType.SCOPE_INFO));
  P := At(Result);
  P.Outer := Outer;
  P.ScopeType := Ord(Scope.ScopeType);
  P.FunctionKind := Ord(Scope.ClosureFunctionKind);
  P.StartPosition := Scope.StartPosition;
  P.EndPosition := Scope.EndPosition;
  { -1 stands for: there is none }
  P.ReceiverContextSlot := -1;
  P.FunctionContextSlot := -1;
  P.SavedClassVariableIndex := -1;
  P.EvalPosition := kNoSourcePosition;
  { how many slots the context needs }
  P.ContextLength := Scope.HeapSlotCount;
  P.FunctionName := UndefinedValue;
  P.InferredName := UndefinedValue;
  { each property of the scope that is needed later becomes one bit }
  Flags := 0;
  if Scope.IsDeclarationScope then
    Flags := Flags or kScopeIsDeclaration;
  if Scope.NeedsContext then
    Flags := Flags or kScopeHasContext;
  if Scope.LanguageMode = TLanguageMode.kStrict then
    Flags := Flags or kScopeIsStrict;
  if Scope.PrivateNameLookupSkipsOuterClass then
    Flags := Flags or kScopeSkipsOuterClass;
  if Scope.IsHoistedInContext then
    Flags := Flags or kScopeIsHoisted;
  if Scope.HasContextExtensionSlot then
    Flags := Flags or kScopeHasExtensionSlot;
  if Scope.IsBlockScope and Scope.IsBlockScopeForObjectLiteral then
    Flags := Flags or kScopeHasHomeObject;
  if Scope.IsClassScope then
  begin
    if Scope.AsClassScope.Brand <> nil then
      Flags := Flags or kScopeHasPrivateBrand;
    if Scope.AsClassScope.ShouldSaveClassVariable then
    begin
      P.SavedClassVariable := StringOf(Scope.AsClassScope.ClassVariable.Name);
      P.SavedClassVariableIndex := Scope.AsClassScope.ClassVariable.Index;
    end;
  end;
  { only functions, scripts, modules and evals have what follows }
  D := nil;
  if Scope.IsDeclarationScope then
  begin
    D := Scope.AsDeclarationScope;
    P.ParameterCount := D.ParameterCount;
    if D.SloppyEvalCanExtendVars then
      Flags := Flags or kScopeEvalCanExtendVars;
    if Scope.IsConstructorScope and D.ClassScopeHasPrivateBrand then
      Flags := Flags or kScopeHasPrivateBrand;
    if Scope.IsFunctionScope and D.HasSimpleParameterList then
      Flags := Flags or kScopeHasSimpleParameters;
    if Scope.IsFunctionScope and (D.Arguments <> nil) then
      Flags := Flags or kScopeAllocatesArguments;
    if Scope.IsEvalScope then
      P.EvalPosition := D.EvalPosition;
    if D.HasThisDeclaration then
    begin
      Flags := Flags or kScopeHasThis;
      { this may be used by an inner function, and is in the context then }
      if D.Receiver.IsUsed and D.Receiver.IsContextSlot then
        P.ReceiverContextSlot := D.Receiver.Index;
    end;
    { a function expression can see its own name inside }
    if Scope.IsFunctionScope and (D.FunctionVariable <> nil) then
    begin
      P.FunctionName := StringOf(D.FunctionVariable.Name);
      if D.FunctionVariable.IsUsed and D.FunctionVariable.IsContextSlot then
        P.FunctionContextSlot := D.FunctionVariable.Index;
    end;
  end;
  P.Flags := Flags;
  Count := Scope.ContextLocalCount;
  P.LocalNames := EmptyFixedArray;
  P.LocalInfos := EmptyFixedArray;
  if Count > 0 then
  begin
    P.LocalNames := NewFixedArrayOf(Count, 0);
    P.LocalInfos := NewFixedArrayOf(Count, 0);
  end;
  Header := Scope.ContextHeaderLength;
  ModuleCount := 0;
  { only variables that inner functions can see are kept }
  for I := 0 to Scope.Locals.Count - 1 do
  begin
    Variable := Scope.Locals[I];
    if Variable.Location in [TVariableLocation.CONTEXT, TVariableLocation.REPL_GLOBAL] then
    begin
      { the slot tells the place in the two lists }
      Slot := Variable.Index - Header;
      if (Slot < 0) or (Slot >= Count) then
        Continue;
      FixedArray(P.LocalNames).Items[Slot] := StringOf(Variable.Name);
      FixedArray(P.LocalInfos).Items[Slot] := Smi(VariableBits(Variable, Scope));
    end
    else if Variable.Location = TVariableLocation.MODULE then
      { variables of a module are kept in cells, and are counted first }
      Inc(ModuleCount);
  end;
  if D <> nil then
    { with the same name twice the last one counts }
    for I := 0 to D.ParameterCount - 1 do
      if D.Parameters[I].IsContextSlot then
      begin
        Slot := D.Parameters[I].Index - Header;
        { the number of the parameter takes the place of the position }
        FixedArray(P.LocalInfos).Items[Slot] := Smi(SmiValue(FixedArray(P.LocalInfos).Items[Slot]) and
          (kParameterBit - 1) or kParameterBit or I shl kPositionShift);
      end;
  if Scope.IsModuleScope then
  begin
    P.ModuleInfo := CreateModuleInfo(Scope.AsModuleScope.Module);
    { three values for each: name, index of the cell, and its bits }
    P.ModuleVariables := NewFixedArray(ModuleCount * 3);
    ModuleCount := 0;
    for I := 0 to Scope.Locals.Count - 1 do
    begin
      Variable := Scope.Locals[I];
      if Variable.Location <> TVariableLocation.MODULE then
        Continue;
      FixedArray(P.ModuleVariables).Items[ModuleCount] := StringOf(Variable.Name);
      FixedArray(P.ModuleVariables).Items[ModuleCount + 1] := Smi(Variable.Index);
      FixedArray(P.ModuleVariables).Items[ModuleCount + 2] := Smi(VariableBits(Variable, Scope));
      Inc(ModuleCount, 3);
    end;
  end;
end;

function EmptyScopeInfo(ScopeType: TScopeType): TTagged;
var
  P: PScopeInfo;
begin
  Result := NewStruct(TInstanceType.SCOPE_INFO);
  P := At(Result);
  P.ScopeType := Ord(ScopeType);
  P.ReceiverContextSlot := -1;
  P.FunctionContextSlot := -1;
  P.SavedClassVariableIndex := -1;
  P.StartPosition := kNoSourcePosition;
  P.EndPosition := kNoSourcePosition;
  P.EvalPosition := kNoSourcePosition;
  P.FunctionName := UndefinedValue;
  P.InferredName := UndefinedValue;
  P.LocalNames := EmptyFixedArray;
  P.LocalInfos := EmptyFixedArray;
  { only the two slots that every context has }
  P.ContextLength := 2;
  P.Flags := kScopeHasContext or kScopeIsDeclaration;
end;

{ --- asking --- }

function ContextHeaderLength(Info: PScopeInfo): LongInt;
begin
  { the extension slot is only there if it is needed }
  Result := 2 + Ord(Info.Flags and kScopeHasExtensionSlot <> 0);
end;

function FindLocal(Info: PScopeInfo; Name: TTagged): LongInt;
var
  Names: PFixedArray;
begin
  Names := FixedArray(Info.LocalNames);
  { names are internalized, so the address is enough }
  Result := IndexDWord(Names.Items[0], Names.Length, Name);
end;

function FindContextSlot(Info: PScopeInfo; Name: TTagged; out Mode: TVariableMode;
  out NeedsHoleCheck: Boolean): LongInt;
var
  Bits: LongInt;
begin
  Result := FindLocal(Info, Name);
  if Result < 0 then
    Exit;
  Bits := SmiValue(FixedArray(Info.LocalInfos).Items[Result]);
  Mode := TVariableMode(Bits and 15);
  NeedsHoleCheck := Bits and kInitBit <> 0;
  { the place in the list becomes the slot in the context }
  Inc(Result, ContextHeaderLength(Info));
end;

function LocalMode(Info: PScopeInfo; Index: LongInt): TVariableMode;
begin
  Result := TVariableMode(SmiValue(FixedArray(Info.LocalInfos).Items[Index]) and 15);
end;

function FindModuleVariable(Info: PScopeInfo; Name: TTagged; out Mode: TVariableMode): LongInt;
var
  List: PFixedArray;
  I: LongInt;
begin
  Result := 0;
  if Info.ModuleVariables = 0 then
    Exit;
  List := FixedArray(Info.ModuleVariables);
  I := 0;
  while I < List.Length do
  { a list of three values each }
  begin
    if List.Items[I] = Name then
    begin
      Mode := TVariableMode(SmiValue(List.Items[I + 2]) and 15);
      Exit(SmiValue(List.Items[I + 1]));
    end;
    Inc(I, 3);
  end;
end;

function ContextLocalParameter(Info: PScopeInfo; Index: LongInt): LongInt;
var
  Bits: LongInt;
begin
  Bits := SmiValue(FixedArray(Info.LocalInfos).Items[Index]);
  { it is no parameter }
  if Bits and kParameterBit = 0 then
    Exit(-1);
  Result := Bits shr kPositionShift;
end;

{ --- TTaggedScopeInfo --- }

constructor TTaggedScopeInfo.Create(AInfo: TTagged; AFactory: TAstValueFactory);
var
  P: PScopeInfo;
begin
  { the collector has to keep it as long as the parser uses it }
  FInfo := THandles.Add(AInfo);
  FFactory := AFactory;
  P := At(AInfo);
  ScopeType := TScopeType(P.ScopeType);
  IsDeclarationScope := P.Flags and kScopeIsDeclaration <> 0;
  HasContext := P.Flags and kScopeHasContext <> 0;
  if P.Flags and kScopeIsStrict <> 0 then
    LanguageMode := TLanguageMode.kStrict
  else
    LanguageMode := TLanguageMode.kSloppy;
  FunctionKind := TFunctionKind(P.FunctionKind);
  StartPosition := P.StartPosition;
  EndPosition := P.EndPosition;
  SloppyEvalCanExtendVars := P.Flags and kScopeEvalCanExtendVars <> 0;
  ClassScopeHasPrivateBrand := P.Flags and kScopeHasPrivateBrand <> 0;
  PrivateNameLookupSkipsOuterClass := P.Flags and kScopeSkipsOuterClass <> 0;
  HasHomeObject := P.Flags and kScopeHasHomeObject <> 0;
  IsHoistedInContext := P.Flags and kScopeIsHoisted <> 0;
  EvalPosition := P.EvalPosition;
  ReceiverContextSlotIndex := P.ReceiverContextSlot;
  SavedClassVariableIndex := P.SavedClassVariableIndex;
  if P.SavedClassVariable <> 0 then
    SavedClassVariable := RawStringOf(AFactory, P.SavedClassVariable);
  { a catch block has one variable, and the parser asks for it often }
  if ScopeType = TScopeType.CATCH_SCOPE then
  begin
    CatchVariable := RawStringOf(AFactory, FixedArray(P.LocalNames).Items[0]);
    if SmiValue(FixedArray(P.LocalInfos).Items[0]) and kAssignedBit <> 0 then
      CatchVariableMaybeAssigned := TMaybeAssignedFlag.kMaybeAssigned
    else
      CatchVariableMaybeAssigned := TMaybeAssignedFlag.kNotAssigned;
  end;
  { the scopes around it, up to the outermost one }
  if P.Outer <> 0 then
    Outer := TTaggedScopeInfo.Create(P.Outer, AFactory);
end;

{ takes the bits of a variable apart again }
procedure TTaggedScopeInfo.Fill(Bits: LongInt; out Found: TVariableLookupResult);
var
  Position: LongInt;
begin
  Found.Mode := TVariableMode(Bits and 15);
  if Bits and kInitBit <> 0 then
    Found.InitializationFlag := TInitializationFlag.kNeedsInitialization
  else
    Found.InitializationFlag := TInitializationFlag.kCreatedInitialized;
  if Bits and kAssignedBit <> 0 then
    Found.MaybeAssigned := TMaybeAssignedFlag.kMaybeAssigned
  else
    Found.MaybeAssigned := TMaybeAssignedFlag.kNotAssigned;
  Found.IsStatic := Bits and kStaticBit <> 0;
  Position := Bits shr kPositionShift;
  { the place is not known }
  if (Bits and kParameterBit <> 0) or (Position = kMaximumPosition) then
    Found.InitializerPosition := kNoSourcePosition
  else
    Found.InitializerPosition := Position + StartPosition;
end;

function TTaggedScopeInfo.ContextSlotIndex(Name: TAstRawString; out Found: TVariableLookupResult): LongInt;
var
  P: PScopeInfo;
begin
  P := At(FInfo);
  Result := FindLocal(P, StringOf(Name));
  if Result < 0 then
    Exit;
  Fill(SmiValue(FixedArray(P.LocalInfos).Items[Result]), Found);
  Inc(Result, ContextHeaderLength(P));
end;

function TTaggedScopeInfo.ModuleIndex(Name: TAstRawString; out Found: TVariableLookupResult): LongInt;
var
  List: PFixedArray;
  I: LongInt;
begin
  Result := 0;
  if PScopeInfo(At(FInfo)).ModuleVariables = 0 then
    Exit;
  List := FixedArray(PScopeInfo(At(FInfo)).ModuleVariables);
  I := 0;
  while I < List.Length do
  begin
    if List.Items[I] = StringOf(Name) then
    begin
      Fill(SmiValue(List.Items[I + 2]), Found);
      Exit(SmiValue(List.Items[I + 1]));
    end;
    Inc(I, 3);
  end;
end;

function TTaggedScopeInfo.FunctionContextSlotIndex(Name: TAstRawString): LongInt;
var
  P: PScopeInfo;
begin
  P := At(FInfo);
  if (P.FunctionContextSlot >= 0) and (P.FunctionName = StringOf(Name)) then
    Result := P.FunctionContextSlot
  else
    Result := -1;
end;

end.
