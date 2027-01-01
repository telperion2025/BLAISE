{ blaise.processes - starts page processes on Windows, and takes their rights away. There is one unit of this name for
  each system. After Chromium 150's sandbox/win/src/restricted_token_utils.cc, job.cc, target_process.cc,
  target_services.cc and process_mitigations.cc, and sandbox/policy/win/sandbox_win.cc. Copyright 2006-2012 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  How the rights go: whatever a process does, Windows looks at its token, a list of who it is. A page process gets one
  in which all of that only counts where something is forbidden, and which has to pass a second test besides as
  "nobody", whom nothing is allowed. It also has the lowest rank, "untrusted", below that of everything that belongs to
  the person. With such a token a program cannot even start, though, so its first thread borrows a better one, and
  gives that back in PlatformGiveUpRights. Around all of this is a job, a cage in which there can be only one process,
  without the clipboard, and which ends when the browser does.

  What is different here: Chromium gives its processes a desktop of their own, and forbids them the part of the system
  that draws windows altogether. This program has its page processes and its window in one file, and Windows prepares
  that part for it as soon as it starts. So it is still there, which PlatformMissingLimits says. }
unit blaise.processes;

{$mode delphi}{$H+}

interface

uses
  blaise.platform;

type
  { this program, started once more for one task }
  TPlatformChild = record
    { For speaking with it: whoever reads finds what the other one has written. PlatformSend, PlatformReceive and
      PlatformPoll take it like a connection. It also ends when the other one ends }
    Channel: TPlatformSocket;
    { memory that both see at once, with zeros in it at first }
    Shared: PByte;
    SharedSize: PtrUInt;
    { for the system. 0: it has ended }
    Id: PtrInt;
    { how it ended: the number that it gave itself, or below 0 if the system has ended it }
    ExitCode: LongInt;
    {$ifdef WINDOWS}
    { a cage around it, that ends all that is in it when it is closed }
    Job: PtrInt;
    {$endif}
  end;

{ Starts this program once more, with Role as its only argument. It gets the channel and the shared memory, and nothing
  else that is open here. False if that does not work. }
function PlatformStartChild(const Role: RawByteString; SharedSize: PtrUInt; out Child: TPlatformChild): Boolean;
{ Has it ended? Then ExitCode says how. }
function PlatformHasEnded(var Child: TPlatformChild): Boolean;
{ Ends it at once, whatever it is doing, and gives back all that belongs to it here. }
procedure PlatformEndChild(var Child: TPlatformChild);
{ In the program that was started: the other ends. False if it was not started like that. }
function PlatformJoinParent(out Channel: TPlatformSocket; out Shared: PByte; out SharedSize: PtrUInt): Boolean;
{ In the program that was started: gives up all rights that it does not need for calculating, and for speaking over the
  channel. From then on it can open no file, connect to nothing, start nothing and touch no other program, and there is
  no way back. All that it needs of files has to be read before. '' if all went well, or else what did not work: then it
  must not go on with anything that comes from others. }
function PlatformGiveUpRights: RawByteString;
{ What PlatformGiveUpRights does not take away on this system, in a few words. '' if nothing is missing. }
function PlatformMissingLimits: RawByteString;

implementation

uses
  SysUtils, Windows;

type
  TBasicLimits = record
    PerProcessTime, PerJobTime: Int64;
    LimitFlags: DWORD;
    MinimumWorkingSet, MaximumWorkingSet: SIZE_T;
    ActiveProcessLimit: DWORD;
    Affinity: PtrUInt;
    PriorityClass, SchedulingClass: DWORD;
  end;
  TExtendedLimits = record
    Basic: TBasicLimits;
    IoCounters: array[0..5] of QWord;
    ProcessMemoryLimit, JobMemoryLimit, PeakProcessMemory, PeakJobMemory: SIZE_T;
  end;
  { TStartupInfoW, and which of the things that are open the new process gets }
  TStartup = record
    Info: TStartupInfoW;
    Attributes: Pointer;
  end;
  TSidEntry = record
    Sid: PSID;
    Attributes: DWORD;
  end;
  PSidEntry = ^TSidEntry;
  TGroups = record
    Count: DWORD;
    Entries: array[0..0] of TSidEntry;
  end;
  PGroups = ^TGroups;
  TProcessHandle = THandle;

