{ blaise.threads - threads on Linux without the C library. Free Pascal leaves them to that library's pthreads there, in
  its unit cthreads, and BLAISE has no such library. This unit asks the kernel itself, and gives Free Pascal what it
  needs for its own BeginThread, critical sections and events. Written for this port. Copyright (c) 2026 telperion2025.
  BSD licence, see LICENSE.

  The kernel has one call for all waiting, futex: sleep as long as a number in memory has this value, and wake up those
  that sleep there. A lock and an event are such a number each.

  Every thread needs its own copy of the threadvars, among them the free blocks of the heap and the exceptions that are
  being handled. The compiler calls a function that says where they are, and that one finds them with a register whose
  value the kernel keeps for each thread: gs on x86_64 and tpidr_el0 on ARM. The C library has fs on x86_64, and is left
  alone: a program that was built through LLVM has that library for starting, ending and exceptions. On ARM both would
  want the same register, so there this unit cannot be in one program with it.

  What is not here: suspending and killing threads, priorities, and names. Free Pascal then says that threads are not
  supported, as it did before. }
unit blaise.threads;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

uses
  Linux;

const
  { With these the kernel makes a thread and not a process: the same memory, files, folder and signals, and one process
    for all who look from outside. }
  kFlagsOfThreads = CLONE_VM or CLONE_FS or CLONE_FILES or CLONE_SIGHAND or $00010000 or $00040000;

implementation

uses
  BaseUnix, Syscall;

const
  FUTEX_WAIT_PRIVATE = 128;
  FUTEX_WAKE_PRIVATE = 129;
  kPage = 4096;

