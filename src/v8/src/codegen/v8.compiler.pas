{ v8.compiler - from the text of a script to functions that can run. After Chromium 150's v8/src/codegen/compiler.*, and
  parts of v8/src/objects/shared-function-info.*, v8/src/ast/ast.cc, v8/src/objects/literal-objects.* and
  v8/src/interpreter/interpreter.cc. Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt. }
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
    { which of the messages for things that cannot be iterated fits best }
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

{ why there is no function: what the parser found, without throwing it yet }
type
  TFailure = record
    IsStackOverflow: Boolean;
    Start, Stop: LongInt;
    { which message, and what goes into it }
    Template: TMessageTemplate;
    Arguments: array[0..2] of TTagged;
  end;

  { one run of the compiler. The parser and the generator work in a zone, and this puts what they made on the heap }
  TCompilation = record
    Script: TTagged;
    Info: TParseInfo;
    { from scopes to SCOPE_INFO }
    Infos: TPlaceMap;
    { functions that should be compiled in this run, and have not been }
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

{ each script gets the next number }
var
  ScriptCount: LongInt;
  { The texts of the last scripts, as the parser needs them. The one that was wanted last is the first. A page with
    several large modules goes to and fro between them while their functions are compiled. }
  Sources: array[0..7] of record
    { the number of the script; 0 is none }
    Script: TTagged;
    Text: UnicodeString;
  end;

{ what an interpreter runs for this function }
function BytecodeOf(Shared_: TTagged): PBytecodeArray;
begin
  Result := At(PSharedFunctionInfo(At(Shared_)).FunctionData);
end;

{ the parser wants UTF-16. Converting it once for all functions of a script saves much }
function SourceOf(Script: TTagged): UnicodeString;
var
  Id: TTagged;
  Place, I: LongInt;
begin
  Id := PScript(At(Script)).Id;
  Place := 0;
  while (Place < High(Sources)) and (Sources[Place].Script <> Id) do
    Inc(Place);
  if (Id <> 0) and (Sources[Place].Script = Id) then
    Result := Sources[Place].Text
  else
    Result := ToUnicodeString(PScript(At(Script)).Source);
  { it becomes the first, and the others before its place go back by one }
  for I := Place downto 1 do
    Sources[I] := Sources[I - 1];
  Sources[0].Script := Id;
  Sources[0].Text := Result;
end;

{ --- TCompilation --- }

{ the scope as it is kept on the heap, for eval and for functions that are compiled later }
function TCompilation.ScopeInfoFor(Scope: TScope): TTagged;
var
  Place: LongInt;
begin
  { it was there before this run, so its information is there too }
  if (Scope.ScopeInfo <> nil) and not Scope.IsScriptScope then
    Exit(TTaggedScopeInfo(Scope.ScopeInfo).Info);
  { made in this run already }
  Place := Infos.Find(PtrUInt(Scope));
  if Place <> -1 then
    Exit(TTagged(Place));
  if Scope.IsScriptScope and (Scope.ScopeInfo <> nil) then
    Result := TTaggedScopeInfo(Scope.ScopeInfo).Info
  else
    { the one around it comes first, as this one points to it }
    Result := CreateScopeInfo(Scope, OuterInfoFor(Scope));
  Infos.Add(PtrUInt(Scope), LongInt(Result));
end;

{ the next scope further out that needs to be on the heap }
function TCompilation.OuterInfoFor(Scope: TScope): TTagged;
begin
  Scope := Scope.OuterScope;
  while Scope <> nil do
  { scopes without variables in a context are skipped }
  begin
    if (Scope.ScopeInfo <> nil) or Scope.NeedsScopeInfo then
      Exit(ScopeInfoFor(Scope));
    Scope := Scope.OuterScope;
  end;
  Result := 0;
end;

{ the function as all closures of it share it. It is made when it is first mentioned, long before it is compiled }
function TCompilation.SharedFor(Literal: TFunctionLiteral): TTagged;
var
  P: PSharedFunctionInfo;
  List: PFixedArray;
  Count: LongInt;
