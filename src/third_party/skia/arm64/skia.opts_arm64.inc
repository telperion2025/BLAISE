{ skia.opts_arm64 - the loops of skia.opts with NEON. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  x0 is Dst and x1 the second pointer. Only v0 to v7 and v16 to v31 are used, because the others belong to the caller.

  Eight pixels are taken apart into their channels, one register for each, and what is left goes pixel by pixel. What is
  left of Dst is Dst * (256 - Alpha) / 256. That is worked out as Dst * 256 - Dst * Alpha: both can be too large for 16
  bits, but their difference is not, and it comes out right. }

procedure SkMaskRow(Dst: PLongWord; Mask: PByte; Count: LongInt; Color: LongWord); assembler; nostackframe;
asm
  // the channels of the colour: v16 blue, v17 green, v18 red, v19 alpha, each eight times
  dup v16.8b, w3
  lsr w4, w3, #8
  dup v17.8b, w4
  lsr w4, w3, #16
  dup v18.8b, w4
  lsr w4, w3, #24
  dup v19.8b, w4
  // and all of it once, with 16 bits for each
  fmov s20, w3
  uxtl v20.8h, v20.8b
  subs w2, w2, #8
  b.lt .LRest
.LEight:
  ldr x4, [x1], #8
  // nothing is covered
  cbz x4, .LNext
  fmov d7, x4
  ld4 {v0.8b, v1.8b, v2.8b, v3.8b}, [x0]
  // Src := Color * (Mask + 1) / 256
  umull v4.8h, v7.8b, v16.8b
  uaddw v4.8h, v4.8h, v16.8b
  shrn v4.8b, v4.8h, #8
  umull v5.8h, v7.8b, v17.8b
  uaddw v5.8h, v5.8h, v17.8b
  shrn v5.8b, v5.8h, #8
  umull v6.8h, v7.8b, v18.8b
  uaddw v6.8h, v6.8h, v18.8b
  shrn v6.8b, v6.8h, #8
  umull v21.8h, v7.8b, v19.8b
  uaddw v21.8h, v21.8h, v19.8b
  shrn v7.8b, v21.8h, #8
  // v7 is its alpha now
  shll v22.8h, v0.8b, #8
  umlsl v22.8h, v0.8b, v7.8b
  shrn v0.8b, v22.8h, #8
  add v0.8b, v0.8b, v4.8b
  shll v22.8h, v1.8b, #8
  umlsl v22.8h, v1.8b, v7.8b
  shrn v1.8b, v22.8h, #8
  add v1.8b, v1.8b, v5.8b
  shll v22.8h, v2.8b, #8
  umlsl v22.8h, v2.8b, v7.8b
  shrn v2.8b, v22.8h, #8
  add v2.8b, v2.8b, v6.8b
  shll v22.8h, v3.8b, #8
  umlsl v22.8h, v3.8b, v7.8b
  shrn v3.8b, v22.8h, #8
  add v3.8b, v3.8b, v7.8b
  st4 {v0.8b, v1.8b, v2.8b, v3.8b}, [x0]
.LNext:
  add x0, x0, #32
  subs w2, w2, #8
  b.ge .LEight
.LRest:
  adds w2, w2, #8
  b.le .LDone
.LOne:
  ldrb w4, [x1], #1
  cbz w4, .LSkip
  add w4, w4, #1
  dup v0.8h, w4
  mul v0.8h, v0.8h, v20.8h
  ushr v0.8h, v0.8h, #8
  dup v1.8h, v0.h[3]
  ldr s2, [x0]
  uxtl v2.8h, v2.8b
  shl v3.8h, v2.8h, #8
  mls v3.8h, v2.8h, v1.8h
  ushr v3.8h, v3.8h, #8
  add v0.8h, v0.8h, v3.8h
  xtn v0.8b, v0.8h
  str s0, [x0]
.LSkip:
  add x0, x0, #4
  subs w2, w2, #1
  b.gt .LOne
.LDone:
end;

procedure SkSrcOverRow(Dst, Src: PLongWord; Count: LongInt); assembler; nostackframe;
asm
  subs w2, w2, #8
  b.lt .LRest
.LEight:
  ld4 {v4.8b, v5.8b, v6.8b, v7.8b}, [x1], #32
  // are all eight opaque, or all of them empty?
  fmov x4, d7
  cmn x4, #1
  b.eq .LCopy
  orr v16.8b, v4.8b, v5.8b
  orr v17.8b, v6.8b, v7.8b
  orr v16.8b, v16.8b, v17.8b
  fmov x4, d16
  cbz x4, .LNext
  ld4 {v0.8b, v1.8b, v2.8b, v3.8b}, [x0]
  // more than 255 is 255
  shll v22.8h, v0.8b, #8
  umlsl v22.8h, v0.8b, v7.8b
  shrn v0.8b, v22.8h, #8
  uqadd v4.8b, v0.8b, v4.8b
  shll v22.8h, v1.8b, #8
  umlsl v22.8h, v1.8b, v7.8b
  shrn v1.8b, v22.8h, #8
  uqadd v5.8b, v1.8b, v5.8b
  shll v22.8h, v2.8b, #8
  umlsl v22.8h, v2.8b, v7.8b
  shrn v2.8b, v22.8h, #8
  uqadd v6.8b, v2.8b, v6.8b
  shll v22.8h, v3.8b, #8
  umlsl v22.8h, v3.8b, v7.8b
  shrn v3.8b, v22.8h, #8
  uqadd v7.8b, v3.8b, v7.8b
.LCopy:
  st4 {v4.8b, v5.8b, v6.8b, v7.8b}, [x0]
.LNext:
  add x0, x0, #32
  subs w2, w2, #8
  b.ge .LEight
.LRest:
  adds w2, w2, #8
  b.le .LDone
.LOne:
  ldr s0, [x1], #4
  uxtl v1.8h, v0.8b
  dup v1.8h, v1.h[3]
  ldr s2, [x0]
  uxtl v2.8h, v2.8b
  shl v3.8h, v2.8h, #8
  mls v3.8h, v2.8h, v1.8h
  shrn v3.8b, v3.8h, #8
  uqadd v0.8b, v0.8b, v3.8b
  str s0, [x0], #4
  subs w2, w2, #1
  b.gt .LOne
.LDone:
end;

procedure SkColorRow(Dst: PLongWord; Count: LongInt; Color: LongWord); assembler; nostackframe;
asm
  // the colour four times, and its alpha
  dup v16.4s, w2
  lsr w3, w2, #24
  dup v17.16b, w3
  subs w1, w1, #4
  b.lt .LRest
.LFour:
  ldr q0, [x0]
  shll v1.8h, v0.8b, #8
  umlsl v1.8h, v0.8b, v17.8b
  shll2 v2.8h, v0.16b, #8
  umlsl2 v2.8h, v0.16b, v17.16b
  shrn v1.8b, v1.8h, #8
  shrn2 v1.16b, v2.8h, #8
  uqadd v1.16b, v1.16b, v16.16b
  str q1, [x0], #16
  subs w1, w1, #4
  b.ge .LFour
.LRest:
  adds w1, w1, #4
  b.le .LDone
.LOne:
  ldr s0, [x0]
  shll v1.8h, v0.8b, #8
  umlsl v1.8h, v0.8b, v17.8b
  shrn v1.8b, v1.8h, #8
  uqadd v1.8b, v1.8b, v16.8b
  str s1, [x0], #4
  subs w1, w1, #1
  b.gt .LOne
.LDone:
end;
