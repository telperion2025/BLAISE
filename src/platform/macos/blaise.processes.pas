{ blaise.processes - starts page processes on macOS, and takes their rights away. There is one unit of this name for
  each system. After the ideas of Chromium 150's sandbox/mac/seatbelt.cc and sandbox/policy/mac/renderer.sb. Copyright
  2012 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  How the rights go: macOS has a sandbox, which its own programs and those from its shop are in. A program hands in a
  profile, a text that says what is allowed, and is held to it from then on, with all its threads and whatever it might
  start. Apple calls the function for this deprecated since 2012, but Chromium and Firefox use it to this day, on all
  versions of the system.

  What is different here: Chromium's processes read parts of the system after they are in the sandbox, so its profile
  has hundreds of exceptions. Here all is read before, and nearly nothing is left to allow. }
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
  BaseUnix, Unix, UnixType, Sockets, SysUtils;

const
  AF_UNIX = 1;
  SOCK_STREAM = 1;
  SOL_SOCKET = $FFFF;
  SO_NOSIGPIPE = $1022;
  FD_CLOEXEC = 1;
  F_DUPFD = 0;

{ The last argument is one of those whose number is open, which are passed in another way on ARM. }
function shm_open(Name: PAnsiChar; Flags: cint): cint; cdecl; varargs; external 'c' name 'shm_open';
function shm_unlink(Name: PAnsiChar): cint; cdecl; external 'c' name 'shm_unlink';
function sandbox_init(Profile: PAnsiChar; Flags: QWord; out Error: PAnsiChar): cint; cdecl;
  external 'c' name 'sandbox_init';
function _NSGetExecutablePath(Path: PAnsiChar; var Size: LongWord): cint; cdecl;
  external 'c' name '_NSGetExecutablePath';

{ Calls to it do not wait, programs that this one starts do not get it, and nobody is ended if the other side has gone.
  }
procedure PrepareChannel(Channel: TPlatformSocket);
var
  One: cint;
begin
  fpFcntl(Channel, F_SETFL, O_NONBLOCK);
  fpFcntl(Channel, F_SETFD, FD_CLOEXEC);
  One := 1;
  fpSetSockOpt(Channel, SOL_SOCKET, SO_NOSIGPIPE, @One, SizeOf(One));
end;

{ A file that is only in memory. It needs a name for a moment, which is gone before anybody else could use it. }
function SharedFile: cint;
var
  Name: RawByteString;
  Chance: QWord;
begin
  { no name may be longer than 31 letters }
  if not PlatformRandom(@Chance, SizeOf(Chance)) then Exit(-1);
  Name := '/blaise.' + LowerCase(IntToHex(Chance, 16));
  Result := shm_open(PAnsiChar(Name), O_RDWR or O_CREAT or O_EXCL, cint(&600));
  if Result >= 0 then shm_unlink(PAnsiChar(Name));
end;

function OwnPath: RawByteString;
var
  Size: LongWord;
begin
  Size := 4096;
  SetLength(Result, Size);
  if _NSGetExecutablePath(PAnsiChar(Result), Size) <> 0 then Exit('');
  Result := RawByteString(PAnsiChar(Result));
end;

{$I blaise.processes_posix.inc}

function PlatformGiveUpRights: RawByteString;
const
  { What is not named here is forbidden: files, connections, other programs, the window, the clipboard, all services of
    the system. Threads, memory and what is open already need no permission. }
  kProfile = '(version 1)' + #10 +
    '(deny default)' + #10 +
    '(allow signal (target self))' + #10;
var
  Error: PAnsiChar;
begin
  LowerLimits;
  Error := nil;
  if sandbox_init(kProfile, 0, Error) = 0 then Exit('');
  Result := 'sandbox_init';
  if Error <> nil then Result := Result + ': ' + RawByteString(Error);
end;

function PlatformMissingLimits: RawByteString;
begin
  Result := '';
end;

end.
