{ bytecode_register_optimizer_unittest - after Chromium 150's
  v8/test/unittests/interpreter/bytecode-register-optimizer-unittest.cc and bytecode-register-allocator-unittest.cc.
  Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt. }
unit bytecode_register_optimizer_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, v8.bytecode_register_optimizer, v8.bytecodes, v8.zone;

type
  { writes down in words what would be sent }
  TWriter = class(TRegisterTransferWriter)
  public
    procedure EmitLdar(Input: TRegister); override;
    procedure EmitStar(Output: TRegister); override;
    procedure EmitMov(Input, Output: TRegister); override;
  end;

var
  Zone: TZone;
  Allocator: TBytecodeRegisterAllocator;
  Optimizer: TBytecodeRegisterOptimizer;
  Output: string;

procedure TWriter.EmitLdar(Input: TRegister);
begin
  Output := Output + 'Ldar ' + RegisterName(Input) + ';';
end;

procedure TWriter.EmitStar(Output: TRegister);
begin
  bytecode_register_optimizer_unittest.Output := bytecode_register_optimizer_unittest.Output + 'Star ' +
    RegisterName(Output) + ';';
end;

procedure TWriter.EmitMov(Input, Output: TRegister);
begin
  bytecode_register_optimizer_unittest.Output := bytecode_register_optimizer_unittest.Output + 'Mov ' +
    RegisterName(Input) + ' ' + RegisterName(Output) + ';';
end;

{ each test has its own memory, and a function with so many parameters and locals }
procedure SetUp(ParameterCount, LocalCount: LongInt);
begin
  Zone := TZone.Create;
  ActiveZone := Zone;
  Output := '';
  Allocator := TBytecodeRegisterAllocator.Create(LocalCount);
  Optimizer := TBytecodeRegisterOptimizer.Create(Allocator, LocalCount, ParameterCount, TWriter.Create);
end;

procedure TearDown;
begin
  ActiveZone := nil;
  Zone.Free;
end;

{ a value that is put into a temporary is not written before it has to be }
procedure TemporaryMaterializedForFlush;
begin
  SetUp(1, 1);
  Optimizer.DoStar(Allocator.NewRegister);
  EXPECT_EQ('', Output);
  { from here on everything has to be where it belongs }
  Optimizer.Flush;
  EXPECT_EQ('Star r1;', Output);
  TearDown;
end;

{ at a jump nobody knows what comes next, so it is written }
procedure TemporaryMaterializedForJump;
begin
  SetUp(1, 1);
  Optimizer.DoStar(Allocator.NewRegister);
  EXPECT_EQ('', Output);
  Optimizer.PrepareForBytecode(TBytecode.kJump);
  EXPECT_EQ('Star r1;', Output);
  TearDown;
end;

{ a temporary that nobody reads is never written }
procedure TemporaryNotEmitted;
var
  Temporary: TRegister;
begin
  SetUp(3, 1);
  Optimizer.DoLdar(RegisterOfParameter(1));
  Temporary := Allocator.NewRegister;
  Optimizer.DoStar(Temporary);
  Allocator.ReleaseRegisters(Temporary);
  EXPECT_EQ('', Output);
  { the return needs only the value itself }
  Optimizer.PrepareForBytecode(TBytecode.kReturn);
  EXPECT_EQ('Ldar a0;', Output);
  TearDown;
end;

{ a value is still found in a register that was released }
procedure ReleasedRegisterUsed;
var
  First, Second: TRegister;
begin
  SetUp(3, 1);
  Optimizer.PrepareForBytecode(TBytecode.kLdaSmi);
  First := Allocator.NewRegister;
  Second := Allocator.NewRegister;
  Optimizer.DoStar(Second);
  EXPECT_EQ('', Output);
  Optimizer.PrepareForBytecode(TBytecode.kLdaSmi);
  EXPECT_EQ('Star r2;', Output);
  { both hold the same, so nothing has to be done }
  Optimizer.DoMov(Second, First);
  Allocator.ReleaseRegisters(Second);
  Optimizer.DoLdar(First);
  EXPECT_EQ('Star r2;', Output);
  { the value is taken from the one that really has it }
  Optimizer.PrepareForBytecode(TBytecode.kReturn);
  EXPECT_EQ('Star r2;Ldar r2;', Output);
  TearDown;
end;

{ what is only in a released register is lost, and may be }
procedure ReleasedRegisterNotFlushed;
var
  First, Second: TRegister;
begin
  SetUp(3, 1);
  Optimizer.PrepareForBytecode(TBytecode.kLdaSmi);
  First := Allocator.NewRegister;
  Second := Allocator.NewRegister;
  Optimizer.DoStar(First);
  Optimizer.DoStar(Second);
  EXPECT_EQ('', Output);
  Allocator.ReleaseRegisters(Second);
  Optimizer.Flush;
  EXPECT_EQ('Star r1;', Output);
  TearDown;
end;

{ a debugger can see the locals, so they are written at once }
procedure StoresToLocalsImmediate;
begin
  SetUp(3, 1);
  Optimizer.DoLdar(RegisterOfParameter(1));
  EXPECT_EQ('', Output);
  Optimizer.DoStar(0);
  { one instruction instead of two }
  EXPECT_EQ('Mov a0 r0;', Output);
  Optimizer.PrepareForBytecode(TBytecode.kReturn);
  EXPECT_EQ('Mov a0 r0;Ldar r0;', Output);
  TearDown;
end;

{ a value is taken from where it is already }
procedure SingleTemporaryNotMaterializedForInput;
var
  First, Second: TRegister;
