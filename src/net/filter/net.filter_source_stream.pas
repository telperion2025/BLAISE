{ net.filter_source_stream - content that a server has packed for the way: gzip, deflate,
  br (Brotli) and zstd.
  Ported from net/filter/filter_source_stream.cc, gzip_source_stream.cc,
  brotli_source_stream.cc and zstd_source_stream.cc, Chromium 150.0.7871.323. Copyright
  2016 The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see LICENSE.

  A decoder takes what has come, in pieces of any size, and gives what can be said so far.
  A server may pack more than once: then the header Content-Encoding lists all, and the
  last one must be undone first. TContentDecoder does that.

  As in Chromium, content that ends too early is no error: what has come is shown.
  Neither is a wrong checksum at the end of gzip, since some servers send none.

  What is different here:
  - Data is given to the filters, instead of being asked for by them.
  - There are no dictionaries that a page and a server share. }
unit net.filter_source_stream;

{$mode delphi}{$H+}{$pointermath on}

interface

uses
  zlib.zutil, zlib.inflate, brotli.decode, zstd.decompress, net.http_response_headers;

type
  TSourceStreamType = (sstNone, sstGzip, sstDeflate, sstBrotli, sstZstd, sstUnknown);
  TSourceStreamTypes = array of TSourceStreamType;

  { undoes one way of packing }
  TFilterSourceStream = class
  public
    { Takes the next bytes and puts what they give behind Output. OK, or an error }
    function Filter(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt; virtual; abstract;
  end;

  TGzipSourceStream = class(TFilterSourceStream)
  private type
    { deflate may come with a header of zlib or without. That shows at the first bytes }
    TState = (gsSniffing, gsBody, gsRest);
  private
    FStream: z_stream;
    FState: TState;
    { what has been read while sniffing, to be read again without a header }
    FReplay: RawByteString;
  public
    constructor Create(IsDeflate: Boolean);
    destructor Destroy; override;
    function Filter(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt; override;
  end;

  TBrotliSourceStream = class(TFilterSourceStream)
  private
    FState: PBrotliDecoderState;
    FIsDone: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    function Filter(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt; override;
  end;

  TZstdSourceStream = class(TFilterSourceStream)
  private
    FDecoder: TZstdDecoder;
  public
    constructor Create;
    destructor Destroy; override;
    function Filter(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt; override;
  end;

  { all that a server has done, undone in the right order }
  TContentDecoder = class
  private
    FFilters: array of TFilterSourceStream;
    FError: LongInt;
  public
    constructor Create(const Types: TSourceStreamTypes);
    destructor Destroy; override;
    function Decode(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt;
    { nothing is packed }
    function IsIdentity: Boolean;
  end;

function ParseEncodingType(const Encoding: RawByteString): TSourceStreamType;
{ What Content-Encoding says, in the order in which it was done. Empty if there is something among it that we do not
  know: then the content stays as it is }
function GetContentEncodingTypes(const Headers: THttpResponseHeaders): TSourceStreamTypes;

implementation

uses
  net.net_errors, net.http_util;

const
  kBufferSize = 32 * 1024;
  { so many bytes are enough to know whether there is a header of zlib }
  kMaxZlibHeaderSniffBytes = 1000;

function ParseEncodingType(const Encoding: RawByteString): TSourceStreamType;
begin
  if Encoding = '' then
    Result := sstNone
  else if EqualsNoCase(Encoding, 'br') then
    Result := sstBrotli
  else if EqualsNoCase(Encoding, 'deflate') then
    Result := sstDeflate
  else if EqualsNoCase(Encoding, 'gzip') or EqualsNoCase(Encoding, 'x-gzip') then
    Result := sstGzip
  else if EqualsNoCase(Encoding, 'zstd') then
    Result := sstZstd
  else
    Result := sstUnknown;
end;

function GetContentEncodingTypes(const Headers: THttpResponseHeaders): TSourceStreamTypes;
var
  Iter: SizeInt;
  Value: RawByteString;
  Kind: TSourceStreamType;
begin
  Result := nil;
  Iter := 0;
  while Headers.EnumerateHeader(Iter, 'content-encoding', Value) do
  begin
    Kind := ParseEncodingType(Value);
    if Kind in [sstNone, sstUnknown] then
      Exit(nil);
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Kind;
  end;
end;

procedure Append(var Output: RawByteString; P: PByte; Len: SizeInt);
var
  Old: SizeInt;
begin
  if Len <= 0 then
    Exit;
  Old := Length(Output);
  SetLength(Output, Old + Len);
  Move(P^, Output[Old + 1], Len);
end;

{ --- gzip and deflate --- }

constructor TGzipSourceStream.Create(IsDeflate: Boolean);
begin
  inherited Create;
  FillChar(FStream, SizeOf(FStream), 0);
  if IsDeflate then
  begin
    inflateInit(@FStream);
    FState := gsSniffing;
  end
  else
  begin
    { with a header of gzip, but without looking at the checksum }
    inflateInit2(@FStream, 16 + 15);
    inflateValidate(@FStream, False);
    FState := gsBody;
  end;
end;

destructor TGzipSourceStream.Destroy;
begin
  inflateEnd(@FStream);
  inherited;
end;

function TGzipSourceStream.Filter(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt;
var
  Buffer: array[0..kBufferSize - 1] of Byte;
  Status: LongInt;
  Old: SizeInt;
  Again, Piece: RawByteString;
begin
  Result := OK;
  { some servers send more behind the end, which nobody wants }
  if FState = gsRest then
    Exit;
  Old := Length(Output);
  FStream.next_in := P;
  FStream.avail_in := Len;
  repeat
    FStream.next_out := @Buffer[0];
    FStream.avail_out := kBufferSize;
    Status := inflate(@FStream, Z_NO_FLUSH);
    if (Status <> Z_OK) and (Status <> Z_STREAM_END) and (Status <> Z_BUF_ERROR) then
    begin
      if FState <> gsSniffing then
        Exit(ERR_CONTENT_DECODING_FAILED);
      { there was no header: so everything once more }
      FState := gsBody;
      SetString(Piece, PAnsiChar(P), Len);
      Again := FReplay + Piece;
      FReplay := '';
      SetLength(Output, Old);
      inflateReset2(@FStream, -15);
      Exit(Filter(PByte(PAnsiChar(Again)), Length(Again), Output));
    end;
    Append(Output, @Buffer[0], kBufferSize - SizeInt(FStream.avail_out));
    if Status = Z_STREAM_END then
    begin
      FState := gsRest;
      FReplay := '';
      Exit;
    end;
  { a buffer that is not full means that nothing more is there }
  until (FStream.avail_out > 0) or (Status = Z_BUF_ERROR);
  if FState = gsSniffing then
    if (Length(Output) > Old) or (Length(FReplay) + Len >= kMaxZlibHeaderSniffBytes) then
    begin
      FState := gsBody;
      FReplay := '';
    end
    else
    begin
      SetString(Piece, PAnsiChar(P), Len);
      FReplay := FReplay + Piece;
    end;
end;

{ --- Brotli --- }

constructor TBrotliSourceStream.Create;
begin
  inherited;
  FState := BrotliDecoderCreateInstance(nil, nil, nil);
end;

destructor TBrotliSourceStream.Destroy;
begin
  BrotliDecoderDestroyInstance(FState);
  inherited;
end;

function TBrotliSourceStream.Filter(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt;
var
  Buffer: array[0..kBufferSize - 1] of Byte;
  Next: PByte;
  In_, Room: SizeUInt;
begin
  Result := OK;
  if FIsDone then
    Exit;
  In_ := Len;
  repeat
    Next := @Buffer[0];
    Room := kBufferSize;
    case BrotliDecoderDecompressStream(FState, @In_, @P, @Room, @Next, nil) of
      BROTLI_DECODER_RESULT_ERROR:
        Exit(ERR_CONTENT_DECODING_FAILED);
      BROTLI_DECODER_RESULT_SUCCESS:
        FIsDone := True;
      BROTLI_DECODER_RESULT_NEEDS_MORE_INPUT:
        begin
          Append(Output, @Buffer[0], kBufferSize - SizeInt(Room));
          Exit;
        end;
    end;
    Append(Output, @Buffer[0], kBufferSize - SizeInt(Room));
  until FIsDone;
end;

{ --- Zstandard --- }

constructor TZstdSourceStream.Create;
begin
  inherited;
  FDecoder := TZstdDecoder.Create;
end;

destructor TZstdSourceStream.Destroy;
begin
  FDecoder.Free;
  inherited;
end;

function TZstdSourceStream.Filter(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt;
begin
  if FDecoder.Write(P, Len, Output) then
    Result := OK
  else if FDecoder.Error = TZstdError.kWindowTooLarge then
    Result := ERR_ZSTD_WINDOW_SIZE_TOO_BIG
  else
    Result := ERR_CONTENT_DECODING_FAILED;
end;

{ --- several, one after the other --- }

constructor TContentDecoder.Create(const Types: TSourceStreamTypes);
var
  I: SizeInt;
  Filter: TFilterSourceStream;
begin
  inherited Create;
  for I := High(Types) downto 0 do
  begin
    case Types[I] of
      sstGzip:
        Filter := TGzipSourceStream.Create(False);
      sstDeflate:
        Filter := TGzipSourceStream.Create(True);
      sstBrotli:
        Filter := TBrotliSourceStream.Create;
      sstZstd:
        Filter := TZstdSourceStream.Create;
    else
      Continue;
    end;
    SetLength(FFilters, Length(FFilters) + 1);
    FFilters[High(FFilters)] := Filter;
  end;
end;

destructor TContentDecoder.Destroy;
var
  Filter: TFilterSourceStream;
begin
  for Filter in FFilters do
    Filter.Free;
  inherited;
end;

function TContentDecoder.IsIdentity: Boolean;
begin
  Result := FFilters = nil;
end;

function TContentDecoder.Decode(P: PByte; Len: SizeInt; var Output: RawByteString): LongInt;
var
  I: SizeInt;
  Before, After: RawByteString;
begin
  if FError <> OK then
    Exit(FError);
  if FFilters = nil then
  begin
    Append(Output, P, Len);
    Exit(OK);
  end;
  for I := 0 to High(FFilters) - 1 do
  begin
    After := '';
    FError := FFilters[I].Filter(P, Len, After);
    if FError <> OK then
      Exit(FError);
    Before := After;
    P := PByte(PAnsiChar(Before));
    Len := Length(Before);
  end;
  FError := FFilters[High(FFilters)].Filter(P, Len, Output);
  Result := FError;
end;

end.
