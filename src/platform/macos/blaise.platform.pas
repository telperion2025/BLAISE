{ blaise.platform - what BLAISE asks of the system under it. There is one unit of this name for each system, with the
  same interface; nothing else may call the system. This is the one for macOS, from OS X 10.11 on.

  macOS offers no way in below its own library libSystem, so this calls it. Most of it is as on Linux.

  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blaise.platform;

{$mode delphi}{$H+}

interface

{ what may be done with memory: never written and run at the same time }
type
  TPlatformAccess = (paNone, paRead, paReadWrite, paReadExecute);

const
  PlatformName = 'macOS';

{ microseconds from any starting point, never backwards }
function PlatformMicros: Int64;
{ the time of day: microseconds since 1970 began, in UTC. Somebody may set it }
function PlatformTimeOfDay: Int64;
{ microseconds that the processor has worked for this thread }
function PlatformThreadMicros: Int64;
{ as in Europe/Berlin; '' if it is not known: where the clock of the machine is }
function PlatformTimeZone: RawByteString;
procedure PlatformSleep(Micros: Int64);
{ how many bytes of memory the computer has; 0 if that is not known }
function PlatformMemory: Int64;
{ how many cores of the processor this program may use, at least 1 }
function PlatformCores: LongInt;
{ bytes of chance, fit for secrets }
function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;

{ whole pages of zeros that may be read and written; nil when there are none }
function PlatformMap(Size: PtrUInt): Pointer;
{ The same, but below 4 GB, and at a multiple of 64 KB. }
function PlatformMapLow(Size: PtrUInt): Pointer;
{ Some systems keep the lowest 4 GB for themselves. Below 4 GB then means from here on. nil if it is the real beginning.
  Only known if the program was compiled with V8_CAGE_BASE. }
function PlatformLowBase: PByte;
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
    { in bytes, and when somebody wrote into it last, in seconds since 1970. 0 if that is not known }
    Size, Modified: Int64;
  end;
  TPlatformNames = array of TPlatformName;
{ What is in a folder, in no order. Empty if there is no such folder. }
function PlatformFolder(const Name: RawByteString): TPlatformNames;
{ The name of a file or folder as it is from everywhere, with / between its parts. Name may also count from the folder
  in which the program was started. '' if there is no such thing. }
function PlatformFullName(const Name: RawByteString): RawByteString;
{ Writes a file anew. The old one stays as it was if that does not work. False then. }
function PlatformWriteFile(const Name, Bytes: RawByteString): Boolean;
{ Makes a folder, and those that it is in. True if it is there afterwards. IsPrivate: nobody else who uses the computer
  may look into it. }
function PlatformMakeFolder(const Name: RawByteString; IsPrivate: Boolean = False): Boolean;
function PlatformDeleteFile(const Name: RawByteString): Boolean;
{ Writes behind what is in a file already, or makes a new one. False if not all of it could be written }
function PlatformAppendFile(const Name, Bytes: RawByteString): Boolean;
{ Gives a file another name in the same folder. There must be none with that name }
function PlatformRenameFile(const Name, NewName: RawByteString): Boolean;
{ Where a program keeps what it needs the next time. The folder may not be there yet. '' if it is not known. }
function PlatformProfileFolder: RawByteString;
{ Where the files of the person are who uses this program, and where the program itself is. '' if it is not known. }
function PlatformHome: RawByteString;
function PlatformProgramFolder: RawByteString;
{ the folders with the system's fonts. Some may not be there }
function PlatformFontFolders: TArray<RawByteString>;

{ The servers that know the addresses of computers, written as in /etc/resolv.conf, and what is known without them, as
  in /etc/hosts. '' if there is nothing. }
function PlatformNameServers: RawByteString;
function PlatformKnownHosts: RawByteString;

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
  { Not one, but PlatformPoll takes it: it can be read when somebody has done something with a window. }
  WindowMessages = TPlatformSocket(-2);

var
  { What waits for the window, set by blaise.window. It returns after Micros, or for ever if that is less than 0, or as
    soon as somebody has done something with the window, which makes it True, or as Queue can be read. Queue is a
    kqueue, or -1. }
  WaitForWindow: function(Queue: LongInt; Micros: Int64): Boolean;
{ closes a kqueue }
procedure CloseQueue(Queue: LongInt);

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

uses
  { first, as it brings the threads of the system }
  cthreads, Math, BaseUnix, Unix, UnixType, Sockets, BSD;

{ What the compiler's own units do not have. All of it is in libSystem, the library that every program on macOS has. }
type
  TTimeBase = record
    Numerator, Denominator: LongWord;
  end;
  TThreadInfo = record
    UserSeconds, UserMicros, SystemSeconds, SystemMicros: LongInt;
    Rest: array[0..15] of LongInt;
  end;

function sysctlbyname(Name: PAnsiChar; Old: Pointer; OldSize: Psize_t; New_: Pointer; NewSize: size_t): LongInt; cdecl;
  external 'c' name 'sysctlbyname';
function mach_absolute_time: QWord; cdecl; external 'c' name 'mach_absolute_time';
function mach_timebase_info(out Base: TTimeBase): LongInt; cdecl; external 'c' name 'mach_timebase_info';
function pthread_self: Pointer; cdecl; external 'c' name 'pthread_self';
function pthread_mach_thread_np(Thread: Pointer): LongWord; cdecl; external 'c' name 'pthread_mach_thread_np';
function thread_info(Thread, Kind: LongWord; out Info: TThreadInfo; var Count: LongWord): LongInt; cdecl;
  external 'c' name 'thread_info';
procedure sys_icache_invalidate(At: Pointer; Size: PtrUInt); cdecl; external 'c' name 'sys_icache_invalidate';
function _NSGetExecutablePath(Path: PAnsiChar; var Size: LongWord): LongInt; cdecl;
  external 'c' name '_NSGetExecutablePath';

var
  TimeBase: TTimeBase;

{ clock_gettime came with macOS 10.12, and BLAISE also runs on 10.11. }
function PlatformCores: LongInt;
begin
  Result := CPUCount;
  if Result < 1 then Result := 1;
end;

function PlatformMemory: Int64;
var
  Size: size_t;
begin
  Result := 0;
  Size := SizeOf(Result);
  if sysctlbyname('hw.memsize', @Result, @Size, nil, 0) <> 0 then
    Result := 0;
end;

function PlatformMicros: Int64;
var
  Ticks: QWord;
  Unit_: LongWord;
begin
  if TimeBase.Denominator = 0 then mach_timebase_info(TimeBase);
  Ticks := mach_absolute_time;
  { nanoseconds are Ticks * Numerator / Denominator. In two parts, as the product could become too large }
  Unit_ := TimeBase.Denominator * 1000;
  Result := Ticks div Unit_ * TimeBase.Numerator + Ticks mod Unit_ * TimeBase.Numerator div Unit_;
end;

function PlatformTimeOfDay: Int64;
var
  Time: TTimeVal;
begin
  fpGetTimeOfDay(@Time, nil);
  Result := Int64(Time.tv_sec) * 1000000 + Time.tv_usec;
end;

function PlatformThreadMicros: Int64;
const
  kBasicInfo = 3;
var
  Info: TThreadInfo;
  Count: LongWord;
begin
  { in numbers of 32 bits }
  Count := 10;
  if thread_info(pthread_mach_thread_np(pthread_self), kBasicInfo, Info, Count) <> 0 then Exit(0);
  Result := (Int64(Info.UserSeconds) + Info.SystemSeconds) * 1000000 + Info.UserMicros + Info.SystemMicros;
end;

const
  AF_INET = 2; AF_INET6 = 30;
  SOCK_STREAM = 1; SOCK_DGRAM = 2;
  IPPROTO_TCP = 6; TCP_NODELAY = 1;
  SOL_SOCKET = $FFFF; SO_REUSEADDR = 4; SO_ERROR = $1007; SO_NOSIGPIPE = $1022;
  { said once for each socket instead: see Prepare }
  MSG_NOSIGNAL = 0;
  SHUT_WR = 1;
  FD_CLOEXEC = 1;
  { addresses that are only kept for later, without memory }
  kMapForLater = MAP_PRIVATE or MAP_ANONYMOUS or $40;

type
  { sockaddr_in and sockaddr_in6: the port and the address have the highest byte first }
  TSockAddress = packed record
    Len, Family: Byte;
    Port: Word;
    case Boolean of
      False: (Four: array[0..3] of Byte; Zero: array[0..7] of Byte);
      True: (Flow: LongWord; Six: array[0..15] of Byte; Scope: LongWord);
  end;

{$I blaise.platform_posix.inc}

function PlatformProfileFolder: RawByteString;
begin
  Result := PlatformHome;
  if Result <> '' then Result := Result + '/Library/Application Support/BLAISE';
end;

procedure CloseQueue(Queue: LongInt);
begin
  fpClose(Queue);
end;

{ macOS can wait for sockets or for a window, but not for both. It has one thing that waits for many sockets, though, a
  kqueue, and this can wake the one who waits for the window. }
function PlatformPoll(var Sockets: array of TPlatformPoll; Micros: Int64): Boolean;
var
  Changes: array of TKEvent;
  Until_, Left: Int64;
  I, Which, Count: LongInt;
  Queue: cint;
begin
  Which := -1;
  for I := 0 to High(Sockets) do
    if Sockets[I].Socket = WindowMessages then Which := I;
  if (Which < 0) or not Assigned(WaitForWindow) then Exit(PollSockets(Sockets, Micros));
  Until_ := PlatformMicros + Micros;
  Count := 0;
  SetLength(Changes, 2 * Length(Sockets));
  for I := 0 to High(Sockets) do
    if I <> Which then
    begin
      if Sockets[I].WantRead then
      begin
        EV_SET(@Changes[Count], Sockets[I].Socket, EVFILT_READ, EV_ADD, 0, 0, nil);
        Inc(Count);
      end;
      if Sockets[I].WantWrite then
      begin
        EV_SET(@Changes[Count], Sockets[I].Socket, EVFILT_WRITE, EV_ADD, 0, 0, nil);
        Inc(Count);
      end;
    end;
  repeat
    { PollSockets passes over the window, whose number is less than 0 }
    Result := PollSockets(Sockets, 0);
    Sockets[Which].CanRead := WaitForWindow(-1, 0);
    Result := Result or Sockets[Which].CanRead;
    Left := Until_ - PlatformMicros;
    if Result or (Micros >= 0) and (Left <= 0) then Exit;
    if Micros < 0 then Left := -1;
    Queue := -1;
    if Count > 0 then
    begin
      Queue := kqueue;
      kevent(Queue, @Changes[0], Count, nil, 0, nil);
    end;
    { it closes the queue, too }
    WaitForWindow(Queue, Left);
  until False;
end;

function PlatformProtect(At: Pointer; Size: PtrUInt; Access: TPlatformAccess): Boolean;
const
  Prot: array[TPlatformAccess] of cint = (PROT_NONE, PROT_READ, PROT_READ or PROT_WRITE, PROT_READ or PROT_EXEC);
begin
  { the processor reads instructions through a cache that does not notice what is written }
  if Access = paReadExecute then sys_icache_invalidate(At, Size);
  Result := fpMprotect(At, Size, Prot[Access]) = 0;
end;

{ Where the program is. If it is in a package of macOS: where what belongs to it is, BLAISE.app/Contents/Resources. }
function PlatformProgramFolder: RawByteString;
const
  kInPackage = '/Contents/MacOS';
var
  Size: LongWord;
begin
  Size := 4096;
  SetLength(Result, Size);
  if _NSGetExecutablePath(PAnsiChar(Result), Size) <> 0 then Exit('');
  Result := RawByteString(PAnsiChar(Result));
  while (Result <> '') and (Result[Length(Result)] <> '/') do SetLength(Result, Length(Result) - 1);
  if Result <> '' then SetLength(Result, Length(Result) - 1);
  if Copy(Result, Length(Result) - Length(kInPackage) + 1, Length(kInPackage)) = kInPackage then
    Result := Copy(Result, 1, Length(Result) - Length('/MacOS')) + '/Resources';
end;

function PlatformFontFolders: TArray<RawByteString>;
begin
  Result := ['/System/Library/Fonts', '/Library/Fonts'];
  if PlatformHome <> '' then Result := Result + [PlatformHome + '/Library/Fonts'];
end;

initialization
  { as in C++, x / 0 is infinity and 0 / 0 no number, and not an error. Holds
    for the threads made later too }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
end.
