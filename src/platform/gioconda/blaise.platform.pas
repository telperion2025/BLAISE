{ blaise.platform - what BLAISE asks of the system under it. There is one unit
  of this name for each system, with the same interface; nothing else may
  call the system. This is the one for GIOCONDA, over its unit cunix.

  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blaise.platform;

{$mode delphi}{$H+}

interface

type
  TPlatformAccess = (paNone, paRead, paReadWrite, paReadExecute);

const
  PlatformName = 'GIOCONDA';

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

uses cunix;

const
  PROT_NONE = 0; PROT_READ = 1; PROT_WRITE = 2; PROT_EXEC = 4;
  MAP_PRIVATE = 2; MAP_ANON = $1000;

var
  LastMillis: LongInt;
  MillisBase: Int64;

{ The system gives the time of day in 31 bits. It starts again from 0 now and
  then, which is a long way back; a short way back is somebody setting the
  clock, and then time stands still here until it has caught up }
function PlatformMillis: Int64;
var t: LongInt;
begin
  t := millitime;
  if t > LastMillis then LastMillis := t
  else if LastMillis - t > $40000000 then
  begin
    Inc(MillisBase, $80000000);
    LastMillis := t;
  end;
  Result := MillisBase + LastMillis;
end;

function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;
var h, got: LongInt;
begin
  h := fdopen('/dev/random', O_RDONLY);
  if h < 0 then Exit(False);
  while Size > 0 do
  begin
    got := fdread(h, Buf^, Size);
    if (got < 0) and (errno = EINTR) then Continue;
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

end.
