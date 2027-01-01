{ skia.lanes_arm64 - the loops of skia.lanes with NEON. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  x0, x1 and x2 are the parameters in their order, and x3 is Fours. Only v0 to v7 and v16 to v31 are used, because the
  others belong to the caller.

  fcvtl makes doubles of the lower two numbers in a register, and fcvtl2 of the upper two. NEON could round a product
  and a sum once by itself, but the results are to be the same on all processors to the last bit. }

procedure SkLanesLine(Dst, X, Line: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
  ldp s4, s5, [x2]
  fcvt d4, s4
  fcvt d5, s5
  dup v4.2d, v4.d[0]
  dup v5.2d, v5.d[0]
.LNext:
  ldr q0, [x1], #16
  fcvtl2 v1.2d, v0.4s
  fcvtl v0.2d, v0.2s
  fmul v0.2d, v0.2d, v4.2d
  fmul v1.2d, v1.2d, v4.2d
  fadd v0.2d, v0.2d, v5.2d
  fadd v1.2d, v1.2d, v5.2d
  fcvtn v0.2s, v0.2d
  fcvtn2 v0.4s, v1.2d
  str q0, [x0], #16
  subs x3, x3, #1
  b.ne .LNext
end;

procedure SkLanesAddScaled(Dst, X, Factor: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
  ldr s4, [x2]
  fcvt d4, s4
  dup v4.2d, v4.d[0]
.LNext:
  ldr q0, [x1], #16
  fcvtl2 v1.2d, v0.4s
  fcvtl v0.2d, v0.2s
  fmul v0.2d, v0.2d, v4.2d
  fmul v1.2d, v1.2d, v4.2d
  ldr q2, [x0]
  fcvtl2 v3.2d, v2.4s
  fcvtl v2.2d, v2.2s
  fadd v0.2d, v0.2d, v2.2d
  fadd v1.2d, v1.2d, v3.2d
  fcvtn v0.2s, v0.2d
  fcvtn2 v0.4s, v1.2d
  str q0, [x0], #16
  subs x3, x3, #1
  b.ne .LNext
end;

procedure SkLanesAddProduct(Dst, X, Y: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
.LNext:
  ldr q0, [x1], #16
  fcvtl2 v1.2d, v0.4s
  fcvtl v0.2d, v0.2s
  ldr q4, [x2], #16
  fcvtl2 v5.2d, v4.4s
  fcvtl v4.2d, v4.2s
  fmul v0.2d, v0.2d, v4.2d
  fmul v1.2d, v1.2d, v5.2d
  ldr q2, [x0]
  fcvtl2 v3.2d, v2.4s
  fcvtl v2.2d, v2.2s
  fadd v0.2d, v0.2d, v2.2d
  fadd v1.2d, v1.2d, v3.2d
  fcvtn v0.2s, v0.2d
  fcvtn2 v0.4s, v1.2d
  str q0, [x0], #16
  subs x3, x3, #1
  b.ne .LNext
end;

procedure SkLanesDither(Dst, X, Most: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
  ldur s4, [x1, #-4]
  fcvt d4, s4
  dup v4.2d, v4.d[0]
.LNext:
  ldr q0, [x1], #16
  fcvtl2 v1.2d, v0.4s
  fcvtl v0.2d, v0.2s
  fmul v0.2d, v0.2d, v4.2d
  fmul v1.2d, v1.2d, v4.2d
  ldr q2, [x0]
  fcvtl2 v3.2d, v2.4s
  fcvtl v2.2d, v2.2s
  fadd v0.2d, v0.2d, v2.2d
  fadd v1.2d, v1.2d, v3.2d
  fcvtn v0.2s, v0.2d
  fcvtn2 v0.4s, v1.2d
  // the second one if it is not less, and also if there is something that is no number
  ldr q6, [x2], #16
  fcmgt v7.4s, v6.4s, v0.4s
  bsl v7.16b, v0.16b, v6.16b
  fcmlt v5.4s, v7.4s, #0.0
  bic v0.16b, v7.16b, v5.16b
  str q0, [x0], #16
  subs x3, x3, #1
  b.ne .LNext
end;

procedure SkLanesLoad(Colors: PSingle; Src: PLongWord; Fours: PtrInt); assembler; nostackframe;
asm
  movz w4, #0x8081
  movk w4, #0x3B80, lsl #16
  dup v4.4s, w4
  movi v5.4s, #255
.LNext:
  ldr q3, [x1], #16
  // the lowest byte of each pixel is blue
  and v0.16b, v3.16b, v5.16b
  ushr v1.4s, v3.4s, #8
  and v1.16b, v1.16b, v5.16b
  ushr v2.4s, v3.4s, #16
  and v2.16b, v2.16b, v5.16b
  ushr v3.4s, v3.4s, #24
  scvtf v0.4s, v0.4s
  scvtf v1.4s, v1.4s
  scvtf v2.4s, v2.4s
  scvtf v3.4s, v3.4s
  fmul v0.4s, v0.4s, v4.4s
  fmul v1.4s, v1.4s, v4.4s
  fmul v2.4s, v2.4s, v4.4s
  fmul v3.4s, v3.4s, v4.4s
  str q0, [x0, #128]
  str q1, [x0, #64]
  str q3, [x0, #192]
  str q2, [x0], #16
  subs x2, x2, #1
  b.ne .LNext
end;

procedure SkLanesStore(Dst: PLongWord; Colors: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
  // 255, four times. What is no number becomes 255
  movz w4, #0x437F, lsl #16
  dup v4.4s, w4
.LNext:
  ldr q1, [x1, #128]
  fmul v1.4s, v1.4s, v4.4s
  fcmlt v2.4s, v1.4s, #0.0
  bic v1.16b, v1.16b, v2.16b
  fcmgt v2.4s, v4.4s, v1.4s
  bsl v2.16b, v1.16b, v4.16b
  fcvtns v2.4s, v2.4s
  mov v0.16b, v2.16b
  ldr q1, [x1, #64]
  fmul v1.4s, v1.4s, v4.4s
  fcmlt v2.4s, v1.4s, #0.0
  bic v1.16b, v1.16b, v2.16b
  fcmgt v2.4s, v4.4s, v1.4s
  bsl v2.16b, v1.16b, v4.16b
  fcvtns v2.4s, v2.4s
  shl v2.4s, v2.4s, #8
  orr v0.16b, v0.16b, v2.16b
  ldr q1, [x1]
  fmul v1.4s, v1.4s, v4.4s
  fcmlt v2.4s, v1.4s, #0.0
  bic v1.16b, v1.16b, v2.16b
  fcmgt v2.4s, v4.4s, v1.4s
  bsl v2.16b, v1.16b, v4.16b
  fcvtns v2.4s, v2.4s
  shl v2.4s, v2.4s, #16
  orr v0.16b, v0.16b, v2.16b
  ldr q1, [x1, #192]
  fmul v1.4s, v1.4s, v4.4s
  fcmlt v2.4s, v1.4s, #0.0
  bic v1.16b, v1.16b, v2.16b
  fcmgt v2.4s, v4.4s, v1.4s
  bsl v2.16b, v1.16b, v4.16b
  fcvtns v2.4s, v2.4s
  shl v2.4s, v2.4s, #24
  orr v0.16b, v0.16b, v2.16b
  str q0, [x0], #16
  add x1, x1, #16
  subs x2, x2, #1
  b.ne .LNext
end;

{ x2, x3 and x4 are the old values, x5 and x6 the pixels, and x10 is Count. The sums are in v0 to v2. }
procedure SkLanesBlur(Run: PSkBlurRun); assembler; nostackframe;
asm
  ldp x2, x3, [x0]
  ldp x4, x5, [x0, #16]
  ldp x6, x7, [x0, #32]
  ldp x8, x9, [x0, #48]
  ldr x10, [x0, #64]
  ldr w11, [x0, #72]
  dup v6.4s, w11
  ldp q0, q1, [x9]
  ldr q2, [x9, #32]
.LNext:
  // the four bytes of the pixel as four numbers
  ldr s3, [x5]
  uxtl v3.8h, v3.8b
  uxtl v3.4s, v3.4h
  add v0.4s, v0.4s, v3.4s
  add v1.4s, v1.4s, v0.4s
  add v2.4s, v2.4s, v1.4s
  // the upper 32 bits of the last sum times the factor
  umull v4.2d, v2.2s, v6.2s
  umull2 v5.2d, v2.4s, v6.4s
  uzp2 v4.4s, v4.4s, v5.4s
  xtn v4.4h, v4.4s
  xtn v4.8b, v4.8h
  str s4, [x6]
  // the sums lose what is too old, and hand on what they are now
  ldr q16, [x4]
  str q1, [x4], #16
  sub v2.4s, v2.4s, v16.4s
  ldr q17, [x3]
  str q0, [x3], #16
  sub v1.4s, v1.4s, v17.4s
  ldr q18, [x2]
  str q3, [x2], #16
  sub v0.4s, v0.4s, v18.4s
  add x5, x5, x7
  add x6, x6, x8
  subs x10, x10, #1
  b.ne .LNext
  stp q0, q1, [x9]
  str q2, [x9, #32]
end;
