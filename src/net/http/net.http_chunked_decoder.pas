{ net.http_chunked_decoder - answers whose length nobody knew when they began. They come
  in pieces, each with its length in hexadecimal digits on a line before it, and the one
  with the length 0 is the last.

    5
    Hello
    0
    (an empty line)

  Ported from net/http/http_chunked_decoder.h and .cc, Chromium 150.0.7871.323, which
  come from Mozilla: Copyright 2001 Netscape Communications, by Darin Fisher, under the
  MPL 1.1, the GPL 2 or the LGPL 2.1, of which Chromium takes the last; Pascal version
  copyright (c) 2026 Andrew Christison. See licences/lgpl-2.1.txt. }
unit net.http_chunked_decoder;

{$mode delphi}{$H+}{$pointermath on}

interface

type
  THttpChunkedDecoder = record
  private
    { of the piece that is coming }
    FChunkRemaining: Int64;
    { a line of which only the beginning has come }
    FLine: RawByteString;
    { an empty line must come behind the piece }
    FTerminatorRemaining: Boolean;
    FReachedLastChunk, FReachedEof: Boolean;
    FBytesAfterEof: Int64;
    function ScanForChunkRemaining(P: PAnsiChar; Len: SizeInt): SizeInt;
  public
    procedure Init;
    { Takes the lengths out of Len bytes at P. What is left stands at P afterwards; the
      number of these bytes is given back, or a net error. }
    function FilterBuf(P: PAnsiChar; Len: SizeInt): SizeInt;
    property ReachedEof: Boolean read FReachedEof;
    { what does not belong to the answer any more }
    property BytesAfterEof: Int64 read FBytesAfterEof;
  end;

implementation

uses net.net_errors;

const
  kMaxLineLength = 16384;

procedure THttpChunkedDecoder.Init;
begin
  FChunkRemaining := 0;
  FLine := '';
  FTerminatorRemaining := False;
  FReachedLastChunk := False;
  FReachedEof := False;
  FBytesAfterEof := 0;
end;

function THttpChunkedDecoder.FilterBuf(P: PAnsiChar; Len: SizeInt): SizeInt;
var Num, Consumed: SizeInt;
begin
  Result := 0;
  while Len > 0 do
  begin
    if FChunkRemaining > 0 then
    begin
      Num := Len;
      if Num > FChunkRemaining then Num := FChunkRemaining;
      Dec(FChunkRemaining, Num);
      Inc(Result, Num);
      Inc(P, Num);
      Dec(Len, Num);
      if FChunkRemaining = 0 then FTerminatorRemaining := True;
      Continue;
    end;
    if FReachedEof then
    begin
      Inc(FBytesAfterEof, Len);
      Break;
    end;
    Consumed := ScanForChunkRemaining(P, Len);
    if Consumed < 0 then Exit(Consumed);
    Dec(Len, Consumed);
    { the data moves to where the line was }
    if Len > 0 then Move(P[Consumed], P^, Len);
  end;
end;

{ digits only, and no more than fit }
function ParseChunkSize(const S: RawByteString; out Size: Int64): Boolean;
var I, Last: SizeInt;
begin
  Size := 0;
  Last := Length(S);
  { some servers write spaces behind it, but nothing else is good }
  while (Last > 0) and (S[Last] = ' ') do Dec(Last);
  if Last = 0 then Exit(False);
  for I := 1 to Last do
  begin
    if Size shr 59 <> 0 then Exit(False);
    case S[I] of
      '0'..'9': Size := Size shl 4 or (Ord(S[I]) - Ord('0'));
      'a'..'f': Size := Size shl 4 or (Ord(S[I]) - Ord('a') + 10);
      'A'..'F': Size := Size shl 4 or (Ord(S[I]) - Ord('A') + 10);
    else
      Exit(False);
    end;
  end;
  Result := True;
end;

{ Reads one line, or as much of it as there is, and gives back how long that was. }
function THttpChunkedDecoder.ScanForChunkRemaining(P: PAnsiChar; Len: SizeInt): SizeInt;
var
  Lf, LineLen, Semicolon: SizeInt;
  Line: RawByteString;
begin
  Lf := IndexByte(P^, Len, 10);
  if Lf >= 0 then
  begin
    Result := Lf + 1;
    LineLen := Lf;
  end
  else
  begin
    Result := Len;
    LineLen := Len;
  end;
  if (LineLen > 0) and (P[LineLen - 1] = #13) then Dec(LineLen);
  if Length(FLine) + LineLen > kMaxLineLength then Exit(ERR_INVALID_CHUNKED_ENCODING);
  SetString(Line, P, LineLen);
  FLine := FLine + Line;
  if Lf < 0 then Exit;

  Line := FLine;
  FLine := '';
  if FReachedLastChunk then
  begin
    { headers may come here once more, which nobody looks at }
    if Line = '' then FReachedEof := True;
  end
  else if FTerminatorRemaining then
  begin
    if Line <> '' then Exit(ERR_INVALID_CHUNKED_ENCODING);
    FTerminatorRemaining := False;
  end
  else
  begin
    { behind a semicolon there may be more that nobody knows }
    Semicolon := Pos(RawByteString(';'), Line);
    if Semicolon > 0 then SetLength(Line, Semicolon - 1);
    if not ParseChunkSize(Line, FChunkRemaining) then Exit(ERR_INVALID_CHUNKED_ENCODING);
    if FChunkRemaining = 0 then FReachedLastChunk := True;
  end;
end;

end.