begin
  { a script has a list of its functions, in which each has a fixed place }
  List := FixedArray(PScript(At(Script)).SharedFunctions);
  { more functions than the first reading counted }
  if Literal.FunctionLiteralId >= List.Length then
  begin
    PScript(At(Script)).SharedFunctions := CopyFixedArray(TaggedOf(List), List.Length, Literal.FunctionLiteralId + 8);
    List := FixedArray(PScript(At(Script)).SharedFunctions);
  end;
  Result := List.Items[Literal.FunctionLiteralId];
  { the inner functions may be known from an earlier run }
  if Result <> UndefinedValue then
    Exit;
  { a function without a name may get one from where it stands }
  if (Literal.RawName = nil) or Literal.RawName.IsEmpty then
    Result := NewSharedFunctionInfo(EmptyString, 0, Literal.Kind)
  else
    Result := NewSharedFunctionInfo(StringOf(Literal.RawName), 0, Literal.Kind);
  List.Items[Literal.FunctionLiteralId] := Result;
  P := At(Result);
  P.Script := Script;
  { for messages, such as a.b for a.b = function }
  if (Literal.InferredName <> nil) and not Literal.InferredName.IsEmpty then
    P.InferredName := StringOf(Literal.InferredName);
  { where the text is, so that the function can be read again }
  P.StartPosition := Literal.StartPosition;
  P.EndPosition := Literal.EndPosition;
  P.FunctionTokenPosition := Literal.FunctionTokenPosition;
  P.LiteralId := Literal.FunctionLiteralId;
  P.Length := Literal.FunctionLength;
  P.FormalParameterCount := Literal.ParameterCount;
  P.SyntaxKind := Ord(Literal.SyntaxKind);
  { how many fields this. gets in it. That is only a guess for the room in new objects }
  Count := Literal.ExpectedPropertyCount;
  if Count > 252 then
    Count := 252;
  P.ExpectedPropertyCount := Count;
  { all that the parser must know when it reads this function without the ones around it }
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
    { the scope around it, which a later run needs to find variables }
    P.OuterScopeInfo := OuterInfoFor(Literal.Scope);
    if Literal.Scope.PrivateNameLookupSkipsOuterClass then
      Include(P.Flags, TSharedFlag.kPrivateNameLookupSkipsOuterClass);
  end;
end;

{ a constant of the script as a value on the heap }
function TCompilation.LiteralValue(Node: TLiteral): TTagged;
begin
  case Node.LiteralType of
    TLiteralType.kSmi: Result := NewNumberFromInt(Node.SmiValue);
    { it is kept in a handle, since the collector may run before the next is made }
    TLiteralType.kHeapNumber: Result := THandles.Add(NewNumber(Node.AsNumber));
    TLiteralType.kBigInt: Result := THandles.Add(StringToBigInt(StringOf(Node.AsRawString)));
    TLiteralType.kString: Result := StringOf(Node.AsRawString);
    TLiteralType.kConsString: Result := StringOf(Node.AsConsString);
    TLiteralType.kBoolean: Result := ToBoolean_(Node.BooleanValue);
    TLiteralType.kUndefined: Result := UndefinedValue;
    TLiteralType.kNull: Result := NullValue;
  else
    { the place of a missing element }
    Result := TheHoleValue;
  end;
end;

{ a value within a literal, if it is known already }
function TCompilation.BoilerplateValue(Node: TExpression): TTagged;
begin
  if Node.IsLiteral then
    Result := LiteralValue(TLiteral(Node))
  else if Node.IsCompileTimeValue then
  { a literal within the literal }
  begin
    if (Node.NodeType = TNodeType.kObjectLiteral) then
      Result := ObjectBoilerplate(TObjectLiteral(Node))
    else
      Result := ArrayBoilerplate(TArrayLiteral(Node));
  end
  else
    { what must be calculated is put there by the bytecode }
    Result := UninitializedValue;
end;

{ the name of a property. Those that look like numbers are numbers }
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

{ the description of an object literal: flags, and then names and values }
function TCompilation.ObjectBoilerplate(Node: TObjectLiteral): TTagged;
var
  I, Count: LongInt;
  Prop: TObjectLiteralProperty;
