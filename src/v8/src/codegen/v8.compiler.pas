{ v8.compiler - from the text of a script to functions that can run. After Chromium 150's v8/src/codegen/compiler.*, and
  parts of v8/src/objects/shared-function-info.*, v8/src/ast/ast.cc, v8/src/objects/literal-objects.* and
  v8/src/interpreter/interpreter.cc. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt. }
unit v8.compiler;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.globals, v8.token, v8.call_printer;

type
  { what an error message says of the place where it happened }
  TCallSite = record
    { of the call or value, or empty }
    Text: TTagged;
    Hint: TErrorHint;
    { where the error is instead, or -1 }
    ErrorPosition: LongInt;
    { it was a value that is taken apart, as in [a, b] = c with braces. PropertyName is what was looked for,
      or 0 }
    IsDestructuring: Boolean;
    PropertyName: TTagged;
    PropertyPosition, ValuePosition: LongInt;
  end;

  { for those that do not want the rest of v8.token }
  TLanguageMode = v8.token.TLanguageMode;

const
  { of Script.Flags }
  kScriptIsEval = 1;
  kScriptIsModule = 2;
  kScriptIsFunctionConstructor = 4;

  { an entry in a list of the members of a class: name, kind, and which argument has the function }
  kMemberSize = 3;
  kMemberIsGetter = 1;
  kMemberIsSetter = 2;
  { the name is a small number: which argument has it }
  kMemberIsComputed = 4;

  { an entry in a list of declarations: a name, or the number of an export; the function, or the hole; the place of its
    feedback }
  kDeclarationSize = 3;

function NewScript(Source, Name: TTagged; Flags: LongInt): TTagged;

