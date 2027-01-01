{ v8.macro_assembler - writes machine code. After Chromium 150's v8/src/codegen/assembler.*, macro-assembler.*, label.h,
  the folders x64 and arm64 beside them, and v8/src/baseline/baseline-assembler.h. Copyright 2012 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: there is one set of operations for all processors, and only as many as v8.baseline_compiler
  needs. Which instructions they become is in the .inc file of each processor. }
unit v8.macro_assembler;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}

interface

const
  { whether there is machine code for this processor. If not, nothing here may be called }
  kHasMacroAssembler = {$if defined(CPUX86_64) or defined(CPUAARCH64)}True{$else}False{$endif};

type
  { What the registers of the processor are for. The first five keep their values when a function of Pascal is called. }
  TMachineRegister = (
    { the accumulator of the interpreter }
    rAcc,
    { where the registers of the frame begin, as in TActivation }
    rBase,
    { the feedback of the function that runs, as an address }
    rFeedback,
    { PActivation }
    rActivation,
    { a table that the code reads addresses from }
    rRoot,
    { what comes and goes }
    rT0, rT1, rT2, rT3, rT4, rT5, rT6, rT7, rT8);

  { how two numbers compare. The first six are with a sign }
  TCondition = (cEqual, cNotEqual, cLess, cGreaterEqual, cGreater, cLessEqual, cBelow, cAboveEqual, cAbove,
    cBelowEqual,
    { the last sum or difference did not fit }
    cOverflow, cNoOverflow);

  { the number of a place in the code that is perhaps not known yet }
  TLabel = LongInt;

  { All sizes are 32 bits, and the upper half of the register is 0 afterwards, unless the name says otherwise. }
  TMacroAssembler = record
  private
    FCode, FEnd: PByte;
    FPosition: LongInt;
    { the first one is not used }
    FLabels: array of LongInt;
    FLabelCount: LongInt;
    { jumps, which are filled in at the end }
    FJumps: array of record
      At: LongInt;
      Target: TLabel;
    end;
    FJumpCount: LongInt;
    FIsFull: Boolean;
    procedure AddJump(Target: TLabel);
    {$ifdef CPUX86_64}
    procedure Emit(B: Byte); inline;
    procedure Emit32(V: LongWord); inline;
    procedure Prefix(IsWide: Boolean; Reg, Index, Base: LongInt); inline;
    procedure Operand(Reg, Base, Offset: LongInt);
    procedure MemoryOp(Code: Byte; IsWide: Boolean; Reg, Base, Offset: LongInt);
    procedure RegisterOp(Code: Byte; IsWide: Boolean; Reg, Other: LongInt);
    procedure ImmediateOp(Kind: LongInt; IsWide: Boolean; Reg, Value: LongInt);
    {$endif}
    {$ifdef CPUAARCH64}
    procedure Emit(V: LongWord); inline;
    { Kind: which instruction it is }
    procedure MemoryOp(Kind: LongWord; Shift, Reg, Base, Offset: LongInt);
    procedure MoveNumber(Reg: LongInt; Value: LongWord);
    {$endif}
  public
    { Room: how many bytes there are at Code }
    procedure Init(Code: PByte; Room: LongInt);
    { fills the jumps in. False if the room was not enough: then nothing there is of any use }
    function Finish: Boolean;
    { leaves room }
    procedure Skip(Count: LongInt);
    procedure Align(Size: LongInt);
    function NewLabel: TLabel;
    { the place is here }
    procedure Bind(L: TLabel);
    function IsBound(L: TLabel): Boolean; inline;
    { from Code on }
    function PositionOf(L: TLabel): LongInt; inline;
    property Position: LongInt read FPosition;

    procedure MoveImm(D: TMachineRegister; Value: LongWord);
    procedure Move(D, S: TMachineRegister);
    procedure Move64(D, S: TMachineRegister);
    procedure Load(D, Base: TMachineRegister; Offset: LongInt);
    procedure Load64(D, Base: TMachineRegister; Offset: LongInt);
    { without a sign }
    procedure LoadByte(D, Base: TMachineRegister; Offset: LongInt);
    procedure LoadWord(D, Base: TMachineRegister; Offset: LongInt);
    procedure Store(S, Base: TMachineRegister; Offset: LongInt);
    procedure Store64(S, Base: TMachineRegister; Offset: LongInt);
    procedure StoreImm(Value: LongWord; Base: TMachineRegister; Offset: LongInt);
    { at Base + Index * 4 + Offset. Index has 0 in its upper half }
    procedure LoadIndexed(D, Base, Index: TMachineRegister; Offset: LongInt);
    procedure StoreIndexed(S, Base, Index: TMachineRegister; Offset: LongInt);
    { Base + Index * 4 }
    procedure AddressOf(D, Base, Index: TMachineRegister);

    procedure Add64(D, S: TMachineRegister);
    procedure AddImm64(D: TMachineRegister; Value: LongInt);
    procedure Sub64(D, S: TMachineRegister);
    { these two say cOverflow }
    procedure Add(D, S: TMachineRegister);
    procedure Sub(D, S: TMachineRegister);
    { the lower half of the product. If it did not fit, it goes to L }
    procedure Multiply(D, S: TMachineRegister; L: TLabel);
    procedure AddImm(D: TMachineRegister; Value: LongInt);
    procedure And_(D, S: TMachineRegister);
    procedure Or_(D, S: TMachineRegister);
    procedure Xor_(D, S: TMachineRegister);
    procedure AndImm(D: TMachineRegister; Value: LongWord);
    procedure ShiftLeft(D: TMachineRegister; Count: LongInt);
    procedure ShiftRight(D: TMachineRegister; Count: LongInt);
    { keeps the sign }
    procedure ShiftRightSigned(D: TMachineRegister; Count: LongInt);
    { the same by the number in the lowest five bits of rT1. That is the one that Intel's processors have for this }
    procedure ShiftLeftByT1(D: TMachineRegister);
    procedure ShiftRightByT1(D: TMachineRegister);
    procedure ShiftRightSignedByT1(D: TMachineRegister);

    procedure Compare(A, B: TMachineRegister);
    procedure CompareImm(A: TMachineRegister; Value: LongWord);
    { A with what is in memory }
    procedure CompareAt(A, Base: TMachineRegister; Offset: LongInt);
    { cEqual if all of these bits are 0 }
    procedure TestImm(A: TMachineRegister; Bits: LongWord);
    { without a sign }
    procedure Compare64(A, B: TMachineRegister);
    { cEqual if all 64 bits are 0 }
    procedure TestZero64(A: TMachineRegister);
    procedure Jump(L: TLabel);
    procedure JumpIf(Condition: TCondition; L: TLabel);
    procedure JumpIfZero(A: TMachineRegister; L: TLabel);
    procedure JumpTo(R: TMachineRegister);
    { machine code that lies at Target. It returns with ReturnFromCode }
    procedure CallCode(Target: PByte);
    procedure JumpToCode(Target: PByte);
    procedure ReturnFromCode;

    { --- pieces that exist only once --- }
    { the beginning of a function that Pascal calls: function(Activation, Address, Root: Pointer): PtrInt }
    procedure EnterFromPascal;
    { and its end. The result is in rT0 }
    procedure LeaveToPascal;
    { calls the function whose address is at Slot of the root table: with rActivation, 64 bits of rT0, and rAcc. The
      result is in all of rT0. The other registers for what comes and goes are lost. Only in code that was reached with
      CallCode }
    procedure CallPascal(Slot: LongInt);
    { where ReturnFromCode would go, in rT0, and only with CallPascal between }
    procedure TakeReturnAddress(D: TMachineRegister);
    { it will not go there }
    procedure DropReturnAddress;
  end;

implementation

procedure TMacroAssembler.Init(Code: PByte; Room: LongInt);
begin
  FCode := Code;
  { a bit less, so that not each byte of an instruction has to look }
  FEnd := Code + Room - 32;
  FPosition := 0;
  FLabelCount := 1;
  FJumpCount := 0;
  FIsFull := Room < 64;
end;

procedure TMacroAssembler.Skip(Count: LongInt);
begin
  Inc(FPosition, Count);
end;

{ What lies between is never run. }
procedure TMacroAssembler.Align(Size: LongInt);
begin
  FPosition := (FPosition + Size - 1) and not (Size - 1);
end;

function TMacroAssembler.NewLabel: TLabel;
begin
  if FLabelCount >= Length(FLabels) then
    SetLength(FLabels, FLabelCount * 2 + 256);
  Result := FLabelCount;
  FLabels[Result] := -1;
  Inc(FLabelCount);
end;

procedure TMacroAssembler.Bind(L: TLabel);
begin
  FLabels[L] := FPosition;
end;

function TMacroAssembler.IsBound(L: TLabel): Boolean;
begin
  Result := FLabels[L] >= 0;
end;

function TMacroAssembler.PositionOf(L: TLabel): LongInt;
begin
  Result := FLabels[L];
end;

{ The instruction that comes next goes to Target. }
procedure TMacroAssembler.AddJump(Target: TLabel);
begin
  if FJumpCount >= Length(FJumps) then
    SetLength(FJumps, FJumpCount * 2 + 256);
  FJumps[FJumpCount].At := FPosition;
  FJumps[FJumpCount].Target := Target;
  Inc(FJumpCount);
end;

{$ifdef CPUX86_64}
{$I x64/v8.macro_assembler_x64.inc}
{$endif}
{$ifdef CPUAARCH64}
{$I arm64/v8.macro_assembler_arm64.inc}
{$endif}

end.
