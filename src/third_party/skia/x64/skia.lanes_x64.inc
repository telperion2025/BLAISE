{ skia.lanes_x64 - the loops of skia.lanes with SSE2. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Each begins by putting its parameters into the same registers on all systems, as Windows hands them over in others:
  r10 is the first, r11 the second, r8 the third and r9 Fours. Only xmm0 to xmm5 are used, because the others belong to
  the caller on Windows. Where one more is needed, it is kept in the 32 bytes above the return address, which Windows
  leaves free for that, or on other systems simply lost, as nobody expects to find it again.

  cvtps2pd makes doubles of the lower two numbers in a register, and movhlps brings the upper two there. }

{$asmmode intel}

procedure SkLanesLine(Dst, X, Line: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r11, rdx
{$else}
  mov r10, rdi
  mov r11, rsi
  mov r8, rdx
  mov r9, rcx
{$endif}
  // the factor twice, and what is added twice
  cvtss2sd xmm4, dword ptr [r8]
  cvtss2sd xmm5, dword ptr [r8 + 4]
  unpcklpd xmm4, xmm4
  unpcklpd xmm5, xmm5
  xor eax, eax
@@Next:
  movups xmm0, [r11 + rax]
  movhlps xmm1, xmm0
  cvtps2pd xmm0, xmm0
  cvtps2pd xmm1, xmm1
  mulpd xmm0, xmm4
  mulpd xmm1, xmm4
  addpd xmm0, xmm5
  addpd xmm1, xmm5
  cvtpd2ps xmm0, xmm0
  cvtpd2ps xmm1, xmm1
  movlhps xmm0, xmm1
  movups [r10 + rax], xmm0
  add rax, 16
  dec r9
  jnz @@Next
end;

procedure SkLanesAddScaled(Dst, X, Factor: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r11, rdx
{$else}
  mov r10, rdi
  mov r11, rsi
  mov r8, rdx
  mov r9, rcx
{$endif}
  cvtss2sd xmm4, dword ptr [r8]
  unpcklpd xmm4, xmm4
  xor eax, eax
@@Next:
  movups xmm0, [r11 + rax]
  movhlps xmm1, xmm0
  cvtps2pd xmm0, xmm0
  cvtps2pd xmm1, xmm1
  mulpd xmm0, xmm4
  mulpd xmm1, xmm4
  movups xmm2, [r10 + rax]
  movhlps xmm3, xmm2
  cvtps2pd xmm2, xmm2
  cvtps2pd xmm3, xmm3
  addpd xmm0, xmm2
  addpd xmm1, xmm3
  cvtpd2ps xmm0, xmm0
  cvtpd2ps xmm1, xmm1
  movlhps xmm0, xmm1
  movups [r10 + rax], xmm0
  add rax, 16
  dec r9
  jnz @@Next
end;

procedure SkLanesAddProduct(Dst, X, Y: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r11, rdx
{$else}
  mov r10, rdi
  mov r11, rsi
  mov r8, rdx
  mov r9, rcx
{$endif}
  xor eax, eax
@@Next:
  movups xmm0, [r11 + rax]
  movhlps xmm1, xmm0
  cvtps2pd xmm0, xmm0
  cvtps2pd xmm1, xmm1
  movups xmm4, [r8 + rax]
  movhlps xmm5, xmm4
  cvtps2pd xmm4, xmm4
  cvtps2pd xmm5, xmm5
  mulpd xmm0, xmm4
  mulpd xmm1, xmm5
  movups xmm2, [r10 + rax]
  movhlps xmm3, xmm2
  cvtps2pd xmm2, xmm2
  cvtps2pd xmm3, xmm3
  addpd xmm0, xmm2
  addpd xmm1, xmm3
  cvtpd2ps xmm0, xmm0
  cvtpd2ps xmm1, xmm1
  movlhps xmm0, xmm1
  movups [r10 + rax], xmm0
  add rax, 16
  dec r9
  jnz @@Next
end;

procedure SkLanesDither(Dst, X, Most: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r11, rdx
{$else}
  mov r10, rdi
  mov r11, rsi
  mov r8, rdx
  mov r9, rcx
{$endif}
  cvtss2sd xmm4, dword ptr [r11 - 4]
  unpcklpd xmm4, xmm4
  xorps xmm5, xmm5
  xor eax, eax
@@Next:
  movups xmm0, [r11 + rax]
  movhlps xmm1, xmm0
  cvtps2pd xmm0, xmm0
  cvtps2pd xmm1, xmm1
  mulpd xmm0, xmm4
  mulpd xmm1, xmm4
  movups xmm2, [r10 + rax]
  movhlps xmm3, xmm2
  cvtps2pd xmm2, xmm2
  cvtps2pd xmm3, xmm3
  addpd xmm0, xmm2
  addpd xmm1, xmm3
  cvtpd2ps xmm0, xmm0
  cvtpd2ps xmm1, xmm1
  movlhps xmm0, xmm1
  // the second one if it is not less, and also if there is something that is no number
  movups xmm1, [r8 + rax]
  minps xmm0, xmm1
  movaps xmm2, xmm5
  maxps xmm2, xmm0
  movups [r10 + rax], xmm2
  add rax, 16
  dec r9
  jnz @@Next
end;

procedure SkLanesLoad(Colors: PSingle; Src: PLongWord; Fours: PtrInt); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r11, rdx
{$else}
  mov r10, rdi
  mov r11, rsi
  mov r8, rdx
{$endif}
  // 255, four times, and 1 / 255
  pcmpeqd xmm5, xmm5
  psrld xmm5, 24
  mov eax, $3B808081
  movd xmm4, eax
  shufps xmm4, xmm4, 0
@@Next:
  movdqu xmm3, [r11]
  // the lowest byte of each pixel is blue
  movdqa xmm0, xmm3
  pand xmm0, xmm5
  cvtdq2ps xmm0, xmm0
  mulps xmm0, xmm4
  movups [r10 + 128], xmm0
  movdqa xmm1, xmm3
  psrld xmm1, 8
  pand xmm1, xmm5
  cvtdq2ps xmm1, xmm1
  mulps xmm1, xmm4
  movups [r10 + 64], xmm1
  movdqa xmm2, xmm3
  psrld xmm2, 16
  pand xmm2, xmm5
  cvtdq2ps xmm2, xmm2
  mulps xmm2, xmm4
  movups [r10], xmm2
  psrld xmm3, 24
  cvtdq2ps xmm3, xmm3
  mulps xmm3, xmm4
  movups [r10 + 192], xmm3
  add r10, 16
  add r11, 16
  dec r8
  jnz @@Next
end;

procedure SkLanesStore(Dst: PLongWord; Colors: PSingle; Fours: PtrInt); assembler; nostackframe;
asm
{$ifdef WIN64}
  mov r10, rcx
  mov r11, rdx
{$else}
  mov r10, rdi
  mov r11, rsi
  mov r8, rdx
{$endif}
  // 255, four times. What is no number becomes 255
  mov eax, $437F0000
  movd xmm4, eax
  shufps xmm4, xmm4, 0
@@Next:
  movups xmm1, [r11 + 128]
  mulps xmm1, xmm4
  xorps xmm2, xmm2
  maxps xmm2, xmm1
  minps xmm2, xmm4
  cvtps2dq xmm2, xmm2
  movdqa xmm0, xmm2
  movups xmm1, [r11 + 64]
  mulps xmm1, xmm4
  xorps xmm2, xmm2
  maxps xmm2, xmm1
  minps xmm2, xmm4
  cvtps2dq xmm2, xmm2
  pslld xmm2, 8
  por xmm0, xmm2
  movups xmm1, [r11]
  mulps xmm1, xmm4
  xorps xmm2, xmm2
  maxps xmm2, xmm1
  minps xmm2, xmm4
  cvtps2dq xmm2, xmm2
  pslld xmm2, 16
  por xmm0, xmm2
  movups xmm1, [r11 + 192]
  mulps xmm1, xmm4
  xorps xmm2, xmm2
  maxps xmm2, xmm1
  minps xmm2, xmm4
  cvtps2dq xmm2, xmm2
  pslld xmm2, 24
  por xmm0, xmm2
  movdqu [r10], xmm0
  add r10, 16
  add r11, 16
  dec r8
  jnz @@Next
end;

{ rdx, r8 and r9 are the old values, r10 and r11 the pixels, and rcx is Count. The sums are in xmm0 to xmm2. }
procedure SkLanesBlur(Run: PSkBlurRun); assembler; nostackframe;
asm
{$ifdef WIN64}
  movups [rsp + 8], xmm6
  mov rax, rcx
{$else}
  mov rax, rdi
{$endif}
  push rbx
  push rbp
  push r12
  mov r12, rax
  mov rdx, [r12 + TSkBlurRun.Olds]
  mov r8, [r12 + TSkBlurRun.Olds + 8]
  mov r9, [r12 + TSkBlurRun.Olds + 16]
  mov r10, [r12 + TSkBlurRun.Src]
  mov r11, [r12 + TSkBlurRun.Dst]
  mov rbx, [r12 + TSkBlurRun.SrcStep]
  mov rbp, [r12 + TSkBlurRun.DstStep]
  mov rcx, [r12 + TSkBlurRun.Count]
  mov rax, [r12 + TSkBlurRun.Sums]
  movd xmm6, dword ptr [r12 + TSkBlurRun.Factor]
  pshufd xmm6, xmm6, 0
  movdqu xmm0, [rax]
  movdqu xmm1, [rax + 16]
  movdqu xmm2, [rax + 32]
@@Next:
  // the four bytes of the pixel as four numbers
  movd xmm3, dword ptr [r10]
  punpcklbw xmm3, xmm3
  punpcklwd xmm3, xmm3
  psrld xmm3, 24
  paddd xmm0, xmm3
  paddd xmm1, xmm0
  paddd xmm2, xmm1
  // the upper 32 bits of the last sum times the factor: first of the numbers 0 and 2, then of 1 and 3
  movdqa xmm4, xmm2
  movdqa xmm5, xmm2
  pmuludq xmm4, xmm6
  psrlq xmm5, 32
  pmuludq xmm5, xmm6
  psrlq xmm4, 32
  psrlq xmm5, 32
  psllq xmm5, 32
  por xmm4, xmm5
  packssdw xmm4, xmm4
  packuswb xmm4, xmm4
  movd dword ptr [r11], xmm4
  // the sums lose what is too old, and hand on what they are now
  movdqu xmm4, [r9]
  movdqu [r9], xmm1
  psubd xmm2, xmm4
  movdqu xmm5, [r8]
  movdqu [r8], xmm0
  psubd xmm1, xmm5
  movdqu xmm4, [rdx]
  movdqu [rdx], xmm3
  psubd xmm0, xmm4
  add r10, rbx
  add r11, rbp
  add rdx, 16
  add r8, 16
  add r9, 16
  dec rcx
  jnz @@Next
  movdqu [rax], xmm0
  movdqu [rax + 16], xmm1
  movdqu [rax + 32], xmm2
  pop r12
  pop rbp
  pop rbx
{$ifdef WIN64}
  movups xmm6, [rsp + 8]
{$endif}
end;
