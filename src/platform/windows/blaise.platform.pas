{ blaise.platform - what BLAISE asks of the system under it. There is one unit of this name for each system, with the
  same interface; nothing else may call the system. This is the one for Windows 10 and later, 64 bits.

  Windows offers no way in below its own libraries, so this calls them: kernel32, user32, bcrypt, iphlpapi and ws2_32.

  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blaise.platform;

{$mode delphi}{$H+}{$asmmode intel}

interface

{ what may be done with memory: never written and run at the same time }
type
  TPlatformAccess = (paNone, paRead, paReadWrite, paReadExecute);

const
  PlatformName = 'Windows';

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

{ Makes something that can be used like a connection from the end of a pipe that was opened for overlapped input and
  output. For blaise.processes. }
function PlatformSocketOfPipe(Pipe: PtrUInt): TPlatformSocket;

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
  Math, Windows;

{$I blaise.windows_zones.inc}

{ What the compiler's own unit about Windows does not have. The names are those that Windows gives them. }
const
  kCreateWaitableTimerHighResolution = 2;
  kTimerAllAccess = $1F0003;
  kUseSystemPreferredRng = 2;
  kMoveReplaceExisting = 1;
  kInvalidAttributes = DWORD(-1);
  { from the year 1601 to 1970 }
  kSecondsTo1970 = Int64(11644473600);

type
  TZoneInformation = record
    Bias: LONG;
    StandardName: array[0..31] of WideChar;
    StandardDate: TSystemTime;
    StandardBias: LONG;
    DaylightName: array[0..31] of WideChar;
    DaylightDate: TSystemTime;
    DaylightBias: LONG;
    KeyName: array[0..127] of WideChar;
    HasNoDaylightTime: ByteBool;
  end;

type
  TMemoryStatusEx = record
    dwLength, dwMemoryLoad: DWORD;
    ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile, ullTotalVirtual, ullAvailVirtual,
      ullAvailExtendedVirtual: QWord;
  end;

function GlobalMemoryStatusEx(Status: Pointer): BOOL; stdcall; external 'kernel32.dll';
procedure GetSystemTimePreciseAsFileTime(out Time: TFileTime); stdcall; external 'kernel32.dll';
function GetDynamicTimeZoneInformation(out Zone: TZoneInformation): DWORD; stdcall; external 'kernel32.dll';
function CreateWaitableTimerExW(Security: Pointer; Name: PWideChar; Flags, Access: DWORD): THandle; stdcall;
  external 'kernel32.dll';
function BCryptGenRandom(Algorithm: Pointer; Buffer: Pointer; Size, Flags: ULONG): LONG; stdcall;
  external 'bcrypt.dll';

{ ---- time ---- }

var
  { how often a second the counter goes up }
  CounterRate: Int64;

function PlatformCores: LongInt;
begin
  Result := CPUCount;
  if Result < 1 then Result := 1;
end;

function PlatformMemory: Int64;
var
  Status: TMemoryStatusEx;
begin
  Status := Default(TMemoryStatusEx);
  Status.dwLength := SizeOf(Status);
  if not GlobalMemoryStatusEx(@Status) then
    Exit(0);
  Result := Int64(Status.ullTotalPhys);
end;

function PlatformMicros: Int64;
var
  Counter: Int64;
begin
  QueryPerformanceCounter(Counter);
  { in two parts, as the product of all would become too large after some days }
  Result := Counter div CounterRate * 1000000 + Counter mod CounterRate * 1000000 div CounterRate;
end;

{ These come in tenths of a microsecond. }
function InTenths(const Time: TFileTime): Int64;
begin
  Result := Int64(Time.dwHighDateTime) shl 32 or Time.dwLowDateTime;
end;

function PlatformTimeOfDay: Int64;
const
  { from 1601, when they begin to count, to 1970, in microseconds }
  kUntil1970 = 11644473600 * 1000000;
var
  Time: TFileTime;
begin
  GetSystemTimePreciseAsFileTime(Time);
  Result := InTenths(Time) div 10 - kUntil1970;
end;

{ How many beats the processor has made since it was switched on. All of its cores count the same, at the same speed. }
function Beats: QWord; assembler; nostackframe;
asm
  rdtsc
  shl rdx, 32
  or rax, rdx
end;

function QueryThreadCycleTime(Thread: THandle; out Cycles: QWord): LongBool; stdcall; external 'kernel32.dll';

var
  { both clocks when the program began, and how many beats a microsecond has, once that is known }
  FirstBeats: QWord;
  FirstMicros: Int64;
  BeatsPerMicro: Double;

{ GetThreadTimes would be simpler, but it gives a thread 1/64 second at a time, also when it slept for most of that. So,
  as in Chromium's base/time/time_win.cc, the beats are counted that the processor has made for this thread. How fast
  they are must be found out with the other clock, and that takes a twentieth of a second. Wine cannot count them. }
function PlatformThreadMicros: Int64;
const
  kLongEnough = 50000;
var
  Made, Ended, InKernel, InProgram: TFileTime;
  Cycles: QWord;
  Passed: Int64;
begin
  if BeatsPerMicro = 0 then
  begin
    Passed := PlatformMicros - FirstMicros;
    if Passed < kLongEnough then PlatformSleep(kLongEnough - Passed);
    BeatsPerMicro := (Beats - FirstBeats) / (PlatformMicros - FirstMicros);
  end;
  if not QueryThreadCycleTime(GetCurrentThread, Cycles) then
  begin
    if not GetThreadTimes(GetCurrentThread, Made, Ended, InKernel, InProgram) then Exit(0);
    Exit((InTenths(InKernel) + InTenths(InProgram)) div 10);
  end;
  Result := Trunc(Cycles / BeatsPerMicro);
end;

var
  { Windows wakes a program only at every 64th of a second, unless it waits for a timer of this kind }
  Timer: THandle;

{ It rings after that time. }
procedure SetTimer(Micros: Int64);
var
  Due: Int64;
begin
  if Timer = 0 then
  begin
    Timer := CreateWaitableTimerExW(nil, nil, kCreateWaitableTimerHighResolution, kTimerAllAccess);
    { before Windows 10 of 2018 there are only the ordinary ones }
    if Timer = 0 then Timer := CreateWaitableTimerExW(nil, nil, 0, kTimerAllAccess);
  end;
  { less than 0 is from now on }
  Due := -Micros * 10;
  SetWaitableTimer(Timer, Due, 0, nil, nil, False);
end;

procedure PlatformSleep(Micros: Int64);
begin
  if Micros <= 0 then Exit;
  SetTimer(Micros);
  WaitForSingleObject(Timer, INFINITE);
end;

function PlatformRandom(Buf: Pointer; Size: SizeInt): Boolean;
begin
  Result := BCryptGenRandom(nil, Buf, Size, kUseSystemPreferredRng) = 0;
end;

{ ---- memory ---- }

function PlatformMap(Size: PtrUInt): Pointer;
begin
  Result := VirtualAlloc(nil, Size, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE);
end;

var
  { Where to look next. It begins just below 2 GB, so that every program that uses scripts has objects on both sides of
    that: a 32-bit address above it is a negative number if somebody takes it for a LongInt by mistake }
  LowAddress: PtrUInt = $7FE00000;

function PlatformLowBase: PByte;
begin
  Result := nil;
end;

function PlatformMapLow(Size: PtrUInt): Pointer;
const
  Limit = PtrUInt(1) shl 32;
var
  Tries: LongInt;
  Info: TMemoryBasicInformation;
begin
  { Windows gives out addresses in steps of 64 KB anyway }
  Size := (Size + $FFFF) and not PtrUInt($FFFF);
  for Tries := 1 to 4096 do
  begin
    { at the end of the 4 GB: around once more, from 256 MB on }
    if LowAddress + Size > Limit then LowAddress := $10000000;
    Result := VirtualAlloc(Pointer(LowAddress), Size, MEM_RESERVE or MEM_COMMIT, PAGE_READWRITE);
    if Result <> nil then
    begin
      Inc(LowAddress, Size);
      Exit;
    end;
    { something is there: go on behind it }
    if (VirtualQuery(Pointer(LowAddress), Info, SizeOf(Info)) = SizeOf(Info)) and (Info.State <> MEM_FREE) then
      LowAddress := (PtrUInt(Info.BaseAddress) + Info.RegionSize + $FFFF) and not PtrUInt($FFFF)
    else Inc(LowAddress, $10000);
  end;
  Result := nil;
end;

function PlatformProtect(At: Pointer; Size: PtrUInt; Access: TPlatformAccess): Boolean;
const
  Protection: array[TPlatformAccess] of DWORD = (PAGE_NOACCESS, PAGE_READONLY, PAGE_READWRITE, PAGE_EXECUTE_READ);
var
  Before: DWORD;
begin
  Result := VirtualProtect(At, Size, Protection[Access], @Before);
  { what the processor has read of it before must not be run }
  if Access = paReadExecute then FlushInstructionCache(GetCurrentProcess, At, Size);
end;

{ Windows takes only the whole of it back. }
function PlatformUnmap(At: Pointer; Size: PtrUInt): Boolean;
begin
  Result := VirtualFree(At, 0, MEM_RELEASE);
end;

{ ---- the environment ---- }

{ Windows has names and texts in UTF-16, and / in names of files is as good to it as \. Here all is UTF-8, and has /. }
function Wide(const Text: RawByteString): UnicodeString;
begin
  Result := UTF8Decode(Text);
end;

function WithSlashes(const Path: UnicodeString): RawByteString;
var
  I: SizeInt;
begin
  Result := UTF8Encode(Path);
  for I := 1 to Length(Result) do
    if Result[I] = '\' then Result[I] := '/';
end;

var
  { What has been asked for. The callers only get where it is, so it has to stay there. }
  Known: array of record
    Name, Value: RawByteString;
  end;

function PlatformEnv(const Name: RawByteString): PAnsiChar;
var
  Value: UnicodeString;
  Text: RawByteString;
  Count: DWORD;
  I: SizeInt;
begin
  SetLength(Value, 32767);
  SetLastError(0);
  Count := GetEnvironmentVariableW(PWideChar(Wide(Name)), PWideChar(Value), Length(Value));
  if (Count = 0) and (GetLastError <> 0) then Exit(nil);
  SetLength(Value, Count);
  Text := UTF8Encode(Value);
  for I := 0 to High(Known) do
    if (Known[I].Name = Name) and (Known[I].Value = Text) then Exit(PAnsiChar(Known[I].Value));
  SetLength(Known, Length(Known) + 1);
  Known[High(Known)].Name := Name;
  Known[High(Known)].Value := Text;
  Result := PAnsiChar(Known[High(Known)].Value);
end;

{ Windows has names of its own for them, of which Unicode knows what others call them. }
function PlatformTimeZone: RawByteString;
var
  Zone: TZoneInformation;
  Name: RawByteString;
  I: LongInt;
begin
  Result := PlatformEnv('TZ');
  if Result <> '' then Exit;
  GetDynamicTimeZoneInformation(Zone);
  Name := UTF8Encode(UnicodeString(PWideChar(@Zone.KeyName[0])));
  for I := 0 to High(kWindowsZones) do
    if kWindowsZones[I, 0] = Name then Exit(kWindowsZones[I, 1]);
end;

function PlatformHome: RawByteString;
begin
  Result := WithSlashes(Wide(PlatformEnv('USERPROFILE')));
end;

function PlatformProgramFolder: RawByteString;
var
  Name: UnicodeString;
begin
  SetLength(Name, 32767);
  SetLength(Name, GetModuleFileNameW(0, PWideChar(Name), Length(Name)));
  Result := WithSlashes(Name);
  while (Result <> '') and (Result[Length(Result)] <> '/') do SetLength(Result, Length(Result) - 1);
  if Result <> '' then SetLength(Result, Length(Result) - 1);
end;

{ those for all, and those that somebody has added only for themselves }
function PlatformFontFolders: TArray<RawByteString>;
begin
  Result := [WithSlashes(Wide(PlatformEnv('SystemRoot'))) + '/Fonts',
    WithSlashes(Wide(PlatformEnv('LOCALAPPDATA'))) + '/Microsoft/Windows/Fonts'];
end;

{ ---- files ---- }

{ The folder / has the drives in it, so /C:/Users is a name, too. }
function PathOf(const Name: RawByteString): UnicodeString;
begin
  Result := Wide(Name);
  if (Length(Result) > 2) and (Result[1] = '/') and (Result[3] = ':') then Delete(Result, 1, 1);
  { "C:" alone would be the folder on it in which one is }
  if (Length(Result) = 2) and (Result[2] = ':') then Result := Result + '/';
end;

function OpenForReading(const Name: RawByteString): THandle;
begin
  Result := CreateFileW(PWideChar(PathOf(Name)), GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL, 0);
end;

function PlatformFile(const Name: RawByteString; MaxSize: LongInt; out Bytes: RawByteString): Boolean;
const
  kFirstRead = 64 * 1024;
var
  Handle: THandle;
  Got: DWORD;
  Size: SizeInt;
begin
  Bytes := '';
  Handle := OpenForReading(Name);
  if Handle = INVALID_HANDLE_VALUE then Exit(False);
  Size := 0;
  repeat
    { one byte more than allowed, so that a file that is too big shows }
    if Size = Length(Bytes) then SetLength(Bytes, Min(Max(2 * Size, kFirstRead), Int64(MaxSize) + 1));
    Got := 0;
    Result := Windows.ReadFile(Handle, Bytes[Size + 1], Length(Bytes) - Size, Got, nil);
    Inc(Size, Got);
  until not Result or (Got = 0) or (Size > MaxSize);
  CloseHandle(Handle);
  Result := Result and (Size <= MaxSize);
  if not Result then Size := 0;
  { a copy, as making it shorter could keep the memory behind it }
  Bytes := Copy(Bytes, 1, Size);
end;

function PlatformFilePart(const Name: RawByteString; Offset: Int64; Count: LongInt; out Bytes: RawByteString): Boolean;
var
  Handle: THandle;
  Got: DWORD;
  Size: SizeInt;
  Place: LARGE_INTEGER;
begin
  Bytes := '';
  Handle := OpenForReading(Name);
  if Handle = INVALID_HANDLE_VALUE then Exit(False);
  Size := 0;
  Place.QuadPart := Offset;
  Result := SetFilePointerEx(Handle, Place, nil, FILE_BEGIN);
  SetLength(Bytes, Count);
  while Result and (Size < Count) do
  begin
    Got := 0;
    Result := Windows.ReadFile(Handle, Bytes[Size + 1], Count - Size, Got, nil);
    if Got = 0 then Break;
    Inc(Size, Got);
  end;
  CloseHandle(Handle);
  if not Result then Size := 0;
  SetLength(Bytes, Size);
end;

{ Written beside the old one first, which it replaces only when all of it is there. }
function PlatformWriteFile(const Name, Bytes: RawByteString): Boolean;
var
  Path, Beside: UnicodeString;
  Handle: THandle;
  Got: DWORD;
  Done: SizeInt;
begin
  Path := PathOf(Name);
  Beside := Path + '.new';
  Handle := CreateFileW(PWideChar(Beside), GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if Handle = INVALID_HANDLE_VALUE then Exit(False);
  Done := 0;
  while Done < Length(Bytes) do
  begin
    Got := 0;
    if not Windows.WriteFile(Handle, Bytes[Done + 1], Min(Length(Bytes) - Done, 1 shl 30), Got, nil) or
      (Got = 0) then Break;
    Inc(Done, Got);
  end;
  Result := CloseHandle(Handle) and (Done = Length(Bytes)) and
    MoveFileExW(PWideChar(Beside), PWideChar(Path), kMoveReplaceExisting);
  if not Result then DeleteFileW(PWideChar(Beside));
end;

function PlatformDeleteFile(const Name: RawByteString): Boolean;
begin
  Result := DeleteFileW(PWideChar(PathOf(Name)));
end;

function PlatformAppendFile(const Name, Bytes: RawByteString): Boolean;
var
  Handle: THandle;
  Got: DWORD;
  Done: SizeInt;
begin
  Handle := CreateFileW(PWideChar(PathOf(Name)), GENERIC_WRITE, 0, nil, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if Handle = INVALID_HANDLE_VALUE then Exit(False);
  { to the end }
  SetFilePointer(Handle, 0, nil, FILE_END);
  Done := 0;
  while Done < Length(Bytes) do
  begin
    Got := 0;
    if not Windows.WriteFile(Handle, Bytes[Done + 1], Min(Length(Bytes) - Done, 1 shl 30), Got, nil) or
      (Got = 0) then Break;
    Inc(Done, Got);
  end;
  Result := CloseHandle(Handle) and (Done = Length(Bytes));
end;

function PlatformRenameFile(const Name, NewName: RawByteString): Boolean;
begin
  Result := MoveFileExW(PWideChar(PathOf(Name)), PWideChar(PathOf(NewName)), 0);
end;

function PlatformProfileFolder: RawByteString;
begin
  Result := WithSlashes(Wide(PlatformEnv('LOCALAPPDATA')));
  if Result <> '' then Result := Result + '/BLAISE';
end;

{ IsPrivate says nothing here: the folders of a person are closed to all others, and so is what is made in them }
function PlatformMakeFolder(const Name: RawByteString; IsPrivate: Boolean = False): Boolean;
var
  Path: UnicodeString;
  Attributes: DWORD;
  I: SizeInt;
begin
  Path := PathOf(Name);
  { all of them from the outside in. Those that are there already do not mind }
  for I := 2 to Length(Path) do
    if (Path[I] = '/') and (Path[I - 1] <> ':') then CreateDirectoryW(PWideChar(Copy(Path, 1, I - 1)), nil);
  CreateDirectoryW(PWideChar(Path), nil);
  Attributes := GetFileAttributesW(PWideChar(Path));
  Result := (Attributes <> kInvalidAttributes) and (Attributes and FILE_ATTRIBUTE_DIRECTORY <> 0);
end;

function PlatformFolder(const Name: RawByteString): TPlatformNames;
var
  Handle: THandle;
  Entry: TWin32FindDataW;
  Count: LongInt;
  Found: RawByteString;
  Drives: DWORD;
  Drive: LongInt;
begin
  Result := nil;
  Count := 0;
  if Name = '/' then
  begin
    { one bit for each letter }
    Drives := GetLogicalDrives;
    for Drive := 0 to 25 do
      if Drives and (1 shl Drive) <> 0 then
      begin
        SetLength(Result, Count + 1);
        Result[Count].Name := AnsiChar(Ord('A') + Drive) + ':';
        Result[Count].IsFolder := True;
        Inc(Count);
      end;
    Exit;
  end;
  Handle := FindFirstFileW(PWideChar(PathOf(Name) + '/*'), Entry);
  if Handle = INVALID_HANDLE_VALUE then Exit;
  repeat
    Found := UTF8Encode(UnicodeString(PWideChar(@Entry.cFileName[0])));
    if (Found = '.') or (Found = '..') then Continue;
    { those of Windows itself, which it does not show either }
    if Entry.dwFileAttributes and FILE_ATTRIBUTE_SYSTEM <> 0 then Continue;
    if Count = Length(Result) then SetLength(Result, 16 + 2 * Count);
    Result[Count].Name := Found;
    Result[Count].IsFolder := Entry.dwFileAttributes and FILE_ATTRIBUTE_DIRECTORY <> 0;
    if not Result[Count].IsFolder then
      Result[Count].Size := Int64(Entry.nFileSizeHigh) shl 32 or Entry.nFileSizeLow;
    { Windows counts tenths of a microsecond since 1601 }
    Result[Count].Modified := (Int64(Entry.ftLastWriteTime.dwHighDateTime) shl 32 or
      Entry.ftLastWriteTime.dwLowDateTime) div 10000000 - kSecondsTo1970;
    Inc(Count);
  until not FindNextFileW(Handle, Entry);
  Windows.FindClose(Handle);
  SetLength(Result, Count);
end;

function PlatformFullName(const Name: RawByteString): RawByteString;
var
  Path, Full: UnicodeString;
  Size: DWORD;
  { where the last part of the name begins, which nobody asks here }
  Last: PWideChar;
begin
  Result := '';
  if Name = '' then Exit;
  Path := PathOf(Name);
  if GetFileAttributesW(PWideChar(Path)) = kInvalidAttributes then Exit;
  { once for the length, with the zero at the end, and once for the name }
  Size := GetFullPathNameW(PWideChar(Path), 0, nil, Last);
  if Size = 0 then Exit;
  SetLength(Full, Size);
  Size := GetFullPathNameW(PWideChar(Path), Size, PWideChar(Full), Last);
  SetLength(Full, Size);
  Result := WithSlashes(Full);
end;

{ ---- names of computers ---- }

type
  { the first of a list of addresses, as Windows has them for IP version 4 }
  PAddressText = ^TAddressText;
  TAddressText = record
    Next: PAddressText;
    Address: array[0..15] of AnsiChar;
    Mask: array[0..15] of AnsiChar;
    Context: DWORD;
  end;
  TNetworkParameters = record
    HostName, DomainName: array[0..131] of AnsiChar;
    CurrentServer: PAddressText;
    Servers: TAddressText;
    NodeType: LongWord;
    ScopeId: array[0..259] of AnsiChar;
    EnableRouting, EnableProxy, EnableDns: LongWord;
  end;
  PNetworkParameters = ^TNetworkParameters;

function GetNetworkParams(P: PNetworkParameters; var Size: ULONG): DWORD; stdcall; external 'iphlpapi.dll';

function PlatformNameServers: RawByteString;
var
  Room: RawByteString;
  Size: ULONG;
  Server: PAddressText;
begin
  Result := '';
  { this only says how much room it needs }
  Size := 0;
  GetNetworkParams(nil, Size);
  if Size < SizeOf(TNetworkParameters) then Exit;
  SetLength(Room, Size);
  if GetNetworkParams(@Room[1], Size) <> 0 then Exit;
  Server := @PNetworkParameters(@Room[1])^.Servers;
  while Server <> nil do
  begin
    if Server^.Address[0] <> #0 then
      Result := Result + 'nameserver ' + RawByteString(PAnsiChar(@Server^.Address[0])) + #10;
    Server := Server^.Next;
  end;
end;

function PlatformKnownHosts: RawByteString;
begin
  if not PlatformFile(WithSlashes(Wide(PlatformEnv('SystemRoot'))) + '/System32/drivers/etc/hosts', 1 shl 25,
    Result) then Result := '';
end;

{ ---- connections ---- }

const
  AF_INET = 2; AF_INET6 = 23;
  SOCK_STREAM = 1; SOCK_DGRAM = 2;
  IPPROTO_TCP = 6; TCP_NODELAY = 1;
  SOL_SOCKET = $FFFF; SO_ERROR = $1007; SO_EXCLUSIVEADDRUSE = not 4;
  SD_SEND = 1;
  FIONBIO = LONG($8004667E);
  FD_READ = 1; FD_WRITE = 2; FD_ACCEPT = 8; FD_CONNECT = 16; FD_CLOSE = 32;
  kFlagNoInherit = $80;
  WSAEACCES = 10013; WSAEINVAL = 10022; WSAEWOULDBLOCK = 10035; WSAEINPROGRESS = 10036; WSAEALREADY = 10037;
  WSAEMSGSIZE = 10040; WSAEAFNOSUPPORT = 10047; WSAEADDRNOTAVAIL = 10049; WSAENETDOWN = 10050; WSAENETUNREACH = 10051;
  WSAENETRESET = 10052; WSAECONNABORTED = 10053; WSAECONNRESET = 10054; WSAESHUTDOWN = 10058; WSAETIMEDOUT = 10060;
  WSAECONNREFUSED = 10061; WSAEHOSTDOWN = 10064; WSAEHOSTUNREACH = 10065;

type
  { As Windows has them. The numbers are small in truth, so they go into a TPlatformSocket. }
  TSocketHandle = PtrUInt;

  { sockaddr_in and sockaddr_in6: the port and the address have the highest byte first }
  TSockAddress = packed record
    Family: Word;
    Port: Word;
    case Boolean of
      False: (Four: array[0..3] of Byte; Zero: array[0..7] of Byte);
      True: (Flow: LongWord; Six: array[0..15] of Byte; Scope: LongWord);
  end;

  { How many, and then as many as there are: Windows allows more than the 64 of its own headers. }
  PSocketSet = ^TSocketSet;
  TSocketSet = record
    Count: LongWord;
    Sockets: array[0..0] of TSocketHandle;
  end;
  TWaitTime = record
    Seconds, Micros: LONG;
  end;

function WSAStartup(Version: Word; Data: Pointer): LongInt; stdcall; external 'ws2_32.dll';
function WSAGetLastError: LongInt; stdcall; external 'ws2_32.dll';
function WSASocketW(Family, Kind, Protocol: LongInt; Info: Pointer; Group, Flags: DWORD): TSocketHandle; stdcall;
  external 'ws2_32.dll';
function WSACreateEvent: THandle; stdcall; external 'ws2_32.dll';
function WSAEventSelect(S: TSocketHandle; Event: THandle; Events: LONG): LongInt; stdcall; external 'ws2_32.dll';
function WsConnect(S: TSocketHandle; A: Pointer; Len: LongInt): LongInt; stdcall; external 'ws2_32.dll' name 'connect';
function WsClose(S: TSocketHandle): LongInt; stdcall; external 'ws2_32.dll' name 'closesocket';
function WsSend(S: TSocketHandle; P: Pointer; Len, Flags: LongInt): LongInt; stdcall; external 'ws2_32.dll' name 'send';
function WsReceive(S: TSocketHandle; P: Pointer; Len, Flags: LongInt): LongInt; stdcall;
  external 'ws2_32.dll' name 'recv';
function WsShutdown(S: TSocketHandle; How: LongInt): LongInt; stdcall; external 'ws2_32.dll' name 'shutdown';
function WsControl(S: TSocketHandle; What: LONG; var Value: ULONG): LongInt; stdcall;
  external 'ws2_32.dll' name 'ioctlsocket';
function WsSetOption(S: TSocketHandle; Level, Name: LongInt; Value: Pointer; Len: LongInt): LongInt; stdcall;
  external 'ws2_32.dll' name 'setsockopt';
function WsGetOption(S: TSocketHandle; Level, Name: LongInt; Value: Pointer; var Len: LongInt): LongInt; stdcall;
  external 'ws2_32.dll' name 'getsockopt';
function WsBind(S: TSocketHandle; A: Pointer; Len: LongInt): LongInt; stdcall; external 'ws2_32.dll' name 'bind';
function WsListen(S: TSocketHandle; Count: LongInt): LongInt; stdcall; external 'ws2_32.dll' name 'listen';
function WsName(S: TSocketHandle; A: Pointer; var Len: LongInt): LongInt; stdcall;
  external 'ws2_32.dll' name 'getsockname';
function WsAccept(S: TSocketHandle; A, Len: Pointer): TSocketHandle; stdcall; external 'ws2_32.dll' name 'accept';
function WsSelect(Ignored: LongInt; Reading, Writing, Failing: PSocketSet; const Time: TWaitTime): LongInt; stdcall;
  external 'ws2_32.dll' name 'select';

var
  HasSockets: Boolean;
  { rings when something comes for a socket while PlatformPoll waits }
  SocketEvent: THandle;

{ Windows wants to be told that a program uses them. }
procedure NeedSockets;
var
  Data: array[0..1023] of Byte;
begin
  if HasSockets then Exit;
  HasSockets := True;
  WSAStartup($0202, @Data);
  SocketEvent := WSACreateEvent;
end;

{ ---- pipes ----

  The channel to a page process is a pipe, since Windows hands these on to other programs without any trouble. A pipe
  has no way to ask whether something is there. Instead reading and writing go on by themselves with a buffer that
  belongs to them, and ring the same bell as the sockets when they are done. Numbers below kFirstPipe are pipes. }

const
  kFirstPipe = -16;
  { bytes that go at once }
  kPipeRoom = 65536;

type
  PPipe = ^TPipe;
  TPipe = record
    Handle: THandle;
    { of the two things that can be under way. Windows writes into them, so they stay where they are }
    Reading, Writing: TOverlapped;
    IsReading, IsWriting, HasEnded: Boolean;
    { what has come, and how much of that was taken }
    Come, Taken: DWORD;
    Input, Output: array[0..kPipeRoom - 1] of Byte;
  end;

var
  Pipes: array of PPipe;

function PlatformSocketOfPipe(Pipe: PtrUInt): TPlatformSocket;
var
  I: LongInt;
begin
  NeedSockets;
  I := 0;
  while (I < Length(Pipes)) and (Pipes[I] <> nil) do Inc(I);
  if I = Length(Pipes) then SetLength(Pipes, I + 1);
  New(Pipes[I]);
  FillChar(Pipes[I]^, SizeOf(TPipe), 0);
  Pipes[I]^.Handle := Pipe;
  Result := kFirstPipe - I;
end;

{ nil for a socket }
function PipeOf(Socket: TPlatformSocket): PPipe;
begin
  if Socket > kFirstPipe then Exit(nil);
  Result := Pipes[kFirstPipe - Socket];
end;

{ Begins to read, if nothing is there that was not taken yet, and looks whether that has brought something. }
procedure LookAtPipe(P: PPipe);
var
  Count: DWORD;
begin
  if P^.IsWriting and GetOverlappedResult(P^.Handle, P^.Writing, Count, False) then P^.IsWriting := False
  else if P^.IsWriting and (GetLastError <> ERROR_IO_INCOMPLETE) then
  begin
    P^.IsWriting := False;
    P^.HasEnded := True;
  end;
  if not P^.IsReading and (P^.Come = P^.Taken) and not P^.HasEnded then
  begin
    P^.Come := 0;
    P^.Taken := 0;
    FillChar(P^.Reading, SizeOf(P^.Reading), 0);
    P^.Reading.hEvent := SocketEvent;
    { also if it has something at once, the result is asked for in the same way }
    if ReadFile(P^.Handle, P^.Input, kPipeRoom, Count, @P^.Reading) or (GetLastError = ERROR_IO_PENDING) then
      P^.IsReading := True
    else
      P^.HasEnded := True;
  end;
  if not P^.IsReading then Exit;
  if GetOverlappedResult(P^.Handle, P^.Reading, Count, False) then
  begin
    P^.IsReading := False;
    P^.Come := Count;
  end
  else if GetLastError <> ERROR_IO_INCOMPLETE then
  begin
    P^.IsReading := False;
    P^.HasEnded := True;
  end;
end;

function SendToPipe(P: PPipe; From: Pointer; Len: SizeInt; out Done: SizeInt): TPlatformSocketError;
var
  Count: DWORD;
begin
  Done := 0;
  LookAtPipe(P);
  if P^.HasEnded then Exit(pseReset);
  if P^.IsWriting then Exit(pseWouldBlock);
  Done := Min(Len, kPipeRoom);
  Move(From^, P^.Output, Done);
  FillChar(P^.Writing, SizeOf(P^.Writing), 0);
  P^.Writing.hEvent := SocketEvent;
  Result := pseOk;
  if WriteFile(P^.Handle, P^.Output, Done, Count, @P^.Writing) or (GetLastError = ERROR_IO_PENDING) then
    P^.IsWriting := True
  else
  begin
    P^.HasEnded := True;
    Done := 0;
    Result := pseReset;
  end;
end;

function ReceiveFromPipe(P: PPipe; Into: Pointer; MaxLen: SizeInt; out Done: SizeInt): TPlatformSocketError;
begin
  LookAtPipe(P);
  Done := Min(MaxLen, SizeInt(P^.Come) - P^.Taken);
  if Done > 0 then
  begin
    Move(P^.Input[P^.Taken], Into^, Done);
    Inc(P^.Taken, Done);
    Exit(pseOk);
  end;
  { nothing and no error: the other side has gone }
  if P^.HasEnded then Result := pseOk else Result := pseWouldBlock;
end;

procedure ClosePipe(Socket: TPlatformSocket);
var
  P: PPipe;
  Count: DWORD;
begin
  P := PipeOf(Socket);
  { what was written last still has to arrive, but nobody waits for ever for that }
  if P^.IsWriting and (P^.Handle <> 0) and not GetOverlappedResult(P^.Handle, P^.Writing, Count, False) then Sleep(10);
  CancelIoEx(P^.Handle, nil);
  { Windows may write into the record until this is over }
  if P^.IsReading then GetOverlappedResult(P^.Handle, P^.Reading, Count, True);
  if P^.IsWriting then GetOverlappedResult(P^.Handle, P^.Writing, Count, True);
  CloseHandle(P^.Handle);
  Dispose(P);
  Pipes[kFirstPipe - Socket] := nil;
end;

function SocketError(Error: LongInt): TPlatformSocketError;
begin
  case Error of
    0: Result := pseOk;
    WSAEWOULDBLOCK, WSAEINPROGRESS, WSAEALREADY: Result := pseWouldBlock;
    WSAECONNREFUSED: Result := pseRefused;
    WSAECONNRESET, WSAECONNABORTED, WSAENETRESET, WSAESHUTDOWN: Result := pseReset;
    WSAETIMEDOUT: Result := pseTimedOut;
    WSAENETUNREACH, WSAEHOSTUNREACH, WSAENETDOWN, WSAEHOSTDOWN: Result := pseUnreachable;
    WSAEADDRNOTAVAIL, WSAEINVAL, WSAEAFNOSUPPORT: Result := pseAddressInvalid;
    WSAEACCES: Result := pseDenied;
    WSAEMSGSIZE: Result := pseMessageTooBig;
  else
    Result := pseFailed;
  end;
end;

{ Calls to it do not wait, and what is written goes at once: whoever writes here has collected it already. }
procedure Prepare(Socket: TPlatformSocket; Datagram: Boolean);
var
  One: ULONG;
begin
  One := 1;
  WsControl(Socket, FIONBIO, One);
  if not Datagram then WsSetOption(Socket, IPPROTO_TCP, TCP_NODELAY, @One, SizeOf(One));
end;

function PlatformConnect(const Address: RawByteString; Port: Word; Datagram: Boolean;
  out Socket: TPlatformSocket): TPlatformSocketError;
var
  A: TSockAddress;
  Kind, Len: LongInt;
begin
  NeedSockets;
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
  Socket := TPlatformSocket(WSASocketW(A.Family, Kind, 0, nil, 0, kFlagNoInherit));
  if Socket = NoSocket then Exit(SocketError(WSAGetLastError));
  Prepare(Socket, Datagram);
  if WsConnect(Socket, @A, Len) = 0 then Exit(pseOk);
  Result := SocketError(WSAGetLastError);
  if Result <> pseWouldBlock then PlatformCloseSocket(Socket);
end;

function PlatformConnected(Socket: TPlatformSocket): TPlatformSocketError;
var
  Error, Len: LongInt;
begin
  Error := 0;
  Len := SizeOf(Error);
  if WsGetOption(Socket, SOL_SOCKET, SO_ERROR, @Error, Len) <> 0 then Exit(pseFailed);
  Result := SocketError(Error);
end;

function PlatformSend(Socket: TPlatformSocket; P: Pointer; Len: SizeInt; out Done: SizeInt): TPlatformSocketError;
begin
  if Socket <= kFirstPipe then Exit(SendToPipe(PipeOf(Socket), P, Len, Done));
  Done := WsSend(Socket, P, Min(Len, 1 shl 30), 0);
  if Done >= 0 then Exit(pseOk);
  Done := 0;
  Result := SocketError(WSAGetLastError);
end;

function PlatformReceive(Socket: TPlatformSocket; P: Pointer; MaxLen: SizeInt; out Done: SizeInt): TPlatformSocketError;
begin
  if Socket <= kFirstPipe then Exit(ReceiveFromPipe(PipeOf(Socket), P, MaxLen, Done));
  Done := WsReceive(Socket, P, Min(MaxLen, 1 shl 30), 0);
  if Done >= 0 then Exit(pseOk);
  Done := 0;
  { a packet that is longer than there is room: its first part has come, as other systems do it }
  if WSAGetLastError = WSAEMSGSIZE then
  begin
    Done := MaxLen;
    Exit(pseOk);
  end;
  Result := SocketError(WSAGetLastError);
end;

procedure PlatformShutdown(Socket: TPlatformSocket);
begin
  WsShutdown(Socket, SD_SEND);
end;

procedure PlatformCloseSocket(var Socket: TPlatformSocket);
begin
  if Socket <= kFirstPipe then ClosePipe(Socket)
  else if Socket <> NoSocket then WsClose(Socket);
  Socket := NoSocket;
end;

{ Asks without waiting which of them are ready. A connection that failed is in the third set. }
function AskSockets(var Sockets: array of TPlatformPoll): Boolean;
const
  kNoTime: TWaitTime = (Seconds: 0; Micros: 0);
var
  Room: array[0..2] of array of TSocketHandle;
  I, Total: SizeInt;
  Which: LongInt;
  Pipe: PPipe;

  procedure Add(Which: LongInt; Socket: TPlatformSocket);
  begin
    with PSocketSet(Room[Which])^ do
    begin
      {$push}{$R-}Sockets[Count] := Socket;{$pop}
      Inc(Count);
    end;
  end;

  function IsIn(Which: LongInt; Socket: TPlatformSocket): Boolean;
  var
    J: SizeInt;
  begin
    with PSocketSet(Room[Which])^ do
      for J := 0 to SizeInt(Count) - 1 do
        {$push}{$R-}if Sockets[J] = TSocketHandle(Socket) then Exit(True);{$pop}
    Result := False;
  end;

begin
  Result := False;
  for Which := 0 to 2 do SetLength(Room[Which], Length(Sockets) + 1);
  Total := 0;
  for I := 0 to High(Sockets) do
  begin
    Sockets[I].CanRead := False;
    Sockets[I].CanWrite := False;
    if Sockets[I].Socket = WindowMessages then
    begin
      Sockets[I].CanRead := Sockets[I].WantRead and (GetQueueStatus(QS_ALLINPUT) shr 16 <> 0);
      Result := Result or Sockets[I].CanRead;
    end
    else if Sockets[I].Socket <= kFirstPipe then
    begin
      Pipe := PipeOf(Sockets[I].Socket);
      LookAtPipe(Pipe);
      Sockets[I].CanRead := Sockets[I].WantRead and (Pipe^.HasEnded or (Pipe^.Come > Pipe^.Taken));
      Sockets[I].CanWrite := Sockets[I].WantWrite and (Pipe^.HasEnded or not Pipe^.IsWriting);
      Result := Result or Sockets[I].CanRead or Sockets[I].CanWrite;
    end
    else if Sockets[I].WantRead or Sockets[I].WantWrite then
    begin
      if Sockets[I].WantRead then Add(0, Sockets[I].Socket);
      if Sockets[I].WantWrite then Add(1, Sockets[I].Socket);
      Add(2, Sockets[I].Socket);
      Inc(Total);
    end;
  end;
  { with nothing to ask for it would be an error }
  if (Total = 0) or (WsSelect(0, Pointer(Room[0]), Pointer(Room[1]), Pointer(Room[2]), kNoTime) <= 0) then Exit;
  Result := True;
  for I := 0 to High(Sockets) do
    if Sockets[I].Socket > WindowMessages then
    begin
      Sockets[I].CanRead := Sockets[I].WantRead and (IsIn(0, Sockets[I].Socket) or IsIn(2, Sockets[I].Socket));
      Sockets[I].CanWrite := Sockets[I].WantWrite and (IsIn(1, Sockets[I].Socket) or IsIn(2, Sockets[I].Socket));
    end;
end;

{ Windows waits for sockets in one way and for windows in another. Both can ring a bell, though, and so can the clock.
  After each ring it is asked what there is. }
function PlatformPoll(var Sockets: array of TPlatformPoll; Micros: Int64): Boolean;
const
  { also for what was there before and has been looked at, but not taken }
  kInputAvailable = 4;
var
  Bells: array[0..1] of THandle;
  Until_, Left: Int64;
  Events: LONG;
  I: SizeInt;
  Count, Windows_: DWORD;
begin
  NeedSockets;
  Until_ := PlatformMicros + Micros;
  Windows_ := 0;
  repeat
    { To begin to read from a pipe makes the bell silent, so that comes before all else: it could have rung for another
      one. }
    for I := 0 to High(Sockets) do
      if Sockets[I].Socket <= kFirstPipe then LookAtPipe(PipeOf(Sockets[I].Socket));
    { before they are asked, so that nothing can come in between }
    ResetEvent(SocketEvent);
    for I := 0 to High(Sockets) do
      if Sockets[I].Socket = WindowMessages then Windows_ := QS_ALLINPUT
      else if (Micros <> 0) and (Sockets[I].Socket > kFirstPipe) then
      begin
        Events := 0;
        if Sockets[I].WantRead then Events := FD_READ or FD_ACCEPT or FD_CLOSE;
        if Sockets[I].WantWrite then Events := Events or FD_WRITE or FD_CONNECT or FD_CLOSE;
        WSAEventSelect(Sockets[I].Socket, SocketEvent, Events);
      end;
    Result := AskSockets(Sockets);
    if Result or (Micros = 0) then Break;
    Count := 1;
    Bells[0] := SocketEvent;
    if Micros > 0 then
    begin
      Left := Until_ - PlatformMicros;
      if Left <= 0 then Break;
      SetTimer(Left);
      Bells[1] := Timer;
      Count := 2;
    end;
    MsgWaitForMultipleObjectsEx(Count, Bells, INFINITE, Windows_, kInputAvailable);
  until False;
  if Micros = 0 then Exit;
  { they do not ring any more. This leaves them as they were otherwise }
  for I := 0 to High(Sockets) do
    if Sockets[I].Socket > WindowMessages then WSAEventSelect(Sockets[I].Socket, 0, 0);
end;

function PlatformListen(var Port: Word; out Socket: TPlatformSocket): Boolean;
var
  A: TSockAddress;
  Len, One: LongInt;
begin
  NeedSockets;
  Result := False;
  Socket := TPlatformSocket(WSASocketW(AF_INET, SOCK_STREAM, 0, nil, 0, kFlagNoInherit));
  if Socket = NoSocket then Exit;
  Prepare(Socket, False);
  One := 1;
  { nobody else can take the same port, which Windows would allow }
  WsSetOption(Socket, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, @One, SizeOf(One));
  FillChar(A, SizeOf(A), 0);
  A.Family := AF_INET;
  A.Port := NtoBE(Port);
  { 127.0.0.1: nobody from outside }
  A.Four[0] := 127;
  A.Four[3] := 1;
  Len := 16;
  if (WsBind(Socket, @A, 16) <> 0) or (WsListen(Socket, 16) <> 0) or (WsName(Socket, @A, Len) <> 0) then
  begin
    PlatformCloseSocket(Socket);
    Exit;
  end;
  Port := BEtoN(A.Port);
  Result := True;
end;

function PlatformAccept(Listener: TPlatformSocket): TPlatformSocket;
begin
  Result := TPlatformSocket(WsAccept(Listener, nil, nil));
  if Result <> NoSocket then Prepare(Result, False);
end;

initialization
  { what becomes bytes without a word about how is UTF-8, as on the other systems }
  SetMultiByteConversionCodePage(CP_UTF8);
  { a program with a window of its own has nowhere to write to, which must not be a mistake }
  if not IsConsole then
  begin
    Assign(Output, 'NUL');
    Rewrite(Output);
    Assign(ErrOutput, 'NUL');
    Rewrite(ErrOutput);
    Assign(StdErr, 'NUL');
    Rewrite(StdErr);
  end;
  QueryPerformanceFrequency(CounterRate);
  FirstMicros := PlatformMicros;
  FirstBeats := Beats;
  { as in C++, x / 0 is infinity and 0 / 0 no number, and not an error. Holds
    for the threads made later too }
  SetExceptionMask([exInvalidOp, exDenormalized, exZeroDivide, exOverflow, exUnderflow, exPrecision]);
end.
