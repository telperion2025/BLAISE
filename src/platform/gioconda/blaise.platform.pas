{ blaise.platform - what BLAISE asks of the system under it. There is one unit
  of this name for each system, with the same interface; nothing else may
  call the system. This is the one for GIOCONDA, over its unit cunix.

  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blaise.platform;

{$mode delphi}{$H+}

interface

type
  { what may be done with memory: never written and run at the same time }
  TPlatformAccess = (paNone, paRead, paReadWrite, paReadExecute);

const
  PlatformName = 'GIOCONDA';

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
{ the same, but at an address below 4 GB, as all are here }
function PlatformMapLow(Size: PtrUInt): Pointer;
{ code that has been written there can be run once it is paReadExecute }
function PlatformProtect(At: Pointer; Size: PtrUInt; Access: TPlatformAccess): Boolean;
function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;

{ of the environment; nil when it is not there }
function PlatformEnv(const Name: RawByteString): PAnsiChar;
{ all of a small file; False when it cannot be read or has more than MaxSize }
function PlatformFile(const Name: RawByteString; MaxSize: LongInt; out Bytes: RawByteString): Boolean;

implementation

uses Math, Strings, cunix;

const
  PROT_NONE = 0; PROT_READ = 1; PROT_WRITE = 2; PROT_EXEC = 4;
  MAP_PRIVATE = 2; MAP_ANON = $1000;

var
  { the last time that anybody was told }
  LastMicros: Int64;

{ until 2106, since the system has 32 bits for the seconds }
function PlatformTimeOfDay: Int64;
var t: TTimeval;
begin
  syscall(SYS_gettimeofday, LongInt(@t));
  { taken as unsigned, which is what makes it last until 2106 }
  Result := Int64(LongWord(t.tv_sec)) * 1000000 + t.tv_usec;
end;

{ The system has only the time of day. When somebody puts the clock back, time
  stands still here until it has caught up }
function PlatformMicros: Int64;
begin
  Result := PlatformTimeOfDay;
  if Result < LastMicros then Result := LastMicros;
  LastMicros := Result;
end;

{ of the whole program, as the system knows no other }
function PlatformThreadMicros: Int64;
var u: TRusage;
begin
  if getrusage(0, u) < 0 then Exit(0);
  { what it did itself and what the system did for it }
  Result := (Int64(u.ru_utime.tv_sec) + u.ru_stime.tv_sec) * 1000000 + u.ru_utime.tv_usec + u.ru_stime.tv_usec;
end;

procedure PlatformSleep(Micros: Int64);
var
  Until_, Left: Int64;
begin
  Until_ := PlatformMicros + Micros;
  { the system waits in milliseconds and may be woken early, so look at the
    clock each time }
  repeat
    Left := Until_ - PlatformMicros;
    if Left <= 0 then Break;
    { at most a minute at once: what poll is told is only 32 bits }
    if Left > 60000000 then Left := 60000000;
    { rounded up, or it would go around many times at the end }
    poll(nil, 0, (Left + 999) div 1000);
  until False;
end;

function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;
var h, got: LongInt;
begin
  h := fdopen('/dev/random', O_RDONLY);
  if h < 0 then Exit(False);
  while Size > 0 do
  begin
    got := fdread(h, Buf^, Size);
    { a signal came in between: nothing is lost }
    if (got < 0) and (errno = EINTR) then Continue;
    { the end or an error, which a full Size at the end tells apart }
    if got <= 0 then Break;
    Inc(PByte(Buf), got);
    Dec(Size, got);
  end;
  fdclose(h);
  Result := Size = 0;
end;

function PlatformMap(Size: PtrUInt): Pointer;
begin
  Result := mmap(nil, Size, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANON, -1, 0);
end;

function PlatformMapLow(Size: PtrUInt): Pointer;
begin
  { all addresses have 32 bits here }
  Result := PlatformMap(Size);
end;

{ the kernel sees to the caches when memory becomes code }
function PlatformProtect(At: Pointer; Size: PtrUInt; Access: TPlatformAccess): Boolean;
const
  Prot: array[TPlatformAccess] of LongInt = (PROT_NONE, PROT_READ, PROT_READ or PROT_WRITE, PROT_READ or PROT_EXEC);
begin
  Result := mprotect(At, Size, Prot[Access]) = 0;
end;

function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;
begin
  Result := munmap(At, Size) = 0;
end;

function PlatformEnv(const Name: RawByteString): PAnsiChar;
var p: PPChar;
begin
  { the list ends with nil; each is NAME=value }
  p := environ;
  while (p <> nil) and (p^ <> nil) do
  begin
    { the = as well, or PATH would also find PATHEXT }
    if (StrLComp(p^, PAnsiChar(Name), Length(Name)) = 0) and (p^[Length(Name)] = '=') then
      Exit(p^ + Length(Name) + 1);
    Inc(p);
  end;
  Result := nil;
end;

function PlatformTimeZone: RawByteString;
begin
  Result := PlatformEnv('TZ');
end;

function PlatformFile(const Name: RawByteString; MaxSize: LongInt; out Bytes: RawByteString): Boolean;
var h, Got, Size: LongInt;
begin
  Bytes := '';
  { the system knows no longer names }
  if Length(Name) > 255 then Exit(False);
  h := fdopen(Name, O_RDONLY);
  if h < 0 then Exit(False);
  { one byte more than allowed, so that a file that is too big shows }
  SetLength(Bytes, MaxSize + 1);
  Size := 0;
  repeat
    Got := fdread(h, Bytes[Size + 1], MaxSize + 1 - Size);
    if (Got < 0) and (errno = EINTR) then Continue;
    if Got > 0 then Inc(Size, Got);
  until (Got <= 0) or (Size > MaxSize);
  fdclose(h);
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
