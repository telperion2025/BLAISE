{ zlib.deflate - makes things smaller. Ported from third_party/zlib/deflate.h,
  .c, trees.c, compress.c and contrib/optimizations/insert_string.h, Chromium
  150.0.7871.323, which has zlib 1.3.2. Copyright (C) 1995-2026 Jean-loup
  Gailly and Mark Adler; Pascal version copyright (c) 2026 Andrew Christison. zlib
  licence, see licences/zlib.txt. This is an altered version, and not the
  original software.

    deflateInit(@strm, Z_DEFAULT_COMPRESSION);
    repeat
      strm.next_in and avail_in say what there is to read,
      strm.next_out and avail_out where it can go
      ret := deflate(@strm, Z_NO_FLUSH);   Z_FINISH once there is no more
    until ret = Z_STREAM_END;
    deflateEnd(@strm);

  See also zlib.zutil. What is different here:
  - It looks for strings by Chromium's own hash of 4 bytes only, as Chromium
    does. So its output is, byte for byte, what Chromium has on a computer
    without special instructions for this, and not what zlib itself makes.
  - Bits are gathered in 64 of them, on every processor.
  - longest_match compares 8 bytes at a time.
  - The tables of trees.h are made when the program starts. }
unit zlib.deflate;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$scopedenums on}

interface

uses zlib.zutil;

{ level is 0 to 9, or Z_DEFAULT_COMPRESSION }
function deflateInit(strm: z_streamp; level: LongInt): LongInt;
{ windowBits is
    8..15      for a zlib header, and a window of so many bits;
    -9..-15    for no header at all
    + 16       for a gzip header
  memLevel is 1 to 9, and strategy one of Z_DEFAULT_STRATEGY to Z_FIXED }
function deflateInit2(strm: z_streamp; level, method, windowBits, memLevel, strategy: LongInt): LongInt;
function deflate(strm: z_streamp; flush: LongInt): LongInt;
{ Z_DATA_ERROR if it was stopped in the middle }
function deflateEnd(strm: z_streamp): LongInt;
{ for another stream with the same settings }
function deflateReset(strm: z_streamp): LongInt;
{ the same, but what came before may still be copied from }
function deflateResetKeep(strm: z_streamp): LongInt;
{ What the text may begin with. Before anything is compressed; without header
  also after any flush that is complete }
function deflateSetDictionary(strm: z_streamp; dictionary: PByte; dictLength: LongWord): LongInt;
{ what the window has, up to 32768 bytes; either may be nil }
function deflateGetDictionary(strm: z_streamp; dictionary: PByte; dictLength: PLongWord): LongInt;
{ for gzip: this instead of an empty header. It must stay until it is written }
function deflateSetHeader(strm: z_streamp; head: gz_headerp): LongInt;
{ how many bytes and bits have not come out yet; either may be nil }
function deflatePending(strm: z_streamp; pending: PLongWord; bits: PLongInt): LongInt;
{ how many bits were used of the last byte that came out }
function deflateUsed(strm: z_streamp; bits: PLongInt): LongInt;
{ puts bits in front of the output }
function deflatePrime(strm: z_streamp; bits, value: LongInt): LongInt;
{ Z_BUF_ERROR if there was not enough room for what must come out first }
function deflateParams(strm: z_streamp; level, strategy: LongInt): LongInt;
function deflateTune(strm: z_streamp; good_length, max_lazy, nice_length, max_chain: LongInt): LongInt;
{ So long at most is what so many bytes become with one call. strm may be nil }
function deflateBound(strm: z_streamp; sourceLen: SizeUInt): SizeUInt;
function deflateCopy(dest, source: z_streamp): LongInt;

{ All at once, with a zlib header. destLen is how much room there is, and then
  how much came. compressBound says how much is always enough }
function compress(dest: PByte; var destLen: SizeInt; source: PByte; sourceLen: SizeInt): LongInt;
function compress2(dest: PByte; var destLen: SizeInt; source: PByte; sourceLen: SizeInt; level: LongInt): LongInt;
function compressBound(sourceLen: SizeUInt): SizeUInt;

implementation

const
  MIN_MATCH = 3;
  MAX_MATCH = 258;

  { how many codes there are: for lengths without bytes, bytes, both and the
    end of the block, distances, and lengths of codes }
  LENGTH_CODES = 29;
  LITERALS = 256;
  L_CODES = LITERALS + 1 + LENGTH_CODES;
  D_CODES = 30;
  BL_CODES = 19;
  HEAP_SIZE = 2 * L_CODES + 1;
  MAX_BITS = 15;
  MAX_BL_BITS = 7;
  Buf_size = 64;

  { status }
  INIT_STATE = 42;
  GZIP_STATE = 57;
  EXTRA_STATE = 69;
  NAME_STATE = 73;
  COMMENT_STATE = 91;
  HCRC_STATE = 103;
  BUSY_STATE = 113;
  FINISH_STATE = 666;

  { the end of a chain of strings }
  NIL_ = 0;
  { a match of 3 bytes that is further away is worth nothing }
  TOO_FAR = 4096;
  { the text there must be behind strstart, for one match and the next string }
  MIN_LOOKAHEAD = MAX_MATCH + MIN_MATCH + 1;
  { how much behind the text is set to 0, for longest_match to read }
  WIN_INIT = MAX_MATCH;
  { and that much more is allocated for it }
  WINDOW_PADDING = 8;
  MAX_STORED = 65535;

  { types of blocks }
  STORED_BLOCK = 0;
  STATIC_TREES = 1;
  DYN_TREES = 2;

  END_BLOCK = 256;
  { the last length of a code, 3 to 6 times (2 bits); 0, 3 to 10 times (3
    bits); and 11 to 138 times (7 bits) }
  REP_3_6 = 16;
  REPZ_3_10 = 17;
  REPZ_11_138 = 18;
  { distances from 257 are looked up by their upper bits }
  DIST_CODE_LEN = 512;

  { how many bits follow the code, for lengths, distances, and lengths of
    codes }
  extra_lbits: array[0..LENGTH_CODES - 1] of Byte = (0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4,
    4, 4, 5, 5, 5, 5, 0);
  extra_dbits: array[0..D_CODES - 1] of Byte = (0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10,
    10, 11, 11, 12, 12, 13, 13);
  extra_blbits: array[0..BL_CODES - 1] of Byte = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 3, 7);
  { the likely ones first, so that the others need not be sent }
  bl_order: array[0..BL_CODES - 1] of Byte = (16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15);

type
  { Of a value: how often it comes, and what is above it in the tree; and then
    its code, and how many bits that has }
  ct_data = record
    case Byte of
      0: (Freq, Dad: Word);
      1: (Code, Len: Word);
  end;
  Pct_data = ^ct_data;

  static_tree_desc = record
    static_tree: Pct_data;
    extra_bits: PByte;
    { the first value that has extra bits }
    extra_base: LongInt;
    elems: LongInt;
    max_length: LongInt;
  end;
  Pstatic_tree_desc = ^static_tree_desc;

  tree_desc = record
    dyn_tree: Pct_data;
    { the last value that comes at all }
    max_code: LongInt;
    stat_desc: Pstatic_tree_desc;
  end;

  deflate_state = record
    strm: z_streamp;
    status: LongInt;
    { what waits for coming out }
    pending_buf: PByte;
    pending_buf_size: SizeUInt;
    pending_out: PByte;
    pending: SizeUInt;
    { 0 for no header, 1 for zlib's, 2 for gzip's; below 0 once the end is written }
    wrap: LongInt;
    gzhead: gz_headerp;
    gzindex: SizeUInt;
    last_flush: LongInt;
    { the size of the window, and of what may be copied from }
    w_size, w_bits, w_mask: LongWord;
    { Twice w_size. The upper half moves down when it is full }
    window: PByte;
    window_size: SizeUInt;
    { Strings with the same hash are a chain: head has the last one, and prev,
      by its place modulo w_size, the one before }
    prev, head: PWord;
    hash_size, hash_bits, hash_mask: LongWord;
    { Where in the window the block begins. Below 0 if that is gone already }
    block_start: Int64;
    { the best match so far, at strstart and one byte before }
    match_length: LongWord;
    prev_match: LongWord;
    match_available: Boolean;
    strstart: LongWord;
    match_start: LongWord;
    lookahead: LongWord;
    prev_length: LongWord;
    { how hard it tries, by the level }
    max_chain_length: LongWord;
    max_lazy_match: LongWord;
    level: LongInt;
    strategy: LongInt;
    good_match: LongWord;
    nice_match: LongInt;
    { the three trees of this block }
    dyn_ltree: array[0..HEAP_SIZE - 1] of ct_data;
    dyn_dtree: array[0..2 * D_CODES] of ct_data;
    bl_tree: array[0..2 * BL_CODES] of ct_data;
    l_desc, d_desc, bl_desc: tree_desc;
    { how many codes have so many bits }
    bl_count: array[0..MAX_BITS] of Word;
    { The least frequent one is on top, at 1. From heap_max on, all in order }
    heap: array[0..2 * L_CODES] of LongInt;
    heap_len, heap_max: LongInt;
    depth: array[0..2 * L_CODES] of Byte;
    { Distances, 0 for a byte; and those bytes, or lengths less 3. Both are in
      pending_buf, whose beginning can be written over while they are read }
    d_buf: PWord;
    l_buf: PByte;
    lit_bufsize: LongWord;
    sym_next, sym_end: LongWord;
    { bits of this block with its own trees, and with the fixed ones }
    opt_len, static_len: Int64;
    { with level 0: how often the hash table would have had to be moved }
    matches: LongWord;
    { strings at the end that are not in the hash table yet }
    insert: LongWord;
    { bits that are not a whole byte yet }
    bi_buf: QWord;
    bi_valid: LongInt;
    bi_used: LongInt;
    { up to here the window has been written to }
    high_water: SizeUInt;
    { whether prev has something everywhere }
    slid: Boolean;
  end;
  Pdeflate_state = ^deflate_state;

  block_state = (
    need_more,       { needs more input, or more room for output }
    block_done,
    finish_started,  { needs nothing but room for output }
    finish_done);

  compress_func = (deflate_stored, deflate_fast, deflate_slow);

  config = record
    { from here on, it does not look long }
    good_length: Word;
    { from here on, it does not look for something better }
    max_lazy: Word;
    { from here on, it stops looking }
    nice_length: Word;
    max_chain: Word;
    func: compress_func;
  end;