var
  { for tests: scripts are strict even if they don't say so }
  AllIsStrict: Boolean;

{ These throw a SyntaxError if there is one. The result is SHARED_FUNCTION_INFO }
function CompileScript(Script: TTagged): TTagged;
{ ScopeInfo is that of the scope around it, or 0. Shared_ is of the function that called it, or 0 }
function CompileEval(Source, ScopeInfo, Shared_: TTagged; LanguageMode: TLanguageMode; Position,
  ParametersEndPosition: LongInt): TTagged;
procedure CompileShared(V: TTagged);
{ reads the function again to find what is at Position. False if that cannot be. It does not throw }
function FindCallSite(V: TTagged; Position: LongInt; IsAboutSpread: Boolean; out Site: TCallSite): Boolean;

procedure EnsureCompiled(Function_: TTagged);
{ of a function that is compiled }
function EnsureFeedback(Function_: TTagged): PFixedArray;

{ of the page that runs now }
function NewFunction(Shared_, Context, FeedbackCell: TTagged): TTagged;
function NewFunctionWithMap(Map, Shared_, Context, FeedbackCell: TTagged): TTagged;
function NewSharedFunctionInfo(Name, Data: TTagged; Kind: TFunctionKind): TTagged;
function BytecodeOf(Shared_: TTagged): PBytecodeArray; inline;

implementation

uses
  v8.ast, v8.ast_value_factory, v8.bigint, v8.bytecode_array_writer, v8.bytecode_generator, v8.bytecodes, v8.contexts,
  v8.elements_kind, v8.feedback_vector, v8.frames, v8.heap, v8.isolate, v8.message_template, v8.messages, v8.parser,
    v8.roots,
  v8.scope_info, v8.string_, v8.zone;

type
  TFailure = record
    IsStackOverflow: Boolean;
    Start, Stop: LongInt;
    Template: TMessageTemplate;
    Arguments: array[0..2] of TTagged;
  end;

  TCompilation = record
    Script: TTagged;
    Info: TParseInfo;
    { from scopes to SCOPE_INFO }
    Infos: TPlaceMap;
    Waiting: TZoneList<TFunctionLiteral>;
    function ScopeInfoFor(Scope: TScope): TTagged;
    function OuterInfoFor(Scope: TScope): TTagged;
    function SharedFor(Literal: TFunctionLiteral): TTagged;
    function LiteralValue(Node: TLiteral): TTagged;
    function BoilerplateValue(Node: TExpression): TTagged;
    function ObjectBoilerplate(Node: TObjectLiteral): TTagged;
    function ArrayBoilerplate(Node: TArrayLiteral): TTagged;
    function ClassBoilerplate(Node: TClassLiteral): TTagged;
    function TemplateObject(Node: TGetTemplateObject): TTagged;
    function Declarations(Node: TTopLevelDeclarations): TTagged;
    function PrototypeAssignments(Node: TPrototypeAssignments): TTagged;
    function ConstantValue(const Constant: TConstant): TTagged;
    procedure Finish(Literal: TFunctionLiteral; Generator: TBytecodeGenerator);
    { False if one of them is nested too deeply }
    function CompileAll(Literal: TFunctionLiteral): Boolean;
  end;

var
  ScriptCount: LongInt;
  { the text of the last script, as the parser needs it }
  LastScript: TTagged;
  LastSource: UnicodeString;

function BytecodeOf(Shared_: TTagged): PBytecodeArray;
begin
  Result := At(PSharedFunctionInfo(At(Shared_)).FunctionData);
end;

function SourceOf(Script: TTagged): UnicodeString;
begin
  if (LastScript = 0) or (LastScript <> PScript(At(Script)).Id) then
  begin
    LastSource := ToUnicodeString(PScript(At(Script)).Source);
    LastScript := PScript(At(Script)).Id;
  end;
  Result := LastSource;
end;

{ --- TCompilation --- }

function TCompilation.ScopeInfoFor(Scope: TScope): TTagged;
var
  Place: LongInt;
begin
  if (Scope.ScopeInfo <> nil) and not Scope.IsScriptScope then
    Exit(TTaggedScopeInfo(Scope.ScopeInfo).Info);
  Place := Infos.Find(PtrUInt(Scope));
  if Place <> -1 then
    Exit(TTagged(Place));
  if Scope.IsScriptScope and (Scope.ScopeInfo <> nil) then
    Result := TTaggedScopeInfo(Scope.ScopeInfo).Info
  else
    Result := CreateScopeInfo(Scope, OuterInfoFor(Scope));
  Infos.Add(PtrUInt(Scope), LongInt(Result));
end;

function TCompilation.OuterInfoFor(Scope: TScope): TTagged;
begin
  Scope := Scope.OuterScope;
  while Scope <> nil do
  begin
    if (Scope.ScopeInfo <> nil) or Scope.NeedsScopeInfo then
      Exit(ScopeInfoFor(Scope));
    Scope := Scope.OuterScope;
  end;
  Result := 0;
end;

function TCompilation.SharedFor(Literal: TFunctionLiteral): TTagged;
var
  P: PSharedFunctionInfo;
  List: PFixedArray;
  Count: LongInt;
begin
  List := FixedArray(PScript(At(Script)).SharedFunctions);
  if Literal.FunctionLiteralId >= List.Length then
  begin
    PScript(At(Script)).SharedFunctions := CopyFixedArray(TaggedOf(List), List.Length, Literal.FunctionLiteralId + 8);
    List := FixedArray(PScript(At(Script)).SharedFunctions);
  end;
  Result := List.Items[Literal.FunctionLiteralId];
  if Result <> UndefinedValue then
    Exit;
  if (Literal.RawName = nil) or Literal.RawName.IsEmpty then
    Result := NewSharedFunctionInfo(EmptyString, 0, Literal.Kind)
  else
    Result := NewSharedFunctionInfo(StringOf(Literal.RawName), 0, Literal.Kind);
  List.Items[Literal.FunctionLiteralId] := Result;
  P := At(Result);
  P.Script := Script;
  if (Literal.InferredName <> nil) and not Literal.InferredName.IsEmpty then
    P.InferredName := StringOf(Literal.InferredName);
  P.StartPosition := Literal.StartPosition;
  P.EndPosition := Literal.EndPosition;
  P.FunctionTokenPosition := Literal.FunctionTokenPosition;
  P.LiteralId := Literal.FunctionLiteralId;
  P.Length := Literal.FunctionLength;
  P.FormalParameterCount := Literal.ParameterCount;
  P.SyntaxKind := Ord(Literal.SyntaxKind);
  Count := Literal.ExpectedPropertyCount;
  if Count > 252 then
    Count := 252;
  P.ExpectedPropertyCount := Count;
  if Literal.LanguageMode = TLanguageMode.kStrict then
    Include(P.Flags, TSharedFlag.kIsStrict);
  if Literal.IsAnonymousExpression then
    Include(P.Flags, TSharedFlag.kIsAnonymousExpression);
  if Literal.RequiresInstanceMembersInitializer then
    Include(P.Flags, TSharedFlag.kRequiresInstanceMembersInitializer);
  if Literal.HasStaticPrivateMethodsOrAccessors then
    Include(P.Flags, TSharedFlag.kHasStaticPrivateMethodsOrAccessors);
  if Literal.Scope.ClassScopeHasPrivateBrand then
    Include(P.Flags, TSharedFlag.kClassScopeHasPrivateBrand);
  if Literal.Scope.IsHoistedInContext then
    Include(P.Flags, TSharedFlag.kIsHoistedInContext);
  if Literal.IsToplevel then
    Include(P.Flags, TSharedFlag.kIsToplevel)
  else
  begin
    P.OuterScopeInfo := OuterInfoFor(Literal.Scope);
    if Literal.Scope.PrivateNameLookupSkipsOuterClass then
      Include(P.Flags, TSharedFlag.kPrivateNameLookupSkipsOuterClass);
  end;
end;

function TCompilation.LiteralValue(Node: TLiteral): TTagged;
begin
  case Node.LiteralType of
    TLiteralType.kSmi: Result := NewNumberFromInt(Node.SmiValue);
    TLiteralType.kHeapNumber: Result := THandles.Add(NewNumber(Node.AsNumber));
    TLiteralType.kBigInt: Result := THandles.Add(StringToBigInt(StringOf(Node.AsRawString)));
    TLiteralType.kString: Result := StringOf(Node.AsRawString);
    TLiteralType.kConsString: Result := StringOf(Node.AsConsString);
    TLiteralType.kBoolean: Result := ToBoolean_(Node.BooleanValue);
    TLiteralType.kUndefined: Result := UndefinedValue;
    TLiteralType.kNull: Result := NullValue;
  else
    Result := TheHoleValue;
  end;
end;

function TCompilation.BoilerplateValue(Node: TExpression): TTagged;
begin
  if Node.IsLiteral then
    Result := LiteralValue(TLiteral(Node))
  else if Node.IsCompileTimeValue then
  begin
    if (Node.NodeType = TNodeType.kObjectLiteral) then
      Result := ObjectBoilerplate(TObjectLiteral(Node))
    else
      Result := ArrayBoilerplate(TArrayLiteral(Node));
  end
  else
    Result := UninitializedValue;
end;

function KeyValue(Node: TLiteral): TTagged;
var
  Index: LongWord;
begin
  if Node.AsArrayIndex(Index) then
    Result := THandles.Add(NewNumberFromInt(Index))
  else if Node.IsNumber then
    Result := THandles.Add(NewNumber(Node.AsNumber))
  else if Node.LiteralType = TLiteralType.kConsString then
    Result := StringOf(Node.AsConsString)
  else
    Result := StringOf(Node.AsRawString);
end;

function TCompilation.ObjectBoilerplate(Node: TObjectLiteral): TTagged;
var
  I, Count: LongInt;
  Prop: TObjectLiteralProperty;
begin
  Result := THandles.Add(NewFixedArrayOf(1 + 2 * Node.Properties.Count, UndefinedValue,
    TInstanceType.OBJECT_BOILERPLATE_DESCRIPTION));
  FixedArray(Result).Items[0] := Smi(Node.EncodeLiteralType);
  Count := 1;
  for I := 0 to Node.Properties.Count - 1 do
  begin
    Prop := Node.Properties[I];
    if Prop.IsPrototype then
      Continue;
    if Prop.IsComputedName then
      Break;
    if not Prop.IsFirstInstanceOfKey then
      Continue;
    if not Prop.EmitStore then
      Prop := Node.Properties[Prop.LastInstanceIndex];
    FixedArray(Result).Items[Count] := KeyValue(TLiteral(Prop.Key));
    FixedArray(Result).Items[Count + 1] := BoilerplateValue(Prop.Value);
    Inc(Count, 2);
  end;
  { what is left over stays as it is: undefined is no name }
end;

function TCompilation.ArrayBoilerplate(Node: TArrayLiteral): TTagged;
var
  I, Count: LongInt;
  Elements, Value: TTagged;
begin
  Count := Node.Values.Count;
  if Node.FirstSpreadIndex >= 0 then
    Count := Node.FirstSpreadIndex;
  Elements := EmptyFixedArray;
  if Count > 0 then
    Elements := THandles.Add(NewFixedArrayOf(Count, TheHoleValue));
  for I := 0 to Count - 1 do
  begin
    Value := BoilerplateValue(Node.Values[I]);
    if Value = UninitializedValue then
      Value := Smi(0);
    FixedArray(Elements).Items[I] := Value;
  end;
  Result := THandles.Add(NewStruct(TInstanceType.ARRAY_BOILERPLATE_DESCRIPTION));
  PStruct(At(Result)).Fields[0] := Smi(Ord(Node.BoilerplateDescriptorKind));
  PStruct(At(Result)).Fields[1] := Elements;
end;

function TCompilation.ClassBoilerplate(Node: TClassLiteral): TTagged;
var
  I, Argument, Kind: LongInt;
  Counts: array[Boolean] of LongInt;
  Lists: array[Boolean] of TTagged;
  Prop: TClassLiteralProperty;
  Name: TTagged;
  Items: PTagged;
begin
  Counts[False] := 0;
  Counts[True] := 0;
  for I := 0 to Node.PublicMembers.Count - 1 do
    if Node.PublicMembers[I].Kind <> TClassLiteralPropertyKind.FIELD then
      Inc(Counts[Node.PublicMembers[I].IsStatic], kMemberSize);
  Lists[False] := THandles.Add(NewFixedArray(Counts[False]));
  Lists[True] := THandles.Add(NewFixedArray(Counts[True]));
  Counts[False] := 0;
  Counts[True] := 0;
  Argument := 3;
  for I := 0 to Node.PublicMembers.Count - 1 do
  begin
    Prop := Node.PublicMembers[I];
    Kind := 0;
    if Prop.IsComputedName then
    begin
      Name := Smi(Argument);
      Kind := kMemberIsComputed;
      Inc(Argument);
    end;
    case Prop.Kind of
      TClassLiteralPropertyKind.FIELD: Continue;
      TClassLiteralPropertyKind.GETTER: Kind := Kind or kMemberIsGetter;
      TClassLiteralPropertyKind.SETTER: Kind := Kind or kMemberIsSetter;
    end;
    if not Prop.IsComputedName then
      Name := KeyValue(TLiteral(Prop.Key));
    Items := @FixedArray(Lists[Prop.IsStatic]).Items[Counts[Prop.IsStatic]];
    Items[0] := Name;
    Items[1] := Smi(Kind);
    Items[2] := Smi(Argument);
    Inc(Argument);
    Inc(Counts[Prop.IsStatic], kMemberSize);
  end;
  Result := THandles.Add(NewStruct(TInstanceType.CLASS_BOILERPLATE));
  PStruct(At(Result)).Fields[0] := Lists[True];
  PStruct(At(Result)).Fields[1] := Lists[False];
  PStruct(At(Result)).Fields[2] := Smi(Node.Position);
  PStruct(At(Result)).Fields[3] := Smi(Node.EndPosition);
end;

function TCompilation.TemplateObject(Node: TGetTemplateObject): TTagged;
var
  Raw, Cooked: TTagged;
  I: LongInt;
begin
  Raw := THandles.Add(NewFixedArray(Node.RawStrings.Count));
  Cooked := THandles.Add(NewFixedArray(Node.CookedStrings.Count));
  for I := 0 to Node.RawStrings.Count - 1 do
  begin
    FixedArray(Raw).Items[I] := StringOf(Node.RawStrings[I]);
    if Node.CookedStrings[I] <> nil then
      FixedArray(Cooked).Items[I] := StringOf(Node.CookedStrings[I]);
  end;
  Result := THandles.Add(NewStruct(TInstanceType.TEMPLATE_OBJECT_DESCRIPTION));
  PStruct(At(Result)).Fields[0] := Raw;
  PStruct(At(Result)).Fields[1] := Cooked;
end;

function TCompilation.Declarations(Node: TTopLevelDeclarations): TTagged;
var
  I: LongInt;
  Items: PTagged;
begin
  Result := THandles.Add(NewFixedArrayOf(Node.Items.Count * kDeclarationSize, TheHoleValue));
  for I := 0 to Node.Items.Count - 1 do
  begin
    Items := @FixedArray(Result).Items[I * kDeclarationSize];
    if Node.Items[I].ModuleIndex <> 0 then
      Items[0] := Smi(Node.Items[I].ModuleIndex)
    else
      Items[0] := StringOf(Node.Items[I].Name);
    if Node.Items[I].FunctionLiteral <> nil then
      Items[1] := SharedFor(Node.Items[I].FunctionLiteral);
    Items[2] := Smi(Node.Items[I].ClosureSlot);
  end;
end;

function TCompilation.PrototypeAssignments(Node: TPrototypeAssignments): TTagged;
var
  I: LongInt;
  Items: PTagged;
begin
  Result := THandles.Add(NewFixedArray(Node.Items.Count * 2));
  for I := 0 to Node.Items.Count - 1 do
  begin
    Items := @FixedArray(Result).Items[I * 2];
    Items[0] := StringOf(Node.Items[I].Name);
    if Node.Items[I].Value.IsFunctionLiteral then
      Items[1] := SharedFor(TFunctionLiteral(Node.Items[I].Value))
    else
      Items[1] := LiteralValue(TLiteral(Node.Items[I].Value));
  end;
end;

function TCompilation.ConstantValue(const Constant: TConstant): TTagged;
begin
  case Constant.Kind of
    TConstantKind.kSmi, TConstantKind.kJumpTableSmi: Result := NewNumberFromInt(Constant.Value);
    TConstantKind.kHeapNumber: Result := NewNumber(Constant.Number);
    TConstantKind.kRawString: Result := StringOf(TAstRawString(Constant.Node));
    TConstantKind.kConsString: Result := StringOf(TAstConsString(Constant.Node));
    TConstantKind.kBigInt: Result := LiteralValue(TLiteral(Constant.Node));
    TConstantKind.kScope: Result := ScopeInfoFor(TScope(Constant.Node));
    TConstantKind.kFunction: Result := SharedFor(TFunctionLiteral(Constant.Node));
    TConstantKind.kObjectBoilerplate: Result := ObjectBoilerplate(TObjectLiteral(Constant.Node));
    TConstantKind.kArrayBoilerplate: Result := ArrayBoilerplate(TArrayLiteral(Constant.Node));
    TConstantKind.kClassBoilerplate: Result := ClassBoilerplate(TClassLiteral(Constant.Node));
    TConstantKind.kTemplateObject: Result := TemplateObject(TGetTemplateObject(Constant.Node));
    TConstantKind.kDeclarations: Result := Declarations(TTopLevelDeclarations(Constant.Node));
    TConstantKind.kPrototypeAssignments: Result := PrototypeAssignments(TPrototypeAssignments(Constant.Node));
    TConstantKind.kAsyncIteratorSymbol: Result := Sym[yAsyncIterator];
    TConstantKind.kClassFieldsSymbol: Result := Sym[yClassFields];
    TConstantKind.kEmptyObjectBoilerplate:
      Result := NewFixedArrayOf(1, Smi(0), TInstanceType.OBJECT_BOILERPLATE_DESCRIPTION);
    TConstantKind.kEmptyArrayBoilerplate:
      begin
        Result := NewStruct(TInstanceType.ARRAY_BOILERPLATE_DESCRIPTION);
        PStruct(At(Result)).Fields[1] := EmptyFixedArray;
      end;
    TConstantKind.kEmptyFixedArray: Result := EmptyFixedArray;
    TConstantKind.kIteratorSymbol: Result := Sym[yIterator];
    TConstantKind.kNaN: Result := NaNValue;
  else
    Result := TheHoleValue;
  end;
end;

procedure TCompilation.Finish(Literal: TFunctionLiteral; Generator: TBytecodeGenerator);
var
  V, Code, Values, Bytes: TTagged;
  P: PSharedFunctionInfo;
  B: PBytecodeArray;
  Constants: TZoneList<TConstant>;
  I, Count: LongInt;
  H: PHandlerEntry;
begin
  V := SharedFor(Literal);
  P := At(V);
  for I := 0 to Generator.EvalCalls.Count - 1 do
    FixedArray(PScript(At(Script)).SharedFunctions).Items[Generator.EvalCalls[I].ScopeInfoIndex] :=
      ScopeInfoFor(Generator.EvalCalls[I].Scope);
  Generator.Constants.CopyTo(Constants);
  Values := THandles.Add(NewFixedArray(Constants.Count));
  for I := 0 to Constants.Count - 1 do
    FixedArray(Values).Items[I] := ConstantValue(Constants[I]);

  Count := Generator.Writer.Bytes.Count;
  Code := THandles.Add(AllocateRaw(Maps[TInstanceType.BYTECODE_ARRAY], PtrUInt(@PBytecodeArray(nil).Bytes) + Count));
  B := At(Code);
  B.Length := Count;
  Move(Generator.Writer.Bytes.At(0)^, B.Bytes[0], Count);
  B.Constants := Values;
  B.RegisterCount := Generator.RegisterCount;
  B.ParameterCount := Literal.Scope.ParameterCount + 1;
  B.NewTargetOrGenerator := kNoNewTargetRegister;
  if Generator.NewTargetOrGenerator <> kInvalidRegister then
    B.NewTargetOrGenerator := Generator.NewTargetOrGenerator;
  B.Handlers := EmptyByteArray;
  B.Positions := EmptyByteArray;
  Count := 0;
  for I := 0 to Generator.Writer.Handlers.Count - 1 do
    Inc(Count, Ord(not Generator.Writer.Handlers[I].IsDropped));
  if Count > 0 then
  begin
    B.Handlers := NewByteArray(Count * SizeOf(THandlerEntry));
    H := @PByteArray(At(B.Handlers)).Bytes[0];
    for I := 0 to Generator.Writer.Handlers.Count - 1 do
      if not Generator.Writer.Handlers[I].IsDropped then
      begin
        H.Start := Generator.Writer.Handlers[I].Start;
        H.Stop := Generator.Writer.Handlers[I].Stop;
        H.Target := Generator.Writer.Handlers[I].Target;
        H.Context := Generator.Writer.Handlers[I].Context;
        H.Prediction := Ord(Generator.Writer.Handlers[I].Prediction);
        Inc(H);
      end;
  end;
  Count := Generator.Writer.Positions.Count;
  if Count > 0 then
  begin
    B.Positions := NewByteArray(Count);
    Move(Generator.Writer.Positions.At(0)^, PByteArray(At(B.Positions)).Bytes[0], Count);
  end;

  Count := Generator.Spec.Kinds.Count;
  Bytes := NewByteArray(4 + Count);
  PLongInt(@PByteArray(At(Bytes)).Bytes[0])^ := Generator.Spec.Closures.Count;
  for I := 0 to Count - 1 do
    PByteArray(At(Bytes)).Bytes[4 + I] := Ord(Generator.Spec.Kinds[I]);
  P.FeedbackMetadata := Bytes;
  P.ScopeInfo := ScopeInfoFor(Literal.Scope);
  if Literal.HasDuplicateParameters then
    Include(P.Flags, TSharedFlag.kHasDuplicateParameters);
  if Literal.Scope.HasSimpleParameterList then
    Include(P.Flags, TSharedFlag.kHasSimpleParameters);
  { these are known better once the function has been read }
  P.Length := Literal.FunctionLength;
  P.FormalParameterCount := Literal.Scope.ParameterCount;
  if Literal.LanguageMode = TLanguageMode.kStrict then
    Include(P.Flags, TSharedFlag.kIsStrict);
  if (Literal.InferredName <> nil) and not Literal.InferredName.IsEmpty then
    P.InferredName := StringOf(Literal.InferredName);
  Count := Literal.ExpectedPropertyCount;
  if Count > 252 then
    Count := 252;
  if Count > P.ExpectedPropertyCount then
    P.ExpectedPropertyCount := Count;
  Include(P.Flags, TSharedFlag.kHasBeenCompiled);
  P.FunctionData := Code;
end;

function TCompilation.CompileAll(Literal: TFunctionLiteral): Boolean;
var
  Generator: TBytecodeGenerator;
begin
  Waiting.Clear;
  Waiting.Add(Literal);
  while Waiting.Count > 0 do
  begin
    Literal := Waiting.RemoveLast;
    if PSharedFunctionInfo(At(SharedFor(Literal))).FunctionData <> 0 then
      Continue;
    Generator := TBytecodeGenerator.Create(Literal, Info.Factory, Info.StackLimit);
    if not Generator.Generate then
      Exit(False);
    Finish(Literal, Generator);
    Waiting.AddAll(Generator.EagerFunctions);
  end;
  Result := True;
end;

{ --- the ways to it --- }

{ Nothing is thrown in here, so that all is given back }
function Compile(Script, Shared_, ScopeInfo: TTagged; Info: TParseInfo; out Failure: TFailure): TTagged;
var
  C: TCompilation;
  Parser: TParser;
  P: PSharedFunctionInfo;
  Saved: TZone;
  I: LongInt;
begin
  Result := 0;
  FillChar(Failure, SizeOf(Failure), 0);
  FillChar(C, SizeOf(C), 0);
  Saved := ActiveZone;
  THandles.Enter;
  THandles.Add(Script);
  THandles.Add(Shared_);
  ActiveZone := Info.Zone;
  C.Script := Script;
  C.Info := Info;
  Info.StackLimit := StackLimitAddress;
  if ScopeInfo <> 0 then
    Info.OuterScopeInfo := TTaggedScopeInfo.Create(ScopeInfo, Info.Factory);
  Parser := TParser.Create(SourceOf(Script), Info);
  if Shared_ = 0 then
    Parser.ParseProgram
  else
  begin
    P := At(Shared_);
    Parser.ParseFunctionAlone(P.StartPosition, P.EndPosition, P.LiteralId, ToUnicodeString(P.Name));
  end;
  if Info.Literal = nil then
  begin
    Failure.IsStackOverflow := Info.Errors.HasStackOverflow or not Info.Errors.HasPendingError;
    Failure.Start := Info.Errors.Start;
    Failure.Stop := Info.Errors.Stop;
    Failure.Template := Info.Errors.Message;
    for I := 0 to 2 do
      Failure.Arguments[I] := StringFromUnicode(Info.Errors.Arguments[I]);
  end
  else
  begin
    if Shared_ = 0 then
    begin
      PScript(At(Script)).SharedFunctions := NewFixedArray(Info.MaxInfoId + 1);
      if Info.SourceUrl <> '' then
        PScript(At(Script)).SourceUrl := StringFromUnicode(Info.SourceUrl);
      if Info.SourceMappingUrl <> '' then
        PScript(At(Script)).SourceMappingUrl := StringFromUnicode(Info.SourceMappingUrl);
    end;
    if C.CompileAll(Info.Literal) then
      Result := C.SharedFor(Info.Literal)
    else
      Failure.IsStackOverflow := True;
  end;
  Parser.Free;
  Info.Free;
  ActiveZone := Saved;
  THandles.Leave;
end;

procedure ThrowFailure(Script: TTagged; const Failure: TFailure);
begin
  if Failure.IsStackOverflow then
    ThrowRangeError(TMessageTemplate.kStackOverflow);
  ThrowSyntaxErrorAt(Script, Failure.Start, Failure.Stop, Failure.Template, Failure.Arguments[0],
    Failure.Arguments[1], Failure.Arguments[2]);
end;

function NewScript(Source, Name: TTagged; Flags: LongInt): TTagged;
var
  P: PScript;
begin
  Result := NewStruct(TInstanceType.SCRIPT);
  P := At(Result);
  P.Source := Source;
  P.Name := Name;
  Inc(ScriptCount);
  P.Id := Smi(ScriptCount);
  P.SharedFunctions := EmptyFixedArray;
  P.SourceUrl := UndefinedValue;
  P.SourceMappingUrl := UndefinedValue;
  P.HostDefinedOptions := UndefinedValue;
  P.Flags := Smi(Flags);
end;

function CompileScript(Script: TTagged): TTagged;
var
  Info: TParseInfo;
  Failure: TFailure;
begin
  CheckStack;
  Info := TParseInfo.Create;
  Info.IsModule := SmiValue(PScript(At(Script)).Flags) and kScriptIsModule <> 0;
  if AllIsStrict then
    Info.LanguageMode := TLanguageMode.kStrict;
  Info.AllowNativesSyntax := AllowNativesSyntax;
  Result := Compile(Script, 0, 0, Info, Failure);
  if Result = 0 then
    ThrowFailure(Script, Failure);
end;

function CompileEval(Source, ScopeInfo, Shared_: TTagged; LanguageMode: TLanguageMode; Position,
  ParametersEndPosition: LongInt): TTagged;
var
  Info: TParseInfo;
  Failure: TFailure;
  Script: TTagged;
  Flags: LongInt;
  Caller: TFrameIterator;
begin
  CheckStack;
  Flags := kScriptIsEval;
  if ParametersEndPosition >= 0 then
    Flags := Flags or kScriptIsFunctionConstructor;
  Script := NewScript(Source, UndefinedValue, Flags);
  if (Shared_ <> 0) and (PSharedFunctionInfo(At(Shared_)).Script <> 0) then
  begin
    PScript(At(Script)).EvalFromShared := Shared_;
    PScript(At(Script)).EvalFromPosition := Smi(Position);
  end
  else if InnermostScriptFrame <> nil then
  begin
    Caller.Init;
    while Caller.Base = nil do
      Caller.Advance;
    PScript(At(Script)).EvalFromShared := JSFunction(Caller.Function_).Shared;
    PScript(At(Script)).EvalFromPosition := Smi(PositionOfOffset(JSFunction(Caller.Function_).Shared, Caller.Offset));
  end;
  if Shared_ <> 0 then
  begin
    if PSharedFunctionInfo(At(Shared_)).Script <> 0 then
      PScript(At(Script)).HostDefinedOptions :=
        PScript(At(PSharedFunctionInfo(At(Shared_)).Script)).HostDefinedOptions;
  end;
  Info := TParseInfo.Create;
  Info.IsEval := True;
  Info.LanguageMode := LanguageMode;
  Info.EvalFromPosition := Position;
  Info.ParametersEndPosition := ParametersEndPosition;
  Info.OnlySingleFunctionLiteral := ParametersEndPosition >= 0;
  Info.AllowNativesSyntax := AllowNativesSyntax;
  Result := Compile(Script, 0, ScopeInfo, Info, Failure);
  if Result = 0 then
    ThrowFailure(Script, Failure);
  Include(PSharedFunctionInfo(At(Result)).Flags, TSharedFlag.kIsEval);
end;

{ to read one function again }
function InfoForShared(V: TTagged): TParseInfo;
var
  P: PSharedFunctionInfo;
begin
  P := At(V);
  Result := TParseInfo.Create;
  Result.IsModule := SmiValue(PScript(At(P.Script)).Flags) and kScriptIsModule <> 0;
  Result.AllowNativesSyntax := AllowNativesSyntax;
  Result.FunctionKind := TFunctionKind(P.Kind);
  Result.FunctionSyntaxKind := TFunctionSyntaxKind(P.SyntaxKind);
  if TSharedFlag.kIsStrict in P.Flags then
    Result.LanguageMode := TLanguageMode.kStrict;
  Result.IsHoistedInContext := TSharedFlag.kIsHoistedInContext in P.Flags;
  Result.RequiresInstanceMembersInitializer := TSharedFlag.kRequiresInstanceMembersInitializer in P.Flags;
  Result.ClassScopeHasPrivateBrand := TSharedFlag.kClassScopeHasPrivateBrand in P.Flags;
  Result.HasStaticPrivateMethodsOrAccessors := TSharedFlag.kHasStaticPrivateMethodsOrAccessors in P.Flags;
  Result.PrivateNameLookupSkipsOuterClass := TSharedFlag.kPrivateNameLookupSkipsOuterClass in P.Flags;
end;

procedure CompileShared(V: TTagged);
var
  P: PSharedFunctionInfo;
  Failure: TFailure;
begin
  P := At(V);
  if P.FunctionData <> 0 then
    Exit;
  CheckStack;
  if Compile(P.Script, V, P.OuterScopeInfo, InfoForShared(V), Failure) = 0 then
    ThrowFailure(P.Script, Failure);
end;

function FindCallSite(V: TTagged; Position: LongInt; IsAboutSpread: Boolean; out Site: TCallSite): Boolean;
var
  P: PSharedFunctionInfo;
  Info: TParseInfo;
  Parser: TParser;
  Printer: TCallPrinter;
  Saved: TZone;
begin
  FillChar(Site, SizeOf(Site), 0);
  Site.ErrorPosition := -1;
  P := At(V);
  if (P.Script = 0) or IsStackLow then
    Exit(False);
  Saved := ActiveZone;
  Info := InfoForShared(V);
  ActiveZone := Info.Zone;
  Info.StackLimit := StackLimitAddress;
  if P.OuterScopeInfo <> 0 then
    Info.OuterScopeInfo := TTaggedScopeInfo.Create(P.OuterScopeInfo, Info.Factory);
  Parser := TParser.Create(SourceOf(P.Script), Info);
  Info.IsReparse := not (TSharedFlag.kIsToplevel in P.Flags);
  if TSharedFlag.kIsToplevel in P.Flags then
  begin
    Info.IsEval := TSharedFlag.kIsEval in P.Flags;
    Info.IsModule := SmiValue(PScript(At(P.Script)).Flags) and kScriptIsModule <> 0;
    Parser.ParseProgram;
  end
  else
    Parser.ParseFunctionAlone(P.StartPosition, P.EndPosition, P.LiteralId, ToUnicodeString(P.Name));
  Result := Info.Literal <> nil;
  if Result then
  begin
    Printer := TCallPrinter.Create(IsAboutSpread);
    Site.Text := StringFromUnicode(Printer.PrintAt(Info.Literal, Position));
    Site.Hint := Printer.Hint;
    if Printer.SpreadArgument <> nil then
      Site.ErrorPosition := Printer.SpreadArgument.Position;
    if Printer.DestructuringAssignment <> nil then
    begin
      Site.IsDestructuring := True;
      Site.ValuePosition := Printer.DestructuringAssignment.Value.Position;
      if (Printer.DestructuringProperty <> nil) and Printer.DestructuringProperty.Key.IsLiteral and
        TLiteral(Printer.DestructuringProperty.Key).IsPropertyName then
      begin
        Site.PropertyName := StringFromUnicode(TLiteral(Printer.DestructuringProperty.Key).AsRawString.Text);
        Site.PropertyPosition := Printer.DestructuringProperty.Key.Position;
      end;
    end;
    Printer.Free;
  end;
  Parser.Free;
  Info.Free;
  ActiveZone := Saved;
end;

{ --- functions --- }

procedure EnsureCompiled(Function_: TTagged);
begin
  if PSharedFunctionInfo(At(JSFunction(Function_).Shared)).FunctionData = 0 then
    CompileShared(JSFunction(Function_).Shared);
end;

function EnsureFeedback(Function_: TTagged): PFixedArray;
var
  Cell, Vector, Cells: TTagged;
  Metadata: PByteArray;
  Count, I: LongInt;
begin
  Cell := JSFunction(Function_).FeedbackCell;
  if Cell = 0 then
  begin
    Cell := NewStruct(TInstanceType.FEEDBACK_CELL);
    JSFunction(Function_).FeedbackCell := Cell;
  end;
  Vector := PFeedbackCell(At(Cell)).Value;
  if Vector <> 0 then
    Exit(FixedArray(Vector));
  Metadata := At(PSharedFunctionInfo(At(JSFunction(Function_).Shared)).FeedbackMetadata);
  Count := PLongInt(@Metadata.Bytes[0])^;
  Cells := EmptyFixedArray;
  if Count > 0 then
  begin
    Cells := NewFixedArrayOf(Count, 0);
    for I := 0 to Count - 1 do
      FixedArray(Cells).Items[I] := NewStruct(TInstanceType.FEEDBACK_CELL);
  end;
  Vector := NewFixedArrayOf(Metadata.Length - 3, 0, TInstanceType.FEEDBACK_VECTOR);
  Result := FixedArray(Vector);
  Result.Items[0] := Cells;
  PFeedbackCell(At(Cell)).Value := Vector;
end;

function NewSharedFunctionInfo(Name, Data: TTagged; Kind: TFunctionKind): TTagged;
var
  P: PSharedFunctionInfo;
begin
  Result := NewStruct(TInstanceType.SHARED_FUNCTION_INFO);
  P := At(Result);
  P.Name := Name;
  P.InferredName := EmptyString;
  P.FunctionData := Data;
  P.FunctionTokenPosition := kNoSourcePosition;
  P.Kind := Ord(Kind);
end;

function FunctionMapSlot(Kind: TFunctionKind; IsStrict: Boolean): TNativeSlot;
begin
  if IsClassConstructor(Kind) then
    Result := TNativeSlot.sClassFunctionMap
  else if IsAsyncGeneratorFunction(Kind) then
    Result := TNativeSlot.sAsyncGeneratorFunctionMap
  else if IsGeneratorFunction(Kind) then
    Result := TNativeSlot.sGeneratorFunctionMap
  else if IsAsyncFunction(Kind) then
    Result := TNativeSlot.sAsyncFunctionMap
  else if Kind = TFunctionKind.kNormalFunction then
  begin
    if IsStrict then
      Result := TNativeSlot.sStrictFunctionMap
    else
      Result := TNativeSlot.sSloppyFunctionMap;
  end
  else if IsStrict then
    Result := TNativeSlot.sStrictFunctionWithoutPrototypeMap
  else
    Result := TNativeSlot.sSloppyFunctionWithoutPrototypeMap;
end;

function NewFunctionWithMap(Map, Shared_, Context, FeedbackCell: TTagged): TTagged;
var
  P: PJSFunction;
begin
  Result := AllocateRaw(Map, PMap(At(Map)).InstanceSize);
  P := At(Result);
  P.Properties := EmptyFixedArray;
  P.Elements := EmptyFixedArray;
  P.Shared := Shared_;
  P.Context := Context;
  P.FeedbackCell := FeedbackCell;
  P.PrototypeOrInitialMap := TheHoleValue;
end;

function NewFunction(Shared_, Context, FeedbackCell: TTagged): TTagged;
var
  P: PSharedFunctionInfo;
begin
  P := At(Shared_);
  Result := NewFunctionWithMap(Native(FunctionMapSlot(TFunctionKind(P.Kind), TSharedFlag.kIsStrict in P.Flags)),
    Shared_, Context, FeedbackCell);
end;

end.
