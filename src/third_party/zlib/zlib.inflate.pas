{ zlib.inflate - what was compressed, back as it was. Ported from
  third_party/zlib/inflate.h, .c, inftrees.h, .c, inffast.h, .c, uncompr.c,
  Chromium 150.0.7871.323, which has zlib 1.3.2. Copyright (C) 1995-2026 Mark
  Adler; Pascal version copyright (c) 2026 Andrew Christison. zlib licence, see
  licences/zlib.txt. This is an altered version, and not the original software.

    inflateInit(@strm);
    repeat
      strm.next_in and avail_in say what there is to read,
      strm.next_out and avail_out where it can go
      ret := inflate(@strm, Z_NO_FLUSH);
    until ret <> Z_OK;            Z_STREAM_END is the good end
    inflateEnd(@strm);

  See also zlib.zutil. What is different here:
  - inflate goes round for each state. C falls through from one to the next.
  - The two tables of the fixed codes are made when the program starts, and
    not written down.
  - inflateCodesUsed, for measuring only, is left out. }
unit zlib.inflate;

{$mode delphi}{$H+}{$Q-}{$R-}{$pointermath on}{$goto on}{$scopedenums on}

interface

uses zlib.zutil;

const
  { as many entries as the tables can have, which another program of zlib's
    has found out: for 286 codes with 10 bits, and for 30 with 9 }
  ENOUGH_LENS = 1332;
  ENOUGH_DISTS = 592;
  ENOUGH = ENOUGH_LENS + ENOUGH_DISTS;

type
  { one entry of a table that says what the next bits mean. op is
      0          a byte, which is val
      0000tttt   there is another table, with tttt bits, at val
      0001eeee   a length or a distance of val, and eeee more bits
      01100000   the end of the block
      01000000   there is no such code }
  code = record
    op: Byte;
    { how many bits this takes }
    bits: Byte;
    val: Word;
  end;
  Pcode = ^code;

  codetype = (CODES, LENS, DISTS);

  inflate_mode = (
    HEAD = 16180, { i: waiting for magic header }
    FLAGS,        { i: waiting for method and flags (gzip) }
    TIME,         { i: waiting for modification time (gzip) }
    OS,           { i: waiting for extra flags and operating system (gzip) }
    EXLEN,        { i: waiting for extra length (gzip) }
    EXTRA,        { i: waiting for extra bytes (gzip) }
    NAME,         { i: waiting for end of file name (gzip) }
    COMMENT,      { i: waiting for end of comment (gzip) }
    HCRC,         { i: waiting for header crc (gzip) }
    DICTID,       { i: waiting for dictionary check value }
    DICT,         { waiting for inflateSetDictionary call }
    TYPE_,        { i: waiting for type bits, including last-flag bit }
    TYPEDO,       { i: same, but skip check to exit inflate on new block }
    STORED,       { i: waiting for stored size (length and complement) }
    COPY_,        { i/o: same as COPY below, but only first time in }
    COPY,         { i/o: waiting for input or output to copy stored block }
    TABLE,        { i: waiting for dynamic block table lengths }
    LENLENS,      { i: waiting for code length code lengths }
    CODELENS,     { i: waiting for length/lit and distance code lengths }
    LEN_,         { i: same as LEN below, but only first time in }
    LEN,          { i: waiting for length/lit/eob code }
    LENEXT,       { i: waiting for length extra bits }
    DIST,         { i: waiting for distance code }
    DISTEXT,      { i: waiting for distance extra bits }
    MATCH,        { o: waiting for output space to copy string }
    LIT,          { o: waiting for output space to write literal }
    CHECK,        { i: waiting for 32-bit check value }
    LENGTH,       { i: waiting for 32-bit length (gzip) }
    DONE,         { finished check, done -- remain here until reset }
    BAD,          { got a data error -- remain here until reset }
    MEM,          { got an inflate() memory error -- remain here until reset }
    SYNC);        { looking for synchronization bytes to restart inflate() }

  { only for zlib itself, and its tests }
  inflate_state = record
    strm: z_streamp;
    mode: inflate_mode;
    { 1 if this is the last block }
    last: LongInt;
    { 0 for no header, 1 for zlib's, 2 for gzip's, 3 for either; and 4 for
      looking at the checksum }
    wrap: LongInt;
    havedict: LongInt;
    { of gzip's header; 0 for zlib's, -1 for none yet }
    flags: LongInt;
    { how far back a distance may go }
    dmax: LongWord;
    check: LongWord;
    total: QWord;
    head: gz_headerp;
    { what has come out last, for distances that go back further than the
      output there is now. It is a ring, and wnext the place for the next }
    wbits, wsize, whave, wnext: LongWord;
    window: PByte;
    { bits that have been read, but not used }
    hold: SizeUInt;
    bits: LongWord;
    { of what is being copied, or a byte }
    length, offset, extra: LongWord;
    lencode, distcode: Pcode;
    lenbits, distbits: LongWord;
    { for making these }
    ncode, nlen, ndist, have: LongWord;
    next: Pcode;
    lens: array[0..319] of Word;
    work: array[0..287] of Word;
    codes: array[0..ENOUGH - 1] of code;
    sane: Boolean;
    { for inflateMark: bits of the last code, and the length it had }
    back: LongInt;
    was: LongWord;
  end;
  Pinflate_state = ^inflate_state;

function inflateInit(strm: z_streamp): LongInt;
{ windowBits is
    8..15       for a zlib header, and a window of at most so many bits;
    0           for the one that header says
    -8..-15     for no header at all
    + 16        for a gzip header
    + 32        for either }
function inflateInit2(strm: z_streamp; windowBits: LongInt): LongInt;
{ In the end, data_type has the bits that were not used of the last byte, and 64
  if this is the last block, 128 right after one, and 256 behind the codes }
