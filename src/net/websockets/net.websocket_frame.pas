{ net.websocket_frame - the frames in which WebSockets send their messages, RFC 6455,
  section 5: how they are read from the
  bytes of a connection, and how they are written. After net/websockets of Chromium 150.0.7871.323: websocket_frame.*,
  websocket_frame_parser.*, websocket_chunk_assembler.* and websocket_errors.h. Copyright 2012-2025 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  A frame begins with two bytes: whether it is the last one of its message, what it holds, and how long that is. Long
  ones have 2 or 8 more bytes for their length. What a browser sends is masked with four random bytes, so that nobody
  can make it send bytes of his choice to a proxy that takes them for something else. A server sends without a mask.

  What is different here: the reader gives whole frames straight away. There are no chunks between, only the rule of
  Chromium that a part of a frame with data is passed on as soon as it is there, as if it was a frame of its own. }
unit net.websocket_frame;

{$mode delphi}{$H+}

interface

const
  { ---- what a frame holds ---- }
  kOpCodeContinuation = $0;
  kOpCodeText = $1;
  kOpCodeBinary = $2;
  { these three are between the messages, and may also come in the middle of one }
  kOpCodeClose = $8;
  kOpCodePing = $9;
  kOpCodePong = $A;

  { ---- why a connection ends ---- }
  kWebSocketNormalClosure = 1000;
  kWebSocketErrorGoingAway = 1001;
  kWebSocketErrorProtocolError = 1002;
  { this one and 1006 are never sent. They say that there was nothing }
  kWebSocketErrorNoStatusReceived = 1005;
  kWebSocketErrorAbnormalClosure = 1006;
  kWebSocketErrorMessageTooBig = 1009;
  kWebSocketErrorInternalServerError = 1011;
  kWebSocketErrorTlsHandshake = 1015;

  { frames other than those with data are no longer than this }
  kMaxControlFramePayload = 125;

type
  TWebSocketFrame = record
    OpCode: Byte;
    { the last of its message }
    IsFinal: Boolean;
    { Free for extensions. The first one says that a message is compressed. }
    Reserved1, Reserved2, Reserved3: Boolean;
    { as it came. The payload has been unmasked already }
    IsMasked: Boolean;
    Payload: RawByteString;
  end;
  TWebSocketFrames = array of TWebSocketFrame;

  { Reads frames from bytes that come in pieces of any length. }
  TWebSocketFrameParser = class
  private
    { the beginning of a frame, as long as it is too short to be read }
    FHeader: RawByteString;
    { the frame that is being read. Its payload is only used by the short ones between messages }
    FFrame: TWebSocketFrame;
    FMask: array[0..3] of Byte;
    FHasFrame: Boolean;
    { how many bytes it has, and how many of them have come }
    FLength, FOffset: QWord;
    { a part of it has been passed on }
    FHasGiven: Boolean;
    FError: LongInt;
    function ReadHeader(const Data: RawByteString; At_: SizeInt): SizeInt;
    procedure Take(P: PAnsiChar; Count: SizeInt; var Frames: TWebSocketFrames);
  public
    { Adds what is there to Frames. False if what comes is not allowed;
      Error says why. After that it does nothing more }
    function Decode(const Data: RawByteString; var Frames: TWebSocketFrames): Boolean;
    { one of the numbers above; kWebSocketNormalClosure as long as there is nothing wrong }
    property Error: LongInt read FError;
  end;

  { What a frame with kOpCodeClose says }
  TCloseFrame = record
    Code: LongInt;
    Reason: RawByteString;
    { '' if it is all right, otherwise what is wrong with it. Then Code and Reason are for the answer }
    Error: RawByteString;
  end;

function NewFrame(OpCode: Byte; IsFinal: Boolean; const Payload: RawByteString): TWebSocketFrame;
{ the bytes of a frame, masked with four random ones as everything is that a browser sends }
function FrameToBytes(const Frame: TWebSocketFrame): RawByteString;
{ the same with a certain mask, for tests }
function FrameToBytesWithMask(const Frame: TWebSocketFrame; Mask: LongWord): RawByteString;
procedure AddFrame(var Frames: TWebSocketFrames; const Frame: TWebSocketFrame);
{ text, binary or the continuation of them }
function IsKnownDataOpCode(OpCode: Byte): Boolean;
function ParseCloseFrame(const Payload: RawByteString): TCloseFrame;

implementation

uses
  base.containers.span, base.rand_util, base.strings.string_view, base.strings.string_util;

const
  kFinalBit = $80;
  kReserved1Bit = $40;
  kReserved2Bit = $20;
  kReserved3Bit = $10;
  kOpCodeMask = $0F;
  kMaskBit = $80;
  kPayloadLengthMask = $7F;
  { 126 and 127 in the place of the length say that the length comes after it, in 2 or in 8 bytes }
  kTwoByteLength = 126;
  kEightByteLength = 127;

