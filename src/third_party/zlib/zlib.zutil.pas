{ zlib.zutil - what all of zlib has in common: the stream, the numbers it
  returns, and the two checksums. Ported from third_party/zlib/zlib.h, zutil.h,
  zutil.c, adler32.c and crc32.c, Chromium 150.0.7871.323, which has zlib
  1.3.2. Copyright (C) 1995-2026 Jean-loup Gailly, Mark Adler; Pascal version
  copyright (c) 2026 Andrew Christison. zlib licence, see licences/zlib.txt. This
  is an altered version, and not the original software.

  What is different here, in all units of zlib:
  - The names are the original's, small letters and all, so that its manual,
    the comments in zlib.h, holds.
  - Lengths of memory are SizeInt, and the totals have 64 bits everywhere.
  - No version and size of the stream are asked for: there is one zlib only.
  - CRC-32 takes 8 bytes at a time by 8 tables, not 5 times 8 by 13. What
    Chromium has for certain processors is left out; so is reading and writing
    of .gz files (gz*.c), and inflateBack, which nothing calls. }
unit zlib.zutil;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}

interface

const
  ZLIB_VERSION = '1.3.2.1-motley';

  { how much of what is ready must come out }
  Z_NO_FLUSH = 0;
  Z_PARTIAL_FLUSH = 1;
  Z_SYNC_FLUSH = 2;
  Z_FULL_FLUSH = 3;
  Z_FINISH = 4;
  Z_BLOCK = 5;
  Z_TREES = 6;

  { what the functions return: below 0 it is an error }
  Z_OK = 0;
  Z_STREAM_END = 1;
  Z_NEED_DICT = 2;
  Z_ERRNO = -1;
  Z_STREAM_ERROR = -2;
  Z_DATA_ERROR = -3;
  Z_MEM_ERROR = -4;
  Z_BUF_ERROR = -5;
  Z_VERSION_ERROR = -6;

  { levels }
  Z_NO_COMPRESSION = 0;
  Z_BEST_SPEED = 1;
  Z_BEST_COMPRESSION = 9;
  Z_DEFAULT_COMPRESSION = -1;

  { strategies }
  Z_FILTERED = 1;
  Z_HUFFMAN_ONLY = 2;
  Z_RLE = 3;
  Z_FIXED = 4;
  Z_DEFAULT_STRATEGY = 0;

  { data_type }
  Z_BINARY = 0;
  Z_TEXT = 1;
  Z_UNKNOWN = 2;

  { the only method }
  Z_DEFLATED = 8;

  { the largest window, how much memory it may take, and what it takes if nobody
    says }
  MAX_WBITS = 15;
  MAX_MEM_LEVEL = 9;
  DEF_MEM_LEVEL = 8;
  PRESET_DICT = $20;

type
  { nil when there is no memory }
  alloc_func = function(opaque: Pointer; items, size: LongWord): Pointer;
  free_func = procedure(opaque, address: Pointer);

  z_stream = record
    next_in: PByte;
    avail_in: LongWord;
    total_in: QWord;
    next_out: PByte;
    avail_out: LongWord;
    total_out: QWord;
    { why, after an error; or nil }
    msg: PAnsiChar;
    state: Pointer;
    { nil for GetMem and FreeMem }
    zalloc: alloc_func;
    zfree: free_func;
    opaque: Pointer;
    { a guess, when compressing; see inflate for the other way }
    data_type: LongInt;
    { Adler-32 or CRC-32 of what is not compressed }
    adler: LongWord;
    class operator Initialize(var A: z_stream);
  end;
  z_streamp = ^z_stream;

  { what is in front in a gzip file }
  gz_header = record
    { is it text? When was it written, and on which system? }
    text: LongInt;
    time: LongWord;
    xflags: LongInt;
    os: LongInt;
    { nil if there is none }
    extra: PByte;
    extra_len: LongWord;
    extra_max: LongWord;
    { these two end with a 0 }
    name: PByte;
    name_max: LongWord;
    comment: PByte;
    comm_max: LongWord;
    { is there a checksum of the header, and has all of it been read? }
    hcrc: LongInt;
    done: LongInt;
  end;
  gz_headerp = ^gz_header;

