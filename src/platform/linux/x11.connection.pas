{ x11.connection - speaks with the X Window System in its own language, without its library Xlib. What the bytes mean is
  written down in "X Window System Protocol, X Version 11, Release 6.8" and in the documents of its extensions.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A program sends requests, which are numbered without ever saying so, from 1 on. The server sends back answers to some
  of them, errors, and events: what somebody has done, and what has happened to windows. All of these are 32 bytes long;
  only answers can have more behind them.

  Nothing here waits, except where an answer is needed at once. Requests collect in a buffer until Flush,
    as sending each
  by itself would take much longer. }
unit x11.connection;

{$mode delphi}{$H+}

interface

uses
  SysUtils, BaseUnix;

type
  { an answer, an error or an event: its first byte says which }
  TX11Message = record
    { 0 an error, 1 an answer, else the number of an event }
    Kind: Byte;
    { some other program has made this event }
    IsSent: Boolean;
    Bytes: TBytes;
    function GetByte(At: LongInt): Byte;
    function Get16(At: LongInt): Word;
    function GetInt16(At: LongInt): SmallInt;
    function Get32(At: LongInt): LongWord;
  end;

  { of the screen, which the server tells at the start }
  TX11Screen = record
    Root, Colormap, Visual: LongWord;
    WhitePixel: LongWord;
    Width, Height: LongInt;
    Depth: Byte;
    { four bytes for each pixel: blue, green, red and one without use }
    IsOrdinary: Boolean;
  end;

  TX11Connection = class
  private
    FHandle: cint;
    FOut: TBytes;
    FOutCount: LongInt;
    { where the request begins that is being put together }
    FStart: LongInt;
    FIn: TBytes;
    FInCount: LongInt;
    { requests sent so far }
    FSequence: LongWord;
    { events that came while an answer was waited for }
    FQueue: array of TX11Message;
    FNextId, FIdStep: LongWord;
    FLongest: LongWord;
    FIsLost: Boolean;
    FTypeOfProperty: LongWord;
    FScreen: TX11Screen;
    function Open_(const Display: RawByteString): Boolean;
    function Greet(const AuthName, AuthData: RawByteString): Boolean;
    procedure ReadScreen(const Setup: TBytes; ScreenNumber: LongInt);
    procedure NeedRoom(Count: LongInt);
    { takes in all that has come. MayWait: at least something }
    procedure ReadIn(MayWait: Boolean);
    { the first one that is there in full }
    function TakeMessage(out M: TX11Message): Boolean;
  public
    { Display is as in the environment, such as :0. IsLost is True if there is no such server, or if it refuses }
    constructor Create(const Display: RawByteString);
    destructor Destroy; override;
    { a number for something new: a window, a font, a picture }
    function NewId: LongWord;

    { A request: Start with its number and the byte that goes with it, then what it has, then Finish. }
    procedure Start(Opcode, Detail: Byte);
    procedure Put8(Value: Byte);
    procedure Put16(Value: Word);
    procedure Put32(Value: LongWord);
    procedure PutBytes(P: Pointer; Count: LongInt);
    procedure PutText(const Text: RawByteString);
    { tells how long it is }
    procedure Finish;
    procedure Flush;

    { sends what there is, and waits for the answer to the last request. False if it was refused }
    function Answer(out M: TX11Message): Boolean;
    { the next event. False if none has come }
    function NextEvent(out M: TX11Message): Boolean;
    { waits for an event of this kind, for a second at most. All others stay for NextEvent }
    function WaitForEvent(Kind: Byte; out M: TX11Message): Boolean;

    { the number that the server has for a name }
    function Atom(const Name: RawByteString): LongWord;
    { of an extension; 0 if the server does not have it }
    function Extension(const Name: RawByteString): Byte;
    { what a window says of itself under that name; '' if nothing. IsTaken: it is deleted there }
    function PropertyOf(Window, Name: LongWord; IsTaken: Boolean = False): RawByteString;
    procedure SetProperty(Window, Name, Type_: LongWord; Format: Byte; const Value: RawByteString);

    { of what type the last one was that PropertyOf has given }
    property TypeOfProperty: LongWord read FTypeOfProperty;
    property Handle: cint read FHandle;
    property Screen: TX11Screen read FScreen;
    { how many bytes a request can have }
    property Longest: LongWord read FLongest;
    { the server is gone }
    property IsLost: Boolean read FIsLost;
  end;