const
  kFirstInstanceOnly = $00080000;
  kRejectRemote = 8;
  kExtendedStartup = $00080000;
  { It has no window for text. With CREATE_NO_WINDOW Windows would still start a program that belongs to such a window,
    and the cage has no room for a second one. }
  kDetached = $00000008;
  kHandleList = $00020002;
  { of a job }
  kUiLimits = 4;
  kExtendedLimits = 9;
  kLimitActiveProcess = $8;
  kLimitDieOnException = $400;
  kLimitEndOnClose = $2000;
  { all of them: other windows, both ways of the clipboard, settings, display, atoms, desktops, and turning off }
  kAllUiLimits = $FF;
  { of a token }
  kUser = 1;
  kGroups = 2;
  kIntegrity = 25;
  kIsIntegrity = $20;
  kIsLogon = $C0000000;
  kNoPrivileges = 1;
  kImpersonation = 2;
  { of a process: what it cannot do from then on }
  kExtensionPoints = 6;
  kFonts = 9;
  kImages = 10;
  kChildren = 13;

function CreateRestrictedToken(Existing: THandle; Flags, CountDisabled: DWORD; Disabled: Pointer;
  CountPrivileges: DWORD; Privileges: Pointer; CountRestricting: DWORD; Restricting: Pointer;
  out Token: THandle): BOOL; stdcall; external 'advapi32.dll';
function DuplicateTokenEx(Token: THandle; Access: DWORD; Security: Pointer; Level, Kind: LongInt;
  out New_: THandle): BOOL; stdcall; external 'advapi32.dll';
function CreateProcessAsUserW(Token: THandle; Name, Line: PWideChar; ProcessSecurity, ThreadSecurity: Pointer;
  Inherits_: BOOL; Flags: DWORD; Environment, Folder: Pointer; var Startup: TStartup;
  out Info: TProcessInformation): BOOL; stdcall; external 'advapi32.dll';
function SetThreadToken(Thread: PHandle; Token: THandle): BOOL; stdcall; external 'advapi32.dll';
function RevertToSelf: BOOL; stdcall; external 'advapi32.dll';
function OpenProcessToken(Process: THandle; Access: DWORD; out Token: THandle): BOOL; stdcall;
  external 'advapi32.dll';
function GetTokenInformation(Token: THandle; What: LongInt; Info: Pointer; Size: DWORD; out Needed: DWORD): BOOL;
  stdcall; external 'advapi32.dll';
function SetTokenInformation(Token: THandle; What: LongInt; Info: Pointer; Size: DWORD): BOOL; stdcall;
  external 'advapi32.dll';
function ConvertStringSidToSidW(Text: PWideChar; out Sid: PSID): BOOL; stdcall; external 'advapi32.dll';
function CreateJobObjectW(Security: Pointer; Name: PWideChar): THandle; stdcall; external 'kernel32.dll';
function SetInformationJobObject(Job: THandle; What: LongInt; Info: Pointer; Size: DWORD): BOOL; stdcall;
  external 'kernel32.dll';
function AssignProcessToJobObject(Job, Process: THandle): BOOL; stdcall; external 'kernel32.dll';
function InitializeProcThreadAttributeList(List: Pointer; Count, Flags: DWORD; var Size: SIZE_T): BOOL; stdcall;
  external 'kernel32.dll';
function UpdateProcThreadAttribute(List: Pointer; Flags: DWORD; Attribute: PtrUInt; Value: Pointer; Size: SIZE_T;
  Previous, ReturnSize: Pointer): BOOL; stdcall; external 'kernel32.dll';
procedure DeleteProcThreadAttributeList(List: Pointer); stdcall; external 'kernel32.dll';
function SetProcessMitigationPolicy(What: LongInt; Policy: Pointer; Size: SIZE_T): BOOL; stdcall;
  external 'kernel32.dll';

{ ---- tokens ---- }

{ Gives a token a rank. Whoever has a lower one than something cannot change it, whatever else may be allowed. }
function SetIntegrity(Token: THandle; const Level: UnicodeString): Boolean;
var
  Entry: TSidEntry;
begin
  Entry.Attributes := kIsIntegrity;
  if not ConvertStringSidToSidW(PWideChar(Level), Entry.Sid) then Exit(False);
  Result := SetTokenInformation(Token, kIntegrity, @Entry, SizeOf(Entry));
  LocalFree(HLOCAL(Entry.Sid));
end;

function TokenPart(Token: THandle; What: LongInt): TBytes;
var
  Size: DWORD;
