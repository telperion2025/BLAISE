{ blaise.platform_posix - the part of blaise.platform that is the same on Linux and on macOS, since both follow the
  standard POSIX. The units of the two systems include it. What comes before it there are the numbers that differ, and
  what each system does in its own way.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }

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

var
  { It stays open, since a page process cannot open it any more once it has given up its rights. }
  RandomSource: cint = -1;

function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;
var h: cint; got: TSSize;
begin
  { the kernel's own source, which never makes anyone wait }
  if RandomSource < 0 then RandomSource := fpOpen('/dev/urandom', O_RDONLY);
  h := RandomSource;
  if h < 0 then Exit(False);
  { programs that this one starts do not get it }
  fpFcntl(h, F_SETFD, 1);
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
  Result := Size = 0;
end;

function PlatformMap(Size: PtrUInt): Pointer;
begin
  Result := fpMmap(nil, Size, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANONYMOUS, -1, 0);
  { the kernel says -1 when it has none, and the callers ask for nil }
  if Result = Pointer(-1) then Result := nil;
end;

{$ifdef V8_CAGE_BASE}
var
  { The 4 GB that PlatformMapLow gives pieces of. Nothing is in them until then, and they cost no memory. }
  Cage: PByte;
  { a bit for each 64 KB: whether they are taken }
  Taken: array[0..1023] of QWord;
  { Where to look next. It begins just below 2 GB, as in the version without a cage. The lowest part is only used when
    all else is full: small numbers, and the lower halves of the addresses of the program itself, look like places
    there. The collector finds many of them on the stack, takes them for addresses of objects, and keeps what is
    there. }
  NextInCage: LongInt = $7FF0;

const
  kCageStep = 65536;
  kCageSteps = 65536;

function PlatformLowBase: PByte;
begin
  if Cage = nil then
  begin
    { more than is needed, so that it can begin at a multiple of 64 KB }
    Cage := fpMmap(nil, (kCageSteps + 1) * PtrUInt(kCageStep), PROT_NONE, kMapForLater, -1, 0);
    if Cage = PByte(-1) then
    begin
      Cage := nil;
      Exit(nil);
    end;
    Cage := PByte((PtrUInt(Cage) + kCageStep - 1) and not PtrUInt(kCageStep - 1));
    { nothing is ever at the very beginning, since its number would be 0, which stands for nothing }
    Taken[0] := 1;
  end;
  Result := Cage;
end;

function PlatformMapLow(Size: PtrUInt): Pointer;
var
  Steps, Start, Free, Round_, I: LongInt;
begin
  if PlatformLowBase = nil then Exit(nil);
  Steps := (Size + kCageStep - 1) div kCageStep;
  { from the last place to the end, then once from 256 MB on, and at last from the beginning }
  for Round_ := 1 to 3 do
  begin
    Start := NextInCage;
    Free := 0;
    while (Start + Free < kCageSteps) and (Free < Steps) do
      if Taken[(Start + Free) shr 6] and (QWord(1) shl ((Start + Free) and 63)) = 0 then Inc(Free)
      else
      begin
        Start := Start + Free + 1;
        Free := 0;
      end;
    if Free = Steps then Break;
    if Round_ = 1 then NextInCage := $1000 else NextInCage := 1;
  end;
  if Free < Steps then Exit(nil);
  { new pages in the place of those that were only kept for later }
  Result := fpMmap(Cage + PtrUInt(Start) * kCageStep, PtrUInt(Steps) * kCageStep, PROT_READ or PROT_WRITE,
    MAP_PRIVATE or MAP_ANONYMOUS or MAP_FIXED, -1, 0);
  if Result = Pointer(-1) then Exit(nil);
  for I := Start to Start + Steps - 1 do Taken[I shr 6] := Taken[I shr 6] or QWord(1) shl (I and 63);
  NextInCage := Start + Steps;
end;

{ What is in the 4 GB stays kept for later, so that nobody else gets it. }
function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;
var
  Start, I: LongInt;
begin
  if (Cage = nil) or (PByte(At) < Cage) or (PByte(At) >= Cage + PtrUInt(kCageSteps) * kCageStep) then
    Exit(fpMunmap(At, Size) = 0);
  Result := fpMmap(At, Size, PROT_NONE, kMapForLater or MAP_FIXED, -1, 0) <> Pointer(-1);
  Start := (PByte(At) - Cage) div kCageStep;
  for I := Start to Start + LongInt((Size + kCageStep - 1) div kCageStep) - 1 do
    Taken[I shr 6] := Taken[I shr 6] and not (QWord(1) shl (I and 63));
end;
{$else}
function PlatformLowBase: PByte;
begin
  Result := nil;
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
    if (PtrUInt(Result) + Size <= Limit) and (PtrUInt(Result) and $FFFF = 0) then Exit;
    { something was there, and the kernel has put it elsewhere: give it back }
    fpMunmap(Result, Size);
    Inc(LowAddress, $1000000);
  end;
  Result := nil;
end;

function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;
begin
  Result := fpMunmap(At, Size) = 0;
end;
{$endif}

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

function PlatformAppendFile(const Name, Bytes: RawByteString): Boolean;
var
  h: cint;
  Got: TSSize;
  Done: SizeInt;
begin
  Result := False;
  h := fpOpen(Name, O_WRONLY or O_CREAT or O_APPEND, &644);
  if h < 0 then Exit;
  Done := 0;
  while Done < Length(Bytes) do
  begin
    Got := fpWrite(h, @Bytes[Done + 1], Length(Bytes) - Done);
    if Got <= 0 then Break;
    Inc(Done, Got);
  end;
  Result := (fpClose(h) = 0) and (Done = Length(Bytes));
end;

function PlatformRenameFile(const Name, NewName: RawByteString): Boolean;
begin
  Result := fpRename(Name, NewName) = 0;
end;

function PlatformDeleteFile(const Name: RawByteString): Boolean;
begin
  Result := fpUnlink(Name) = 0;
end;

function PlatformMakeFolder(const Name: RawByteString; IsPrivate: Boolean = False): Boolean;
var
  I: SizeInt;
begin
  { all of them from the outside in. Those that are there already do not mind }
  for I := 2 to Length(Name) do
    if Name[I] = '/' then fpMkDir(Copy(Name, 1, I - 1), &755);
  if IsPrivate then fpMkDir(Name, &700) else fpMkDir(Name, &755);
  Result := IsFolder(Name);
end;

function PlatformFolder(const Name: RawByteString): TPlatformNames;
var
  Folder: pDir;
  Entry: pDirent;
  Count: LongInt;
  Found: RawByteString;
  Info: TStat;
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
    if fpStat(Name + '/' + Found, Info) = 0 then
    begin
      Result[Count].IsFolder := fpS_ISDIR(Info.st_mode);
      if not Result[Count].IsFolder then Result[Count].Size := Info.st_size;
      Result[Count].Modified := Info.st_mtime;
    end;
    Inc(Count);
  until False;
  fpCloseDir(Folder^);
  SetLength(Result, Count);
end;

function PlatformFullName(const Name: RawByteString): RawByteString;
var
  Info: TStat;
begin
  if (Name = '') or (fpStat(Name, Info) <> 0) then Exit('');
  if Name[1] = '/' then Exit(Name);
  Result := fpGetCwd;
  if Result = '' then Exit;
  if Result[Length(Result)] <> '/' then Result := Result + '/';
  Result := Result + Name;
end;

function PlatformHome: RawByteString;
begin
  Result := PlatformEnv('HOME');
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

{ Calls to it do not wait, and programs that this one starts do not get it. }
procedure Prepare(Socket: TPlatformSocket);
{$ifdef DARWIN}
var
  One: cint;
{$endif}
begin
  fpFcntl(Socket, F_SETFL, O_NONBLOCK);
  fpFcntl(Socket, F_SETFD, FD_CLOEXEC);
  {$ifdef DARWIN}
  { else the program would be ended if the other side has gone. On Linux it is said with each fpSend }
  One := 1;
  fpSetSockOpt(Socket, SOL_SOCKET, SO_NOSIGPIPE, @One, SizeOf(One));
  {$endif}
end;

function NewSocket(Family, Kind: cint): TPlatformSocket;
begin
  Result := fpSocket(Family, Kind, 0);
  if Result >= 0 then Prepare(Result);
end;

{ macOS wants to know how long the address is }
procedure SetFamily(var A: TSockAddress; Family, Len: LongInt);
begin
  {$ifdef DARWIN}
  A.Len := Len;
  {$endif}
  A.Family := Family;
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
      SetFamily(A, AF_INET, 16);
      Move(Address[1], A.Four, 4);
      Len := 16;
    end;
    16:
    begin
      SetFamily(A, AF_INET6, 28);
      Move(Address[1], A.Six, 16);
      Len := 28;
    end;
  else
    Exit(pseAddressInvalid);
  end;
  if Datagram then Kind := SOCK_DGRAM else Kind := SOCK_STREAM;
  Socket := NewSocket(A.Family, Kind);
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

{ On macOS this is only the part of it that knows sockets. }
function {$ifdef DARWIN}PollSockets{$else}PlatformPoll{$endif}(var Sockets: array of TPlatformPoll;
  Micros: Int64): Boolean;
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
  Socket := NewSocket(AF_INET, SOCK_STREAM);
  if Socket < 0 then
  begin
    Socket := NoSocket;
    Exit;
  end;
  One := 1;
  fpSetSockOpt(Socket, SOL_SOCKET, SO_REUSEADDR, @One, SizeOf(One));
  FillChar(A, SizeOf(A), 0);
  SetFamily(A, AF_INET, 16);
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
  Prepare(Result);
  One := 1;
  fpSetSockOpt(Result, IPPROTO_TCP, TCP_NODELAY, @One, SizeOf(One));
end;
