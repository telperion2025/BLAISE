{ v8.bytecodes - the bytecodes that scripts are compiled to, their operands, and registers. After Chromium 150's
  v8/src/interpreter/bytecodes.*, bytecode-operands.h, bytecode-register.*, bytecode-flags-and-tokens.*. Copyright 2015
  the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: a register is a number, below 0 for parameters. An operand is written as V8 writes it for an
  Intel processor of 64 bits, wherever this runs, so that bytecode can be compared. }
unit v8.bytecodes;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  { in the order of V8: the groups below depend on it }
  TOperandType = (
    kNone,
    { of one size }
    kFlag8, kFlag16, kIntrinsicId, kRuntimeId, kNativeContextIndex, kAbortReason, kEmbeddedFeedback,
    { these get larger behind Wide and ExtraWide: numbers from 0 }
    kConstantPoolIndex, kFeedbackSlot, kContextSlot, kCoverageSlot, kUImm, kRegCount,
    { and with a sign }
    kImm,
    kReg, kRegList, kRegPair, kRegOut, kRegOutList, kRegOutPair, kRegOutTriple, kRegInOut);

  { what happens to the accumulator. kWriteShortStar is of Star0 to Star15, whose register is in their names }
  TRegisterUse = (kRead, kWrite, kClobber, kWriteShortStar);
  TRegisterUses = set of TRegisterUse;

  { 1, 2 or 4 bytes }
  TOperandScale = (kSingle, kDouble, kQuadruple);

const
  kMaxOperands = 5;

type
  TBytecodeInfo = record
    Name: PAnsiChar;
    Use: TRegisterUses;
    { up to the first kNone }
    Operands: array[0..kMaxOperands - 1] of TOperandType;
  end;

{$I v8.bytecodes.inc}

type
  { below 0 is what the frame has, from 0 on are the variables of the function }
  TRegister = LongInt;

  { registers one behind the other }
  TRegisterList = record
  private
    FFirst, FCount: LongInt;
    function GetItem(Index: LongInt): TRegister; inline;
  public
    class function Create(AFirst: TRegister; ACount: LongInt): TRegisterList; static; inline;
    { 0 if there is none }
    function First: TRegister; inline;
    function Last: TRegister; inline;
    function Truncate(ACount: LongInt): TRegisterList; inline;
    function PopLeft: TRegisterList; inline;
    procedure IncrementCount; inline;
    property Count: LongInt read FCount;
    property Items[Index: LongInt]: TRegister read GetItem; default;
  end;

  { of TestTypeOf }
  TTypeOfFlag = (kNumber, kString, kSymbol, kBoolean, kBigInt, kUndefined, kFunction, kObject, kOther);

  { for == null and == undefined }
  TNilValue = (kNullValue, kUndefinedValue);

const
  kInvalidRegister = High(LongInt);
  { where they are in a frame of V8 }
  kFeedbackVectorRegister = -1;
  kBytecodeOffsetRegister = -2;
  kBytecodeArrayRegister = -3;
  kArgumentCountRegister = -4;
  kClosureRegister = -5;
  kContextRegister = -6;
  kAccumulatorRegister = -8;
  kReceiverRegister = -9;
  kRegisterFileStart = -7;

  { of CreateArrayLiteral and CreateObjectLiteral, behind 5 bits of their own }
  kFastCloneSupported = 1 shl 5;
  { of CreateClosure }
  kPretenured = 1;
  kFastNewClosure = 2;
  { of StaLookupSlot, whose lowest bit is the language mode }
  kLookupHoisting = 2;

  { in the frame of a try with finally, where to go on }
  kFallthroughToken = -1;
  kRethrowToken = 0;

  kTypeOfNames: array[TTypeOfFlag] of PAnsiChar = ('number', 'string', 'symbol', 'boolean', 'bigint', 'undefined',
    'function', 'object', 'other');

{ Index is from 0, which is the receiver }
function RegisterOfParameter(Index: LongInt): TRegister; inline;
function ParameterOfRegister(Reg: TRegister): LongInt; inline;
{ how bytecode has it, and back }
function RegisterToOperand(Reg: TRegister): LongInt; inline;
function OperandToRegister(Operand: LongInt): TRegister; inline;
{ as V8 prints it: r0, a0, <this> }
function RegisterName(Reg: TRegister): RawByteString;

