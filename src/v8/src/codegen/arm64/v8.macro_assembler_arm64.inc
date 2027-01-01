{ v8.macro_assembler_arm64 - the operations of v8.macro_assembler as instructions of 64-bit ARM processors. After
  Chromium 150's v8/src/codegen/arm64/assembler-arm64.* and macro-assembler-arm64.*, and
  v8/src/builtins/arm64/builtins-arm64.cc. Copyright 2013 the V8 project authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see licences/v8.txt. }

const
  { x16 and x17 belong to this file: for numbers and addresses that do not fit into an instruction }
  kX16 = 16;
  kX17 = 17;
  kFramePointer = 29;
  kReturn = 30;
  { the same number means the stack in some instructions, and always 0 in others }
  kStack = 31;
  kNothing = 31;
  kNumbers: array[TMachineRegister] of Byte = (19, 20, 21, 22, 23, 0, 9, 10, 11, 12, 13, 14, 15,
    8);
  { as the processor numbers them, in the order of TCondition }
  kConditions: array[TCondition] of Byte = ($0, $1, $B, $A, $C, $D, $3, $2, $8, $9, $6, $7);

{ Every instruction has four bytes. }
procedure TMacroAssembler.Emit(V: LongWord);
begin
  if FCode + FPosition >= FEnd then
  begin
    FIsFull := True;
    FPosition := 0;
  end;
  PLongWord(FCode + FPosition)^ := V;
  Inc(FPosition, 4);
end;

procedure TMacroAssembler.MoveNumber(Reg: LongInt; Value: LongWord);
begin
  { one half and then the other. One instruction is enough if one of them is 0 }
  if Value shr 16 = 0 then
    Emit($52800000 or Value shl 5 or LongWord(Reg))
  else if Value and $FFFF = 0 then
    Emit($52A00000 or Value shr 16 shl 5 or LongWord(Reg))
  { or if the upper one is full of ones: "movn" writes the opposite }
  else if Value shr 16 = $FFFF then
    Emit($12800000 or (not Value and $FFFF) shl 5 or LongWord(Reg))
  else
  begin
    Emit($52800000 or (Value and $FFFF) shl 5 or LongWord(Reg));
    Emit($72A00000 or Value shr 16 shl 5 or LongWord(Reg));
  end;
end;

{ Kind is the instruction for an offset of 9 bits that counts bytes. The one with 12 bits that counts whole values differs
  from it in one bit. The addresses of objects are odd, so most offsets are, too. }
procedure TMacroAssembler.MemoryOp(Kind: LongWord; Shift, Reg, Base, Offset: LongInt);
begin
  if (Offset >= -256) and (Offset < 256) then
    Emit(Kind or LongWord(Offset and $1FF) shl 12 or LongWord(Base) shl 5 or LongWord(Reg))
  else if (Offset > 0) and (Offset and (1 shl Shift - 1) = 0) and (Offset shr Shift < 4096) then
    Emit(Kind or $01000000 or LongWord(Offset shr Shift) shl 10 or LongWord(Base) shl 5 or LongWord(Reg))
  else
  begin
    MoveNumber(kX17, LongWord(Offset));
    { add x17, Base, w17 with its sign }
    Emit($8B20C000 or LongWord(kX17) shl 16 or LongWord(Base) shl 5 or kX17);
    Emit(Kind or LongWord(kX17) shl 5 or LongWord(Reg));
  end;
end;

{ The distances are counted in instructions, and from the jump itself. }
function TMacroAssembler.Finish: Boolean;
var
  I, At, Distance: LongInt;
  P: PLongWord;
begin
  if not FIsFull then
    for I := 0 to FJumpCount - 1 do
    begin
      At := FJumps[I].At;
      Distance := SarLongint(FLabels[FJumps[I].Target] - At, 2);
      P := PLongWord(FCode + At);
      { a jump with a condition reaches 1 MB, the other one 128 MB }
      if P^ shr 24 = $54 then
      begin
        if (Distance < -262144) or (Distance >= 262144) then
          Exit(False);
        P^ := P^ or LongWord(Distance and $7FFFF) shl 5;
      end
      else
        P^ := P^ or LongWord(Distance and $3FFFFFF);
    end;
  Result := not FIsFull;