implementation

uses
  Unix, Sockets, blaise.platform;

const
  { numbers of requests }
  kInternAtom = 16;
  kChangeProperty = 18;
  kGetProperty = 20;
  kQueryExtension = 98;
  { a second, in microseconds }
  kPatience = 1000000;

{ --- TX11Message --- }

function TX11Message.GetByte(At: LongInt): Byte;
begin
  Result := Bytes[At];
end;

function TX11Message.Get16(At: LongInt): Word;
begin
  Result := Bytes[At] or Bytes[At + 1] shl 8;
end;

function TX11Message.GetInt16(At: LongInt): SmallInt;
begin
  Result := SmallInt(Get16(At));
end;

function TX11Message.Get32(At: LongInt): LongWord;
begin
  Result := Get16(At) or LongWord(Get16(At + 2)) shl 16;
end;

{ --- the way in --- }

{ The part of the display's name behind the colon: 0 of ":0.1". }
function NumberOf(const Display: RawByteString; out Screen: LongInt): RawByteString;
var
  Dot: LongInt;
begin
  Result := Copy(Display, Pos(':', Display) + 1, Length(Display));
  Screen := 0;
  Dot := Pos('.', Result);
  if Dot > 0 then
  begin
    Val(Copy(Result, Dot + 1, 9), Screen);
    SetLength(Result, Dot - 1);
  end;
end;

{ The file .Xauthority has the secrets that servers let somebody in with. Each entry has a kind of address, an address,
  the number of a display, the name of a way to identify oneself and the secret; the lengths are written with the higher
  byte first. }
procedure FindSecret(const Number: RawByteString; out Name, Data: RawByteString);
const
  kWay = 'MIT-MAGIC-COOKIE-1';
var
  Path: PAnsiChar;
  FileName, Bytes: RawByteString;
  At: LongInt;
  Parts: array[1..4] of RawByteString;
  I, Count: LongInt;
begin
  Name := '';
  Data := '';
  Path := PlatformEnv('XAUTHORITY');
  if Path <> nil then
    FileName := Path
  else
    FileName := RawByteString(PlatformEnv('HOME')) + '/.Xauthority';
  if not PlatformFile(FileName, 1024 * 1024, Bytes) then
    Exit;
  At := 1;
  while At + 1 <= Length(Bytes) do
  begin
    { the kind of address: on one computer there is no need to look at it }
    Inc(At, 2);
    for I := 1 to 4 do
    begin
      if At + 1 > Length(Bytes) then
        Exit;
      Count := Ord(Bytes[At]) shl 8 or Ord(Bytes[At + 1]);
      Parts[I] := Copy(Bytes, At + 2, Count);
      Inc(At, 2 + Count);
    end;
    if ((Parts[2] = Number) or (Parts[2] = '')) and (Parts[3] = kWay) then
    begin
      Name := Parts[3];
      Data := Parts[4];
      Exit;
    end;
  end;
end;

{ A server on the same computer listens at a file; one on another computer at a port. }
function TX11Connection.Open_(const Display: RawByteString): Boolean;
var
  Local: sockaddr_un;
  Name, Host: RawByteString;
  Screen: LongInt;
begin
  Host := Copy(Display, 1, Pos(':', Display) - 1);
  { Servers elsewhere are reached through SSH these days, which then stands at a port of this computer. }
  if (Host <> '') and (Host <> 'unix') then
    Exit(False);
  Name := '/tmp/.X11-unix/X' + NumberOf(Display, Screen);
  if Length(Name) >= SizeOf(Local.sun_path) then
    Exit(False);
  FHandle := fpSocket(AF_UNIX, SOCK_STREAM or SOCK_CLOEXEC, 0);
  if FHandle < 0 then
    Exit(False);
  FillChar(Local, SizeOf(Local), 0);
  Local.sun_family := AF_UNIX;
  Move(Name[1], Local.sun_path, Length(Name));
  Result := fpConnect(FHandle, @Local, SizeOf(Local)) = 0;
end;

{ Says who we are and in which order our bytes come. The answer tells of the screens. }
function TX11Connection.Greet(const AuthName, AuthData: RawByteString): Boolean;
var
  Head: array[0..7] of Byte;
  Setup: TBytes;
  Got, Count: LongInt;
begin
  NeedRoom(64);
  { l: the lower byte comes first }
  Put8(Ord('l'));
  Put8(0);
  { version 11.0 }
  Put16(11);
  Put16(0);
  Put16(Length(AuthName));
  Put16(Length(AuthData));
  Put16(0);
  PutText(AuthName);
  PutText(AuthData);
  Flush;
  Got := 0;
  while Got < 8 do
  begin
    Count := fpRead(FHandle, @Head[Got], 8 - Got);
    if Count <= 0 then
      Exit(False);
    Inc(Got, Count);
  end;
  { 1 for yes }
  if Head[0] <> 1 then
    Exit(False);
  SetLength(Setup, (Head[6] or Head[7] shl 8) * 4);
  Got := 0;
  while Got < Length(Setup) do
  begin
    Count := fpRead(FHandle, @Setup[Got], Length(Setup) - Got);
    if Count <= 0 then
      Exit(False);
    Inc(Got, Count);
  end;
  ReadScreen(Setup, 0);
  Result := True;
end;

procedure TX11Connection.ReadScreen(const Setup: TBytes; ScreenNumber: LongInt);
var
  M: TX11Message;
  At, I, J, VendorLength, FormatCount, DepthCount, VisualCount: LongInt;
  BitsPerPixel: Byte;
begin
  M.Bytes := Setup;
  FNextId := M.Get32(4);
  { which bits of a number are ours to choose; the lowest of them is the step }
  FIdStep := M.Get32(8) and -M.Get32(8);
  VendorLength := M.Get16(16);
  FLongest := LongWord(M.Get16(18)) * 4;
  FormatCount := Setup[21];
  At := 32 + (VendorLength + 3) and not 3;
  BitsPerPixel := 0;
  FScreen := Default(TX11Screen);
  { the formats of pictures come first, then the first screen }
  FScreen.Depth := Setup[At + FormatCount * 8 + 38];
  for I := 0 to FormatCount - 1 do
    if Setup[At + I * 8] = FScreen.Depth then
      BitsPerPixel := Setup[At + I * 8 + 1];
  Inc(At, FormatCount * 8);
  FScreen.Root := M.Get32(At);
  FScreen.Colormap := M.Get32(At + 4);
  FScreen.WhitePixel := M.Get32(At + 8);
  FScreen.Width := M.Get16(At + 20);
  FScreen.Height := M.Get16(At + 22);
  FScreen.Visual := M.Get32(At + 32);
  DepthCount := Setup[At + 39];
  Inc(At, 40);
  { which bits are red, green and blue }
  for I := 1 to DepthCount do
  begin
    VisualCount := M.Get16(At + 2);
    Inc(At, 8);
    for J := 1 to VisualCount do
    begin
      if M.Get32(At) = FScreen.Visual then
        FScreen.IsOrdinary := (BitsPerPixel = 32) and (Setup[22] = 0) and (M.Get32(At + 8) = $FF0000) and
          (M.Get32(At + 12) = $FF00) and (M.Get32(At + 16) = $FF);
      Inc(At, 24);
    end;
  end;
end;

constructor TX11Connection.Create(const Display: RawByteString);
var
  Name, Data: RawByteString;
  Screen: LongInt;
  M: TX11Message;
  Flags: cint;
  Big: Byte;
begin
  inherited Create;
  FHandle := -1;
  FIsLost := True;
  if not Open_(Display) then
    Exit;
  FindSecret(NumberOf(Display, Screen), Name, Data);
  FIsLost := False;
  if not Greet(Name, Data) then
  begin
    FIsLost := True;
    Exit;
  end;
  { from now on reading does not wait }
  Flags := fpFcntl(FHandle, F_GETFL, 0);
  fpFcntl(FHandle, F_SETFL, Flags or O_NONBLOCK);
  { Requests of more than 256 KB, for pictures, have to be asked for. }
  Big := Extension('BIG-REQUESTS');
  if Big <> 0 then
  begin
    Start(Big, 0);
    Finish;
    if Answer(M) then
      FLongest := M.Get32(8) * 4;
  end;
end;

destructor TX11Connection.Destroy;
begin
  { the server removes all that was ours }
  if FHandle >= 0 then
    fpClose(FHandle);
  inherited Destroy;
end;

function TX11Connection.NewId: LongWord;
begin
  Inc(FNextId, FIdStep);
  Result := FNextId;
end;

{ --- requests --- }

procedure TX11Connection.NeedRoom(Count: LongInt);
begin
  if FOutCount + Count > Length(FOut) then
    SetLength(FOut, (FOutCount + Count) * 2 + 1024);
end;

procedure TX11Connection.Start(Opcode, Detail: Byte);
begin
  { never more than this at a time, but for a single request that is larger }
  if FOutCount > 256 * 1024 then
    Flush;
  FStart := FOutCount;
  Put8(Opcode);
  Put8(Detail);
  { the length, which Finish puts here }
  Put16(0);
end;

procedure TX11Connection.Put8(Value: Byte);
begin
  NeedRoom(1);
  FOut[FOutCount] := Value;
  Inc(FOutCount);
end;

procedure TX11Connection.Put16(Value: Word);
begin
  Put8(Value and $FF);
  Put8(Value shr 8);
end;

procedure TX11Connection.Put32(Value: LongWord);
begin
  Put16(Value and $FFFF);
  Put16(Value shr 16);
end;

procedure TX11Connection.PutBytes(P: Pointer; Count: LongInt);
begin
  NeedRoom(Count);
  if Count > 0 then
    Move(P^, FOut[FOutCount], Count);
  Inc(FOutCount, Count);
end;

{ with zeros behind it until its length can be divided by 4 }
procedure TX11Connection.PutText(const Text: RawByteString);
var
  I: LongInt;
begin
  PutBytes(PAnsiChar(Text), Length(Text));
  for I := 1 to -Length(Text) and 3 do
    Put8(0);
end;

procedure TX11Connection.Finish;
var
  Words: LongInt;
begin
  while (FOutCount - FStart) and 3 <> 0 do
    Put8(0);
  Words := (FOutCount - FStart) div 4;
  if Words > $FFFF then
  begin
    { of a large one: 0, and then the length in 32 bits, which counts for itself }
    NeedRoom(4);
    Move(FOut[FStart + 4], FOut[FStart + 8], FOutCount - FStart - 4);
    Inc(FOutCount, 4);
    Inc(Words);
    PLongWord(@FOut[FStart + 4])^ := NtoLE(LongWord(Words));
    Words := 0;
  end;
  FOut[FStart + 2] := Words and $FF;
  FOut[FStart + 3] := Words shr 8;
  Inc(FSequence);
end;

{ Sends all. If the server cannot take more, it may be waiting for us to read what it has sent. }
procedure TX11Connection.Flush;
var
  Done: LongInt;
  Sent: TSSize;
  Poll_: TPollFd;
begin
  Done := 0;
  while (Done < FOutCount) and not FIsLost do
  begin
    Sent := fpSend(FHandle, @FOut[Done], FOutCount - Done, MSG_NOSIGNAL);
    if Sent > 0 then
      Inc(Done, Sent)
    else if (Sent < 0) and (fpGetErrno = ESysEAGAIN) then
    begin
      Poll_.fd := FHandle;
      Poll_.events := POLLIN or POLLOUT;
      Poll_.revents := 0;
      fpPoll(@Poll_, 1, -1);
      if Poll_.revents and POLLIN <> 0 then
        ReadIn(False);
    end
    else if (Sent = 0) or (fpGetErrno <> ESysEINTR) then
      FIsLost := True;
  end;
  FOutCount := 0;
end;

{ --- what comes back --- }

procedure TX11Connection.ReadIn(MayWait: Boolean);
var
  Got: TSSize;
  Poll_: TPollFd;
begin
  while not FIsLost do
  begin
    if Length(FIn) - FInCount < 4096 then
      SetLength(FIn, FInCount * 2 + 8192);
    Got := fpRead(FHandle, @FIn[FInCount], Length(FIn) - FInCount);
    if Got > 0 then
    begin
      Inc(FInCount, Got);
      MayWait := False;
    end
    else if Got = 0 then
      FIsLost := True
    else if fpGetErrno = ESysEAGAIN then
    begin
      if not MayWait then
        Exit;
      Poll_.fd := FHandle;
      Poll_.events := POLLIN;
      Poll_.revents := 0;
      { the one who asked looks at the clock }
      fpPoll(@Poll_, 1, 100);
      MayWait := False;
    end
    else if fpGetErrno <> ESysEINTR then
      FIsLost := True;
  end;
end;

function TX11Connection.TakeMessage(out M: TX11Message): Boolean;
const
  kGenericEvent = 35;
var
  Size: LongWord;
begin
  Result := False;
  if FInCount < 32 then
    Exit;
  Size := 32;
  M.Kind := FIn[0] and $7F;
  M.IsSent := FIn[0] and $80 <> 0;
  { only these have a length: in words, beyond the 32 bytes }
  if (M.Kind = 1) or (M.Kind = kGenericEvent) then
    Inc(Size, LEtoN(PLongWord(@FIn[4])^) * 4);
  if LongWord(FInCount) < Size then
    Exit;
  M.Bytes := Copy(FIn, 0, Size);
  Dec(FInCount, Size);
  Move(FIn[Size], FIn[0], FInCount);
  Result := True;
end;

function TX11Connection.Answer(out M: TX11Message): Boolean;
begin
  Flush;
  while not FIsLost do
  begin
    while TakeMessage(M) do
      if M.Kind > 1 then
        Insert(M, FQueue, Length(FQueue))
      { errors of earlier requests are of no interest: the program goes on without }
      else if M.Get16(2) = FSequence and $FFFF then
        Exit(M.Kind = 1);
    ReadIn(True);
  end;
  Result := False;
end;

function TX11Connection.NextEvent(out M: TX11Message): Boolean;
begin
  if Length(FQueue) = 0 then
  begin
    ReadIn(False);
    while TakeMessage(M) do
      if M.Kind > 1 then
        Exit(True);
    Exit(False);
  end;
  M := FQueue[0];
  Delete(FQueue, 0, 1);
  Result := True;
end;

function TX11Connection.WaitForEvent(Kind: Byte; out M: TX11Message): Boolean;
var
  Until_: Int64;
begin
  Flush;
  Until_ := PlatformMicros + kPatience;
  while not FIsLost and (PlatformMicros < Until_) do
  begin
    while TakeMessage(M) do
      if M.Kind = Kind then
        Exit(True)
      else if M.Kind > 1 then
        Insert(M, FQueue, Length(FQueue));
    ReadIn(True);
  end;
  Result := False;
end;

{ --- names --- }

function TX11Connection.Atom(const Name: RawByteString): LongWord;
var
  M: TX11Message;
begin
  Start(kInternAtom, 0);
  Put16(Length(Name));
  Put16(0);
  PutText(Name);
  Finish;
  if Answer(M) then
    Result := M.Get32(8)
  else
    Result := 0;
end;

function TX11Connection.Extension(const Name: RawByteString): Byte;
var
  M: TX11Message;
begin
  Start(kQueryExtension, 0);
  Put16(Length(Name));
  Put16(0);
  PutText(Name);
  Finish;
  if Answer(M) and (M.GetByte(8) <> 0) then
    Result := M.GetByte(9)
  else
    Result := 0;
end;

function TX11Connection.PropertyOf(Window, Name: LongWord; IsTaken: Boolean): RawByteString;
var
  M: TX11Message;
  Count: LongWord;
begin
  Result := '';
  FTypeOfProperty := 0;
  Start(kGetProperty, Ord(IsTaken));
  Put32(Window);
  Put32(Name);
  { of any type, from the start, and all of it up to 64 MB }
  Put32(0);
  Put32(0);
  Put32(16 * 1024 * 1024);
  Finish;
  if not Answer(M) then
    Exit;
  FTypeOfProperty := M.Get32(8);
  { how many, and of how many bits each }
  Count := M.Get32(16) * (M.GetByte(1) div 8);
  if Count > LongWord(Length(M.Bytes) - 32) then
    Exit;
  SetLength(Result, Count);
  if Count > 0 then
    Move(M.Bytes[32], Result[1], Count);
end;

procedure TX11Connection.SetProperty(Window, Name, Type_: LongWord; Format: Byte; const Value: RawByteString);
begin
  { 0: in place of what was there }
  Start(kChangeProperty, 0);
  Put32(Window);
  Put32(Name);
  Put32(Type_);
  Put8(Format);
  Put8(0);
  Put16(0);
  Put32(Length(Value) div (Format div 8));
  PutText(Value);
  Finish;
end;

end.
