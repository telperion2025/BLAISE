{ blaise.platform - what BLAISE asks of the system under it. There is one unit
  of this name for each system, with the same interface; nothing else may
  call the system. This is the one for GIOCONDA, over its unit cunix.

  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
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

uses Math, Strings, cunix, ipaddr, inet;

const
  PROT_NONE = 0; PROT_READ = 1; PROT_WRITE = 2; PROT_EXEC = 4;
  MAP_PRIVATE = 2; MAP_FIXED = $10; MAP_ANON = $1000;

var
  { the last time that anybody was told }
  LastMicros: Int64;

{ until 2106, since the system has 32 bits for the seconds }
function PlatformTimeOfDay: Int64;
var t: TTimeval;
begin
  syscall(SYS_gettimeofday, PtrInt(@t), 0);
  { taken as unsigned, which is what makes it last until 2106 }
  Result := Int64(LongWord(t.tv_sec)) * 1000000 + t.tv_usec;
end;

function PlatformCores: LongInt;
const
  CTL_HW = 6;
  HW_NCPU = 3;
begin
  Result := Max(sysctlnumber(CTL_HW, HW_NCPU), 1);
end;

function PlatformMemory: Int64;
const
  CTL_HW = 6;
  HW_PHYSMEM = 5;
var
  Len: LongInt;
begin
  { GIOCONDA answers with 64 bits, and older versions with 32. There is room for both, and as the lower half comes first
    in memory, the shorter answer is right too if the rest is zero. Asking with only 32 bits is an error today. }
  Result := 0;
  Len := SizeOf(Result);
  if sysctl([CTL_HW, HW_PHYSMEM], @Result, Len, nil, 0) < 0 then
    Result := 0
  else if Len = SizeOf(LongWord) then
    Result := LongWord(Result);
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

var
  { It stays open, since a page process cannot open it any more once it has given up its rights. }
  RandomSource: LongInt = -1;

function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;
var h, got: LongInt;
begin
  if RandomSource < 0 then RandomSource := fdopen('/dev/random', O_RDONLY);
  h := RandomSource;
  if h < 0 then Exit(False);
  { programs that this one starts do not get it }
  fcntl(h, F_SETFD, FD_CLOEXEC);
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
  Result := Size = 0;
end;

function PlatformMap(Size: PtrUInt): Pointer;
begin
  Result := mmap(nil, Size, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANON, -1, 0);
end;

{ The kernel gives addresses above 4 GB, and takes a lower one only as an order: whatever
  is there already is then gone. So we must know ourselves what is still free between
  these two. Below them is the program with its data, which may grow. }
const
  kLowStart = PtrUInt($B0000000);
  kLowEnd = PtrUInt($FFFF0000);

var
  { what we have there, in the order of the addresses }
  LowMaps: array of record
    Start, Stop: PtrUInt;
  end;

function PlatformLowBase: PByte;
begin
  Result := nil;
end;

function PlatformMapLow(Size: PtrUInt): Pointer;
var
  I: SizeInt;
  Start: PtrUInt;
begin
  Size := (Size + $FFFF) and not PtrUInt($FFFF);
  { the first gap that is large enough }
  Start := kLowStart;
  I := 0;
  while (I < Length(LowMaps)) and (LowMaps[I].Start < Start + Size) do
  begin
    Start := (LowMaps[I].Stop + $FFFF) and not PtrUInt($FFFF);
    Inc(I);
  end;
  if Start + Size > kLowEnd then Exit(nil);
  Result := mmap(Pointer(Start), Size, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANON or MAP_FIXED, -1, 0);
  if Result = nil then Exit;
  if (I > 0) and (LowMaps[I - 1].Stop = Start) then LowMaps[I - 1].Stop := Start + Size
  else
  begin
    SetLength(LowMaps, Length(LowMaps) + 1);
    Move(LowMaps[I], LowMaps[I + 1], (High(LowMaps) - I) * SizeOf(LowMaps[0]));
    LowMaps[I].Start := Start;
    LowMaps[I].Stop := Start + Size;
  end;
end;

{ this is free again }
procedure ForgetLow(Start, Stop: PtrUInt);
var
  I: SizeInt;
  Last: PtrUInt;
begin
  for I := High(LowMaps) downto 0 do
  begin
    if (LowMaps[I].Stop <= Start) or (LowMaps[I].Start >= Stop) then Continue;
    Last := LowMaps[I].Stop;
    if LowMaps[I].Start < Start then
    begin
      LowMaps[I].Stop := Start;
      if Last <= Stop then Continue;
      { something of it is left on both sides }
      SetLength(LowMaps, Length(LowMaps) + 1);
      Move(LowMaps[I + 1], LowMaps[I + 2], (High(LowMaps) - I - 1) * SizeOf(LowMaps[0]));
      LowMaps[I + 1].Start := Stop;
      LowMaps[I + 1].Stop := Last;
    end
    else if Last > Stop then LowMaps[I].Start := Stop
    else System.Delete(LowMaps, I, 1);
  end;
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
  if Result and (PtrUInt(At) >= kLowStart) and (PtrUInt(At) < kLowEnd) then
    ForgetLow(PtrUInt(At), PtrUInt(At) + (Size + 4095) and not PtrUInt(4095));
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

function IsFolder(const Name: RawByteString): Boolean;
var
  Info: TStat;
begin
  Result := (stat(Name, Info) = 0) and ((Info.st_mode and S_IFMT) = S_IFDIR);
end;

function PlatformFile(const Name: RawByteString; MaxSize: LongInt; out Bytes: RawByteString): Boolean;
const
  kFirstRead = 64 * 1024;
var h, Got, Size: LongInt;
begin
  Bytes := '';
  { this system would let a folder be read, as the list that it is on the disk }
  if IsFolder(Name) then Exit(False);
  { the system knows no longer names }
  if Length(Name) > 255 then Exit(False);
  h := fdopen(Name, O_RDONLY);
  if h < 0 then Exit(False);
  { It grows as it is read. Room for the largest size that is allowed would take all the memory of a small computer: on
    GIOCONDA memory counts as used as soon as it is asked for. }
  Size := 0;
  repeat
    { one byte more than allowed, so that a file that is too big shows }
    if Size = Length(Bytes) then SetLength(Bytes, Min(Max(2 * Size, kFirstRead), Int64(MaxSize) + 1));
    Got := fdread(h, Bytes[Size + 1], Length(Bytes) - Size);
    if Got > 0 then Inc(Size, Got);
  until (Got = 0) or (Got < 0) and (errno <> EINTR) or (Size > MaxSize);
  fdclose(h);
  { Got is 0 only at the real end }
  Result := (Got = 0) and (Size <= MaxSize);
  if not Result then Size := 0;
  { a copy, as making it shorter could keep the memory behind it }
  Bytes := Copy(Bytes, 1, Size);
end;

function PlatformFilePart(const Name: RawByteString; Offset: Int64; Count: LongInt; out Bytes: RawByteString): Boolean;
var
  h, Got, Size: LongInt;
begin
  Bytes := '';
  if IsFolder(Name) then Exit(False);
  h := fdopen(Name, O_RDONLY);
  if h < 0 then Exit(False);
  Size := 0;
  Got := 0;
  if fdseek(h, Offset, SEEK_SET) = Offset then
  begin
    SetLength(Bytes, Count);
    repeat
      Got := fdread(h, Bytes[Size + 1], Count - Size);
      if Got > 0 then Inc(Size, Got);
    until (Got = 0) or (Size = Count) or (Got < 0) and (errno <> EINTR);
  end
  else Got := -1;
  fdclose(h);
  Result := Got >= 0;
  if not Result then Size := 0;
  SetLength(Bytes, Size);
end;

{ Written beside the old one first, which it replaces only when all of it is there. }
function PlatformWriteFile(const Name, Bytes: RawByteString): Boolean;
var
  h, Got: LongInt;
  Done: SizeInt;
begin
  Result := False;
  h := fdopen(Name + '.new', O_WRONLY or O_CREAT or O_TRUNC, &644);
  if h < 0 then Exit;
  Done := 0;
  while Done < Length(Bytes) do
  begin
    Got := fdwrite(h, Bytes[Done + 1], Length(Bytes) - Done);
    if Got <= 0 then Break;
    Inc(Done, Got);
  end;
  if (fdclose(h) = 0) and (Done = Length(Bytes)) then Result := rename(Name + '.new', Name) = 0;
  if not Result then unlink(Name + '.new');
end;

function PlatformMakeFolder(const Name: RawByteString; IsPrivate: Boolean = False): Boolean;
var
  I: SizeInt;
begin
  { all of them from the outside in. Those that are there already do not mind }
  for I := 2 to Length(Name) do
    if Name[I] = '/' then mkdir(Copy(Name, 1, I - 1), &755);
  if IsPrivate then mkdir(Name, &700) else mkdir(Name, &755);
  Result := IsFolder(Name);
end;

function PlatformFolder(const Name: RawByteString): TPlatformNames;
var
  Folder: TDir;
  Entry: ShortString;
  Number, Kind, Count: LongInt;
  Info: TStat;
begin
  Result := nil;
  if not opendir(Name, Folder) then Exit;
  Count := 0;
  while readdir(Folder, Entry, Number, Kind) do
  begin
    if (Entry = '.') or (Entry = '..') then Continue;
    if Count = Length(Result) then SetLength(Result, 16 + 2 * Count);
    Result[Count].Name := Entry;
    if stat(Name + '/' + Entry, Info) = 0 then
    begin
      Result[Count].IsFolder := (Info.st_mode and S_IFMT) = S_IFDIR;
      if not Result[Count].IsFolder then Result[Count].Size := Info.st_size;
      { as unsigned, like all times of this system }
      Result[Count].Modified := LongWord(Info.st_mtime);
    end;
    Inc(Count);
  end;
  closedir(Folder);
  SetLength(Result, Count);
end;

function PlatformFullName(const Name: RawByteString): RawByteString;
var
  Info: TStat;
begin
  if (Name = '') or (stat(Name, Info) <> 0) then Exit('');
  if Name[1] = '/' then Exit(Name);
  Result := getcwd;
  if Result = '' then Exit;
  if Result[Length(Result)] <> '/' then Result := Result + '/';
  Result := Result + Name;
end;

function PlatformDeleteFile(const Name: RawByteString): Boolean;
begin
  Result := unlink(Name) = 0;
end;

function PlatformAppendFile(const Name, Bytes: RawByteString): Boolean;
var
  h, Got: LongInt;
  Done: SizeInt;
begin
  Result := False;
  h := fdopen(Name, O_WRONLY or O_CREAT or O_APPEND, &644);
  if h < 0 then Exit;
  Done := 0;
  while Done < Length(Bytes) do
  begin
    Got := fdwrite(h, Bytes[Done + 1], Length(Bytes) - Done);
    if Got <= 0 then Break;
    Inc(Done, Got);
  end;
  Result := (fdclose(h) = 0) and (Done = Length(Bytes));
end;

function PlatformRenameFile(const Name, NewName: RawByteString): Boolean;
begin
  Result := rename(Name, NewName) = 0;
end;

function PlatformProfileFolder: RawByteString;
begin
  Result := PlatformHome;
  if Result <> '' then Result := Result + '/.blaise';
end;

function PlatformHome: RawByteString;
begin
  Result := PlatformEnv('HOME');
end;

{ There is nobody to ask. The name that it was started by tells, if it was a whole path. }
function PlatformProgramFolder: RawByteString;
begin
  Result := dirname(ParamStr(0));
  if (Result = '') or (Result[1] <> '/') then Result := '/usr/local/lib/blaise';
end;

{ the system itself only has fonts made of dots, which pages cannot use. Whoever adds others puts them here }
function PlatformFontFolders: TArray<RawByteString>;
begin
  Result := ['/usr/share/fonts'];
end;

function PlatformNameServers: RawByteString;
begin
  if not PlatformFile('/etc/resolv.conf', 65536, Result) then Result := '';
end;

function PlatformKnownHosts: RawByteString;
begin
  if not PlatformFile('/etc/hosts', 1 shl 25, Result) then Result := '';
end;

{ ---- connections ---- }

function SocketError(Error: LongInt): TPlatformSocketError;
begin
  case Error of
    0: Result := pseOk;
    EAGAIN, EINPROGRESS, EALREADY: Result := pseWouldBlock;
    ECONNREFUSED: Result := pseRefused;
    ECONNRESET, ECONNABORTED, EPIPE: Result := pseReset;
    ETIMEDOUT: Result := pseTimedOut;
    ENETUNREACH, EHOSTUNREACH, ENETDOWN, EHOSTDOWN: Result := pseUnreachable;
    EADDRNOTAVAIL, EINVAL, EAFNOSUPPORT: Result := pseAddressInvalid;
    EACCES, EPERM: Result := pseDenied;
    EMSGSIZE: Result := pseMessageTooBig;
  else
    Result := pseFailed;
  end;
end;

{ Sockets of version 6 are good for both here, and an address of version 4 is the last
  quarter of one of version 6, behind ::ffff. }
function PlatformConnect(const Address: RawByteString; Port: Word; Datagram: Boolean;
  out Socket: TPlatformSocket): TPlatformSocketError;
var
  Ip: TIp;
  Kind: LongInt;
begin
  Socket := NoSocket;
  case Length(Address) of
    4:
    begin
      Ip := NOIP4;
      Move(Address[1], Ip.d[3], 4);
    end;
    16: Move(Address[1], Ip, 16);
  else
    Exit(pseAddressInvalid);
  end;
  if Datagram then Kind := SOCK_DGRAM else Kind := SOCK_STREAM;
  Socket := inet.socket(AF_INET6, Kind, 0);
  if Socket < 0 then
  begin
    Socket := NoSocket;
    Exit(SocketError(errno));
  end;
  fcntl(Socket, F_SETFL, O_NONBLOCK);
  fcntl(Socket, F_SETFD, FD_CLOEXEC);
  { what is written goes at once: whoever writes here has collected it already }
  if not Datagram then setsockopt(Socket, IPPROTO_TCP, TCP_NODELAY, 1);
  if connect(Socket, sockaddr(Ip, Port)) = 0 then Exit(pseOk);
  Result := SocketError(errno);
  if Result <> pseWouldBlock then PlatformCloseSocket(Socket);
end;

function PlatformConnected(Socket: TPlatformSocket): TPlatformSocketError;
var Error: LongInt;
begin
  if getsockopt(Socket, SOL_SOCKET, SO_ERROR, Error) <> 0 then Exit(pseFailed);
  Result := SocketError(Error);
end;

{ the system counts with 32 bits }
function PieceOf(Len: SizeInt): LongInt;
begin
  if Len > 1 shl 20 then Result := 1 shl 20 else Result := Len;
end;

function PlatformSend(Socket: TPlatformSocket; P: Pointer; Len: SizeInt; out Done: SizeInt): TPlatformSocketError;
begin
  repeat
    { without MSG_NOSIGNAL the program would be ended if the other side has gone }
    Done := send(Socket, P^, PieceOf(Len), MSG_NOSIGNAL);
  until (Done >= 0) or (errno <> EINTR);
  if Done >= 0 then Exit(pseOk);
  Done := 0;
  Result := SocketError(errno);
end;

function PlatformReceive(Socket: TPlatformSocket; P: Pointer; MaxLen: SizeInt; out Done: SizeInt): TPlatformSocketError;
begin
  repeat
    Done := recv(Socket, P^, PieceOf(MaxLen), 0);
  until (Done >= 0) or (errno <> EINTR);
  if Done >= 0 then Exit(pseOk);
  Done := 0;
  Result := SocketError(errno);
end;

procedure PlatformShutdown(Socket: TPlatformSocket);
begin
  shutdown(Socket, 1);
end;

procedure PlatformCloseSocket(var Socket: TPlatformSocket);
begin
  if Socket <> NoSocket then fdclose(Socket);
  Socket := NoSocket;
end;

function PlatformPoll(var Sockets: array of TPlatformPoll; Micros: Int64): Boolean;
var
  Fds: array of TPollFd;
  I: SizeInt;
  Until_, Left: Int64;
  Got: LongInt;
begin
  SetLength(Fds, Length(Sockets) + 1);
  for I := 0 to High(Sockets) do
  begin
    Fds[I].fd := Sockets[I].Socket;
    Fds[I].events := 0;
    Fds[I].revents := 0;
    if Sockets[I].WantRead then Fds[I].events := POLLIN;
    if Sockets[I].WantWrite then Fds[I].events := Fds[I].events or POLLOUT;
  end;
  Until_ := PlatformMicros + Micros;
  Left := Micros;
  repeat
    { in thousandths of a second, and no less than asked for }
    if Micros < 0 then Got := poll(@Fds[0], Length(Sockets), -1)
    else
    begin
      if Left > 1000000000 then Left := 1000000000;
      Got := poll(@Fds[0], Length(Sockets), (Left + 999) div 1000);
      Left := Until_ - PlatformMicros;
    end;
    if (Got < 0) and (errno <> EINTR) then Break;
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
var A: TSockAddrs;
begin
  Result := False;
  Socket := inet.socket(AF_INET6, SOCK_STREAM, 0);
  if Socket < 0 then
  begin
    Socket := NoSocket;
    Exit;
  end;
  setsockopt(Socket, SOL_SOCKET, SO_REUSEADDR, 1);
  fcntl(Socket, F_SETFL, O_NONBLOCK);
  fcntl(Socket, F_SETFD, FD_CLOEXEC);
  { 127.0.0.1: nobody from outside }
  if (bind(Socket, sockaddr(LOOPIP4, Port)) <> 0) or (listen(Socket, 16) <> 0) or (getsockname(Socket, A) <> 0) then
  begin
    PlatformCloseSocket(Socket);
    Exit;
  end;
  Port := portof(A);
  Result := True;
end;

function PlatformAccept(Listener: TPlatformSocket): TPlatformSocket;
var From: TSockAddrs;
begin
  Result := accept(Listener, From);
  if Result < 0 then Exit(NoSocket);
  fcntl(Result, F_SETFL, O_NONBLOCK);
  fcntl(Result, F_SETFD, FD_CLOEXEC);
  setsockopt(Result, IPPROTO_TCP, TCP_NODELAY, 1);
end;

initialization
  { as in C++, x / 0 is infinity and 0 / 0 no number, and not an error. Holds
    for the threads made later too }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  { GIOCONDA's own programs are small, so its heap grows by 64 KB at a time. But then each piece of 32 KB or more is
    asked for by itself, and what is smaller than about 64 KB can never be given back to the system. A browser needs
    such pieces all the time: a page of 60 MB took 330. So the heap has here the steps that it has in Free Pascal
    elsewhere, and uses these pieces again itself. }
  GrowHeapSize2 := 1024 * 1024;
end.