end;

{ --- values --- }

{ This does not change what the last comparison said, and the compiler counts on it. }
procedure TMacroAssembler.MoveImm(D: TMachineRegister; Value: LongWord);
begin
  MoveNumber(kNumbers[D], Value);
end;

procedure TMacroAssembler.Move(D, S: TMachineRegister);
begin
  Emit($2A0003E0 or LongWord(kNumbers[S]) shl 16 or kNumbers[D]);
end;

procedure TMacroAssembler.Move64(D, S: TMachineRegister);
begin
  Emit($AA0003E0 or LongWord(kNumbers[S]) shl 16 or kNumbers[D]);
end;

procedure TMacroAssembler.Load(D, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($B8400000, 2, kNumbers[D], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.Load64(D, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($F8400000, 3, kNumbers[D], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.LoadByte(D, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($38400000, 0, kNumbers[D], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.LoadWord(D, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($78400000, 1, kNumbers[D], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.Store(S, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($B8000000, 2, kNumbers[S], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.Store64(S, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($F8000000, 3, kNumbers[S], kNumbers[Base], Offset);
end;

procedure TMacroAssembler.StoreImm(Value: LongWord; Base: TMachineRegister; Offset: LongInt);
var
  Reg: LongInt;
begin
  Reg := kNothing;
  if Value <> 0 then
  begin
    Reg := kX16;
    MoveNumber(kX16, Value);
  end;
  MemoryOp($B8000000, 2, Reg, kNumbers[Base], Offset);
end;

{ Two registers and a number do not fit into one instruction, so the number is added first. }
procedure TMacroAssembler.LoadIndexed(D, Base, Index: TMachineRegister; Offset: LongInt);
begin
  AddressOf(TMachineRegister.rT5, Base, Index);
  Load(D, TMachineRegister.rT5, Offset);
end;

procedure TMacroAssembler.StoreIndexed(S, Base, Index: TMachineRegister; Offset: LongInt);
begin
  AddressOf(TMachineRegister.rT5, Base, Index);
  Store(S, TMachineRegister.rT5, Offset);
end;

procedure TMacroAssembler.AddressOf(D, Base, Index: TMachineRegister);
begin
  Emit($8B000800 or LongWord(kNumbers[Index]) shl 16 or LongWord(kNumbers[Base]) shl 5 or kNumbers[D]);
end;

{ --- arithmetic --- }

procedure TMacroAssembler.Add64(D, S: TMachineRegister);
begin
  Emit($8B000000 or LongWord(kNumbers[S]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.AddImm64(D: TMachineRegister; Value: LongInt);
begin
  if (Value >= 0) and (Value < 4096) then
    Emit($91000000 or LongWord(Value) shl 10 or LongWord(kNumbers[D]) shl 5 or kNumbers[D])
  else if (Value < 0) and (Value > -4096) then
    Emit($D1000000 or LongWord(-Value) shl 10 or LongWord(kNumbers[D]) shl 5 or kNumbers[D])
  else
  begin
    MoveNumber(kX17, LongWord(Value));
    Emit($8B20C000 or LongWord(kX17) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
  end;
end;

procedure TMacroAssembler.Sub64(D, S: TMachineRegister);
begin
  Emit($CB000000 or LongWord(kNumbers[S]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.Add(D, S: TMachineRegister);
begin
  Emit($2B000000 or LongWord(kNumbers[S]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.Sub(D, S: TMachineRegister);
begin
  Emit($6B000000 or LongWord(kNumbers[S]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.Multiply(D, S: TMachineRegister; L: TLabel);
begin
  { smull x16, D, S: all 64 bits. They have to be the same as the lower half with its sign }
  Emit($9B207C00 or LongWord(kNumbers[S]) shl 16 or LongWord(kNumbers[D]) shl 5 or kX16);
  { cmp x16, w16, sxtw }
  Emit($EB30C21F);
  JumpIf(TCondition.cNotEqual, L);
  { mov D, w16 }
  Emit($2A1003E0 or kNumbers[D]);
end;

procedure TMacroAssembler.AddImm(D: TMachineRegister; Value: LongInt);
begin
  if (Value >= 0) and (Value < 4096) then
    Emit($31000000 or LongWord(Value) shl 10 or LongWord(kNumbers[D]) shl 5 or kNumbers[D])
  else if (Value < 0) and (Value > -4096) then
    Emit($71000000 or LongWord(-Value) shl 10 or LongWord(kNumbers[D]) shl 5 or kNumbers[D])
  else
  begin
    MoveNumber(kX16, LongWord(Value));
    Emit($2B000000 or LongWord(kX16) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
  end;
end;

procedure TMacroAssembler.And_(D, S: TMachineRegister);
begin
  Emit($0A000000 or LongWord(kNumbers[S]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.Or_(D, S: TMachineRegister);
begin
  Emit($2A000000 or LongWord(kNumbers[S]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.Xor_(D, S: TMachineRegister);
begin
  Emit($4A000000 or LongWord(kNumbers[S]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.AndImm(D: TMachineRegister; Value: LongWord);
begin
  MoveNumber(kX16, Value);
  Emit($0A000000 or LongWord(kX16) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

{ All three are cases of an instruction that moves a group of bits. }
procedure TMacroAssembler.ShiftLeft(D: TMachineRegister; Count: LongInt);
begin
  Emit($53000000 or LongWord((32 - Count) and 31) shl 16 or LongWord(31 - Count) shl 10 or
    LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.ShiftRight(D: TMachineRegister; Count: LongInt);
begin
  Emit($53007C00 or LongWord(Count) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.ShiftRightSigned(D: TMachineRegister; Count: LongInt);
begin
  Emit($13007C00 or LongWord(Count) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.ShiftLeftByT1(D: TMachineRegister);
begin
  Emit($1AC02000 or LongWord(kNumbers[TMachineRegister.rT1]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.ShiftRightByT1(D: TMachineRegister);
begin
  Emit($1AC02400 or LongWord(kNumbers[TMachineRegister.rT1]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

procedure TMacroAssembler.ShiftRightSignedByT1(D: TMachineRegister);
begin
  Emit($1AC02800 or LongWord(kNumbers[TMachineRegister.rT1]) shl 16 or LongWord(kNumbers[D]) shl 5 or kNumbers[D]);
end;

{ --- comparisons and jumps --- }

{ A comparison is a difference that goes nowhere. }
procedure TMacroAssembler.Compare(A, B: TMachineRegister);
begin
  Emit($6B000000 or LongWord(kNumbers[B]) shl 16 or LongWord(kNumbers[A]) shl 5 or kNothing);
end;

procedure TMacroAssembler.CompareImm(A: TMachineRegister; Value: LongWord);
begin
  if Value < 4096 then
    Emit($71000000 or Value shl 10 or LongWord(kNumbers[A]) shl 5 or kNothing)
  else
  begin
    MoveNumber(kX16, Value);
    Emit($6B000000 or LongWord(kX16) shl 16 or LongWord(kNumbers[A]) shl 5 or kNothing);
  end;
end;

procedure TMacroAssembler.CompareAt(A, Base: TMachineRegister; Offset: LongInt);
begin
  MemoryOp($B8400000, 2, kX16, kNumbers[Base], Offset);
  Emit($6B000000 or LongWord(kX16) shl 16 or LongWord(kNumbers[A]) shl 5 or kNothing);
end;

procedure TMacroAssembler.TestImm(A: TMachineRegister; Bits: LongWord);
begin
  { the lowest ones, as many as there are }
  if Bits and (Bits + 1) = 0 then
    Emit($7200001F or LongWord(PopCnt(Bits) - 1) shl 10 or LongWord(kNumbers[A]) shl 5)
  else
  begin
    MoveNumber(kX16, Bits);
    Emit($6A00001F or LongWord(kX16) shl 16 or LongWord(kNumbers[A]) shl 5);
  end;
end;

procedure TMacroAssembler.Compare64(A, B: TMachineRegister);
begin
  Emit($EB00001F or LongWord(kNumbers[B]) shl 16 or LongWord(kNumbers[A]) shl 5);
end;

procedure TMacroAssembler.TestZero64(A: TMachineRegister);
begin
  Emit($EA00001F or LongWord(kNumbers[A]) shl 16 or LongWord(kNumbers[A]) shl 5);
end;

{ The place is written down before the instruction, which must not move to the beginning meanwhile: then all of it is of
  no use anyway. }
procedure TMacroAssembler.Jump(L: TLabel);
begin
  AddJump(L);
  Emit($14000000);
end;

procedure TMacroAssembler.JumpIf(Condition: TCondition; L: TLabel);
begin
  AddJump(L);
  Emit($54000000 or kConditions[Condition]);
end;

procedure TMacroAssembler.JumpIfZero(A: TMachineRegister; L: TLabel);
begin
  CompareImm(A, 0);
  JumpIf(TCondition.cEqual, L);
end;

procedure TMacroAssembler.JumpTo(R: TMachineRegister);
begin
  Emit($D61F0000 or LongWord(kNumbers[R]) shl 5);
end;

procedure TMacroAssembler.CallCode(Target: PByte);
begin
  Emit($94000000 or LongWord(SarInt64(Target - (FCode + FPosition), 2) and $3FFFFFF));
end;

procedure TMacroAssembler.JumpToCode(Target: PByte);
begin
  Emit($14000000 or LongWord(SarInt64(Target - (FCode + FPosition), 2) and $3FFFFFF));
end;

procedure TMacroAssembler.ReturnFromCode;
begin
  Emit($D65F03C0);
end;

{ --- from Pascal and to it --- }

procedure TMacroAssembler.EnterFromPascal;
begin
  { stp x29, x30, [sp, #-64]!; mov x29, sp }
  Emit($A9BC7BFD);
  Emit($910003FD);
  { stp x19, x20, [sp, #16]; stp x21, x22, [sp, #32]; str x23, [sp, #48] }
  Emit($A90153F3);
  Emit($A9025BF5);
  Emit($F9001BF7);
  { mov x22, x0; mov x0, x1; mov x23, x2 }
  Emit($AA0003F6);
  Emit($AA0103E0);
  Emit($AA0203F7);
end;

procedure TMacroAssembler.LeaveToPascal;
begin
  { ldp x19, x20, [sp, #16]; ldp x21, x22, [sp, #32]; ldr x23, [sp, #48]; ldp x29, x30, [sp], #64; ret }
  Emit($A94153F3);
  Emit($A9425BF5);
  Emit($F9401BF7);
  Emit($A8C47BFD);
  Emit($D65F03C0);
end;

{ The return address is in a register, which the function would lose. }
procedure TMacroAssembler.CallPascal(Slot: LongInt);
begin
  { stp x29, x30, [sp, #-16]! }
  Emit($A9BF7BFD);
  MemoryOp($F8400000, 3, kX16, kNumbers[TMachineRegister.rRoot], Slot);
  { mov x1, x0; mov x0, x22; mov w2, w19; blr x16 }
  Emit($AA0003E1);
  Emit($AA1603E0);
  Emit($2A1303E2);
  Emit($D63F0200);
  { ldp x29, x30, [sp], #16 }
  Emit($A8C17BFD);
end;

procedure TMacroAssembler.TakeReturnAddress(D: TMachineRegister);
begin
  Emit($AA0003E0 or LongWord(kReturn) shl 16 or kNumbers[D]);
end;

procedure TMacroAssembler.DropReturnAddress;
begin
end;
