{ blaise.processes_posix - the part of blaise.processes that is the same on Linux and on macOS. The units of the two
  systems include it. Before it they say how to get memory that two programs can share (SharedFile), and where this
  program is (OwnPath).
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }

const
  { Under these numbers the started program finds the two things that it is given. 0 to 2 are the usual ones. }
  kChannelFile = 3;
  kSharedFile = 4;
  { one behind the last file that a page process may ever have open }
  kMostFiles = 8;

{ In the new process, between fork and exec. Nothing here may ask for memory: if this program has other threads, one of
  them may have been in the middle of that, and it does not exist here to finish. So everything is prepared before. }
procedure BecomeChild(Channel, Shared, Nothing: cint; Path: PAnsiChar; Arguments, Environment_: PPAnsiChar;
  MostFiles: cint);
var
  I: cint;
begin
  { First to numbers that are surely free, since one of the two may have the number that the other one is to get. }
  Channel := fpFcntl(Channel, F_DUPFD, 16);
  Shared := fpFcntl(Shared, F_DUPFD, 16);
  if (Channel < 0) or (Shared < 0) then fpExit(127);
  { A page process reads nothing from the terminal and writes nothing there but errors. }
  fpDup2(Nothing, 0);
  fpDup2(Nothing, 1);
  if (fpDup2(Channel, kChannelFile) < 0) or (fpDup2(Shared, kSharedFile) < 0) then fpExit(127);
  { Everything else that is open here stays here: connections, files, the window. }
  for I := kSharedFile + 1 to MostFiles - 1 do fpClose(I);
  fpExecve(Path, Arguments, Environment_);
  fpExit(127);
end;

function PlatformStartChild(const Role: RawByteString; SharedSize: PtrUInt; out Child: TPlatformChild): Boolean;
var
  Pair: array[0..1] of cint;
  Shared, Nothing: cint;
  Path, Argument: RawByteString;
  Arguments: array[0..2] of PAnsiChar;
  Most: TRLimit;
  Id: TPid;
begin
  Result := False;
  Child := Default(TPlatformChild);
  Child.Channel := NoSocket;
  Path := OwnPath;
  if Path = '' then Exit;
  Argument := Role;
  Arguments[0] := PAnsiChar(Path);
  Arguments[1] := PAnsiChar(Argument);
  Arguments[2] := nil;
  if (fpGetRLimit(RLIMIT_NOFILE, @Most) <> 0) or (Most.rlim_cur > 65536) then Most.rlim_cur := 65536;
  if fpSocketPair(AF_UNIX, SOCK_STREAM, 0, @Pair) <> 0 then Exit;
  Shared := SharedFile;
  if (Shared < 0) or (fpFTruncate(Shared, SharedSize) <> 0) then
  begin
    if Shared >= 0 then fpClose(Shared);
    fpClose(Pair[0]);
    fpClose(Pair[1]);
    Exit;
  end;
  Child.Shared := fpMmap(nil, SharedSize, PROT_READ or PROT_WRITE, MAP_SHARED, Shared, 0);
  Child.SharedSize := SharedSize;
  Nothing := fpOpen('/dev/null', O_RDWR);
  Id := -1;
  if Child.Shared <> Pointer(-1) then
  begin
    Id := fpFork;
    if Id = 0 then
      BecomeChild(Pair[1], Shared, Nothing, PAnsiChar(Path), @Arguments[0], envp, Most.rlim_cur);
  end;
  fpClose(Nothing);
  fpClose(Shared);
  fpClose(Pair[1]);
  if Id < 0 then
  begin
    if Child.Shared <> Pointer(-1) then fpMunmap(Child.Shared, SharedSize);
    Child.Shared := nil;
    fpClose(Pair[0]);
    Exit;
  end;
  Child.Id := Id;
  Child.Channel := Pair[0];
  PrepareChannel(Child.Channel);
  Result := True;
end;

function PlatformHasEnded(var Child: TPlatformChild): Boolean;
var
  Status: cint;
begin
  if Child.Id = 0 then Exit(True);
  Result := fpWaitPid(TPid(Child.Id), Status, WNOHANG) <> 0;
  if not Result then Exit;
  Child.Id := 0;
  { how it ended: the number that it gave itself, or below 0 that of the signal that ended it }
  if wifexited(Status) then Child.ExitCode := wexitstatus(Status) else Child.ExitCode := -wtermsig(Status);
end;

procedure PlatformEndChild(var Child: TPlatformChild);
var
  Status: cint;
begin
  if (Child.Id <> 0) and not PlatformHasEnded(Child) then
  begin
    fpKill(TPid(Child.Id), SIGKILL);
    { This signal cannot be ignored, so the wait is short. Without it the system would keep a note of the dead process
      until this program ends. }
    while (fpWaitPid(TPid(Child.Id), Status, 0) < 0) and (fpGetErrno = ESysEINTR) do;
    Child.Id := 0;
    Child.ExitCode := -SIGKILL;
  end;
  PlatformCloseSocket(Child.Channel);
  if Child.Shared <> nil then fpMunmap(Child.Shared, Child.SharedSize);
  Child.Shared := nil;
end;

function PlatformJoinParent(out Channel: TPlatformSocket; out Shared: PByte; out SharedSize: PtrUInt): Boolean;
var
  Info: TStat;
begin
  Channel := NoSocket;
  Shared := nil;
  SharedSize := 0;
  if (fpFStat(kSharedFile, Info) <> 0) or (Info.st_size <= 0) then Exit(False);
  SharedSize := Info.st_size;
  Shared := fpMmap(nil, SharedSize, PROT_READ or PROT_WRITE, MAP_SHARED, kSharedFile, 0);
  { the memory stays, and the file is not needed any more }
  fpClose(kSharedFile);
  if Shared = Pointer(-1) then
  begin
    Shared := nil;
    Exit(False);
  end;
  Channel := kChannelFile;
  PrepareChannel(Channel);
  Result := True;
end;

{ Limits that hold whatever else the system knows about rights. A limit that was lowered cannot be raised again. }
procedure LowerLimits;

  procedure Limit(What: cint; Most: PtrUInt);
  var
    L: TRLimit;
  begin
    L.rlim_cur := Most;
    L.rlim_max := Most;
    fpSetRLimit(What, @L);
  end;

var
  I: cint;
begin
  { All places up to the limit below are taken, so that not even one more file can be opened. Those that were free get a
    second name for the place for errors. }
  repeat I := fpDup(2) until (I < 0) or (I >= kMostFiles);
  if I >= 0 then fpClose(I);
  { No picture of the memory is written to the disk when it crashes: there may be secrets of the page in it. }
  Limit(RLIMIT_CORE, 0);
  { not a byte into any file }
  Limit(RLIMIT_FSIZE, 0);
  { No more files than there are. It is not 0, as this is also the most that poll can wait for. }
  Limit(RLIMIT_NOFILE, kMostFiles);
end;
