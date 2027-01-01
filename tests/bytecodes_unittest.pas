{ bytecodes_unittest - after Chromium 150's v8/test/unittests/interpreter/bytecodes-unittest.cc,
  bytecode-operands-unittest.cc and bytecode-source-info-unittest.cc. Copyright 2015 the V8 project authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  Not here: tests of functions that are not there, such as those for breakpoints in bytecode, and those that only
  compare a list of bytecodes with itself. }
unit bytecodes_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, v8.bytecode_array_writer, v8.bytecodes;

{ how a register is written into an instruction and read again }
procedure Registers;
var
  I: LongInt;
begin
  for I := 0 to 127 do
    EXPECT_EQ(I, OperandToRegister(RegisterToOperand(I)));
end;

{ parameters are registers with other numbers }
procedure Parameters;
var
  I: LongInt;
begin
  for I := 0 to 98 do
    EXPECT_EQ(I, ParameterOfRegister(OperandToRegister(RegisterToOperand(RegisterOfParameter(I)))));
end;

{ no parameter may look like a local variable }
procedure RegistersParametersNoOverlap;
var
  Seen: set of Byte;
  I: LongInt;

  procedure Add(Reg: TRegister);
  var
    Operand: Byte;
  begin
    Operand := Byte(RegisterToOperand(Reg));
    EXPECT_FALSE(Operand in Seen, IntToStr(Reg));
    Include(Seen, Operand);
  end;

begin
  Seen := [];
  for I := 0 to 127 do
    Add(I);
  for I := 0 to 99 do
    Add(RegisterOfParameter(I));
end;

{ some operands become wider with the prefix, and others stay as they are }
procedure ScalableAndNonScalable;
var
  Scale: TOperandScale;
  Size: LongInt;
begin
  for Scale := TOperandScale.kSingle to TOperandScale.kQuadruple do
  begin
    { 1, 2 or 4 bytes }
    Size := 1 shl Ord(Scale);
    EXPECT_EQ(1 + 2 + 2 * Size, BytecodeSize(TBytecode.kCallRuntime, Scale));
    EXPECT_EQ(1 + 2 * Size + 1, BytecodeSize(TBytecode.kCreateObjectLiteral, Scale));
    EXPECT_EQ(1 + 2 * Size, BytecodeSize(TBytecode.kTestIn, Scale));
  end;
end;

{ how many bytes a number with a sign needs, at the limits of each width }
procedure ScaleForSignedOperand;

  procedure Expect(Scale: TOperandScale; Value: LongInt);
  begin
    EXPECT_TRUE(ScaleForSigned(Value) = Scale, IntToStr(Value));
  end;

begin
  Expect(TOperandScale.kSingle, 0);
  Expect(TOperandScale.kSingle, 127);
  Expect(TOperandScale.kSingle, -128);
  Expect(TOperandScale.kDouble, 128);
  Expect(TOperandScale.kDouble, -129);
  Expect(TOperandScale.kDouble, 32767);
  Expect(TOperandScale.kDouble, -32768);
  Expect(TOperandScale.kQuadruple, 32768);
  Expect(TOperandScale.kQuadruple, -32769);
  Expect(TOperandScale.kQuadruple, High(LongInt));
  Expect(TOperandScale.kQuadruple, Low(LongInt));
end;

{ the same without a sign }
procedure ScaleForUnsignedOperands;

  procedure Expect(Scale: TOperandScale; Value: LongWord);
  begin
    EXPECT_TRUE(ScaleForUnsigned(Value) = Scale, IntToStr(Value));
  end;

begin
  Expect(TOperandScale.kSingle, 0);
  Expect(TOperandScale.kSingle, 255);
  Expect(TOperandScale.kDouble, 256);
  Expect(TOperandScale.kDouble, 65535);
  Expect(TOperandScale.kQuadruple, 65536);
  Expect(TOperandScale.kQuadruple, High(LongWord));
end;