{ Both go on with a sum. With buf nil, what it begins with }
function adler32(adler: LongWord; buf: PByte; len: SizeInt): LongWord;
function crc32(crc: LongWord; buf: PByte; len: SizeInt): LongWord;
{ the sum of two pieces, of which the second has len2 bytes, by their sums }
function adler32_combine(adler1, adler2: LongWord; len2: Int64): LongWord;
function crc32_combine(crc1, crc2: LongWord; len2: Int64): LongWord;
{ the same for many second ones of one length: op := crc32_combine_gen(len2) }
function crc32_combine_gen(len2: Int64): LongWord;
function crc32_combine_op(crc1, crc2, op: LongWord): LongWord;

{ ---- for the other units ---- }

function ZALLOC(strm: z_streamp; items, size: LongWord): Pointer; inline;
procedure ZFREE(strm: z_streamp; address: Pointer); inline;
{ sets them, where they are nil }
procedure z_default_memory(strm: z_streamp);
function ERR_MSG(err: LongInt): PAnsiChar;

implementation

const
  { the biggest prime below 65536 }
  BASE = 65521;
  { so many bytes can be added up before 32 bits are too few }
  NMAX = 5552;
  { of CRC-32, the bits in reverse order }
  POLY = $EDB88320;

var
  { crc_table[K] is for a byte that K others come after }
  crc_table: array[0..7, Byte] of LongWord;
  { x to the 2 to the N, modulo the polynomial }
  x2n_table: array[0..31] of LongWord;

class operator z_stream.Initialize(var A: z_stream);
begin
  { a new stream has nothing in it }
  FillChar(A, SizeOf(A), 0);
end;

function adler32(adler: LongWord; buf: PByte; len: SizeInt): LongWord;
var
  sum1, sum2: LongWord;
  stop: PByte;
begin
  if buf = nil then Exit(1);
  { the sum of the bytes, and the sum of those sums }
  sum1 := adler and $FFFF;
  sum2 := adler shr 16;
  while len > 0 do
  begin
    { as much as is safe before the remainder is taken }
    if len > NMAX then stop := buf + NMAX else stop := buf + len;
    Dec(len, stop - buf);
    { eight bytes at a time }
    while stop - buf >= 8 do
    begin
      Inc(sum1, buf[0]); Inc(sum2, sum1);
      Inc(sum1, buf[1]); Inc(sum2, sum1);
      Inc(sum1, buf[2]); Inc(sum2, sum1);
      Inc(sum1, buf[3]); Inc(sum2, sum1);
      Inc(sum1, buf[4]); Inc(sum2, sum1);
      Inc(sum1, buf[5]); Inc(sum2, sum1);
      Inc(sum1, buf[6]); Inc(sum2, sum1);
      Inc(sum1, buf[7]); Inc(sum2, sum1);
      Inc(buf, 8);
    end;
    while buf < stop do
    begin
      Inc(sum1, buf^);
      Inc(sum2, sum1);
      Inc(buf);
    end;
    { only the remainders are kept }
    sum1 := sum1 mod BASE;
    sum2 := sum2 mod BASE;
  end;
  Result := sum1 or (sum2 shl 16);
end;

function adler32_combine(adler1, adler2: LongWord; len2: Int64): LongWord;
var rem, sum1, sum2: QWord;
begin
  { what cannot be the sum of anything }
  if len2 < 0 then Exit($FFFFFFFF);
  rem := len2 mod BASE;
  sum1 := adler1 and $FFFF;
  { each byte of the first piece counts once more for each byte of the second }
  sum2 := rem * sum1 mod BASE;
  sum1 := (sum1 + (adler2 and $FFFF) + BASE - 1) mod BASE;
  sum2 := (sum2 + (adler1 shr 16) + (adler2 shr 16) + BASE - rem) mod BASE;
  Result := sum1 or (sum2 shl 16);
end;

function crc32(crc: LongWord; buf: PByte; len: SizeInt): LongWord;
var a, b: LongWord;
begin
  if buf = nil then Exit(0);
  crc := not crc;
  { byte by byte, until the address can be divided by 8 }
  while (len > 0) and (PtrUInt(buf) and 7 <> 0) do
  begin
    crc := (crc shr 8) xor crc_table[0, Byte(crc xor buf^)];
    Inc(buf);
    Dec(len);
  end;
  while len >= 8 do
  begin
    { each of the eight bytes has a table of its own }
    a := LEtoN(PLongWord(buf)[0]) xor crc;
    b := LEtoN(PLongWord(buf)[1]);
    crc := crc_table[7, Byte(a)] xor crc_table[6, Byte(a shr 8)] xor crc_table[5, Byte(a shr 16)] xor
      crc_table[4, a shr 24] xor crc_table[3, Byte(b)] xor crc_table[2, Byte(b shr 8)] xor
      crc_table[1, Byte(b shr 16)] xor crc_table[0, b shr 24];
    Inc(buf, 8);
    Dec(len, 8);
  end;
  { those that are left }
  while len > 0 do
  begin
    crc := (crc shr 8) xor crc_table[0, Byte(crc xor buf^)];
    Inc(buf);
    Dec(len);
  end;
  Result := not crc;