function NewFrame(OpCode: Byte; IsFinal: Boolean; const Payload: RawByteString): TWebSocketFrame;
begin
  Result := Default(TWebSocketFrame);
  Result.OpCode := OpCode;
  Result.IsFinal := IsFinal;
  Result.Payload := Payload;
end;

procedure AddFrame(var Frames: TWebSocketFrames; const Frame: TWebSocketFrame);
begin
  SetLength(Frames, Length(Frames) + 1);
  Frames[High(Frames)] := Frame;
end;

function IsKnownDataOpCode(OpCode: Byte): Boolean;
begin
  Result := OpCode in [kOpCodeContinuation, kOpCodeText, kOpCodeBinary];
end;

{ Puts the mask on, or takes it away, which is the same. Offset: how many bytes of the frame have been before these. }
procedure ApplyMask(P: PByte; Count: SizeInt; const Mask: array of Byte; Offset: QWord);
var
  I: SizeInt;
begin
  for I := 0 to Count - 1 do
    P[I] := P[I] xor Mask[(Offset + QWord(I)) and 3];
end;

{ --- writing --- }

function FrameToBytesWithMask(const Frame: TWebSocketFrame; Mask: LongWord): RawByteString;
var
  Head: RawByteString;
  First: Byte;
  Bytes: array[0..3] of Byte;
  Size: SizeInt;
  I: LongInt;

  { The length, the high bytes first. }
  procedure AddLength(Count: LongInt);
  var
    J: LongInt;
  begin
    for J := Count - 1 downto 0 do
      Head := Head + AnsiChar((QWord(Size) shr (8 * J)) and $FF);
  end;

begin
  First := Frame.OpCode and kOpCodeMask;
  if Frame.IsFinal then
    First := First or kFinalBit;
  if Frame.Reserved1 then
    First := First or kReserved1Bit;
  if Frame.Reserved2 then
    First := First or kReserved2Bit;
  if Frame.Reserved3 then
    First := First or kReserved3Bit;
  Head := AnsiChar(First);
  Size := Length(Frame.Payload);
  if Size <= kMaxControlFramePayload then
    Head := Head + AnsiChar(kMaskBit or Size)
  else if Size <= $FFFF then
  begin
    Head := Head + AnsiChar(kMaskBit or kTwoByteLength);
    AddLength(2);
  end
  else
  begin
    Head := Head + AnsiChar(kMaskBit or kEightByteLength);
    AddLength(8);
  end;
  for I := 0 to 3 do
  begin
    Bytes[I] := (Mask shr (24 - 8 * I)) and $FF;
    Head := Head + AnsiChar(Bytes[I]);
  end;
  Result := Head + Frame.Payload;
  if Size > 0 then
    ApplyMask(PByte(@Result[Length(Head) + 1]), Size, Bytes, 0);
end;

function FrameToBytes(const Frame: TWebSocketFrame): RawByteString;
var
  Mask: LongWord;
begin
  RandBytes(TByteSpan.Create(PByte(@Mask), SizeOf(Mask)));
  Result := FrameToBytesWithMask(Frame, Mask);
end;

{ --- reading --- }

{ Reads the beginning of a frame at this place. Gives how many bytes it has; 0 if it is not all there, or not allowed. }
function TWebSocketFrameParser.ReadHeader(const Data: RawByteString; At_: SizeInt): SizeInt;
var
  First, Second: Byte;
  Size: QWord;
  Place, I, Count: LongInt;

  function Has(Wanted: LongInt): Boolean;
  begin
    Result := Length(Data) - At_ + 1 >= Wanted;
  end;

