{ blaise.processes - starts page processes on Linux, and takes their rights away. There is one unit of this name for
  each system. After the ideas of Chromium 150's sandbox/linux/seccomp-bpf-helpers/baseline_policy.cc and
  sandbox/policy/linux/bpf_renderer_policy_linux.cc. Copyright 2012 The Chromium Authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see LICENSE.

  How the rights go: the kernel lets a program hand in a small list of rules, a program for a very simple machine named
  BPF, which it asks before every call that comes from there. The rules can never be taken back, and hold for all
  threads. Those here name the few calls that a page needs. All others fail, as if the person had no right to them.

  What is different here: Chromium ends a process that asks for something strange. Here it only gets the answer "not
  permitted". Chromium also puts its processes into namespaces, so that they do not even see that there are others.
  That needs a right that several systems keep for programs that they know, and the rules alone are enough to take away
  files, network and other processes. }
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
  BaseUnix, Unix, UnixType, Linux, Sockets, syscall, blaise.threads;

const
  AF_UNIX = 1;
  SOCK_STREAM = 1;
  FD_CLOEXEC = 1;
  F_DUPFD = 0;
  {$ifdef CPUX86_64}
  syscall_nr_seccomp = 317;
  syscall_nr_getrandom = 318;
  syscall_nr_memfd_create = 319;
  {$else}
  syscall_nr_seccomp = 277;
  syscall_nr_getrandom = 278;
  syscall_nr_memfd_create = 279;
  {$endif}

{ Calls to it do not wait, and programs that this one starts do not get it. }
procedure PrepareChannel(Channel: TPlatformSocket);
begin
  fpFcntl(Channel, F_SETFL, O_NONBLOCK);
  fpFcntl(Channel, F_SETFD, FD_CLOEXEC);
end;

{ A file that is only in memory and has no name. }
function SharedFile: cint;
const
  MFD_CLOEXEC = 1;
begin
  Result := do_syscall(syscall_nr_memfd_create, TSysParam(PAnsiChar('blaise')), MFD_CLOEXEC);
end;

function OwnPath: RawByteString;
begin
  Result := fpReadLink('/proc/self/exe');
  { Somebody has put a new version in place of the file. The kernel still has the old one, and this leads to it. }
  if Pos(' (deleted)', Result) > 0 then Result := '/proc/self/exe';
end;

{$I blaise.processes_posix.inc}

{ ---- the rules ---- }

const
  { the parts of an instruction: load a word, compare it and jump, or say the answer }
  BPF_LD_W_ABS = $20;
  BPF_JMP_JEQ_K = $15;
  BPF_JMP_JSET_K = $45;
  BPF_JMP_JGE_K = $35;
  BPF_RET_K = $06;
  SECCOMP_RET_ALLOW = $7FFF0000;
  SECCOMP_RET_ERRNO = $00050000;
  SECCOMP_RET_KILL_PROCESS = $80000000;
  { Where the parts of a call are: its number, the kind of processor that it is for, and the lower halves of its
    arguments. }
  kNumber = 0;
  kProcessor = 4;
  kArguments = 16;
  {$ifdef CPUX86_64}
  kThisProcessor = $C000003E;
  {$else}
  kThisProcessor = $C00000B7;
  {$endif}

type
  TInstruction = packed record
    Code: Word;
    { how many instructions to pass over if it is true, and if it is not }
    IfTrue, IfFalse: Byte;
    Value: LongWord;
  end;
  TInstructions = record
    Count: Word;
    Items: ^TInstruction;
  end;

var
  Rules: array[0..127] of TInstruction;
  CountOfRules: LongInt;

procedure Add(Code: Word; IfTrue, IfFalse: Byte; Value: LongWord);
begin
  Rules[CountOfRules].Code := Code;
  Rules[CountOfRules].IfTrue := IfTrue;
  Rules[CountOfRules].IfFalse := IfFalse;
  Rules[CountOfRules].Value := Value;
  Inc(CountOfRules);
end;

{ This call may be made with any arguments. The number of the call is in the accumulator here, and still is after it. }
procedure Allow(Number: LongInt);
begin
  Add(BPF_JMP_JEQ_K, 0, 1, Number);
  Add(BPF_RET_K, 0, 0, SECCOMP_RET_ALLOW);
end;

{ This one only if an argument is that number, or, with HasBits, if it has one of these bits. }
procedure AllowIf(Number, Argument: LongInt; Value: LongWord; HasBits: Boolean);
begin
  Add(BPF_JMP_JEQ_K, 0, 4, Number);
  Add(BPF_LD_W_ABS, 0, 0, kArguments + 8 * Argument);
  if HasBits then Add(BPF_JMP_JSET_K, 0, 1, Value) else Add(BPF_JMP_JEQ_K, 0, 1, Value);
  Add(BPF_RET_K, 0, 0, SECCOMP_RET_ALLOW);
  Add(BPF_RET_K, 0, 0, SECCOMP_RET_ERRNO or ESysEPERM);