const
  { the levels 0 to 9: none, quick, and with a second look }
  configuration_table: array[0..9] of config = (
    (good_length: 0; max_lazy: 0; nice_length: 0; max_chain: 0; func: compress_func.deflate_stored),
    (good_length: 4; max_lazy: 4; nice_length: 8; max_chain: 4; func: compress_func.deflate_fast),
    (good_length: 4; max_lazy: 5; nice_length: 16; max_chain: 8; func: compress_func.deflate_fast),
    (good_length: 4; max_lazy: 6; nice_length: 32; max_chain: 32; func: compress_func.deflate_fast),
    (good_length: 4; max_lazy: 4; nice_length: 16; max_chain: 16; func: compress_func.deflate_slow),
    (good_length: 8; max_lazy: 16; nice_length: 32; max_chain: 32; func: compress_func.deflate_slow),
    (good_length: 8; max_lazy: 16; nice_length: 128; max_chain: 128; func: compress_func.deflate_slow),
    (good_length: 8; max_lazy: 32; nice_length: 128; max_chain: 256; func: compress_func.deflate_slow),
    (good_length: 32; max_lazy: 128; nice_length: 258; max_chain: 1024; func: compress_func.deflate_slow),
    (good_length: 32; max_lazy: 258; nice_length: 258; max_chain: 4096; func: compress_func.deflate_slow));

{ ---- trees.c ---- }

var
  { the two codes 286 and 287 are never used, but the others need them }
  static_ltree: array[0..L_CODES + 1] of ct_data;
  static_dtree: array[0..D_CODES - 1] of ct_data;
  _dist_code: array[0..DIST_CODE_LEN - 1] of Byte;
  _length_code: array[0..MAX_MATCH - MIN_MATCH] of Byte;
  base_length: array[0..LENGTH_CODES - 1] of LongInt;
  base_dist: array[0..D_CODES - 1] of LongInt;
  static_l_desc, static_d_desc, static_bl_desc: static_tree_desc;

{ dist is one less than the distance }
function d_code(dist: LongWord): LongWord; inline;
begin
  { near ones have a code each 256, and the others share one for each 128 }
  if dist < 256 then Result := _dist_code[dist] else Result := _dist_code[256 + (dist shr 7)];
end;

procedure put_byte(s: Pdeflate_state; c: Byte); inline;
begin
  s^.pending_buf[s^.pending] := c;
  Inc(s^.pending);
end;

procedure put_short(s: Pdeflate_state; w: Word); inline;
begin
  { the lower byte first }
  put_byte(s, Byte(w));
  put_byte(s, w shr 8);
end;

function bi_reverse(code: LongWord; len: LongInt): LongWord;
begin
  Result := 0;
  { the lowest bit becomes the highest }
  while len > 0 do
  begin
    Result := (Result shl 1) or (code and 1);
    code := code shr 1;
    Dec(len);
  end;
end;

{ whole bytes, so that at most 7 bits are left }
procedure bi_flush(s: Pdeflate_state);
begin
  while s^.bi_valid >= 8 do
  begin
    put_byte(s, Byte(s^.bi_buf));
    s^.bi_buf := s^.bi_buf shr 8;
    Dec(s^.bi_valid, 8);
  end;
end;

{ all, and the last byte is filled up }
procedure bi_windup(s: Pdeflate_state);
begin
  { how many bits of the last byte count }
  s^.bi_used := ((s^.bi_valid - 1) and 7) + 1;
  bi_flush(s);
  if s^.bi_valid > 0 then put_byte(s, Byte(s^.bi_buf));
  s^.bi_buf := 0;
  s^.bi_valid := 0;
end;

procedure send_bits(s: Pdeflate_state; value: QWord; length: LongInt); inline;
begin
  { behind those that wait }
  s^.bi_buf := s^.bi_buf or (value shl s^.bi_valid);
  Inc(s^.bi_valid, length);
  { 64 bits are full, and go out at once }
  if s^.bi_valid >= Buf_size then
  begin
    unaligned(PQWord(s^.pending_buf + s^.pending)^) := NtoLE(s^.bi_buf);
    Inc(s^.pending, 8);
    Dec(s^.bi_valid, Buf_size);
    { those that did not fit }
    s^.bi_buf := value shr (length - s^.bi_valid);
  end;
end;

procedure send_code(s: Pdeflate_state; const c: ct_data); inline;
begin
  send_bits(s, c.Code, c.Len);
end;

{ the codes, by how many bits they have }
procedure gen_codes(tree: Pct_data; max_code: LongInt; const bl_count: array of Word);
var
  next_code: array[0..MAX_BITS] of Word;
  code: LongWord;
  bits, n, len: LongInt;
begin
  code := 0;
  next_code[0] := 0;
  { the first code of each length }
  for bits := 1 to MAX_BITS do
  begin
    code := (code + bl_count[bits - 1]) shl 1;
    next_code[bits] := code;
  end;
  for n := 0 to max_code do
  begin
    len := tree[n].Len;
    { a value that never comes has no code }
    if len = 0 then Continue;
    { the next one, with its bits turned round, as they are sent from the
      lowest }
    tree[n].Code := bi_reverse(next_code[len], len);
    Inc(next_code[len]);
  end;
end;

procedure tr_static_init;
var
  n, length, code, dist: LongInt;
  bl_count: array[0..MAX_BITS] of Word;
begin
  { for each kind: its tree, its extra bits, and its limits }
  static_l_desc.static_tree := @static_ltree;
  static_l_desc.extra_bits := @extra_lbits;
  static_l_desc.extra_base := LITERALS + 1;
  static_l_desc.elems := L_CODES;
  static_l_desc.max_length := MAX_BITS;
  static_d_desc.static_tree := @static_dtree;
  static_d_desc.extra_bits := @extra_dbits;
  static_d_desc.extra_base := 0;
  static_d_desc.elems := D_CODES;
  static_d_desc.max_length := MAX_BITS;
  static_bl_desc.static_tree := nil;
  static_bl_desc.extra_bits := @extra_blbits;
  static_bl_desc.extra_base := 0;
  static_bl_desc.elems := BL_CODES;
  static_bl_desc.max_length := MAX_BL_BITS;

  { which code each length has }
  length := 0;
  for code := 0 to LENGTH_CODES - 2 do
  begin
    base_length[code] := length;
    for n := 1 to 1 shl extra_lbits[code] do
    begin
      _length_code[length] := code;
      Inc(length);
    end;
  end;
  { 258 could be written in two ways: 284 with 31, or 285, which is shorter }
  _length_code[length - 1] := LENGTH_CODES - 1;
  base_length[LENGTH_CODES - 1] := 0;

  { which code each distance has, the near ones first }
  dist := 0;
  for code := 0 to 15 do
  begin
    base_dist[code] := dist;
    for n := 1 to 1 shl extra_dbits[code] do
    begin
      _dist_code[dist] := code;
      Inc(dist);
    end;
  end;
  { from here on by the upper bits only }
  dist := dist shr 7;
  for code := 16 to D_CODES - 1 do
  begin
    base_dist[code] := dist shl 7;
    for n := 1 to 1 shl (extra_dbits[code] - 7) do
    begin
      _dist_code[256 + dist] := code;
      Inc(dist);
    end;
  end;

  { the fixed tree, as the format has it }
  FillChar(bl_count, SizeOf(bl_count), 0);
  for n := 0 to L_CODES + 1 do
  begin
    case n of
      0..143: length := 8;
      144..255: length := 9;
      256..279: length := 7;
    else
      length := 8;
    end;
    static_ltree[n].Len := length;
    Inc(bl_count[length]);
  end;
  gen_codes(@static_ltree, L_CODES + 1, bl_count);
  { the fixed distances have 5 bits each }
  for n := 0 to D_CODES - 1 do
  begin
    static_dtree[n].Len := 5;
    static_dtree[n].Code := bi_reverse(n, 5);
  end;
end;

procedure init_block(s: Pdeflate_state);
var n: LongInt;
begin
  { nothing was counted yet }
  for n := 0 to L_CODES - 1 do s^.dyn_ltree[n].Freq := 0;
  for n := 0 to D_CODES - 1 do s^.dyn_dtree[n].Freq := 0;
  for n := 0 to BL_CODES - 1 do s^.bl_tree[n].Freq := 0;
  { the end of the block always comes once }
  s^.dyn_ltree[END_BLOCK].Freq := 1;
  s^.opt_len := 0;
  s^.static_len := 0;
  s^.sym_next := 0;
  s^.matches := 0;
end;

procedure _tr_init(s: Pdeflate_state);
begin
  { the three trees and what is known about each }
  s^.l_desc.dyn_tree := @s^.dyn_ltree;
  s^.l_desc.stat_desc := @static_l_desc;
  s^.d_desc.dyn_tree := @s^.dyn_dtree;
  s^.d_desc.stat_desc := @static_d_desc;
  s^.bl_desc.dyn_tree := @s^.bl_tree;
  s^.bl_desc.stat_desc := @static_bl_desc;
  s^.bi_buf := 0;
  s^.bi_valid := 0;
  s^.bi_used := 0;
  init_block(s);
end;

{ is n less frequent than m? Of two alike it is the one with less below it }
function smaller(s: Pdeflate_state; tree: Pct_data; n, m: LongInt): Boolean; inline;
begin
  Result := (tree[n].Freq < tree[m].Freq) or ((tree[n].Freq = tree[m].Freq) and (s^.depth[n] <= s^.depth[m]));
end;

procedure pqdownheap(s: Pdeflate_state; tree: Pct_data; k: LongInt);
var v, j: LongInt;
begin
  v := s^.heap[k];
  { down to the more frequent of the two below, until it is in order }
  j := k shl 1;
  while j <= s^.heap_len do
  begin
    { the less frequent of the two }
    if (j < s^.heap_len) and smaller(s, tree, s^.heap[j + 1], s^.heap[j]) then Inc(j);
    if smaller(s, tree, v, s^.heap[j]) then Break;
    s^.heap[k] := s^.heap[j];
    k := j;
    j := j shl 1;
  end;
  s^.heap[k] := v;
end;

{ how many bits each code has, and all of them together }
procedure gen_bitlen(s: Pdeflate_state; const desc: tree_desc);
var
  tree, stree: Pct_data;
  max_code, base, max_length, h, n, m, bits, xbits, overflow: LongInt;
begin
  tree := desc.dyn_tree;
  max_code := desc.max_code;
  stree := desc.stat_desc^.static_tree;
  base := desc.stat_desc^.extra_base;
  max_length := desc.stat_desc^.max_length;
  overflow := 0;
  FillChar(s^.bl_count, SizeOf(s^.bl_count), 0);

  { as the tree has it, but not more than there may be }
  tree[s^.heap[s^.heap_max]].Len := 0;
  for h := s^.heap_max + 1 to HEAP_SIZE - 1 do
  begin
    n := s^.heap[h];
    { one more than what is above it }
    bits := tree[tree[n].Dad].Len + 1;
    if bits > max_length then
    begin
      bits := max_length;
      Inc(overflow);
    end;
    tree[n].Len := bits;
    { not a value, but a place where two branches meet }
    if n > max_code then Continue;
    Inc(s^.bl_count[bits]);
    xbits := 0;
    if n >= base then xbits := desc.stat_desc^.extra_bits[n - base];
    { what the block takes with this tree, and with the fixed one }
    Inc(s^.opt_len, Int64(tree[n].Freq) * (bits + xbits));
    if stree <> nil then Inc(s^.static_len, Int64(tree[n].Freq) * (stree[n].Len + xbits));
  end;
  if overflow = 0 then Exit;

  { Then a shorter one becomes two that are a bit longer, for one of those that
    were too long }
  repeat
    bits := max_length - 1;
    while s^.bl_count[bits] = 0 do Dec(bits);
    Dec(s^.bl_count[bits]);
    Inc(s^.bl_count[bits + 1], 2);
    Dec(s^.bl_count[max_length]);
    Dec(overflow, 2);
  until overflow <= 0;
  { the lengths go to the values again, the longest to the least frequent }
  h := HEAP_SIZE;
  for bits := max_length downto 1 do
  begin
    n := s^.bl_count[bits];
    while n <> 0 do
    begin
      Dec(h);
      m := s^.heap[h];
      if m > max_code then Continue;
      if tree[m].Len <> bits then
      begin
        Inc(s^.opt_len, (Int64(bits) - tree[m].Len) * tree[m].Freq);
        tree[m].Len := bits;
      end;
      Dec(n);
    end;
  end;