begin
  { room for all of them, though some may be skipped }
  Result := THandles.Add(NewFixedArrayOf(1 + 2 * Node.Properties.Count, UndefinedValue,
    TInstanceType.OBJECT_BOILERPLATE_DESCRIPTION));
  FixedArray(Result).Items[0] := Smi(Node.EncodeLiteralType);
  Count := 1;
  for I := 0 to Node.Properties.Count - 1 do
  begin
    Prop := Node.Properties[I];
    { __proto__: x is no property }
    if Prop.IsPrototype then
      Continue;
    { from here on the bytecode adds the properties, since they must stay in order }
    if Prop.IsComputedName then
      Break;
    { a name that comes twice stays at its first place, but with its last value }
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

{ the same for an array: a kind, and the elements }
function TCompilation.ArrayBoilerplate(Node: TArrayLiteral): TTagged;
var
  I, Count: LongInt;
  Elements, Value: TTagged;
begin
  Count := Node.Values.Count;
  { what is behind ... is added by the bytecode }
  if Node.FirstSpreadIndex >= 0 then
    Count := Node.FirstSpreadIndex;
  Elements := EmptyFixedArray;
  if Count > 0 then
    { the hole for those that are missing, as in [1, , 2] }
    Elements := THandles.Add(NewFixedArrayOf(Count, TheHoleValue));
  for I := 0 to Count - 1 do
  begin
    Value := BoilerplateValue(Node.Values[I]);
    if Value = UninitializedValue then
      { any small number does, as the bytecode writes the element }
      Value := Smi(0);
    FixedArray(Elements).Items[I] := Value;
  end;
  Result := THandles.Add(NewStruct(TInstanceType.ARRAY_BOILERPLATE_DESCRIPTION));
  PStruct(At(Result)).Fields[0] := Smi(Ord(Node.BoilerplateDescriptorKind));
  PStruct(At(Result)).Fields[1] := Elements;
end;

{ two lists with the members of a class: one for the class itself and one for its prototype }
function TCompilation.ClassBoilerplate(Node: TClassLiteral): TTagged;
var
  I, Argument, Kind: LongInt;
  Counts: array[Boolean] of LongInt;
  Lists: array[Boolean] of TTagged;
  Prop: TClassLiteralProperty;
  Name: TTagged;
  Items: PTagged;
begin
  { first they are counted, so that the lists have the right length }
  Counts[False] := 0;
  Counts[True] := 0;
  for I := 0 to Node.PublicMembers.Count - 1 do
    { fields are made by a function of their own, for each object }
    if Node.PublicMembers[I].Kind <> TClassLiteralPropertyKind.FIELD then
      Inc(Counts[Node.PublicMembers[I].IsStatic], kMemberSize);
  Lists[False] := THandles.Add(NewFixedArray(Counts[False]));
  Lists[True] := THandles.Add(NewFixedArray(Counts[True]));
  Counts[False] := 0;
  Counts[True] := 0;
  { arguments 0 to 2 of DefineClass are the description, the constructor and what it extends }
  Argument := 3;
  for I := 0 to Node.PublicMembers.Count - 1 do
  begin
    Prop := Node.PublicMembers[I];
    Kind := 0;
    { the calculated name is an argument, and the function is the next one }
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
  { static ones first, and then where the text of the class is }
  PStruct(At(Result)).Fields[0] := Lists[True];
  PStruct(At(Result)).Fields[1] := Lists[False];
  PStruct(At(Result)).Fields[2] := Smi(Node.Position);
  PStruct(At(Result)).Fields[3] := Smi(Node.EndPosition);
end;

{ the strings of a template, as they were written and as they are meant }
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
    { an escape sequence that is wrong gives undefined, which is allowed with a function in front }
    if Node.CookedStrings[I] <> nil then
      FixedArray(Cooked).Items[I] := StringOf(Node.CookedStrings[I]);
  end;
  Result := THandles.Add(NewStruct(TInstanceType.TEMPLATE_OBJECT_DESCRIPTION));
  PStruct(At(Result)).Fields[0] := Raw;
  PStruct(At(Result)).Fields[1] := Cooked;
end;

{ what a script or module declares, for DeclareGlobals and DeclareModuleExports }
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

