{ compression_utils_portable - gzip, zlib or no header, all at once. Ported
  from third_party/zlib/google/compression_utils_portable.h and .cc, Chromium
  150.0.7871.323. Copyright 2019 The Chromium Authors; Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here: in CompressHelper more than 4 GB is refused; the
  original cuts it off without a word. }
unit compression_utils_portable;

{$mode delphi}{$H+}{$scopedenums on}

interface

type
  TWrapperType = (ZLIB, GZIP, ZRAW);
  TMallocFn = function(Size: SizeUInt): Pointer;
  TFreeFn = procedure(P: Pointer);

{ so much room is enough for so many bytes }
function GzipExpectedCompressedSize(InputSize: SizeInt): SizeInt;
{ What the end says, which need not be true; 0 if there is no end }
function GetGzipUncompressedSize(CompressedData: PByte; Length: SizeInt): LongWord;
{ These return what zlib does. DestLength is how much room there is, and then
  how much came. MallocFn and FreeFn may be nil }
function GzipCompressHelper(Dest: PByte; var DestLength: SizeInt; Source: PByte; SourceLength: SizeInt;
  MallocFn: TMallocFn; FreeFn: TFreeFn): LongInt;
function CompressHelper(WrapperType: TWrapperType; Dest: PByte; var DestLength: SizeInt; Source: PByte;
  SourceLength: SizeInt; CompressionLevel: LongInt; MallocFn: TMallocFn; FreeFn: TFreeFn): LongInt;
function GzipUncompressHelper(Dest: PByte; var DestLength: SizeInt; Source: PByte; SourceLength: SizeInt): LongInt;
function UncompressHelper(WrapperType: TWrapperType; Dest: PByte; var DestLength: SizeInt; Source: PByte;
  SourceLength: SizeInt): LongInt;

implementation

uses zlib.zutil, zlib.deflate, zlib.inflate;

const
  { gzip's header and end, less zlib's, with some to spare }
  kGzipZlibHeaderDifferenceBytes = 16;
  kZlibMemoryLevel = 8;
  { what inflateInit2 and deflateInit2 want for each }
  kWindowBits: array[TWrapperType] of LongInt = (MAX_WBITS, MAX_WBITS + 16, -MAX_WBITS);

type
  TMallocFreeFunctions = record
    MallocFn: TMallocFn;
    FreeFn: TFreeFn;
  end;
  PMallocFreeFunctions = ^TMallocFreeFunctions;

function GzipExpectedCompressedSize(InputSize: SizeInt): SizeInt;
begin
  Result := kGzipZlibHeaderDifferenceBytes + compressBound(InputSize);
end;

function GetGzipUncompressedSize(CompressedData: PByte; Length: SizeInt): LongWord;
begin
  { too short to have an end }
  if Length < SizeOf(Result) then Exit(0);
  { the last four bytes }
  Result := LEtoN(unaligned(PLongWord(CompressedData + Length - SizeOf(Result))^));
end;

function CallMalloc(Opaque: Pointer; Items, Size: LongWord): Pointer;
begin
  { the caller's functions know nothing of how many things there are }
  Result := PMallocFreeFunctions(Opaque)^.MallocFn(SizeUInt(Items) * Size);
end;

procedure CallFree(Opaque, Address: Pointer);
begin
  PMallocFreeFunctions(Opaque)^.FreeFn(Address);
end;

function CompressHelper(WrapperType: TWrapperType; Dest: PByte; var DestLength: SizeInt; Source: PByte;
  SourceLength: SizeInt; CompressionLevel: LongInt; MallocFn: TMallocFn; FreeFn: TFreeFn): LongInt;
var
  Stream: z_stream;
  MallocFree: TMallocFreeFunctions;
  Header: gz_header;
begin
  { a level that does not exist becomes the usual one }
  if (CompressionLevel < 0) or (CompressionLevel > 9) then CompressionLevel := Z_DEFAULT_COMPRESSION;
  { zlib counts with 32 bits }
  if (SourceLength < 0) or (SourceLength > High(LongWord)) or (DestLength < 0) or (DestLength > High(LongWord)) then
    Exit(Z_BUF_ERROR);
  Stream.next_in := Source;
  Stream.avail_in := SourceLength;
  Stream.next_out := Dest;
  Stream.avail_out := DestLength;
  { both functions, or none }
  if Assigned(MallocFn) then
  begin
    if not Assigned(FreeFn) then Exit(Z_BUF_ERROR);
    MallocFree.MallocFn := MallocFn;
    MallocFree.FreeFn := FreeFn;
    Stream.zalloc := CallMalloc;
    Stream.zfree := CallFree;
    Stream.opaque := @MallocFree;
  end;
  Result := deflateInit2(@Stream, CompressionLevel, Z_DEFLATED, kWindowBits[WrapperType], kZlibMemoryLevel,
    Z_DEFAULT_STRATEGY);
  if Result <> Z_OK then Exit;
  if WrapperType = TWrapperType.GZIP then
  begin
    { one without a system, so that it is the same everywhere }
    FillChar(Header, SizeOf(Header), 0);
    deflateSetHeader(@Stream, @Header);
  end;
  { all in one step }
  Result := deflate(@Stream, Z_FINISH);
  { there was not enough room }
  if Result <> Z_STREAM_END then
  begin
    deflateEnd(@Stream);
    if Result = Z_OK then Result := Z_BUF_ERROR;
    Exit;
  end;
  { how much came }
  DestLength := Stream.total_out;
  Result := deflateEnd(@Stream);
end;

function GzipCompressHelper(Dest: PByte; var DestLength: SizeInt; Source: PByte; SourceLength: SizeInt;
  MallocFn: TMallocFn; FreeFn: TFreeFn): LongInt;
begin
  Result := CompressHelper(TWrapperType.GZIP, Dest, DestLength, Source, SourceLength, Z_DEFAULT_COMPRESSION, MallocFn,
    FreeFn);
end;

function UncompressHelper(WrapperType: TWrapperType; Dest: PByte; var DestLength: SizeInt; Source: PByte;
  SourceLength: SizeInt): LongInt;
var Stream: z_stream;
begin
  if (SourceLength < 0) or (SourceLength > High(LongWord)) or (DestLength < 0) or (DestLength > High(LongWord)) then
    Exit(Z_BUF_ERROR);
  Stream.next_in := Source;
  Stream.avail_in := SourceLength;
  Stream.next_out := Dest;
  Stream.avail_out := DestLength;
  Result := inflateInit2(@Stream, kWindowBits[WrapperType]);
  if Result <> Z_OK then Exit;
  { all in one step }
  Result := inflate(@Stream, Z_FINISH);
  if Result <> Z_STREAM_END then
  begin
    inflateEnd(@Stream);
    { the text ended too early, or it needs a dictionary nobody has }
    if (Result = Z_NEED_DICT) or ((Result = Z_BUF_ERROR) and (Stream.avail_in = 0)) then Result := Z_DATA_ERROR;
    Exit;
  end;
  DestLength := Stream.total_out;
  Result := inflateEnd(@Stream);
end;

function GzipUncompressHelper(Dest: PByte; var DestLength: SizeInt; Source: PByte; SourceLength: SizeInt): LongInt;
begin
  Result := UncompressHelper(TWrapperType.GZIP, Dest, DestLength, Source, SourceLength);
end;

end.
