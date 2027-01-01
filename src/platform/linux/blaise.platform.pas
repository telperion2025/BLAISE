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

{ blaise.threads is only named: with it, Free Pascal can start threads }
uses blaise.threads, Math, BaseUnix, Unix, UnixType, Linux, Sockets;

{ --- the clock without a system call --- }

{$push}{$pointermath on}

type
  TClockGetTime = function(Which: clockid_t; Time: PTimeSpec): LongInt; cdecl;

  { What is needed of the format ELF, with 64 bits }
  PElfHeader = ^TElfHeader;
  TElfHeader = record
    Ident: array[0..15] of Byte;
    Kind, Machine: Word;
    Version: LongWord;
    Entry, ProgramOffset, SectionOffset: QWord;
    Flags: LongWord;
    HeaderSize, ProgramSize, ProgramCount, SectionSize, SectionCount, NameSection: Word;
  end;
  PElfProgram = ^TElfProgram;
  TElfProgram = record
    Kind, Flags: LongWord;
    Offset, Address, Physical, FileSize, MemorySize, Alignment: QWord;
  end;
  PElfSymbol = ^TElfSymbol;
  TElfSymbol = record
    Name: LongWord;
    Info, Other: Byte;
    Section: Word;
    Value, Size: QWord;
  end;

const
  { the kinds of parts and of entries that are looked for }
  kPartLoad = 1;
  kPartDynamic = 2;
  kEntryHash = 4;
  kEntryStrings = 5;
  kEntrySymbols = 6;
  { behind what the environment says: where the kernel's own library lies }
  kSystemLibrary = 33;
  kNameOfClock = {$ifdef CPUAARCH64}'__kernel_clock_gettime'{$else}'__vdso_clock_gettime'{$endif};

var
  { nil if the kernel has none, and then it is asked with a system call }
  QuickClock: TClockGetTime;

{ Linux puts a small library of its own (the "vDSO") into each process. Its clock reads the counter of the processor and
  calculates the time from it, without going into the kernel, so it takes a tenth of the time. Scripts and the browser
  itself ask for the time very often. C libraries find it in this way too: behind the environment of a process there is
  a list of pairs of numbers, and one of them says where the library lies. It is an ordinary file in the format ELF, in
  which the name has to be looked up. The cage of a page process changes nothing about it, as no system call is made. }
procedure FindQuickClock;
var
  Each: PPointer;
  Pair, Entry: PQWord;
  Base, Symbols, Strings: PByte;
  Parts: PElfProgram;
  Symbol: PElfSymbol;
  Hash: PLongWord;
  Shift: PtrInt;
  I, Count: LongInt;

  { Linux leaves these as they are in the file, and others may have added the address already }
  function Placed(Value: QWord): PByte;
  begin
    if Value < PtrUInt(Base) then
      Result := PByte(PtrUInt(Value) + PtrUInt(Shift))
    else
      Result := PByte(PtrUInt(Value));
  end;

begin
  { the environment ends with nil, and the pairs begin behind it }
  Each := PPointer(envp);
  if Each = nil then Exit;
  while Each^ <> nil do Inc(Each);
  Pair := PQWord(Each + 1);
  while (Pair^ <> 0) and (Pair^ <> kSystemLibrary) do Inc(Pair, 2);
  if Pair^ = 0 then Exit;
  Base := PByte(PtrUInt(Pair[1]));
  if (Base = nil) or (PLongWord(Base)^ <> $464C457F) then Exit;
  Parts := PElfProgram(Base + PElfHeader(Base).ProgramOffset);
  Entry := nil;
  Shift := 0;
  for I := 0 to PElfHeader(Base).ProgramCount - 1 do
    case Parts[I].Kind of
      kPartLoad: Shift := PtrInt(Base) + PtrInt(Parts[I].Offset) - PtrInt(Parts[I].Address);
      kPartDynamic: Entry := PQWord(Base + Parts[I].Offset);
    end;
  if Entry = nil then Exit;
  Symbols := nil;
  Strings := nil;
  Hash := nil;
  while Entry^ <> 0 do
  begin
    case Entry^ of
      kEntryHash: Hash := PLongWord(Placed(Entry[1]));
      kEntryStrings: Strings := Placed(Entry[1]);
      kEntrySymbols: Symbols := Placed(Entry[1]);
    end;
    Inc(Entry, 2);
  end;
  if (Symbols = nil) or (Strings = nil) then Exit;
  { The old kind of table for looking up says how many names there are. Newer kernels may leave it out, but there the
    names come right behind the symbols. }
  if Hash <> nil then
    Count := Hash[1]
  else if Strings > Symbols then
    Count := (Strings - Symbols) div SizeOf(TElfSymbol)
  else
    Exit;
  if Count > 1000 then Exit;
  Symbol := PElfSymbol(Symbols);
  for I := 0 to Count - 1 do
  begin
    { one that is there, and not only named }
    if (Symbol.Section <> 0) and (RawByteString(PAnsiChar(Strings + Symbol.Name)) = kNameOfClock) then
    begin
      QuickClock := TClockGetTime(Pointer(PtrUInt(Symbol.Value) + PtrUInt(Shift)));
      Exit;
    end;
    Inc(Symbol);
  end;
end;

{$pop}

{ one of the kernel's clocks, in microseconds }
function Clock(Which: clockid_t): Int64;
var t: TTimeSpec;
begin
  if not Assigned(QuickClock) or (QuickClock(Which, @t) <> 0) then
    clock_gettime(Which, @t);
  Result := Int64(t.tv_sec) * 1000000 + t.tv_nsec div 1000;
end;

function PlatformCores: LongInt;
begin
  Result := CPUCount;
  if Result < 1 then Result := 1;
end;

function PlatformMemory: Int64;
var
  Info: TSysInfo;
begin
  Info := Default(TSysInfo);
  if SysInfo(@Info) <> 0 then
    Exit(0);
  Result := Int64(Info.totalram) * Info.mem_unit;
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

const
  { the numbers are those of the kernel, and the same on all processors that count here }
  AF_INET = 2; AF_INET6 = 10;
  SOCK_STREAM = 1; SOCK_DGRAM = 2;
  IPPROTO_TCP = 6; TCP_NODELAY = 1;
  SOL_SOCKET = 1; SO_REUSEADDR = 2; SO_ERROR = 4;
  MSG_NOSIGNAL = $4000;
  SHUT_WR = 1;
  { addresses that are only kept for later, without memory }
  kMapForLater = MAP_PRIVATE or MAP_ANONYMOUS or MAP_NORESERVE;

type
  { sockaddr_in and sockaddr_in6: the port and the address have the highest byte first }
  TSockAddress = packed record
    Family: Word;
    Port: Word;
    case Boolean of
      False: (Four: array[0..3] of Byte; Zero: array[0..7] of Byte);
      True: (Flow: LongWord; Six: array[0..15] of Byte; Scope: LongWord);
  end;

{$I blaise.platform_posix.inc}

function PlatformProfileFolder: RawByteString;
begin
  Result := PlatformEnv('XDG_CONFIG_HOME');
  if (Result = '') and (PlatformHome <> '') then Result := PlatformHome + '/.config';
  if Result <> '' then Result := Result + '/blaise';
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

initialization
  { as in C++, x / 0 is infinity and 0 / 0 no number, and not an error. Holds
    for the threads made later too }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
  FindQuickClock;
end.
