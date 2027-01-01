{ content.page_channel - messages between the browser and a page process. In place of Chromium 150's mojo and
  content/common. Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A message is a kind, which is a number, and values one after the other, as base.pickle writes them. The channel under
  it only knows bytes, so in front of each message is its length.

  Neither side trusts the other to be in order: a page process may be in the hands of somebody else. So everything that
  is read is checked. A TMessageReader that runs into something wrong says so with IsBad, and gives zeros and empty
  texts from then on. The browser ends a page process that has sent something like that. }
unit content.page_channel;

{$mode delphi}{$H+}

interface

uses
  base.pickle, blaise.platform;

const
  { No message is longer. There are pictures and files in some of them }
  kLongestMessage = 600 * 1024 * 1024;

type
  { What is sent. Whoever has made it gives it to Send, and it is gone then }
  TMessageWriter = class(TPickle)
  public
    constructor Create(Kind: LongInt);
    procedure Int(Value: Int64);
    procedure Real(Value: Double);
    procedure Flag(Value: Boolean);
    procedure Bytes(const Value: RawByteString);
    procedure Text(const Value: UnicodeString);
  end;

  { What has come }
  TMessageReader = class
  private
    FBytes: RawByteString;
    FPickle: TPickle;
    FRest: TPickleIterator;
    FKind: LongInt;
  public
    { something was not there, or cannot be }
    IsBad: Boolean;
    { all bytes of a TMessageWriter }
    constructor Create(const Bytes: RawByteString);
    destructor Destroy; override;
    function Int: Int64;
    { From 0 to Highest, for the numbers of a type with names, and for how many there are of something }
    function Number(Highest: LongInt): LongInt;
    { a size or a place: no number of 32 bits, or nothing that could be one, is bad }
    function Small: LongInt;
    { neither infinity nor no number }
    function Real: Double;
    function Flag: Boolean;
    function Bytes: RawByteString;
    function Text: UnicodeString;
    { how many more values there can be at most: for a list whose length is about to be believed }
    function Left: SizeInt;
    property Kind: LongInt read FKind;
  end;

  TPageChannel = class
  private
    FSocket: TPlatformSocket;
    { bytes that wait to be sent, from FSent on }
    FOut: array of RawByteString;
    FSent: SizeInt;
    { what was received and has not been looked at: from FTaken to FCome }
    FBuffer: array[0..65535] of Byte;
    FTaken, FCome: SizeInt;
    { the message that is coming, with its length in front, and how much of it is there }
    FMessage: RawByteString;
    FHave: SizeInt;
    FHasLength: Boolean;
    procedure Fill;
    function TakeFromBuffer(Count: SizeInt): Boolean;
  public
    { nothing more will come }
    HasEnded: Boolean;
    { the longest that is taken. It is less where a page process is not supposed to say much }
    Longest: SizeInt;
    constructor Create(Socket: TPlatformSocket);
    { sends it as soon as there is room, and frees it }
    procedure Send(Message: TMessageWriter);
    { hands on what waits, as far as there is room now }
    procedure Flush;
    { The next message, or nil if none is there now. This never waits. The caller frees it }
    function Next: TMessageReader;
    { waits until something can be read, or can be sent if something waits, but no longer than so many microseconds.
      -1: for ever }
    procedure Wait(Micros: Int64);
    { something waits that could not be sent yet }
    function WantsToSend: Boolean;
    { what to wait for in PlatformPoll }
    function ForPoll: TPlatformPoll;
    { how many bytes wait to be sent. If the other side does not read, this grows }
    function Waiting: Int64;
    property Socket: TPlatformSocket read FSocket;
  end;

implementation

uses
  Math, base.containers.span, base.strings.string_view;

{ --- TMessageWriter --- }

constructor TMessageWriter.Create(Kind: LongInt);
begin
  inherited Create;
  WriteInt(Kind);
end;

procedure TMessageWriter.Int(Value: Int64);
begin
  WriteInt64(Value);
end;

procedure TMessageWriter.Real(Value: Double);
begin
  WriteDouble(Value);
end;

procedure TMessageWriter.Flag(Value: Boolean);
begin
  WriteBool(Value);
end;

procedure TMessageWriter.Bytes(const Value: RawByteString);
begin
  WriteString(SV(Value));
end;

procedure TMessageWriter.Text(const Value: UnicodeString);
begin
  WriteString16(SV(Value));
end;

{ --- TMessageReader --- }

constructor TMessageReader.Create(const Bytes: RawByteString);
begin
  inherited Create;
  FBytes := Bytes;
  { it is not copied: the values are read out of FBytes }
  FPickle := TPickle.CreateWithUnownedBuffer(AsByteSpan(FBytes));
  FRest := TPickleIterator.Create(FPickle);
  FKind := -1;
  if not FRest.ReadInt(FKind) then IsBad := True;
end;

destructor TMessageReader.Destroy;
begin
  FPickle.Free;
  inherited;
end;

function TMessageReader.Int: Int64;
begin
  Result := 0;
  if IsBad or not FRest.ReadInt64(Result) then
  begin
    IsBad := True;
    Result := 0;
  end;
end;

function TMessageReader.Number(Highest: LongInt): LongInt;
var
  Value: Int64;
begin
  Value := Int;
  if (Value < 0) or (Value > Highest) then
  begin
    IsBad := True;
    Value := 0;
  end;
  Result := Value;
end;

function TMessageReader.Small: LongInt;
var
  Value: Int64;
begin
  Value := Int;
  if (Value < Low(LongInt)) or (Value > High(LongInt)) then
  begin
    IsBad := True;
    Value := 0;
  end;
  Result := Value;
end;

