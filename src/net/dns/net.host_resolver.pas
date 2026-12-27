{ net.host_resolver - finds the addresses of a computer from its name: in the list of
  hosts that the system has, or by asking the servers for names (DNS).
  Ported from net/dns/host_resolver_manager.cc, host_resolver.cc, dns_transaction.cc,
  dns_query.cc, dns_response.cc, dns_hosts.cc and dns_config_service_posix.cc, Chromium
  150.0.7871.323. Copyright 2012 The Chromium Authors; Pascal version copyright (c) 2026
  telperion2025. BSD licence, see LICENSE.

  A question is one packet to a server, with a number that the answer must bear as well,
  and with a name and a kind: A for the addresses of IPv4 and AAAA for those of IPv6.
  Both are asked for at once.

  What is different here:
  - Resolve is asked again and again until it no longer says ERR_IO_PENDING. Whoever has
    lost interest just asks no more: the answer then is there for the next one.
  - The original may leave all this to the system. We have no system's resolver
    everywhere, so it is always done here.
  - Questions are not encrypted (DNS over HTTPS), and records for HTTPS are not asked for. }
unit net.host_resolver;

{$mode delphi}{$H+}{$pointermath on}

interface

uses blaise.platform, net.ip_address, net.stream_socket;

const
  { the kinds of records }
  kTypeA = 1;
  kTypeCNAME = 5;
  kTypeAAAA = 28;

type
  TDnsNames = array of RawByteString;

  { /etc/resolv.conf }
  TDnsConfig = record
    Nameservers: TIPAddressList;
    Port: Word;
    { what is put behind short names }
    Search: TDnsNames;
    { a name with this many dots is tried first as it is }
    Ndots: LongInt;
    { how often all servers are asked }
    Attempts: LongInt;
    { how long one is waited for, in microseconds, before the next is asked }
    FallbackPeriod: Int64;
  end;

  { /etc/hosts }
  TDnsHosts = array of record
    Name: RawByteString;
    Address: TIPAddress;
  end;

  TDnsAnswer = record
    { 0 is good, and 3 means that there is no such name }
    ResponseCode: LongInt;
    { it was too long for a packet }
    Truncated: Boolean;
    Addresses: TIPAddressList;
    { for how many seconds it can be used again }
    Ttl: LongWord;
  end;

  { one question, which may go to several servers }
  TDnsQuery = class
  private
    FKind: Word;
    FPacket: RawByteString;
    FAttempts: LongInt;
    FDeadline: Int64;
    { late answers are taken as well, so all stay open }
    FSockets: array of record
      Socket: TPlatformSocket;
      Server: LongInt;
    end;
    { if the answer is too long for a packet }
    FStream: TTCPClientSocket;
    FStreamOut, FStreamIn: RawByteString;
    procedure NextAttempt(const Config: TDnsConfig);
    procedure Take(const Config: TDnsConfig; const Packet: RawByteString; Server: LongInt);
    procedure StepStream(const Config: TDnsConfig);
  public
    Done: Boolean;
    { when Done; -1 if nobody has answered }
    Answer: TDnsAnswer;
    constructor Create(const Name: RawByteString; Kind: Word);
    destructor Destroy; override;
    procedure Step(const Config: TDnsConfig);
    procedure AddPoll(var List: TPollList);
  end;

  TDnsJob = class
    Host: RawByteString;
    Names: TDnsNames;
    Next: LongInt;
    Queries: array[0..1] of TDnsQuery;
    { when the first of the two came }
    FirstDone: Int64;
    destructor Destroy; override;
  end;

  THostCacheEntry = record
    Host: RawByteString;
    Error: LongInt;
    Addresses: TIPAddressList;
    Expires: Int64;
  end;

  THostResolver = class
  private
    FConfig: TDnsConfig;
    FHosts: TDnsHosts;
    FRead: Int64;
    FJobs: array of TDnsJob;
    FCache: array of THostCacheEntry;
    { a configuration that was given, and not read }
    FFixed, FHasIPv6: Boolean;
    procedure ReadConfig;
    procedure StepJob(Index: LongInt);
    procedure Finish(Index: LongInt; Error: LongInt; const Addresses: TIPAddressList; Ttl: Int64);
    procedure Store(const Host: RawByteString; Error: LongInt; const Addresses: TIPAddressList; Ttl: Int64);
  public
    destructor Destroy; override;
    { for tests: these servers and hosts, and not those of the system }
    procedure SetConfig(const Config: TDnsConfig; const Hosts: TDnsHosts);
    { the addresses for a name or a number, without brackets, the best first }
    function Resolve(const Host: RawByteString; out Addresses: TIPAddressList): LongInt;
    { goes on with what has come }
    procedure Step;
    procedure AddPoll(var List: TPollList);
    { when Step must be called even if nothing comes; High(Int64) for never }
    function Deadline: Int64;
    { forgets all answers, after the network has changed }
    procedure ClearCache;
  end;