{ F.prototype.x = ... several times: names and values in turns }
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
    { functions and simple constants, nothing else gets here }
    if Node.Items[I].Value.IsFunctionLiteral then
      Items[1] := SharedFor(TFunctionLiteral(Node.Items[I].Value))
    else
      Items[1] := LiteralValue(TLiteral(Node.Items[I].Value));
  end;
end;

{ the generator only remembers what a constant is. This makes the value }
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
    { all empty literals of an object have the same description }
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

{ makes the function that can run out of what the generator wrote }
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
  { an eval in it needs the scope from which it is called }
  for I := 0 to Generator.EvalCalls.Count - 1 do
    FixedArray(PScript(At(Script)).SharedFunctions).Items[Generator.EvalCalls[I].ScopeInfoIndex] :=
      ScopeInfoFor(Generator.EvalCalls[I].Scope);
  { constants first, as the bytecode has their numbers }
  Generator.Constants.CopyTo(Constants);
  Values := THandles.Add(NewFixedArray(Constants.Count));
  for I := 0 to Constants.Count - 1 do
    FixedArray(Values).Items[I] := ConstantValue(Constants[I]);

  { the bytecode itself is behind the header of the object }
  Count := Generator.Writer.Bytes.Count;
  Code := THandles.Add(AllocateRaw(Maps[TInstanceType.BYTECODE_ARRAY], PtrUInt(@PBytecodeArray(nil).Bytes) + Count));
  B := At(Code);
  B.Length := Count;
  B.Heat := 0;
  B.Machine := 0;
  B.Round := 0;
  B.QuickCall := 0;
  Move(Generator.Writer.Bytes.At(0)^, B.Bytes[0], Count);
  B.Constants := Values;
  B.RegisterCount := Generator.RegisterCount;
  { with the receiver }
  B.ParameterCount := Literal.Scope.ParameterCount + 1;
  B.NewTargetOrGenerator := kNoNewTargetRegister;
  { a register that gets new.target or the generator when the function is called }
  if Generator.NewTargetOrGenerator <> kInvalidRegister then
    B.NewTargetOrGenerator := Generator.NewTargetOrGenerator;
  B.Handlers := EmptyByteArray;
  B.Positions := EmptyByteArray;
  { the table of try blocks }
  Count := 0;
  for I := 0 to Generator.Writer.Handlers.Count - 1 do
    { some were in code that nobody can reach }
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
  { which place in the text each bytecode is from, for messages and stack traces }
  Count := Generator.Writer.Positions.Count;
  if Count > 0 then
  begin
    B.Positions := NewByteArray(Count);
    Move(Generator.Writer.Positions.At(0)^, PByteArray(At(B.Positions)).Bytes[0], Count);
  end;

  { how much feedback the function needs: how many closures, and what kind each place is }
  Count := Generator.Spec.Kinds.Count;
  Bytes := NewByteArray(4 + Count);
  PLongInt(@PByteArray(At(Bytes)).Bytes[0])^ := Generator.Spec.Closures.Count;
  for I := 0 to Count - 1 do
    PByteArray(At(Bytes)).Bytes[4 + I] := Ord(Generator.Spec.Kinds[I]);
  P.FeedbackMetadata := Bytes;
  P.ScopeInfo := ScopeInfoFor(Literal.Scope);
  { how many parameters there are, and whether they are simple, was not known to the first reading }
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
  { now nobody will compile it again }
  Include(P.Flags, TSharedFlag.kHasBeenCompiled);
  P.FunctionData := Code;
end;

{ this is a loop and not a recursion, as functions may lie deep in each other }
function TCompilation.CompileAll(Literal: TFunctionLiteral): Boolean;
var
  Generator: TBytecodeGenerator;
