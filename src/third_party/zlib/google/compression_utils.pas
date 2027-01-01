{ compression_utils - gzip, from one text to another. Ported from
  third_party/zlib/google/compression_utils.h and .cc, Chromium 150.0.7871.323.
  Copyright 2014 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
unit compression_utils;

{$mode delphi}{$H+}

interface

uses base.containers.span, compression_utils_portable;

{ All return False if it did not work. Input and Output may be the same text }
function GzipCompress(const Input: TByteSpan; OutputBuffer: PByte; OutputBufferSize: SizeInt;
  out CompressedSize: SizeInt; MallocFn: TMallocFn; FreeFn: TFreeFn): Boolean; overload;
function GzipCompress(const Input: TByteSpan; var Output: RawByteString): Boolean; overload;
function GzipCompress(const Input: RawByteString; var Output: RawByteString): Boolean; overload;

{ This takes as much memory as the end of Input says, up to 4 GB. So look at
  GetUncompressedSize first if it is somebody else's }
function GzipUncompress(const Input: TByteSpan; var Output: RawByteString): Boolean; overload;
function GzipUncompress(const Input: RawByteString; var Output: RawByteString): Boolean; overload;
{ Output must have room enough }
function GzipUncompress(const Input, Output: TByteSpan): Boolean; overload;

{ what the end says }
function GetUncompressedSize(const CompressedData: TByteSpan): LongWord; overload;
function GetUncompressedSize(const CompressedData: RawByteString): LongWord; overload;

implementation

uses zlib.zutil;

function GzipCompress(const Input: TByteSpan; OutputBuffer: PByte; OutputBufferSize: SizeInt;
  out CompressedSize: SizeInt; MallocFn: TMallocFn; FreeFn: TFreeFn): Boolean;
begin
  CompressedSize := OutputBufferSize;
  Result := GzipCompressHelper(OutputBuffer, CompressedSize, Input.Data, Input.Len, MallocFn, FreeFn) = Z_OK;
  if not Result then CompressedSize := 0;
end;

function GzipCompress(const Input: TByteSpan; var Output: RawByteString): Boolean;
var
  Compressed: RawByteString;
  Size: SizeInt;
begin
  { as much as it could take, and then only what it took }
  Size := GzipExpectedCompressedSize(Input.Len);
  Compressed := '';
  SetLength(Compressed, Size);
  Result := GzipCompressHelper(PByte(Compressed), Size, Input.Data, Input.Len, nil, nil) = Z_OK;
  if not Result then Exit;
  SetLength(Compressed, Size);
  { the end of what came must say how long the text was }
  Assert(GetUncompressedSize(Compressed) = LongWord(Input.Len));
  Output := Compressed;
end;

function GzipCompress(const Input: RawByteString; var Output: RawByteString): Boolean;
begin
  Result := GzipCompress(AsByteSpan(Input), Output);
end;

function GzipUncompress(const Input: TByteSpan; var Output: RawByteString): Boolean;
var
  Uncompressed: RawByteString;
  Size: SizeInt;
begin
  { on a small computer some lengths are impossible }
  {$ifdef CPU32}
  if GetUncompressedSize(Input) > High(SizeInt) div 2 then Exit(False);
  {$endif}
  Size := GetUncompressedSize(Input);
  Uncompressed := '';
  SetLength(Uncompressed, Size);
  Result := GzipUncompressHelper(PByte(PAnsiChar(Uncompressed)), Size, Input.Data, Input.Len) = Z_OK;
  if Result then Output := Uncompressed;
end;

function GzipUncompress(const Input: RawByteString; var Output: RawByteString): Boolean;
begin
  Result := GzipUncompress(AsByteSpan(Input), Output);
end;

function GzipUncompress(const Input, Output: TByteSpan): Boolean;
var Size: SizeInt;
begin
  { it says itself how much room it needs }
  if GetUncompressedSize(Input) > Output.Len then Exit(False);
  Size := GetUncompressedSize(Input);
  Result := GzipUncompressHelper(Output.Data, Size, Input.Data, Input.Len) = Z_OK;
end;

function GetUncompressedSize(const CompressedData: TByteSpan): LongWord;
begin
  Result := GetGzipUncompressedSize(CompressedData.Data, CompressedData.Len);
end;

function GetUncompressedSize(const CompressedData: RawByteString): LongWord;
begin
  Result := GetUncompressedSize(AsByteSpan(CompressedData));
end;

end.