function OperandCount(Code: TBytecode): LongInt; inline;
function IsRegisterOperand(Kind: TOperandType): Boolean; inline;
function IsScalableSigned(Kind: TOperandType): Boolean; inline;
function IsScalableUnsigned(Kind: TOperandType): Boolean; inline;
{ in bytes }
function OperandSize(Kind: TOperandType; Scale: TOperandScale): LongInt; inline;
{ of an operand from the bytecode on }
function OperandOffset(Code: TBytecode; Index: LongInt; Scale: TOperandScale): LongInt;
{ with its operands, but without a prefix }
function BytecodeSize(Code: TBytecode; Scale: TOperandScale): LongInt; inline;
function ScaleForSigned(Value: LongInt): TOperandScale; inline;
function ScaleForUnsigned(Value: LongWord): TOperandScale; inline;

function IsAccumulatorLoadWithoutEffects(Code: TBytecode): Boolean; inline;
function IsJump(Code: TBytecode): Boolean; inline;
function IsForwardJump(Code: TBytecode): Boolean; inline;
{ with the distance in the bytecode, and not in the constants }
function IsJumpImmediate(Code: TBytecode): Boolean; inline;
function IsJumpIfToBoolean(Code: TBytecode): Boolean; inline;
function IsSwitch(Code: TBytecode): Boolean; inline;
{ it changes nothing but registers, and throws nothing }
function IsWithoutExternalSideEffects(Code: TBytecode): Boolean;
{ the one whose operand is the place of the distance in the constants }
function JumpWithConstant(Code: TBytecode): TBytecode;

implementation

uses
  SysUtils;

class function TRegisterList.Create(AFirst: TRegister; ACount: LongInt): TRegisterList;
begin
  Result.FFirst := AFirst;
  Result.FCount := ACount;
end;

{ the one at this place }
function TRegisterList.GetItem(Index: LongInt): TRegister;
begin
  Assert((Index >= 0) and (Index < FCount));
  Result := FFirst + Index;
end;

function TRegisterList.First: TRegister;
begin
  if FCount = 0 then
    Result := 0
  else
    Result := FFirst;
end;

{ 0 if there is none }
function TRegisterList.Last: TRegister;
begin
  if FCount = 0 then
    Result := 0
  else
    Result := FFirst + FCount - 1;
end;

function TRegisterList.Truncate(ACount: LongInt): TRegisterList;
begin
  Assert((ACount >= 0) and (ACount <= FCount));
  Result.FFirst := FFirst;
  Result.FCount := ACount;
end;

{ all but the first }
function TRegisterList.PopLeft: TRegisterList;
begin
  Assert(FCount > 0);
  Result.FFirst := FFirst + 1;
  Result.FCount := FCount - 1;
end;

procedure TRegisterList.IncrementCount;
begin
  Inc(FCount);
end;

function RegisterOfParameter(Index: LongInt): TRegister;
begin
  Result := kReceiverRegister - Index;
end;

function ParameterOfRegister(Reg: TRegister): LongInt;
begin
  Result := kReceiverRegister - Reg;
end;

{ the operand is the distance in the frame, which grows the other way }
function RegisterToOperand(Reg: TRegister): LongInt;
begin
  Result := kRegisterFileStart - Reg;
end;

function OperandToRegister(Operand: LongInt): TRegister;
begin
  Result := kRegisterFileStart - Operand;
end;

function RegisterName(Reg: TRegister): RawByteString;
begin
  case Reg of
    kContextRegister: Result := '<context>';
    kClosureRegister: Result := '<closure>';
    kAccumulatorRegister: Result := '<accumulator>';
    kReceiverRegister: Result := '<this>';
  else
    if Reg < 0 then
      { the receiver is not counted }
      Result := 'a' + IntToStr(ParameterOfRegister(Reg) - 1)
    else
      Result := 'r' + IntToStr(Reg);
  end;
end;

{ the list ends with kNone }
function OperandCount(Code: TBytecode): LongInt;
begin
  Result := 0;
  while (Result < kMaxOperands) and (kBytecodes[Code].Operands[Result] <> TOperandType.kNone) do
    Inc(Result);
end;

{ the groups of the enumeration, as it says above }
function IsRegisterOperand(Kind: TOperandType): Boolean;
begin
  Result := Kind >= TOperandType.kReg;
end;

function IsScalableSigned(Kind: TOperandType): Boolean;
begin
  Result := Kind >= TOperandType.kImm;
end;

function IsScalableUnsigned(Kind: TOperandType): Boolean;
begin
  Result := (Kind >= TOperandType.kConstantPoolIndex) and (Kind <= TOperandType.kRegCount);
end;

{ most grow with the prefix; the others have a size of their own }
function OperandSize(Kind: TOperandType; Scale: TOperandScale): LongInt;
begin
  if Kind >= TOperandType.kConstantPoolIndex then
    Result := 1 shl Ord(Scale)
  else if Kind in [TOperandType.kFlag16, TOperandType.kRuntimeId] then
    Result := 2
  else
    Result := Ord(Kind <> TOperandType.kNone);
end;