type
  { what a new thread is given. The one who started it holds it, and gives it back with CloseThread }
  PThread = ^TThreadStart;
  TThreadStart = record
    Proc: TThreadFunc;
    Data: Pointer;
    Stack: Pointer;
    StackSize: PtrUInt;
    { its threadvars }
    Vars: Pointer;
    Result_: DWord;
    { 1 when it has ended }
    HasEnded: LongInt;
  end;

  { A lock, in the place of the C library's. Free Pascal expects that one thread can take it several times. }
  PLock = ^TLock;
  TLock = record
    { 0 free, 1 taken, 2 taken and somebody may be waiting }
    State: LongInt;
    { how often its owner has taken it }
    Count: LongInt;
    { the address of its owner's Me }
    Owner: Pointer;
  end;

  { 1: it has happened. A wait takes that away again, unless IsManual }
  PEvent = ^TEvent;
  TEvent = record
    State: LongInt;
    IsManual: Boolean;
  end;

threadvar
  { each thread has another address for it, from its first moment on }
  Me: LongInt;
  { nil in the first thread }
  Current: PThread;

var
  VarsSize: PtrUInt;
  HasVars: Boolean;

procedure Sleep(var Value: LongInt; Expected: LongInt; Timeout: PTimeSpec);
begin
  do_syscall(syscall_nr_futex, TSysParam(@Value), FUTEX_WAIT_PRIVATE, TSysParam(Expected), TSysParam(Timeout));
end;

procedure Wake(var Value: LongInt; Count: LongInt);
begin
  do_syscall(syscall_nr_futex, TSysParam(@Value), FUTEX_WAKE_PRIVATE, TSysParam(Count));
end;

{ ---- threadvars ---- }

const
  { the copy begins with its own address, which x86_64 needs, as a program cannot simply read what gs is }
  kHead = 16;

{$ifdef CPUAARCH64}
procedure SetVars(Block: Pointer); assembler; nostackframe;
asm
  str x0, [x0]
  msr tpidr_el0, x0
end;

{ The compiler calls this for each use of a threadvar. The offset has 32 bits, and what is above them in the register
  can be anything. }
function Relocate(Offset: DWord): Pointer; assembler; nostackframe;
asm
  mrs x1, tpidr_el0
  add x0, x1, w0, uxtw
end;
{$else}
procedure SetVars(Block: Pointer);
const
  ARCH_SET_GS = $1001;
begin
  PPointer(Block)^ := Block;
  do_syscall(syscall_nr_arch_prctl, ARCH_SET_GS, TSysParam(Block));
end;

{ as above }
function Relocate(Offset: DWord): Pointer; assembler; nostackframe;
{$asmmode intel}
asm
  mov eax, edi
  add rax, qword ptr gs:[0]
end;
{$endif}

{ each threadvar of the program is reported here once, and gets its place }
procedure InitVar(var Offset: DWord; Size: DWord);
begin
  Offset := VarsSize;
  VarsSize := (VarsSize + Size + 15) and not PtrUInt(15);
end;

function NewVars: Pointer;
begin
  Result := fpMMap(nil, VarsSize, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANONYMOUS, -1, 0);
end;

{ for the first thread. New ones get theirs from the one that starts them }
procedure AllocateVars;
begin
  SetVars(NewVars);
end;

{ called before the first thread is started. What the first thread has in its threadvars by now is copied. }
procedure PrepareForThreads;
begin
  if HasVars then Exit;
  HasVars := True;
  InitThreadVars(@Relocate);
end;

{ ---- threads ---- }

{ the first thing that a new thread does. Nothing that has a threadvar in it may come before SetVars }
function Run(Start: Pointer): LongInt; {$ifdef CPUX86_64}cdecl;{$endif}
var
  T: PThread;
begin
  T := Start;
  SetVars(T^.Vars);
  Current := T;
  InitThread(T^.StackSize);
  T^.Result_ := DWord(T^.Proc(T^.Data));
  DoneThread;
  WriteBarrier;
  T^.HasEnded := 1;
  Wake(T^.HasEnded, High(LongInt));
  Result := 0;
end;

function StartThread(Security: Pointer; StackSize: PtrUInt; Proc: TThreadFunc; Data: Pointer; Flags: DWord;
  var ID: TThreadID): TThreadHandle;
var
  T: PThread;
  Child: LongInt;
begin
  Result := TThreadHandle(0);
  if not InitMultiThreading then ;
  if StackSize = 0 then StackSize := 1024 * 1024;
  StackSize := (StackSize + kPage - 1) and not PtrUInt(kPage - 1);
  New(T);
  FillChar(T^, SizeOf(T^), 0);
  T^.Proc := Proc;
  T^.Data := Data;
  T^.StackSize := StackSize;
  { the page below the stack cannot be used, so that a stack that grows too large ends the program and not another's
    memory }
  T^.Stack := fpMMap(nil, StackSize + kPage, PROT_READ or PROT_WRITE, MAP_PRIVATE or MAP_ANONYMOUS, -1, 0);
  T^.Vars := NewVars;
  if (T^.Stack = Pointer(-1)) or (T^.Vars = Pointer(-1)) then
  begin
    if T^.Stack <> Pointer(-1) then fpMUnmap(T^.Stack, StackSize + kPage);
    Dispose(T);
    Exit;
  end;
  fpMProtect(T^.Stack, kPage, PROT_NONE);
  Child := clone(TCloneFunc(@Run), PByte(T^.Stack) + StackSize + kPage, kFlagsOfThreads, T);
  if Child <= 0 then
  begin
    fpMUnmap(T^.Stack, StackSize + kPage);
    fpMUnmap(T^.Vars, VarsSize);
    Dispose(T);
    Exit;
  end;
  ID := TThreadID(Child);
  Result := TThreadHandle(T);
end;

function MyThreadID: TThreadID;
begin
  Result := TThreadID(do_syscall(syscall_nr_gettid));
end;

procedure YieldThread;
begin
  do_syscall(syscall_nr_sched_yield);
end;

{ Timeout: in milliseconds, 0 for ever }
function WaitForThread(Handle: TThreadHandle; Timeout: LongInt): DWord;
var
  T: PThread;
  Time: TTimeSpec;
begin
  T := PThread(Handle);
  Time.tv_sec := Timeout div 1000;
  Time.tv_nsec := Timeout mod 1000 * 1000000;
  while T^.HasEnded = 0 do
    if Timeout = 0 then Sleep(T^.HasEnded, 0, nil)
    else
    begin
      Sleep(T^.HasEnded, 0, @Time);
      if T^.HasEnded = 0 then Exit(DWord(-1));
    end;
  ReadBarrier;
  Result := T^.Result_;
end;

{ Its stack and its threadvars stay: it may still stand on them for its very last steps. They are a few pages. }
function CloseThread_(Handle: TThreadHandle): DWord;
begin
  WaitForThread(Handle, 0);
  Dispose(PThread(Handle));
  Result := 0;
end;

{ ---- locks ---- }

procedure InitLock(var Section);
begin
  FillChar(Section, SizeOf(TLock), 0);
end;

procedure DoneLock(var Section);
begin
end;

procedure EnterLock(var Section);
var
  L: PLock;
begin
  L := @Section;
  if L^.Owner = @Me then
  begin
    Inc(L^.Count);
    Exit;
  end;
  { Free: 1 is enough. Otherwise 2, so that whoever gives it back wakes somebody up. }
  if InterlockedCompareExchange(L^.State, 1, 0) <> 0 then
    while InterlockedExchange(L^.State, 2) <> 0 do
      Sleep(L^.State, 2, nil);
  L^.Owner := @Me;
  L^.Count := 1;
end;

function TryEnterLock(var Section): LongInt;
var
  L: PLock;
begin
  L := @Section;
  Result := 1;
  if L^.Owner = @Me then
    Inc(L^.Count)
  else if InterlockedCompareExchange(L^.State, 1, 0) = 0 then
  begin
    L^.Owner := @Me;
    L^.Count := 1;
  end
  else Result := 0;
end;

procedure LeaveLock(var Section);
var
  L: PLock;
begin
  L := @Section;
  Dec(L^.Count);
  if L^.Count > 0 then Exit;
  L^.Owner := nil;
  if InterlockedExchange(L^.State, 0) = 2 then Wake(L^.State, 1);
end;

{ ---- events ---- }

function NewEvent: PRTLEvent;
begin
  Result := AllocMem(SizeOf(TEvent));
end;

procedure FreeEvent(Event: PRTLEvent);
begin
  { one that was made before this unit was there }
  if Event <> nil then FreeMem(Event);
end;

procedure SetEvent(Event: PRTLEvent);
begin
  if InterlockedExchange(PEvent(Event)^.State, 1) = 0 then Wake(PEvent(Event)^.State, High(LongInt));
end;

procedure ResetEvent(Event: PRTLEvent);
begin
  InterlockedExchange(PEvent(Event)^.State, 0);
end;

function HasHappened(E: PEvent): Boolean;
begin
  if E^.IsManual then
  begin
    Result := E^.State <> 0;
    ReadBarrier;
  end
  else Result := InterlockedCompareExchange(E^.State, 0, 1) = 1;
end;

procedure WaitForEvent(Event: PRTLEvent);
begin
  while not HasHappened(PEvent(Event)) do Sleep(PEvent(Event)^.State, 0, nil);
end;

function WaitForEventTimeout(Event: PRTLEvent; Timeout: LongInt): Boolean;
var
  Time, Now_: TTimeSpec;
  Until_, Left: Int64;
begin
  clock_gettime(CLOCK_MONOTONIC, @Now_);
  Until_ := Int64(Now_.tv_sec) * 1000000000 + Now_.tv_nsec + Int64(Timeout) * 1000000;
  repeat
    if HasHappened(PEvent(Event)) then Exit(True);
    clock_gettime(CLOCK_MONOTONIC, @Now_);
    Left := Until_ - Int64(Now_.tv_sec) * 1000000000 - Now_.tv_nsec;
    if Left <= 0 then Exit(False);
    Time.tv_sec := Left div 1000000000;
    Time.tv_nsec := Left mod 1000000000;
    Sleep(PEvent(Event)^.State, 0, @Time);
  until False;
end;

{ ---- all of it for Free Pascal ---- }

var
  Manager: TThreadManager;

initialization
  { what is not set here stays as it was, and says that it is not supported }
  GetThreadManager(Manager);
  Manager.InitManager := nil;
  Manager.DoneManager := nil;
  Manager.BeginThread := StartThread;
  Manager.CloseThread := CloseThread_;
  Manager.WaitForThreadTerminate := WaitForThread;
  Manager.ThreadSwitch := YieldThread;
  Manager.GetCurrentThreadId := MyThreadID;
  Manager.InitCriticalSection := InitLock;
  Manager.DoneCriticalSection := DoneLock;
  Manager.EnterCriticalSection := EnterLock;
  Manager.TryEnterCriticalSection := TryEnterLock;
  Manager.LeaveCriticalSection := LeaveLock;
  VarsSize := kHead;
  Manager.InitThreadVar := InitVar;
  Manager.RelocateThreadVar := @Relocate;
  Manager.AllocateThreadVars := AllocateVars;
  Manager.ReleaseThreadVars := nil;
  Manager.RTLEventCreate := NewEvent;
  Manager.RTLEventDestroy := FreeEvent;
  Manager.RTLEventSetEvent := SetEvent;
  Manager.RTLEventResetEvent := ResetEvent;
  Manager.RTLEventWaitFor := WaitForEvent;
  Manager.RTLEventWaitForTimeout := WaitForEventTimeout;
  Manager.InitMultiThreading := PrepareForThreads;
  SetThreadManager(Manager);
end.
