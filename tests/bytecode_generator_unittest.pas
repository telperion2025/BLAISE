{ bytecode_generator_unittest - what scripts become as bytecode. What is expected comes from V8 itself, of Chromium
  150: the bytes of all functions in hexadecimal, with names in place of the numbers of runtime functions, and "|" in
  between. tools/bytecode.py compares many more. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit bytecode_generator_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, v8.ast, v8.bytecode_generator, v8.bytecodes, v8.parser, v8.runtime, v8.zone;

{ the bytes of a function, instruction by instruction }
function CodeOf(Generator: TBytecodeGenerator): string;
var
  Offset, Prefix, Next, I: LongInt;
  Code: TBytecode;
  Scale: TOperandScale;
begin
  Result := '';
  Offset := 0;
  while Offset < Generator.Writer.Bytes.Count do
  begin
    Prefix := 0;
    Scale := TOperandScale.kSingle;
    Code := TBytecode(Generator.Writer.Bytes[Offset]);
    { a prefix says that the operands are wider than one byte }
    if Code in [TBytecode.kWide, TBytecode.kExtraWide] then
    begin
      Scale := TOperandScale(1 + Ord(Code = TBytecode.kExtraWide));
      Prefix := 1;
      Code := TBytecode(Generator.Writer.Bytes[Offset + 1]);
    end;
    Next := Offset + Prefix + BytecodeSize(Code, Scale);
    I := Offset;
    while I < Next do
    begin
      Result := Result + LowerCase(IntToHex(Generator.Writer.Bytes[I], 2));
      if (I = Offset + Prefix) and (kBytecodes[Code].Operands[0] = TOperandType.kRuntimeId) then
      begin
        { the name instead of the number, which can change from version to version }
        Result := Result + kRuntimeFunctions[TRuntimeFunctionId(Generator.Writer.Bytes[I + 1] or
          Generator.Writer.Bytes[I + 2] shl 8)].Name;
        Inc(I, 2);
      end;
      Inc(I);
    end;
    Offset := Next;
  end;
end;

{ reads the script and turns all of its functions into bytecode, the outermost first }
procedure Expect(const Script: UnicodeString; const Expected: string);
var
  Info: TParseInfo;
  Parser: TParser;
  Waiting: TZoneList<TFunctionLiteral>;
  Generator: TBytecodeGenerator;
  Code: string;
begin
  Info := TParseInfo.Create;
  { functions are not left for later, as nothing runs here }
  Info.IsEager := True;
  Parser := TParser.Create(Script, Info);
  Parser.ParseProgram;
  Code := '';
  Waiting.Clear;
  if Info.Literal <> nil then
    Waiting.Add(Info.Literal);
  { each function may have others in it, which have to wait }
  while Waiting.Count > 0 do
  begin
    Generator := TBytecodeGenerator.Create(Waiting.RemoveLast, Info.Factory, 0);
    if Generator.Generate then
      Code := Code + '|' + CodeOf(Generator);
    Waiting.AddAll(Generator.EagerFunctions);
  end;
  Parser.Free;
  Info.Free;
  EXPECT_EQ(Expected, Copy(Code, 2, Length(Code)));
end;

{ a loop with a jump back, and a continue that leaves one round out }
procedure Loops;
begin
  Expect(
    '(function(a) { var s = 0; for (var i = 0; i < a.length; i++) { if (a[i]) continue; s += a[i] * 2; } return s; ' +
    '})',
    '8d000000d4b9|0cd40cd33303000079f800a8230bf8350302a60498110bf835030651020542f9041bf9f7d40bf85b08d3972600090bf9b' +
    '9');
end;

{ the last block runs whether there was an error or not, and before the return }
procedure Finally_;
begin
  Expect(
    '(function(f) { try { return f(1, 2); } catch (e) { f(e); } finally { f(); } })',
    '8d000000d4b9|10d21bfff61bfff50d01ce0d02cd6e03f3f200d30d01d49822cf8ff400d010b60bf51cf41902cd6d03f2021df40dffd3d' +
    '49808d30cd410b6d26c03040bf9b0010200980b0bf7b60bf8b80bf8b90eb9');
end;

{ cases with numbers become a table of jumps, with gaps in it }
procedure Switches;
begin
  Expect(
    '(function(a) { switch (a) { case 1: case 2: return 1; case 3: return 2; case 4: case 5: case 6: a++; default: ' +
    'return a; } })',
    '8d000000d4b9|0b0322001b03f8a82b010d000000c0d47cf800a81f010dffffff3fd47bf800a8130bf8550000d478f800a8080bf9b0000' +
    '6010bf8980e0d01b90d02b90b035b011a030b03b9');
end;

{ variables that a function needs after its outer one has ended live in a context }
procedure Closures;
begin
  Expect(
    '(function(a, b) { let c = 1; return () => a + b + c++; })',
    '8d000000d4b9|9000031cf90b0327030b0427021027040d0127048d010002b9|1903d4190242f900d417048101d35b0127040bf842f902' +
    'b9');
end;

{ taking arrays and objects apart, with a value for what is missing }
procedure Destructuring;
begin
  Expect(
    '(function(a) { var [x, y = 2] = a; var {z} = a; return x + y + z; })',
    '8d000000d4b9|c1030002cf33f40004d012ce10cb1b03f61bffef0bf3a52111ce68f5f40ac9ae0770ThrowIteratorResultNotAnObjec' +
    'tee0133ee0108a50d33ee0206c912ce0bee98030ed40bf3a52111ce68f5f40cc9ae0770ThrowIteratorResultNotAnObjectee0133ee0' +
    '108a50d33ee0206c912ce0beeac040d02d30dffcccd9808cc0ccd10b6cb0bf3a5231bffed33f4030ead1ac768ecf410ae13c670ThrowIt' +
    'eratorResultNotAnObjecteb01980bc80c1ef2a7050bedb80c1ef2a8080bf0b60bf1b833030412d20bf842f914d10bf742f615b9');
end;

{ arrays, objects, templates and regular expressions that are written in the source }
procedure Literals;
begin
  Expect(
    '(function() { return [1, 2, [3], {a: 1, "b": `${this}x`}, /r/g]; })',
    '8d000000d4b9|86000004d40d03d389010129d20b0283d1130242f6023bf703030bf73ef9f8050d04d385040701003ef9f8050bf9b9');
end;

{ a function that can stop and go on, with another one within it }
procedure Generators;
begin
  Expect(
    '(function*(a) { yield a; yield* a; })',
    '8d000000d4b9|bef900031bfef81b02f77308f802d4bff9f90100c0f9f901d37309f901b00302000bf8b70bf8b912d21b03f8730ef802b' +
    'ff9f90101c0f9f901d37309f901b00502000bf8b70bf8b9c1030002d133f60704cf0ed00cd20bf7b008020169f4f6f506983b33f60a08a' +
    'd0ace69f3f6f50a982d0bf5b933f60b0cad0ace69f3f6f50e981c33f60a10ad11ce68f3f6129802ae08ce70ThrowIteratorResultNotA' +
    'nObjectf30170ThrowThrowMethodMissingf900d3ae0770ThrowIteratorResultNotAnObjectf80133f80c14a5170bf8bff9f90602c0' +
    'f9f906d07309f901d29765001633f80d17d10d011ef7a8050bf6b90eb9');
end;

{ waiting for each value of a list, and what happens when one fails }
procedure Async;
begin
  Expect(
    '(async function(a) { for (const x of a) await x?.y ?? 1; })',
    '8d000000d4b9|bef900011bfef51b02f47301f502d41bfff5c1030002ce33f30104cf12cc10c91bffed11cc68f4f306cdae0770ThrowIt' +
    'eratorResultNotAnObjectf20133f20208a54833f2030acd12cc1bf2f81bf8f60bf21bf2ecad0833ec040c98030ec61bf9ec7300ec02b' +
    'ff9f90d00c0f9f90dc77309f901c60c1eeba7050becb80becad0498040d019756000e0dffcacb9808ca0ccb10b6c90bf1a5231bffec33f' +
    '3050fad1ac668ebf311ae13c570ThrowIteratorResultNotAnObjectea01980bc70c1ef0a7050becb80c1ef0a8080beeb60befb80ece1' +
    'bf9f47303f402b9ce10b61bf9f47302f402b9');
end;

{ a class with a parent, a private field and a getter }
procedure Classes;
begin
  Expect(
    '(function(B) { return class A extends B { #p = 1; constructor() { super(); this.q = 2; } get p() { return this' +
    '.#p; } }; })',
    '8d000000d4b9|8e001cf91302d21302d270CreatePrivateNameSymbolf70127028d030002d31301d28d040102cf1bf8f61b03f570Defi' +
    'neClassf7048d0502023af806001df90bf6b9|1902d40d013d02f900000eb9|1902350200b9|1bfef865f8f9f30bf31bf8f61bf9f41bf2' +
    'f5a70cbdf50bf474f5f90000d00b02bc1bf50233f60002ab0ace68f3f5041bf5f40d023a0201060b02bbb9');
end;

procedure RegisterTests;
begin
  TEST('BytecodeGeneratorTest', 'Loops', Loops);
  TEST('BytecodeGeneratorTest', 'Finally', Finally_);
  TEST('BytecodeGeneratorTest', 'Switches', Switches);
  TEST('BytecodeGeneratorTest', 'Closures', Closures);
  TEST('BytecodeGeneratorTest', 'Destructuring', Destructuring);
  TEST('BytecodeGeneratorTest', 'Literals', Literals);
  TEST('BytecodeGeneratorTest', 'Generators', Generators);
  TEST('BytecodeGeneratorTest', 'Async', Async);
  TEST('BytecodeGeneratorTest', 'Classes', Classes);
end;

end.
