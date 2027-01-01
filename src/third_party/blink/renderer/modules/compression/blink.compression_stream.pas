{ blink.compression_stream - CompressionStream and DecompressionStream, with which scripts pack and unpack bytes piece
  by piece. After modules/compression/: compression_stream.cc, decompression_stream.cc, compression_format.cc,
  deflate_transformer.cc and inflate_transformer.cc of Blink, Chromium 150.0.7871.323. Copyright 2019 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.compression_stream;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

procedure RegisterCompressionStreams;

implementation

uses
  v8.isolate, v8.objects, zlib.deflate, zlib.inflate, zlib.zutil, blink.generic_transform_stream, blink.idl,
  blink.miscellaneous_operations, blink.v8_binding;

const
  { the largest window that there is, 32 KiB }
  kWindowBits = 15;
  { added to the bits of the window for the header of gzip }
  kUseGzip = 16;
  kBufferSize = 65536;

type
  { Both directions keep the state of zlib, and it is freed with the object, whether the stream has ended or not. }
  TZlibTransformer = class(TStreamTransformer)
  protected
    Stream: z_stream;
    { there will be no more }
    IsOver: Boolean;
    { Feeds these bytes into zlib and hands out what comes. IsLast: this was all. May throw. }
    procedure Feed(Controller: TStreamObject; const Data: RawByteString; IsLast: Boolean); virtual; abstract;
    procedure Release; virtual; abstract;
  public
    destructor Destroy; override;
    function Transform(Controller: TStreamObject; Chunk: TTagged): TTagged; override;
    function Flush(Controller: TStreamObject): TTagged; override;
  end;

  TDeflateTransformer = class(TZlibTransformer)
  protected
    procedure Feed(Controller: TStreamObject; const Data: RawByteString; IsLast: Boolean); override;
    procedure Release; override;
  public
    constructor Create(WindowBits: LongInt);
  end;

  TInflateTransformer = class(TZlibTransformer)
  private
    { the packed data says itself where it ends }
    FReachedEnd: Boolean;
  protected
    procedure Feed(Controller: TStreamObject; const Data: RawByteString; IsLast: Boolean); override;
    procedure Release; override;
  public
    constructor Create(WindowBits: LongInt);
  end;

destructor TZlibTransformer.Destroy;
begin
  if not IsOver then
    Release;
  inherited Destroy;
end;

function TZlibTransformer.Transform(Controller: TStreamObject; Chunk: TTagged): TTagged;
begin
  Feed(Controller, BytesOfChunk(Chunk), False);
  Result := ResolvedPromise;
end;

function TZlibTransformer.Flush(Controller: TStreamObject): TTagged;
begin
  Feed(Controller, '', True);
  IsOver := True;
  Release;
  Result := ResolvedPromise;
end;

{ --- packing --- }

{ Level 6 of 9 is what Chromium takes, and 8 the usual amount of memory. }
constructor TDeflateTransformer.Create(WindowBits: LongInt);
begin
  inherited Create;
  deflateInit2(@Stream, 6, Z_DEFLATED, WindowBits, 8, Z_DEFAULT_STRATEGY);
end;

procedure TDeflateTransformer.Release;
begin
  deflateEnd(@Stream);
end;

procedure TDeflateTransformer.Feed(Controller: TStreamObject; const Data: RawByteString; IsLast: Boolean);
const
  kFlush: array[Boolean] of LongInt = (Z_NO_FLUSH, Z_FINISH);
var
  Output: RawByteString;
  Pieces: array of RawByteString;
  I: LongInt;
begin
  Stream.next_in := PByte(PAnsiChar(Data));
  Stream.avail_in := Length(Data);
  Pieces := nil;
  { As long as the room is not enough, there is more. }
  repeat
    SetLength(Output, kBufferSize);
    Stream.next_out := @Output[1];
    Stream.avail_out := kBufferSize;
    deflate(@Stream, kFlush[IsLast]);
    SetLength(Output, kBufferSize - Stream.avail_out);
    Insert(Output, Pieces, MaxInt);
  until Stream.avail_out <> 0;
  { Only now: a function of the script could be called by this. }
  for I := 0 to High(Pieces) do
    EnqueueBytes(Controller, Pieces[I]);
end;

{ --- unpacking --- }

constructor TInflateTransformer.Create(WindowBits: LongInt);
begin
  inherited Create;
  inflateInit2(@Stream, WindowBits);
end;

procedure TInflateTransformer.Release;
begin
  inflateEnd(@Stream);
end;

procedure TInflateTransformer.Feed(Controller: TStreamObject; const Data: RawByteString; IsLast: Boolean);
const
  kFlush: array[Boolean] of LongInt = (Z_NO_FLUSH, Z_FINISH);
var
  Output: RawByteString;
  Pieces: array of RawByteString;
  Message: UnicodeString;
  I, Error: LongInt;
begin
  if FReachedEnd and (Data <> '') then
    Throw(NewTypeError('Junk found after end of compressed data.'));
  Stream.next_in := PByte(PAnsiChar(Data));
  Stream.avail_in := Length(Data);
  Pieces := nil;
  Message := '';
  if not FReachedEnd then
    repeat
      SetLength(Output, kBufferSize);
      Stream.next_out := @Output[1];
      Stream.avail_out := kBufferSize;
      Error := inflate(@Stream, kFlush[IsLast]);
      { That there is nothing to do is no error: more may come. }
      if (Error <> Z_OK) and (Error <> Z_STREAM_END) and (Error <> Z_BUF_ERROR) then
      begin
        Message := 'The compressed data was not valid.';
        if (Error = Z_DATA_ERROR) and (Stream.msg <> nil) then
          Message := 'The compressed data was not valid: ' + UnicodeString(Stream.msg) + '.';
        Break;
      end;
      SetLength(Output, kBufferSize - Stream.avail_out);
      Insert(Output, Pieces, MaxInt);
      if Error = Z_STREAM_END then
      begin
        FReachedEnd := True;
        if Stream.avail_in > 0 then
          Message := 'Junk found after end of compressed data.';
        Break;
      end;
    until Stream.avail_out <> 0;
  { What was good is handed out in any case, before the error. }
  for I := 0 to High(Pieces) do
    EnqueueBytes(Controller, Pieces[I]);
  if (Message = '') and IsLast and not FReachedEnd then
    Message := 'Compressed input was truncated.';
  if Message <> '' then
    Throw(NewTypeError(Message));
end;

{ --- for scripts --- }

{ How zlib is told the format that a script has named. 0 is an error, and the script gets it. }
function WindowBitsFor(C: TCall): LongInt;
begin
  if C.Text(0) = 'gzip' then
    Exit(kWindowBits + kUseGzip);
  if C.Text(0) = 'deflate' then
    Exit(kWindowBits);
  { without any header }
  if C.Text(0) = 'deflate-raw' then
    Exit(-kWindowBits);
  C.ThrowType('Unsupported compression format: ''' + C.Text(0) + '''');
  Result := 0;
end;

procedure NewCompression(C: TCall);
var
  Bits: LongInt;
begin
  Bits := WindowBitsFor(C);
  if Bits <> 0 then
    C.Return(TGenericTransformStream.Create(C, TDeflateTransformer.Create(Bits)));
end;

procedure NewDecompression(C: TCall);
var
  Bits: LongInt;
begin
  Bits := WindowBitsFor(C);
  if Bits <> 0 then
    C.Return(TGenericTransformStream.Create(C, TInflateTransformer.Create(Bits)));
end;

procedure RegisterCompressionStreams;
begin
  Method(CompressionStream_constructor, NewCompression);
  RegisterEnds(CompressionStream_readable, CompressionStream_writable);
  Method(DecompressionStream_constructor, NewDecompression);
  RegisterEnds(DecompressionStream_readable, DecompressionStream_writable);
end;

end.