end;

procedure MakeRules;
begin
  CountOfRules := 0;
  { The same numbers mean other calls on processors of another kind, and an Intel one can run programs for several. }
  Add(BPF_LD_W_ABS, 0, 0, kProcessor);
  Add(BPF_JMP_JEQ_K, 1, 0, kThisProcessor);
  Add(BPF_RET_K, 0, 0, SECCOMP_RET_KILL_PROCESS);
  Add(BPF_LD_W_ABS, 0, 0, kNumber);
  {$ifdef CPUX86_64}
  { a third way to call the same things, with this bit in the number }
  Add(BPF_JMP_JGE_K, 0, 1, $40000000);
  Add(BPF_RET_K, 0, 0, SECCOMP_RET_KILL_PROCESS);
  {$endif}
  { Those that come most often stand first. The channel is the only connection that there is, and none can be made. }
  Allow(syscall_nr_clock_gettime);
  Allow(syscall_nr_recvfrom);
  Allow(syscall_nr_sendto);
  {$ifdef CPUX86_64}
  Allow(syscall_nr_poll);
  {$endif}
  Allow(syscall_nr_ppoll);
  Allow(syscall_nr_futex);
  { Memory: any, but not that of a file. Code that is compiled while the page runs has to become executable, so this
    cannot be taken away. }
  AllowIf(syscall_nr_mmap, 3, MAP_ANONYMOUS, True);
  Allow(syscall_nr_munmap);
  Allow(syscall_nr_mprotect);
  Allow(syscall_nr_mremap);
  Allow(syscall_nr_madvise);
  Allow(syscall_nr_brk);
  { only what is open already can be read and written: the channel, and the place for errors }
  Allow(syscall_nr_read);
  Allow(syscall_nr_write);
  Allow(syscall_nr_close);
  { threads, but not other processes. The kernel does not let a thread be in another process without sharing its
    memory, so this one number says it all }
  AllowIf(syscall_nr_clone, 0, kFlagsOfThreads, False);
  Allow(syscall_nr_exit);
  Allow(syscall_nr_exit_group);
  Allow(syscall_nr_sched_yield);
  Allow(syscall_nr_gettid);
  Allow(syscall_nr_getpid);
  Allow(syscall_nr_set_tid_address);
  {$ifdef CPUX86_64}
  { where a new thread has its own variables }
  Allow(syscall_nr_arch_prctl);
  {$endif}
  { time }
  Allow(syscall_nr_nanosleep);
  Allow(syscall_nr_clock_nanosleep);
  Allow(syscall_nr_clock_getres);
  Allow(syscall_nr_gettimeofday);
  Allow(syscall_nr_restart_syscall);
  { what happens when something goes wrong within the program }
  Allow(syscall_nr_rt_sigreturn);
  Allow(syscall_nr_rt_sigaction);
  Allow(syscall_nr_rt_sigprocmask);
  Allow(syscall_nr_sigaltstack);
  Allow(syscall_nr_getrandom);
  Add(BPF_RET_K, 0, 0, SECCOMP_RET_ERRNO or ESysEPERM);
end;

function PlatformGiveUpRights: RawByteString;
const
  PR_SET_PDEATHSIG = 1;
  PR_SET_DUMPABLE = 4;
  PR_SET_NO_NEW_PRIVS = 38;
  SECCOMP_SET_MODE_FILTER = 1;
  { for all threads that there are already, too }
  SECCOMP_FILTER_FLAG_TSYNC = 1;
var
  List: TInstructions;
begin
  LowerLimits;
  { If the browser goes, however that happens, this goes as well. }
  do_syscall(syscall_nr_prctl, PR_SET_PDEATHSIG, SIGKILL, 0, 0, 0);
  { No other program of the same person may look into this one. }
  do_syscall(syscall_nr_prctl, PR_SET_DUMPABLE, 0, 0, 0, 0);
  { It could not get more rights by starting a program that has more. The kernel wants this before it takes rules. }
  if do_syscall(syscall_nr_prctl, PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) <> 0 then Exit('no_new_privs');
  MakeRules;
  List.Count := CountOfRules;
  List.Items := @Rules[0];
  if do_syscall(syscall_nr_seccomp, SECCOMP_SET_MODE_FILTER, SECCOMP_FILTER_FLAG_TSYNC, TSysParam(@List)) <> 0 then
    Exit('seccomp');
  Result := '';
end;

function PlatformMissingLimits: RawByteString;
begin
  Result := '';
end;

end.