end;

{ Huffman's: always the two least frequent ones become one }
procedure build_tree(s: Pdeflate_state; var desc: tree_desc);
var
  tree, stree: Pct_data;
  elems, n, m, max_code, node: LongInt;
begin
  tree := desc.dyn_tree;
  stree := desc.stat_desc^.static_tree;
  elems := desc.stat_desc^.elems;
  max_code := -1;
  s^.heap_len := 0;
  s^.heap_max := HEAP_SIZE;
  { all values that come go into the heap }
  for n := 0 to elems - 1 do
    if tree[n].Freq <> 0 then
    begin
      Inc(s^.heap_len);
      s^.heap[s^.heap_len] := n;
      max_code := n;
      s^.depth[n] := 0;
    end
    else
      tree[n].Len := 0;

  { there must be two at least, even if they never come }
  while s^.heap_len < 2 do
  begin
    if max_code < 2 then
    begin
      Inc(max_code);
      node := max_code;
    end
    else
      node := 0;
    Inc(s^.heap_len);
    s^.heap[s^.heap_len] := node;
    tree[node].Freq := 1;
    s^.depth[node] := 0;
    Dec(s^.opt_len);
    if stree <> nil then Dec(s^.static_len, stree[node].Len);
  end;
  desc.max_code := max_code;
  { brings the heap in order }
  for n := s^.heap_len div 2 downto 1 do pqdownheap(s, tree, n);

  node := elems;
  repeat
    { the two least frequent ones }
    n := s^.heap[1];
    s^.heap[1] := s^.heap[s^.heap_len];
    Dec(s^.heap_len);
    pqdownheap(s, tree, 1);
    m := s^.heap[1];
    { they are kept in order, for gen_bitlen }
    Dec(s^.heap_max);
    s^.heap[s^.heap_max] := n;
    Dec(s^.heap_max);
    s^.heap[s^.heap_max] := m;
    { a new one above both, as frequent as both together }
    tree[node].Freq := tree[n].Freq + tree[m].Freq;
    if s^.depth[n] >= s^.depth[m] then s^.depth[node] := s^.depth[n] + 1 else s^.depth[node] := s^.depth[m] + 1;
    tree[n].Dad := node;
    tree[m].Dad := node;
    s^.heap[1] := node;
    Inc(node);
    pqdownheap(s, tree, 1);
  until s^.heap_len < 2;
  Dec(s^.heap_max);
  s^.heap[s^.heap_max] := s^.heap[1];

  { how long each code is, and then the codes }
  gen_bitlen(s, desc);
  gen_codes(tree, max_code, s^.bl_count);
end;

{ Goes through the lengths of the codes of a tree, where many are alike, and
  counts what would be sent, or sends it }
procedure scan_or_send_tree(s: Pdeflate_state; tree: Pct_data; max_code: LongInt; send: Boolean);

  procedure One(c: LongInt; extra, bits: LongInt); inline;
  begin
    { it is counted, or sent }
    if not send then Inc(s^.bl_tree[c].Freq)
    else
    begin
      send_code(s, s^.bl_tree[c]);
      if bits <> 0 then send_bits(s, extra, bits);
    end;
  end;

var n, prevlen, curlen, nextlen, count, max_count, min_count: LongInt;
begin
  prevlen := -1;
  nextlen := tree[0].Len;
  count := 0;
  max_count := 7;
  min_count := 4;
  if nextlen = 0 then
  begin
    max_count := 138;
    min_count := 3;
  end;
  { something no length is, for stopping there }
  if not send then tree[max_code + 1].Len := $FFFF;
  for n := 0 to max_code do
  begin
    curlen := nextlen;
    nextlen := tree[n + 1].Len;
    Inc(count);
    { the same length again: it goes on counting }
    if (count < max_count) and (curlen = nextlen) then Continue;
    { too few to be worth a code of their own }
    if count < min_count then
      while count > 0 do
      begin
        One(curlen, 0, 0);
        Dec(count);
      end
    { the length itself, and then how often it comes again }
    else if curlen <> 0 then
    begin
      if curlen <> prevlen then
      begin
        One(curlen, 0, 0);
        Dec(count);
      end;
      One(REP_3_6, count - 3, 2);
    end
    { zeros, in one of two codes }
    else if count <= 10 then
      One(REPZ_3_10, count - 3, 3)
    else
      One(REPZ_11_138, count - 11, 7);
    count := 0;
    prevlen := curlen;
    { how many of the next kind one code can say }
    if nextlen = 0 then
    begin
      max_count := 138;
      min_count := 3;
    end
    else if curlen = nextlen then
    begin
      max_count := 6;
      min_count := 3;
    end
    else
    begin
      max_count := 7;
      min_count := 4;
    end;
  end;
end;

{ the tree for the lengths of the codes of the other two. Returns the last of
  bl_order that must be sent }
function build_bl_tree(s: Pdeflate_state): LongInt;
begin
  { how often each length comes in the other two trees }
  scan_or_send_tree(s, @s^.dyn_ltree, s^.l_desc.max_code, False);
  scan_or_send_tree(s, @s^.dyn_dtree, s^.d_desc.max_code, False);
  build_tree(s, s^.bl_desc);
  Result := BL_CODES - 1;
  { the last ones that never come can be left out }
  while (Result >= 3) and (s^.bl_tree[bl_order[Result]].Len = 0) do Dec(Result);
  { three bits for each, and the numbers that say how many there are }
  Inc(s^.opt_len, 3 * (Int64(Result) + 1) + 5 + 5 + 4);
end;

procedure send_all_trees(s: Pdeflate_state; lcodes, dcodes, blcodes: LongInt);
var rank: LongInt;
begin
  { how many codes each tree has }
  send_bits(s, lcodes - 257, 5);
  send_bits(s, dcodes - 1, 5);
  send_bits(s, blcodes - 4, 4);
  { the lengths of the codes for the lengths }
  for rank := 0 to blcodes - 1 do send_bits(s, s^.bl_tree[bl_order[rank]].Len, 3);
  { the other two trees, in that code }
  scan_or_send_tree(s, @s^.dyn_ltree, lcodes - 1, True);
  scan_or_send_tree(s, @s^.dyn_dtree, dcodes - 1, True);
end;

procedure _tr_stored_block(s: Pdeflate_state; buf: PByte; stored_len: SizeUInt; last: Boolean);
begin
  { the kind of the block, and then whole bytes }
  send_bits(s, (STORED_BLOCK shl 1) + Ord(last), 3);
  bi_windup(s);
  { the length twice, the second time with all bits turned over }
  put_short(s, Word(stored_len));
  put_short(s, Word(not stored_len));
  if stored_len <> 0 then Move(buf^, s^.pending_buf[s^.pending], stored_len);
  Inc(s^.pending, stored_len);
end;

{ an empty block, so that the other side has all bits it needs }
procedure _tr_align(s: Pdeflate_state);
begin
  send_bits(s, STATIC_TREES shl 1, 3);
  send_code(s, static_ltree[END_BLOCK]);
  bi_flush(s);
end;

procedure compress_block(s: Pdeflate_state; ltree, dtree: Pct_data);
var
  dist, sx, code: LongWord;
  lc, extra: LongInt;
begin
  sx := 0;
  while sx < s^.sym_next do
  begin
    { a byte, or a length with its distance }
    dist := s^.d_buf[sx];
    lc := s^.l_buf[sx];
    Inc(sx);
    if dist = 0 then
      send_code(s, ltree[lc])
    else
    begin
      { the code of the length, and the bits behind it }
      code := _length_code[lc];
      send_code(s, ltree[code + LITERALS + 1]);
      extra := extra_lbits[code];
      if extra <> 0 then send_bits(s, lc - base_length[code], extra);
      { the code of the distance, and the bits behind it }
      Dec(dist);
      code := d_code(dist);
      send_code(s, dtree[code]);
      extra := extra_dbits[code];
      if extra <> 0 then send_bits(s, dist - LongWord(base_dist[code]), extra);
    end;
    { what is written must not reach what is still to be read }
    Assert(s^.pending < (SizeUInt(s^.lit_bufsize) shl 1) + (SizeUInt(sx) shl 1), 'pendingBuf overflow');
  end;
  send_code(s, ltree[END_BLOCK]);
end;

{ Text has none of 0..6, 14..25 and 28..31, and something of 9, 10, 13 and all
  from 32 on. 7, 8, 11, 12, 26 and 27 say nothing }
function detect_data_type(s: Pdeflate_state): LongInt;
const
  block_mask = LongWord($F3FFC07F);
var n: LongInt;
begin
  { any of those that text does not have }
  for n := 0 to 31 do
    if ((block_mask shr n) and 1 <> 0) and (s^.dyn_ltree[n].Freq <> 0) then Exit(Z_BINARY);
  { any of those that only text has }
  if (s^.dyn_ltree[9].Freq <> 0) or (s^.dyn_ltree[10].Freq <> 0) or (s^.dyn_ltree[13].Freq <> 0) then Exit(Z_TEXT);
  for n := 32 to LITERALS - 1 do
    if s^.dyn_ltree[n].Freq <> 0 then Exit(Z_TEXT);
  Result := Z_BINARY;
end;

{ Whatever is the shortest. buf is nil if the text is gone already }
procedure _tr_flush_block(s: Pdeflate_state; buf: PByte; stored_len: SizeUInt; last: Boolean);
var
  opt_lenb, static_lenb: Int64;
  max_blindex: LongInt;
begin
  max_blindex := 0;
  if s^.level > 0 then
  begin
    { a guess for the caller, made only once }
    if s^.strm^.data_type = Z_UNKNOWN then s^.strm^.data_type := detect_data_type(s);
    { trees for this block }
    build_tree(s, s^.l_desc);
    build_tree(s, s^.d_desc);
    max_blindex := build_bl_tree(s);
    { in whole bytes, with the header }
    opt_lenb := (s^.opt_len + 3 + 7) shr 3;
    static_lenb := (s^.static_len + 3 + 7) shr 3;
    { which tree is shorter }
    if (static_lenb <= opt_lenb) or (s^.strategy = Z_FIXED) then opt_lenb := static_lenb;
  end
  else
  begin
    { without compression only the length counts }
    static_lenb := stored_len + 5;
    opt_lenb := static_lenb;
  end;
  { it does not get any smaller: it goes out as it is }
  if (Int64(stored_len) + 4 <= opt_lenb) and (buf <> nil) then
    _tr_stored_block(s, buf, stored_len, last)
  else if static_lenb = opt_lenb then
  begin
    { the fixed trees, which need not be sent }
    send_bits(s, (STATIC_TREES shl 1) + Ord(last), 3);
    compress_block(s, @static_ltree, @static_dtree);
  end
  else
  begin
    { its own trees go first }
    send_bits(s, (DYN_TREES shl 1) + Ord(last), 3);
    send_all_trees(s, s^.l_desc.max_code + 1, s^.d_desc.max_code + 1, max_blindex + 1);
    compress_block(s, @s^.dyn_ltree, @s^.dyn_dtree);
  end;
  init_block(s);
  if last then bi_windup(s);
end;

{ These two say whether the block must end here }
function _tr_tally_lit(s: Pdeflate_state; c: Byte): Boolean; inline;
begin
  { a distance of 0 stands for a byte }
  s^.d_buf[s^.sym_next] := 0;
  s^.l_buf[s^.sym_next] := c;
  Inc(s^.sym_next);
  Inc(s^.dyn_ltree[c].Freq);
  Result := s^.sym_next = s^.sym_end;
end;

{ length is less MIN_MATCH }
function _tr_tally_dist(s: Pdeflate_state; distance, length: LongWord): Boolean; inline;
begin
  { the match, and how often its codes come }
  s^.d_buf[s^.sym_next] := distance;
  s^.l_buf[s^.sym_next] := length;
  Inc(s^.sym_next);
  Inc(s^.dyn_ltree[_length_code[length] + LITERALS + 1].Freq);
  Inc(s^.dyn_dtree[d_code(distance - 1)].Freq);
  Result := s^.sym_next = s^.sym_end;
end;

{ ---- deflate.c ---- }

function Min(a, b: SizeUInt): SizeUInt; inline;
begin
  if a > b then Result := b else Result := a;
end;

function MAX_DIST(s: Pdeflate_state): LongWord; inline;
begin
  Result := s^.w_size - MIN_LOOKAHEAD;
end;

{ which flush is stronger }
function RANK(f: LongInt): LongInt;
begin
  Result := f * 2;
  if f > 4 then Dec(Result, 9);
end;

{ Puts the string of 4 bytes at str into the hash table, and returns the last
  one that had the same hash }
function insert_string(s: Pdeflate_state; str: LongWord): LongWord; inline;
var
  value: LongWord;
  h: PWord;
begin
  { the four bytes, mixed }
  value := LEtoN(unaligned(PLongWord(s^.window + str)^));
  h := s^.head + (LongWord(value * 66521 + 66521) shr 16) and s^.hash_mask;
  Result := h^;
  { the one before it is linked to this one }
  s^.prev[str and s^.w_mask] := Result;
  h^ := str;
end;

procedure CLEAR_HASH(s: Pdeflate_state);
begin
  FillChar(s^.head^, SizeInt(s^.hash_size) * SizeOf(Word), 0);
  s^.slid := False;
end;

{ all places are w_size less now, and those that are gone, nothing }
procedure slide_hash(s: Pdeflate_state);

  procedure Slide(p: PWord; n: LongWord);
  var wsize: LongWord;
  begin
    wsize := s^.w_size;
    while n <> 0 do
    begin
      { gone, or w_size less }
      if p^ >= wsize then p^ := p^ - wsize else p^ := NIL_;
      Inc(p);
      Dec(n);
    end;
  end;

begin
  Slide(s^.head, s^.hash_size);
  Slide(s^.prev, s^.w_size);
  s^.slid := True;
end;

function read_buf(strm: z_streamp; buf: PByte; size: LongWord): LongWord;
var len: LongWord;
begin
  len := strm^.avail_in;
  if len > size then len := size;
  if len = 0 then Exit(0);
  Dec(strm^.avail_in, len);
  Move(strm^.next_in^, buf^, len);
  { the sum of all that is read, for the end }
  case Pdeflate_state(strm^.state)^.wrap of
    1: strm^.adler := adler32(strm^.adler, buf, len);
    2: strm^.adler := crc32(strm^.adler, buf, len);
  end;
  Inc(strm^.next_in, len);
  Inc(strm^.total_in, len);
  Result := len;
end;

{ Reads until there are MIN_LOOKAHEAD bytes, or as many as there are }
procedure fill_window(s: Pdeflate_state);
var
  more, wsize, str: LongWord;
  curr, init: SizeUInt;
begin
  wsize := s^.w_size;
  repeat
    { how much room there is behind the text }
    more := s^.window_size - s^.lookahead - s^.strstart;
    { the upper half moves down }
    if s^.strstart >= wsize + MAX_DIST(s) then
    begin
      Move(s^.window[wsize], s^.window^, wsize - more);
      Dec(s^.match_start, wsize);
      Dec(s^.strstart, wsize);
      Dec(s^.block_start, wsize);
      if s^.insert > s^.strstart then s^.insert := s^.strstart;
      slide_hash(s);
      Inc(more, wsize);
    end;
    if s^.strm^.avail_in = 0 then Break;
    Inc(s^.lookahead, read_buf(s^.strm, s^.window + s^.strstart + s^.lookahead, more));
    { strings that could not be put in, because their last byte was not there }
    if s^.lookahead + s^.insert > MIN_MATCH then
    begin
      str := s^.strstart - s^.insert;
      while s^.insert <> 0 do
      begin
        insert_string(s, str);
        Inc(str);
        Dec(s^.insert);
        if s^.lookahead + s^.insert <= MIN_MATCH then Break;
      end;
    end;
  until (s^.lookahead >= MIN_LOOKAHEAD) or (s^.strm^.avail_in = 0);

  { longest_match reads past the text. It takes nothing from there, but there
    must be something }
  if s^.high_water < s^.window_size then
  begin
    curr := SizeUInt(s^.strstart) + s^.lookahead;
    if s^.high_water < curr then
    begin
      { 0 behind the text, where nothing was written yet }
      init := Min(s^.window_size - curr, WIN_INIT);
      FillChar(s^.window[curr], init, 0);
      s^.high_water := curr + init;
    end
    else if s^.high_water < curr + WIN_INIT then
    begin
      { the rest of what can be read is 0 as well }
      init := Min(curr + WIN_INIT - s^.high_water, s^.window_size - s^.high_water);
      FillChar(s^.window[s^.high_water], init, 0);
      Inc(s^.high_water, init);
    end;
  end;
end;

{ is this a stream deflateInit has made? }
function deflateStateCheck(strm: z_streamp): Boolean;
var s: Pdeflate_state;
begin
  { all that a stream must have }
  if (strm = nil) or not Assigned(strm^.zalloc) or not Assigned(strm^.zfree) then Exit(True);
  s := strm^.state;
  if (s = nil) or (s^.strm <> strm) then Exit(True);
  case s^.status of
    INIT_STATE, GZIP_STATE, EXTRA_STATE, NAME_STATE, COMMENT_STATE, HCRC_STATE, BUSY_STATE, FINISH_STATE:
      Result := False;
  else
    Result := True;
  end;
end;

procedure set_level(s: Pdeflate_state; level: LongInt);
begin
  s^.level := level;
  { the settings of the level }
  s^.max_lazy_match := configuration_table[level].max_lazy;
  s^.good_match := configuration_table[level].good_length;
  s^.nice_match := configuration_table[level].nice_length;
  s^.max_chain_length := configuration_table[level].max_chain;
end;

function deflateInit2(strm: z_streamp; level, method, windowBits, memLevel, strategy: LongInt): LongInt;
var
  s: Pdeflate_state;
  wrap: LongInt;
begin
  if strm = nil then Exit(Z_STREAM_ERROR);
  strm^.msg := nil;
  z_default_memory(strm);
  if level = Z_DEFAULT_COMPRESSION then level := 6;
  wrap := 1;
  { the number of bits also says which header there is }
  if windowBits < 0 then
  begin
    wrap := 0;
    if windowBits < -15 then Exit(Z_STREAM_ERROR);
    windowBits := -windowBits;
  end
  else if windowBits > 15 then
  begin
    wrap := 2;
    Dec(windowBits, 16);
  end;
  { all that cannot be }
  if (memLevel < 1) or (memLevel > MAX_MEM_LEVEL) or (method <> Z_DEFLATED) or (windowBits < 8) or
    (windowBits > 15) or (level < 0) or (level > 9) or (strategy < 0) or (strategy > Z_FIXED) or
    ((windowBits = 8) and (wrap <> 1)) then Exit(Z_STREAM_ERROR);
  { a window of 256 bytes does not work }
  if windowBits = 8 then windowBits := 9;

  { the state, with nothing in it }
  s := ZALLOC(strm, 1, SizeOf(deflate_state));
  if s = nil then Exit(Z_MEM_ERROR);
  FillChar(s^, SizeOf(deflate_state), 0);
  strm^.state := s;
  s^.strm := strm;
  s^.status := INIT_STATE;
  s^.wrap := wrap;
  { the window has twice this size }
  s^.w_bits := windowBits;
  s^.w_size := LongWord(1) shl s^.w_bits;
  s^.w_mask := s^.w_size - 1;
  { how large the hash table is depends on memLevel }
  s^.hash_bits := memLevel + 7;
  if s^.hash_bits < 15 then s^.hash_bits := 15;
  s^.hash_size := LongWord(1) shl s^.hash_bits;
  s^.hash_mask := s^.hash_size - 1;
  { a little more, as it is read 8 bytes at a time }
  s^.window := ZALLOC(strm, s^.w_size + WINDOW_PADDING, 2);
  s^.prev := ZALLOC(strm, s^.w_size, SizeOf(Word));
  s^.head := ZALLOC(strm, s^.hash_size, SizeOf(Word));
  { how many bytes and matches a block can have }
  s^.lit_bufsize := LongWord(1) shl (memLevel + 6);
  s^.pending_buf := ZALLOC(strm, s^.lit_bufsize, 5);
  s^.pending_buf_size := SizeUInt(s^.lit_bufsize) * 4;
  { one of them is missing: all are given back }
  if (s^.window = nil) or (s^.prev = nil) or (s^.head = nil) or (s^.pending_buf = nil) then
  begin
    s^.status := FINISH_STATE;
    strm^.msg := ERR_MSG(Z_MEM_ERROR);
    deflateEnd(strm);
    Exit(Z_MEM_ERROR);
  end;
  FillChar(s^.window^, (SizeInt(s^.w_size) + WINDOW_PADDING) * 2, 0);
  FillChar(s^.prev^, SizeInt(s^.w_size) * SizeOf(Word), 0);
  { the matches are kept behind what goes out }
  s^.d_buf := PWord(s^.pending_buf + (s^.lit_bufsize shl 1));
  s^.l_buf := s^.pending_buf + (s^.lit_bufsize shl 2);
  { One less than there is room for: without it, a block of all fixed codes
    could write over what is still to be read }
  s^.sym_end := s^.lit_bufsize - 1;
  s^.level := level;
  s^.strategy := strategy;
  Result := deflateReset(strm);
end;

function deflateInit(strm: z_streamp; level: LongInt): LongInt;
begin
  Result := deflateInit2(strm, level, Z_DEFLATED, MAX_WBITS, DEF_MEM_LEVEL, Z_DEFAULT_STRATEGY);
end;

function deflateSetDictionary(strm: z_streamp; dictionary: PByte; dictLength: LongWord): LongInt;
var
  s: Pdeflate_state;
  str, n, avail: LongWord;
  wrap: LongInt;
  next: PByte;
begin
  if deflateStateCheck(strm) or (dictionary = nil) then Exit(Z_STREAM_ERROR);
  s := strm^.state;
  wrap := s^.wrap;
  { only before the text, and never with a gzip header }
  if (wrap = 2) or ((wrap = 1) and (s^.status <> INIT_STATE)) or (s^.lookahead <> 0) then Exit(Z_STREAM_ERROR);
  { the header says which dictionary it was }
  if wrap = 1 then strm^.adler := adler32(strm^.adler, dictionary, dictLength);
  { so that read_buf makes no sum of it }
  s^.wrap := 0;
  if dictLength >= s^.w_size then
  begin
    { only its end counts }
    if wrap = 0 then
    begin
      CLEAR_HASH(s);
      s^.strstart := 0;
      s^.block_start := 0;
      s^.insert := 0;
    end;
    Inc(dictionary, dictLength - s^.w_size);
    dictLength := s^.w_size;
  end;
  { the dictionary is read as if it was the input }
  avail := strm^.avail_in;
  next := strm^.next_in;
  strm^.avail_in := dictLength;
  strm^.next_in := dictionary;
  fill_window(s);
  { all its strings go into the hash table }
  while s^.lookahead >= MIN_MATCH do
  begin
    str := s^.strstart;
    n := s^.lookahead - (MIN_MATCH - 1);
    repeat
      insert_string(s, str);
      Inc(str);
      Dec(n);
    until n = 0;
    s^.strstart := str;
    s^.lookahead := MIN_MATCH - 1;
    fill_window(s);
  end;
  { the text begins behind it }
  Inc(s^.strstart, s^.lookahead);
  s^.block_start := s^.strstart;
  s^.insert := s^.lookahead;
  s^.lookahead := 0;
  s^.match_length := MIN_MATCH - 1;
  s^.prev_length := MIN_MATCH - 1;
  s^.match_available := False;
  { back to the real input }
  strm^.next_in := next;
  strm^.avail_in := avail;
  s^.wrap := wrap;
  Result := Z_OK;
end;

function deflateGetDictionary(strm: z_streamp; dictionary: PByte; dictLength: PLongWord): LongInt;
var
  s: Pdeflate_state;
  len: LongWord;
begin
  if deflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  s := strm^.state;
  { the last bytes that were read, at most the size of the window }
  len := s^.strstart + s^.lookahead;
  if len > s^.w_size then len := s^.w_size;
  if (dictionary <> nil) and (len <> 0) then
    Move((s^.window + s^.strstart + s^.lookahead - len)^, dictionary^, len);
  if dictLength <> nil then dictLength^ := len;
  Result := Z_OK;
end;

function deflateResetKeep(strm: z_streamp): LongInt;
var s: Pdeflate_state;
begin
  if deflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  { nothing was read, and nothing came out }
  strm^.total_in := 0;
  strm^.total_out := 0;
  strm^.msg := nil;
  strm^.data_type := Z_UNKNOWN;
  s := strm^.state;
  s^.pending := 0;
  s^.pending_out := s^.pending_buf;
  { the end was written, and the header is needed again }
  if s^.wrap < 0 then s^.wrap := -s^.wrap;
  { each header has its own sum }
  if s^.wrap = 2 then
  begin
    s^.status := GZIP_STATE;
    strm^.adler := crc32(0, nil, 0);
  end
  else
  begin
    s^.status := INIT_STATE;
    strm^.adler := adler32(0, nil, 0);
  end;
  s^.last_flush := -2;
  _tr_init(s);
  Result := Z_OK;
end;

procedure lm_init(s: Pdeflate_state);
begin
  { an empty window }
  s^.window_size := SizeUInt(2) * s^.w_size;
  CLEAR_HASH(s);
  set_level(s, s^.level);
  s^.strstart := 0;
  s^.block_start := 0;
  s^.lookahead := 0;
  s^.insert := 0;
  s^.match_length := MIN_MATCH - 1;
  s^.prev_length := MIN_MATCH - 1;
  s^.match_available := False;
end;

function deflateReset(strm: z_streamp): LongInt;
begin
  Result := deflateResetKeep(strm);
  if Result = Z_OK then lm_init(strm^.state);
end;

function deflateSetHeader(strm: z_streamp; head: gz_headerp): LongInt;
begin
  if deflateStateCheck(strm) or (Pdeflate_state(strm^.state)^.wrap <> 2) then Exit(Z_STREAM_ERROR);
  Pdeflate_state(strm^.state)^.gzhead := head;
  Result := Z_OK;
end;

function deflatePending(strm: z_streamp; pending: PLongWord; bits: PLongInt): LongInt;
var s: Pdeflate_state;
begin
  if deflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  s := strm^.state;
  if bits <> nil then bits^ := s^.bi_valid;
  if pending <> nil then pending^ := s^.pending;
  Result := Z_OK;
end;

function deflateUsed(strm: z_streamp; bits: PLongInt): LongInt;
begin
  if deflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  if bits <> nil then bits^ := Pdeflate_state(strm^.state)^.bi_used;
  Result := Z_OK;
end;

function deflatePrime(strm: z_streamp; bits, value: LongInt): LongInt;
var
  s: Pdeflate_state;
  put: LongInt;
begin
  if deflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  s := strm^.state;
  { there must be room for the bits }
  if (bits < 0) or (bits > 16) or (PByte(s^.d_buf) < s^.pending_out + ((Buf_size + 7) shr 3)) then Exit(Z_BUF_ERROR);
  repeat
    put := Buf_size - s^.bi_valid;
    if put > bits then put := bits;
    { as many as fit, and then the rest }
    s^.bi_buf := s^.bi_buf or (QWord(value and ((LongInt(1) shl put) - 1)) shl s^.bi_valid);
    Inc(s^.bi_valid, put);
    bi_flush(s);
    value := SarLongint(value, put);
    Dec(bits, put);
  until bits = 0;
  Result := Z_OK;
end;

function deflateParams(strm: z_streamp; level, strategy: LongInt): LongInt;
var
  s: Pdeflate_state;
  err: LongInt;
begin
  if deflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  s := strm^.state;
  if level = Z_DEFAULT_COMPRESSION then level := 6;
  if (level < 0) or (level > 9) or (strategy < 0) or (strategy > Z_FIXED) then Exit(Z_STREAM_ERROR);
  { another way of searching begins with a new block }
  if ((strategy <> s^.strategy) or (configuration_table[level].func <> configuration_table[s^.level].func)) and
    (s^.last_flush <> -2) then
  begin
    { what there is still goes by the old ones }
    err := deflate(strm, Z_BLOCK);
    if err = Z_STREAM_ERROR then Exit(err);
    if (strm^.avail_in <> 0) or ((Int64(s^.strstart) - s^.block_start) + s^.lookahead <> 0) then Exit(Z_BUF_ERROR);
  end;
  if s^.level <> level then
  begin
    if (s^.level = 0) and (s^.matches <> 0) then
    begin
      { deflate_stored leaves the hash table as it was }
      if s^.matches = 1 then slide_hash(s) else CLEAR_HASH(s);
      s^.matches := 0;
    end;
    set_level(s, level);
  end;
  s^.strategy := strategy;
  Result := Z_OK;
end;

function deflateTune(strm: z_streamp; good_length, max_lazy, nice_length, max_chain: LongInt): LongInt;
var s: Pdeflate_state;
begin
  if deflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  s := strm^.state;
  s^.good_match := good_length;
  s^.max_lazy_match := max_lazy;
  s^.nice_match := nice_length;
  s^.max_chain_length := max_chain;
  Result := Z_OK;
end;

function deflateBound(strm: z_streamp; sourceLen: SizeUInt): SizeUInt;
var
  s: Pdeflate_state;
  fixedlen, storelen, wraplen, bound: SizeUInt;

  function Most(Len: SizeUInt): SizeUInt;
  begin
    if Len < sourceLen then Result := High(SizeUInt) else Result := Len;
  end;

  function TextLength(p: PByte): SizeUInt;
  begin
    { how long the text is, with the 0 at its end }
    if p = nil then Exit(0);
    Result := 1;
    while p^ <> 0 do
    begin
      Inc(Result);
      Inc(p);
    end;
  end;

begin
  { all fixed codes of 9 bits, with the smallest blocks; and all stored }
  fixedlen := Most(sourceLen + (sourceLen shr 3) + (sourceLen shr 8) + (sourceLen shr 9) + 4);
  storelen := Most(sourceLen + (sourceLen shr 5) + (sourceLen shr 7) + (sourceLen shr 11) + 7);
  if fixedlen > storelen then bound := fixedlen else bound := storelen;
  { the header and the end of gzip, unless it is known better }
  wraplen := 18;
  if not deflateStateCheck(strm) then
  begin
    s := strm^.state;
    case Abs(s^.wrap) of
      0: wraplen := 0;
      { zlib's is longer with a dictionary }
      1: if s^.strstart <> 0 then wraplen := 10 else wraplen := 6;
      2:
        { all that the header has in it }
        if s^.gzhead <> nil then
        begin
          if s^.gzhead^.extra <> nil then Inc(wraplen, 2 + s^.gzhead^.extra_len);
          Inc(wraplen, TextLength(s^.gzhead^.name));
          Inc(wraplen, TextLength(s^.gzhead^.comment));
          if s^.gzhead^.hcrc <> 0 then Inc(wraplen, 2);
        end;
    end;
  end;
  Result := Most(bound + wraplen);
end;

procedure putShortMSB(s: Pdeflate_state; b: LongWord);
begin
  put_byte(s, Byte(b shr 8));
  put_byte(s, Byte(b));
end;

{ as much as there is room for }
procedure flush_pending(strm: z_streamp);
var
  len: LongWord;
  s: Pdeflate_state;
begin
  s := strm^.state;
  bi_flush(s);
  { as much as waits, and as there is room for }
  len := Min(s^.pending, strm^.avail_out);
  if len = 0 then Exit;
  Move(s^.pending_out^, strm^.next_out^, len);
  Inc(strm^.next_out, len);
  Inc(s^.pending_out, len);
  Inc(strm^.total_out, len);
  Dec(strm^.avail_out, len);
  Dec(s^.pending, len);
  { all is out: it begins at the start again }
  if s^.pending = 0 then s^.pending_out := s^.pending_buf;
end;

{ The longest string that is as the one at strstart, of those from cur_match
  on back, if it is longer than prev_length. match_start is then where it is }
function longest_match(s: Pdeflate_state; cur_match: LongWord): LongWord;
var
  chain_length, limit, wmask: LongWord;
  scan, match: PByte;
  len, best_len, nice_match: LongInt;
  scan_start, scan_end: Word;
  diff: QWord;
  prev: PWord;
begin
  chain_length := s^.max_chain_length;
  scan := s^.window + s^.strstart;
  best_len := s^.prev_length;
  nice_match := s^.nice_match;
  { no further back than this }
  if s^.strstart > MAX_DIST(s) then limit := s^.strstart - MAX_DIST(s) else limit := NIL_;
  prev := s^.prev;
  wmask := s^.w_mask;
  { the first two bytes, and the last two of the best match }
  scan_start := unaligned(PWord(scan)^);
  scan_end := unaligned(PWord(scan + best_len - 1)^);
  { there is a good one already, so it does not look as hard }
  if s^.prev_length >= s^.good_match then chain_length := chain_length shr 2;
  { no longer than the text }
  if LongWord(nice_match) > s^.lookahead then nice_match := s^.lookahead;
  repeat
    match := s^.window + cur_match;
    { most are ruled out by these four bytes }
    if (unaligned(PWord(match + best_len - 1)^) = scan_end) and (unaligned(PWord(match)^) = scan_start) then
    begin
      len := 2;
      repeat
        { eight bytes at a time; the first bit that differs tells where }
        diff := LEtoN(unaligned(PQWord(scan + len)^)) xor LEtoN(unaligned(PQWord(match + len)^));
        if diff <> 0 then
        begin
          Inc(len, BsfQWord(diff) shr 3);
          Break;
        end;
        Inc(len, 8);
      until len >= MAX_MATCH;
      { the longest so far }
      if len > best_len then
      begin
        s^.match_start := cur_match;
        best_len := len;
        { long enough }
        if len >= nice_match then Break;
        scan_end := unaligned(PWord(scan + best_len - 1)^);
      end;
    end;
    { the next one with this hash, further back }
    cur_match := prev[cur_match and wmask];
    if cur_match <= limit then Break;
    Dec(chain_length);
  until chain_length = 0;
  if LongWord(best_len) <= s^.lookahead then Result := best_len else Result := s^.lookahead;
end;

procedure FLUSH_BLOCK_ONLY(s: Pdeflate_state; last: Boolean);
var buf: PByte;
begin
  { is the text of the block still in the window? }
  if s^.block_start >= 0 then buf := s^.window + s^.block_start else buf := nil;
  _tr_flush_block(s, buf, Int64(s^.strstart) - s^.block_start, last);
  s^.block_start := s^.strstart;
  flush_pending(s^.strm);
end;

{ How these four end: with the last block, or with what there is }
function finish_block(s: Pdeflate_state; flush: LongInt): block_state;
begin
  { the last block }
  if flush = Z_FINISH then
  begin
    FLUSH_BLOCK_ONLY(s, True);
    if s^.strm^.avail_out = 0 then Exit(block_state.finish_started);
    Exit(block_state.finish_done);
  end;
  { what was gathered, if there is anything }
  if s^.sym_next <> 0 then
  begin
    FLUSH_BLOCK_ONLY(s, False);
    if s^.strm^.avail_out = 0 then Exit(block_state.need_more);
  end;
  Result := block_state.block_done;
end;

{ Level 0. It copies from the input to the output directly, where it can }
function compress_stored(s: Pdeflate_state; flush: LongInt): block_state;
var
  strm: z_streamp;
  min_block, len, left, have, used: LongWord;
  last: Boolean;

  { moves the upper half of the window down }
  procedure SlideWindow;
  begin
    { the end of the window goes to its beginning }
    Dec(s^.strstart, s^.w_size);
    Move(s^.window[s^.w_size], s^.window^, s^.strstart);
    if s^.matches < 2 then Inc(s^.matches);
    if s^.insert > s^.strstart then s^.insert := s^.strstart;
  end;

begin
  strm := s^.strm;
  { smaller blocks only at the end, or if they must come out }
  min_block := Min(s^.pending_buf_size - 5, s^.w_size);
  last := False;
  used := strm^.avail_in;
  repeat
    { as long as a block can be }
    len := MAX_STORED;
    { the header, and the bits before it }
    have := LongWord(s^.bi_valid + 42) shr 3;
    { not even the header fits }
    if strm^.avail_out < have then Break;
    have := strm^.avail_out - have;
    left := Int64(s^.strstart) - s^.block_start;
    { no longer than what there is, and than there is room for }
    if len > QWord(left) + strm^.avail_in then len := left + strm^.avail_in;
    if len > have then len := have;
    { too small to be worth a block, unless it must come out }
    if (len < min_block) and (((len = 0) and (flush <> Z_FINISH)) or (flush = Z_NO_FLUSH) or
      (len <> left + strm^.avail_in)) then Break;
    last := (flush = Z_FINISH) and (len = left + strm^.avail_in);
    { a header only, and its length is filled in below }
    _tr_stored_block(s, nil, 0, last);
    { the length of what comes without going through pending_buf }
    s^.pending_buf[s^.pending - 4] := Byte(len);
    s^.pending_buf[s^.pending - 3] := Byte(len shr 8);
    s^.pending_buf[s^.pending - 2] := Byte(not len);
    s^.pending_buf[s^.pending - 1] := Byte((not len) shr 8);
    flush_pending(strm);
    { first what is in the window already }
    if left <> 0 then
    begin
      if left > len then left := len;
      Move(s^.window[s^.block_start], strm^.next_out^, left);
      Inc(strm^.next_out, left);
      Dec(strm^.avail_out, left);
      Inc(strm^.total_out, left);
      Inc(s^.block_start, left);
      Dec(len, left);
    end;
    { then straight from the input to the output }
    if len <> 0 then
    begin
      read_buf(strm, strm^.next_out, len);
      Inc(strm^.next_out, len);
      Dec(strm^.avail_out, len);
      Inc(strm^.total_out, len);
    end;
  until last;

  { The window gets what went past it, for a dictionary or another level }
  Dec(used, strm^.avail_in);
  if used <> 0 then
  begin
    { more than a window: only the end of it counts }
    if used >= s^.w_size then
    begin
      s^.matches := 2;
      Move((strm^.next_in - s^.w_size)^, s^.window^, s^.w_size);
      s^.strstart := s^.w_size;
      s^.insert := s^.strstart;
    end
    else
    begin
      { room for it, if there is not enough }
      if s^.window_size - s^.strstart <= used then SlideWindow;
      Move((strm^.next_in - used)^, s^.window[s^.strstart], used);
      Inc(s^.strstart, used);
      Inc(s^.insert, Min(used, s^.w_size - s^.insert));
    end;
    s^.block_start := s^.strstart;
  end;
  if s^.high_water < s^.strstart then s^.high_water := s^.strstart;

  { all is out }
  if last then
  begin
    s^.bi_used := 8;
    Exit(block_state.finish_done);
  end;
  { all that was asked for is out }
  if (flush <> Z_NO_FLUSH) and (flush <> Z_FINISH) and (strm^.avail_in = 0) and (s^.strstart = s^.block_start) then
    Exit(block_state.block_done);

  { there was not enough room: the window, as far as it goes }
  have := s^.window_size - s^.strstart;
  if (strm^.avail_in > have) and (s^.block_start >= s^.w_size) then
  begin
    Dec(s^.block_start, s^.w_size);
    SlideWindow;
    Inc(have, s^.w_size);
  end;
  { as much as there is, up to its end }
  if have > strm^.avail_in then have := strm^.avail_in;
  if have <> 0 then
  begin
    read_buf(strm, s^.window + s^.strstart, have);
    Inc(s^.strstart, have);
    Inc(s^.insert, Min(have, s^.w_size - s^.insert));
  end;
  if s^.high_water < s^.strstart then s^.high_water := s^.strstart;

  { and from there a block into pending_buf, if it is a big one or must be }
  have := LongWord(s^.bi_valid + 42) shr 3;
  have := Min(s^.pending_buf_size - have, MAX_STORED);
  min_block := Min(have, s^.w_size);
  left := Int64(s^.strstart) - s^.block_start;
  if (left >= min_block) or (((left <> 0) or (flush = Z_FINISH)) and (flush <> Z_NO_FLUSH) and
    (strm^.avail_in = 0) and (left <= have)) then
  begin
    { what fits, and whether that is all }
    len := Min(left, have);
    last := (flush = Z_FINISH) and (strm^.avail_in = 0) and (len = left);
    _tr_stored_block(s, s^.window + s^.block_start, len, last);
    Inc(s^.block_start, len);
    flush_pending(strm);
  end;
  { the last block is made, but it is not out yet }
  if last then
  begin
    s^.bi_used := 8;
    Exit(block_state.finish_started);
  end;
  Result := block_state.need_more;
end;

{ Levels 1 to 3: takes every match there is }
function compress_fast(s: Pdeflate_state; flush: LongInt): block_state;
var
  hash_head: LongWord;
  bflush: Boolean;
begin
  repeat
    { a match and the next string must be in the window as a whole }
    if s^.lookahead < MIN_LOOKAHEAD then
    begin
      fill_window(s);
      if (s^.lookahead < MIN_LOOKAHEAD) and (flush = Z_NO_FLUSH) then Exit(block_state.need_more);
      { all is done }
      if s^.lookahead = 0 then Break;
    end;
    hash_head := NIL_;
    if s^.lookahead >= MIN_MATCH then hash_head := insert_string(s, s^.strstart);
    { there is one with the same hash, and it is near enough }
    if (hash_head <> NIL_) and (s^.strstart - hash_head <= MAX_DIST(s)) then
      s^.match_length := longest_match(s, hash_head);
    { long enough: a match instead of bytes }
    if s^.match_length >= MIN_MATCH then
    begin
      bflush := _tr_tally_dist(s, s^.strstart - s^.match_start, s^.match_length - MIN_MATCH);
      Dec(s^.lookahead, s^.match_length);
      { max_lazy_match is here how long a match may be for putting in all
        strings it has }
      if (s^.match_length <= s^.max_lazy_match) and (s^.lookahead >= MIN_MATCH) then
      begin
        Dec(s^.match_length);
        repeat
          Inc(s^.strstart);
          insert_string(s, s^.strstart);
          Dec(s^.match_length);
        until s^.match_length = 0;
        Inc(s^.strstart);
      end
      else
      begin
        { a long one: its strings are left out, which is quicker }
        Inc(s^.strstart, s^.match_length);
        s^.match_length := 0;
      end;
    end
    else
    begin
      { no match: the byte itself }
      bflush := _tr_tally_lit(s, s^.window[s^.strstart]);
      Dec(s^.lookahead);
      Inc(s^.strstart);
    end;
    { the block is full }
    if bflush then
    begin
      FLUSH_BLOCK_ONLY(s, False);
      if s^.strm^.avail_out = 0 then Exit(block_state.need_more);
    end;
  until False;
  { the last strings are not in the table yet }
  s^.insert := Min(s^.strstart, MIN_MATCH - 1);
  Result := finish_block(s, flush);
end;

{ Levels 4 to 9: takes a match only if there is no better one at the next byte }
function compress_slow(s: Pdeflate_state; flush: LongInt): block_state;
var
  hash_head, max_insert: LongWord;
  bflush: Boolean;
begin
  repeat
    { a match and the next string must be in the window as a whole }
    if s^.lookahead < MIN_LOOKAHEAD then
    begin
      fill_window(s);
      if (s^.lookahead < MIN_LOOKAHEAD) and (flush = Z_NO_FLUSH) then Exit(block_state.need_more);
      { all is done }
      if s^.lookahead = 0 then Break;
    end;
    hash_head := NIL_;
    if s^.lookahead >= MIN_MATCH then hash_head := insert_string(s, s^.strstart);
    { the match of the byte before waits until this one is known }
    s^.prev_length := s^.match_length;
    s^.prev_match := s^.match_start;
    s^.match_length := MIN_MATCH - 1;
    { it looks further only if that one was not good enough }
    if (hash_head <> NIL_) and (s^.prev_length < s^.max_lazy_match) and
      (s^.strstart - hash_head <= MAX_DIST(s)) then
    begin
      s^.match_length := longest_match(s, hash_head);
      { a short one that is far away takes more bits than the bytes would }
      if (s^.match_length <= 5) and ((s^.strategy = Z_FILTERED) or
        ((s^.match_length = MIN_MATCH) and (s^.strstart - s^.match_start > TOO_FAR))) then
        s^.match_length := MIN_MATCH - 1;
    end;
    if (s^.prev_length >= MIN_MATCH) and (s^.match_length <= s^.prev_length) then
    begin
      { the one before it is }
      max_insert := s^.strstart + s^.lookahead - MIN_MATCH;
      bflush := _tr_tally_dist(s, s^.strstart - 1 - s^.prev_match, s^.prev_length - MIN_MATCH);
      Dec(s^.lookahead, s^.prev_length - 1);
      Dec(s^.prev_length, 2);
      { all strings of the match go into the table; the first two are there
        already }
      repeat
        Inc(s^.strstart);
        if s^.strstart <= max_insert then insert_string(s, s^.strstart);
        Dec(s^.prev_length);
      until s^.prev_length = 0;
      s^.match_available := False;
      s^.match_length := MIN_MATCH - 1;
      Inc(s^.strstart);
      if bflush then
      begin
        FLUSH_BLOCK_ONLY(s, False);
        if s^.strm^.avail_out = 0 then Exit(block_state.need_more);
      end;
    end
    else
    begin
      { of the one before, only its first byte }
      if s^.match_available and _tr_tally_lit(s, s^.window[s^.strstart - 1]) then FLUSH_BLOCK_ONLY(s, False);
      Inc(s^.strstart);
      Dec(s^.lookahead);
      if s^.match_available and (s^.strm^.avail_out = 0) then Exit(block_state.need_more);
      s^.match_available := True;
    end;
  until False;
  { the last byte still waits }
  if s^.match_available then
  begin
    _tr_tally_lit(s, s^.window[s^.strstart - 1]);
    s^.match_available := False;
  end;
  s^.insert := Min(s^.strstart, MIN_MATCH - 1);
  Result := finish_block(s, flush);
end;

{ Z_RLE: only the byte before, again and again }
function compress_rle(s: Pdeflate_state; flush: LongInt): block_state;
var
  bflush: Boolean;
  scan: PByte;
begin
  repeat
    { the longest match must be in the window as a whole }
    if s^.lookahead <= MAX_MATCH then
    begin
      fill_window(s);
      if (s^.lookahead <= MAX_MATCH) and (flush = Z_NO_FLUSH) then Exit(block_state.need_more);
      if s^.lookahead = 0 then Break;
    end;
    { how often the last byte comes again }
    s^.match_length := 0;
    if (s^.lookahead >= MIN_MATCH) and (s^.strstart > 0) then
    begin
      scan := s^.window + s^.strstart;
      while (s^.match_length < MAX_MATCH) and (s^.match_length < s^.lookahead) and
        (scan[s^.match_length] = scan[-1]) do Inc(s^.match_length);
    end;
    if s^.match_length >= MIN_MATCH then
    begin
      { a distance of 1 }
      bflush := _tr_tally_dist(s, 1, s^.match_length - MIN_MATCH);
      Dec(s^.lookahead, s^.match_length);
      Inc(s^.strstart, s^.match_length);
      s^.match_length := 0;
    end
    else
    begin
      bflush := _tr_tally_lit(s, s^.window[s^.strstart]);
      Dec(s^.lookahead);
      Inc(s^.strstart);
    end;
    if bflush then
    begin
      FLUSH_BLOCK_ONLY(s, False);
      if s^.strm^.avail_out = 0 then Exit(block_state.need_more);
    end;
  until False;
  s^.insert := 0;
  Result := finish_block(s, flush);
end;

{ Z_HUFFMAN_ONLY: no matches at all }
function compress_huff(s: Pdeflate_state; flush: LongInt): block_state;
var bflush: Boolean;
begin
  repeat
    { more text, or the end }
    if s^.lookahead = 0 then
    begin
      fill_window(s);
      if s^.lookahead = 0 then
      begin
        if flush = Z_NO_FLUSH then Exit(block_state.need_more);
        Break;
      end;
    end;
    s^.match_length := 0;
    { each byte by itself }
    bflush := _tr_tally_lit(s, s^.window[s^.strstart]);
    Dec(s^.lookahead);
    Inc(s^.strstart);
    if bflush then
    begin
      FLUSH_BLOCK_ONLY(s, False);
      if s^.strm^.avail_out = 0 then Exit(block_state.need_more);
    end;
  until False;
  s^.insert := 0;
  Result := finish_block(s, flush);
end;

function deflate(strm: z_streamp; flush: LongInt): LongInt;
var
  s: Pdeflate_state;
  old_flush: LongInt;
  header, level_flags: LongWord;
  beg, left, copy: SizeUInt;
  bstate: block_state;

  function Error(err: LongInt): LongInt;
  begin
    { the text for the error, and its number }
    strm^.msg := ERR_MSG(err);
    Result := err;
  end;

  { Is all out? If not, there must be another call before anything else }
  function Flushed: Boolean;
  begin
    flush_pending(strm);
    Result := s^.pending = 0;
    if not Result then s^.last_flush := -1;
  end;

  procedure HCRC_UPDATE;
  begin
    { what was added to the header since beg }
    if (s^.gzhead^.hcrc <> 0) and (s^.pending > beg) then
      strm^.adler := crc32(strm^.adler, s^.pending_buf + beg, s^.pending - beg);
  end;

  { with the 0 at its end; False if there is no room }
  function PutText(text: PByte): Boolean;
  var val: Byte;
  begin
    beg := s^.pending;
    repeat
      { no room: it goes out first }
      if s^.pending = s^.pending_buf_size then
      begin
        HCRC_UPDATE;
        if not Flushed then Exit(False);
        beg := 0;
      end;
      val := text[s^.gzindex];
      Inc(s^.gzindex);
      put_byte(s, val);
    until val = 0;
    HCRC_UPDATE;
    s^.gzindex := 0;
    Result := True;
  end;

  procedure PutLong(value: LongWord);
  begin
    { the lower half first }
    put_short(s, Word(value));
    put_short(s, value shr 16);
  end;

  procedure PutLevelAndSystem(os: Byte);
  begin
    { 2 for the best, 4 for the quickest }
    if s^.level = 9 then put_byte(s, 2)
    else if (s^.strategy >= Z_HUFFMAN_ONLY) or (s^.level < 2) then put_byte(s, 4)
    else put_byte(s, 0);
    put_byte(s, os);
  end;

const
  { Unix, as RFC 1952 has it }
  OS_CODE = 3;
begin
  { all that cannot be }
  if deflateStateCheck(strm) or (flush > Z_BLOCK) or (flush < 0) then Exit(Z_STREAM_ERROR);
  s := strm^.state;
  if (strm^.next_out = nil) or ((strm^.avail_in <> 0) and (strm^.next_in = nil)) or
    ((s^.status = FINISH_STATE) and (flush <> Z_FINISH)) then Exit(Error(Z_STREAM_ERROR));
  if strm^.avail_out = 0 then Exit(Error(Z_BUF_ERROR));
  old_flush := s^.last_flush;
  s^.last_flush := flush;

  { what is left from the last time goes first }
  if s^.pending <> 0 then
  begin
    flush_pending(strm);
    if strm^.avail_out = 0 then
    begin
      { so that the next call with the same flush is not an error }
      s^.last_flush := -1;
      Exit(Z_OK);
    end;
  end
  { nothing to do, and nothing new was asked for }
  else if (strm^.avail_in = 0) and (RANK(flush) <= RANK(old_flush)) and (flush <> Z_FINISH) then
    Exit(Error(Z_BUF_ERROR));
  { more text after the end }
  if (s^.status = FINISH_STATE) and (strm^.avail_in <> 0) then Exit(Error(Z_BUF_ERROR));

  { no header }
  if (s^.status = INIT_STATE) and (s^.wrap = 0) then s^.status := BUSY_STATE;
  if s^.status = INIT_STATE then
  begin
    { zlib's header }
    header := (Z_DEFLATED + ((s^.w_bits - 8) shl 4)) shl 8;
    { how hard it tried; nobody needs to know }
    if (s^.strategy >= Z_HUFFMAN_ONLY) or (s^.level < 2) then level_flags := 0
    else if s^.level < 6 then level_flags := 1
    else if s^.level = 6 then level_flags := 2
    else level_flags := 3;
    header := header or (level_flags shl 6);
    { the text begins with a dictionary, and the reader must have it too }
    if s^.strstart <> 0 then header := header or PRESET_DICT;
    { the whole number can be divided by 31 }
    Inc(header, 31 - (header mod 31));
    putShortMSB(s, header);
    { which dictionary it is }
    if s^.strstart <> 0 then
    begin
      putShortMSB(s, strm^.adler shr 16);
      putShortMSB(s, strm^.adler and $FFFF);
    end;
    strm^.adler := adler32(0, nil, 0);
    s^.status := BUSY_STATE;
    if not Flushed then Exit(Z_OK);
  end;

  if s^.status = GZIP_STATE then
  begin
    strm^.adler := crc32(0, nil, 0);
    { the two bytes gzip is known by, and the method }
    put_byte(s, 31);
    put_byte(s, 139);
    put_byte(s, 8);
    { the caller has nothing to say: an empty header }
    if s^.gzhead = nil then
    begin
      put_byte(s, 0);
      PutLong(0);
      PutLevelAndSystem(OS_CODE);
      s^.status := BUSY_STATE;
      if not Flushed then Exit(Z_OK);
    end
    else
    begin
      { which parts the header has }
      put_byte(s, Ord(s^.gzhead^.text <> 0) + Ord(s^.gzhead^.hcrc <> 0) * 2 + Ord(s^.gzhead^.extra <> nil) * 4 +
        Ord(s^.gzhead^.name <> nil) * 8 + Ord(s^.gzhead^.comment <> nil) * 16);
      PutLong(s^.gzhead^.time);
      PutLevelAndSystem(Byte(s^.gzhead^.os));
      if s^.gzhead^.extra <> nil then put_short(s, Word(s^.gzhead^.extra_len));
      if s^.gzhead^.hcrc <> 0 then strm^.adler := crc32(strm^.adler, s^.pending_buf, s^.pending);
      s^.gzindex := 0;
      s^.status := EXTRA_STATE;
    end;
  end;
  if s^.status = EXTRA_STATE then
  begin
    if s^.gzhead^.extra <> nil then
    begin
      beg := s^.pending;
      { extra bytes, as many as there is room for at a time }
      left := (s^.gzhead^.extra_len and $FFFF) - s^.gzindex;
      while s^.pending + left > s^.pending_buf_size do
      begin
        copy := s^.pending_buf_size - s^.pending;
        Move(s^.gzhead^.extra[s^.gzindex], s^.pending_buf[s^.pending], copy);
        s^.pending := s^.pending_buf_size;
        HCRC_UPDATE;
        Inc(s^.gzindex, copy);
        if not Flushed then Exit(Z_OK);
        beg := 0;
        Dec(left, copy);
      end;
      Move(s^.gzhead^.extra[s^.gzindex], s^.pending_buf[s^.pending], left);
      Inc(s^.pending, left);
      HCRC_UPDATE;
      s^.gzindex := 0;
    end;
    s^.status := NAME_STATE;
  end;
  if s^.status = NAME_STATE then
  begin
    if (s^.gzhead^.name <> nil) and not PutText(s^.gzhead^.name) then Exit(Z_OK);
    s^.status := COMMENT_STATE;
  end;
  if s^.status = COMMENT_STATE then
  begin
    if (s^.gzhead^.comment <> nil) and not PutText(s^.gzhead^.comment) then Exit(Z_OK);
    s^.status := HCRC_STATE;
  end;
  if s^.status = HCRC_STATE then
  begin
    { the checksum of the header }
    if s^.gzhead^.hcrc <> 0 then
    begin
      if (s^.pending + 2 > s^.pending_buf_size) and not Flushed then Exit(Z_OK);
      put_short(s, Word(strm^.adler));
      strm^.adler := crc32(0, nil, 0);
    end;
    s^.status := BUSY_STATE;
    if not Flushed then Exit(Z_OK);
  end;

  { is there anything to do? }
  if (strm^.avail_in <> 0) or (s^.lookahead <> 0) or ((flush <> Z_NO_FLUSH) and (s^.status <> FINISH_STATE)) then
  begin
    { the way that belongs to the level and the strategy }
    if s^.level = 0 then bstate := compress_stored(s, flush)
    else if s^.strategy = Z_HUFFMAN_ONLY then bstate := compress_huff(s, flush)
    else if s^.strategy = Z_RLE then bstate := compress_rle(s, flush)
    else if configuration_table[s^.level].func = compress_func.deflate_fast then bstate := compress_fast(s, flush)
    else bstate := compress_slow(s, flush);

    if (bstate = block_state.finish_started) or (bstate = block_state.finish_done) then s^.status := FINISH_STATE;
    { there is no more input, or no more room }
    if (bstate = block_state.need_more) or (bstate = block_state.finish_started) then
    begin
      if strm^.avail_out = 0 then s^.last_flush := -1;
      Exit(Z_OK);
    end;
    if bstate = block_state.block_done then
    begin
      if flush = Z_PARTIAL_FLUSH then
        _tr_align(s)
      else if flush <> Z_BLOCK then
      begin
        { an empty stored block: 0, 0, $FF, $FF at the end }
        _tr_stored_block(s, nil, 0, False);
        if flush = Z_FULL_FLUSH then
        begin
          { nothing before this may be copied from, so that one can begin to
            read here }
          CLEAR_HASH(s);
          if s^.lookahead = 0 then
          begin
            s^.strstart := 0;
            s^.block_start := 0;
            s^.insert := 0;
          end;
        end;
      end;
      flush_pending(strm);
      if strm^.avail_out = 0 then
      begin
        s^.last_flush := -1;
        Exit(Z_OK);
      end;
    end;
  end;

  { the end, only when it is asked for }
  if flush <> Z_FINISH then Exit(Z_OK);
  if s^.wrap <= 0 then Exit(Z_STREAM_END);
  if s^.wrap = 2 then
  begin
    { gzip has the sum and the length }
    PutLong(strm^.adler);
    PutLong(LongWord(strm^.total_in));
  end
  else
  begin
    { zlib has the sum only, the upper byte first }
    putShortMSB(s, strm^.adler shr 16);
    putShortMSB(s, strm^.adler and $FFFF);
  end;
  flush_pending(strm);
  { once only }
  if s^.wrap > 0 then s^.wrap := -s^.wrap;
  if s^.pending <> 0 then Result := Z_OK else Result := Z_STREAM_END;
end;

function deflateEnd(strm: z_streamp): LongInt;
var
  s: Pdeflate_state;
  status: LongInt;
begin
  if deflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  s := strm^.state;
  status := s^.status;
  { in the opposite order of how they came }
  ZFREE(strm, s^.pending_buf);
  ZFREE(strm, s^.head);
  ZFREE(strm, s^.prev);
  ZFREE(strm, s^.window);
  { so that a pointer to it that is left somewhere is not taken for good }
  s^.strm := nil;
  ZFREE(strm, s);
  strm^.state := nil;
  { there was more to come }
  if status = BUSY_STATE then Result := Z_DATA_ERROR else Result := Z_OK;
end;

function deflateCopy(dest, source: z_streamp): LongInt;
var
  ds, ss: Pdeflate_state;
  count: SizeUInt;
begin
  if deflateStateCheck(source) or (dest = nil) then Exit(Z_STREAM_ERROR);
  ss := source^.state;
  dest^ := source^;
  { until there is one, it has none: source must keep its own }
  dest^.state := nil;
  ds := ZALLOC(dest, 1, SizeOf(deflate_state));
  if ds = nil then Exit(Z_MEM_ERROR);
  dest^.state := ds;
  { all numbers at once, and then memory of its own }
  ds^ := ss^;
  ds^.strm := dest;
  ds^.window := ZALLOC(dest, ds^.w_size + WINDOW_PADDING, 2);
  ds^.prev := ZALLOC(dest, ds^.w_size, SizeOf(Word));
  ds^.head := ZALLOC(dest, ds^.hash_size, SizeOf(Word));
  ds^.pending_buf := ZALLOC(dest, ds^.lit_bufsize, 5);
  if (ds^.window = nil) or (ds^.prev = nil) or (ds^.head = nil) or (ds^.pending_buf = nil) then
  begin
    deflateEnd(dest);
    Exit(Z_MEM_ERROR);
  end;
  { only what was written is copied }
  FillChar(ds^.window^, (SizeInt(ds^.w_size) + WINDOW_PADDING) * 2, 0);
  Move(ss^.window^, ds^.window^, ss^.high_water);
  FillChar(ds^.prev^, SizeInt(ds^.w_size) * SizeOf(Word), 0);
  { how much of prev has anything in it }
  if ss^.slid or (ss^.strstart - ss^.insert > ds^.w_size) then count := ds^.w_size
  else count := ss^.strstart - ss^.insert;
  Move(ss^.prev^, ds^.prev^, count * SizeOf(Word));
  Move(ss^.head^, ds^.head^, SizeUInt(ds^.hash_size) * SizeOf(Word));
  { the pointers go to the same places in the copy }
  ds^.pending_out := ds^.pending_buf + (ss^.pending_out - ss^.pending_buf);
  Move(ss^.pending_out^, ds^.pending_out^, ss^.pending);
  ds^.d_buf := PWord(ds^.pending_buf + (ds^.lit_bufsize shl 1));
  ds^.l_buf := ds^.pending_buf + (ds^.lit_bufsize shl 2);
  Move(ss^.d_buf^, ds^.d_buf^, SizeUInt(ss^.sym_next) * SizeOf(Word));
  Move(ss^.l_buf^, ds^.l_buf^, ss^.sym_next);
  ds^.l_desc.dyn_tree := @ds^.dyn_ltree;
  ds^.d_desc.dyn_tree := @ds^.dyn_dtree;
  ds^.bl_desc.dyn_tree := @ds^.bl_tree;
  Result := Z_OK;
end;

{ ---- compress.c ---- }

function compress2(dest: PByte; var destLen: SizeInt; source: PByte; sourceLen: SizeInt; level: LongInt): LongInt;
const
  kMost = High(LongWord);
var
  stream: z_stream;
  err, flush: LongInt;
  left: SizeInt;
begin
  if (sourceLen < 0) or (destLen < 0) or ((sourceLen > 0) and (source = nil)) or ((destLen > 0) and (dest = nil)) then
    Exit(Z_STREAM_ERROR);
  { all of the room, in pieces that 32 bits can count }
  left := destLen;
  destLen := 0;
  stream := Default(z_stream);
  err := deflateInit(@stream, level);
  if err <> Z_OK then Exit(err);
  stream.next_out := dest;
  stream.next_in := source;
  repeat
    if stream.avail_out = 0 then
    begin
      stream.avail_out := Min(left, kMost);
      Dec(left, stream.avail_out);
    end;
    if stream.avail_in = 0 then
    begin
      stream.avail_in := Min(sourceLen, kMost);
      Dec(sourceLen, stream.avail_in);
    end;
    { the end, once all of the text was given }
    if sourceLen <> 0 then flush := Z_NO_FLUSH else flush := Z_FINISH;
    err := deflate(@stream, flush);
  until err <> Z_OK;
  { how much came }
  destLen := stream.next_out - dest;
  deflateEnd(@stream);
  if err = Z_STREAM_END then Result := Z_OK else Result := err;
end;

function compress(dest: PByte; var destLen: SizeInt; source: PByte; sourceLen: SizeInt): LongInt;
begin
  Result := compress2(dest, destLen, source, sourceLen, Z_DEFAULT_COMPRESSION);
end;

function compressBound(sourceLen: SizeUInt): SizeUInt;
begin
  { a little more than the text, for the headers of the blocks }
  Result := sourceLen + (sourceLen shr 12) + (sourceLen shr 14) + (sourceLen shr 25) + 13;
  { Chromium's: its hash finds a little less }
  Inc(Result, Result shr 7);
  { it was too large to be counted }
  if Result < sourceLen then Result := High(SizeUInt);
end;

initialization
  tr_static_init;
end.