begin
  Result := nil;
  Size := 0;
  GetTokenInformation(Token, What, nil, 0, Size);
  SetLength(Result, Size);
  if (Size = 0) or not GetTokenInformation(Token, What, @Result[0], Size, Size) then Result := nil;
end;

{ Makes both tokens for a page process. Locked is the one that it has in the end: the person and all groups count only
  where something is forbidden to them, it has no privileges, and as a second test it is nobody. First is the one that
  it begins with: the person as usual, but marked as restricted, since Windows lets a restricted process borrow no
  other kind. }
function MakeTokens(out Locked, First: THandle): Boolean;
const
  kLowIntegrity = 'S-1-16-4096';
var
  Own, Whole: THandle;
  User, Groups: TBytes;
  All: array of TSidEntry;
  Off: array of TSidEntry;
  Nobody: TSidEntry;
  Entry: TSidEntry;
  I: LongInt;
begin
  Result := False;
  Locked := 0;
  First := 0;
  if not OpenProcessToken(GetCurrentProcess, TOKEN_ALL_ACCESS, Own) then Exit;
  User := TokenPart(Own, kUser);
  Groups := TokenPart(Own, kGroups);
  All := nil;
  Off := nil;
  Whole := 0;
  Nobody.Sid := nil;
  Nobody.Attributes := 0;
  if (User <> nil) and (Groups <> nil) and ConvertStringSidToSidW('S-1-0-0', Nobody.Sid) then
  begin
    Entry := PSidEntry(@User[0])^;
    Entry.Attributes := 0;
    All := [Entry];
    Off := [Entry];
    for I := 0 to LongInt(PGroups(@Groups[0])^.Count) - 1 do
    begin
      {$push}{$R-}
      Entry := PGroups(@Groups[0])^.Entries[I];
      {$pop}
      { the rank stands among the groups as well, but is no group }
      if Entry.Attributes and kIsIntegrity <> 0 then Continue;
      Entry.Attributes := 0;
      Insert(Entry, All, Length(All));
      Insert(Entry, Off, Length(Off));
    end;
    Result := CreateRestrictedToken(Own, kNoPrivileges, Length(Off), @Off[0], 0, nil, 1, @Nobody, Locked) and
      SetIntegrity(Locked, kLowIntegrity) and
      CreateRestrictedToken(Own, 0, 0, nil, 0, nil, Length(All), @All[0], Whole) and
      SetIntegrity(Whole, kLowIntegrity) and
      DuplicateTokenEx(Whole, TOKEN_ALL_ACCESS, nil, kImpersonation, kImpersonation, First);
  end;
  if Nobody.Sid <> nil then LocalFree(HLOCAL(Nobody.Sid));
  if Whole <> 0 then CloseHandle(Whole);
  CloseHandle(Own);
end;

