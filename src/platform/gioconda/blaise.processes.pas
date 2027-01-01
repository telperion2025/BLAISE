{ blaise.processes - starts page processes on GIOCONDA, and takes away what rights it can. There is one unit of this
  name for each system.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  GIOCONDA has users, folders that a process can be locked into, and limits. A program that an ordinary person has
  started can become no other user and lock itself in nowhere, as only the superuser may do that. The limits are for
  all, though: a process that may have no more files open can open none, make no connection and start nothing. What is
  left are the calls that name a file or a process and open nothing, such as those that delete a file or send a signal.
  PlatformMissingLimits says so. GIOCONDA would need a call with which a program gives these up for good. }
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
  SysUtils, cunix, localsock;

const
  { Under this number the started program finds the channel. 0 to 2 are the usual ones. }
  kChannelFile = 3;
  { one behind the last file that a page process may ever have open }
  kMostFiles = 8;
  { the user and the group that own nothing }
  kNobody = 32767;

{ Calls to it do not wait, and programs that this one starts do not get it. }
procedure PrepareChannel(Channel: TPlatformSocket);
begin
  fcntl(Channel, F_SETFL, O_NONBLOCK);
  fcntl(Channel, F_SETFD, FD_CLOEXEC);
end;

{ Where this program is. The shell only gives its name if it has found it along the path, so it is looked for there. }
function OwnPath: RawByteString;
var
  Folders: RawByteString;
  I: SizeInt;
begin
  Result := ParamStr(0);
  if Pos('/', Result) > 0 then Exit;
  Folders := RawByteString(getenv('PATH')) + ':';
  while Folders <> '' do
  begin
    I := Pos(':', Folders);
    Result := Copy(Folders, 1, I - 1) + '/' + ParamStr(0);
    if access(Result, X_OK) = 0 then Exit;
    Delete(Folders, 1, I);
  end;
  Result := '';
end;

{ Memory that both see. nil if there is none. }
function Attach(Id: LongInt): PByte;
var
  At_: PtrInt;
begin
  At_ := syscall(SYS_shmat, Id, 0, 0);
  if At_ = -1 then Result := nil else Result := PByte(At_);
end;

function PlatformStartChild(const Role: RawByteString; SharedSize: PtrUInt; out Child: TPlatformChild): Boolean;
var
  Ours, Theirs, Nothing, Segment, I, Most: LongInt;
  Path, First, Second: RawByteString;
  Arguments: array[0..3] of PAnsiChar;
  Limit: TRlimit;
begin
  Result := False;
  Child := Default(TPlatformChild);
  Child.Channel := NoSocket;
  Path := OwnPath;
  if Path = '' then Exit;
  if not socketpair(SOCK_STREAM, Ours, Theirs) then Exit;
  Segment := syscall(SYS_shmget, IPC_PRIVATE, SharedSize, IPC_CREAT or &600);
  if Segment >= 0 then Child.Shared := Attach(Segment);
  Child.SharedSize := SharedSize;
  First := Role;
  { the number by which the other one finds the memory }
  Second := IntToStr(Segment);
  Arguments[0] := PAnsiChar(Path);
  Arguments[1] := PAnsiChar(First);
  Arguments[2] := PAnsiChar(Second);
  Arguments[3] := nil;
  Most := 64;
  if getrlimit(RLIMIT_NOFILE, Limit) = 0 then Most := Limit.rlim_cur;
  Nothing := fdopen('/dev/null', O_RDWR);
  Child.Id := -1;
  if Child.Shared <> nil then Child.Id := fork;
  if Child.Id = 0 then
  begin
    { This is the new process already. A page process reads nothing from the terminal and writes nothing there but
      errors, and everything else that is open here stays here. }
    fddup2(Nothing, 0);
    fddup2(Nothing, 1);
    if Theirs <> kChannelFile then fddup2(Theirs, kChannelFile);
    for I := kChannelFile + 1 to Most - 1 do fdclose(I);
    execve(Path, @Arguments[0], environ);
    _exit(127);
  end;
  fdclose(Nothing);
  fdclose(Theirs);
  if Child.Id < 0 then
  begin
    Child.Id := 0;
    if Child.Shared <> nil then syscall(SYS_shmdt, PtrInt(Child.Shared));
    if Segment >= 0 then syscall(SYS_shmctl, Segment, IPC_RMID, 0);
    Child.Shared := nil;
    fdclose(Ours);
    Exit;
  end;
  Child.Channel := Ours;
  PrepareChannel(Child.Channel);
  Result := True;