function inflate(strm: z_streamp; flush: LongInt): LongInt;
function inflateEnd(strm: z_streamp): LongInt;
{ for another stream with the same settings, and with others }
function inflateReset(strm: z_streamp): LongInt;
function inflateReset2(strm: z_streamp; windowBits: LongInt): LongInt;
{ the same, but what came before may still be copied from }
function inflateResetKeep(strm: z_streamp): LongInt;
{ after Z_NEED_DICT, or at any time without header }
function inflateSetDictionary(strm: z_streamp; dictionary: PByte; dictLength: LongWord): LongInt;
{ the last 32768 bytes; either may be nil }
function inflateGetDictionary(strm: z_streamp; dictionary: PByte; dictLength: PLongWord): LongInt;
{ gzip's header goes there as it is read }
function inflateGetHeader(strm: z_streamp; head: gz_headerp): LongInt;
{ skips to where somebody has flushed all }
function inflateSync(strm: z_streamp): LongInt;
function inflateSyncPoint(strm: z_streamp): Boolean;
function inflateCopy(dest, source: z_streamp): LongInt;
{ puts bits in front of the input }
function inflatePrime(strm: z_streamp; bits, value: LongInt): LongInt;
{ whether to look at checksums }
function inflateValidate(strm: z_streamp; check: Boolean): LongInt;
{ where the last code began, for making an index }
function inflateMark(strm: z_streamp): Int64;
{ always refuses: distances that go too far back are errors }
function inflateUndermine(strm: z_streamp; subvert: LongInt): LongInt;

{ All at once, with a zlib header. destLen is how much room there is, and then
  how much came }
function uncompress(dest: PByte; var destLen: SizeInt; source: PByte; sourceLen: SizeInt): LongInt;
{ sourceLen is then what was used of it }
function uncompress2(dest: PByte; var destLen: SizeInt; source: PByte; var sourceLen: SizeInt): LongInt;

{ Makes a table of bits^ bits for the codes with these lengths, and further
  ones for the longer codes behind it. table is then behind all of them, and
  bits as many as the first has. 0 if it was good, -1 if the lengths make no
  code, 1 if there is not enough room }
function inflate_table(kind: codetype; lens: PWord; codes: LongWord; var table: Pcode; var bits: LongWord;
  work: PWord): LongInt;

implementation

{ ---- inftrees.c ---- }

const
  MAXBITS = 15;

{ the codes are not written down: only their lengths are, and the rest follows }
function inflate_table(kind: codetype; lens: PWord; codes: LongWord; var table: Pcode; var bits: LongWord;
  work: PWord): LongInt;
const
  { lengths and distances, and how many more bits they have, plus 16 }
  lbase: array[0..30] of Word = (3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99,
    115, 131, 163, 195, 227, 258, 0, 0);
  lext: array[0..30] of Word = (16, 16, 16, 16, 16, 16, 16, 16, 17, 17, 17, 17, 18, 18, 18, 18, 19, 19, 19, 19, 20,
    20, 20, 20, 21, 21, 21, 21, 16, 68, 193);
  dbase: array[0..31] of Word = (1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025,
    1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577, 0, 0);
  dext: array[0..31] of Word = (16, 16, 16, 16, 17, 17, 18, 18, 19, 19, 20, 20, 21, 21, 22, 22, 23, 23, 24, 24, 25,
    25, 26, 26, 27, 27, 28, 28, 29, 29, 64, 64);
var
  { of the code we are at, and its number in the order of lengths }
  len, sym: LongWord;
  min, max: LongWord;
  { bits of the first table, of the one we are at, and those that lead to it }
  root, curr, drop: LongWord;
  { codes that are still free }
  left: LongInt;
  used, huff, incr, fill, low_, mask, match: LongWord;
  here: code;
  next: Pcode;
  base, extra: PWord;
  count, offs: array[0..MAXBITS] of Word;
begin
  { how many there are of each length }
  for len := 0 to MAXBITS do count[len] := 0;
  if codes > 0 then
    for sym := 0 to codes - 1 do Inc(count[lens[sym]]);

  { not more bits than the longest code has }
  root := bits;
  max := MAXBITS;
  while (max >= 1) and (count[max] = 0) do Dec(max);
  if root > max then root := max;
  if max = 0 then
  begin
    { There are none. This is allowed, and an error only when one comes }
    here.op := 64;
    here.bits := 1;
    here.val := 0;
    table[0] := here;
    table[1] := here;
    Inc(table, 2);
    bits := 1;
    Exit(0);
  end;
  { and not fewer than the shortest }
  min := 1;
  while (min < max) and (count[min] = 0) do Inc(min);
  if root < min then root := min;

  { too many, or too few? One alone may be, of a distance }
  left := 1;
  for len := 1 to MAXBITS do
  begin
    left := left shl 1;
    Dec(left, count[len]);
    if left < 0 then Exit(-1);
  end;
  if (left > 0) and ((kind = codetype.CODES) or (max <> 1)) then Exit(-1);

  { in the order of their lengths }
  offs[1] := 0;
  { where the codes of each length begin }
  for len := 1 to MAXBITS - 1 do offs[len + 1] := offs[len] + count[len];
  if codes > 0 then
    for sym := 0 to codes - 1 do
      if lens[sym] <> 0 then
      begin
        work[offs[lens[sym]]] := sym;
        Inc(offs[lens[sym]]);
      end;

  { Below match it is a byte, and match is the end of the block, or nothing;
    from there on it is a length or a distance }
  base := nil;
  extra := nil;
  match := 0;
  { which numbers mean what }
  case kind of
    codetype.CODES: match := 20;
    codetype.LENS:
      begin
        base := @lbase;
        extra := @lext;
        match := 257;
      end;
    codetype.DISTS:
      begin
        base := @dbase;
        extra := @dext;
      end;
  end;

  { the first code is 0 }
  huff := 0;
  sym := 0;
  len := min;
  next := table;
  curr := root;
  drop := 0;
  low_ := High(LongWord);
  { how many entries there are so far }
  used := LongWord(1) shl root;
  mask := used - 1;
  if ((kind = codetype.LENS) and (used > ENOUGH_LENS)) or ((kind = codetype.DISTS) and (used > ENOUGH_DISTS)) then
    Exit(1);

  repeat
    { how many bits it takes in this table }
    here.bits := len - drop;
    { a byte }
    if work[sym] + LongWord(1) < match then
    begin
      here.op := 0;
      here.val := work[sym];
    end
    { a length or a distance }
    else if work[sym] >= match then
    begin
      here.op := extra[work[sym] - match];
      here.val := base[work[sym] - match];
    end
    else
    begin
      { the end of the block }
      here.op := 32 + 64;
      here.val := 0;
    end;

    { in all places that end with these bits }
    incr := LongWord(1) shl (len - drop);
    fill := LongWord(1) shl curr;
    min := fill;
    repeat
      Dec(fill, incr);
      next[(huff shr drop) + fill] := here;
    until fill = 0;

    { the next code: one more, but the bits are the other way round }
    incr := LongWord(1) shl (len - 1);
    while huff and incr <> 0 do incr := incr shr 1;
    if incr <> 0 then huff := (huff and (incr - 1)) + incr else huff := 0;

    Inc(sym);
    Dec(count[len]);
    { all of this length are done }
    if count[len] = 0 then
    begin
      if len = max then Break;
      len := lens[work[sym]];
    end;

    { is another table needed? }
    if (len > root) and (huff and mask <> low_) then
    begin
      if drop = 0 then drop := root;
      Inc(next, min);
      { as big as the codes that are left need it }
      curr := len - drop;
      left := LongInt(1) shl curr;
      while curr + drop < max do
      begin
        Dec(left, count[curr + drop]);
        if left <= 0 then Break;
        Inc(curr);
        left := left shl 1;
      end;
      { there must be room for it }
      Inc(used, LongWord(1) shl curr);
      if ((kind = codetype.LENS) and (used > ENOUGH_LENS)) or ((kind = codetype.DISTS) and (used > ENOUGH_DISTS)) then
        Exit(1);
      { the entry in the first table says where the second one is }
      low_ := huff and mask;
      table[low_].op := curr;
      table[low_].bits := root;
      table[low_].val := next - table;
    end;
  until False;

  { the one place that is left when there is one code only }
  if huff <> 0 then
  begin
    here.op := 64;
    here.bits := len - drop;
    here.val := 0;
    next[huff] := here;
  end;
  Inc(table, used);
  bits := root;
  Result := 0;
end;

{ the codes of blocks that do not bring their own }
var
  fixed: array[0..543] of code;
  lenfix, distfix: Pcode;

procedure buildtables;
var
  sym, bits: LongWord;
  next: Pcode;
  lens, work: array[0..287] of Word;
begin
  { the lengths as the format has them }
  for sym := 0 to 143 do lens[sym] := 8;
  for sym := 144 to 255 do lens[sym] := 9;
  for sym := 256 to 279 do lens[sym] := 7;
  for sym := 280 to 287 do lens[sym] := 8;
  next := @fixed;
  lenfix := next;
  bits := 9;
  inflate_table(codetype.LENS, @lens, 288, next, bits, @work);
  { all distances have 5 bits }
  for sym := 0 to 31 do lens[sym] := 5;
  distfix := next;
  bits := 5;
  inflate_table(codetype.DISTS, @lens, 32, next, bits, @work);
end;

{ ---- inffast.c ---- }

const
  { A length and a distance take at most 48 bits, and make at most 258 bytes.
    With that much of both, nobody has to look each time }
  INFLATE_FAST_MIN_INPUT = 6;
  INFLATE_FAST_MIN_OUTPUT = 258;

{ start is what avail_out was when inflate began }
procedure inflate_fast(strm: z_streamp; start: LongWord);
label
  dolen, dodist;
var
  state: Pinflate_state;
  in_, last, out_, beg, end_, window, from: PByte;
  wsize, whave, wnext, bits, lmask, dmask, op, len, dist: LongWord;
  hold: SizeUInt;
  lcode, dcode, here: Pcode;

  procedure Fail(msg: PAnsiChar);
  begin
    strm^.msg := msg;
    state^.mode := inflate_mode.BAD;
  end;

begin
  state := strm^.state;
  in_ := strm^.next_in;
  { up to here there is enough input for one more round }
  last := in_ + (strm^.avail_in - (INFLATE_FAST_MIN_INPUT - 1));
  out_ := strm^.next_out;
  { where the output of this call begins }
  beg := out_ - (start - strm^.avail_out);
  end_ := out_ + (strm^.avail_out - (INFLATE_FAST_MIN_OUTPUT - 1));
  wsize := state^.wsize;
  whave := state^.whave;
  wnext := state^.wnext;
  window := state^.window;
  hold := state^.hold;
  bits := state^.bits;
  lcode := state^.lencode;
  dcode := state^.distcode;
  { for the bits of the first tables }
  lmask := (LongWord(1) shl state^.lenbits) - 1;
  dmask := (LongWord(1) shl state^.distbits) - 1;

  repeat
    { no code is longer than 15 bits }
    if bits < 15 then
    begin
      Inc(hold, SizeUInt(in_[0]) shl bits);
      Inc(hold, SizeUInt(in_[1]) shl (bits + 8));
      Inc(in_, 2);
      Inc(bits, 16);
    end;
    here := lcode + (hold and lmask);
  dolen:
    op := here^.bits;
    hold := hold shr op;
    Dec(bits, op);
    op := here^.op;
    { a byte }
    if op = 0 then
    begin
      out_^ := here^.val;
      Inc(out_);
    end
    { a length, with a few more bits }
    else if op and 16 <> 0 then
    begin
      len := here^.val;
      op := op and 15;
      if op <> 0 then
      begin
        if bits < op then
        begin
          Inc(hold, SizeUInt(in_^) shl bits);
          Inc(in_);
          Inc(bits, 8);
        end;
        Inc(len, LongWord(hold) and ((LongWord(1) shl op) - 1));
        hold := hold shr op;
        Dec(bits, op);
      end;
      if bits < 15 then
      begin
        Inc(hold, SizeUInt(in_[0]) shl bits);
        Inc(hold, SizeUInt(in_[1]) shl (bits + 8));
        Inc(in_, 2);
        Inc(bits, 16);
      end;
      here := dcode + (hold and dmask);
    dodist:
      { the code of the distance }
      op := here^.bits;
      hold := hold shr op;
      Dec(bits, op);
      op := here^.op;
      if op and 16 <> 0 then
      begin
        dist := here^.val;
        op := op and 15;
        { its extra bits }
        while bits < op do
        begin
          Inc(hold, SizeUInt(in_^) shl bits);
          Inc(in_);
          Inc(bits, 8);
        end;
        Inc(dist, LongWord(hold) and ((LongWord(1) shl op) - 1));
        hold := hold shr op;
        Dec(bits, op);
        { how much has come out in this call }
        op := out_ - beg;
        if dist > op then
        begin
          { it begins in the window }
          op := dist - op;
          if (op > whave) and state^.sane then
          begin
            Fail('invalid distance too far back');
            Break;
          end;
          from := window;
          if wnext = 0 then
          begin
            { at its end }
            Inc(from, wsize - op);
            if op < len then
            begin
              Dec(len, op);
              Move(from^, out_^, op);
              Inc(out_, op);
              from := out_ - dist;
            end;
          end
          else if wnext < op then
          begin
            { at its end, and goes on at its beginning }
            Inc(from, wsize + wnext - op);
            Dec(op, wnext);
            if op < len then
            begin
              Dec(len, op);
              Move(from^, out_^, op);
              Inc(out_, op);
              from := window;
              if wnext < len then
              begin
                op := wnext;
                Dec(len, op);
                Move(from^, out_^, op);
                Inc(out_, op);
                from := out_ - dist;
              end;
            end;
          end
          else
          begin
            { all in one piece }
            Inc(from, wnext - op);
            if op < len then
            begin
              Dec(len, op);
              Move(from^, out_^, op);
              Inc(out_, op);
              from := out_ - dist;
            end;
          end;
        end
        else
          from := out_ - dist;
        { They may overlap, and then what was just written is copied again. So
          this must not be Move }
        while len > 2 do
        begin
          out_[0] := from[0];
          out_[1] := from[1];
          out_[2] := from[2];
          Inc(out_, 3);
          Inc(from, 3);
          Dec(len, 3);
        end;
        if len > 0 then
        begin
          out_[0] := from[0];
          if len > 1 then out_[1] := from[1];
          Inc(out_, len);
        end;
      end
      { a longer code, from a second table }
      else if op and 64 = 0 then
      begin
        here := dcode + here^.val + (hold and ((LongWord(1) shl op) - 1));
        goto dodist;
      end
      else
      begin
        Fail('invalid distance code');
        Break;
      end;
    end
    { a longer code, from a second table }
    else if op and 64 = 0 then
    begin
      here := lcode + here^.val + (hold and ((LongWord(1) shl op) - 1));
      goto dolen;
    end
    { the end of the block }
    else if op and 32 <> 0 then
    begin
      state^.mode := inflate_mode.TYPE_;
      Break;
    end
    else
    begin
      Fail('invalid literal/length code');
      Break;
    end;
  until (in_ >= last) or (out_ >= end_);

  { bytes that were not used go back }
  len := bits shr 3;
  Dec(in_, len);
  Dec(bits, len shl 3);
  hold := hold and ((SizeUInt(1) shl bits) - 1);
  strm^.next_in := in_;
  strm^.next_out := out_;
  strm^.avail_in := (INFLATE_FAST_MIN_INPUT - 1) + (last - in_);
  strm^.avail_out := (INFLATE_FAST_MIN_OUTPUT - 1) + (end_ - out_);
  state^.hold := hold;
  state^.bits := bits;
end;

{ ---- inflate.c ---- }

{ is this a stream inflateInit has made? }
function inflateStateCheck(strm: z_streamp): Boolean;
var state: Pinflate_state;
begin
  if (strm = nil) or not Assigned(strm^.zalloc) or not Assigned(strm^.zfree) then Exit(True);
  state := strm^.state;
  Result := (state = nil) or (state^.strm <> strm) or (Ord(state^.mode) < Ord(inflate_mode.HEAD)) or
    (Ord(state^.mode) > Ord(inflate_mode.SYNC));
end;

function inflateResetKeep(strm: z_streamp): LongInt;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  { nothing was read, and nothing came out }
  strm^.total_in := 0;
  strm^.total_out := 0;
  state^.total := 0;
  strm^.msg := nil;
  strm^.data_type := 0;
  if state^.wrap <> 0 then strm^.adler := state^.wrap and 1;
  state^.mode := inflate_mode.HEAD;
  state^.last := 0;
  state^.havedict := 0;
  state^.flags := -1;
  { as far as any distance can go }
  state^.dmax := 32768;
  state^.head := nil;
  state^.hold := 0;
  state^.bits := 0;
  state^.next := @state^.codes;
  state^.lencode := state^.next;
  state^.distcode := state^.next;
  state^.sane := True;
  state^.back := -1;
  Result := Z_OK;
end;

function inflateReset(strm: z_streamp): LongInt;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  { the window is empty }
  state^.wsize := 0;
  state^.whave := 0;
  state^.wnext := 0;
  Result := inflateResetKeep(strm);
end;

function inflateReset2(strm: z_streamp; windowBits: LongInt): LongInt;
var
  state: Pinflate_state;
  wrap: LongInt;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  { no header }
  if windowBits < 0 then
  begin
    if windowBits < -15 then Exit(Z_STREAM_ERROR);
    wrap := 0;
    windowBits := -windowBits;
  end
  else
  begin
    { 1, 2 or 3; and 4, for the checksum }
    wrap := (windowBits shr 4) + 5;
    { the bits above say which header, and are not needed any more }
    if windowBits < 48 then windowBits := windowBits and 15;
  end;
  if (windowBits <> 0) and ((windowBits < 8) or (windowBits > 15)) then Exit(Z_STREAM_ERROR);
  { another size needs another window }
  if (state^.window <> nil) and (state^.wbits <> LongWord(windowBits)) then
  begin
    ZFREE(strm, state^.window);
    state^.window := nil;
  end;
  state^.wrap := wrap;
  state^.wbits := windowBits;
  Result := inflateReset(strm);
end;

function inflateInit2(strm: z_streamp; windowBits: LongInt): LongInt;
var state: Pinflate_state;
begin
  if strm = nil then Exit(Z_STREAM_ERROR);
  strm^.msg := nil;
  z_default_memory(strm);
  state := ZALLOC(strm, 1, SizeOf(inflate_state));
  if state = nil then Exit(Z_MEM_ERROR);
  { nothing in it yet }
  FillChar(state^, SizeOf(inflate_state), 0);
  strm^.state := state;
  state^.strm := strm;
  state^.mode := inflate_mode.HEAD;
  state^.check := 1;
  Result := inflateReset2(strm, windowBits);
  if Result <> Z_OK then
  begin
    { it did not work, so there is no state }
    ZFREE(strm, state);
    strm^.state := nil;
  end;
end;

function inflateInit(strm: z_streamp): LongInt;
begin
  Result := inflateInit2(strm, MAX_WBITS);
end;

function inflatePrime(strm: z_streamp; bits, value: LongInt): LongInt;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  if bits = 0 then Exit(Z_OK);
  state := strm^.state;
  if bits < 0 then
  begin
    { forgets those there are }
    state^.hold := 0;
    state^.bits := 0;
    Exit(Z_OK);
  end;
  if (bits > 16) or (state^.bits + LongWord(bits) > 32) then Exit(Z_STREAM_ERROR);
  { only so many bits of it }
  value := value and ((LongInt(1) shl bits) - 1);
  Inc(state^.hold, SizeUInt(value) shl state^.bits);
  Inc(state^.bits, LongWord(bits));
  Result := Z_OK;
end;

{ Puts the last copy bytes before end_ into the window, which is made only when
  this is called: most streams come in one piece, and do without it. False if
  there is no memory }
function updatewindow(strm: z_streamp; end_: PByte; copy: LongWord): Boolean;
var
  state: Pinflate_state;
  dist: LongWord;
begin
  state := strm^.state;
  if state^.window = nil then
  begin
    state^.window := ZALLOC(strm, LongWord(1) shl state^.wbits, 1);
    if state^.window = nil then Exit(False);
    { Nothing reads what was not written, but that is easier to see so }
    FillChar(state^.window^, LongWord(1) shl state^.wbits, 0);
  end;
  { it is new, or was emptied }
  if state^.wsize = 0 then
  begin
    state^.wsize := LongWord(1) shl state^.wbits;
    state^.wnext := 0;
    state^.whave := 0;
  end;
  { more than fits: only the end of it }
  if copy >= state^.wsize then
  begin
    Move((end_ - state^.wsize)^, state^.window^, state^.wsize);
    state^.wnext := 0;
    state^.whave := state^.wsize;
  end
  else
  begin
    { up to the end of the ring, and then from its beginning }
    dist := state^.wsize - state^.wnext;
    if dist > copy then dist := copy;
    if dist > 0 then Move((end_ - copy)^, state^.window[state^.wnext], dist);
    Dec(copy, dist);
    if copy <> 0 then
    begin
      Move((end_ - copy)^, state^.window^, copy);
      state^.wnext := copy;
      state^.whave := state^.wsize;
    end
    else
    begin
      Inc(state^.wnext, dist);
      if state^.wnext = state^.wsize then state^.wnext := 0;
      if state^.whave < state^.wsize then Inc(state^.whave, dist);
    end;
  end;
  Result := True;
end;

function inflate(strm: z_streamp; flush: LongInt): LongInt;
label
  inf_leave;
const
  { the lengths of the code lengths come in this order }
  order: array[0..18] of Byte = (16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15);
var
  state: Pinflate_state;
  next, put, from: PByte;
  have, left, bits, in_, out_, copy, len: LongWord;
  hold: SizeUInt;
  here, last: code;
  ret: LongInt;

  { the numbers that are used all the time, out of the records and back }
  procedure LOAD;
  begin
    put := strm^.next_out;
    left := strm^.avail_out;
    next := strm^.next_in;
    have := strm^.avail_in;
    hold := state^.hold;
    bits := state^.bits;
  end;

  procedure RESTORE;
  begin
    strm^.next_out := put;
    strm^.avail_out := left;
    strm^.next_in := next;
    strm^.avail_in := have;
    state^.hold := hold;
    state^.bits := bits;
  end;

  procedure Fail(msg: PAnsiChar);
  begin
    { it stays there until it is reset }
    strm^.msg := msg;
    state^.mode := inflate_mode.BAD;
  end;

  { one more byte; False if there is none }
  function PULLBYTE: Boolean; inline;
  begin
    if have = 0 then Exit(False);
    Dec(have);
    Inc(hold, SizeUInt(next^) shl bits);
    Inc(next);
    Inc(bits, 8);
    Result := True;
  end;

  function NEEDBITS(n: LongWord): Boolean;
  begin
    while bits < n do
      if not PULLBYTE then Exit(False);
    Result := True;
  end;

  function BITS_(n: LongWord): LongWord; inline;
  begin
    { looks at n bits, and does not use them }
    Result := LongWord(hold) and ((LongWord(1) shl n) - 1);
  end;

  procedure DROPBITS(n: LongWord); inline;
  begin
    hold := hold shr n;
    Dec(bits, n);
  end;

  procedure INITBITS; inline;
  begin
    hold := 0;
    bits := 0;
  end;

  procedure BYTEBITS;
  begin
    { the rest of the byte is left out }
    DROPBITS(bits and 7);
  end;

  { does gzip's header have this, and should it be looked at? }
  function CheckHeader: Boolean;
  begin
    Result := (state^.flags and $0200 <> 0) and (state^.wrap and 4 <> 0);
  end;

  { the lowest bytes of what was read, for the checksum of that header }
  procedure CRCn(n: LongInt);
  var hbuf: LongWord;
  begin
    hbuf := NtoLE(LongWord(hold));
    state^.check := crc32(state^.check, @hbuf, n);
  end;

  function UPDATE_CHECK(buf: PByte; len: LongWord): LongWord;
  begin
    { gzip has one sum, and zlib another }
    if state^.flags <> 0 then Result := crc32(state^.check, buf, len) else Result := adler32(state^.check, buf, len);
  end;

  { A name or a comment, which ends with a 0. False if that has not come }
  function CopyText(dest: PByte; max: LongWord): Boolean;
  begin
    if have = 0 then Exit(False);
    copy := 0;
    repeat
      len := next[copy];
      Inc(copy);
      if (dest <> nil) and (state^.length < max) then
      begin
        dest[state^.length] := len;
        Inc(state^.length);
      end;
    until (len = 0) or (copy >= have);
    if CheckHeader then state^.check := crc32(state^.check, next, copy);
    Dec(have, copy);
    Inc(next, copy);
    Result := len = 0;
  end;

  { the next code, from a table and maybe a second one }
  function Decode(table: Pcode; tablebits: LongWord): Boolean;
  begin
    repeat
      here := table[BITS_(tablebits)];
      { are all its bits there? }
      if here.bits <= bits then Break;
      if not PULLBYTE then Exit(False);
    until False;
    { it leads into a second table }
    if (here.op <> 0) and (here.op and $F0 = 0) then
    begin
      last := here;
      repeat
        here := table[last.val + (BITS_(LongWord(last.bits) + last.op) shr last.bits)];
        if LongWord(last.bits) + here.bits <= bits then Break;
        if not PULLBYTE then Exit(False);
      until False;
      DROPBITS(last.bits);
      Inc(state^.back, last.bits);
    end;
    DROPBITS(here.bits);
    Inc(state^.back, here.bits);
    Result := True;
  end;

begin
  if inflateStateCheck(strm) or (strm^.next_out = nil) or ((strm^.next_in = nil) and (strm^.avail_in <> 0)) then
    Exit(Z_STREAM_ERROR);
  state := strm^.state;
  { it has already stopped there once }
  if state^.mode = inflate_mode.TYPE_ then state^.mode := inflate_mode.TYPEDO;
  LOAD;
  in_ := have;
  out_ := left;
  ret := Z_OK;
  repeat
    case state^.mode of
      inflate_mode.HEAD:
        begin
          { no header at all }
          if state^.wrap = 0 then
          begin
            state^.mode := inflate_mode.TYPEDO;
            Continue;
          end;
          if not NEEDBITS(16) then goto inf_leave;
          { the two bytes gzip is known by }
          if (state^.wrap and 2 <> 0) and (hold = $8B1F) then
          begin
            if state^.wbits = 0 then state^.wbits := 15;
            state^.check := crc32(0, nil, 0);
            CRCn(2);
            INITBITS;
            state^.mode := inflate_mode.FLAGS;
            Continue;
          end;
          if state^.head <> nil then state^.head^.done := -1;
          { zlib's header can be divided by 31 }
          if (state^.wrap and 1 = 0) or (((BITS_(8) shl 8) + (hold shr 8)) mod 31 <> 0) then
          begin
            Fail('incorrect header check');
            Continue;
          end;
          if BITS_(4) <> Z_DEFLATED then
          begin
            Fail('unknown compression method');
            Continue;
          end;
          DROPBITS(4);
          { the size of the window }
          len := BITS_(4) + 8;
          if state^.wbits = 0 then state^.wbits := len;
          if (len > 15) or (len > state^.wbits) then
          begin
            Fail('invalid window size');
            Continue;
          end;
          state^.dmax := LongWord(1) shl len;
          state^.flags := 0;
          state^.check := adler32(0, nil, 0);
          strm^.adler := state^.check;
          { does it need a dictionary? }
          if hold and $200 <> 0 then state^.mode := inflate_mode.DICTID else state^.mode := inflate_mode.TYPE_;
          INITBITS;
        end;

      inflate_mode.FLAGS:
        begin
          if not NEEDBITS(16) then goto inf_leave;
          state^.flags := LongInt(hold);
          { there is no other method }
          if state^.flags and $FF <> Z_DEFLATED then
          begin
            Fail('unknown compression method');
            Continue;
          end;
          { bits that nobody knows the meaning of }
          if state^.flags and $E000 <> 0 then
          begin
            Fail('unknown header flags set');
            Continue;
          end;
          if state^.head <> nil then state^.head^.text := (hold shr 8) and 1;
          if CheckHeader then CRCn(2);
          INITBITS;
          state^.mode := inflate_mode.TIME;
        end;

      inflate_mode.TIME:
        begin
          if not NEEDBITS(32) then goto inf_leave;
          if state^.head <> nil then state^.head^.time := LongWord(hold);
          if CheckHeader then CRCn(4);
          INITBITS;
          state^.mode := inflate_mode.OS;
        end;

      inflate_mode.OS:
        begin
          if not NEEDBITS(16) then goto inf_leave;
          if state^.head <> nil then
          begin
            state^.head^.xflags := hold and $FF;
            state^.head^.os := hold shr 8;
          end;
          if CheckHeader then CRCn(2);
          INITBITS;
          state^.mode := inflate_mode.EXLEN;
        end;

      inflate_mode.EXLEN:
        begin
          { are there extra bytes, and how many? }
          if state^.flags and $0400 <> 0 then
          begin
            if not NEEDBITS(16) then goto inf_leave;
            state^.length := hold;
            if state^.head <> nil then state^.head^.extra_len := hold;
            if CheckHeader then CRCn(2);
            INITBITS;
          end
          else if state^.head <> nil then
            state^.head^.extra := nil;
          state^.mode := inflate_mode.EXTRA;
        end;

      inflate_mode.EXTRA:
        begin
          if state^.flags and $0400 <> 0 then
          begin
            copy := state^.length;
            if copy > have then copy := have;
            if copy <> 0 then
            begin
              if (state^.head <> nil) and (state^.head^.extra <> nil) then
              begin
                { as much of it as there is room for }
                len := state^.head^.extra_len - state^.length;
                if len < state^.head^.extra_max then
                  if len + copy > state^.head^.extra_max then
                    Move(next^, state^.head^.extra[len], state^.head^.extra_max - len)
                  else
                    Move(next^, state^.head^.extra[len], copy);
              end;
              if CheckHeader then state^.check := crc32(state^.check, next, copy);
              Dec(have, copy);
              Inc(next, copy);
              Dec(state^.length, copy);
            end;
            { there will be more of them }
            if state^.length <> 0 then goto inf_leave;
          end;
          state^.length := 0;
          state^.mode := inflate_mode.NAME;
        end;

      inflate_mode.NAME:
        begin
          { the name of the file, if it has one }
          if state^.flags and $0800 <> 0 then
          begin
            if state^.head = nil then
            begin
              if not CopyText(nil, 0) then goto inf_leave;
            end
            else if not CopyText(state^.head^.name, state^.head^.name_max) then
              goto inf_leave;
          end
          else if state^.head <> nil then
            state^.head^.name := nil;
          state^.length := 0;
          state^.mode := inflate_mode.COMMENT;
        end;

      inflate_mode.COMMENT:
        begin
          { a comment, if it has one }
          if state^.flags and $1000 <> 0 then
          begin
            if state^.head = nil then
            begin
              if not CopyText(nil, 0) then goto inf_leave;
            end
            else if not CopyText(state^.head^.comment, state^.head^.comm_max) then
              goto inf_leave;
          end
          else if state^.head <> nil then
            state^.head^.comment := nil;
          state^.mode := inflate_mode.HCRC;
        end;

      inflate_mode.HCRC:
        begin
          { the checksum of the header, if it has one }
          if state^.flags and $0200 <> 0 then
          begin
            if not NEEDBITS(16) then goto inf_leave;
            if (state^.wrap and 4 <> 0) and (hold <> state^.check and $FFFF) then
            begin
              Fail('header crc mismatch');
              Continue;
            end;
            INITBITS;
          end;
          { the caller can use the header now }
          if state^.head <> nil then
          begin
            state^.head^.hcrc := (state^.flags shr 9) and 1;
            state^.head^.done := 1;
          end;
          state^.check := crc32(0, nil, 0);
          strm^.adler := state^.check;
          state^.mode := inflate_mode.TYPE_;
        end;

      inflate_mode.DICTID:
        begin
          if not NEEDBITS(32) then goto inf_leave;
          { which dictionary it wants }
          state^.check := SwapEndian(LongWord(hold));
          strm^.adler := state^.check;
          INITBITS;
          state^.mode := inflate_mode.DICT;
        end;

      inflate_mode.DICT:
        begin
          { the caller must give it first }
          if state^.havedict = 0 then
          begin
            RESTORE;
            Exit(Z_NEED_DICT);
          end;
          state^.check := adler32(0, nil, 0);
          strm^.adler := state^.check;
          state^.mode := inflate_mode.TYPE_;
        end;

      inflate_mode.TYPE_, inflate_mode.TYPEDO:
        begin
          if (state^.mode = inflate_mode.TYPE_) and ((flush = Z_BLOCK) or (flush = Z_TREES)) then goto inf_leave;
          { that was the last block }
          if state^.last <> 0 then
          begin
            BYTEBITS;
            state^.mode := inflate_mode.CHECK;
            Continue;
          end;
          { is this the last one, and of which kind is it? }
          if not NEEDBITS(3) then goto inf_leave;
          state^.last := BITS_(1);
          DROPBITS(1);
          case BITS_(2) of
            0: state^.mode := inflate_mode.STORED;
            1:
              begin
                { the fixed codes }
                state^.lencode := lenfix;
                state^.lenbits := 9;
                state^.distcode := distfix;
                state^.distbits := 5;
                state^.mode := inflate_mode.LEN_;
                if flush = Z_TREES then
                begin
                  DROPBITS(2);
                  goto inf_leave;
                end;
              end;
            2: state^.mode := inflate_mode.TABLE;
            3: Fail('invalid block type');
          end;
          DROPBITS(2);
        end;

      inflate_mode.STORED:
        begin
          BYTEBITS;
          if not NEEDBITS(32) then goto inf_leave;
          { the length comes twice, the second time with all bits turned over }
          if hold and $FFFF <> ((hold shr 16) and $FFFF) xor $FFFF then
          begin
            Fail('invalid stored block lengths');
            Continue;
          end;
          state^.length := hold and $FFFF;
          INITBITS;
          state^.mode := inflate_mode.COPY_;
          if flush = Z_TREES then goto inf_leave;
        end;

      inflate_mode.COPY_, inflate_mode.COPY:
        begin
          state^.mode := inflate_mode.COPY;
          copy := state^.length;
          if copy <> 0 then
          begin
            { as much as there is, and as there is room for }
            if copy > have then copy := have;
            if copy > left then copy := left;
            if copy = 0 then goto inf_leave;
            Move(next^, put^, copy);
            Dec(have, copy);
            Inc(next, copy);
            Dec(left, copy);
            Inc(put, copy);
            Dec(state^.length, copy);
            Continue;
          end;
          state^.mode := inflate_mode.TYPE_;
        end;

      inflate_mode.TABLE:
        begin
          if not NEEDBITS(14) then goto inf_leave;
          { how many codes of each kind there are }
          state^.nlen := BITS_(5) + 257;
          DROPBITS(5);
          state^.ndist := BITS_(5) + 1;
          DROPBITS(5);
          state^.ncode := BITS_(4) + 4;
          DROPBITS(4);
          if (state^.nlen > 286) or (state^.ndist > 30) then
          begin
            Fail('too many length or distance symbols');
            Continue;
          end;
          state^.have := 0;
          state^.mode := inflate_mode.LENLENS;
        end;

      inflate_mode.LENLENS:
        begin
          while state^.have < state^.ncode do
          begin
            if not NEEDBITS(3) then goto inf_leave;
            state^.lens[order[state^.have]] := BITS_(3);
            Inc(state^.have);
            DROPBITS(3);
          end;
          { those that were not sent are not used }
          while state^.have < 19 do
          begin
            state^.lens[order[state^.have]] := 0;
            Inc(state^.have);
          end;
          state^.next := @state^.codes;
          state^.lencode := state^.next;
          state^.distcode := state^.next;
          state^.lenbits := 7;
          { the code in which the lengths are written }
          ret := inflate_table(codetype.CODES, @state^.lens, 19, state^.next, state^.lenbits, @state^.work);
          if ret <> 0 then
          begin
            Fail('invalid code lengths set');
            Continue;
          end;
          state^.have := 0;
          state^.mode := inflate_mode.CODELENS;
        end;

      inflate_mode.CODELENS:
        begin
          while state^.have < state^.nlen + state^.ndist do
          begin
            repeat
              here := state^.lencode[BITS_(state^.lenbits)];
              if here.bits <= bits then Break;
              if not PULLBYTE then goto inf_leave;
            until False;
            { a length }
            if here.val < 16 then
            begin
              DROPBITS(here.bits);
              state^.lens[state^.have] := here.val;
              Inc(state^.have);
              Continue;
            end;
            { the same again, or many zeros }
            if here.val = 16 then
            begin
              if not NEEDBITS(LongWord(here.bits) + 2) then goto inf_leave;
              DROPBITS(here.bits);
              { there is none before it }
              if state^.have = 0 then
              begin
                Fail('invalid bit length repeat');
                Break;
              end;
              len := state^.lens[state^.have - 1];
              copy := 3 + BITS_(2);
              DROPBITS(2);
            end
            else if here.val = 17 then
            begin
              if not NEEDBITS(LongWord(here.bits) + 3) then goto inf_leave;
              DROPBITS(here.bits);
              len := 0;
              copy := 3 + BITS_(3);
              DROPBITS(3);
            end
            else
            begin
              if not NEEDBITS(LongWord(here.bits) + 7) then goto inf_leave;
              DROPBITS(here.bits);
              len := 0;
              copy := 11 + BITS_(7);
              DROPBITS(7);
            end;
            { more than there are codes }
            if state^.have + copy > state^.nlen + state^.ndist then
            begin
              Fail('invalid bit length repeat');
              Break;
            end;
            while copy <> 0 do
            begin
              state^.lens[state^.have] := len;
              Inc(state^.have);
              Dec(copy);
            end;
          end;
          if state^.mode = inflate_mode.BAD then Continue;
          { without an end the block would never stop }
          if state^.lens[256] = 0 then
          begin
            Fail('invalid code -- missing end-of-block');
            Continue;
          end;
          { for other sizes than 10 and 9, ENOUGH must be others too }
          state^.next := @state^.codes;
          state^.lencode := state^.next;
          state^.lenbits := 10;
          ret := inflate_table(codetype.LENS, @state^.lens, state^.nlen, state^.next, state^.lenbits, @state^.work);
          if ret <> 0 then
          begin
            Fail('invalid literal/lengths set');
            Continue;
          end;
          { the table for distances is behind the other }
          state^.distcode := state^.next;
          state^.distbits := 9;
          ret := inflate_table(codetype.DISTS, @state^.lens[state^.nlen], state^.ndist, state^.next, state^.distbits,
            @state^.work);
          if ret <> 0 then
          begin
            Fail('invalid distances set');
            Continue;
          end;
          state^.mode := inflate_mode.LEN_;
          if flush = Z_TREES then goto inf_leave;
        end;

      inflate_mode.LEN_, inflate_mode.LEN:
        begin
          state^.mode := inflate_mode.LEN;
          { enough of both: the quick way }
          if (have >= INFLATE_FAST_MIN_INPUT) and (left >= INFLATE_FAST_MIN_OUTPUT) then
          begin
            RESTORE;
            inflate_fast(strm, out_);
            LOAD;
            if state^.mode = inflate_mode.TYPE_ then state^.back := -1;
            Continue;
          end;
          state^.back := 0;
          { one code at a time, with care }
          if not Decode(state^.lencode, state^.lenbits) then goto inf_leave;
          state^.length := here.val;
          if here.op = 0 then
          begin
            state^.mode := inflate_mode.LIT;
            Continue;
          end;
          { the end of the block }
          if here.op and 32 <> 0 then
          begin
            state^.back := -1;
            state^.mode := inflate_mode.TYPE_;
            Continue;
          end;
          if here.op and 64 <> 0 then
          begin
            Fail('invalid literal/length code');
            Continue;
          end;
          state^.extra := here.op and 15;
          state^.mode := inflate_mode.LENEXT;
        end;

      inflate_mode.LENEXT:
        begin
          { the extra bits of the length }
          if state^.extra <> 0 then
          begin
            if not NEEDBITS(state^.extra) then goto inf_leave;
            Inc(state^.length, BITS_(state^.extra));
            DROPBITS(state^.extra);
            Inc(state^.back, state^.extra);
          end;
          state^.was := state^.length;
          state^.mode := inflate_mode.DIST;
        end;

      inflate_mode.DIST:
        begin
          if not Decode(state^.distcode, state^.distbits) then goto inf_leave;
          if here.op and 64 <> 0 then
          begin
            Fail('invalid distance code');
            Continue;
          end;
          state^.offset := here.val;
          state^.extra := here.op and 15;
          state^.mode := inflate_mode.DISTEXT;
        end;

      inflate_mode.DISTEXT:
        begin
          { the extra bits of the distance }
          if state^.extra <> 0 then
          begin
            if not NEEDBITS(state^.extra) then goto inf_leave;
            Inc(state^.offset, BITS_(state^.extra));
            DROPBITS(state^.extra);
            Inc(state^.back, state^.extra);
          end;
          state^.mode := inflate_mode.MATCH;
        end;

      inflate_mode.MATCH:
        begin
          if left = 0 then goto inf_leave;
          { how much has come out in this call }
          copy := out_ - left;
          if state^.offset > copy then
          begin
            { from the window }
            copy := state^.offset - copy;
            if (copy > state^.whave) and state^.sane then
            begin
              Fail('invalid distance too far back');
              Continue;
            end;
            { at the end of the ring, or before the place for the next }
            if copy > state^.wnext then
            begin
              Dec(copy, state^.wnext);
              from := state^.window + (state^.wsize - copy);
            end
            else
              from := state^.window + (state^.wnext - copy);
            if copy > state^.length then copy := state^.length;
          end
          else
          begin
            { from what has come out already }
            from := put - state^.offset;
            copy := state^.length;
          end;
          if copy > left then copy := left;
          Dec(left, copy);
          Dec(state^.length, copy);
          { byte by byte, as the two may overlap }
          repeat
            put^ := from^;
            Inc(put);
            Inc(from);
            Dec(copy);
          until copy = 0;
          if state^.length = 0 then state^.mode := inflate_mode.LEN;
        end;

      inflate_mode.LIT:
        begin
          if left = 0 then goto inf_leave;
          put^ := state^.length;
          Inc(put);
          Dec(left);
          state^.mode := inflate_mode.LEN;
        end;

      inflate_mode.CHECK:
        begin
          if state^.wrap <> 0 then
          begin
            if not NEEDBITS(32) then goto inf_leave;
            { the sum of what has come out since the last time }
            Dec(out_, left);
            Inc(strm^.total_out, out_);
            Inc(state^.total, out_);
            if (state^.wrap and 4 <> 0) and (out_ <> 0) then
            begin
              state^.check := UPDATE_CHECK(put - out_, out_);
              strm^.adler := state^.check;
            end;
            out_ := left;
            { gzip has it the other way round }
            if state^.flags <> 0 then len := LongWord(hold) else len := SwapEndian(LongWord(hold));
            if (state^.wrap and 4 <> 0) and (len <> state^.check) then
            begin
              Fail('incorrect data check');
              Continue;
            end;
            INITBITS;
          end;
          state^.mode := inflate_mode.LENGTH;
        end;

      inflate_mode.LENGTH:
        begin
          if (state^.wrap <> 0) and (state^.flags <> 0) then
          begin
            if not NEEDBITS(32) then goto inf_leave;
            { gzip also has the length }
            if (state^.wrap and 4 <> 0) and (LongWord(hold) <> LongWord(state^.total)) then
            begin
              Fail('incorrect length check');
              Continue;
            end;
            INITBITS;
          end;
          state^.mode := inflate_mode.DONE;
        end;

      inflate_mode.DONE:
        begin
          { all is good }
          ret := Z_STREAM_END;
          goto inf_leave;
        end;

      inflate_mode.BAD:
        begin
          ret := Z_DATA_ERROR;
          goto inf_leave;
        end;

      inflate_mode.MEM: Exit(Z_MEM_ERROR);
    else
      Exit(Z_STREAM_ERROR);
    end;
  until False;

inf_leave:
  RESTORE;
  { what has come out must be kept, unless this was all }
  if (state^.wsize <> 0) or ((out_ <> strm^.avail_out) and (state^.mode < inflate_mode.BAD) and
    ((state^.mode < inflate_mode.CHECK) or (flush <> Z_FINISH))) then
    if not updatewindow(strm, strm^.next_out, out_ - strm^.avail_out) then
    begin
      state^.mode := inflate_mode.MEM;
      Exit(Z_MEM_ERROR);
    end;
  { how much was read and written in this call }
  Dec(in_, strm^.avail_in);
  Dec(out_, strm^.avail_out);
  Inc(strm^.total_in, in_);
  Inc(strm^.total_out, out_);
  Inc(state^.total, out_);
  if (state^.wrap and 4 <> 0) and (out_ <> 0) then
  begin
    state^.check := UPDATE_CHECK(strm^.next_out - out_, out_);
    strm^.adler := state^.check;
  end;
  { what somebody needs who wants to go on in the middle }
  strm^.data_type := state^.bits;
  if state^.last <> 0 then Inc(strm^.data_type, 64);
  if state^.mode = inflate_mode.TYPE_ then Inc(strm^.data_type, 128);
  if (state^.mode = inflate_mode.LEN_) or (state^.mode = inflate_mode.COPY_) then Inc(strm^.data_type, 256);
  { nothing has happened, or not all }
  if (((in_ = 0) and (out_ = 0)) or (flush = Z_FINISH)) and (ret = Z_OK) then ret := Z_BUF_ERROR;
  Result := ret;
end;

function inflateEnd(strm: z_streamp): LongInt;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  ZFREE(strm, state^.window);
  { so that a pointer to it that is left somewhere is not taken for good }
  state^.strm := nil;
  ZFREE(strm, state);
  strm^.state := nil;
  Result := Z_OK;
end;

function inflateGetDictionary(strm: z_streamp; dictionary: PByte; dictLength: PLongWord): LongInt;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  if (state^.whave <> 0) and (dictionary <> nil) then
  begin
    { the older part of the ring, and then the newer }
    Move(state^.window[state^.wnext], dictionary^, state^.whave - state^.wnext);
    Move(state^.window^, dictionary[state^.whave - state^.wnext], state^.wnext);
  end;
  if dictLength <> nil then dictLength^ := state^.whave;
  Result := Z_OK;
end;

function inflateSetDictionary(strm: z_streamp; dictionary: PByte; dictLength: LongWord): LongInt;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  if (state^.wrap <> 0) and (state^.mode <> inflate_mode.DICT) then Exit(Z_STREAM_ERROR);
  { is it the one that is meant? }
  if (state^.mode = inflate_mode.DICT) and
    (adler32(adler32(0, nil, 0), dictionary, dictLength) <> state^.check) then Exit(Z_DATA_ERROR);
  if not updatewindow(strm, dictionary + dictLength, dictLength) then
  begin
    state^.mode := inflate_mode.MEM;
    Exit(Z_MEM_ERROR);
  end;
  state^.havedict := 1;
  Result := Z_OK;
end;

function inflateGetHeader(strm: z_streamp; head: gz_headerp): LongInt;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  { only gzip has such a header }
  if state^.wrap and 2 = 0 then Exit(Z_STREAM_ERROR);
  state^.head := head;
  head^.done := 0;
  Result := Z_OK;
end;

{ Looks for 0, 0, $FF, $FF; have is how many of them there are already.
  Returns how many bytes it has looked at }
function syncsearch(var have: LongWord; buf: PByte; len: LongWord): LongWord;
var got, next, wanted: LongWord;
begin
  got := have;
  next := 0;
  while (next < len) and (got < 4) do
  begin
    if got < 2 then wanted := 0 else wanted := $FF;
    { the next of the four; otherwise it begins again, but zeros may count }
    if buf[next] = wanted then Inc(got)
    else if buf[next] <> 0 then got := 0
    else got := 4 - got;
    Inc(next);
  end;
  have := got;
  Result := next;
end;

function inflateSync(strm: z_streamp): LongInt;
var
  state: Pinflate_state;
  len: LongWord;
  flags: LongInt;
  in_, out_: QWord;
  buf: array[0..7] of Byte;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  if (strm^.avail_in = 0) and (state^.bits < 8) then Exit(Z_BUF_ERROR);
  if state^.mode <> inflate_mode.SYNC then
  begin
    { first in what has been read already }
    state^.mode := inflate_mode.SYNC;
    { only whole bytes }
    state^.hold := state^.hold shr (state^.bits and 7);
    Dec(state^.bits, state^.bits and 7);
    len := 0;
    while state^.bits >= 8 do
    begin
      buf[len] := Byte(state^.hold);
      Inc(len);
      state^.hold := state^.hold shr 8;
      Dec(state^.bits, 8);
    end;
    state^.have := 0;
    syncsearch(state^.have, @buf, len);
  end;
  { then in the input }
  len := syncsearch(state^.have, strm^.next_in, strm^.avail_in);
  Dec(strm^.avail_in, len);
  Inc(strm^.next_in, len);
  Inc(strm^.total_in, len);
  if state^.have <> 4 then Exit(Z_DATA_ERROR);
  { without a header there is no checksum, and with one it is wrong now }
  if state^.flags = -1 then state^.wrap := 0 else state^.wrap := state^.wrap and not 4;
  { it begins again behind that place, but with the same counts }
  flags := state^.flags;
  in_ := strm^.total_in;
  out_ := strm^.total_out;
  inflateReset(strm);
  strm^.total_in := in_;
  strm^.total_out := out_;
  state^.flags := flags;
  state^.mode := inflate_mode.TYPE_;
  Result := Z_OK;
end;

function inflateSyncPoint(strm: z_streamp): Boolean;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(False);
  state := strm^.state;
  Result := (state^.mode = inflate_mode.STORED) and (state^.bits = 0);
end;

function inflateCopy(dest, source: z_streamp): LongInt;
var
  state, copy: Pinflate_state;
  window: PByte;
begin
  if inflateStateCheck(source) or (dest = nil) then Exit(Z_STREAM_ERROR);
  state := source^.state;
  copy := ZALLOC(source, 1, SizeOf(inflate_state));
  if copy = nil then Exit(Z_MEM_ERROR);
  window := nil;
  { the copy has a window of its own }
  if state^.window <> nil then
  begin
    window := ZALLOC(source, LongWord(1) shl state^.wbits, 1);
    if window = nil then
    begin
      ZFREE(source, copy);
      Exit(Z_MEM_ERROR);
    end;
    Move(state^.window^, window^, LongWord(1) shl state^.wbits);
  end;
  { all numbers at once, and then what must not be shared }
  dest^ := source^;
  copy^ := state^;
  copy^.strm := dest;
  { its tables are its own, unless they are the fixed ones. Each is looked at
    on its own: a stream can stop between the two }
  if (state^.lencode >= @state^.codes) and (state^.lencode < Pcode(@state^.codes) + ENOUGH) then
    copy^.lencode := Pcode(@copy^.codes) + (state^.lencode - Pcode(@state^.codes));
  if (state^.distcode >= @state^.codes) and (state^.distcode < Pcode(@state^.codes) + ENOUGH) then
    copy^.distcode := Pcode(@copy^.codes) + (state^.distcode - Pcode(@state^.codes));
  copy^.next := Pcode(@copy^.codes) + (state^.next - Pcode(@state^.codes));
  { the pointers go to the memory of the copy }
  copy^.window := window;
  dest^.state := copy;
  Result := Z_OK;
end;

function inflateUndermine(strm: z_streamp; subvert: LongInt): LongInt;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  Pinflate_state(strm^.state)^.sane := True;
  Result := Z_DATA_ERROR;
end;

function inflateValidate(strm: z_streamp; check: Boolean): LongInt;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(Z_STREAM_ERROR);
  state := strm^.state;
  { only with a header is there a sum to look at }
  if check and (state^.wrap <> 0) then state^.wrap := state^.wrap or 4 else state^.wrap := state^.wrap and not 4;
  Result := Z_OK;
end;

function inflateMark(strm: z_streamp): Int64;
var state: Pinflate_state;
begin
  if inflateStateCheck(strm) then Exit(-(Int64(1) shl 16));
  state := strm^.state;
  { the upper part has the bits of the last code, and the lower how much of it
    is copied }
  Result := Int64(state^.back) * 65536;
  if state^.mode = inflate_mode.COPY then Inc(Result, state^.length)
  else if state^.mode = inflate_mode.MATCH then Inc(Result, state^.was - state^.length);
end;

{ ---- uncompr.c ---- }

function uncompress2(dest: PByte; var destLen: SizeInt; source: PByte; var sourceLen: SizeInt): LongInt;
const
  kMost = High(LongWord);
var
  stream: z_stream;
  err: LongInt;
  len, left: SizeInt;
  empty: Byte;
begin
  { lengths that cannot be, or no text and no room }
  if (sourceLen < 0) or (destLen < 0) or ((sourceLen > 0) and (source = nil)) or ((destLen > 0) and (dest = nil)) then
    Exit(Z_STREAM_ERROR);
  stream := Default(z_stream);
  len := sourceLen;
  left := destLen;
  { with no room at all it can still be told whether there is nothing in it }
  if left = 0 then dest := @empty;
  stream.next_in := source;
  err := inflateInit(@stream);
  if err <> Z_OK then Exit(err);
  stream.next_out := dest;
  repeat
    { all of the room, in pieces that 32 bits can count }
    if stream.avail_out = 0 then
    begin
      if left > kMost then stream.avail_out := kMost else stream.avail_out := left;
      Dec(left, stream.avail_out);
    end;
    if stream.avail_in = 0 then
    begin
      if len > kMost then stream.avail_in := kMost else stream.avail_in := len;
      Dec(len, stream.avail_in);
    end;
    err := inflate(@stream, Z_NO_FLUSH);
  until err <> Z_OK;
  { what was not used, of both }
  Inc(len, stream.avail_in);
  Inc(left, stream.avail_out);
  Dec(sourceLen, len);
  Dec(destLen, left);
  inflateEnd(@stream);
  if err = Z_STREAM_END then Result := Z_OK
  { nobody has the dictionary it wants }
  else if err = Z_NEED_DICT then Result := Z_DATA_ERROR
  { it goes no further because of what: no room, or not all of the input? }
  else if (err = Z_BUF_ERROR) and (len = 0) then Result := Z_DATA_ERROR
  else Result := err;
end;

function uncompress(dest: PByte; var destLen: SizeInt; source: PByte; sourceLen: SizeInt): LongInt;
begin
  Result := uncompress2(dest, destLen, source, sourceLen);
end;

initialization
  buildtables;
end.