begin
  SetUp(3, 1);
  First := Allocator.NewRegister;
  Second := Allocator.NewRegister;
  Optimizer.DoMov(RegisterOfParameter(1), First);
  Optimizer.DoMov(RegisterOfParameter(1), Second);
  EXPECT_EQ(RegisterOfParameter(1), Optimizer.GetInputRegister(First));
  EXPECT_EQ(RegisterOfParameter(1), Optimizer.GetInputRegisters(First, 1));
  EXPECT_EQ('', Output);
  TearDown;
end;

{ several in a row must really be in a row, so they have to be written }
procedure RangeOfTemporariesMaterializedForInput;
var
  First, Second: TRegister;
begin
  SetUp(3, 1);
  First := Allocator.NewRegister;
  Second := Allocator.NewRegister;
  Optimizer.PrepareForBytecode(TBytecode.kLdaSmi);
  Optimizer.DoStar(First);
  Optimizer.DoMov(RegisterOfParameter(1), Second);
  EXPECT_EQ('', Output);
  Optimizer.PrepareForBytecode(TBytecode.kCallJSRuntime);
  EXPECT_EQ(First, Optimizer.GetInputRegisters(First, 2));
  EXPECT_EQ('Star r1;Mov a0 r2;', Output);
  TearDown;
end;

{ the lowest free register is given out, and a release frees all above it }
procedure SimpleAllocations;
var
  First, Second: TRegister;
begin
  SetUp(1, 0);
  First := Allocator.NewRegister;
  EXPECT_EQ(0, First);
  EXPECT_EQ(1, Allocator.Next);
  EXPECT_TRUE(Allocator.IsLive(First), 'first');
  Allocator.ReleaseRegisters(0);
  EXPECT_FALSE(Allocator.IsLive(First), 'first, released');
  EXPECT_EQ(0, Allocator.Next);
  First := Allocator.NewRegister;
  Second := Allocator.NewRegister;
  EXPECT_EQ(0, First);
  EXPECT_EQ(1, Second);
  EXPECT_TRUE(Allocator.IsLive(First) and Allocator.IsLive(Second), 'both');
  Allocator.ReleaseRegisters(1);
  EXPECT_TRUE(Allocator.IsLive(First), 'the first is still there');
  EXPECT_FALSE(Allocator.IsLive(Second), 'second, released');
  EXPECT_EQ(1, Allocator.Next);
  TearDown;
end;

{ several registers, one next to the other }
procedure RegisterListAllocations;
var
  List, Second: TRegisterList;
  Reg: TRegister;
begin
  SetUp(1, 0);
  List := Allocator.NewRegisterList(3);
  EXPECT_EQ(0, List.First);
  EXPECT_EQ(3, List.Count);
  EXPECT_EQ(2, List[2]);
  EXPECT_EQ(3, Allocator.Next);
  Reg := Allocator.NewRegister;
  Second := Allocator.NewRegisterList(2);
  EXPECT_EQ(3, Reg);
  EXPECT_EQ(4, Second.First);
  EXPECT_EQ(5, Second.Last);
  EXPECT_EQ(6, Allocator.Next);
  Allocator.ReleaseRegisters(Reg);
  EXPECT_FALSE(Allocator.IsLive(Reg) or Allocator.IsLive(Second[1]), 'released');
  EXPECT_TRUE(Allocator.IsLive(List[2]), 'the first list');
  EXPECT_EQ(3, Allocator.Next);
  { a list with nothing in it takes no register }
  List := Allocator.NewRegisterList(0);
  EXPECT_EQ(0, List.First);
  EXPECT_EQ(0, List.Count);
  EXPECT_EQ(3, Allocator.Next);
  TearDown;
end;

{ a list whose length is not known at the beginning }
procedure GrowableRegisterListAllocations;
var
  List: TRegisterList;
begin
  SetUp(1, 0);
  EXPECT_EQ(0, Allocator.NewRegister);
  List := Allocator.NewGrowableRegisterList;
  EXPECT_EQ(0, List.Count);
  Allocator.GrowRegisterList(List);
  Allocator.GrowRegisterList(List);
  Allocator.GrowRegisterList(List);
  EXPECT_EQ(3, List.Count);
  EXPECT_EQ(1, List[0]);
  EXPECT_EQ(3, List[2]);
  EXPECT_EQ(4, Allocator.Next);
  TearDown;
end;

procedure RegisterTests;
const
  kCase = 'BytecodeRegisterOptimizerTest';
begin
  TEST(kCase, 'TemporaryMaterializedForFlush', TemporaryMaterializedForFlush);
  TEST(kCase, 'TemporaryMaterializedForJump', TemporaryMaterializedForJump);
  TEST(kCase, 'TemporaryNotEmitted', TemporaryNotEmitted);
  TEST(kCase, 'ReleasedRegisterUsed', ReleasedRegisterUsed);
  TEST(kCase, 'ReleasedRegisterNotFlushed', ReleasedRegisterNotFlushed);
  TEST(kCase, 'StoresToLocalsImmediate', StoresToLocalsImmediate);
  TEST(kCase, 'SingleTemporaryNotMaterializedForInput', SingleTemporaryNotMaterializedForInput);
  TEST(kCase, 'RangeOfTemporariesMaterializedForInput', RangeOfTemporariesMaterializedForInput);
  TEST('BytecodeRegisterAllocatorTest', 'SimpleAllocations', SimpleAllocations);
  TEST('BytecodeRegisterAllocatorTest', 'RegisterListAllocations', RegisterListAllocations);
  TEST('BytecodeRegisterAllocatorTest', 'GrowableRegisterListAllocations', GrowableRegisterListAllocations);
end;

end.