function OperandOffset(Code: TBytecode; Index: LongInt; Scale: TOperandScale): LongInt;
var
  I: LongInt;
begin
  { behind the bytecode itself }
  Result := 1;
  for I := 0 to Index - 1 do
    Inc(Result, OperandSize(kBytecodes[Code].Operands[I], Scale));
end;

function BytecodeSize(Code: TBytecode; Scale: TOperandScale): LongInt;
begin
  Result := OperandOffset(Code, kMaxOperands, Scale);
end;

{ the smallest size that can hold it }
function ScaleForSigned(Value: LongInt): TOperandScale;
begin
  if (Value >= Low(ShortInt)) and (Value <= High(ShortInt)) then
    Result := TOperandScale.kSingle
  else if (Value >= Low(SmallInt)) and (Value <= High(SmallInt)) then
    Result := TOperandScale.kDouble
  else
    Result := TOperandScale.kQuadruple;
end;

function ScaleForUnsigned(Value: LongWord): TOperandScale;
begin
  if Value <= High(Byte) then
    Result := TOperandScale.kSingle
  else if Value <= High(Word) then
    Result := TOperandScale.kDouble
  else
    Result := TOperandScale.kQuadruple;
end;

{ the bytecodes are in an order that makes these questions simple }
function IsAccumulatorLoadWithoutEffects(Code: TBytecode): Boolean;
begin
  Result := (Code >= TBytecode.kLdar) and (Code <= TBytecode.kLdaImmutableCurrentContextSlot);
end;

function IsJump(Code: TBytecode): Boolean;
begin
  Result := (Code >= TBytecode.kJumpLoop) and (Code <= TBytecode.kJumpIfForInDone);
end;

function IsForwardJump(Code: TBytecode): Boolean;
begin
  Result := (Code >= TBytecode.kJump) and (Code <= TBytecode.kJumpIfForInDone);
end;

{ all others take the distance from the constants }
function IsJumpImmediate(Code: TBytecode): Boolean;
begin
  Result := (Code = TBytecode.kJump) or (Code = TBytecode.kJumpLoop) or
    (Code >= TBytecode.kJumpIfToBooleanTrue) and (Code <= TBytecode.kJumpIfForInDone);
end;

{ those that have to find out if a value counts as true }
function IsJumpIfToBoolean(Code: TBytecode): Boolean;
begin
  Result := (Code >= TBytecode.kJumpIfToBooleanTrueConstant) and (Code <= TBytecode.kJumpIfToBooleanFalse);
end;

function IsSwitch(Code: TBytecode): Boolean;
begin
  Result := (Code = TBytecode.kSwitchOnSmiNoFeedback) or (Code = TBytecode.kSwitchOnGeneratorState);
end;

function IsWithoutExternalSideEffects(Code: TBytecode): Boolean;
begin
  { up to TestTypeOf are loads, moves between registers, and comparisons without conversions }
  Result := (Code >= TBytecode.kLdar) and (Code <= TBytecode.kTestTypeOf) or
    (Code >= TBytecode.kStar15) and (Code <= TBytecode.kStar0) or IsForwardJump(Code) and not IsJumpIfToBoolean(Code) or
    IsSwitch(Code) or (Code = TBytecode.kReturn);
end;

{ if the distance is too large for the operand, it goes to the constants }
function JumpWithConstant(Code: TBytecode): TBytecode;
begin
  case Code of
    TBytecode.kJump: Result := TBytecode.kJumpConstant;
    TBytecode.kJumpIfTrue: Result := TBytecode.kJumpIfTrueConstant;
    TBytecode.kJumpIfFalse: Result := TBytecode.kJumpIfFalseConstant;
    TBytecode.kJumpIfToBooleanTrue: Result := TBytecode.kJumpIfToBooleanTrueConstant;
    TBytecode.kJumpIfToBooleanFalse: Result := TBytecode.kJumpIfToBooleanFalseConstant;
    TBytecode.kJumpIfNull: Result := TBytecode.kJumpIfNullConstant;
    TBytecode.kJumpIfNotNull: Result := TBytecode.kJumpIfNotNullConstant;
    TBytecode.kJumpIfUndefined: Result := TBytecode.kJumpIfUndefinedConstant;
    TBytecode.kJumpIfNotUndefined: Result := TBytecode.kJumpIfNotUndefinedConstant;
    TBytecode.kJumpIfUndefinedOrNull: Result := TBytecode.kJumpIfUndefinedOrNullConstant;
    TBytecode.kJumpIfJSReceiver: Result := TBytecode.kJumpIfJSReceiverConstant;
    TBytecode.kJumpIfForInDone: Result := TBytecode.kJumpIfForInDoneConstant;
  else
    Assert(False);
    Result := Code;
  end;
end;

end.
