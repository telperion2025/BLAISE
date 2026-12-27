{ blaise.platform - what BLAISE asks of the system under it. There is one unit
  of this name for each system, with the same interface; nothing else may
  call the system. This is the one for Linux: it calls the kernel directly,
  without the C library.

  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blaise.platform;

{$mode delphi}{$H+}

interface

{ what may be done with memory: never written and run at the same time }
type
  TPlatformAccess = (paNone, paRead, paReadWrite, paReadExecute);

const
  PlatformName = 'Linux';

{ microseconds from any starting point, never backwards }
function PlatformMicros: Int64;
{ the time of day: microseconds since 1970 began, in UTC. Somebody may set it }
function PlatformTimeOfDay: Int64;
{ microseconds that the processor has worked for this thread }
function PlatformThreadMicros: Int64;
{ as in Europe/Berlin; '' if it is not known: where the clock of the machine is }
function PlatformTimeZone: RawByteString;
procedure PlatformSleep(Micros: Int64);
{ bytes of chance, fit for secrets }
function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;

{ whole pages of zeros that may be read and written; nil when there are none }
function PlatformMap(Size: PtrUInt): Pointer;
{ the same, but at an address below 4 GB }
function PlatformMapLow(Size: PtrUInt): Pointer;
{ code that has been written there can be run once it is paReadExecute }
function PlatformProtect(At: Pointer; Size: PtrUInt; Access: TPlatformAccess): Boolean;
function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;

{ of the environment; nil when it is not there }
function PlatformEnv(const Name: RawByteString): PAnsiChar;
{ all of a small file; False when it cannot be read or has more than MaxSize }
function PlatformFile(const Name: RawByteString; MaxSize: LongInt; out Bytes: RawByteString): Boolean;

implementation

uses Math, BaseUnix, Unix, UnixType, Linux;

{ one of the kernel's clocks, in microseconds }
function Clock(Which: clockid_t): Int64;
var t: TTimeSpec;
begin
  clock_gettime(Which, @t);
  Result := Int64(t.tv_sec) * 1000000 + t.tv_nsec div 1000;
end;

function PlatformMicros: Int64;
begin
  { not changed when somebody sets the clock }
  Result := Clock(CLOCK_MONOTONIC);
end;

function PlatformTimeOfDay: Int64;
begin
  Result := Clock(CLOCK_REALTIME);
end;

function PlatformThreadMicros: Int64;
begin
  Result := Clock(CLOCK_THREAD_CPUTIME_ID);
end;

procedure PlatformSleep(Micros: Int64);
var t, Rest: TTimeSpec;
begin
  { no time has to pass }
  if Micros <= 0 then Exit;
  Rest.tv_sec := Micros div 1000000;
  Rest.tv_nsec := Micros mod 1000000 * 1000;
  { a signal can wake it too early; the kernel then says in Rest how much is
    left }
  repeat t := Rest until (fpNanoSleep(@t, @Rest) = 0) or (fpGetErrno <> ESysEINTR);
end;

function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;
var h: cint; got: TSSize;
begin
  { the kernel's own source, which never makes anyone wait }
  h := fpOpen('/dev/urandom', O_RDONLY);
  if h < 0 then Exit(False);
  while Size > 0 do
  begin
    got := fpRead(h, PChar(Buf), Size);
    { a signal came in between: nothing is lost }
    if (got < 0) and (fpGetErrno = ESysEINTR) then Continue;
    { the end or an error, which a full Size at the end tells apart }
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
  { the kernel says -1 when it has none, and the callers ask for nil }
  if Result = Pointer(-1) then Result := nil;
end;

var
  { where to look next }
  LowAddress: PtrUInt = $40000000;

function PlatformMapLow(Size: PtrUInt): Pointer;
const
  Limit = PtrUInt(1) shl 32;
var
  Tries: LongInt;
begin
  { up to whole blocks of 64 KB: some ARM kernels have pages of that size }
  Size := (Size + $FFFF) and not PtrUInt($FFFF);
  { each time a little further on, until a place is free }
  for Tries := 1 to 1024 do
  begin
    { at the end of the 4 GB: around once more, from 256 MB on }
    if LowAddress + Size > Limit then LowAddress := $10000000;
    { the kernel takes the address if nothing is there }
    Result := fpMmap(Pointer(LowAddress), Size, PROT_READ or PROT_WRITE,
      MAP_PRIVATE or MAP_ANONYMOUS or MAP_NORESERVE, -1, 0);
    { no memory at all, so another place would not help }
    if Result = Pointer(-1) then Exit(nil);
    { the next one is looked for behind this one }
    Inc(LowAddress, Size);
    if PtrUInt(Result) + Size <= Limit then Exit;
    { something was there, and the kernel has put it elsewhere: give it back }
    fpMunmap(Result, Size);
    Inc(LowAddress, $1000000);
  end;
  Result := nil;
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
  { before it is allowed to run }
  if Access = paReadExecute then SyncCode(At, PByte(At) + Size);
  {$endif}
  Result := fpMprotect(At, Size, Prot[Access]) = 0;
end;

function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;
begin
  Result := fpMunmap(At, Size) = 0;
end;

function PlatformEnv(const Name: RawByteString): PAnsiChar;
begin
  Result := fpGetEnv(PAnsiChar(Name));
end;

function PlatformTimeZone: RawByteString;
const
  Where = 'zoneinfo/';
var
  I: LongInt;
begin
  Result := PlatformEnv('TZ');
  { on most systems this is a link to the file of the zone }
  if PlatformEnv('TZ') = nil then Result := fpReadLink('/etc/localtime');
  { POSIX puts a colon before the name of a file }
  if (Result <> '') and (Result[1] = ':') then Delete(Result, 1, 1);
  { only what comes after zoneinfo/ is the name }
  I := Pos(Where, Result);
  if I > 0 then Delete(Result, 1, I + Length(Where) - 1);
  { two copies of all zones, without and with leap seconds }
  if (Copy(Result, 1, 6) = 'posix/') or (Copy(Result, 1, 6) = 'right/') then Delete(Result, 1, 6);
end;

function PlatformFile(const Name: RawByteString; MaxSize: LongInt; out Bytes: RawByteString): Boolean;
var
  h: cint;
  Got, Size: TSSize;
begin
  Bytes := '';
  h := fpOpen(Name, O_RDONLY);
  if h < 0 then Exit(False);
  { one byte more than allowed, so that a file that is too big shows }
  SetLength(Bytes, MaxSize + 1);
  Size := 0;
  { files in /proc do not know their size, so just read until nothing comes }
  repeat
    Got := fpRead(h, @Bytes[Size + 1], MaxSize + 1 - Size);
    if (Got < 0) and (fpGetErrno = ESysEINTR) then Continue;
    if Got > 0 then Inc(Size, Got);
  until (Got <= 0) or (Size > MaxSize);
  fpClose(h);
  { Got is 0 only at the real end }
  Result := (Got = 0) and (Size <= MaxSize);
  if not Result then Size := 0;
  SetLength(Bytes, Size);
end;

initialization
  { as in C++, x / 0 is infinity and 0 / 0 no number, and not an error. Holds
    for the threads made later too }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
end.
