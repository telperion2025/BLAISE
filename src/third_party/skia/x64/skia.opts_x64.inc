{ skia.opts_x64 - the loops of skia.opts with SSE2. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Each begins by putting its parameters into the same registers on all systems, as Windows hands them over in others:
  r10 is Dst, r11 the second pointer, r8d Count and r9d Color. Only xmm0 to xmm5 are used, because the others belong to
  the caller on Windows.

  A channel has 16 bits while it is worked with, so two pixels fit into a register. What is left of Dst is
  Dst * (256 - Alpha) / 256. That is worked out as Dst * 256 - Dst * Alpha: both can be too large for 16 bits, but their
  difference is not, and it comes out right. }

{$asmmode intel}

procedure SkMaskRow(Dst: PLongWord; Mask: PByte; Count: LongInt; Color: LongWord); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r11, rdx
{$else}
  mov r10, rdi
  mov r11, rsi
  mov r8d, edx
  mov r9d, ecx
{$endif}
  pxor xmm5, xmm5
  // the colour, twice
  movd xmm4, r9d
  punpcklbw xmm4, xmm5
  punpcklqdq xmm4, xmm4
  // eight times 1
  pcmpeqw xmm3, xmm3
  psrlw xmm3, 15
  sub r8d, 2
  jl @@Last
@@Two:
  movzx eax, word ptr [r11]
  // nothing is covered
  test eax, eax
  jz @@Next
  // the first byte of the mask four times, and then the second one
  movd xmm0, eax
  punpcklbw xmm0, xmm5
  pshuflw xmm0, xmm0, $50
  pshufd xmm0, xmm0, $50
  // Src := Color * (Mask + 1) / 256
  paddw xmm0, xmm3
  pmullw xmm0, xmm4
  psrlw xmm0, 8
  // the alpha of each, four times
  pshuflw xmm1, xmm0, $FF
  pshufhw xmm1, xmm1, $FF
  movq xmm2, qword ptr [r10]
  punpcklbw xmm2, xmm5
  pmullw xmm1, xmm2
  psllw xmm2, 8
  psubw xmm2, xmm1
  psrlw xmm2, 8
  paddw xmm0, xmm2
  packuswb xmm0, xmm0
  movq qword ptr [r10], xmm0
@@Next:
  add r10, 8
  add r11, 2
  sub r8d, 2
  jge @@Two
@@Last:
  // one may be left
  add r8d, 2
  jle @@Done
  movzx eax, byte ptr [r11]
  test eax, eax
  jz @@Done
  movd xmm0, eax
  pshuflw xmm0, xmm0, 0
  paddw xmm0, xmm3
  pmullw xmm0, xmm4
  psrlw xmm0, 8
  pshuflw xmm1, xmm0, $FF
  movd xmm2, dword ptr [r10]
  punpcklbw xmm2, xmm5
  pmullw xmm1, xmm2
  psllw xmm2, 8
  psubw xmm2, xmm1
  psrlw xmm2, 8
  paddw xmm0, xmm2
  packuswb xmm0, xmm0
  movd dword ptr [r10], xmm0
@@Done:
end;

procedure SkSrcOverRow(Dst, Src: PLongWord; Count: LongInt); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r11, rdx
{$else}
  mov r10, rdi
  mov r11, rsi
  mov r8d, edx
{$endif}
  pxor xmm5, xmm5
  // all bits
  pcmpeqb xmm4, xmm4
  sub r8d, 4
  jl @@Rest
@@Four:
  movdqu xmm0, dqword ptr [r11]
  // are all four opaque? Then they are copied
  movdqa xmm1, xmm0
  pcmpeqb xmm1, xmm4
  pmovmskb eax, xmm1
  and eax, $8888
  cmp eax, $8888
  je @@Copy
  // are they all empty?
  movdqa xmm1, xmm0
  pcmpeqb xmm1, xmm5
  pmovmskb eax, xmm1
  cmp eax, $FFFF
  je @@Next
  // the first two
  movdqa xmm1, xmm0
  punpcklbw xmm1, xmm5
  pshuflw xmm1, xmm1, $FF
  pshufhw xmm1, xmm1, $FF
  movq xmm2, qword ptr [r10]
  punpcklbw xmm2, xmm5
  pmullw xmm1, xmm2
  psllw xmm2, 8
  psubw xmm2, xmm1
  psrlw xmm2, 8
  // the others
  movdqa xmm1, xmm0
  punpckhbw xmm1, xmm5
  pshuflw xmm1, xmm1, $FF
  pshufhw xmm1, xmm1, $FF
  movq xmm3, qword ptr [r10 + 8]
  punpcklbw xmm3, xmm5
  pmullw xmm1, xmm3
  psllw xmm3, 8
  psubw xmm3, xmm1
  psrlw xmm3, 8
  packuswb xmm2, xmm3
  // more than 255 is 255
  paddusb xmm0, xmm2
@@Copy:
  movdqu dqword ptr [r10], xmm0
@@Next:
  add r10, 16
  add r11, 16
  sub r8d, 4
  jge @@Four
@@Rest:
  // up to three, one by one
  add r8d, 4
  jle @@Done
@@One:
  movd xmm0, dword ptr [r11]
  movdqa xmm1, xmm0
  punpcklbw xmm1, xmm5
  pshuflw xmm1, xmm1, $FF
  movd xmm2, dword ptr [r10]
  punpcklbw xmm2, xmm5
  pmullw xmm1, xmm2
  psllw xmm2, 8
  psubw xmm2, xmm1
  psrlw xmm2, 8
  packuswb xmm2, xmm2
  paddusb xmm0, xmm2
  movd dword ptr [r10], xmm0
  add r10, 4
  add r11, 4
  dec r8d
  jnz @@One
@@Done:
end;

procedure SkColorRow(Dst: PLongWord; Count: LongInt; Color: LongWord); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r9d, r8d
  mov r8d, edx
{$else}
  mov r10, rdi
  mov r8d, esi
  mov r9d, edx
{$endif}
  pxor xmm5, xmm5
  // the colour in all four pixels
  movd xmm4, r9d
  pshufd xmm4, xmm4, 0
  // its alpha eight times
  movdqa xmm3, xmm4
  punpcklbw xmm3, xmm5
  pshuflw xmm3, xmm3, $FF
  pshufhw xmm3, xmm3, $FF
  sub r8d, 2
  jl @@Last
@@Two:
  movq xmm0, qword ptr [r10]
  punpcklbw xmm0, xmm5
  movdqa xmm1, xmm0
  pmullw xmm1, xmm3
  psllw xmm0, 8
  psubw xmm0, xmm1
  psrlw xmm0, 8
  packuswb xmm0, xmm0
  paddusb xmm0, xmm4
  movq qword ptr [r10], xmm0
  add r10, 8
  sub r8d, 2
  jge @@Two
@@Last:
  add r8d, 2
  jle @@Done
  movd xmm0, dword ptr [r10]
  punpcklbw xmm0, xmm5
  movdqa xmm1, xmm0
  pmullw xmm1, xmm3
  psllw xmm0, 8
  psubw xmm0, xmm1
  psrlw xmm0, 8
  packuswb xmm0, xmm0
  paddusb xmm0, xmm4
  movd dword ptr [r10], xmm0
@@Done:
end;
