{ v8.macro_assembler_x64 - the operations of v8.macro_assembler as instructions of 64-bit Intel processors. After
  Chromium 150's v8/src/codegen/x64/assembler-x64.* and macro-assembler-x64.*, and v8/src/builtins/x64/builtins-x64.cc.
  Copyright 2012 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt. }

const
  kRax = 0;
  kRcx = 1;
  kRdx = 2;
  kRbx = 3;
  kRsp = 4;
  kRbp = 5;
  kRsi = 6;
  kRdi = 7;
  { those that a called function keeps are the same on all systems for the first five }
  kNumbers: array[TMachineRegister] of Byte = (kRbx, 12, 13, 14, 15, kRax, kRcx, kRdx, 8, 9, 10, 11, kRsi,
    kRdi);
  { as the processor numbers them, in the order of TCondition }
  kConditions: array[TCondition] of Byte = ($4, $5, $C, $D, $F, $E, $2, $3, $7, $6, $0, $1);
  { how Pascal gets its first three parameters }
  {$ifdef WINDOWS}
  kFirst = kRcx;
  kSecond = kRdx;
  kThird = 8;
  { room that a called function may use as it likes }
  kShadow = 32;
  {$else}
  kFirst = kRdi;
  kSecond = kRsi;
  kThird = kRdx;
  kShadow = 0;
  {$endif}

procedure TMacroAssembler.Emit(B: Byte);
begin
  FCode[FPosition] := B;
  Inc(FPosition);
end;

procedure TMacroAssembler.Emit32(V: LongWord);
begin
  unaligned(PLongWord(FCode + FPosition)^) := V;
  Inc(FPosition, 4);
end;

{ The byte that an instruction needs before it if it is for 64 bits or if it uses one of the registers from 8 on. Every
  instruction begins here, so here is where the end of the room is watched: if it is reached, all goes to the beginning
  again, which does no harm, as nobody will use it. }
procedure TMacroAssembler.Prefix(IsWide: Boolean; Reg, Index, Base: LongInt);
var
  B: Byte;
begin
  if FCode + FPosition >= FEnd then
  begin
    FIsFull := True;
    FPosition := 0;
  end;
  B := Ord(IsWide) shl 3 or (Reg shr 3) shl 2 or (Index shr 3) shl 1 or Base shr 3;
  if B <> 0 then
    Emit($40 or B);
end;

{ A place in memory, and the other register or the kind of the instruction. }
procedure TMacroAssembler.Operand(Reg, Base, Offset: LongInt);
var
  Mode: LongInt;
begin
  { with the numbers of these two, no offset means something else }
  if (Offset = 0) and (Base and 7 <> kRbp) then
    Mode := 0
  else if (Offset >= -128) and (Offset < 128) then
    Mode := 1
  else
    Mode := 2;
  Emit(Mode shl 6 or (Reg and 7) shl 3 or Base and 7);
  if Base and 7 = kRsp then
    Emit($24);
  if Mode = 1 then
    Emit(Byte(Offset))
  else if Mode = 2 then
    Emit32(LongWord(Offset));
end;

procedure TMacroAssembler.MemoryOp(Code: Byte; IsWide: Boolean; Reg, Base, Offset: LongInt);
begin
  Prefix(IsWide, Reg, 0, Base);
  Emit(Code);
  Operand(Reg, Base, Offset);
end;

{ Other is the one that is written, if Code is one of those that write to it. }
procedure TMacroAssembler.RegisterOp(Code: Byte; IsWide: Boolean; Reg, Other: LongInt);
begin
  Prefix(IsWide, Reg, 0, Other);
  Emit(Code);
  Emit($C0 or (Reg and 7) shl 3 or Other and 7);
end;

