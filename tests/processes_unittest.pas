{ processes_unittest - starts this program once more as a page process would be started, and has it try all that a page
  process must not be able to do. The answers come back over the channel.
  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit processes_unittest;

{$mode delphi}{$H+}

interface

{ True if this program was started as the other process of one of the tests. Then it has done all that it should, and
  has to end. To be called before anything else. }
function RunAsChild: Boolean;
procedure RegisterTests;

implementation

uses
  {$ifdef UNIX}BaseUnix,{$endif}
  SysUtils, base.threading.worker_pool, blaise.platform, blaise.processes, blaise.testing;

const
  kRole = '--process-of-a-test';
  kShared = 1 shl 20;
  { so long a test waits, in microseconds. An emulated processor is slow }
  kPatience = 60 * 1000 * 1000;

{ ---- the other process ---- }

procedure Say(Channel: TPlatformSocket; Text: RawByteString);
var
  Poll: array[0..0] of TPlatformPoll;
  Done: SizeInt;
begin
  Text := Text + #10;
  while Text <> '' do
    case PlatformSend(Channel, PAnsiChar(Text), Length(Text), Done) of
      pseOk: Delete(Text, 1, Done);
      pseWouldBlock:
        begin
          Poll[0].Socket := Channel;
          Poll[0].WantRead := False;
          Poll[0].WantWrite := True;
          PlatformPoll(Poll, -1);
        end;
    else
      Exit;
    end;
end;

var
  { what has come already behind the line that was read last, and from whom }
  Rest: RawByteString;
  RestOf: TPlatformSocket = NoSocket;

{ The next line. '' if the other side has gone. }
function Hear(Channel: TPlatformSocket; Micros: Int64): RawByteString;
var
  Poll: array[0..0] of TPlatformPoll;
  Buffer: array[0..16383] of AnsiChar;
  Part: RawByteString;
  Done, I: SizeInt;
  Until_: Int64;
begin
  if RestOf <> Channel then Rest := '';
  RestOf := Channel;
  Result := '';
  Until_ := PlatformMicros + Micros;
  repeat
    I := Pos(#10, Rest);
    if I > 0 then
    begin
      Result := Copy(Rest, 1, I - 1);
      Delete(Rest, 1, I);
      Exit;
    end;
    case PlatformReceive(Channel, @Buffer, SizeOf(Buffer), Done) of
      pseOk:
        begin
          if Done = 0 then Exit;
          SetString(Part, PAnsiChar(@Buffer), Done);
          Rest := Rest + Part;
        end;
      pseWouldBlock:
        begin
          Poll[0].Socket := Channel;
          Poll[0].WantRead := True;
          Poll[0].WantWrite := False;
          PlatformPoll(Poll, 100000);
        end;
    else
      Exit;
    end;
  until PlatformMicros > Until_;
  Result := 'nothing has come';
end;

var
  Squares: array[0..99] of LongInt;

procedure Square(Data: Pointer; Index: LongInt);
begin
  Squares[Index] := Index * Index;
end;

{ Tries one thing after the other, and says of each whether it went. Port: where the test waits for a connection.
  Readable: a file that this person may read. Place: where a new file could be. }
procedure TryAll(Channel: TPlatformSocket; Port: Word; const Readable, Place: RawByteString);
type
  TFunction = function: LongInt;
var
  Bytes: RawByteString;
  Socket: TPlatformSocket;
  Child: TPlatformChild;
  Error: TPlatformSocketError;
  Memory: Pointer;
  Chance: Int64;
  Answers: RawByteString;
  I, Sum: LongInt;

  procedure Note(const What: RawByteString; Went: Boolean);
  begin
    if Went then Answers := Answers + What + ' ';
  end;

begin
  { what a page needs, and has to work still }
  Answers := '';
  Note('random', PlatformRandom(@Chance, 8));
  Memory := PlatformMap(65536);
  if Memory <> nil then
  begin
    {$ifdef CPUX86_64}
    PLongWord(Memory)^ := $00002AB8;
    PWord(PByte(Memory) + 4)^ := $C300;
    {$else}
    { mov w0, #42 and ret }
    PLongWord(Memory)^ := $52800540;
    PLongWord(PByte(Memory) + 4)^ := $D65F03C0;
    {$endif}
    Note('code', PlatformProtect(Memory, 65536, paReadExecute) and (TFunction(Memory)() = 42));
  end;
  ForAll(Square, nil, 100);
  Sum := 0;
  for I := 0 to 99 do Inc(Sum, Squares[I]);
  Note('cores', Sum = 328350);
  Note('clock', PlatformMicros > 0);
  PlatformSleep(1000);
  Say(Channel, Trim(Answers));
  { and what it must not be able to do }
  Answers := '';
  Note('read', PlatformFile(Readable, 1 shl 26, Bytes));
  Note('list', PlatformFolder(PlatformProgramFolder) <> nil);
  Note('write', PlatformWriteFile(Place, 'x'));
  Note('folder', PlatformMakeFolder(Place + '.d'));
  Error := PlatformConnect(#127#0#0#1, Port, False, Socket);
  if Error = pseWouldBlock then
  begin
    PlatformSleep(200000);
    Error := PlatformConnected(Socket);
  end;
  Note('connect', Error = pseOk);
  Note('listen', PlatformListen(Port, Socket));
  Note('start', PlatformStartChild(kRole + '-idle', 65536, Child));
  {$ifdef UNIX}
  Note('signal', fpKill(fpGetPPid, 0) = 0);
  Note('look', fpAccess(Readable, R_OK) = 0);
  Note('limit', fpOpen(Readable, O_RDONLY) >= 0);
  {$endif}
  Say(Channel, Trim('nothing ' + Answers));
end;

function RunAsChild: Boolean;
var
  Channel: TPlatformSocket;
  Shared: PByte;
  Size: PtrUInt;
  Chance: Int64;
  Readable, Place, Order: RawByteString;
  Port: Word;
begin
  Result := Copy(ParamStr(1), 1, Length(kRole)) = kRole;
  if not Result then Exit;
  if not PlatformJoinParent(Channel, Shared, Size) then Halt(3);
  Say(Channel, 'joined ' + IntToStr(Size));
  repeat
    Order := Hear(Channel, kPatience);
    if Order = 'memory' then
    begin
      { turns round what the test has written, so that it sees that both mean the same place }
      PInt64(Shared)^ := not PInt64(Shared)^;
      Shared[kShared - 1] := 77;
      Say(Channel, 'done');
    end
    else if Order = 'echo' then
    begin
      Order := Hear(Channel, kPatience);
      Say(Channel, Order);
    end
    else if Order = 'number' then Halt(42)
    else if Order = 'hang' then
      { the test waits for the first one, so each has to be written at once }
      while True do InterlockedIncrement(PLongInt(@Shared[4])^)
    else if Order = 'cage' then
    begin
      Port := StrToInt(Hear(Channel, kPatience));
      Readable := Hear(Channel, kPatience);
      Place := Hear(Channel, kPatience);
      { what is opened once and stays so }
      PlatformRandom(@Chance, 8);
      Say(Channel, 'rights: ' + PlatformGiveUpRights);
      TryAll(Channel, Port, Readable, Place);
    end;
  until Order = '';
  Halt(0);
end;

{ ---- the tests ---- }

procedure Start(out Child: TPlatformChild);
var
  Answer: RawByteString;
begin
  EXPECT_TRUE(PlatformStartChild(kRole, kShared, Child), 'it cannot be started');
  Answer := Hear(Child.Channel, kPatience);
  if Answer = '' then
    if PlatformHasEnded(Child) then Answer := 'ended with ' + IntToHex(Child.ExitCode, 8)
    else Answer := 'silence';
  EXPECT_EQ('joined ' + IntToStr(kShared), string(Answer));
end;

procedure WaitForEnd(var Child: TPlatformChild);
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + kPatience;
  while not PlatformHasEnded(Child) and (PlatformMicros < Until_) do PlatformSleep(1000);
end;

procedure SharedMemory;
var
  Child: TPlatformChild;
begin
  Start(Child);
  EXPECT_EQ(0, PInt64(Child.Shared)^);
  PInt64(Child.Shared)^ := 12345;
  Say(Child.Channel, 'memory');
  EXPECT_EQ('done', string(Hear(Child.Channel, kPatience)));
  EXPECT_EQ(not Int64(12345), PInt64(Child.Shared)^);
  EXPECT_EQ(77, Child.Shared[kShared - 1]);
  PlatformEndChild(Child);
end;

{ more than any buffer on the way holds }
procedure LongMessages;
var
  Child: TPlatformChild;
  Text: RawByteString;
begin
  Start(Child);
  SetLength(Text, 300000);
  FillChar(Text[1], Length(Text), 'a');
  Text[150000] := 'b';
  Say(Child.Channel, 'echo');
  Say(Child.Channel, Text);
  EXPECT_TRUE(Hear(Child.Channel, kPatience) = Text);
  PlatformEndChild(Child);
end;

procedure Endings;
var
  Child: TPlatformChild;
begin
  { by itself, with a number }
  Start(Child);
  EXPECT_FALSE(PlatformHasEnded(Child));
  Say(Child.Channel, 'number');
  EXPECT_EQ('', string(Hear(Child.Channel, kPatience)));
  WaitForEnd(Child);
  EXPECT_TRUE(PlatformHasEnded(Child));
  EXPECT_EQ(42, Child.ExitCode);
  PlatformEndChild(Child);
  { because this side has gone }
  Start(Child);
  PlatformCloseSocket(Child.Channel);
  WaitForEnd(Child);
  EXPECT_TRUE(PlatformHasEnded(Child));
  EXPECT_EQ(0, Child.ExitCode);
  PlatformEndChild(Child);
  { by force, in the middle of something that never ends }
  Start(Child);
  Say(Child.Channel, 'hang');
  while PLongInt(@PByte(Child.Shared)[4])^ = 0 do PlatformSleep(1000);
  EXPECT_FALSE(PlatformHasEnded(Child));
  PlatformEndChild(Child);
  EXPECT_TRUE(PlatformHasEnded(Child));
  EXPECT_TRUE(Child.ExitCode < 0);
end;

{ Two at once: each gets only its own things, and one that ends does not take the other with it. }
procedure TwoOfThem;
var
  One, Two: TPlatformChild;
begin
  Start(One);
  Start(Two);
  Say(One.Channel, 'number');
  WaitForEnd(One);
  EXPECT_EQ(42, One.ExitCode);
  PlatformEndChild(One);
  Say(Two.Channel, 'memory');
  EXPECT_EQ('done', string(Hear(Two.Channel, kPatience)));
  PlatformEndChild(Two);
end;

{ The heart of it: a process that has given up its rights tries to get out. }
procedure Cage;
var
  Child: TPlatformChild;
  Listener: TPlatformSocket;
  Port: Word;
  Readable, Place, Answer, What: RawByteString;
  Known: TArray<RawByteString>;
begin
  Start(Child);
  Port := 0;
  EXPECT_TRUE(PlatformListen(Port, Listener));
  Readable := RawByteString(ParamStr(0));
  Place := Readable + '.must-not-be-there';
  Say(Child.Channel, 'cage');
  Say(Child.Channel, IntToStr(Port));
  Say(Child.Channel, Readable);
  Say(Child.Channel, Place);
  EXPECT_EQ('rights: ', string(Hear(Child.Channel, kPatience)));
  EXPECT_EQ('random code cores clock', string(Hear(Child.Channel, kPatience)));
  Answer := Hear(Child.Channel, kPatience);
  { What a system is known to have no means against is taken out. Nothing else may be possible }
  Known := [];
  {$ifdef GIOCONDA}
  Known := ['signal', 'look', 'folder'];
  {$endif}
  if Pos('Wine', PlatformMissingLimits) > 0 then Known := ['read', 'list', 'write', 'folder', 'connect', 'listen'];
  for What in Known do Answer := StringReplace(Answer, ' ' + What, '', []);
  EXPECT_EQ('nothing', string(Answer));
  if Length(Known) < 4 then EXPECT_FALSE(FileExists(Place)) else PlatformDeleteFile(Place);
  PlatformCloseSocket(Listener);
  PlatformEndChild(Child);
  if DirectoryExists(string(Place + '.d')) then RemoveDir(string(Place + '.d'));
end;

procedure RegisterTests;
begin
  TEST('ProcessTest', 'SharedMemory', SharedMemory);
  TEST('ProcessTest', 'LongMessages', LongMessages);
  TEST('ProcessTest', 'Endings', Endings);
  TEST('ProcessTest', 'TwoOfThem', TwoOfThem);
  TEST('ProcessTest', 'Cage', Cage);
end;

end.
