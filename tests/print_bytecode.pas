{ print_bytecode - compiles scripts and writes their bytecode, to be compared with V8's by tools/bytecode.py:
    print_bytecode FILE...
  FILE is a module if its name ends in .mjs. After a line with "# " and the name come the functions, in the order in
  which V8 compiles them when it leaves none for later:
    function NAME
    length N, parameters N, registers N
    then for each bytecode its position in the script, if it has one, its offset, its bytes and its name
    constants N, and one in each line
    handlers N, and one in each line
    positions N, the bytes that they take
  or else a line with "error". Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
program print_bytecode;

{$mode delphi}{$H+}{$scopedenums on}

uses
  SysUtils, TypInfo, base.strings.utf_string_conversions, blaise.platform, v8.ast, v8.ast_value_factory,
  v8.bytecode_array_writer, v8.bytecode_generator, v8.bytecodes, v8.conversions, v8.elements_kind, v8.globals,
  v8.parser, v8.runtime, v8.zone;

const
  { how deep the compiler may go before it gives up }
  kStackSize = 4 shl 20;
  { longer texts V8 does not write, only their length }
  kMaxShortPrintLength = 1024;

var
  StackLimit: PtrUInt;

{ as V8 does, but for those with characters above 255, which it does not write as they are }
function Quoted(const Text: UnicodeString): string;
var
  C: WideChar;
begin
  Result := '';
  for C in Text do
    if Ord(C) > 255 then
      Exit('...');
  for C in Text do
    case C of
      #10: Result := Result + '\n';
      #13: Result := Result + '\r';
      '\': Result := Result + '\\';
      ' '..'[', ']'..'~': Result := Result + AnsiChar(C);
    else
      Result := Result + '\x' + LowerCase(IntToHex(Ord(C), 2));
    end;
end;

function StringText(const Text: UnicodeString): string;
begin
  Result := Format('<String[%d]>', [Length(Text)]);
  if Length(Text) <= kMaxShortPrintLength then
    Result := Result + ' ' + Quoted(Text);
end;

{ with a space in front }
function NameText(Name: TAstConsString): string;
begin
  Result := '';
  if (Name <> nil) and not Name.IsEmpty then
    Result := ' ' + UTF16ToUTF8(Name.Text);
end;

{ V8 has a flat list of these, with one, two or three entries for each name }
function DeclarationsText(Declarations: TTopLevelDeclarations): string;
var
  I, Count: LongInt;
begin
  Count := 0;
  for I := 0 to Declarations.Items.Count - 1 do
  begin
    Inc(Count);
    if Declarations.Items[I].FunctionLiteral <> nil then
      Inc(Count, 1 + Ord(Declarations.Items[I].ModuleIndex <> 0));
  end;
  Result := Format('<FixedArray[%d]>', [Count]);
end;

{ only the properties up to the first computed name are known beforehand, and each needs two places }
function ObjectText(Literal: TObjectLiteral): string;
var
  I, Count: LongInt;
begin
  Count := 0;
  for I := 0 to Literal.Properties.Count - 1 do
  begin
    if Literal.Properties[I].IsPrototype then
      Continue;
    if Literal.Properties[I].IsComputedName then
      Break;
    Inc(Count, Ord(Literal.Properties[I].IsFirstInstanceOfKey));
  end;
  Result := Format('<ObjectBoilerplateDescription[%d]>', [2 * Count]);
end;

{ the values up to the first spread are known beforehand }
function ArrayText(Literal: TArrayLiteral): string;
var
  Count: LongInt;
  Kind: TElementsKind;
begin
  Count := Literal.Values.Count;
  if Literal.FirstSpreadIndex >= 0 then
    Count := Literal.FirstSpreadIndex;
  Kind := Literal.BoilerplateDescriptorKind;
  Result := '<FixedArray[%d]>';
  if IsDoubleElementsKind(Kind) and (Count > 0) then
    Result := '<FixedDoubleArray[%d]>';
  Result := Format('<ArrayBoilerplateDescription %s, ' + Result + '>',
    [GetEnumName(TypeInfo(TElementsKind), Ord(Kind)), Count]);
end;

{ the constants as V8 prints them, but without addresses, which differ each time }
function ConstantText(const Constant: TConstant): string;
begin
  case Constant.Kind of
    TConstantKind.kSmi, TConstantKind.kJumpTableSmi: Result := IntToStr(Constant.Value);
    TConstantKind.kHeapNumber: Result := '<HeapNumber ' + IntToHex(PQWord(@Constant.Number)^, 16) + '>';
    TConstantKind.kRawString: Result := StringText(TAstRawString(Constant.Node).Text);
    TConstantKind.kConsString: Result := StringText(TAstConsString(Constant.Node).Text);
    TConstantKind.kBigInt:
      Result := '<BigInt ' + UTF16ToUTF8(BigIntLiteralToDecimal(TLiteral(Constant.Node).AsRawString.Text)) + '>';
    TConstantKind.kScope:
      Result := '<ScopeInfo ' + GetEnumName(TypeInfo(TScopeType), Ord(TScope(Constant.Node).ScopeType)) + '>';
    TConstantKind.kFunction:
      { V8 has the name that it guesses only once the function is compiled }
      Result := '<SharedFunctionInfo' + NameText(TFunctionLiteral(Constant.Node).RawName) + '>';
    TConstantKind.kObjectBoilerplate: Result := ObjectText(TObjectLiteral(Constant.Node));
    TConstantKind.kArrayBoilerplate: Result := ArrayText(TArrayLiteral(Constant.Node));
    TConstantKind.kClassBoilerplate: Result := '<ClassBoilerplate>';
    TConstantKind.kTemplateObject: Result := '<TemplateObjectDescription>';
    TConstantKind.kDeclarations: Result := DeclarationsText(TTopLevelDeclarations(Constant.Node));
    TConstantKind.kPrototypeAssignments:
      Result := Format('<ObjectBoilerplateDescription[%d]>', [2 * TPrototypeAssignments(Constant.Node).Items.Count]);
    TConstantKind.kEmptyObjectBoilerplate: Result := '<ObjectBoilerplateDescription[0]>';
    TConstantKind.kHole: Result := '<the_hole_value>';
    TConstantKind.kNaN: Result := '<HeapNumber nan>';
    TConstantKind.kAsyncIteratorSymbol: Result := '<Symbol: Symbol.asyncIterator>';
    TConstantKind.kIteratorSymbol: Result := '<Symbol: Symbol.iterator>';
    TConstantKind.kClassFieldsSymbol: Result := '<Symbol: (class_fields_symbol)>';
  else
    Result := '<' + Copy(GetEnumName(TypeInfo(TConstantKind), Ord(Constant.Kind)), 2, 100) + '>';
  end;
end;

{ each line has the place in the script, the offset, the bytes and the name }
procedure PrintCode(const Bytes: TZoneList<Byte>; const Positions: TZoneList<Byte>);
const
  { e for an expression and s for a statement; large if the debugger can stop there }
  kMarks: array[Boolean, Boolean] of string = (('e', 'E'), ('s', 'S'));
var
  Position: TSourcePositionIterator;
  Offset, Next, Prefix, I: LongInt;
  Code: TBytecode;
  Scale: TOperandScale;
  Line: string;
begin
  if Positions.Count = 0 then
    Position.Init(nil, 0)
  else
    Position.Init(PByte(Positions.At(0)), Positions.Count);
  { the place of the function itself belongs to no bytecode }
  if not Position.IsDone and (Position.CodeOffset = kFunctionEntryOffset) then
    Position.Advance;
  Offset := 0;
  while Offset < Bytes.Count do
  begin
    Line := '';
    if not Position.IsDone and (Position.CodeOffset = Offset) then
    begin
      Line := Format('%d %s> ', [Position.Position, kMarks[Position.IsStatement, Position.IsBreakable]]);
      Position.Advance;
    end;
    Line := Line + Format('@ %d :', [Offset]);
    Prefix := 0;
    Scale := TOperandScale.kSingle;
    Code := TBytecode(Bytes[Offset]);
    { a prefix makes the numbers behind it twice or four times as wide }
    if Code in [TBytecode.kWide, TBytecode.kExtraWide] then
    begin
      Scale := TOperandScale(1 + Ord(Code = TBytecode.kExtraWide));
      Prefix := 1;
      Code := TBytecode(Bytes[Offset + 1]);
    end;
    Next := Offset + Prefix + BytecodeSize(Code, Scale);
    for I := Offset to Next - 1 do
      Line := Line + ' ' + LowerCase(IntToHex(Bytes[I], 2));
    Line := Line + ' ' + kBytecodes[Code].Name;
    { the numbers of these are not those of V8 }
    for I := 0 to OperandCount(Code) - 1 do
      if kBytecodes[Code].Operands[I] = TOperandType.kRuntimeId then
        Line := Line + ' [' + kRuntimeFunctions[TRuntimeFunctionId(PWord(Bytes.At(Offset + Prefix +
          OperandOffset(Code, I, Scale)))^)].Name + ']';
    WriteLn(Line);
    Offset := Next;
  end;
end;

{ V8 leaves the parts of names away that have characters above 255 }
function HeaderText(Literal: TFunctionLiteral): RawByteString;
var
  Name: TAstConsString;
  Part: TAstRawString;
  I, J: LongInt;
begin
  Result := '';
  Name := Literal.RawName;
  if (Name = nil) or Name.IsEmpty then
    Name := Literal.InferredName;
  if Name = nil then
    Exit;
  for I := 0 to Name.Parts.Count - 1 do
  begin
    Part := Name.Parts[I];
    if Part.IsOneByte then
      for J := 0 to Part.Length - 1 do
        Result := Result + AnsiChar(Ord(Part.Chars[J]));
  end;
end;

{ the bytecode of one function, then what belongs to it }
procedure PrintFunction(Literal: TFunctionLiteral; Generator: TBytecodeGenerator);
var
  Constants: TZoneList<TConstant>;
  Handler: THandler;
  I, Count: LongInt;
begin
  WriteLn(TrimRight('function ' + HeaderText(Literal)));
  WriteLn(Format('length %d, parameters %d, registers %d', [Generator.Writer.Bytes.Count,
    { V8 counts this as a parameter too }
    Literal.Scope.ParameterCount + 1, Generator.RegisterCount]));
  PrintCode(Generator.Writer.Bytes, Generator.Writer.Positions);
  Generator.Constants.CopyTo(Constants);
  WriteLn('constants ', Constants.Count);
  for I := 0 to Constants.Count - 1 do
    WriteLn(ConstantText(Constants[I]));
  Count := 0;
  for I := 0 to Generator.Writer.Handlers.Count - 1 do
    { some were given up because the code in them can never run }
    Inc(Count, Ord(not Generator.Writer.Handlers[I].IsDropped));
  WriteLn('handlers ', Count);
  for I := 0 to Generator.Writer.Handlers.Count - 1 do
  begin
    Handler := Generator.Writer.Handlers[I];
    if Handler.IsDropped then
      Continue;
    WriteLn(Format('(%d,%d) -> %d (prediction=%d, data=%d)', [Handler.Start, Handler.Stop, Handler.Target,
      Ord(Handler.Prediction), Handler.Context]));
  end;
  WriteLn('positions ', Generator.Writer.Positions.Count);
end;

procedure PrintFile(const Name: string);
var
  Bytes: RawByteString;
  Info: TParseInfo;
  Parser: TParser;
  { functions that were found but not yet compiled }
  Waiting: TZoneList<TFunctionLiteral>;
  Literal: TFunctionLiteral;
  Generator: TBytecodeGenerator;
begin
  WriteLn('# ', Name);
  if not PlatformFile(Name, 64 shl 20, Bytes) then
  begin
    WriteLn('missing');
    Exit;
  end;
  Info := TParseInfo.Create;
  Info.IsModule := ExtractFileExt(Name) = '.mjs';
  Info.AllowNativesSyntax := True;
  Info.IsEager := True;
  Info.StackLimit := StackLimit;
  Parser := TParser.Create(UTF8ToUTF16(Bytes), Info);
  Parser.ParseProgram;
  Waiting.Clear;
  if Info.Literal <> nil then
    Waiting.Add(Info.Literal)
  else
    WriteLn('error');
  while Waiting.Count > 0 do
  begin
    { the last one first, as V8 does }
    Literal := Waiting.RemoveLast;
    Generator := TBytecodeGenerator.Create(Literal, Info.Factory, StackLimit);
    if not Generator.Generate then
    begin
      WriteLn('error');
      Break;
    end;
    PrintFunction(Literal, Generator);
    { the functions within this one }
    Waiting.AddAll(Generator.EagerFunctions);
  end;
  Parser.Free;
  Info.Free;
end;

var
  I: LongInt;
begin
  StackLimit := PtrUInt(Get_Frame) - kStackSize;
  for I := 1 to ParamCount do
    PrintFile(ParamStr(I));
end.
