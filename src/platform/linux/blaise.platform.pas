{ blaise.platform - what BLAISE asks of the system under it. There is one unit
  of this name for each system, with the same interface; nothing else may
  call the system. This is the one for Linux: it calls the kernel directly,
  without the C library.

  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blaise.platform;

{$mode delphi}{$H+}

interface

type
  TPlatformAccess = (paNone, paRead, paReadWrite, paReadExecute);

const
  PlatformName = 'Linux';

{ milliseconds from any starting point, never backwards }
function PlatformMillis: Int64;
{ bytes of chance, fit for secrets }
function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;

{ whole pages of zeros that may be read and written; nil when there are none }
function PlatformMap(Size: PtrUInt): Pointer;
{ code that has been written there can be run once it is paReadExecute }
function PlatformProtect(At: Pointer; Size: PtrUInt; Access: TPlatformAccess): Boolean;
function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;

implementation

uses BaseUnix, UnixType, Linux;

function PlatformMillis: Int64;
var t: TTimeSpec;
begin
  clock_gettime(CLOCK_MONOTONIC, @t);
  Result := Int64(t.tv_sec) * 1000 + t.tv_nsec div 1000000;
end;

function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;
var h: cint; got: TSSize;
begin
  h := fpOpen('/dev/urandom', O_RDONLY);
  if h < 0 then Exit(False);
  while Size > 0 do
  begin
    got := fpRead(h, PChar(Buf), Size);
    if (got < 0) and (fpGetErrno = ESysEINTR) then Continue;
    if got <= 0 then Break;
    Inc(PByte(Buf), got);
    Dec(Size, got);
  end;
  fpClose(h);
  Result := Size = 0;
end;

function PlatformMap(Size: PtrUInt): Pointer;
begin
  Result := fpMmap(nil, Size, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANONYMOUS, -1, 0);
  if Result = Pointer(-1) then Result := nil;
end;

{$ifdef CPUAARCH64}
{ The processor reads instructions through a cache that does not notice what
  is written. As numbers, since the compiler's assembler lacks "ic". }
procedure SyncCode(From, Upto: Pointer); assembler; nostackframe;
asm
  mov x2, x0
.LClean:
  .long 0xD50B7B22    // dc cvau, x2
  add x2, x2, #16
  cmp x2, x1
  b.lo .LClean
  .long 0xD5033B9F    // dsb ish
.LDrop:
  .long 0xD50B7520    // ic ivau, x0
  add x0, x0, #16
  cmp x0, x1
  b.lo .LDrop
  .long 0xD5033B9F    // dsb ish
  .long 0xD5033FDF    // isb
end;
{$endif}

function PlatformProtect(At: Pointer; Size: PtrUInt; Access: TPlatformAccess): Boolean;
const
  Prot: array[TPlatformAccess] of cint = (PROT_NONE, PROT_READ, PROT_READ or PROT_WRITE, PROT_READ or PROT_EXEC);
begin
  {$ifdef CPUAARCH64}
  if Access = paReadExecute then SyncCode(At, PByte(At) + Size);
  {$endif}
  Result := fpMprotect(At, Size, Prot[Access]) = 0;
end;

function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;
begin
  Result := fpMunmap(At, Size) = 0;
end;

end.
