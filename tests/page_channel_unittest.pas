{ page_channel_unittest - do messages between the browser and a page process arrive as they were written, and what
  happens with those that somebody has made wrong on purpose?
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit page_channel_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, base.strings.string_view, base.containers.span, blaise.platform, blaise.testing, content.page_channel,
  content.page_messages, blink.fetcher, url.gurl, ui.platform_window;

type
  { two channels that are connected with each other over this computer's own network }
  TPair = record
    A, B: TPageChannel;
    SocketA, SocketB: TPlatformSocket;
    procedure Open;
    procedure Close;
    { waits for the next message on that side }
    function Next(Channel: TPageChannel): TMessageReader;
  end;

procedure TPair.Open;
var
  Port: Word;
  Listener: TPlatformSocket;
begin
  Port := 0;
  EXPECT_TRUE(PlatformListen(Port, Listener));
  PlatformConnect(#127#0#0#1, Port, False, SocketA);
  repeat
    SocketB := PlatformAccept(Listener);
  until SocketB <> NoSocket;
  PlatformCloseSocket(Listener);
  A := TPageChannel.Create(SocketA);
  B := TPageChannel.Create(SocketB);
end;

procedure TPair.Close;
begin
  A.Free;
  B.Free;
  PlatformCloseSocket(SocketA);
  PlatformCloseSocket(SocketB);
end;

function TPair.Next(Channel: TPageChannel): TMessageReader;
var
  Until_: Int64;
begin
  Until_ := PlatformMicros + 20000000;
  repeat
    A.Flush;
    B.Flush;
    Result := Channel.Next;
  until (Result <> nil) or Channel.HasEnded or (PlatformMicros > Until_);
end;

procedure Values;
var
  Pair: TPair;
  M: TMessageWriter;
  R: TMessageReader;
begin
  Pair.Open;
  M := TMessageWriter.Create(7);
  M.Int(-5000000000);
  M.Real(0.125);
  M.Flag(True);
  M.Bytes('a'#0'b');
  M.Text(#$20AC'uro');
  Pair.A.Send(M);
  Pair.A.Send(TMessageWriter.Create(8));
  R := Pair.Next(Pair.B);
  EXPECT_EQ(7, R.Kind);
  EXPECT_EQ(Int64(-5000000000), R.Int);
  EXPECT_TRUE(R.Real = 0.125);
  EXPECT_TRUE(R.Flag);
  EXPECT_TRUE(R.Bytes = 'a'#0'b');
  EXPECT_TRUE(R.Text = #$20AC'uro');
  EXPECT_FALSE(R.IsBad);
  { behind the last one there is nothing, and from then on nothing else either }
  EXPECT_EQ(0, R.Int);
  EXPECT_TRUE(R.IsBad);
  R.Free;
  R := Pair.Next(Pair.B);
  EXPECT_EQ(8, R.Kind);
  R.Free;
  Pair.Close;
end;

{ longer than all buffers, in both directions at once, with short ones between them }
procedure Long;
var
  Pair: TPair;
  M: TMessageWriter;
  R: TMessageReader;
  Text: RawByteString;
  I: LongInt;
begin
  Pair.Open;
  SetLength(Text, 5000001);
  for I := 1 to Length(Text) do Text[I] := AnsiChar(I * 7 and 255);
  for I := 1 to 3 do
  begin
    M := TMessageWriter.Create(I);
    M.Bytes(Copy(Text, 1, Length(Text) - I));
    Pair.A.Send(M);
    Pair.B.Send(TMessageWriter.Create(I));
    M := TMessageWriter.Create(100 + I);
    M.Bytes(Text);
    Pair.B.Send(M);
  end;
  for I := 1 to 3 do
  begin
    R := Pair.Next(Pair.B);
    EXPECT_EQ(I, R.Kind);
    EXPECT_TRUE(R.Bytes = Copy(Text, 1, Length(Text) - I));
    R.Free;
    R := Pair.Next(Pair.A);
    EXPECT_EQ(I, R.Kind);
    R.Free;
    R := Pair.Next(Pair.A);
    EXPECT_EQ(100 + I, R.Kind);
    EXPECT_TRUE(R.Bytes = Text);
    R.Free;
  end;
  Pair.Close;
end;

{ What is still on its way arrives, and then the other side sees that nothing more will come. }
procedure End_;
var
  Pair: TPair;
  R: TMessageReader;
begin
  Pair.Open;
  Pair.A.Send(TMessageWriter.Create(1));
  PlatformCloseSocket(Pair.SocketA);
  R := Pair.Next(Pair.B);
  EXPECT_TRUE(R <> nil);
  R.Free;
  R := Pair.Next(Pair.B);
  EXPECT_TRUE(R = nil);
  EXPECT_TRUE(Pair.B.HasEnded);
  Pair.Close;
end;

{ sends bytes as they are, without the help of a channel }
procedure SendRaw(Socket: TPlatformSocket; const Bytes: RawByteString);
var
  Done: SizeInt;
begin
  PlatformSend(Socket, PAnsiChar(Bytes), Length(Bytes), Done);
end;

procedure Wrong;
var
  Pair: TPair;
  R: TMessageReader;
  M: TMessageWriter;
begin
  { a length that no message can have ends the channel at once, before any memory is taken for it }
  Pair.Open;
  SendRaw(Pair.SocketA, #255#255#255#255'abcd');
  EXPECT_TRUE(Pair.Next(Pair.B) = nil);
  EXPECT_TRUE(Pair.B.HasEnded);
  Pair.Close;
  Pair.Open;
  SendRaw(Pair.SocketA, #0#0#0#0'abcd');
  EXPECT_TRUE(Pair.Next(Pair.B) = nil);
  EXPECT_TRUE(Pair.B.HasEnded);
  Pair.Close;
  { the right length, but what is within says that there is more than that }
  Pair.Open;
  SendRaw(Pair.SocketA, #8#0#0#0#255#0#0#0#1#0#0#0);
  R := Pair.Next(Pair.B);
  EXPECT_TRUE(R <> nil);
  EXPECT_TRUE(R.IsBad);
  EXPECT_EQ(0, R.Int);
  R.Free;
  Pair.Close;
  { numbers out of their range }
  M := TMessageWriter.Create(1);
  M.Int(5);
  M.Int(Int64(1) shl 40);
  M.Real(0);
  R := TMessageReader.Create(M.AsStringView.ToString);
  M.Free;
  EXPECT_EQ(5, R.Number(5));
  EXPECT_FALSE(R.IsBad);
  EXPECT_EQ(0, R.Small);
  EXPECT_TRUE(R.IsBad);
  R.Free;
  { more headers than there can be }
  M := NewMessage(TToPage.kFetched);
  M.Int(200);
  M.Bytes('OK');
  M.Bytes('https://a.test/');
  M.Int(2000000000);
  R := TMessageReader.Create(M.AsStringView.ToString);
  M.Free;
  ReadAnswer(R);
  EXPECT_TRUE(R.IsBad);
  R.Free;
  { no kind }
  M := TMessageWriter.Create(1000);
  R := TMessageReader.Create(M.AsStringView.ToString);
  M.Free;
  KindFromPage(R);
  EXPECT_TRUE(R.IsBad);
  R.Free;
end;

procedure Records;
var
  M: TMessageWriter;
  R: TMessageReader;
  Request, Read: TFetchRequest;
  Event: TWindowEvent;
  State: TPageState;
begin
  Request := TFetchRequest.Get(TGURL.Create(SV('https://a.test/x?y#z')));
  Request.Method := 'POST';
  Request.Body := 'q=1';
  Request.HasBody := True;
  Request.Origin := 'https://a.test';
  Request.Mode := TFetchMode.kCors;
  Request.Destination := 'image';
  Request.Asker.TopSite := 'https://a.test';
  Request.Asker.IsPage := True;
  AddHeader(Request.Headers, 'Accept', '*/*');
  Event := Default(TWindowEvent);
  Event.Kind := kKeyDown;
  Event.Key := 'a';
  Event.Modifiers := [kWithShift, kWithMeta];
  State := Default(TPageState);
  State.Title := 'T';
  State.IsLoading := True;
  State.HistoryCount := 3;
  SetLength(State.Icon, kIconSize * kIconSize * 4);
  M := NewMessage(TFromPage.kFetch);
  WriteRequest(M, Request);
  WriteEvent(M, Event);
  WriteState(M, State);
  R := TMessageReader.Create(M.AsStringView.ToString);
  M.Free;
  EXPECT_TRUE(KindFromPage(R) = TFromPage.kFetch);
  Read := ReadRequest(R);
  EXPECT_EQ('https://a.test/x?y#z', string(Read.Url.Spec));
  EXPECT_FALSE(Read.Referrer.IsValid);
  EXPECT_EQ('POST', string(Read.Method));
  EXPECT_EQ('q=1', string(Read.Body));
  EXPECT_TRUE(Read.HasBody and Read.Asker.IsPage and not Read.Asker.IsMainFrame);
  EXPECT_TRUE(Read.Mode = TFetchMode.kCors);
  EXPECT_EQ(1, Length(Read.Headers));
  EXPECT_EQ('*/*', string(Read.Headers[0].Value));
  Event := ReadEvent(R);
  EXPECT_TRUE((Event.Kind = kKeyDown) and (Event.Key = 'a') and (Event.Modifiers = [kWithShift, kWithMeta]));
  EXPECT_TRUE(ReadState(R) = State);
  EXPECT_FALSE(R.IsBad);
  R.Free;
end;

procedure RegisterTests;
begin
  TEST('PageChannelTest', 'Values', Values);
  TEST('PageChannelTest', 'Long', Long);
  TEST('PageChannelTest', 'End', End_);
  TEST('PageChannelTest', 'Wrong', Wrong);
  TEST('PageChannelTest', 'Records', Records);
end;

end.