{ what kinds of jumps there are }
procedure Jumps;
begin
  EXPECT_TRUE(IsJump(TBytecode.kJump), 'Jump');
  EXPECT_TRUE(IsJump(TBytecode.kJumpLoop), 'JumpLoop');
  EXPECT_TRUE(IsJump(TBytecode.kJumpIfForInDoneConstant), 'JumpIfForInDoneConstant');
  EXPECT_FALSE(IsJump(TBytecode.kSwitchOnSmiNoFeedback), 'SwitchOnSmiNoFeedback');
  EXPECT_TRUE(IsForwardJump(TBytecode.kJump), 'Jump');
  EXPECT_FALSE(IsForwardJump(TBytecode.kJumpLoop), 'JumpLoop');
  EXPECT_TRUE(IsJumpImmediate(TBytecode.kJumpIfTrue), 'JumpIfTrue');
  EXPECT_FALSE(IsJumpImmediate(TBytecode.kJumpIfTrueConstant), 'JumpIfTrueConstant');
  EXPECT_TRUE(IsJumpIfToBoolean(TBytecode.kJumpIfToBooleanFalse), 'JumpIfToBooleanFalse');
  EXPECT_FALSE(IsJumpIfToBoolean(TBytecode.kJumpIfFalse), 'JumpIfFalse');
  { if the distance is too large, it is among the constants }
  EXPECT_TRUE(JumpWithConstant(TBytecode.kJumpIfNull) = TBytecode.kJumpIfNullConstant, 'with constant');
end;

{ which instructions read or change the accumulator }
procedure SampleBytecodes;

  procedure Expect(Code: TBytecode; Uses_: TRegisterUses);
  begin
    EXPECT_TRUE(kBytecodes[Code].Use = Uses_, kBytecodes[Code].Name);
  end;

begin
  Expect(TBytecode.kStar, [TRegisterUse.kRead]);
  Expect(TBytecode.kLdar, [TRegisterUse.kWrite]);
  Expect(TBytecode.kAdd, [TRegisterUse.kRead, TRegisterUse.kWrite]);
end;

{ which operands grow with the prefix, and whether they have a sign }
procedure ScalableOperands;
begin
  EXPECT_TRUE(IsScalableSigned(TOperandType.kImm), 'Imm');
  EXPECT_TRUE(IsScalableSigned(TOperandType.kReg), 'Reg');
  EXPECT_TRUE(IsScalableSigned(TOperandType.kRegInOut), 'RegInOut');
  EXPECT_FALSE(IsScalableSigned(TOperandType.kUImm), 'UImm');
  EXPECT_TRUE(IsScalableUnsigned(TOperandType.kConstantPoolIndex), 'ConstantPoolIndex');
  EXPECT_TRUE(IsScalableUnsigned(TOperandType.kRegCount), 'RegCount');
  EXPECT_FALSE(IsScalableUnsigned(TOperandType.kFlag8), 'Flag8');
  EXPECT_FALSE(IsScalableUnsigned(TOperandType.kImm), 'Imm');
end;

{ the place in the source that belongs to an instruction }
procedure SourceInfo;
var
  X: TBytecodeSourceInfo;
begin
  X.MakeStatement(0);
  EXPECT_EQ(0, X.Position);
  EXPECT_TRUE(X.IsStatement and X.IsValid, 'a statement');
  X.Invalidate;
  EXPECT_FALSE(X.IsStatement or X.IsValid, 'nothing');
  { the later one replaces the earlier }
  X.MakeStatement(1);
  X.MakeStatement(2);
  EXPECT_EQ(2, X.Position);
  X.Invalidate;
  X.MakeExpression(3);
  EXPECT_EQ(3, X.Position);
  EXPECT_FALSE(X.IsStatement, 'an expression');
  X.MakeStatement(3);
  EXPECT_TRUE(X.IsStatement, 'a statement again');
end;

procedure RegisterTests;
begin
  TEST('OperandConversion', 'Registers', Registers);
  TEST('OperandConversion', 'Parameters', Parameters);
  TEST('OperandConversion', 'RegistersParametersNoOverlap', RegistersParametersNoOverlap);
  TEST('OperandScaling', 'ScalableAndNonScalable', ScalableAndNonScalable);
  TEST('Bytecodes', 'ScaleForSignedOperand', ScaleForSignedOperand);
  TEST('Bytecodes', 'ScaleForUnsignedOperands', ScaleForUnsignedOperands);
  TEST('Bytecodes', 'Jumps', Jumps);
  TEST('ImplicitRegisterUse', 'SampleBytecodes', SampleBytecodes);
  TEST('BytecodeOperandsTest', 'ScalableOperands', ScalableOperands);
  TEST('BytecodeSourceInfo', 'Operations', SourceInfo);
end;

end.