{ ---- the browser's side ---- }

{ A cage for one process. It ends with the browser, whatever happens to that. }
function MakeJob: THandle;
var
  Limits: TExtendedLimits;
  Ui: DWORD;
begin
  Result := CreateJobObjectW(nil, nil);
  if Result = 0 then Exit;
  FillChar(Limits, SizeOf(Limits), 0);
  Limits.Basic.LimitFlags := kLimitActiveProcess or kLimitDieOnException or kLimitEndOnClose;
  Limits.Basic.ActiveProcessLimit := 1;
  Ui := kAllUiLimits;
  if SetInformationJobObject(Result, kExtendedLimits, @Limits, SizeOf(Limits)) and
    SetInformationJobObject(Result, kUiLimits, @Ui, SizeOf(Ui)) then Exit;
  CloseHandle(Result);
  Result := 0;
end;

{ A pipe with both of its ends. Theirs can be handed on. The name cannot be guessed, and nobody can have made one of
  that name before. }
function MakePipe(out Ours, Theirs: THandle): Boolean;
const
  kRoom = 1 shl 20;
var
  Name: UnicodeString;
  Chance: array[0..1] of QWord;
  Security: TSecurityAttributes;
begin
  Result := False;
  Theirs := INVALID_HANDLE_VALUE;
  Ours := INVALID_HANDLE_VALUE;
  if not PlatformRandom(@Chance, SizeOf(Chance)) then Exit;
  Name := UnicodeString('\\.\pipe\blaise.' + IntToHex(Chance[0], 16) + IntToHex(Chance[1], 16));
  Ours := CreateNamedPipeW(PWideChar(Name), PIPE_ACCESS_DUPLEX or FILE_FLAG_OVERLAPPED or kFirstInstanceOnly,
    PIPE_TYPE_BYTE or PIPE_READMODE_BYTE or kRejectRemote, 1, kRoom, kRoom, 0, nil);
  if Ours = INVALID_HANDLE_VALUE then Exit;
  Security.nLength := SizeOf(Security);
  Security.lpSecurityDescriptor := nil;
  Security.bInheritHandle := True;
  { No program at the other end can act in the name of the browser. }
  Theirs := CreateFileW(PWideChar(Name), GENERIC_READ or GENERIC_WRITE, 0, @Security, OPEN_EXISTING,
    FILE_FLAG_OVERLAPPED or SECURITY_SQOS_PRESENT or SECURITY_ANONYMOUS, 0);
  Result := Theirs <> INVALID_HANDLE_VALUE;
  if not Result then CloseHandle(Ours);
end;

function PlatformStartChild(const Role: RawByteString; SharedSize: PtrUInt; out Child: TPlatformChild): Boolean;
var
  Ours, Theirs, Mapping, Locked, First: THandle;
  Security: TSecurityAttributes;
  Startup: TStartup;
  Info: TProcessInformation;
  Given: array[0..1] of THandle;
  Size: SIZE_T;
  Attributes: TBytes;
  Path, Line: UnicodeString;
begin
  Result := False;
  Child := Default(TPlatformChild);
  Child.Channel := NoSocket;
  SetLength(Path, 32768);
  SetLength(Path, GetModuleFileNameW(0, PWideChar(Path), Length(Path)));
  if Path = '' then Exit;
  Security.nLength := SizeOf(Security);
  Security.lpSecurityDescriptor := nil;
  Security.bInheritHandle := True;
  { from the file that memory goes to when there is not enough of it, so no file of its own }
  Mapping := CreateFileMappingW(INVALID_HANDLE_VALUE, @Security, PAGE_READWRITE, SharedSize shr 32,
    DWORD(SharedSize), nil);
  if Mapping = 0 then Exit;
  if not MakePipe(Ours, Theirs) then
  begin
    CloseHandle(Mapping);
    Exit;
  end;
  Child.Shared := MapViewOfFile(Mapping, FILE_MAP_ALL_ACCESS, 0, 0, SharedSize);
  Child.SharedSize := SharedSize;
  Child.Job := MakeJob;
  FillChar(Info, SizeOf(Info), 0);
  if (Child.Shared <> nil) and (Child.Job <> 0) and MakeTokens(Locked, First) then
  begin
    { only these two of all that is open here }
    Given[0] := Theirs;
    Given[1] := Mapping;
    Size := 0;
    InitializeProcThreadAttributeList(nil, 1, 0, Size);
    SetLength(Attributes, Size);
    FillChar(Startup, SizeOf(Startup), 0);
    Startup.Info.cb := SizeOf(Startup);
    Startup.Attributes := @Attributes[0];
    Line := '"' + Path + '" ' + UnicodeString(Role) + ' ' + UnicodeString(IntToStr(Theirs)) + ' ' +
      UnicodeString(IntToStr(Mapping));
    if InitializeProcThreadAttributeList(Startup.Attributes, 1, 0, Size) then
    begin
      if UpdateProcThreadAttribute(Startup.Attributes, 0, kHandleList, @Given, SizeOf(Given), nil, nil) and
        CreateProcessAsUserW(Locked, PWideChar(Path), PWideChar(Line), nil, nil, True,
          CREATE_SUSPENDED or kDetached or kExtendedStartup, nil, nil, Startup, Info) then
      begin
        { Before its first step it is in the cage, and has the token that it begins with. }
        Result := AssignProcessToJobObject(Child.Job, Info.hProcess) and SetThreadToken(@Info.hThread, First) and
          (ResumeThread(Info.hThread) <> DWORD(-1));
        if not Result then TerminateProcess(Info.hProcess, 1);
        CloseHandle(Info.hThread);
      end;
      DeleteProcThreadAttributeList(Startup.Attributes);
    end;
  end;
  if Locked <> 0 then CloseHandle(Locked);
  if First <> 0 then CloseHandle(First);
  CloseHandle(Theirs);
  CloseHandle(Mapping);
  if Result then
  begin
    Child.Id := Info.hProcess;
    Child.Channel := PlatformSocketOfPipe(Ours);
    Exit;
  end;
  if Info.hProcess <> 0 then CloseHandle(Info.hProcess);
  CloseHandle(Ours);
  if Child.Shared <> nil then UnmapViewOfFile(Child.Shared);
  if Child.Job <> 0 then CloseHandle(Child.Job);
  Child.Shared := nil;
  Child.Job := 0;
end;

function PlatformHasEnded(var Child: TPlatformChild): Boolean;
var
  Code: DWORD;
begin
  if Child.Id = 0 then Exit(True);
  Result := WaitForSingleObject(Child.Id, 0) = WAIT_OBJECT_0;
  if not Result then Exit;
  Code := 0;
  GetExitCodeProcess(Child.Id, Code);
  { the numbers with which Windows ends a program are very large, and so below 0 here }
  Child.ExitCode := LongInt(Code);
  CloseHandle(Child.Id);
  Child.Id := 0;
end;

procedure PlatformEndChild(var Child: TPlatformChild);
begin
  if (Child.Id <> 0) and not PlatformHasEnded(Child) then
  begin
    TerminateProcess(Child.Id, DWORD(-9));
    CloseHandle(Child.Id);
    Child.Id := 0;
    Child.ExitCode := -9;
  end;
  PlatformCloseSocket(Child.Channel);
  if Child.Shared <> nil then UnmapViewOfFile(Child.Shared);
  if Child.Job <> 0 then CloseHandle(Child.Job);
  Child.Shared := nil;
  Child.Job := 0;
end;

{ ---- the side of the page process ---- }

function PlatformJoinParent(out Channel: TPlatformSocket; out Shared: PByte; out SharedSize: PtrUInt): Boolean;
var
  Pipe, Mapping: Int64;
  Info: TMemoryBasicInformation;
begin
  Channel := NoSocket;
  Shared := nil;
  SharedSize := 0;
  { They have the same numbers here as there, and the browser has written these behind the role. }
  Pipe := StrToInt64Def(ParamStr(2), 0);
  Mapping := StrToInt64Def(ParamStr(3), 0);
  if (Pipe <= 0) or (Mapping <= 0) then Exit(False);
  Shared := MapViewOfFile(Mapping, FILE_MAP_ALL_ACCESS, 0, 0, 0);
  if Shared = nil then Exit(False);
  if VirtualQuery(Shared, Info, SizeOf(Info)) <> 0 then SharedSize := Info.RegionSize;
  CloseHandle(Mapping);
  Channel := PlatformSocketOfPipe(Pipe);
  Result := True;
end;

function PlatformGiveUpRights: RawByteString;
const
  kUntrusted = 'S-1-16-0';
var
  Token: THandle;
  One, Three: DWORD;
begin
  One := 1;
  Three := 3;
  { These are for the case that something is wrong in Windows itself, and none of them exists on all versions. So it is
    no error if one is refused. No program can put parts of its own into this one; only fonts of the system; no code
    from other computers or from files of low rank; and no children, which the cage forbids too. }
  SetProcessMitigationPolicy(kExtensionPoints, @One, SizeOf(One));
  SetProcessMitigationPolicy(kFonts, @One, SizeOf(One));
  SetProcessMitigationPolicy(kImages, @Three, SizeOf(Three));
  SetProcessMitigationPolicy(kChildren, @One, SizeOf(One));
  { The rank first, as long as the borrowed token still allows that. }
  if not OpenProcessToken(GetCurrentProcess, TOKEN_QUERY or TOKEN_ADJUST_DEFAULT, Token) then
    Exit('OpenProcessToken ' + IntToStr(GetLastError));
  Result := '';
  if not SetIntegrity(Token, kUntrusted) then Result := 'integrity ' + IntToStr(GetLastError);
  CloseHandle(Token);
  if Result <> '' then Exit;
  { Here the borrowed token goes back. From now on the process is what its own one says. }
  if not RevertToSelf then Exit('RevertToSelf ' + IntToStr(GetLastError));
end;

{ Wine is Windows for programs on other systems. It keeps the tokens, but hardly ever asks them. }
function PlatformMissingLimits: RawByteString;
begin
  if GetProcAddress(GetModuleHandleW('ntdll.dll'), 'wine_get_version') <> nil then
    Exit('Wine does not hold a program to its token: files and network stay open to it');
  Result := 'the part of Windows that draws windows can still be called';
end;

end.