function ParseResolvConf(const Text: RawByteString): TDnsConfig;
function ParseHosts(const Text: RawByteString): TDnsHosts;
{ 'www.a.de' as #3'www'#1'a'#2'de'#0; '' if it cannot be a name of a host }
function DottedNameToNetwork(const Name: RawByteString): RawByteString;
function BuildDnsQuery(Id: Word; const Name: RawByteString; Kind: Word): RawByteString;
{ False if it is no answer to Query }
function ParseDnsResponse(const Packet, Query: RawByteString; out Answer: TDnsAnswer): Boolean;
{ which names to ask for if somebody wants Host }
function PrepareSearch(const Host: RawByteString; const Config: TDnsConfig): TDnsNames;

implementation

uses net.net_errors, net.http_util, base.strings.string_view, base.strings.string_number_conversions,
  url.url_canon, net.url_util;

const
  kHeaderSize = 12;
  kSecond = 1000000;
  { how old the files may be that say whom to ask }
  kConfigAge = 10 * kSecond;
  { an answer is kept at least so long }
  kMinimumTtl = 60;
  kMaxCacheEntries = 1000;
  { how long the other kind is waited for, once one kind of address is there; RFC 8305 }
  kResolutionDelay = 50000;

{ ---- the files of the system ---- }

function Words(const Line: RawByteString): TDnsNames;
var I, Start: SizeInt;
begin
  Result := nil;
  I := 1;
  while I <= Length(Line) do
  begin
    while (I <= Length(Line)) and (Line[I] in [' ', #9, #13]) do Inc(I);
    Start := I;
    while (I <= Length(Line)) and not (Line[I] in [' ', #9, #13]) do Inc(I);
    if I > Start then System.Insert(Copy(Line, Start, I - Start), Result, MaxInt);
  end;
end;

{ the next line of Text, and where the one after it begins }
function NextLine(const Text: RawByteString; var At: SizeInt; out Line: RawByteString): Boolean;
var Start: SizeInt;
begin
  Result := At <= Length(Text);
  if not Result then Exit;
  Start := At;
  while (At <= Length(Text)) and (Text[At] <> #10) do Inc(At);
  Line := Copy(Text, Start, At - Start);
  Inc(At);
end;

function ParseResolvConf(const Text: RawByteString): TDnsConfig;
const
  { more than these the system's own resolver does not take either }
  kMaxServers = 3;
var
  At, Percent: SizeInt;
  I, N: LongInt;
  Line: RawByteString;
  W: TDnsNames;
  Address: TIPAddress;

  { 'ndots:2' }
  function Option(const Word, Name: RawByteString; out Value: LongInt): Boolean;
  begin
    Result := (Copy(Word, 1, Length(Name)) = Name) and
      StringToInt(SV(Copy(Word, Length(Name) + 1, MaxInt)), Value) and (Value >= 0);
  end;

begin
  Result.Nameservers := nil;
  Result.Search := nil;
  Result.Port := 53;
  Result.Ndots := 1;
  Result.Attempts := 2;
  Result.FallbackPeriod := kSecond;
  At := 1;
  while NextLine(Text, At, Line) do
  begin
    W := Words(Line);
    if (Length(W) < 2) or (W[0][1] in ['#', ';']) then Continue;
    if W[0] = 'nameserver' then
    begin
      { fe80::1%eth0 says which cable it is at the end of, which we cannot tell a socket }
      Percent := Pos(RawByteString('%'), W[1]);
      if Percent > 0 then SetLength(W[1], Percent - 1);
      if (Length(Result.Nameservers) < kMaxServers) and ParseIPLiteral(W[1], Address) and not IsZero(Address) then
        System.Insert(Address, Result.Nameservers, MaxInt);
    end
    else if (W[0] = 'search') or (W[0] = 'domain') then Result.Search := Copy(W, 1, MaxInt)
    else if W[0] = 'options' then
      for I := 1 to High(W) do
        if Option(W[I], 'ndots:', N) then
        begin
          if N > 15 then N := 15;
          Result.Ndots := N;
        end
        else if Option(W[I], 'attempts:', N) and (N in [1..5]) then Result.Attempts := N;
  end;
  { without any it is the computer itself }
  if Result.Nameservers = nil then System.Insert(IPAddress(127, 0, 0, 1), Result.Nameservers, 0);
end;

{ whether it can be the name of a host. Some have _ in them, which is wrong, and works. }
function IsHostName(const Name: RawByteString): Boolean;
var I: SizeInt;
begin
  for I := 1 to Length(Name) do
    if not (Name[I] in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_', '.']) then Exit(False);
  Result := (Name <> '') and (Name[1] <> '.');
end;

function ParseHosts(const Text: RawByteString): TDnsHosts;
var
  At, Hash: SizeInt;
  I, J, N: LongInt;
  Line, Name: RawByteString;
  W: TDnsNames;
  Address: TIPAddress;
  Info: TCanonHostInfo;
  Known: Boolean;
begin
  Result := nil;
  N := 0;
  At := 1;
  while NextLine(Text, At, Line) do
  begin
    Hash := Pos(RawByteString('#'), Line);
    if Hash > 0 then SetLength(Line, Hash - 1);
    W := Words(Line);
    if (Length(W) < 2) or not ParseIPLiteral(W[0], Address) then Continue;
    for I := 1 to High(W) do
    begin
      Name := CanonicalizeHost(W[I], Info);
      if (Info.Family <> TFamily.NEUTRAL) or not IsHostName(Name) then Continue;
      if Name[Length(Name)] = '.' then SetLength(Name, Length(Name) - 1);
      { the first address of each kind counts }
      Known := False;
      for J := 0 to N - 1 do
        if (Result[J].Name = Name) and (Length(Result[J].Address) = Length(Address)) then Known := True;
      if Known then Continue;
      if N = Length(Result) then SetLength(Result, 2 * N + 8);
      Result[N].Name := Name;
      Result[N].Address := Address;
      Inc(N);
    end;
  end;
  SetLength(Result, N);
end;

{ ---- packets ---- }

function DottedNameToNetwork(const Name: RawByteString): RawByteString;
var I, Start: SizeInt;
begin
  Result := '';
  if not IsHostName(Name) then Exit;
  Start := 1;
  for I := 1 to Length(Name) + 1 do
    if (I > Length(Name)) or (Name[I] = '.') then
    begin
      { a dot at the end is good }
      if (I = Start) and (I > Length(Name)) then Break;
      if (I = Start) or (I - Start > 63) then Exit('');
      Result := Result + AnsiChar(I - Start) + Copy(Name, Start, I - Start);
      Start := I + 1;
    end;
  Result := Result + #0;
  if Length(Result) > 255 then Result := '';
end;

function BigEndian16(Value: Word): RawByteString;
begin
  Result := AnsiChar(Value shr 8) + AnsiChar(Value and $FF);
end;

function BuildDnsQuery(Id: Word; const Name: RawByteString; Kind: Word): RawByteString;
const
  { "recursion desired": the server shall find out whatever it does not know }
  kFlagRD = $0100;
  kClassIN = 1;
begin
  Result := BigEndian16(Id) + BigEndian16(kFlagRD) +
    { one question, and nothing else }
    BigEndian16(1) + BigEndian16(0) + BigEndian16(0) + BigEndian16(0) + DottedNameToNetwork(Name) +
    BigEndian16(Kind) + BigEndian16(kClassIN);
end;

type
  { reads the records of an answer }
  TDnsRecordParser = record
    Packet: RawByteString;
    { counted from 0 }
    At: SizeInt;
    function U8(Offset: SizeInt): LongInt;
    function U16(Offset: SizeInt): LongInt;
    { The name at Offset, and how many bytes it takes there. A name may end with a
      pointer to somewhere else in the packet, where the rest of it stands. 0 if it is
      none. }
    function ReadName(Offset: SizeInt; out Name: RawByteString): SizeInt;
    function ReadRecord(out Name: RawByteString; out Kind, Klass: LongInt; out Ttl: LongWord; out Data,
      Size: SizeInt): Boolean;
  end;

function TDnsRecordParser.U8(Offset: SizeInt): LongInt;
begin
  Result := Ord(Packet[Offset + 1]);
end;

function TDnsRecordParser.U16(Offset: SizeInt): LongInt;
begin
  Result := U8(Offset) shl 8 or U8(Offset + 1);
end;

function TDnsRecordParser.ReadName(Offset: SizeInt; out Name: RawByteString): SizeInt;
var
  First, Seen: SizeInt;
  Len: LongInt;
begin
  Name := '';
  Result := 0;
  First := Offset;
  Seen := 0;
  while Offset < Length(Packet) do
  begin
    Len := U8(Offset);
    if Len >= $C0 then
    begin
      if Offset + 2 > Length(Packet) then Exit(0);
      if Result = 0 then Result := Offset + 2 - First;
      { more than there is in the packet: they go in a circle }
      Inc(Seen, 2);
      if Seen > Length(Packet) then Exit(0);
      Offset := U16(Offset) and $3FFF;
    end
    else if Len > 63 then Exit(0)
    else
    begin
      Inc(Offset);
      if Len = 0 then
      begin
        if Result = 0 then Result := Offset - First;
        Exit;
      end;
      if (Offset + Len >= Length(Packet)) or (Length(Name) + Len + 2 > 255) then Exit(0);
      if Name <> '' then Name := Name + '.';
      Name := Name + Copy(Packet, Offset + 1, Len);
      Inc(Offset, Len);
      Inc(Seen, Len + 1);
    end;
  end;
  Result := 0;
end;

function TDnsRecordParser.ReadRecord(out Name: RawByteString; out Kind, Klass: LongInt; out Ttl: LongWord; out Data,
  Size: SizeInt): Boolean;
const
  kFixed = 10;
var Len: SizeInt;
begin
  Len := ReadName(At, Name);
  if (Len = 0) or (At + Len + kFixed > Length(Packet)) then Exit(False);
  Inc(At, Len);
  Kind := U16(At);
  Klass := U16(At + 2);
  Ttl := LongWord(U16(At + 4)) shl 16 or LongWord(U16(At + 6));
  Size := U16(At + 8);
  Data := At + kFixed;
  At := Data + Size;
  Result := At <= Length(Packet);
end;

function ParseDnsResponse(const Packet, Query: RawByteString; out Answer: TDnsAnswer): Boolean;
const
  kFlagResponse = $8000;
  kFlagTC = $0200;
var
  Parser: TDnsRecordParser;
  Question: SizeInt;
  Flags, Left, Kind, Klass, Wanted: LongInt;
  Ttl: LongWord;
  Data, Size: SizeInt;
  Alias, Name, Target: RawByteString;
begin
  Answer.ResponseCode := -1;
  Answer.Truncated := False;
  Answer.Addresses := nil;
  Answer.Ttl := High(LongWord);
  { Anybody can send us a packet that pretends to be the answer. So it must bear the
    number that only the server knows, and repeat the question. }
  Question := Length(Query) - kHeaderSize;
  if (Length(Packet) < Length(Query)) or (Copy(Packet, 1, 2) <> Copy(Query, 1, 2)) or
    (Copy(Packet, kHeaderSize + 1, Question) <> Copy(Query, kHeaderSize + 1, Question)) then Exit(False);
  Parser.Packet := Packet;
  Flags := Parser.U16(2);
  if (Flags and kFlagResponse = 0) or (Parser.U16(4) <> 1) then Exit(False);
  Result := True;
  Answer.ResponseCode := Flags and 15;
  Answer.Truncated := Flags and kFlagTC <> 0;
  if (Answer.ResponseCode <> 0) or Answer.Truncated then Exit;

  Parser.At := Length(Query);
  Wanted := Parser.U16(Length(Query) - 4);
  Parser.ReadName(kHeaderSize, Alias);
  for Left := Parser.U16(6) downto 1 do
  begin
    if not Parser.ReadRecord(Name, Kind, Klass, Ttl, Data, Size) then
    begin
      { a server that says such things is not to be believed }
      Answer.ResponseCode := 2;
      Answer.Addresses := nil;
      Exit;
    end;
    if (Klass <> 1) or not EqualsNoCase(Name, Alias) then Continue;
    if Kind = kTypeCNAME then
    begin
      { it is only another name, whose addresses follow }
      if Parser.ReadName(Data, Target) = 0 then Continue;
      Alias := Target;
    end
    else if (Kind = Wanted) and (Size = 4 + 12 * Ord(Wanted = kTypeAAAA)) then
      System.Insert(Copy(Packet, Data + 1, Size), Answer.Addresses, MaxInt)
    else Continue;
    if Ttl < Answer.Ttl then Answer.Ttl := Ttl;
  end;
end;

function PrepareSearch(const Host: RawByteString; const Config: TDnsConfig): TDnsNames;
var
  Dots: LongInt;
  I: SizeInt;
  Suffix: RawByteString;
begin
  Result := nil;
  if DottedNameToNetwork(Host) = '' then Exit;
  Dots := 0;
  for I := 1 to Length(Host) do
    if Host[I] = '.' then Inc(Dots);
  { A dot at the end says that it is complete; and a name with dots in it is always
    meant as it stands. }
  if (Host[Length(Host)] = '.') or (Dots > 0) or (Config.Ndots = 0) then System.Insert(Host, Result, 0);
  if Dots > 0 then Exit;
  for Suffix in Config.Search do
    if DottedNameToNetwork(Host + '.' + Suffix) <> '' then System.Insert(Host + '.' + Suffix, Result, MaxInt);
end;

{ ---- TDnsQuery ---- }

constructor TDnsQuery.Create(const Name: RawByteString; Kind: Word);
var Id: Word;
begin
  inherited Create;
  FKind := Kind;
  if not PlatformRandom(@Id, SizeOf(Id)) then Id := PlatformMicros and $FFFF;
  FPacket := BuildDnsQuery(Id, Name, Kind);
  Answer.ResponseCode := -1;
end;

destructor TDnsQuery.Destroy;
var I: LongInt;
begin
  for I := 0 to High(FSockets) do PlatformCloseSocket(FSockets[I].Socket);
  FStream.Free;
  inherited;
end;

{ asks the next server, or gives up when all have been asked often enough }
procedure TDnsQuery.NextAttempt(const Config: TDnsConfig);
var
  Servers, Server: LongInt;
  Socket: TPlatformSocket;
  Sent: SizeInt;
begin
  Servers := Length(Config.Nameservers);
  repeat
    if FAttempts >= Servers * Config.Attempts then
    begin
      Done := True;
      Exit;
    end;
    Server := FAttempts mod Servers;
    { the second time all are given twice as long }
    FDeadline := PlatformMicros + Config.FallbackPeriod shl (FAttempts div Servers);
    Inc(FAttempts);
    if PlatformConnect(Config.Nameservers[Server], Config.Port, True, Socket) <> pseOk then Continue;
    if PlatformSend(Socket, PAnsiChar(FPacket), Length(FPacket), Sent) <> pseOk then
    begin
      PlatformCloseSocket(Socket);
      Continue;
    end;
    SetLength(FSockets, Length(FSockets) + 1);
    FSockets[High(FSockets)].Socket := Socket;
    FSockets[High(FSockets)].Server := Server;
    Exit;
  until False;
end;

procedure TDnsQuery.Take(const Config: TDnsConfig; const Packet: RawByteString; Server: LongInt);
var Found: TDnsAnswer;
begin
  if not ParseDnsResponse(Packet, FPacket, Found) then Exit;
  if Found.Truncated and (FStream = nil) then
  begin
    { once more over a connection, where there is room for all }
    FStream := TTCPClientSocket.Create(Config.Nameservers[Server], Config.Port);
    FStreamOut := BigEndian16(Length(FPacket)) + FPacket;
    FDeadline := PlatformMicros + 5 * kSecond;
    Exit;
  end;
  { 0: here it is; 3: no such name. With all else another server may do better. }
  if Found.ResponseCode in [0, 3] then
  begin
    Answer := Found;
    Done := True;
  end
  else NextAttempt(Config);
end;

procedure TDnsQuery.StepStream(const Config: TDnsConfig);
var
  Buffer: array[0..4095] of AnsiChar;
  N: SizeInt;
  Piece: RawByteString;
begin
  N := FStream.Connect;
  if N = OK then
  begin
    while FStreamOut <> '' do
    begin
      N := FStream.Write(PAnsiChar(FStreamOut), Length(FStreamOut));
      if N < 0 then Break;
      System.Delete(FStreamOut, 1, N);
    end;
    if FStreamOut = '' then
      repeat
        { the length stands before it }
        if (Length(FStreamIn) >= 2) and
          (Length(FStreamIn) >= 2 + Ord(FStreamIn[1]) shl 8 + Ord(FStreamIn[2])) then
        begin
          Take(Config, Copy(FStreamIn, 3, Ord(FStreamIn[1]) shl 8 + Ord(FStreamIn[2])), 0);
          if not Done then N := ERR_FAILED;
          Break;
        end;
        N := FStream.Read(@Buffer, SizeOf(Buffer));
        if N = 0 then N := ERR_CONNECTION_CLOSED;
        if N < 0 then Break;
        SetString(Piece, PAnsiChar(@Buffer), N);
        FStreamIn := FStreamIn + Piece;
      until False;
  end;
  if Done or (N = ERR_IO_PENDING) then Exit;
  FStream.Free;
  FStream := nil;
  FStreamIn := '';
  NextAttempt(Config);
end;

procedure TDnsQuery.Step(const Config: TDnsConfig);
var
  I: LongInt;
  Buffer: array[0..4095] of AnsiChar;
  Got: SizeInt;
  Packet: RawByteString;
begin
  if Done then Exit;
  if FAttempts = 0 then NextAttempt(Config);
  if FStream <> nil then StepStream(Config)
  else
    for I := 0 to High(FSockets) do
      while not Done and (FStream = nil) and
        (PlatformReceive(FSockets[I].Socket, @Buffer, SizeOf(Buffer), Got) = pseOk) do
      begin
        SetString(Packet, PAnsiChar(@Buffer), Got);
        Take(Config, Packet, FSockets[I].Server);
      end;
  if not Done and (PlatformMicros >= FDeadline) then
  begin
    if FStream <> nil then
    begin
      FStream.Free;
      FStream := nil;
      FStreamIn := '';
    end;
    NextAttempt(Config);
  end;
end;

procedure TDnsQuery.AddPoll(var List: TPollList);
var I, N: LongInt;
begin
  if Done then Exit;
  if FStream <> nil then FStream.AddPoll(List)
  else
    for I := 0 to High(FSockets) do
    begin
      N := Length(List);
      SetLength(List, N + 1);
      List[N].Socket := FSockets[I].Socket;
      List[N].WantRead := True;
      List[N].WantWrite := False;
    end;
end;

destructor TDnsJob.Destroy;
begin
  Queries[0].Free;
  Queries[1].Free;
  inherited;
end;

{ ---- THostResolver ---- }

destructor THostResolver.Destroy;
var I: LongInt;
begin
  for I := 0 to High(FJobs) do FJobs[I].Free;
  inherited;
end;

procedure THostResolver.SetConfig(const Config: TDnsConfig; const Hosts: TDnsHosts);
begin
  FConfig := Config;
  FHosts := Hosts;
  FFixed := True;
  FHasIPv6 := True;
  ClearCache;
end;

procedure THostResolver.ReadConfig;
const
  { a server for names of Google's. Nothing is sent to it: only whether the system would
    know a way is of interest. }
  kProbe: RawByteString = #$20#$01#$48#$60#$48#$60#0#0#0#0#0#0#0#0#$88#$88;
var
  Text: RawByteString;
  Socket: TPlatformSocket;
begin
  if FFixed or (FRead <> 0) and (PlatformMicros - FRead < kConfigAge) then Exit;
  FRead := PlatformMicros;
  if not PlatformFile('/etc/resolv.conf', 65536, Text) then Text := '';
  FConfig := ParseResolvConf(Text);
  if not PlatformFile('/etc/hosts', 1 shl 25, Text) then Text := '';
  FHosts := ParseHosts(Text);
  FHasIPv6 := PlatformConnect(kProbe, 53, True, Socket) = pseOk;
  if FHasIPv6 then PlatformCloseSocket(Socket);
end;

procedure THostResolver.ClearCache;
begin
  FCache := nil;
end;

procedure THostResolver.Store(const Host: RawByteString; Error: LongInt; const Addresses: TIPAddressList; Ttl: Int64);
var
  I, At: LongInt;
  Time: Int64;
begin
  Time := PlatformMicros;
  { the place of the same host, or of one that is over, or a new one }
  At := -1;
  for I := 0 to High(FCache) do
    if FCache[I].Host = Host then
    begin
      At := I;
      Break;
    end
    else if FCache[I].Expires < Time then At := I;
  if At < 0 then
  begin
    if Length(FCache) >= kMaxCacheEntries then At := Time mod kMaxCacheEntries
    else
    begin
      At := Length(FCache);
      SetLength(FCache, At + 1);
    end;
  end;
  FCache[At].Host := Host;
  FCache[At].Error := Error;
  FCache[At].Addresses := Addresses;
  FCache[At].Expires := Time + Ttl * kSecond;
end;

function THostResolver.Resolve(const Host: RawByteString; out Addresses: TIPAddressList): LongInt;
var
  I, Kind: LongInt;
  Name: RawByteString;
  Address: TIPAddress;
  Job: TDnsJob;
begin
  Addresses := nil;
  if ParseIPLiteral(Host, Address) then
  begin
    System.Insert(Address, Addresses, 0);
    Exit(OK);
  end;
  Name := LowerCase(Host);
  if (Name <> '') and (Name[Length(Name)] = '.') then SetLength(Name, Length(Name) - 1);
  { Always the computer itself, whatever servers say: RFC 6761. }
  if (Name = 'localhost') or (Copy(Name, Length(Name) - 9, 10) = '.localhost') then
  begin
    SetLength(Addresses, 2);
    Addresses[0] := IPAddress(127, 0, 0, 1);
    Addresses[1] := #0#0#0#0#0#0#0#0#0#0#0#0#0#0#0#1;
    Exit(OK);
  end;
  ReadConfig;
  for Kind := 1 downto 0 do
    for I := 0 to High(FHosts) do
      if (FHosts[I].Name = Name) and (Length(FHosts[I].Address) = 4 + 12 * Kind) then
        System.Insert(FHosts[I].Address, Addresses, MaxInt);
  if Addresses <> nil then Exit(OK);
  for I := 0 to High(FCache) do
    if (FCache[I].Host = Host) and (FCache[I].Expires >= PlatformMicros) then
    begin
      Addresses := FCache[I].Addresses;
      Exit(FCache[I].Error);
    end;
  for I := 0 to High(FJobs) do
    if FJobs[I].Host = Host then Exit(ERR_IO_PENDING);
  Job := TDnsJob.Create;
  Job.Host := Host;
  Job.Names := PrepareSearch(Host, FConfig);
  if Job.Names = nil then
  begin
    Job.Free;
    Exit(ERR_NAME_NOT_RESOLVED);
  end;
  System.Insert(Job, FJobs, MaxInt);
  Result := ERR_IO_PENDING;
  StepJob(High(FJobs));
end;

procedure THostResolver.Finish(Index: LongInt; Error: LongInt; const Addresses: TIPAddressList; Ttl: Int64);
begin
  Store(FJobs[Index].Host, Error, Addresses, Ttl);
  FJobs[Index].Free;
  System.Delete(FJobs, Index, 1);
end;

procedure THostResolver.StepJob(Index: LongInt);
var
  Job: TDnsJob;
  I: LongInt;
  All: Boolean;
  Addresses: TIPAddressList;
  Address: TIPAddress;
  Ttl: LongWord;
begin
  Job := FJobs[Index];
  repeat
    if Job.Queries[0] = nil then
    begin
      if Job.Next > High(Job.Names) then
      begin
        { That is not kept, but whoever has asked must still be able to hear of it. }
        Finish(Index, ERR_NAME_NOT_RESOLVED, nil, 1);
        Exit;
      end;
      { those of IPv6 come first if both are there }
      Job.Queries[0] := TDnsQuery.Create(Job.Names[Job.Next], kTypeAAAA);
      Job.Queries[0].Done := not FHasIPv6;
      Job.Queries[1] := TDnsQuery.Create(Job.Names[Job.Next], kTypeA);
      Inc(Job.Next);
    end;
    All := True;
    Addresses := nil;
    Ttl := High(LongWord);
    for I := 0 to 1 do
    begin
      Job.Queries[I].Step(FConfig);
      if not Job.Queries[I].Done then All := False
      else
      begin
        for Address in Job.Queries[I].Answer.Addresses do System.Insert(Address, Addresses, MaxInt);
        if (Job.Queries[I].Answer.Addresses <> nil) and (Job.Queries[I].Answer.Ttl < Ttl) then
          Ttl := Job.Queries[I].Answer.Ttl;
      end;
    end;
    if Addresses <> nil then
    begin
      if Job.FirstDone = 0 then Job.FirstDone := PlatformMicros;
      if All or (PlatformMicros - Job.FirstDone >= kResolutionDelay) then
      begin
        if Ttl < kMinimumTtl then Ttl := kMinimumTtl;
        Finish(Index, OK, Addresses, Ttl);
        Exit;
      end;
    end;
    if not All then Exit;
    { nothing: the next name }
    for I := 0 to 1 do
    begin
      Job.Queries[I].Free;
      Job.Queries[I] := nil;
    end;
  until False;
end;

procedure THostResolver.Step;
var I: LongInt;
begin
  for I := High(FJobs) downto 0 do StepJob(I);
end;

procedure THostResolver.AddPoll(var List: TPollList);
var I: LongInt;
begin
  for I := 0 to High(FJobs) do
  begin
    FJobs[I].Queries[0].AddPoll(List);
    FJobs[I].Queries[1].AddPoll(List);
  end;
end;

function THostResolver.Deadline: Int64;
var I, Q: LongInt;
begin
  Result := High(Int64);
  for I := 0 to High(FJobs) do
  begin
    for Q := 0 to 1 do
      if not FJobs[I].Queries[Q].Done and (FJobs[I].Queries[Q].FDeadline < Result) then
        Result := FJobs[I].Queries[Q].FDeadline;
    if (FJobs[I].FirstDone <> 0) and (FJobs[I].FirstDone + kResolutionDelay < Result) then
      Result := FJobs[I].FirstDone + kResolutionDelay;
  end;
end;

end.