begin
  Waiting.Clear;
  Waiting.Add(Literal);
  while Waiting.Count > 0 do
  begin
    Literal := Waiting.RemoveLast;
    { it was compiled before }
    if PSharedFunctionInfo(At(SharedFor(Literal))).FunctionData <> 0 then
      Continue;
    { the generator fails only if an expression is nested too deeply }
    Generator := TBytecodeGenerator.Create(Literal, Info.Factory, Info.StackLimit);
    if not Generator.Generate then
      Exit(False);
    Finish(Literal, Generator);
    { those that are called at once are compiled with it. The others wait for their first call }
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
  { this may run within another run, so the zone before it must come back }
  Saved := ActiveZone;
  THandles.Enter;
  THandles.Add(Script);
  THandles.Add(Shared_);
  ActiveZone := Info.Zone;
  C.Script := Script;
  C.Info := Info;
  Info.StackLimit := StackLimitAddress;
  { an eval or a function that is compiled later sees the variables around it }
  if ScopeInfo <> 0 then
    Info.OuterScopeInfo := TTaggedScopeInfo.Create(ScopeInfo, Info.Factory);
  Parser := TParser.Create(SourceOf(Script), Info);
  { a whole script, or one function of it }
  if Shared_ = 0 then
    Parser.ParseProgram
  else
  begin
    P := At(Shared_);
    Parser.ParseFunctionAlone(P.StartPosition, P.EndPosition, P.LiteralId, ToUnicodeString(P.Name));
  end;
  { the parser found an error. It is remembered here, since the zone goes away }
  if Info.Literal = nil then
  begin
    { without a message there was no room left on the stack }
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
      { the list is made only now, since the parser has counted the functions }
      PScript(At(Script)).SharedFunctions := NewFixedArray(Info.MaxInfoId + 1);
      { from comments such as //# sourceURL= }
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
  { all is on the heap now, and nothing here is needed any more }
  Parser.Free;
  Info.Free;
  ActiveZone := Saved;
  THandles.Leave;
end;

{ now it can be thrown, as nothing has to be given back any more }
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
  { for stack traces, and to know which text the parser has }
  P.Id := Smi(ScriptCount);
  P.SharedFunctions := EmptyFixedArray;
  P.SourceUrl := UndefinedValue;
  P.SourceMappingUrl := UndefinedValue;
  P.HostDefinedOptions := UndefinedValue;
  P.Flags := Smi(Flags);
end;

{ a script or a module as a whole }
function CompileScript(Script: TTagged): TTagged;
var
  Info: TParseInfo;
  Failure: TFailure;
begin
  CheckStack;
  Info := TParseInfo.Create;
  Info.IsModule := SmiValue(PScript(At(Script)).Flags) and kScriptIsModule <> 0;
  { as the tests of the standard want it }
  if AllIsStrict then
    Info.LanguageMode := TLanguageMode.kStrict;
  Info.AllowNativesSyntax := AllowNativesSyntax;
  Result := Compile(Script, 0, 0, Info, Failure);
  if Result = 0 then
    ThrowFailure(Script, Failure);
end;

{ for eval, and for new Function, whose text was put together before }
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
    { only there is it known where the parameters end }
    Flags := Flags or kScriptIsFunctionConstructor;
  Script := NewScript(Source, UndefinedValue, Flags);
  { stack traces say from where the eval was called }
  if (Shared_ <> 0) and (PSharedFunctionInfo(At(Shared_)).Script <> 0) then
  begin
    PScript(At(Script)).EvalFromShared := Shared_;
    PScript(At(Script)).EvalFromPosition := Smi(Position);
  end
  { called from a function that is no script, as with setTimeout: the nearest script is taken }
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
    { import() in the text goes to the same page as in the script around it }
    if PSharedFunctionInfo(At(Shared_)).Script <> 0 then
      PScript(At(Script)).HostDefinedOptions :=
        PScript(At(PSharedFunctionInfo(At(Shared_)).Script)).HostDefinedOptions;
  end;
  Info := TParseInfo.Create;
  Info.IsEval := True;
  Info.LanguageMode := LanguageMode;
  Info.EvalFromPosition := Position;
  Info.ParametersEndPosition := ParametersEndPosition;
  { a text for new Function that closes it and goes on is an error }
  Info.OnlySingleFunctionLiteral := ParametersEndPosition >= 0;
  Info.AllowNativesSyntax := AllowNativesSyntax;
  Result := Compile(Script, 0, ScopeInfo, Info, Failure);
  if Result = 0 then
    ThrowFailure(Script, Failure);
  { what it declares can be deleted, unlike in a script }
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

{ the first call of a function gets here }
procedure CompileShared(V: TTagged);
var
  P: PSharedFunctionInfo;
  Failure: TFailure;
begin
  P := At(V);
  { another closure of it was called before }
  if P.FunctionData <> 0 then
    Exit;
  CheckStack;
  if Compile(P.Script, V, P.OuterScopeInfo, InfoForShared(V), Failure) = 0 then
    ThrowFailure(P.Script, Failure);
end;

{ the bytecode does not say what the text was, so an error reads it again. That is slow, but happens rarely }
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
  { a builtin function has no text, and a message is not worth a second overflow }
  if (P.Script = 0) or IsStackLow then
    Exit(False);
  Saved := ActiveZone;
  Info := InfoForShared(V);
  ActiveZone := Info.Zone;
  Info.StackLimit := StackLimitAddress;
  if P.OuterScopeInfo <> 0 then
    Info.OuterScopeInfo := TTaggedScopeInfo.Create(P.OuterScopeInfo, Info.Factory);
  Parser := TParser.Create(SourceOf(P.Script), Info);
  { a function alone is read with the scopes that are on the heap }
  Info.IsReparse := not (TSharedFlag.kIsToplevel in P.Flags);
  if TSharedFlag.kIsToplevel in P.Flags then
  begin
    Info.IsEval := TSharedFlag.kIsEval in P.Flags;
    Info.IsModule := SmiValue(PScript(At(P.Script)).Flags) and kScriptIsModule <> 0;
    Parser.ParseProgram;
  end
  { only the text of this function }
  else
    Parser.ParseFunctionAlone(P.StartPosition, P.EndPosition, P.LiteralId, ToUnicodeString(P.Name));
  Result := Info.Literal <> nil;
  { the printer writes the expression that is at the position }
  if Result then
  begin
    Printer := TCallPrinter.Create(IsAboutSpread);
    Site.Text := StringFromUnicode(Printer.PrintAt(Info.Literal, Position));
    Site.Hint := Printer.Hint;
    if Printer.SpreadArgument <> nil then
      Site.ErrorPosition := Printer.SpreadArgument.Position;
    { the value was taken apart: then the message is about that }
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
  { this gives back the zone, too, and all nodes with it }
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

{ all closures that come from the same place share their feedback through the cell }
function EnsureFeedback(Function_: TTagged): PFixedArray;
var
  Cell, Vector, Cells: TTagged;
  Metadata: PByteArray;
  Count, I: LongInt;
begin
  Cell := JSFunction(Function_).FeedbackCell;
  if Cell = 0 then
  { a function that is not from bytecode gets a cell of its own }
  begin
    Cell := NewStruct(TInstanceType.FEEDBACK_CELL);
    JSFunction(Function_).FeedbackCell := Cell;
  end;
  Vector := PFeedbackCell(At(Cell)).Value;
  { it ran before }
  if Vector <> 0 then
    Exit(FixedArray(Vector));
  Metadata := At(PSharedFunctionInfo(At(JSFunction(Function_).Shared)).FeedbackMetadata);
  Count := PLongInt(@Metadata.Bytes[0])^;
  { the first item has the cells for the functions within it }
  Cells := EmptyFixedArray;
  if Count > 0 then
  begin
    Cells := NewFixedArrayOf(Count, 0);
    for I := 0 to Count - 1 do
      FixedArray(Cells).Items[I] := NewStruct(TInstanceType.FEEDBACK_CELL);
  end;
  { the header had 4 bytes: they do not count, but the first item does }
  Vector := NewFixedArrayOf(Metadata.Length - 3, 0, TInstanceType.FEEDBACK_VECTOR);
  Result := FixedArray(Vector);
  Result.Items[0] := Cells;
  PFeedbackCell(At(Cell)).Value := Vector;
end;

{ also for builtin functions: Data is their number then }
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

{ the map says which properties a function has: only some have prototype, and strict ones have no caller }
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

{ each closure is an object of its own, though they share all else }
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
  { the prototype is only made when somebody asks for it }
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