end;

{ a times b modulo the polynomial, where the highest bit stands for x to the 0 }
function multmodp(a, b: LongWord): LongWord;
var m, p: LongWord;
begin
  m := LongWord(1) shl 31;
  p := 0;
  repeat
    { for each bit of a, b as far shifted as the bit says }
    if a and m <> 0 then
    begin
      p := p xor b;
      if a and (m - 1) = 0 then Break;
    end;
    m := m shr 1;
    { one place further, and the remainder of that }
    if b and 1 <> 0 then b := (b shr 1) xor POLY else b := b shr 1;
  until False;
  Result := p;
end;

function crc32_combine_gen(len2: Int64): LongWord;
var K: LongInt;
begin
  if len2 < 0 then Exit(0);
  { x to the len2 times 8, that is len2 times 2 to the 3 }
  Result := LongWord(1) shl 31;
  K := 3;
  while len2 <> 0 do
  begin
    { the powers that the bits of len2 stand for }
    if Odd(len2) then Result := multmodp(x2n_table[K and 31], Result);
    len2 := len2 shr 1;
    Inc(K);
  end;
end;

function crc32_combine_op(crc1, crc2, op: LongWord): LongWord;
begin
  if op = 0 then Exit(0);
  Result := multmodp(op, crc1) xor crc2;
end;

function crc32_combine(crc1, crc2: LongWord; len2: Int64): LongWord;
begin
  Result := crc32_combine_op(crc1, crc2, crc32_combine_gen(len2));
end;

procedure MakeCrcTables;
var
  I, K: LongInt;
  C: LongWord;
begin
  for I := 0 to 255 do
  begin
    { one bit after the other }
    C := I;
    for K := 1 to 8 do
      if Odd(C) then C := (C shr 1) xor POLY else C := C shr 1;
    crc_table[0, I] := C;
  end;
  for K := 1 to 7 do
    for I := 0 to 255 do
    begin
      { the same with one more byte of 0 behind it }
      C := crc_table[K - 1, I];
      crc_table[K, I] := (C shr 8) xor crc_table[0, Byte(C)];
    end;
  { x to the 1, and each one the square of the one before }
  C := LongWord(1) shl 30;
  x2n_table[0] := C;
  for I := 1 to 31 do
  begin
    C := multmodp(C, C);
    x2n_table[I] := C;
  end;
end;

function zcalloc(opaque: Pointer; items, size: LongWord): Pointer;
begin
  { as many bytes as all of them take }
  Result := GetMem(SizeInt(items) * SizeInt(size));
end;

procedure zcfree(opaque, address: Pointer);
begin
  FreeMem(address);
end;

function ZALLOC(strm: z_streamp; items, size: LongWord): Pointer;
begin
  Result := strm^.zalloc(strm^.opaque, items, size);
end;

procedure ZFREE(strm: z_streamp; address: Pointer);
begin
  if address <> nil then strm^.zfree(strm^.opaque, address);
end;

procedure z_default_memory(strm: z_streamp);
begin
  { only where the caller has nothing of its own }
  if not Assigned(strm^.zalloc) then
  begin
    strm^.zalloc := zcalloc;
    strm^.opaque := nil;
  end;
  if not Assigned(strm^.zfree) then strm^.zfree := zcfree;
end;

function ERR_MSG(err: LongInt): PAnsiChar;
const
  z_errmsg: array[-6..2] of PAnsiChar = ('incompatible version', 'buffer error', 'insufficient memory', 'data error',
    'stream error', 'file error', '', 'stream end', 'need dictionary');
begin
  { a number that is none of them has no text }
  if (err < -6) or (err > 2) then Result := '' else Result := z_errmsg[err];
end;

initialization
  MakeCrcTables;
end.