function TMessageReader.Real: Double;
begin
  Result := 0;
  if IsBad or not FRest.ReadDouble(Result) or IsNan(Result) or IsInfinite(Result) then
  begin
    IsBad := True;
    Result := 0;
  end;
end;

function TMessageReader.Flag: Boolean;
begin
  Result := False;
  if IsBad or not FRest.ReadBool(Result) then
  begin
    IsBad := True;
    Result := False;
  end;
end;

function TMessageReader.Bytes: RawByteString;
begin
  Result := '';
  if IsBad or not FRest.ReadString(Result) then
  begin
    IsBad := True;
    Result := '';
  end;
end;

function TMessageReader.Text: UnicodeString;
begin
  Result := '';
  if IsBad or not FRest.ReadString16(Result) then
  begin
    IsBad := True;
    Result := '';
  end;
end;

function TMessageReader.Left: SizeInt;
begin
  { nothing takes less than 4 bytes }
  if IsBad then Result := 0 else Result := FRest.RemainingBytes div 4;
end;

{ --- TPageChannel --- }

const
  { in front of each message: how long it is }
  kLength = 4;

constructor TPageChannel.Create(Socket: TPlatformSocket);
begin
  inherited Create;
  FSocket := Socket;
  Longest := kLongestMessage;
end;

procedure TPageChannel.Send(Message: TMessageWriter);
var
  Bytes: RawByteString;
  Length_: LongWord;
begin
  if not HasEnded then
  begin
    Length_ := Message.Size;
    SetLength(Bytes, kLength + Length_);
    Move(Length_, Bytes[1], kLength);
    Move(Message.AsBytes.Data^, Bytes[1 + kLength], Length_);
    Insert(Bytes, FOut, Length(FOut));
  end;
  Message.Free;
  Flush;
end;

procedure TPageChannel.Flush;
var
  Done: SizeInt;
  Count: SizeInt;
begin
  Count := 0;
  while (Count < Length(FOut)) and not HasEnded do
  begin
    case PlatformSend(FSocket, @FOut[Count][FSent + 1], Length(FOut[Count]) - FSent, Done) of
      pseOk: Inc(FSent, Done);
      pseWouldBlock: Break;
    else
      { What the other side has sent before it went is still read: Fill notices the end by itself }
      Count := Length(FOut);
      FSent := 0;
      Break;
    end;
    if FSent < Length(FOut[Count]) then Continue;
    FSent := 0;
    Inc(Count);
  end;
  if Count > 0 then Delete(FOut, 0, Count);
end;

function TPageChannel.WantsToSend: Boolean;
begin
  Result := FOut <> nil;
end;

function TPageChannel.Waiting: Int64;
var
  Bytes: RawByteString;
begin
  Result := -FSent;
  for Bytes in FOut do Inc(Result, Length(Bytes));
end;

{ Receives as much as there is room for. }
procedure TPageChannel.Fill;
var
  Done: SizeInt;
begin
  FTaken := 0;
  FCome := 0;
  case PlatformReceive(FSocket, @FBuffer, SizeOf(FBuffer), Done) of
    pseOk: if Done = 0 then HasEnded := True else FCome := Done;
    pseWouldBlock: ;
  else
    HasEnded := True;
  end;
end;

{ Goes on with FMessage, until so many bytes of it are there. False if they have not all come yet. }
function TPageChannel.TakeFromBuffer(Count: SizeInt): Boolean;
var
  Now, Done: SizeInt;
begin
  while FHave < Count do
  begin
    if FTaken = FCome then
    begin
      { The rest of a long one goes straight to its place }
      if Count - FHave >= SizeOf(FBuffer) then
        case PlatformReceive(FSocket, @FMessage[FHave + 1], Count - FHave, Done) of
          pseOk:
            begin
              if Done = 0 then HasEnded := True;
              Inc(FHave, Done);
              if HasEnded then Exit(False);
              Continue;
            end;
          pseWouldBlock: Exit(False);
        else
          HasEnded := True;
          Exit(False);
        end;
      Fill;
      if FCome = 0 then Exit(False);
    end;
    Now := Min(Count - FHave, FCome - FTaken);
    Move(FBuffer[FTaken], FMessage[FHave + 1], Now);
    Inc(FTaken, Now);
    Inc(FHave, Now);
  end;
  Result := True;
end;

function TPageChannel.Next: TMessageReader;
var
  Length_: LongWord;
begin
  Result := nil;
  if HasEnded and (FTaken = FCome) then Exit;
  if not FHasLength then
  begin
    if Length(FMessage) < kLength then SetLength(FMessage, kLength);
    if not TakeFromBuffer(kLength) then Exit;
    Move(FMessage[1], Length_, kLength);
    { such a length cannot be right, and nobody knows where the next message would begin }
    if (Length_ < 8) or (Length_ > Longest) then
    begin
      HasEnded := True;
      FTaken := FCome;
      Exit;
    end;
    FHasLength := True;
    FHave := 0;
    SetLength(FMessage, 0);
    SetLength(FMessage, Length_);
  end;
  if not TakeFromBuffer(Length(FMessage)) then Exit;
  Result := TMessageReader.Create(FMessage);
  FMessage := '';
  FHave := 0;
  FHasLength := False;
end;

function TPageChannel.ForPoll: TPlatformPoll;
begin
  Result := Default(TPlatformPoll);
  Result.Socket := FSocket;
  Result.WantRead := True;
  Result.WantWrite := WantsToSend;
end;

procedure TPageChannel.Wait(Micros: Int64);
var
  Poll: array[0..0] of TPlatformPoll;
begin
  { something of the next message may be there already }
  if (FTaken < FCome) or HasEnded then Exit;
  Poll[0] := ForPoll;
  PlatformPoll(Poll, Micros);
  if Poll[0].CanWrite then Flush;
end;

end.
