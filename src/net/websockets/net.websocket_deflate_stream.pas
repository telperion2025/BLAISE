{ net.websocket_deflate_stream - compresses the messages of a WebSocket and unpacks them,
  RFC 7692. After net/websockets of
  Chromium 150.0.7871.323: websocket_deflate_stream.*, websocket_deflater.* and
    websocket_inflater.*. Copyright 2013-2025
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The bytes of a message are one or more blocks of deflate, without a header. Each message ends as after
  Z_SYNC_FLUSH, but the four bytes 00 00 FF FF that this writes at the end are left out, since they are always the same.
  The first frame of such a message has the bit Reserved1.

  What is different here: messages are sent in one frame,
    so they are always there as a whole when they are compressed. }
unit net.websocket_deflate_stream;

{$mode delphi}{$H+}

interface

uses
  zlib.zutil, net.websocket_frame, net.websocket_extension;

type
  TWebSocketDeflateStream = class
  private
    FDeflater, FInflater: z_stream;
    { nothing of a message may be used for the next one }
    FForgets: Boolean;
    { a message is being read. Is it a compressed one? }
    FIsReading, FIsCompressed: Boolean;
    { the next frame that is passed on is the first of its message }
    FOpCode: Byte;
    function Unpack(const Data: RawByteString; var Output: RawByteString): Boolean;
  public
    constructor Create(const Parameters: TWebSocketDeflateParameters);
    destructor Destroy; override;
    { Compresses a whole message. As in Chromium also if it gets longer by that, which only short ones do }
    procedure Deflate(var Frame: TWebSocketFrame);
    { Unpacks what is compressed among Frames. False: what has come makes no sense }
    function Inflate(var Frames: TWebSocketFrames): Boolean;
  end;

implementation

uses
  zlib.deflate, zlib.inflate;

const
  kSyncMark = RawByteString(#0#0#255#255);
  kBufferSize = 4096;
  { how much memory the compressor may use, from 1 to 9 }
  kMemoryLevel = 8;

constructor TWebSocketDeflateStream.Create(const Parameters: TWebSocketDeflateParameters);
var
  Bits: LongInt;
begin
  inherited Create;
  FForgets := Parameters.ClientNoContextTakeOver;
  Bits := Parameters.ClientMaxWindowBits;
  if Bits = 0 then
    Bits := 15;
  { zlib can't do it with 8 }
  if Bits < 9 then
    Bits := 9;
  { a negative number means that there is no header around it }
  deflateInit2(@FDeflater, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -Bits, kMemoryLevel, Z_DEFAULT_STRATEGY);
  inflateInit2(@FInflater, -15);
end;

destructor TWebSocketDeflateStream.Destroy;
begin
  deflateEnd(@FDeflater);
  inflateEnd(@FInflater);
  inherited;
end;

procedure TWebSocketDeflateStream.Deflate(var Frame: TWebSocketFrame);
var
  Buffer: array[0..kBufferSize - 1] of Byte;
  Output, Part: RawByteString;
  Error: LongInt;
begin
  if not IsKnownDataOpCode(Frame.OpCode) then
    Exit;
  Output := '';
  if Frame.Payload = '' then
    { an empty block says the same as nothing in fewer bytes than zlib does }
    Output := #0
  else
  begin
    FDeflater.next_in := PByte(PAnsiChar(Frame.Payload));
    FDeflater.avail_in := Length(Frame.Payload);
    repeat
      FDeflater.next_out := @Buffer[0];
      FDeflater.avail_out := kBufferSize;
      Error := zlib.deflate.deflate(@FDeflater, Z_SYNC_FLUSH);
      SetString(Part, PAnsiChar(@Buffer[0]), kBufferSize - FDeflater.avail_out);
      Output := Output + Part;
    until (Error <> Z_OK) or (FDeflater.avail_out > 0);
    SetLength(Output, Length(Output) - Length(kSyncMark));
  end;
  if FForgets then
    deflateReset(@FDeflater);
  Frame.Payload := Output;
  Frame.Reserved1 := True;
end;

{ Adds to Output all that Data gives. }
function TWebSocketDeflateStream.Unpack(const Data: RawByteString; var Output: RawByteString): Boolean;
var
  Buffer: array[0..kBufferSize - 1] of Byte;
  Part: RawByteString;
  Error: LongInt;
begin
  if Data = '' then
    Exit(True);
  FInflater.next_in := PByte(PAnsiChar(Data));
  FInflater.avail_in := Length(Data);
  repeat
    FInflater.next_out := @Buffer[0];
    FInflater.avail_out := kBufferSize;
    Error := zlib.inflate.inflate(@FInflater, Z_NO_FLUSH);
    if Error = Z_STREAM_END then
    begin
      { A block that says that it is the last one is allowed, and the next message begins anew. }
      inflateReset(@FInflater);
      Error := Z_OK;
    end;
    SetString(Part, PAnsiChar(@Buffer[0]), kBufferSize - FInflater.avail_out);
    Output := Output + Part;
  until (Error <> Z_OK) or (FInflater.avail_in = 0) and (FInflater.avail_out > 0);
  { Z_BUF_ERROR only says that there is nothing left to do }
  Result := (Error = Z_OK) or (Error = Z_BUF_ERROR);
end;

function TWebSocketDeflateStream.Inflate(var Frames: TWebSocketFrames): Boolean;
var
  Given: TWebSocketFrames;
  Frame: TWebSocketFrame;
  Output: RawByteString;
  I: SizeInt;
begin
  Given := Frames;
  Frames := nil;
  for I := 0 to High(Given) do
  begin
    Frame := Given[I];
    if not IsKnownDataOpCode(Frame.OpCode) then
    begin
      AddFrame(Frames, Frame);
      Continue;
    end;
    if not FIsReading then
    begin
      FIsReading := True;
      FIsCompressed := Frame.Reserved1;
      FOpCode := Frame.OpCode;
    end
    else if Frame.Reserved1 then
      { only the first frame may say it }
      Exit(False);
    if Frame.IsFinal then
      FIsReading := False;
    if not FIsCompressed then
    begin
      AddFrame(Frames, Frame);
      Continue;
    end;
    Output := '';
    if not Unpack(Frame.Payload, Output) or Frame.IsFinal and not Unpack(kSyncMark, Output) then
      Exit(False);
    { there was not enough to unpack anything }
    if (Output = '') and not Frame.IsFinal then
      Continue;
    Frame.OpCode := FOpCode;
    FOpCode := kOpCodeContinuation;
    Frame.Reserved1 := False;
    Frame.Payload := Output;
    AddFrame(Frames, Frame);
  end;
  Result := True;
end;

end.
