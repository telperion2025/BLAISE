{ infcover - goes to every corner of inflate, for utils_unittest. Ported from
  third_party/zlib/contrib/tests/infcover.cc, Chromium 150.0.7871.323.
  Copyright (C) 2011, 2016 Mark Adler; Pascal version copyright (c) 2026
  Andrew Christison. zlib licence, see licences/zlib.txt. This is an altered
  version, and not the original software.

  What is different here:
  - cover_back, and the second half of try, are left out, as inflateBack is.
  - Memory that is not freed, or freed twice, is a failure. The original only
    writes it down. }
unit infcover;

{$mode delphi}{$H+}

interface

procedure cover_support;
procedure cover_wrap;
procedure cover_inflate;
procedure cover_fast;
procedure cover_CVE_2022_37434;

implementation

uses SysUtils, zlib.zutil, zlib.inflate, blaise.testing;

type
  { memory that keeps count, and may be made to run out }
  Pmem_item = ^mem_item;
  mem_item = record
    ptr: Pointer;
    size: SizeInt;
    next: Pmem_item;
  end;
  mem_zone = record
    first: Pmem_item;
    total: SizeInt;
    { 0 for none }
    limit: SizeInt;
    { given back, but never taken }
    rogue: LongInt;
  end;
  Pmem_zone = ^mem_zone;

{ takes memory, unless the limit is reached }
function mem_alloc(mem: Pointer; count, size: LongWord): Pointer;
var
  zone: Pmem_zone;
  item: Pmem_item;
  len: SizeInt;
begin
  zone := mem;
  len := SizeInt(count) * size;
  { it has run out }
  if (zone = nil) or ((zone^.limit <> 0) and (zone^.total + len > zone^.limit)) then Exit(nil);
  Result := GetMem(len);
  { so that it shows if somebody takes it for 0 }
  FillChar(Result^, len, $A5);
  New(item);
  { each piece is written down }
  item^.ptr := Result;
  item^.size := len;
  item^.next := zone^.first;
  zone^.first := item;
  Inc(zone^.total, len);
end;

{ gives memory back, which must have been taken here }
procedure mem_free(mem, ptr: Pointer);
var
  zone: Pmem_zone;
  item: Pmem_item;
  link: ^Pmem_item;
begin
  zone := mem;
  link := @zone^.first;
  { looks for it in the list }
  while (link^ <> nil) and (link^^.ptr <> ptr) do link := @link^^.next;
  item := link^;
  if item = nil then
  begin
    Inc(zone^.rogue);
    Exit;
  end;
  link^ := item^.next;
  Dec(zone^.total, item^.size);
  Dispose(item);
  FreeMem(ptr);
end;

{ a stream that takes its memory here }
procedure mem_setup(out strm: z_stream);
var zone: Pmem_zone;
begin
  FillChar(strm, SizeOf(strm), 0);
  New(zone);
  FillChar(zone^, SizeOf(zone^), 0);
  strm.opaque := zone;
  strm.zalloc := mem_alloc;
  strm.zfree := mem_free;
end;

{ 0 takes the limit away }
procedure mem_limit(var strm: z_stream; limit: SizeInt);
begin
  Pmem_zone(strm.opaque)^.limit := limit;
end;

{ all must have been given back }
procedure mem_done(var strm: z_stream; const prefix: string);
var
  zone: Pmem_zone;
  item: Pmem_item;
begin
  zone := strm.opaque;
  { this is the test }
  EXPECT_EQ(0, zone^.total, prefix + ': bytes that were not freed');
  EXPECT_EQ(0, zone^.rogue, prefix + ': freed, but not allocated');
  while zone^.first <> nil do
  begin
    item := zone^.first;
    zone^.first := item^.next;
    FreeMem(item^.ptr);
    Dispose(item);
  end;
  Dispose(zone);
  FillChar(strm, SizeOf(strm), 0);
end;

{ '63 0 1f' is three bytes }
function h2b(const hex: string): RawByteString;
var
  Part: string;
  Parts: TStringArray;
begin
  Result := '';
  Parts := hex.Split([' ']);
  for Part in Parts do
    if Part <> '' then Result := Result + AnsiChar(StrToInt('$' + Part));
end;

{ Goes through hex with step bytes at a time, 0 for all, and room for len
  bytes. err is what must come from the first call, 9 for anything }
procedure inf(const hex, what: string; step: LongWord; win: LongInt; len: LongWord; err: LongInt);
var
  ret: LongInt;
  have: LongWord;
  in_: RawByteString;
  out_: PByte;
  strm, copy: z_stream;
  head: gz_header;
