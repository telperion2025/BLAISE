{ bytecode_array_writer_unittest - after Chromium 150's
  v8/test/unittests/interpreter/bytecode-array-writer-unittest.cc. Copyright 2015 the V8 project authors. FarJump is
  written for BLAISE. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit bytecode_array_writer_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, v8.bytecode_array_writer, v8.bytecodes, v8.zone;

const
  kNone = -1;

var
  Zone: TZone;
  Constants: TConstantArrayBuilder;
  Writer: TBytecodeArrayWriter;

{ every test has its own writer, and memory that is freed at once }
procedure SetUp;
begin
  Zone := TZone.Create;
  ActiveZone := Zone;
  Constants := TConstantArrayBuilder.Create;
  Writer := TBytecodeArrayWriter.Create(Constants);
end;

procedure TearDown;
begin
  ActiveZone := nil;
  Zone.Free;
end;

{ an instruction, with the place in the source if it has one }
function Node(Code: TBytecode; const Operands: array of LongInt; Position: LongInt;
  IsStatement: Boolean): TBytecodeNode;
var
  I: LongInt;
begin
  Result.Init(Code);
  for I := 0 to High(Operands) do
    Result.SetOperand(I, Operands[I]);
  if Position <> kNone then
    if IsStatement then
      Result.SourceInfo.MakeStatement(Position)
    else
      Result.SourceInfo.MakeExpression(Position);
end;

procedure Write(Code: TBytecode; const Operands: array of LongInt; Position: LongInt = kNone;
  IsStatement: Boolean = True);
begin
  Writer.Write(Node(Code, Operands, Position, IsStatement));
end;

{ Others are the operands behind the first one }
procedure WriteJump(Code: TBytecode; ALabel: TBytecodeLabel; const Others: array of LongInt; Position: LongInt = kNone);
var
  Jump: TBytecodeNode;
  I: LongInt;
begin
  Jump := Node(Code, [0], Position, True);
  for I := 0 to High(Others) do
    Jump.SetOperand(I + 1, Others[I]);
  Writer.WriteJump(Jump, ALabel);
end;

function R(Reg: TRegister): LongInt;
begin
  Result := RegisterToOperand(Reg);
end;

{ first the length, and then byte by byte }
procedure ExpectBytes(const Expected: array of LongInt);
var
  I: LongInt;
begin
  EXPECT_EQ(Length(Expected), Writer.Bytes.Count);
  for I := 0 to Writer.Bytes.Count - 1 do
    if I <= High(Expected) then
      EXPECT_EQ(Byte(Expected[I]), Writer.Bytes[I]);
end;

{ "offset position mark", one behind the other }
procedure ExpectPositions(const Expected: string);
const
  kMarks: array[Boolean] of string = ('E', 'S');
var
  Position: TSourcePositionIterator;
  Text: string;
begin
  Text := '';
  Position.Init(PByte(Writer.Positions.At(0)), Writer.Positions.Count);
  while not Position.IsDone do
  begin
    Text := Text + Format('%d %d %s, ', [Position.CodeOffset, Position.Position, kMarks[Position.IsStatement]]);
    Position.Advance;
  end;
  EXPECT_EQ(Expected, Copy(Text, 1, Length(Text) - 2));
end;

{ a few instructions, one of which needs a wider operand }
procedure SimpleExample;
begin
  SetUp;
  Write(TBytecode.kLdaSmi, [127], 55);
  EXPECT_EQ(2, Writer.Bytes.Count);
  Write(TBytecode.kStar, [R(20)]);
  EXPECT_EQ(4, Writer.Bytes.Count);
  { this register does not fit into one byte }
  Write(TBytecode.kLdar, [R(200)]);
  EXPECT_EQ(8, Writer.Bytes.Count);
  Write(TBytecode.kReturn, [], 70);
  ExpectBytes([Ord(TBytecode.kLdaSmi), 127, Ord(TBytecode.kStar), R(20), Ord(TBytecode.kWide), Ord(TBytecode.kLdar),
    R(200), R(200) shr 8, Ord(TBytecode.kReturn)]);
  ExpectPositions('0 55 S, 8 70 S');
  TearDown;
end;

{ what a for-in loop becomes, with jumps back and forth }
procedure ComplexExample;
var
  LoopHeader: TBytecodeLoopHeader;
  Loop: TBytecodeNode;
  ForIn, End1, End2, End3: TBytecodeLabel;
begin
  SetUp;
  ForIn := TBytecodeLabel.Create;
  End1 := TBytecodeLabel.Create;
  End2 := TBytecodeLabel.Create;
  End3 := TBytecodeLabel.Create;
  { all jumps out of the loop go to the same place }
  Constants.InsertSmi(0);
  Write(TBytecode.kLdaConstant, [0], 42);
  Write(TBytecode.kAdd, [R(1), 1], 42, False);
  { their distances are not known yet }
  WriteJump(TBytecode.kJumpIfUndefined, End1, [], 68);
  WriteJump(TBytecode.kJumpIfNull, End2, []);
  Write(TBytecode.kToObject, [R(3)]);
  Write(TBytecode.kForInPrepare, [R(3), 4]);
  Write(TBytecode.kLdaZero, []);
  Write(TBytecode.kStar, [R(7)]);
  Writer.BindLoopHeader(LoopHeader);
  WriteJump(TBytecode.kJumpIfForInDone, End3, [R(7), R(6)], 63);
  Write(TBytecode.kForInNext, [R(3), R(7), R(4), 1]);
  WriteJump(TBytecode.kJumpIfUndefined, ForIn, []);
  Write(TBytecode.kStar, [R(0)]);
  Write(TBytecode.kLdar, [R(0)]);
  Write(TBytecode.kStar, [R(2)]);
  Write(TBytecode.kReturn, [], 85);
  Writer.BindLabel(ForIn);
  Write(TBytecode.kForInStep, [R(7)]);
  Loop := Node(TBytecode.kJumpLoop, [0, 0, 0], kNone, False);
  Writer.WriteJumpLoop(Loop, LoopHeader);
  { now they are known, and filled in }
  Writer.BindLabel(End1);
  Writer.BindLabel(End2);
  Writer.BindLabel(End3);
  Write(TBytecode.kLdaUndefined, []);
  Write(TBytecode.kReturn, [], 85);
  ExpectBytes([Ord(TBytecode.kLdaConstant), 0, Ord(TBytecode.kAdd), R(1), 1, Ord(TBytecode.kJumpIfUndefined), 36,
    Ord(TBytecode.kJumpIfNull), 34, Ord(TBytecode.kToObject), R(3), Ord(TBytecode.kForInPrepare), R(3), 4,
    Ord(TBytecode.kLdaZero), Ord(TBytecode.kStar), R(7), Ord(TBytecode.kJumpIfForInDone), 24, R(7), R(6),
    Ord(TBytecode.kForInNext), R(3), R(7), R(4), 1, Ord(TBytecode.kJumpIfUndefined), 9, Ord(TBytecode.kStar), R(0),
    Ord(TBytecode.kLdar), R(0), Ord(TBytecode.kStar), R(2), Ord(TBytecode.kReturn), Ord(TBytecode.kForInStep), R(7),
    Ord(TBytecode.kJumpLoop), 20, 0, 0, Ord(TBytecode.kLdaUndefined), Ord(TBytecode.kReturn)]);
  ExpectPositions('0 42 S, 2 42 E, 5 68 S, 17 63 S, 34 85 S, 42 85 S');
  TearDown;
end;

{ a value that is replaced at once need not be loaded }
procedure ElideNoneffectfulBytecodes;
begin
  SetUp;
  { this one is left out }
  Write(TBytecode.kLdaSmi, [127], 55);
  Write(TBytecode.kLdar, [R(20)]);
  Write(TBytecode.kStar, [R(20)]);
  { and this one }
  Write(TBytecode.kLdar, [R(20)]);
  Write(TBytecode.kCreateMappedArguments, []);
  { but not this one, as both have a position }
  Write(TBytecode.kLdaSmi, [127], 60, False);
  Write(TBytecode.kLdar, [R(20)], 70);
  Write(TBytecode.kReturn, [], 75);
  ExpectBytes([Ord(TBytecode.kLdar), R(20), Ord(TBytecode.kStar), R(20), Ord(TBytecode.kCreateMappedArguments),
    Ord(TBytecode.kLdaSmi), 127, Ord(TBytecode.kLdar), R(20), Ord(TBytecode.kReturn)]);
  ExpectPositions('0 55 S, 5 60 E, 7 70 S, 9 75 S');
  TearDown;
end;

{ after a jump or a return nothing is reached until the next label }
procedure DeadcodeElimination;
var
  Jump, Conditional, Return, Throw_, Rethrow: TBytecodeLabel;
begin
  SetUp;
  Jump := TBytecodeLabel.Create;
  Conditional := TBytecodeLabel.Create;
  Return := TBytecodeLabel.Create;
  Throw_ := TBytecodeLabel.Create;
  Rethrow := TBytecodeLabel.Create;
  Write(TBytecode.kLdaSmi, [127], 55);
  WriteJump(TBytecode.kJump, Jump, []);
  { these two are never reached }
  Write(TBytecode.kLdaSmi, [127]);
  WriteJump(TBytecode.kJumpIfFalse, Conditional, []);
  Writer.BindLabel(Jump);
  EXPECT_FALSE(Conditional.HasJump, 'a jump that is never reached');
  Write(TBytecode.kLdaSmi, [127], 65);
  WriteJump(TBytecode.kJumpIfFalse, Return, []);
  Write(TBytecode.kReturn, [], 75);
  Write(TBytecode.kLdaSmi, [127], 100);
  Writer.BindLabel(Return);
  WriteJump(TBytecode.kJumpIfFalse, Throw_, []);
  Write(TBytecode.kThrow, []);
  { behind the throw, so it is never reached }
  Write(TBytecode.kLdaSmi, [127]);
  Writer.BindLabel(Throw_);
  WriteJump(TBytecode.kJumpIfFalse, Rethrow, []);
  Write(TBytecode.kReThrow, []);
  Write(TBytecode.kLdaSmi, [127]);
  Writer.BindLabel(Rethrow);
  Write(TBytecode.kReturn, []);
  ExpectBytes([Ord(TBytecode.kLdaSmi), 127, Ord(TBytecode.kJump), 2, Ord(TBytecode.kLdaSmi), 127,
    Ord(TBytecode.kJumpIfFalse), 3, Ord(TBytecode.kReturn), Ord(TBytecode.kJumpIfFalse), 3, Ord(TBytecode.kThrow),
    Ord(TBytecode.kJumpIfFalse), 3, Ord(TBytecode.kReThrow), Ord(TBytecode.kReturn)]);
  ExpectPositions('0 55 S, 4 65 S, 8 75 S');
  TearDown;
end;

{ a distance that needs more than the one byte that was kept free goes to the constants }
procedure FarJump;
var
  Near, Far: TBytecodeLabel;
  I: LongInt;
  List: TZoneList<TConstant>;
begin
  SetUp;
  Near := TBytecodeLabel.Create;
  Far := TBytecodeLabel.Create;
  WriteJump(TBytecode.kJumpIfNull, Far, []);
  WriteJump(TBytecode.kJumpIfNull, Near, []);
  { more than 255 bytes, as each of these takes two }
  for I := 1 to 126 do
    Write(TBytecode.kStar, [R(I mod 16)]);
  { 254 bytes further }
  Writer.BindLabel(Near);
  Write(TBytecode.kStar, [R(1)]);
  Writer.BindLabel(Far);
  Write(TBytecode.kReturn, []);
  { the far one had to change its kind }
  EXPECT_EQ(Ord(TBytecode.kJumpIfNullConstant), Writer.Bytes[0]);
  EXPECT_EQ(0, Writer.Bytes[1]);
  EXPECT_EQ(Ord(TBytecode.kJumpIfNull), Writer.Bytes[2]);
  EXPECT_EQ(254, Writer.Bytes[3]);
  { the distance is the only constant there is }
  Constants.CopyTo(List);
  EXPECT_EQ(1, List.Count);
  EXPECT_EQ(258, List[0].Value);
  TearDown;
end;

procedure RegisterTests;
begin
  TEST('BytecodeArrayWriterUnittest', 'SimpleExample', SimpleExample);
  TEST('BytecodeArrayWriterUnittest', 'ComplexExample', ComplexExample);
  TEST('BytecodeArrayWriterUnittest', 'ElideNoneffectfulBytecodes', ElideNoneffectfulBytecodes);
  TEST('BytecodeArrayWriterUnittest', 'DeadcodeElimination', DeadcodeElimination);
  TEST('BytecodeArrayWriterUnittest', 'FarJump', FarJump);
end;

end.