{ Kind: 0 add, 1 or, 4 and, 5 sub, 6 xor, 7 compare }
procedure TMacroAssembler.ImmediateOp(Kind: LongInt; IsWide: Boolean; Reg, Value: LongInt);
begin
  Prefix(IsWide, 0, 0, Reg);
  if (Value >= -128) and (Value < 128) then
  begin
    Emit($83);
    Emit($C0 or Kind shl 3 or Reg and 7);
    Emit(Byte(Value));
  end
  else
  begin
    Emit($81);
    Emit($C0 or Kind shl 3 or Reg and 7);
    Emit32(LongWord(Value));
  end;
end;

{ The distance is counted from the end of the instruction, which ends with these four bytes. }
function TMacroAssembler.Finish: Boolean;
var
  I, At: LongInt;
begin
  if not FIsFull then
    for I := 0 to FJumpCount - 1 do
    begin
      At := FJumps[I].At;
      unaligned(PLongInt(FCode + At)^) := FLabels[FJumps[I].Target] - (At + 4);
    end;
  Result := not FIsFull;
end;

{ --- values --- }

{ This does not change what the last comparison said, and the compiler counts on it. }
procedure TMacroAssembler.MoveImm(D: TMachineRegister; Value: LongWord);
begin
  Prefix(False, 0, 0, kNumbers[D]);
  Emit($B8 or kNumbers[D] and 7);
  Emit32(Value);
end;