begin
  mem_setup(strm);
  { some tests are about a wrong size, which is found here }
  ret := inflateInit2(@strm, win);
  if ret <> Z_OK then
  begin
    mem_done(strm, what);
    Exit;
  end;
  { exactly as much as it may use: memory checkers find the rest }
  out_ := GetMem(len + 1);
  { with a header of gzip, whose texts are wanted too }
  if win = 47 then
  begin
    FillChar(head, SizeOf(head), 0);
    head.extra := out_;
    head.extra_max := len;
    head.name := out_;
    head.name_max := len;
    head.comment := out_;
    head.comm_max := len;
    EXPECT_EQ(Z_OK, inflateGetHeader(@strm, @head), what);
  end;
  in_ := h2b(hex);
  have := Length(in_);
  if (step = 0) or (step > have) then step := have;
  strm.avail_in := step;
  Dec(have, step);
  strm.next_in := PByte(PAnsiChar(in_));
  repeat
    strm.avail_out := len;
    strm.next_out := out_;
    { one byte behind the end, which must stay as it is }
    out_[len] := $5A;
    ret := inflate(@strm, Z_NO_FLUSH);
    EXPECT_EQ($5A, out_[len], what + ': wrote too far');
    if err <> 9 then EXPECT_EQ(err, ret, what);
    if (ret <> Z_OK) and (ret <> Z_BUF_ERROR) and (ret <> Z_NEED_DICT) then Break;
    { it asks for a dictionary: a wrong one, one without memory for it, and at
      last a good one }
    if ret = Z_NEED_DICT then
    begin
      EXPECT_EQ(Z_DATA_ERROR, inflateSetDictionary(@strm, PByte(PAnsiChar(in_)), 1), what);
      mem_limit(strm, 1);
      EXPECT_EQ(Z_MEM_ERROR, inflateSetDictionary(@strm, out_, 0), what);
      mem_limit(strm, 0);
      Pinflate_state(strm.state)^.mode := inflate_mode.DICT;
      EXPECT_EQ(Z_OK, inflateSetDictionary(@strm, out_, 0), what);
      EXPECT_EQ(Z_BUF_ERROR, inflate(@strm, Z_NO_FLUSH), what);
    end;
    { a copy at any time must be complete }
    EXPECT_EQ(Z_OK, inflateCopy(@copy, @strm), what);
    EXPECT_EQ(Z_OK, inflateEnd(@copy), what);
    { only the first time }
    err := 9;
    { the next bytes, as many as each step takes }
    Inc(have, strm.avail_in);
    if step > have then strm.avail_in := have else strm.avail_in := step;
    Dec(have, strm.avail_in);
  until strm.avail_in = 0;
  FreeMem(out_);
  EXPECT_EQ(Z_OK, inflateReset2(@strm, -8), what);
  EXPECT_EQ(Z_OK, inflateEnd(@strm), what);
  mem_done(strm, what);
end;

{ the functions beside inflate itself }
procedure cover_support;
var strm: z_stream;
begin
  mem_setup(strm);
  EXPECT_EQ(Z_OK, inflateInit(@strm));
  { bits that are put in front of the data }
  EXPECT_EQ(Z_OK, inflatePrime(@strm, 5, 31));
  EXPECT_EQ(Z_OK, inflatePrime(@strm, -1, 0));
  EXPECT_EQ(Z_STREAM_ERROR, inflateSetDictionary(@strm, nil, 0));
  EXPECT_EQ(Z_OK, inflateEnd(@strm));
  mem_done(strm, 'prime');

  { the window that keeps the last bytes: made, replaced and written round its
    end }
  inf('63 0', 'force window allocation', 0, -15, 1, Z_OK);
  inf('63 18 5', 'force window replacement', 0, -8, 259, Z_OK);
  inf('63 18 68 30 d0 0 0', 'force split window update', 4, -8, 259, Z_OK);
  inf('3 0', 'use fixed blocks', 0, -15, 1, Z_STREAM_END);
  inf('', 'bad window size', 0, 1, 0, Z_STREAM_ERROR);

  { with the usual memory }
  EXPECT_EQ(Z_OK, inflateInit(@strm));
  EXPECT_EQ(Z_OK, inflateEnd(@strm));
end;

{ what is around the data: headers, checksums and lengths }
procedure cover_wrap;
var
  strm, copy: z_stream;
  dict: array[0..256] of Byte;
  room: LongWord;

  procedure Input(Text: PAnsiChar; Len: LongWord);
  begin
    strm.next_in := PByte(Text);
    strm.avail_in := Len;
  end;

