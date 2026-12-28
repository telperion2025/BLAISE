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
{ Part of a file: Count bytes from Offset on, or fewer if it ends before that. False if it cannot be read. }
function PlatformFilePart(const Name: RawByteString; Offset: Int64; Count: LongInt; out Bytes: RawByteString): Boolean;
type
  TPlatformName = record
    { without the folder }
    Name: RawByteString;
    IsFolder: Boolean;
  end;
  TPlatformNames = array of TPlatformName;
{ What is in a folder, in no order. Empty if there is no such folder. }
function PlatformFolder(const Name: RawByteString): TPlatformNames;
{ Writes a file anew. The old one stays as it was if that does not work. False then. }
function PlatformWriteFile(const Name, Bytes: RawByteString): Boolean;
{ Makes a folder, and those that it is in. True if it is there afterwards. }
function PlatformMakeFolder(const Name: RawByteString): Boolean;
{ Where the files of the person are who uses this program, and where the program itself is. '' if it is not known. }
function PlatformHome: RawByteString;
function PlatformProgramFolder: RawByteString;
{ the folders with the system's fonts. Some may not be there }
function PlatformFontFolders: TArray<RawByteString>;

{ ---- connections to other computers ----

  Nothing here waits, except PlatformPoll: a call that would have to says so with
  pseWouldBlock, and PlatformPoll tells when it is worth trying again. An address is
  its bytes: 4 of IP version 4, or 16 of version 6. }
type
  { Not a number of the system, so that -1 means none everywhere. }
  TPlatformSocket = type LongInt;

  TPlatformSocketError = (pseOk, pseWouldBlock, pseRefused, pseReset, pseTimedOut, pseUnreachable, pseAddressInvalid,
    pseDenied, pseMessageTooBig, pseFailed);
  { what is wanted of a socket, and what can be done with it }
  TPlatformPoll = record
    Socket: TPlatformSocket;
    WantRead, WantWrite: Boolean;
    { An error, and the end of the connection, count as both: the next call tells. }
    CanRead, CanWrite: Boolean;
  end;

const
  NoSocket = TPlatformSocket(-1);

{ Begins a connection. With pseWouldBlock it is on its way: once PlatformPoll says that
  it can be written to, PlatformConnected says how it went. A Datagram socket is for
  single packets to and from this one address (UDP), and ready at once. }
function PlatformConnect(const Address: RawByteString; Port: Word; Datagram: Boolean;
  out Socket: TPlatformSocket): TPlatformSocketError;
function PlatformConnected(Socket: TPlatformSocket): TPlatformSocketError;
{ Done is how much of it was sent or has come. If nothing has come and it is pseOk, the
  other side sends no more. }
function PlatformSend(Socket: TPlatformSocket; P: Pointer; Len: SizeInt; out Done: SizeInt): TPlatformSocketError;
function PlatformReceive(Socket: TPlatformSocket; P: Pointer; MaxLen: SizeInt; out Done: SizeInt): TPlatformSocketError;
{ says that no more will be sent, but reads on }
procedure PlatformShutdown(Socket: TPlatformSocket);
procedure PlatformCloseSocket(var Socket: TPlatformSocket);
{ Waits until something can be done with at least one of them, but no longer than Micros;
  a negative number is for ever. False if the time is up. }
function PlatformPoll(var Sockets: array of TPlatformPoll; Micros: Int64): Boolean;
{ A port of this computer that others on it can connect to: for tests. Port 0 takes any
  that is free, and says which. Accept gives NoSocket if nobody has come. }
function PlatformListen(var Port: Word; out Socket: TPlatformSocket): Boolean;
function PlatformAccept(Listener: TPlatformSocket): TPlatformSocket;

implementation

uses Math, BaseUnix, Unix, UnixType, Linux, Sockets;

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
  { Where to look next. It begins just below 2 GB, so that every program that uses scripts has objects on both sides of
    that: a 32-bit address above it is a negative number if somebody takes it for a LongInt by mistake }
  LowAddress: PtrUInt = $7FF00000;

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
const
  kFirstRead = 64 * 1024;
var
  h: cint;
  Got, Size: TSSize;
begin
  Bytes := '';
  h := fpOpen(Name, O_RDONLY);
  if h < 0 then Exit(False);
  { It grows as it is read. Room for the largest size that is allowed would take all the memory of a small computer: on
    GIOCONDA memory counts as used as soon as it is asked for. }
  Size := 0;
  { files in /proc do not know their size, so just read until nothing comes }
  repeat
    { one byte more than allowed, so that a file that is too big shows }
    if Size = Length(Bytes) then SetLength(Bytes, Min(Max(2 * Size, kFirstRead), Int64(MaxSize) + 1));
    Got := fpRead(h, @Bytes[Size + 1], Length(Bytes) - Size);
    if Got > 0 then Inc(Size, Got);
  until (Got = 0) or (Got < 0) and (fpGetErrno <> ESysEINTR) or (Size > MaxSize);
  fpClose(h);
  { Got is 0 only at the real end }
  Result := (Got = 0) and (Size <= MaxSize);
  if not Result then Size := 0;
  { a copy, as making it shorter could keep the memory behind it }
  Bytes := Copy(Bytes, 1, Size);
end;

function PlatformFilePart(const Name: RawByteString; Offset: Int64; Count: LongInt; out Bytes: RawByteString): Boolean;
var
  h: cint;
  Got, Size: TSSize;
begin
  Bytes := '';
  h := fpOpen(Name, O_RDONLY);
  if h < 0 then Exit(False);
  Size := 0;
  Got := 0;
  if fpLSeek(h, Offset, SEEK_SET) = Offset then
  begin
    SetLength(Bytes, Count);
    repeat
      Got := fpRead(h, @Bytes[Size + 1], Count - Size);
      if Got > 0 then Inc(Size, Got);
    until (Got = 0) or (Size = Count) or (Got < 0) and (fpGetErrno <> ESysEINTR);
  end
  else Got := -1;
  fpClose(h);
  Result := Got >= 0;
  if not Result then Size := 0;
  SetLength(Bytes, Size);
end;

{ Written beside the old one first, which it replaces only when all of it is there. }
function PlatformWriteFile(const Name, Bytes: RawByteString): Boolean;
var
  h: cint;
  Got: TSSize;
  Done: SizeInt;
begin
  Result := False;
  h := fpOpen(Name + '.new', O_WRONLY or O_CREAT or O_TRUNC, &644);
  if h < 0 then Exit;
  Done := 0;
  while Done < Length(Bytes) do
  begin
    Got := fpWrite(h, @Bytes[Done + 1], Length(Bytes) - Done);
    if Got <= 0 then Break;
    Inc(Done, Got);
  end;
  if (fpClose(h) = 0) and (Done = Length(Bytes)) then Result := fpRename(Name + '.new', Name) = 0;
  if not Result then fpUnlink(Name + '.new');
end;

function IsFolder(const Name: RawByteString): Boolean;
var
  Info: TStat;
begin
  Result := (fpStat(Name, Info) = 0) and fpS_ISDIR(Info.st_mode);
end;

function PlatformMakeFolder(const Name: RawByteString): Boolean;
var
  I: SizeInt;
begin
  { all of them from the outside in. Those that are there already do not mind }
  for I := 2 to Length(Name) do
    if Name[I] = '/' then fpMkDir(Copy(Name, 1, I - 1), &755);
  fpMkDir(Name, &755);
  Result := IsFolder(Name);
end;

function PlatformFolder(const Name: RawByteString): TPlatformNames;
var
  Folder: pDir;
  Entry: pDirent;
  Count: LongInt;
  Found: RawByteString;
begin
  Result := nil;
  Folder := fpOpenDir(Name);
  if Folder = nil then Exit;
  Count := 0;
  repeat
    Entry := fpReadDir(Folder^);
    if Entry = nil then Break;
    Found := PAnsiChar(@Entry^.d_name[0]);
    if (Found = '.') or (Found = '..') then Continue;
    if Count = Length(Result) then SetLength(Result, 16 + 2 * Count);
    Result[Count].Name := Found;
    { this follows links }
    Result[Count].IsFolder := IsFolder(Name + '/' + Found);
    Inc(Count);
  until False;
  fpCloseDir(Folder^);
  SetLength(Result, Count);
end;

function PlatformHome: RawByteString;
begin
  Result := PlatformEnv('HOME');
end;

function PlatformProgramFolder: RawByteString;
begin
  Result := fpReadLink('/proc/self/exe');
  while (Result <> '') and (Result[Length(Result)] <> '/') do SetLength(Result, Length(Result) - 1);
  if Result <> '' then SetLength(Result, Length(Result) - 1);
end;

{ as the settings of fontconfig have them }
function PlatformFontFolders: TArray<RawByteString>;
var
  Home: RawByteString;
begin
  Result := ['/usr/share/fonts', '/usr/local/share/fonts'];
  Home := PlatformHome;
  if Home <> '' then Result := Result + [Home + '/.fonts', Home + '/.local/share/fonts'];
end;

{ ---- connections ---- }

const
  { the numbers are those of the kernel, and the same on all processors that count here }
  AF_INET = 2; AF_INET6 = 10;
  SOCK_STREAM = 1; SOCK_DGRAM = 2; SOCK_NONBLOCK = $800; SOCK_CLOEXEC = $80000;
  IPPROTO_TCP = 6; TCP_NODELAY = 1;
  SOL_SOCKET = 1; SO_REUSEADDR = 2; SO_ERROR = 4;
  MSG_NOSIGNAL = $4000;
  SHUT_WR = 1;

type
  { sockaddr_in and sockaddr_in6: the port and the address have the highest byte first }
  TSockAddress = packed record
    Family: Word;
    Port: Word;
    case Boolean of
      False: (Four: array[0..3] of Byte; Zero: array[0..7] of Byte);
      True: (Flow: LongWord; Six: array[0..15] of Byte; Scope: LongWord);
  end;

function SocketError(Error: cint): TPlatformSocketError;
begin
  case Error of
    0: Result := pseOk;
    ESysEAGAIN, ESysEINPROGRESS, ESysEALREADY: Result := pseWouldBlock;
    ESysECONNREFUSED: Result := pseRefused;
    ESysECONNRESET, ESysECONNABORTED, ESysEPIPE: Result := pseReset;
    ESysETIMEDOUT: Result := pseTimedOut;
    ESysENETUNREACH, ESysEHOSTUNREACH, ESysENETDOWN, ESysEHOSTDOWN: Result := pseUnreachable;
    ESysEADDRNOTAVAIL, ESysEINVAL, ESysEAFNOSUPPORT: Result := pseAddressInvalid;
    ESysEACCES, ESysEPERM: Result := pseDenied;
    ESysEMSGSIZE: Result := pseMessageTooBig;
  else
    Result := pseFailed;
  end;
end;

function PlatformConnect(const Address: RawByteString; Port: Word; Datagram: Boolean;
  out Socket: TPlatformSocket): TPlatformSocketError;
var
  A: TSockAddress;
  Kind, Len: cint;
  One: cint;
begin
  Socket := NoSocket;
  FillChar(A, SizeOf(A), 0);
  A.Port := NtoBE(Port);
  case Length(Address) of
    4:
    begin
      A.Family := AF_INET;
      Move(Address[1], A.Four, 4);
      Len := 16;
    end;
    16:
    begin
      A.Family := AF_INET6;
      Move(Address[1], A.Six, 16);
      Len := 28;
    end;
  else
    Exit(pseAddressInvalid);
  end;
  if Datagram then Kind := SOCK_DGRAM else Kind := SOCK_STREAM;
  Socket := fpSocket(A.Family, Kind or SOCK_NONBLOCK or SOCK_CLOEXEC, 0);
  if Socket < 0 then
  begin
    Socket := NoSocket;
    Exit(SocketError(fpGetErrno));
  end;
  { what is written goes at once: whoever writes here has collected it already }
  One := 1;
  if not Datagram then fpSetSockOpt(Socket, IPPROTO_TCP, TCP_NODELAY, @One, SizeOf(One));
  if fpConnect(Socket, @A, Len) = 0 then Exit(pseOk);
  Result := SocketError(fpGetErrno);
  if Result <> pseWouldBlock then PlatformCloseSocket(Socket);
end;

function PlatformConnected(Socket: TPlatformSocket): TPlatformSocketError;
var
  Error: cint;
  Len: TSockLen;
begin
  Error := 0;
  Len := SizeOf(Error);
  if fpGetSockOpt(Socket, SOL_SOCKET, SO_ERROR, @Error, @Len) <> 0 then Exit(pseFailed);
  Result := SocketError(Error);
end;

function PlatformSend(Socket: TPlatformSocket; P: Pointer; Len: SizeInt; out Done: SizeInt): TPlatformSocketError;
begin
  repeat
    { without MSG_NOSIGNAL the program would be ended if the other side has gone }
    Done := fpSend(Socket, P, Len, MSG_NOSIGNAL);
  until (Done >= 0) or (fpGetErrno <> ESysEINTR);
  if Done >= 0 then Exit(pseOk);
  Done := 0;
  Result := SocketError(fpGetErrno);
end;

function PlatformReceive(Socket: TPlatformSocket; P: Pointer; MaxLen: SizeInt; out Done: SizeInt): TPlatformSocketError;
begin
  repeat
    Done := fpRecv(Socket, P, MaxLen, 0);
  until (Done >= 0) or (fpGetErrno <> ESysEINTR);
  if Done >= 0 then Exit(pseOk);
  Done := 0;
  Result := SocketError(fpGetErrno);
end;

procedure PlatformShutdown(Socket: TPlatformSocket);
begin
  fpShutdown(Socket, SHUT_WR);
end;

procedure PlatformCloseSocket(var Socket: TPlatformSocket);
begin
  if Socket <> NoSocket then fpClose(Socket);
  Socket := NoSocket;
end;

function PlatformPoll(var Sockets: array of TPlatformPoll; Micros: Int64): Boolean;
var
  Fds: array of TPollFd;
  I: SizeInt;
  Until_, Left: Int64;
  Got: cint;
begin
  SetLength(Fds, Length(Sockets) + 1);
  for I := 0 to High(Sockets) do
  begin
    Fds[I].fd := Sockets[I].Socket;
    Fds[I].events := 0;
    if Sockets[I].WantRead then Fds[I].events := POLLIN;
    if Sockets[I].WantWrite then Fds[I].events := Fds[I].events or POLLOUT;
  end;
  Until_ := PlatformMicros + Micros;
  Left := Micros;
  repeat
    { in thousandths of a second, and no less than asked for }
    if Micros < 0 then Got := fpPoll(@Fds[0], Length(Sockets), -1)
    else
    begin
      if Left > 1000000000 then Left := 1000000000;
      Got := fpPoll(@Fds[0], Length(Sockets), (Left + 999) div 1000);
      Left := Until_ - PlatformMicros;
    end;
    if (Got < 0) and (fpGetErrno <> ESysEINTR) then Break;
  until (Got > 0) or ((Micros >= 0) and (Left <= 0));
  Result := Got > 0;
  for I := 0 to High(Sockets) do
  begin
    if Got <= 0 then Fds[I].revents := 0;
    Sockets[I].CanRead := Sockets[I].WantRead and (Fds[I].revents and not POLLOUT <> 0);
    Sockets[I].CanWrite := Sockets[I].WantWrite and (Fds[I].revents and not POLLIN <> 0);
  end;
end;

function PlatformListen(var Port: Word; out Socket: TPlatformSocket): Boolean;
var
  A: TSockAddress;
  Len: TSockLen;
  One: cint;
begin
  Result := False;
  Socket := fpSocket(AF_INET, SOCK_STREAM or SOCK_NONBLOCK or SOCK_CLOEXEC, 0);
  if Socket < 0 then
  begin
    Socket := NoSocket;
    Exit;
  end;
  One := 1;
  fpSetSockOpt(Socket, SOL_SOCKET, SO_REUSEADDR, @One, SizeOf(One));
  FillChar(A, SizeOf(A), 0);
  A.Family := AF_INET;
  A.Port := NtoBE(Port);
  { 127.0.0.1: nobody from outside }
  A.Four[0] := 127;
  A.Four[3] := 1;
  Len := 16;
  if (fpBind(Socket, @A, 16) <> 0) or (fpListen(Socket, 16) <> 0) or (fpGetSockName(Socket, @A, @Len) <> 0) then
  begin
    PlatformCloseSocket(Socket);
    Exit;
  end;
  Port := BEtoN(A.Port);
  Result := True;
end;

function PlatformAccept(Listener: TPlatformSocket): TPlatformSocket;
var One: cint;
begin
  Result := fpAccept(Listener, nil, nil);
  if Result < 0 then Exit(NoSocket);
  fpFcntl(Result, F_SETFL, O_NONBLOCK);
  fpFcntl(Result, F_SETFD, FD_CLOEXEC);
  One := 1;
  fpSetSockOpt(Result, IPPROTO_TCP, TCP_NODELAY, @One, SizeOf(One));
end;

initialization
  { as in C++, x / 0 is infinity and 0 / 0 no number, and not an error. Holds
    for the threads made later too }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
end.