end;

function PlatformHasEnded(var Child: TPlatformChild): Boolean;
var
  Status: LongInt;
begin
  if Child.Id = 0 then Exit(True);
  Result := waitpid(Child.Id, Status, WNOHANG) <> 0;
  if not Result then Exit;
  Child.Id := 0;
  if WIFEXITED(Status) then Child.ExitCode := WEXITSTATUS(Status) else Child.ExitCode := -WTERMSIG(Status);
end;

procedure PlatformEndChild(var Child: TPlatformChild);
var
  Status: LongInt;
begin
  if (Child.Id <> 0) and not PlatformHasEnded(Child) then
  begin
    kill(Child.Id, SIGKILL);
    while (waitpid(Child.Id, Status, 0) < 0) and (errno = EINTR) do;
    Child.Id := 0;
    Child.ExitCode := -SIGKILL;
  end;
  PlatformCloseSocket(Child.Channel);
  if Child.Shared <> nil then syscall(SYS_shmdt, PtrInt(Child.Shared));
  Child.Shared := nil;
end;

function PlatformJoinParent(out Channel: TPlatformSocket; out Shared: PByte; out SharedSize: PtrUInt): Boolean;
var
  Segment: LongInt;
  Info: TShmidDs;
begin
  Channel := NoSocket;
  Shared := nil;
  SharedSize := 0;
  Segment := StrToIntDef(ParamStr(2), -1);
  if (Segment < 0) or (syscall(SYS_shmctl, Segment, IPC_STAT, PtrInt(@Info)) < 0) then Exit(False);
  Shared := Attach(Segment);
  if Shared = nil then Exit(False);
  SharedSize := Info.shm_segsz;
  { Now that both have it, its number can go. Then nobody else can find it, and it ends with the two. }
  syscall(SYS_shmctl, Segment, IPC_RMID, 0);
  Channel := kChannelFile;
  PrepareChannel(Channel);
  Result := True;
end;

function PlatformGiveUpRights: RawByteString;

  { A limit that was lowered cannot be raised again, except by the superuser. }
  function Lower(What: LongInt; Most: Int64): Boolean;
  var
    L: TRlimit;
  begin
    L.rlim_cur := Most;
    L.rlim_max := Most;
    Result := setrlimit(What, L) = 0;
  end;

var
  I: LongInt;
begin
  Result := '';
  { Up to this number all places for files are taken, so that no other can be opened. Those that were free get a second
    name for the place for errors. }
  I := fddup(2);
  while (I >= 0) and (I < kMostFiles) do I := fddup(2);
  if I >= 0 then fdclose(I);
  if not Lower(RLIMIT_NOFILE, kMostFiles) then Result := 'limit of files';
  if not Lower(RLIMIT_NPROC, 0) then Result := 'limit of processes';
  if not Lower(RLIMIT_FSIZE, 0) then Result := 'limit of file sizes';
  if not Lower(RLIMIT_CORE, 0) then Result := 'limit of core files';
  if geteuid <> 0 then Exit;
  { The superuser has started the browser. Hardly any limit counts for that one, but it can do what the others cannot:
    it locks itself into a folder with nothing in it, and becomes nobody. Then this cage has no holes at all. The
    secure shell of GIOCONDA does the same. }
  if (chroot('/var/empty') <> 0) or (chdir('/') <> 0) then Exit('chroot');
  if (setgroups(0, [0]) <> 0) or (setgid(kNobody) <> 0) or (setuid(kNobody) <> 0) then Result := 'setuid';
end;

function PlatformMissingLimits: RawByteString;
begin
  Result := 'files can still be deleted and renamed, and signals sent to other programs of the same person';
end;

end.