begin
  { without a stream at all }
  EXPECT_EQ(Z_STREAM_ERROR, inflate(nil, 0));
  EXPECT_EQ(Z_STREAM_ERROR, inflateEnd(nil));
  EXPECT_EQ(Z_STREAM_ERROR, inflateCopy(nil, nil));

  { each is wrong in one place, or just right }
  inf('1f 8b 0 0', 'bad gzip method', 0, 31, 0, Z_DATA_ERROR);
  inf('1f 8b 8 80', 'bad gzip flags', 0, 31, 0, Z_DATA_ERROR);
  inf('77 85', 'bad zlib method', 0, 15, 0, Z_DATA_ERROR);
  inf('8 99', 'set window size from header', 0, 0, 0, Z_OK);
  inf('78 9c', 'bad zlib window size', 0, 8, 0, Z_DATA_ERROR);
  inf('78 9c 63 0 0 0 1 0 1', 'check adler32', 0, 15, 1, Z_STREAM_END);
  inf('1f 8b 8 1e 0 0 0 0 0 0 1 0 0 0 0 0 0', 'bad header crc', 0, 47, 1, Z_DATA_ERROR);
  inf('1f 8b 8 2 0 0 0 0 0 0 1d 26 3 0 0 0 0 0 0 0 0 0', 'check gzip length', 0, 47, 0, Z_STREAM_END);
  inf('78 90', 'bad zlib header check', 0, 47, 0, Z_DATA_ERROR);
  inf('8 b8 0 0 0 1', 'need dictionary', 0, 8, 0, Z_NEED_DICT);
  inf('78 9c 63 0', 'compute adler32', 0, 15, 1, Z_OK);

  { memory runs out at each place where some is taken }
  mem_setup(strm);
  EXPECT_EQ(Z_OK, inflateInit2(@strm, -8));
  Input(#$63#0, 2);
  strm.avail_out := 1;
  strm.next_out := @room;
  mem_limit(strm, 1);
  EXPECT_EQ(Z_MEM_ERROR, inflate(@strm, Z_NO_FLUSH));
  EXPECT_EQ(Z_MEM_ERROR, inflate(@strm, Z_NO_FLUSH));
  mem_limit(strm, 0);
  FillChar(dict, SizeOf(dict), 0);
  EXPECT_EQ(Z_OK, inflateSetDictionary(@strm, @dict, 257));
  mem_limit(strm, (SizeOf(inflate_state) shl 1) + 256);
  EXPECT_EQ(Z_OK, inflatePrime(@strm, 16, 0));
  Input(#$80#0, 2);
  { looks for a place where reading can go on }
  EXPECT_EQ(Z_DATA_ERROR, inflateSync(@strm));
  EXPECT_EQ(Z_STREAM_ERROR, inflate(@strm, Z_NO_FLUSH));
  Input(#0#0#$FF#$FF, 4);
  EXPECT_EQ(Z_OK, inflateSync(@strm));
  inflateSyncPoint(@strm);
  { not enough memory for a copy }
  EXPECT_EQ(Z_MEM_ERROR, inflateCopy(@copy, @strm));
  mem_limit(strm, 0);
  EXPECT_EQ(Z_DATA_ERROR, inflateUndermine(@strm, 1));
  inflateMark(@strm);
  EXPECT_EQ(Z_OK, inflateEnd(@strm));
  mem_done(strm, 'miscellaneous, force memory errors');
end;

{ What this must come to: 0 for no error, and else the error is id. Below 0 it
  has a header }
procedure try_(const hex, id: string; err: LongInt);
var
  ret, win: LongInt;
  size: LongWord;
  in_: RawByteString;
  out_: array of Byte;
  strm: z_stream;
begin
  in_ := h2b(hex);
  size := Length(in_) shl 3;
  out_ := nil;
  SetLength(out_, size);
  mem_setup(strm);
  { with a header, or only the data }
  if err < 0 then win := 47 else win := -15;
  EXPECT_EQ(Z_OK, inflateInit2(@strm, win), id);
  strm.avail_in := Length(in_);
  strm.next_in := PByte(PAnsiChar(in_));
  repeat
    strm.avail_out := size;
    strm.next_out := @out_[0];
    { stops at the beginning of each block }
    ret := inflate(@strm, Z_TREES);
    EXPECT_TRUE((ret <> Z_STREAM_ERROR) and (ret <> Z_MEM_ERROR), id);
    if (ret = Z_DATA_ERROR) or (ret = Z_NEED_DICT) then Break;
  until (strm.avail_in = 0) and (strm.avail_out <> 0);
  { the message must be the right one too }
  if err <> 0 then
  begin
    EXPECT_EQ(Z_DATA_ERROR, ret, id);
    EXPECT_EQ(RawByteString(id), RawByteString(strm.msg));
  end;
  inflateEnd(@strm);
  mem_done(strm, id);
end;

{ mistakes in the data, each with its own message }
procedure cover_inflate;
begin
  try_('0 0 0 0 0', 'invalid stored block lengths', 1);
  try_('3 0', 'fixed', 0);
  try_('6', 'invalid block type', 1);
  try_('1 1 0 fe ff 0', 'stored', 0);
  try_('fc 0 0', 'too many length or distance symbols', 1);
  try_('4 0 fe ff', 'invalid code lengths set', 1);
  try_('4 0 24 49 0', 'invalid bit length repeat', 1);
  try_('4 0 24 e9 ff ff', 'invalid bit length repeat', 1);
  try_('4 0 24 e9 ff 6d', 'invalid code -- missing end-of-block', 1);
  try_('4 80 49 92 24 49 92 24 71 ff ff 93 11 0', 'invalid literal/lengths set', 1);
  try_('4 80 49 92 24 49 92 24 f b4 ff ff c3 84', 'invalid distances set', 1);
  try_('4 c0 81 8 0 0 0 0 20 7f eb b 0 0', 'invalid literal/length code', 1);
  try_('2 7e ff ff', 'invalid distance code', 1);
  try_('c c0 81 0 0 0 0 0 90 ff 6b 4 0', 'invalid distance too far back', 1);
  try_('1f 8b 8 0 0 0 0 0 0 0 3 0 0 0 0 1', 'incorrect data check', -1);
  try_('1f 8b 8 0 0 0 0 0 0 0 3 0 0 0 0 0 0 0 0 1', 'incorrect length check', -1);
  try_('5 c0 21 d 0 0 0 80 b0 fe 6d 2f 91 6c', 'pull 17', 0);
  try_('5 e0 81 91 24 cb b2 2c 49 e2 f 2e 8b 9a 47 56 9f fb fe ec d2 ff 1f', 'long code', 0);
  try_('ed c0 1 1 0 0 0 40 20 ff 57 1b 42 2c 4f', 'length extra', 0);
  try_('ed cf c1 b1 2c 47 10 c4 30 fa 6f 35 1d 1 82 59 3d fb be 2e 2a fc f c', 'long distance and extra', 0);
  try_('ed c0 81 0 0 0 0 80 a0 fd a9 17 a9 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 6',
    'window end', 0);
  inf('2 8 20 80 0 3 0', 'inflate_fast TYPE return', 0, -15, 258, Z_STREAM_END);
  inf('63 18 5 40 c 0', 'window wrap', 3, -8, 300, Z_OK);
end;

{ the same in the quick part, which runs while there is enough data and room }
procedure cover_fast;
begin
  inf('e5 e0 81 ad 6d cb b2 2c c9 01 1e 59 63 ae 7d ee fb 4d fd b5 35 41 68 ff 7f 0f 0 0 0',
    'fast length extra bits', 0, -8, 258, Z_DATA_ERROR);
  inf('25 fd 81 b5 6d 59 b6 6a 49 ea af 35 6 34 eb 8c b9 f6 b9 1e ef 67 49 50 fe ff ff 3f 0 0',
    'fast distance extra bits', 0, -8, 258, Z_DATA_ERROR);
  inf('3 7e 0 0 0 0 0', 'fast invalid distance code', 0, -8, 258, Z_DATA_ERROR);
  inf('1b 7 0 0 0 0 0', 'fast invalid literal/length code', 0, -8, 258, Z_DATA_ERROR);
  inf('d c7 1 ae eb 38 c 4 41 a0 87 72 de df fb 1f b8 36 b1 38 5d ff ff 0',
    'fast 2nd level codes and too far back', 0, -8, 258, Z_DATA_ERROR);
  inf('63 18 5 8c 10 8 0 0 0 0', 'very common case', 0, -8, 259, Z_OK);
  inf('63 60 60 18 c9 0 8 18 18 18 26 c0 28 0 29 0 0 0', 'contiguous and wrap around window', 6, -8, 259, Z_OK);
  inf('63 0 3 0 0 0 0 0', 'copy direct from output', 0, -8, 259, Z_STREAM_END);
end;

{ gzip's header has more in extra than there is room for, and comes in pieces }
procedure cover_CVE_2022_37434;
begin
  inf('1f 8b 08 04 61 62 63 64 61 62 52 51 1f 8b 08 04 61 62 63 64 61 62 52 51 1f 8b 08 04 61 62 63 64 61 62 52 51 ' +
    '1f 8b 08 04 61 62 63 64 61 62 52 51', 'CVE-2022-37434', 13, 47, 12, 9);
end;

end.