procedure TMacroAssembler.Move(D, S: TMachineRegister);
begin
  RegisterOp($89, False, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.Move64(D, S: TMachineRegister);
begin
  RegisterOp($89, True, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.Load(D, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($8B, False, kNumbers[D], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.Load64(D, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($8B, True, kNumbers[D], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.LoadByte(D, Base: TMachineRegister; Offset: LongInt);
begin
  Prefix(False, kNumbers[D], 0, kNumbers[Base]);
  Emit($0F);
  Emit($B6);
  Operand(kNumbers[D], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.LoadWord(D, Base: TMachineRegister; Offset: LongInt);
begin
  Prefix(False, kNumbers[D], 0, kNumbers[Base]);
  Emit($0F);
  Emit($B7);
  Operand(kNumbers[D], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.Store(S, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($89, False, kNumbers[S], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.Store64(S, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($89, True, kNumbers[S], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.StoreImm(Value: LongWord; Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($C7, False, 0, kNumbers[Base], Offset);
  Emit32(Value);
end;

{ A register that is multiplied stands in a byte of its own. }
procedure TMacroAssembler.LoadIndexed(D, Base, Index: TMachineRegister; Offset: LongInt);
begin
  Prefix(False, kNumbers[D], kNumbers[Index], kNumbers[Base]);
  Emit($8B);
  Emit($84 or (kNumbers[D] and 7) shl 3);
  Emit($80 or (kNumbers[Index] and 7) shl 3 or kNumbers[Base] and 7);
  Emit32(LongWord(Offset));
end;

procedure TMacroAssembler.StoreIndexed(S, Base, Index: TMachineRegister; Offset: LongInt);
begin
  Prefix(False, kNumbers[S], kNumbers[Index], kNumbers[Base]);
  Emit($89);
  Emit($84 or (kNumbers[S] and 7) shl 3);
  Emit($80 or (kNumbers[Index] and 7) shl 3 or kNumbers[Base] and 7);
  Emit32(LongWord(Offset));
end;

procedure TMacroAssembler.AddressOf(D, Base, Index: TMachineRegister);
begin
  Prefix(True, kNumbers[D], kNumbers[Index], kNumbers[Base]);
  Emit($8D);
  Emit($44 or (kNumbers[D] and 7) shl 3);
  Emit($80 or (kNumbers[Index] and 7) shl 3 or kNumbers[Base] and 7);
  Emit(0);
end;

{ --- arithmetic --- }

procedure TMacroAssembler.Add64(D, S: TMachineRegister);
begin
  RegisterOp($01, True, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.AddImm64(D: TMachineRegister; Value: LongInt);
begin
  ImmediateOp(0, True, kNumbers[D], Value);
end;

procedure TMacroAssembler.Sub64(D, S: TMachineRegister);
begin
  RegisterOp($29, True, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.Add(D, S: TMachineRegister);
begin
  RegisterOp($01, False, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.Sub(D, S: TMachineRegister);
begin
  RegisterOp($29, False, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.Multiply(D, S: TMachineRegister; L: TLabel);
begin
  { here the register that is written comes first }
  Prefix(False, kNumbers[D], 0, kNumbers[S]);
  Emit($0F);
  Emit($AF);
  Emit($C0 or (kNumbers[D] and 7) shl 3 or kNumbers[S] and 7);
  JumpIf(TCondition.cOverflow, L);
end;

procedure TMacroAssembler.AddImm(D: TMachineRegister; Value: LongInt);
begin
  ImmediateOp(0, False, kNumbers[D], Value);
end;

procedure TMacroAssembler.And_(D, S: TMachineRegister);
begin
  RegisterOp($21, False, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.Or_(D, S: TMachineRegister);
begin
  RegisterOp($09, False, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.Xor_(D, S: TMachineRegister);
begin
  RegisterOp($31, False, kNumbers[S], kNumbers[D]);
end;

procedure TMacroAssembler.AndImm(D: TMachineRegister; Value: LongWord);
begin
  ImmediateOp(4, False, kNumbers[D], LongInt(Value));
end;

{ Kind: 4 left, 5 right, 7 right with the sign }
procedure TMacroAssembler.ShiftLeft(D: TMachineRegister; Count: LongInt);
begin
  Prefix(False, 0, 0, kNumbers[D]);
  Emit($C1);
  Emit($C0 or 4 shl 3 or kNumbers[D] and 7);
  Emit(Count);
end;

procedure TMacroAssembler.ShiftRight(D: TMachineRegister; Count: LongInt);
begin
  Prefix(False, 0, 0, kNumbers[D]);
  Emit($C1);
  Emit($C0 or 5 shl 3 or kNumbers[D] and 7);
  Emit(Count);
end;

procedure TMacroAssembler.ShiftRightSigned(D: TMachineRegister; Count: LongInt);
begin
  Prefix(False, 0, 0, kNumbers[D]);
  Emit($C1);
  Emit($C0 or 7 shl 3 or kNumbers[D] and 7);
  Emit(Count);
end;

procedure TMacroAssembler.ShiftLeftByT1(D: TMachineRegister);
begin
  RegisterOp($D3, False, 4, kNumbers[D]);
end;

procedure TMacroAssembler.ShiftRightByT1(D: TMachineRegister);
begin
  RegisterOp($D3, False, 5, kNumbers[D]);
end;

procedure TMacroAssembler.ShiftRightSignedByT1(D: TMachineRegister);
begin
  RegisterOp($D3, False, 7, kNumbers[D]);
end;

{ --- comparisons and jumps --- }

procedure TMacroAssembler.Compare(A, B: TMachineRegister);
begin
  RegisterOp($39, False, kNumbers[B], kNumbers[A]);
end;

procedure TMacroAssembler.CompareImm(A: TMachineRegister; Value: LongWord);
begin
  ImmediateOp(7, False, kNumbers[A], LongInt(Value));
end;

procedure TMacroAssembler.CompareAt(A, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($3B, False, kNumbers[A], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.TestImm(A: TMachineRegister; Bits: LongWord);
begin
  { one byte is enough, but the lowest byte of a few registers has a name only with a prefix; none of ours is one }
  Prefix(False, 0, 0, kNumbers[A]);
  if Bits < 128 then
  begin
    Emit($F6);
    Emit($C0 or kNumbers[A] and 7);
    Emit(Bits);
  end
  else
  begin
    Emit($F7);
    Emit($C0 or kNumbers[A] and 7);
    Emit32(Bits);
  end;
end;

procedure TMacroAssembler.Compare64(A, B: TMachineRegister);
begin
  RegisterOp($39, True, kNumbers[B], kNumbers[A]);
end;

procedure TMacroAssembler.TestZero64(A: TMachineRegister);
begin
  RegisterOp($85, True, kNumbers[A], kNumbers[A]);
end;

procedure TMacroAssembler.Jump(L: TLabel);
begin
  Prefix(False, 0, 0, 0);
  Emit($E9);
  AddJump(L);
  Emit32(0);
end;

procedure TMacroAssembler.JumpIf(Condition: TCondition; L: TLabel);
begin
  Prefix(False, 0, 0, 0);
  Emit($0F);
  Emit($80 or kConditions[Condition]);
  AddJump(L);
  Emit32(0);
end;

procedure TMacroAssembler.JumpIfZero(A: TMachineRegister; L: TLabel);
begin
  RegisterOp($85, False, kNumbers[A], kNumbers[A]);
  JumpIf(TCondition.cEqual, L);
end;

procedure TMacroAssembler.JumpTo(R: TMachineRegister);
begin
  Prefix(False, 0, 0, kNumbers[R]);
  Emit($FF);
  Emit($C0 or 4 shl 3 or kNumbers[R] and 7);
end;

procedure TMacroAssembler.CallCode(Target: PByte);
begin
  Prefix(False, 0, 0, 0);
  Emit($E8);
  Emit32(LongWord(Target - (FCode + FPosition + 4)));
end;

procedure TMacroAssembler.JumpToCode(Target: PByte);
begin
  Prefix(False, 0, 0, 0);
  Emit($E9);
  Emit32(LongWord(Target - (FCode + FPosition + 4)));
end;

procedure TMacroAssembler.ReturnFromCode;
begin
  Prefix(False, 0, 0, 0);
  Emit($C3);
end;

{ --- from Pascal and to it --- }

{ rbp stays what the code of Pascal expects, a chain of frames, so that whoever walks along the stack finds his way. }
procedure TMacroAssembler.EnterFromPascal;
const
  { push rbp; mov rbp, rsp; push rbx; push r12; push r13; push r14; push r15; push rsi; push rdi; sub rsp, 8. Only in
    Windows somebody expects to find rsi and rdi as they were }
  kBytes: array[0..18] of Byte = ($55, $48, $89, $E5, $53, $41, $54, $41, $55, $41, $56, $41, $57, $56, $57, $48, $83,
    $EC, 8);
var
  B: Byte;
begin
  Prefix(False, 0, 0, 0);
  for B in kBytes do
    Emit(B);
  RegisterOp($89, True, kFirst, kNumbers[TMachineRegister.rActivation]);
  RegisterOp($89, True, kSecond, kRax);
  RegisterOp($89, True, kThird, kNumbers[TMachineRegister.rRoot]);
end;

procedure TMacroAssembler.LeaveToPascal;
const
  { lea rsp, [rbp - 56]; pop rdi; pop rsi; pop r15; pop r14; pop r13; pop r12; pop rbx; pop rbp; ret }
  kBytes: array[0..16] of Byte = ($48, $8D, $65, $C8, $5F, $5E, $41, $5F, $41, $5E, $41, $5D, $41, $5C, $5B, $5D, $C3);
var
  B: Byte;
begin
  Prefix(False, 0, 0, 0);
  for B in kBytes do
    Emit(B);
end;

{ The stack has to be at a multiple of 16 where a function is called. }
procedure TMacroAssembler.CallPascal(Slot: LongInt);
begin
  RegisterOp($89, True, kRax, kSecond);
  RegisterOp($89, True, kNumbers[TMachineRegister.rActivation], kFirst);
  RegisterOp($89, False, kNumbers[TMachineRegister.rAcc], kThird);
  ImmediateOp(5, True, kRsp, 8 + kShadow);
  MemoryOp($FF, False, 2, kNumbers[TMachineRegister.rRoot], Slot);
  ImmediateOp(0, True, kRsp, 8 + kShadow);
end;

procedure TMacroAssembler.TakeReturnAddress(D: TMachineRegister);
begin
  MemoryOp($8B, True, kNumbers[D], kRsp, 0);
end;

procedure TMacroAssembler.DropReturnAddress;
begin
  ImmediateOp(0, True, kRsp, 8);
end;