begin
  if not Has(2) then
    Exit(0);
  First := Ord(Data[At_]);
  Second := Ord(Data[At_ + 1]);
  Place := 2;
  Size := Second and kPayloadLengthMask;
  if Size >= kTwoByteLength then
  begin
    if Size = kTwoByteLength then
      Count := 2
    else
      Count := 8;
    if not Has(Place + Count) then
      Exit(0);
    Size := 0;
    for I := 0 to Count - 1 do
      Size := (Size shl 8) or Ord(Data[At_ + Place + I]);
    Inc(Place, Count);
    { a length must be written in the shortest way }
    if (Count = 2) and (Size <= kMaxControlFramePayload) or (Count = 8) and
      ((Size <= $FFFF) or (Size > QWord(High(Int64)))) then
      FError := kWebSocketErrorProtocolError
    else if Size > High(LongInt) then
      FError := kWebSocketErrorMessageTooBig;
    if FError <> kWebSocketNormalClosure then
      Exit(0);
  end;
  FFrame := Default(TWebSocketFrame);
  FFrame.IsMasked := Second and kMaskBit <> 0;
  if FFrame.IsMasked then
  begin
    if not Has(Place + 4) then
      Exit(0);
    for I := 0 to 3 do
      FMask[I] := Ord(Data[At_ + Place + I]);
    Inc(Place, 4);
  end;
  FFrame.OpCode := First and kOpCodeMask;
  FFrame.IsFinal := First and kFinalBit <> 0;
  FFrame.Reserved1 := First and kReserved1Bit <> 0;
  FFrame.Reserved2 := First and kReserved2Bit <> 0;
  FFrame.Reserved3 := First and kReserved3Bit <> 0;
  FLength := Size;
  FOffset := 0;
  FHasGiven := False;
  FHasFrame := True;
  { What is not data may not be in parts, and has to be short. }
  if (FFrame.OpCode >= kOpCodeClose) and (not FFrame.IsFinal or (Size > kMaxControlFramePayload)) then
  begin
    FError := kWebSocketErrorProtocolError;
    Exit(0);
  end;
  Result := Place;
end;

{ Count more bytes of the current frame. }
procedure TWebSocketFrameParser.Take(P: PAnsiChar; Count: SizeInt; var Frames: TWebSocketFrames);
var
  Part: RawByteString;
  Frame: TWebSocketFrame;
  IsOver: Boolean;
begin
  SetString(Part, P, Count);
  if FFrame.IsMasked and (Count > 0) then
    ApplyMask(PByte(@Part[1]), Count, FMask, FOffset);
  Inc(FOffset, Count);
  IsOver := FOffset = FLength;
  if FFrame.OpCode >= kOpCodeClose then
  begin
    FFrame.Payload := FFrame.Payload + Part;
    if IsOver then
      AddFrame(Frames, FFrame);
  end
  else if IsOver or (Count > 0) or not FHasGiven then
  begin
    { only the first part has the marks of the frame, and only the last can be the end of the message }
    if FHasGiven then
    begin
      Frame := NewFrame(kOpCodeContinuation, False, Part);
      Frame.IsMasked := FFrame.IsMasked;
    end
    else
    begin
      Frame := FFrame;
      Frame.Payload := Part;
    end;
    Frame.IsFinal := FFrame.IsFinal and IsOver;
    FHasGiven := True;
    AddFrame(Frames, Frame);
  end;
  if IsOver then
    FHasFrame := False;
end;

function TWebSocketFrameParser.Decode(const Data: RawByteString; var Frames: TWebSocketFrames): Boolean;
var
  Bytes: RawByteString;
  Place, Count: SizeInt;
begin
  if FError = 0 then
    FError := kWebSocketNormalClosure;
  if FError <> kWebSocketNormalClosure then
    Exit(False);
  Bytes := FHeader + Data;
  FHeader := '';
  Place := 1;
  while Place <= Length(Bytes) do
  begin
    if not FHasFrame then
    begin
      Count := ReadHeader(Bytes, Place);
      if FError <> kWebSocketNormalClosure then
        Exit(False);
      if Count = 0 then
      begin
        FHeader := Copy(Bytes, Place, MaxInt);
        Break;
      end;
      Inc(Place, Count);
    end;
    Count := Length(Bytes) - Place + 1;
    if QWord(Count) > FLength - FOffset then
      Count := FLength - FOffset;
    Take(PAnsiChar(Bytes) + Place - 1, Count, Frames);
    Inc(Place, Count);
  end;
  Result := True;
end;

function ParseCloseFrame(const Payload: RawByteString): TCloseFrame;
begin
  Result := Default(TCloseFrame);
  if Payload = '' then
  begin
    Result.Code := kWebSocketErrorNoStatusReceived;
    Exit;
  end;
  Result.Code := kWebSocketErrorProtocolError;
  if Length(Payload) = 1 then
  begin
    Result.Error := 'Received a broken close frame with an invalid size of 1 byte.';
    Exit;
  end;
  case (Ord(Payload[1]) shl 8) or Ord(Payload[2]) of
    kWebSocketErrorNoStatusReceived, kWebSocketErrorAbnormalClosure, kWebSocketErrorTlsHandshake:
      Result.Error := 'Received a broken close frame containing a reserved status code.';
  else
    if IsStringUTF8AllowingNoncharacters(SV(Copy(Payload, 3, MaxInt))) then
    begin
      Result.Code := (Ord(Payload[1]) shl 8) or Ord(Payload[2]);
      Result.Reason := Copy(Payload, 3, MaxInt);
    end
    else
    begin
      Result.Error := 'Received a broken close frame containing invalid UTF-8.';
      Result.Reason := 'Invalid UTF-8 in Close frame';
    end;
  end;
end;

end.
