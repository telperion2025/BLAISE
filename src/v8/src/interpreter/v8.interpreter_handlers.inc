{ v8.interpreter_handlers - what each bytecode does. It is there three times, for operands of 1, 2 and 4 bytes: kZ is
  their size, and UO and RO read them without and with a sign. After Chromium 150's
  v8/src/interpreter/interpreter-generator.cc. Copyright 2015 the V8 project authors. Pascal version copyright (c) 2026
  telperion2025. BSD licence, see licences/v8.txt. }

      { --- values --- }
      TBytecode.kLdar:
        begin
          Acc := Regs[-RO(PC + 1)];
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kLdaZero:
        begin
          Acc := 0;
          Inc(PC);
        end;
      TBytecode.kLdaSmi:
        begin
          Value := RO(PC + 1);
          Acc := Smi(Value);
          if (kZ = 4) and not IsValidSmi(Value) then
            Acc := NewHeapNumber(Value);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kLdaUndefined:
        begin
          Acc := UndefinedValue;
          Inc(PC);
        end;
      TBytecode.kLdaNull:
        begin
          Acc := NullValue;
          Inc(PC);
        end;
      TBytecode.kLdaTheHole:
        begin
          Acc := TheHoleValue;
          Inc(PC);
        end;
      TBytecode.kLdaTrue:
        begin
          Acc := TrueValue;
          Inc(PC);
        end;
      TBytecode.kLdaFalse:
        begin
          Acc := FalseValue;
          Inc(PC);
        end;
      TBytecode.kLdaConstant:
        begin
          Acc := Constants[UO(PC + 1)];
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kStar:
        begin
          Regs[-RO(PC + 1)] := Acc;
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kMov:
        begin
          Regs[-RO(PC + 1 + kZ)] := Regs[-RO(PC + 1)];
          Inc(PC, 1 + 2 * kZ);
        end;

      { --- variables --- }
      TBytecode.kLdaContextSlotNoCell, TBytecode.kLdaContextSlot, TBytecode.kLdaImmutableContextSlot:
        begin
          A := Regs[-RO(PC + 1)];
          for Value := 1 to UO(PC + 1 + 2 * kZ) do
            A := FixedArray(A).Items[kContextPrevious];
          Acc := FixedArray(A).Items[UO(PC + 1 + kZ)];
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kLdaCurrentContextSlotNoCell, TBytecode.kLdaCurrentContextSlot,
      TBytecode.kLdaImmutableCurrentContextSlot:
        begin
          Acc := FixedArray(Base[kFrameContext]).Items[UO(PC + 1)];
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kStaContextSlotNoCell, TBytecode.kStaContextSlot:
        begin
          A := Regs[-RO(PC + 1)];
          for Value := 1 to UO(PC + 1 + 2 * kZ) do
            A := FixedArray(A).Items[kContextPrevious];
          FixedArray(A).Items[UO(PC + 1 + kZ)] := Acc;
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kStaCurrentContextSlotNoCell, TBytecode.kStaCurrentContextSlot:
        begin
          FixedArray(Base[kFrameContext]).Items[UO(PC + 1)] := Acc;
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kPushContext:
        begin
          Regs[-RO(PC + 1)] := Base[kFrameContext];
          Base[kFrameContext] := Acc;
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kPopContext:
        begin
          Base[kFrameContext] := Regs[-RO(PC + 1)];
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kLdaGlobal, TBytecode.kLdaGlobalInsideTypeof:
        begin
          Acc := LoadGlobal(Constants[UO(PC + 1)], @Feedback[UO(PC + 1 + kZ)],
            TBytecode(PC^) = TBytecode.kLdaGlobalInsideTypeof);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kStaGlobal:
        begin
          StoreGlobal(Constants[UO(PC + 1)], Acc, @Feedback[UO(PC + 1 + kZ)],
            IsStrictStore(Base, UO(PC + 1 + kZ)));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kLdaLookupSlot, TBytecode.kLdaLookupSlotInsideTypeof:
        begin
          Acc := LoadLookupSlot(Base[kFrameContext], Constants[UO(PC + 1)],
            TBytecode(PC^) = TBytecode.kLdaLookupSlotInsideTypeof, A);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kLdaLookupContextSlotNoCell, TBytecode.kLdaLookupContextSlot,
      TBytecode.kLdaLookupContextSlotNoCellInsideTypeof, TBytecode.kLdaLookupContextSlotInsideTypeof:
        begin
          A := ContextWithoutExtensions(Base[kFrameContext], UO(PC + 1 + 2 * kZ));
          if A <> 0 then
            Acc := FixedArray(A).Items[UO(PC + 1 + kZ)]
          else
            Acc := LoadLookupSlot(Base[kFrameContext], Constants[UO(PC + 1)], TBytecode(PC^) in
              [TBytecode.kLdaLookupContextSlotNoCellInsideTypeof, TBytecode.kLdaLookupContextSlotInsideTypeof], A);
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kLdaLookupGlobalSlot, TBytecode.kLdaLookupGlobalSlotInsideTypeof:
        begin
          if ContextWithoutExtensions(Base[kFrameContext], UO(PC + 1 + 2 * kZ)) <> 0 then
            Acc := LoadGlobal(Constants[UO(PC + 1)], @Feedback[UO(PC + 1 + kZ)],
              TBytecode(PC^) = TBytecode.kLdaLookupGlobalSlotInsideTypeof)
          else
            Acc := LoadLookupSlot(Base[kFrameContext], Constants[UO(PC + 1)],
              TBytecode(PC^) = TBytecode.kLdaLookupGlobalSlotInsideTypeof, A);
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kStaLookupSlot:
        begin
          Acc := StoreLookupSlot(Base[kFrameContext], Constants[UO(PC + 1)], Acc, PC[1 + kZ] and 1 <> 0,
            PC[1 + kZ] and kLookupHoisting <> 0);
          Inc(PC, 2 + kZ);
        end;
      TBytecode.kLdaModuleVariable:
        begin
          Acc := ModuleCell(Base[kFrameContext], RO(PC + 1), UO(PC + 1 + kZ))^;
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kStaModuleVariable:
        begin
          ModuleCell(Base[kFrameContext], RO(PC + 1), UO(PC + 1 + kZ))^ := Acc;
          Inc(PC, 1 + 2 * kZ);
        end;

      { --- properties --- }
      TBytecode.kGetNamedProperty:
        begin
          A := Regs[-RO(PC + 1)];
          Slot := @Feedback[UO(PC + 1 + 2 * kZ)];
          if (A and 1 <> 0) and (Slot^ = PTagged(At(A))^) and (Slot[1] and 15 = 0) then
            { a field in the object itself }
            Acc := PTagged(At(A))[Slot[1] shr 4]
          else
            Acc := LoadNamed(A, Constants[UO(PC + 1 + kZ)], Slot);
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kGetNamedPropertyFromSuper:
        begin
          Acc := LoadFromSuper(Regs[-RO(PC + 1)], Acc, Constants[UO(PC + 1 + kZ)]);
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kGetKeyedProperty:
        begin
          Acc := LoadKeyed(Regs[-RO(PC + 1)], Acc, @Feedback[UO(PC + 1 + kZ)]);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kGetEnumeratedKeyedProperty:
        begin
          Acc := LoadKeyed(Regs[-RO(PC + 1)], Acc, @Feedback[UO(PC + 1 + 3 * kZ)]);
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kGetPrivateField:
        begin
          A := Regs[-RO(PC + 1)];
          for Value := 1 to UO(PC + 1 + 2 * kZ) do
            A := FixedArray(A).Items[kContextPrevious];
          Acc := LoadPrivate(Regs[-RO(PC + 1 + 3 * kZ)], FixedArray(A).Items[UO(PC + 1 + kZ)]);
          Inc(PC, 1 + 5 * kZ);
        end;
      TBytecode.kSetPrivateField:
        begin
          A := Regs[-RO(PC + 1)];
          for Value := 1 to UO(PC + 1 + 2 * kZ) do
            A := FixedArray(A).Items[kContextPrevious];
          StorePrivate(Regs[-RO(PC + 1 + 3 * kZ)], FixedArray(A).Items[UO(PC + 1 + kZ)], Acc);
          Inc(PC, 1 + 5 * kZ);
        end;
      TBytecode.kSetNamedProperty:
        begin
          A := Regs[-RO(PC + 1)];
          Slot := @Feedback[UO(PC + 1 + 2 * kZ)];
          if (A and 1 <> 0) and (Slot^ = PTagged(At(A))^) and (Slot[1] and 15 = 0) then
            PTagged(At(A))[Slot[1] shr 4] := Acc
          else
            StoreNamed(A, Constants[UO(PC + 1 + kZ)], Acc, Slot, IsStrictStore(Base, UO(PC + 1 + 2 * kZ)));
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kDefineNamedOwnProperty:
        begin
          DefineNamedOwn(Regs[-RO(PC + 1)], Constants[UO(PC + 1 + kZ)], Acc, @Feedback[UO(PC + 1 + 2 * kZ)]);
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kSetKeyedProperty:
        begin
          StoreKeyed(Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)], Acc, @Feedback[UO(PC + 1 + 2 * kZ)],
            IsStrictStore(Base, UO(PC + 1 + 2 * kZ)));
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kDefineKeyedOwnProperty:
        begin
          DefineKeyed(Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)], Acc, PC[1 + 2 * kZ]);
          Inc(PC, 2 + 3 * kZ);
        end;
      TBytecode.kDefineKeyedOwnPropertyInLiteral:
        begin
          DefineKeyedInLiteral(Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)], Acc, PC[1 + 2 * kZ]);
          Inc(PC, 2 + 3 * kZ);
        end;
      TBytecode.kStaInArrayLiteral:
        begin
          StoreInArrayLiteral(Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)], Acc);
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kSetPrototypeProperties:
        begin
          SetPrototypeProperties(Acc, Constants[UO(PC + 1)], Base[kFrameContext], FixedArray(Feedback[-1]),
            UO(PC + 1 + kZ));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kDeletePropertyStrict, TBytecode.kDeletePropertySloppy:
        begin
          Acc := DeleteKeyed(Regs[-RO(PC + 1)], Acc, TBytecode(PC^) = TBytecode.kDeletePropertyStrict);
          Inc(PC, 1 + kZ);
        end;

      { --- operators --- }
      TBytecode.kAdd:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
          begin
            Wide := Int64(LongInt(A)) + LongInt(Acc);
            if Wide = LongInt(Wide) then
              Acc := TTagged(LongWord(Wide))
            else
              Acc := NewHeapNumber(Wide div 2);
          end
          else if IsHeapNumber(A) and IsHeapNumber(Acc) then
            Acc := NewNumber(PHeapNumber(At(A)).Value + PHeapNumber(At(Acc)).Value)
          else
            Acc := Add(A, Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kAdd_StringConstant_Internalize:
        begin
          Acc := Add(Regs[-RO(PC + 1)], Acc);
          if IsString(Acc) then
            Acc := Internalize(Acc);
          Inc(PC, 2 + 2 * kZ);
        end;
      TBytecode.kSub:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
          begin
            Wide := Int64(LongInt(A)) - LongInt(Acc);
            if Wide = LongInt(Wide) then
              Acc := TTagged(LongWord(Wide))
            else
              Acc := NewHeapNumber(Wide div 2);
          end
          else if IsHeapNumber(A) and IsHeapNumber(Acc) then
            Acc := NewNumber(PHeapNumber(At(A)).Value - PHeapNumber(At(Acc)).Value)
          else
            Acc := Arithmetic(TArithmetic.kSubtract, A, Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kMul:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
          begin
            Wide := Int64(SmiValue(A)) * SmiValue(Acc);
            if Wide = 0 then
            begin
              if LongInt(A or Acc) < 0 then
                Acc := MinusZeroValue
              else
                Acc := 0;
            end
            else
              Acc := NewNumberFromInt(Wide);
          end
          else if IsHeapNumber(A) and IsHeapNumber(Acc) then
            Acc := NewNumber(PHeapNumber(At(A)).Value * PHeapNumber(At(Acc)).Value)
          else
            Acc := Arithmetic(TArithmetic.kMultiply, A, Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kDiv:
        begin
          Acc := Arithmetic(TArithmetic.kDivide, Regs[-RO(PC + 1)], Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kMod:
        begin
          A := Regs[-RO(PC + 1)];
          if ((A or Acc) and 1 = 0) and (LongInt(A) > 0) and (LongInt(Acc) > 0) then
            Acc := Smi(SmiValue(A) mod SmiValue(Acc))
          else
            Acc := Arithmetic(TArithmetic.kModulus, A, Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kExp:
        begin
          Acc := Arithmetic(TArithmetic.kExponentiate, Regs[-RO(PC + 1)], Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kBitwiseOr:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := A or Acc
          else
            Acc := Arithmetic(TArithmetic.kBitwiseOr, A, Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kBitwiseXor:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := A xor Acc
          else
            Acc := Arithmetic(TArithmetic.kBitwiseXor, A, Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kBitwiseAnd:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := A and Acc
          else
            Acc := Arithmetic(TArithmetic.kBitwiseAnd, A, Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kShiftLeft:
        begin
          Acc := Arithmetic(TArithmetic.kShiftLeft, Regs[-RO(PC + 1)], Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kShiftRight:
        begin
          Acc := Arithmetic(TArithmetic.kShiftRight, Regs[-RO(PC + 1)], Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kShiftRightLogical:
        begin
          Acc := Arithmetic(TArithmetic.kShiftRightLogical, Regs[-RO(PC + 1)], Acc);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kAddSmi:
        begin
          Value := RO(PC + 1);
          if Acc and 1 = 0 then
            Acc := NewNumberFromInt(Int64(SmiValue(Acc)) + Value)
          else
            Acc := Add(Acc, NewNumberFromInt(Value));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kSubSmi:
        begin
          Value := RO(PC + 1);
          if Acc and 1 = 0 then
            Acc := NewNumberFromInt(Int64(SmiValue(Acc)) - Value)
          else
            Acc := Arithmetic(TArithmetic.kSubtract, Acc, NewNumberFromInt(Value));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kMulSmi, TBytecode.kDivSmi, TBytecode.kModSmi, TBytecode.kExpSmi:
        begin
          Acc := Arithmetic(TArithmetic(Ord(TArithmetic.kMultiply) + Ord(PC^) - Ord(TBytecode.kMulSmi)), Acc,
            NewNumberFromInt(RO(PC + 1)));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kBitwiseOrSmi:
        begin
          Value := RO(PC + 1);
          if (Acc and 1 = 0) and ((kZ < 4) or IsValidSmi(Value)) then
            Acc := Acc or Smi(Value)
          else
            Acc := Arithmetic(TArithmetic.kBitwiseOr, Acc, NewNumberFromInt(Value));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kBitwiseXorSmi:
        begin
          Acc := Arithmetic(TArithmetic.kBitwiseXor, Acc, NewNumberFromInt(RO(PC + 1)));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kBitwiseAndSmi:
        begin
          Value := RO(PC + 1);
          if (Acc and 1 = 0) and ((kZ < 4) or IsValidSmi(Value)) then
            Acc := Acc and Smi(Value)
          else
            Acc := Arithmetic(TArithmetic.kBitwiseAnd, Acc, NewNumberFromInt(Value));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kShiftLeftSmi, TBytecode.kShiftRightSmi, TBytecode.kShiftRightLogicalSmi:
        begin
          Acc := Arithmetic(TArithmetic(Ord(TArithmetic.kShiftLeft) + Ord(PC^) - Ord(TBytecode.kShiftLeftSmi)), Acc,
            NewNumberFromInt(RO(PC + 1)));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kInc:
        begin
          if Acc and 1 = 0 then
            Acc := NewNumberFromInt(Int64(SmiValue(Acc)) + 1)
          else
            Acc := Increment(Acc, 1);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kDec:
        begin
          if Acc and 1 = 0 then
            Acc := NewNumberFromInt(Int64(SmiValue(Acc)) - 1)
          else
            Acc := Increment(Acc, -1);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kNegate:
        begin
          Acc := Negate(Acc);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kBitwiseNot:
        begin
          if Acc and 1 = 0 then
            Acc := Smi(not SmiValue(Acc))
          else
            Acc := BitwiseNot(Acc);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kToBooleanLogicalNot:
        begin
          Acc := ToBoolean_(not ToBoolean(Acc));
          Inc(PC);
        end;
      TBytecode.kLogicalNot:
        begin
          if Acc = TrueValue then
            Acc := FalseValue
          else
            Acc := TrueValue;
          Inc(PC);
        end;
      TBytecode.kTypeOf:
        begin
          Acc := ObjectTypeOf(Acc);
          Inc(PC, 1 + kZ);
        end;

      { --- comparisons --- }
      TBytecode.kTestReferenceEqual:
        begin
          Acc := ToBoolean_(Acc = Regs[-RO(PC + 1)]);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kTestUndetectable:
        begin
          Acc := ToBoolean_(IsNullish(Acc));
          Inc(PC);
        end;
      TBytecode.kTestNull:
        begin
          Acc := ToBoolean_(Acc = NullValue);
          Inc(PC);
        end;
      TBytecode.kTestUndefined:
        begin
          Acc := ToBoolean_(Acc = UndefinedValue);
          Inc(PC);
        end;
      TBytecode.kTestTypeOf:
        begin
          Acc := ToBoolean_(HasTypeOf(Acc, TTypeOfFlag(PC[1])));
          Inc(PC, 2);
        end;
      { in the last byte, which is never wider, V8 counts kinds of values }
      TBytecode.kTestEqual:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := ToBoolean_(A = Acc)
          else
            Acc := ToBoolean_(LooseEquals(A, Acc));
          Inc(PC, 2 + kZ);
        end;
      TBytecode.kTestEqualStrict:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := ToBoolean_(A = Acc)
          else
            Acc := ToBoolean_(StrictEquals(A, Acc));
          Inc(PC, 2 + kZ);
        end;
      TBytecode.kTestLessThan:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := ToBoolean_(LongInt(A) < LongInt(Acc))
          else
            Acc := ToBoolean_(CompareValues(A, Acc) = kLess);
          Inc(PC, 2 + kZ);
        end;
      TBytecode.kTestGreaterThan:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := ToBoolean_(LongInt(A) > LongInt(Acc))
          else
            Acc := ToBoolean_(CompareValues(A, Acc) = kGreater);
          Inc(PC, 2 + kZ);
        end;
      TBytecode.kTestLessThanOrEqual:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := ToBoolean_(LongInt(A) <= LongInt(Acc))
          else
            Acc := ToBoolean_(CompareValues(A, Acc) <= kEqual);
          Inc(PC, 2 + kZ);
        end;
      TBytecode.kTestGreaterThanOrEqual:
        begin
          A := Regs[-RO(PC + 1)];
          if (A or Acc) and 1 = 0 then
            Acc := ToBoolean_(LongInt(A) >= LongInt(Acc))
          else
          begin
            Value := CompareValues(A, Acc);
            Acc := ToBoolean_((Value = kEqual) or (Value = kGreater));
          end;
          Inc(PC, 2 + kZ);
        end;
      TBytecode.kTestInstanceOf:
        begin
          Acc := ToBoolean_(InstanceOf(Regs[-RO(PC + 1)], Acc));
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kTestIn:
        begin
          Acc := ToBoolean_(TestIn(Regs[-RO(PC + 1)], Acc));
          Inc(PC, 1 + 2 * kZ);
        end;

      { --- conversions --- }
      TBytecode.kToName:
        begin
          if not IsName(Acc) then
            Acc := ToName(Acc);
          Inc(PC);
        end;
      TBytecode.kToNumber:
        begin
          if Acc and 1 <> 0 then
            Acc := ToNumber(Acc);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kToNumeric:
        begin
          if Acc and 1 <> 0 then
            Acc := ToNumeric(Acc);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kToObject:
        begin
          Regs[-RO(PC + 1)] := ToObject(Acc);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kToString:
        begin
          Acc := ToString(Acc);
          Inc(PC);
        end;
      TBytecode.kToBoolean:
        begin
          Acc := ToBoolean_(ToBoolean(Acc));
          Inc(PC);
        end;

      { --- literals --- }
      TBytecode.kCreateRegExpLiteral:
        begin
          Acc := NewRegExpLiteral(Constants[UO(PC + 1)], unaligned(PWord(PC + 1 + 2 * kZ)^));
          Inc(PC, 3 + 2 * kZ);
        end;
      TBytecode.kCreateArrayLiteral:
        begin
          Acc := CreateArrayLiteral(Constants[UO(PC + 1)], @Feedback[UO(PC + 1 + kZ)]);
          Inc(PC, 2 + 2 * kZ);
        end;
      TBytecode.kCreateArrayFromIterable:
        begin
          A := IterableToList(Acc);
          Acc := NewArrayWithElements(A, FixedArray(A).Length);
          Inc(PC);
        end;
      TBytecode.kCreateEmptyArrayLiteral:
        begin
          Acc := NewArrayWithElements(EmptyFixedArray, 0);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kCreateObjectLiteral:
        begin
          Acc := CreateObjectLiteral(Constants[UO(PC + 1)], @Feedback[UO(PC + 1 + kZ)], PC[1 + 2 * kZ]);
          Inc(PC, 2 + 2 * kZ);
        end;
      TBytecode.kCreateEmptyObjectLiteral:
        begin
          Acc := NewPlainObject;
          Inc(PC);
        end;
      TBytecode.kCloneObject:
        begin
          Acc := CloneObject(Regs[-RO(PC + 1)], PC[1 + kZ]);
          Inc(PC, 2 + 2 * kZ);
        end;
      TBytecode.kGetTemplateObject:
        begin
          Acc := GetTemplateObject(Constants[UO(PC + 1)]);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kCreateClosure:
        begin
          Acc := NewFunction(Constants[UO(PC + 1)], Base[kFrameContext],
            FixedArray(Feedback[-1]).Items[UO(PC + 1 + kZ)]);
          Inc(PC, 2 + 2 * kZ);
        end;
      TBytecode.kCreateBlockContext:
        begin
          Acc := NewContext(TInstanceType.BLOCK_CONTEXT, Constants[UO(PC + 1)], Base[kFrameContext]);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kCreateCatchContext:
        begin
          Acc := NewContext(TInstanceType.CATCH_CONTEXT, Constants[UO(PC + 1 + kZ)], Base[kFrameContext]);
          FixedArray(Acc).Items[kContextExtension] := Regs[-RO(PC + 1)];
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kCreateFunctionContext, TBytecode.kCreateFunctionContextWithCells:
        begin
          Acc := NewContext(TInstanceType.FUNCTION_CONTEXT, Constants[UO(PC + 1)], Base[kFrameContext]);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kCreateEvalContext:
        begin
          Acc := NewContext(TInstanceType.EVAL_CONTEXT, Constants[UO(PC + 1)], Base[kFrameContext]);
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kCreateWithContext:
        begin
          Acc := NewContext(TInstanceType.WITH_CONTEXT, Constants[UO(PC + 1 + kZ)], Base[kFrameContext]);
          FixedArray(Acc).Items[kContextExtension] := Regs[-RO(PC + 1)];
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kCreateMappedArguments:
        begin
          Acc := NewSloppyArguments(Base);
          Inc(PC);
        end;
      TBytecode.kCreateUnmappedArguments:
        begin
          Acc := NewStrictArguments(Base);
          Inc(PC);
        end;
      TBytecode.kCreateRestParameter:
        begin
          Acc := NewRestParameter(Base);
          Inc(PC);
        end;

      { --- jumps --- }
      TBytecode.kJump:
        Inc(PC, UO(PC + 1));
      TBytecode.kJumpConstant:
        Inc(PC, SmiValue(Constants[UO(PC + 1)]));
      TBytecode.kJumpLoop:
        begin
          Dec(PC, UO(PC + 1));
          if IsTerminating then
            Throw(NullValue);
        end;
      TBytecode.kJumpIfTrue:
        if Acc = TrueValue then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfFalse:
        if Acc = FalseValue then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfToBooleanTrue:
        if (Acc = TrueValue) or (Acc <> FalseValue) and ToBoolean(Acc) then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfToBooleanFalse:
        if (Acc = FalseValue) or (Acc <> TrueValue) and not ToBoolean(Acc) then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfNull:
        if Acc = NullValue then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfNotNull:
        if Acc <> NullValue then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfUndefined:
        if Acc = UndefinedValue then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfNotUndefined:
        if Acc <> UndefinedValue then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfUndefinedOrNull:
        if (Acc = UndefinedValue) or (Acc = NullValue) then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfJSReceiver:
        if IsReceiver(Acc) then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfTrueConstant:
        if Acc = TrueValue then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfFalseConstant:
        if Acc = FalseValue then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfToBooleanTrueConstant:
        if ToBoolean(Acc) then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfToBooleanFalseConstant:
        if not ToBoolean(Acc) then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfNullConstant:
        if Acc = NullValue then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfNotNullConstant:
        if Acc <> NullValue then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfUndefinedConstant:
        if Acc = UndefinedValue then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfNotUndefinedConstant:
        if Acc <> UndefinedValue then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfUndefinedOrNullConstant:
        if (Acc = UndefinedValue) or (Acc = NullValue) then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfJSReceiverConstant:
        if IsReceiver(Acc) then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + kZ);
      TBytecode.kJumpIfForInDone:
        if Regs[-RO(PC + 1 + kZ)] = Regs[-RO(PC + 1 + 2 * kZ)] then
          Inc(PC, UO(PC + 1))
        else
          Inc(PC, 1 + 3 * kZ);
      TBytecode.kJumpIfForInDoneConstant:
        if Regs[-RO(PC + 1 + kZ)] = Regs[-RO(PC + 1 + 2 * kZ)] then
          Inc(PC, SmiValue(Constants[UO(PC + 1)]))
        else
          Inc(PC, 1 + 3 * kZ);
      TBytecode.kSwitchOnSmiNoFeedback:
        begin
          Value := SmiValue(Acc) - RO(PC + 1 + 2 * kZ);
          if (Value >= 0) and (Value < LongInt(UO(PC + 1 + kZ))) and
            (Constants[LongInt(UO(PC + 1)) + Value] <> TheHoleValue) then
            Inc(PC, SmiValue(Constants[LongInt(UO(PC + 1)) + Value]))
          else
            Inc(PC, 1 + 3 * kZ);
        end;

      { --- loops over objects --- }
      TBytecode.kForInEnumerate:
        begin
          Acc := ForInEnumerate(Regs[-RO(PC + 1)]);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kForInPrepare:
        begin
          Value := -RO(PC + 1);
          Regs[Value] := Acc;
          A := ForInKeys(Acc);
          Regs[Value + 1] := A;
          Regs[Value + 2] := Smi(FixedArray(A).Length);
          Acc := 0;
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kForInNext:
        begin
          Value := -RO(PC + 1 + 2 * kZ);
          A := Regs[-RO(PC + 1)];
          Acc := FixedArray(Regs[Value + 1]).Items[SmiValue(Regs[-RO(PC + 1 + kZ)])];
          if PTagged(At(A))^ <> Regs[Value] then
            Acc := ForInFilter(A, Acc);
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kForInStep:
        begin
          Inc(Regs[-RO(PC + 1)], 2);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kForOfNext:
        begin
          Acc := ForOfNext(Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)]);
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kGetIterator:
        begin
          Acc := GetIterator(Regs[-RO(PC + 1)], @Feedback[UO(PC + 1 + kZ)]);
          Inc(PC, 1 + 3 * kZ);
        end;

      { --- errors --- }
      TBytecode.kSetPendingMessage:
        begin
          A := PendingMessage;
          PendingMessage := Acc;
          Acc := A;
          Inc(PC);
        end;
      TBytecode.kThrow, TBytecode.kReThrow:
        begin
          if TBytecode(PC^) = TBytecode.kThrow then
          begin
            ThrownValue := Acc;
            ThrownFrom := JSFunction(Base[kFrameClosure]).Shared;
            ThrownOffset := PC - @FrameBytecode(Base).Bytes;
          end;
          Throw(Acc);
        end;
      TBytecode.kThrowReferenceErrorIfHole:
        begin
          if Acc = TheHoleValue then
            ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kAccessedUninitializedVariable,
              Constants[UO(PC + 1)]);
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kThrowSuperNotCalledIfHole:
        begin
          if Acc = TheHoleValue then
            ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kSuperNotCalled);
          Inc(PC);
        end;
      TBytecode.kThrowSuperAlreadyCalledIfNotHole:
        begin
          if Acc <> TheHoleValue then
            ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kSuperAlreadyCalled);
          Inc(PC);
        end;
      TBytecode.kThrowIfNotSuperConstructor:
        begin
          A := Regs[-RO(PC + 1)];
          if not IsConstructor(A) then
            ThrowNotSuperConstructor(A, Base[kFrameClosure]);
          Inc(PC, 1 + kZ);
        end;

      { --- calls --- }
      TBytecode.kGetSuperConstructor:
        begin
          Regs[-RO(PC + 1)] := MapOf(Acc).Prototype;
          Inc(PC, 1 + kZ);
        end;
      TBytecode.kFindNonDefaultConstructorOrConstruct:
        begin
          Value := -RO(PC + 1 + 2 * kZ);
          Regs[Value] := ToBoolean_(FindNonDefaultConstructor(Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)], A));
          Regs[Value + 1] := A;
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kCallAnyReceiver, TBytecode.kCallProperty:
        begin
          Slot := @Regs[-RO(PC + 1 + kZ)];
          A := Regs[-RO(PC + 1)];
          Value := UO(PC + 1 + 2 * kZ) - 1;
          if PrepareCall(S, A, Slot^, Slot + 1, Value, 1 + 4 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kCallProperty0:
        begin
          if PrepareCall(S, Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)], nil, 0, 1 + 3 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kCallProperty1:
        begin
          S.Few[0] := Regs[-RO(PC + 1 + 2 * kZ)];
          if PrepareCall(S, Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)], @S.Few[0], 1, 1 + 4 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kCallProperty2:
        begin
          S.Few[0] := Regs[-RO(PC + 1 + 2 * kZ)];
          S.Few[1] := Regs[-RO(PC + 1 + 3 * kZ)];
          if PrepareCall(S, Regs[-RO(PC + 1)], Regs[-RO(PC + 1 + kZ)], @S.Few[0], 2, 1 + 5 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 5 * kZ);
        end;
      TBytecode.kCallUndefinedReceiver:
        begin
          Value := UO(PC + 1 + 2 * kZ);
          if PrepareCall(S, Regs[-RO(PC + 1)], UndefinedValue, @Regs[-RO(PC + 1 + kZ)], Value, 1 + 4 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kCallUndefinedReceiver0:
        begin
          if PrepareCall(S, Regs[-RO(PC + 1)], UndefinedValue, nil, 0, 1 + 2 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 2 * kZ);
        end;
      TBytecode.kCallUndefinedReceiver1:
        begin
          S.Few[0] := Regs[-RO(PC + 1 + kZ)];
          if PrepareCall(S, Regs[-RO(PC + 1)], UndefinedValue, @S.Few[0], 1, 1 + 3 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 3 * kZ);
        end;
      TBytecode.kCallUndefinedReceiver2:
        begin
          S.Few[0] := Regs[-RO(PC + 1 + kZ)];
          S.Few[1] := Regs[-RO(PC + 1 + 2 * kZ)];
          if PrepareCall(S, Regs[-RO(PC + 1)], UndefinedValue, @S.Few[0], 2, 1 + 4 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kCallWithSpread:
        begin
          Slot := @Regs[-RO(PC + 1 + kZ)];
          Value := UO(PC + 1 + 2 * kZ) - 1;
          S.List := SpreadLast(Slot + 1, Value);
          if PrepareCall(S, Regs[-RO(PC + 1)], Slot^, @FixedArray(S.List).Items[0], FixedArray(S.List).Length,
            1 + 4 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kCallRuntime:
        begin
          Acc := RunRuntimeFunction(TRuntimeFunctionId(unaligned(PWord(PC + 1)^)), @Regs[-RO(PC + 3)],
            UO(PC + 3 + kZ));
          Inc(PC, 3 + 2 * kZ);
        end;
      TBytecode.kCallRuntimeForPair:
        begin
          { the only one there is: LoadLookupSlotForCall }
          Slot := @Regs[-RO(PC + 3 + 2 * kZ)];
          Slot[0] := LoadLookupSlot(Base[kFrameContext], Regs[-RO(PC + 3)], False, A);
          Slot[1] := A;
          Inc(PC, 3 + 3 * kZ);
        end;
      TBytecode.kInvokeIntrinsic:
        begin
          Acc := RunRuntimeFunction(kIntrinsicFunctions[TIntrinsicId(PC[1])], @Regs[-RO(PC + 2)], UO(PC + 2 + kZ));
          Inc(PC, 2 + 2 * kZ);
        end;
      TBytecode.kCallJSRuntime:
        begin
          Value := UO(PC + 2 + kZ);
          if PrepareCall(S, FixedArray(CurrentNativeContext).Items[PC[1]], UndefinedValue,
            @Regs[-RO(PC + 2)], Value, 2 + 2 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 2 + 2 * kZ);
        end;
      TBytecode.kConstruct:
        begin
          Value := UO(PC + 1 + 2 * kZ);
          if PrepareConstruct(S, Regs[-RO(PC + 1)], Acc, @Regs[-RO(PC + 1 + kZ)], Value, 1 + 4 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kConstructWithSpread:
        begin
          Value := UO(PC + 1 + 2 * kZ);
          S.List := SpreadLast(@Regs[-RO(PC + 1 + kZ)], Value);
          if PrepareConstruct(S, Regs[-RO(PC + 1)], Acc, @FixedArray(S.List).Items[0], FixedArray(S.List).Length,
            1 + 4 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 4 * kZ);
        end;
      TBytecode.kConstructForwardAllArgs:
        begin
          S.List := FrameArguments(Base, 0);
          if PrepareConstruct(S, Regs[-RO(PC + 1)], Acc, @FixedArray(S.List).Items[0], FixedArray(S.List).Length,
            1 + 2 * kZ) then
            goto Reload;
          Acc := S.Accumulator;
          Inc(PC, 1 + 2 * kZ);
        end;

      { --- generators --- }
      TBytecode.kSuspendGenerator:
        begin
          SuspendGenerator(Regs[-RO(PC + 1)], Base, UO(PC + 1 + 2 * kZ), UO(PC + 1 + 3 * kZ),
            PC - PByte(@FrameBytecode(Base).Bytes[0]));
          goto Return_;
        end;
      TBytecode.kSwitchOnGeneratorState:
        begin
          A := Regs[-RO(PC + 1)];
          if A = UndefinedValue then
            Inc(PC, 1 + 3 * kZ)
          else
          begin
            Value := SmiValue(PJSGeneratorObject(At(A)).Continuation);
            PJSGeneratorObject(At(A)).Continuation := Smi(kGeneratorExecuting);
            Base[kFrameContext] := PJSGeneratorObject(At(A)).Context;
            Inc(PC, SmiValue(Constants[LongInt(UO(PC + 1 + kZ)) + Value]));
          end;
        end;
      TBytecode.kResumeGenerator:
        begin
          A := Regs[-RO(PC + 1)];
          RestoreRegisters(A, Base, UO(PC + 1 + 2 * kZ));
          Acc := PJSGeneratorObject(At(A)).Input;
          Inc(PC, 1 + 3 * kZ);
        end;

      TBytecode.kReturn:
        goto Return_;
      TBytecode.kDebugger:
        Inc(PC);
      TBytecode.kIncBlockCounter:
        Inc(PC, 1 + kZ);
      TBytecode.kStar15..TBytecode.kStar0:
        begin
          Base[Ord(TBytecode.kStar0) - Ord(PC^)] := Acc;
          Inc(PC);
        end;
