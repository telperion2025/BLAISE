{ brotli.decode - what Brotli compressed, back as it was. Ported from
  third_party/brotli/include/brotli/decode.h and dec/bit_reader.h, .c,
  huffman.h, .c, prefix.h, .c, state.h, .c and decode.c, Chromium
  150.0.7871.323, which has Brotli 1.2.0. Copyright (c) 2013-2016 by the Brotli
  Authors; Pascal version copyright (c) 2026 Andrew Christison. MIT licence, see
  licences/brotli.txt.

    s := BrotliDecoderCreateInstance(nil, nil, nil);
    repeat
      r := BrotliDecoderDecompressStream(s, @available_in, @next_in,
        @available_out, @next_out, nil);
      give it more to read, or more room
    until r is not one of the two that ask for that;
    BrotliDecoderDestroyInstance(s);

  Names are the original's. The format is RFC 7932. What is different here:
  - The bits read ahead are always 64, whatever the processor.
  - Where C falls through from one state to the next, the loop goes round.
  - In a block that has one code for all its bytes, bytes are read with what the
    bit reader knows in local variables. C reads each code before it needs it.
  - The table of the commands is made when the program starts, which the original
    can do as well.
  - See brotli.common for the dictionaries. }
unit brotli.decode;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}{$goto on}{$inline on}

interface

uses brotli.common;

type
  BrotliDecoderResult = (
    { the input is damaged, there is no memory, or the arguments are wrong }
    BROTLI_DECODER_RESULT_ERROR,
    BROTLI_DECODER_RESULT_SUCCESS,
    BROTLI_DECODER_RESULT_NEEDS_MORE_INPUT,
    BROTLI_DECODER_RESULT_NEEDS_MORE_OUTPUT);

  BrotliDecoderErrorCode = Integer;

const
  BROTLI_DECODER_NO_ERROR = 0;
  { the same as in BrotliDecoderResult }
  BROTLI_DECODER_SUCCESS = 1;
  BROTLI_DECODER_NEEDS_MORE_INPUT = 2;
  BROTLI_DECODER_NEEDS_MORE_OUTPUT = 3;
  { the input is damaged }
  BROTLI_DECODER_ERROR_FORMAT_EXUBERANT_NIBBLE = -1;
  BROTLI_DECODER_ERROR_FORMAT_RESERVED = -2;
  BROTLI_DECODER_ERROR_FORMAT_EXUBERANT_META_NIBBLE = -3;
  BROTLI_DECODER_ERROR_FORMAT_SIMPLE_HUFFMAN_ALPHABET = -4;
  BROTLI_DECODER_ERROR_FORMAT_SIMPLE_HUFFMAN_SAME = -5;
  BROTLI_DECODER_ERROR_FORMAT_CL_SPACE = -6;
  BROTLI_DECODER_ERROR_FORMAT_HUFFMAN_SPACE = -7;
  BROTLI_DECODER_ERROR_FORMAT_CONTEXT_MAP_REPEAT = -8;
  BROTLI_DECODER_ERROR_FORMAT_BLOCK_LENGTH_1 = -9;
  BROTLI_DECODER_ERROR_FORMAT_BLOCK_LENGTH_2 = -10;
  BROTLI_DECODER_ERROR_FORMAT_TRANSFORM = -11;
  BROTLI_DECODER_ERROR_FORMAT_DICTIONARY = -12;
  BROTLI_DECODER_ERROR_FORMAT_WINDOW_BITS = -13;
  BROTLI_DECODER_ERROR_FORMAT_PADDING_1 = -14;
  BROTLI_DECODER_ERROR_FORMAT_PADDING_2 = -15;
  BROTLI_DECODER_ERROR_FORMAT_DISTANCE = -16;
  BROTLI_DECODER_ERROR_FORMAT_BLOCK_SWITCH = -17;
  BROTLI_DECODER_ERROR_COMPOUND_DICTIONARY = -18;
  { cannot happen here, for the dictionary is always there }
  BROTLI_DECODER_ERROR_DICTIONARY_NOT_SET = -19;
  BROTLI_DECODER_ERROR_INVALID_ARGUMENTS = -20;
  { there is no memory }
  BROTLI_DECODER_ERROR_ALLOC_CONTEXT_MODES = -21;
  BROTLI_DECODER_ERROR_ALLOC_TREE_GROUPS = -22;
  BROTLI_DECODER_ERROR_ALLOC_CONTEXT_MAP = -25;
  BROTLI_DECODER_ERROR_ALLOC_RING_BUFFER_1 = -26;
  BROTLI_DECODER_ERROR_ALLOC_RING_BUFFER_2 = -27;
  BROTLI_DECODER_ERROR_ALLOC_BLOCK_TYPE_TREES = -30;
  { a mistake in this program }
  BROTLI_DECODER_ERROR_UNREACHABLE = -31;

  BROTLI_HUFFMAN_MAX_CODE_LENGTH = 15;
  { how large a table can get, for an alphabet of 26, 258 or 272 }
  BROTLI_HUFFMAN_MAX_SIZE_26 = 396;
  BROTLI_HUFFMAN_MAX_SIZE_258 = 632;
  BROTLI_HUFFMAN_MAX_SIZE_272 = 646;
  BROTLI_HUFFMAN_MAX_CODE_LENGTH_CODE_LENGTH = 5;

type
  BrotliDecoderParameter = (
    { do not start with a small window that grows: more memory, less copying }
    BROTLI_DECODER_PARAM_DISABLE_RING_BUFFER_REALLOCATION,
    { accept windows of more than 16 MB, which the standard has not }
    BROTLI_DECODER_PARAM_LARGE_WINDOW);

  brotli_reg_t = QWord;
  Pbrotli_reg_t = ^brotli_reg_t;

  BrotliBitReader = record
    { bits read ahead, and how many; next_in, where the next are; last_in, where
      the input ends. Before guard_in there are at least 28 bytes }
    val_: brotli_reg_t;
    bit_pos_: brotli_reg_t;
    next_in: PByte;
    guard_in: PByte;
    last_in: PByte;
  end;
  PBrotliBitReader = ^BrotliBitReader;

  { bits used and what they mean. In the first table, if bits is over 8: a
    second table has that many less 8, at this place and value }
  HuffmanCode = record
    bits: Byte;
    value: Word;
  end;
  PHuffmanCode = ^HuffmanCode;
  PPHuffmanCode = ^PHuffmanCode;

  { codes for one alphabet: htrees says where each starts in codes }
  HuffmanTreeGroup = record
    htrees: PPHuffmanCode;
    codes: PHuffmanCode;
    alphabet_size_max: Word;
    alphabet_size_limit: Word;
    num_htrees: Word;
  end;
  PHuffmanTreeGroup = ^HuffmanTreeGroup;

  { where the reader is. If the input ends it can go on from there }
  BrotliRunningState = (
    BROTLI_STATE_UNINITED,
    BROTLI_STATE_LARGE_WINDOW_BITS,
    BROTLI_STATE_INITIALIZE,
    BROTLI_STATE_METABLOCK_BEGIN,
    BROTLI_STATE_METABLOCK_HEADER,
    BROTLI_STATE_METABLOCK_HEADER_2,
    BROTLI_STATE_CONTEXT_MODES,
    BROTLI_STATE_COMMAND_BEGIN,
    BROTLI_STATE_COMMAND_INNER,
    BROTLI_STATE_COMMAND_POST_DECODE_LITERALS,
    BROTLI_STATE_COMMAND_POST_WRAP_COPY,
    BROTLI_STATE_UNCOMPRESSED,
    BROTLI_STATE_METADATA,
    BROTLI_STATE_COMMAND_INNER_WRITE,
    BROTLI_STATE_METABLOCK_DONE,
    BROTLI_STATE_COMMAND_POST_WRITE_1,
    BROTLI_STATE_COMMAND_POST_WRITE_2,
    BROTLI_STATE_BEFORE_COMPRESSED_METABLOCK_HEADER,
    BROTLI_STATE_HUFFMAN_CODE_0,
    BROTLI_STATE_HUFFMAN_CODE_1,
    BROTLI_STATE_HUFFMAN_CODE_2,
    BROTLI_STATE_HUFFMAN_CODE_3,
    BROTLI_STATE_CONTEXT_MAP_1,
    BROTLI_STATE_CONTEXT_MAP_2,
    BROTLI_STATE_TREE_GROUP,
    BROTLI_STATE_BEFORE_COMPRESSED_METABLOCK_BODY,
    BROTLI_STATE_DONE);

  { the same for the parts of a header }
  BrotliRunningMetablockHeaderState = (
    BROTLI_STATE_METABLOCK_HEADER_NONE,
    BROTLI_STATE_METABLOCK_HEADER_EMPTY,
    BROTLI_STATE_METABLOCK_HEADER_NIBBLES,
    BROTLI_STATE_METABLOCK_HEADER_SIZE,
    BROTLI_STATE_METABLOCK_HEADER_UNCOMPRESSED,
    BROTLI_STATE_METABLOCK_HEADER_RESERVED,
    BROTLI_STATE_METABLOCK_HEADER_BYTES,
    BROTLI_STATE_METABLOCK_HEADER_METADATA);

  BrotliRunningUncompressedState = (BROTLI_STATE_UNCOMPRESSED_NONE, BROTLI_STATE_UNCOMPRESSED_WRITE);
  BrotliRunningTreeGroupState = (BROTLI_STATE_TREE_GROUP_NONE, BROTLI_STATE_TREE_GROUP_LOOP);

  BrotliRunningContextMapState = (
    BROTLI_STATE_CONTEXT_MAP_NONE,
    BROTLI_STATE_CONTEXT_MAP_READ_PREFIX,
    BROTLI_STATE_CONTEXT_MAP_HUFFMAN,
    BROTLI_STATE_CONTEXT_MAP_DECODE,
    BROTLI_STATE_CONTEXT_MAP_TRANSFORM);

  BrotliRunningHuffmanState = (
    BROTLI_STATE_HUFFMAN_NONE,
    BROTLI_STATE_HUFFMAN_SIMPLE_SIZE,
    BROTLI_STATE_HUFFMAN_SIMPLE_READ,
    BROTLI_STATE_HUFFMAN_SIMPLE_BUILD,
    BROTLI_STATE_HUFFMAN_COMPLEX,
    BROTLI_STATE_HUFFMAN_LENGTH_SYMBOLS);

  BrotliRunningDecodeUint8State = (
    BROTLI_STATE_DECODE_UINT8_NONE,
    BROTLI_STATE_DECODE_UINT8_SHORT,
    BROTLI_STATE_DECODE_UINT8_LONG);

  BrotliRunningReadBlockLengthState = (
    BROTLI_STATE_READ_BLOCK_LENGTH_NONE,
    BROTLI_STATE_READ_BLOCK_LENGTH_SUFFIX);

  { the texts attached, one after the other }
  BrotliDecoderCompoundDictionary = record
    num_chunks: Integer;
    total_size: Integer;
    { what is being copied: from which text, where in it, how much, and how much
      of that has been }
    br_index: Integer;
    br_offset: Integer;
    br_length: Integer;
    br_copied: Integer;
    chunks: array[0..SHARED_BROTLI_MAX_COMPOUND_DICTS] of PByte;
    chunk_offsets: array[0..SHARED_BROTLI_MAX_COMPOUND_DICTS] of Integer;
    { for each block of 1 shl block_bits bytes, which text it starts in; -1 if
      that has not been worked out }
    block_bits: Integer;
    block_map: array[0..255] of Byte;
  end;
  PBrotliDecoderCompoundDictionary = ^BrotliDecoderCompoundDictionary;

  { for reading what comes before the data of a metablock }
  BrotliMetablockHeaderArena = record
    substate_tree_group: BrotliRunningTreeGroupState;
    substate_context_map: BrotliRunningContextMapState;
    substate_huffman: BrotliRunningHuffmanState;
    sub_loop_counter: brotli_reg_t;
    repeat_code_len: brotli_reg_t;
    prev_code_len: brotli_reg_t;
    { for ReadHuffmanCode }
    symbol: brotli_reg_t;
    repeat_: brotli_reg_t;
    space: brotli_reg_t;
    table: array[0..31] of HuffmanCode;
    { points 16 into symbols_lists_array: from -16 to -1 it has the first symbol
      of each length, and from 0 on for each symbol the next of its length }
    symbol_lists: PWord;
    symbols_lists_array: array[0..BROTLI_HUFFMAN_MAX_CODE_LENGTH + BROTLI_NUM_COMMAND_SYMBOLS] of Word;
    next_symbol: array[0..31] of Integer;
    code_length_code_lengths: array[0..BROTLI_CODE_LENGTH_CODES - 1] of Byte;
    code_length_histo: array[0..15] of Word;
    { for HuffmanTreeGroupDecode }
    htree_index: Integer;
    next: PHuffmanCode;
    { for DecodeContextMap }
    context_index: brotli_reg_t;
    max_run_length_prefix: brotli_reg_t;
    code: brotli_reg_t;
    context_map_table: array[0..BROTLI_HUFFMAN_MAX_SIZE_272 - 1] of HuffmanCode;
  end;
  PBrotliMetablockHeaderArena = ^BrotliMetablockHeaderArena;

  { for reading the data }
  BrotliMetablockBodyArena = record
    dist_extra_bits: array[0..543] of Byte;
    dist_offset: array[0..543] of brotli_reg_t;
  end;
  PBrotliMetablockBodyArena = ^BrotliMetablockBodyArena;

  { called where metadata starts, with its size, and with each piece of it. The
    piece is there only during the call }
  brotli_decoder_metadata_start_func = procedure(opaque: Pointer; size: SizeUInt);
  brotli_decoder_metadata_chunk_func = procedure(opaque: Pointer; data: PByte; size: SizeUInt);

  { Nothing outside this unit should look into it. }
  BrotliDecoderState = record
    state: BrotliRunningState;
    loop_counter: Integer;
    br: BrotliBitReader;
    alloc_func: brotli_alloc_func;
    free_func: brotli_free_func;
    memory_manager_opaque: Pointer;
    { input that was not enough for one step, until there is more }
    buffer: array[0..7] of Byte;
    buffer_length: brotli_reg_t;
    pos: Integer;
    max_backward_distance: Integer;
    max_distance: Integer;
    ringbuffer_size: Integer;
    ringbuffer_mask: Integer;
    { the last four distances }
    dist_rb_idx: Integer;
    dist_rb: array[0..3] of Integer;
    error_code: Integer;
    meta_block_remaining_len: Integer;
    ringbuffer: PByte;
    ringbuffer_end: PByte;
    htree_command: PHuffmanCode;
    context_lookup: PByte;
    context_map_slice: PByte;
    dist_context_map_slice: PByte;
    literal_hgroup: HuffmanTreeGroup;
    insert_copy_hgroup: HuffmanTreeGroup;
    distance_hgroup: HuffmanTreeGroup;
    block_type_trees: PHuffmanCode;
    block_len_trees: PHuffmanCode;
    { is there one code for all bytes of this type of block? }
    trivial_literal_context: Boolean;
    distance_context: Integer;
    { these are for literals, commands and distances }
    block_length: array[0..2] of brotli_reg_t;
    block_length_index: brotli_reg_t;
    num_block_types: array[0..2] of brotli_reg_t;
    block_type_rb: array[0..5] of brotli_reg_t;
    distance_postfix_bits: brotli_reg_t;
    num_direct_distance_codes: brotli_reg_t;
    num_dist_htrees: brotli_reg_t;
    dist_context_map: PByte;
    literal_htree: PHuffmanCode;
    rb_roundtrips: SizeUInt;
    partial_pos_out: SizeUInt;
    copy_length: Integer;
    distance_code: Integer;
    dist_htree_index: Byte;
    metadata_start_func: brotli_decoder_metadata_start_func;
    metadata_chunk_func: brotli_decoder_metadata_chunk_func;
    metadata_callback_opaque: Pointer;
    used_input: QWord;
    substate_metablock_header: BrotliRunningMetablockHeaderState;
    substate_uncompressed: BrotliRunningUncompressedState;
    substate_decode_uint8: BrotliRunningDecodeUint8State;
    substate_read_block_length: BrotliRunningReadBlockLengthState;
    new_ringbuffer_size: Integer;
    is_last_metablock: Boolean;
    is_uncompressed: Boolean;
    is_metadata: Boolean;
    should_wrap_ringbuffer: Boolean;
    canny_ringbuffer_allocation: Boolean;
    large_window: Boolean;
    window_bits: Integer;
    size_nibbles: Integer;
    num_literal_htrees: brotli_reg_t;
    context_map: PByte;
    context_modes: PByte;
    dictionary: BrotliSharedDictionary;
    compound_dictionary: PBrotliDecoderCompoundDictionary;
    trivial_literal_contexts: array[0..7] of LongWord;
    case Boolean of
      False: (header: BrotliMetablockHeaderArena);
      True: (body: BrotliMetablockBodyArena);
  end;
  PBrotliDecoderState = ^BrotliDecoderState;

{ Only before the first byte is read. }
function BrotliDecoderSetParameter(state: PBrotliDecoderState; param: BrotliDecoderParameter;
  value: LongWord): Boolean;

{ Lets the input go back into data, which has to stay there until the end. Only
  before the first byte is read. }
function BrotliDecoderAttachDictionary(state: PBrotliDecoderState; type_: BrotliSharedDictionaryType;
  data_size: SizeUInt; data: PByte): Boolean;

{ Give both functions, or nil for both. nil if there is no memory. }
function BrotliDecoderCreateInstance(alloc_func: brotli_alloc_func; free_func: brotli_free_func;
  opaque: Pointer): PBrotliDecoderState;
procedure BrotliDecoderDestroyInstance(state: PBrotliDecoderState);

{ All at once. decoded_size says how much room there is, and then how much was
  written. }
function BrotliDecoderDecompress(encoded_size: SizeUInt; encoded_buffer: PByte; var decoded_size: SizeUInt;
  decoded_buffer: PByte): BrotliDecoderResult;

{ Reads and writes as much as it can, and moves the four on. Input may be left
  over after BROTLI_DECODER_RESULT_SUCCESS, but never when more is asked for.
  total_out, if not nil, gets how much has been written since the start. With no
  room at all next_out can be nil; see BrotliDecoderTakeOutput. }
function BrotliDecoderDecompressStream(s: PBrotliDecoderState; available_in: PSizeUInt; next_in: PPByte;
  available_out: PSizeUInt; next_out: PPByte; total_out: PSizeUInt): BrotliDecoderResult;

function BrotliDecoderHasMoreOutput(s: PBrotliDecoderState): Boolean;

{ Where the output that waits is, instead of copying it. size is the most that is
  wanted, or 0 for all there is, and then how much that is. It is there until the
  next call. }
function BrotliDecoderTakeOutput(s: PBrotliDecoderState; var size: SizeUInt): PByte;

{ Has it read anything? }
function BrotliDecoderIsUsed(s: PBrotliDecoderState): Boolean;
{ Is it at the end, and has all output been taken? }
function BrotliDecoderIsFinished(s: PBrotliDecoderState): Boolean;
function BrotliDecoderGetErrorCode(s: PBrotliDecoderState): BrotliDecoderErrorCode;
{ The name of an error, from _ on, such as _ERROR_FORMAT_RESERVED. }
function BrotliDecoderErrorString(c: BrotliDecoderErrorCode): PAnsiChar;
{ 1.2.0 is $1002000. }
function BrotliDecoderVersion: LongWord;
procedure BrotliDecoderSetMetadataCallbacks(state: PBrotliDecoderState;
  start_func: brotli_decoder_metadata_start_func; chunk_func: brotli_decoder_metadata_chunk_func;
  opaque: Pointer);

implementation

const
  HUFFMAN_TABLE_BITS = 8;
  HUFFMAN_TABLE_MASK = $FF;

  { A step may write this much past the end of the ring buffer: up to 16 bytes
    of a copy, or a word of the dictionary with what goes around it. }
  kRingBufferWriteAheadSlack = 542;

  { with at least this much input one step need not look whether there is more }
  BROTLI_FAST_INPUT_SLACK = 28;

  BROTLI_BLOCK_SIZE_CAP = 1 shl 24;

  kCodeLengthCodeOrder: array[0..BROTLI_CODE_LENGTH_CODES - 1] of Byte = (
    1, 2, 3, 4, 0, 5, 17, 6, 16, 7, 8, 9, 10, 11, 12, 13, 14, 15);

  { the fixed code that the lengths of the code of the lengths are in }
  kCodeLengthPrefixLength: array[0..15] of Byte = (2, 2, 2, 3, 2, 2, 2, 4, 2, 2, 2, 3, 2, 2, 2, 4);
  kCodeLengthPrefixValue: array[0..15] of Byte = (0, 4, 3, 2, 0, 4, 3, 1, 0, 4, 3, 2, 0, 4, 3, 5);

type
  { what a command says: how many bytes to insert and how many to copy, each with
    extra bits, and whether the distance is the last one (0) or follows (-1) }
  CmdLutElement = record
    insert_len_extra_bits: Byte;
    copy_len_extra_bits: Byte;
    distance_code: ShortInt;
    context: Byte;
    insert_len_offset: Word;
    copy_len_offset: Word;
  end;
  PCmdLutElement = ^CmdLutElement;

  BrotliBitReaderState = record
    val_: brotli_reg_t;
    bit_pos_: brotli_reg_t;
    next_in: PByte;
    avail_in: SizeUInt;
  end;

var
  kCmdLut: array[0..BROTLI_NUM_COMMAND_SYMBOLS - 1] of CmdLutElement;
  kReverseBits: array[0..255] of Byte;

{ The bit reader. Bits are taken from the low end of val_, and new ones go in
  above. }

function BitMask(n: brotli_reg_t): brotli_reg_t; inline;
begin
  Result := (brotli_reg_t(1) shl n) - 1;
end;

function BrotliBitReaderGetAvailIn(br: PBrotliBitReader): SizeUInt; inline;
begin
  Result := br.last_in - br.next_in;
end;

{ so that a step that had not enough input can be undone }
procedure BrotliBitReaderSaveState(from: PBrotliBitReader; out to_: BrotliBitReaderState); inline;
begin
  to_.val_ := from.val_;
  to_.bit_pos_ := from.bit_pos_;
  to_.next_in := from.next_in;
  to_.avail_in := BrotliBitReaderGetAvailIn(from);
end;

procedure BrotliBitReaderSetInput(br: PBrotliBitReader; next_in: PByte; avail_in: SizeUInt);
begin
  br.next_in := next_in;
  br.last_in := next_in + avail_in;
  { up to here a step can read without asking how much there is }
  if avail_in >= BROTLI_FAST_INPUT_SLACK then
    br.guard_in := next_in + (avail_in + 1 - BROTLI_FAST_INPUT_SLACK)
  else
    br.guard_in := next_in;
end;

procedure BrotliBitReaderRestoreState(to_: PBrotliBitReader; const from: BrotliBitReaderState);
begin
  to_.val_ := from.val_;
  to_.bit_pos_ := from.bit_pos_;
  BrotliBitReaderSetInput(to_, from.next_in, from.avail_in);
end;

{ How many whole bytes can be read, those read ahead included, but no more than
  1 GB. }
function BrotliGetRemainingBytes(br: PBrotliBitReader): SizeUInt;
const
  kCap = SizeUInt(1) shl BROTLI_LARGE_MAX_WBITS;
begin
  { whole bytes, those that wait and those that were read ahead }
  Result := BrotliBitReaderGetAvailIn(br);
  if Result > kCap then
    Exit(kCap);
  Inc(Result, br.bit_pos_ shr 3);
end;

function BrotliCheckInputAmount(br: PBrotliBitReader): Boolean; inline;
begin
  Result := br.next_in < br.guard_in;
end;

{ Reads ahead, so that there are more than 32 bits. Only if
  BrotliCheckInputAmount says so. }
procedure BrotliFillBitWindow(br: PBrotliBitReader); inline;
begin
  if br.bit_pos_ <= 32 then
  begin
    br.val_ := br.val_ or (brotli_reg_t(LEtoN(unaligned(PLongWord(br.next_in)^))) shl br.bit_pos_);
    Inc(br.bit_pos_, 32);
    Inc(br.next_in, 4);
  end;
end;

{ one byte more, if there is one }
function BrotliPullByte(br: PBrotliBitReader): Boolean; inline;
begin
  if br.next_in = br.last_in then
    Exit(False);
  br.val_ := br.val_ or (brotli_reg_t(br.next_in^) shl br.bit_pos_);
  Inc(br.bit_pos_, 8);
  Inc(br.next_in);
  Result := True;
end;

{ the bits are used }
procedure BrotliDropBits(br: PBrotliBitReader; n_bits: brotli_reg_t); inline;
begin
  Dec(br.bit_pos_, n_bits);
  br.val_ := br.val_ shr n_bits;
end;

{ the next bits, and past them }
procedure BrotliTakeBits(br: PBrotliBitReader; n_bits: brotli_reg_t; out val: brotli_reg_t); inline;
begin
  val := br.val_ and BitMask(n_bits);
  BrotliDropBits(br, n_bits);
end;

{ Those named Safe can be used at the end of the input. They give False if there
  is not enough, and have then taken nothing. n_bits is at most 32. }

function BrotliSafeGetBits(br: PBrotliBitReader; n_bits: brotli_reg_t; out val: brotli_reg_t): Boolean;
begin
  { byte by byte, as there may be fewer than four }
  while br.bit_pos_ < n_bits do
    if not BrotliPullByte(br) then
    begin
      val := 0;
      Exit(False);
    end;
  val := br.val_ and BitMask(n_bits);
  Result := True;
end;

function BrotliSafeReadBits(br: PBrotliBitReader; n_bits: brotli_reg_t; out val: brotli_reg_t): Boolean;
begin
  Result := BrotliSafeGetBits(br, n_bits, val);
  if Result then
    BrotliDropBits(br, n_bits);
end;

function BrotliReadBits(br: PBrotliBitReader; n_bits: brotli_reg_t): brotli_reg_t; inline;
begin
  BrotliFillBitWindow(br);
  BrotliTakeBits(br, n_bits, Result);
end;

{ Clears what is in val_ above bit_pos_. }
procedure BrotliBitReaderNormalize(br: PBrotliBitReader);
begin
  if br.bit_pos_ < 64 then
    br.val_ := br.val_ and BitMask(br.bit_pos_);
end;

{ Gives back the whole bytes that were read ahead. }
procedure BrotliBitReaderUnload(br: PBrotliBitReader);
var
  unused_bytes: brotli_reg_t;
begin
  { only whole bytes can go back }
  unused_bytes := br.bit_pos_ shr 3;
  Dec(br.next_in, unused_bytes);
  Dec(br.bit_pos_, unused_bytes shl 3);
  BrotliBitReaderNormalize(br);
end;

{ Makes sure there is at least one bit. }
function BrotliWarmupBitReader(br: PBrotliBitReader): Boolean;
begin
  if br.bit_pos_ = 0 then
  begin
    br.val_ := 0;
    Exit(BrotliPullByte(br));
  end;
  Result := True;
end;

{ Goes to the next whole byte. False if the bits left out are not all 0. }
function BrotliJumpToByteBoundary(br: PBrotliBitReader): Boolean;
var
  pad_bits: brotli_reg_t;
begin
  { the bits up to the next byte }
  BrotliTakeBits(br, br.bit_pos_ and 7, pad_bits);
  BrotliBitReaderNormalize(br);
  Result := pad_bits = 0;
end;

{ num is at most what BrotliGetRemainingBytes said. }
procedure BrotliCopyBytes(dest: PByte; br: PBrotliBitReader; num: SizeUInt);
begin
  { first the bytes that were read ahead, and then the rest at once }
  while (br.bit_pos_ >= 8) and (num > 0) do
  begin
    dest^ := Byte(br.val_);
    BrotliDropBits(br, 8);
    Inc(dest);
    Dec(num);
  end;
  BrotliBitReaderNormalize(br);
  if num > 0 then
  begin
    Move(br.next_in^, dest^, num);
    Inc(br.next_in, num);
  end;
end;

{ Tables for Huffman codes. }

{ one entry of a table }
function ConstructHuffmanCode(bits: Byte; value: Word): HuffmanCode; inline;
begin
  Result.bits := bits;
  Result.value := value;
end;

{ Puts code at table[0], table[step], table[2 * step] and so on before end_. }
procedure ReplicateValue(table: PHuffmanCode; step, end_: Integer; code: HuffmanCode); inline;
begin
  repeat
    Dec(end_, step);
    table[end_] := code;
  until end_ <= 0;
end;

{ How many bits the next second table needs. count has how many codes of each
  length are left, and len is the length of the next. }
function NextTableBitSize(count: PWord; len, root_bits: Integer): Integer;
var
  left: Integer;
begin
  { how many places are left for codes of this length or longer }
  left := 1 shl (len - root_bits);
  while len < BROTLI_HUFFMAN_MAX_CODE_LENGTH do
  begin
    Dec(left, count[len]);
    if left <= 0 then
      Break;
    Inc(len);
    left := left shl 1;
  end;
  Result := len - root_bits;
end;

{ table gets 32 entries. count says how many codes of each length there are. }
procedure BrotliBuildCodeLengthsHuffmanTable(table: PHuffmanCode; code_lengths: PByte; count: PWord);
const
  table_size = 1 shl BROTLI_HUFFMAN_MAX_CODE_LENGTH_CODE_LENGTH;
var
  code: HuffmanCode;
  symbol, step, bits, i: Integer;
  key, key_step: LongWord;
  { the symbols by the length of their codes }
  sorted: array[0..BROTLI_CODE_LENGTH_CODES - 1] of Integer;
  { where in sorted the last of each length goes }
  offset: array[0..BROTLI_HUFFMAN_MAX_CODE_LENGTH_CODE_LENGTH] of Integer;
begin
  { where the symbols of each length end }
  symbol := -1;
  for bits := 1 to BROTLI_HUFFMAN_MAX_CODE_LENGTH_CODE_LENGTH do
  begin
    Inc(symbol, count[bits]);
    offset[bits] := symbol;
  end;
  { those with length 0 are not in the code, and go to the end }
  offset[0] := BROTLI_CODE_LENGTH_CODES - 1;
  { sorts them, from the last to the first }
  for symbol := BROTLI_CODE_LENGTH_CODES - 1 downto 0 do
  begin
    sorted[offset[code_lengths[symbol]]] := symbol;
    Dec(offset[code_lengths[symbol]]);
  end;
  { only one symbol: it takes no bits }
  if offset[0] = 0 then
  begin
    code := ConstructHuffmanCode(0, sorted[0]);
    for i := 0 to table_size - 1 do
      table[i] := code;
    Exit;
  end;
  { the codes in order, each at all places that begin with it }
  key := 0;
  key_step := $80;
  symbol := 0;
  step := 2;
  for bits := 1 to BROTLI_HUFFMAN_MAX_CODE_LENGTH_CODE_LENGTH do
  begin
    for i := 1 to count[bits] do
    begin
      code := ConstructHuffmanCode(bits, sorted[symbol]);
      Inc(symbol);
      ReplicateValue(@table[kReverseBits[key]], step, table_size, code);
      Inc(key, key_step);
    end;
    step := step shl 1;
    key_step := key_step shr 1;
  end;
end;

{ symbol_lists is as in BrotliMetablockHeaderArena. Returns how many entries
  root_table has with the second tables after it. Uses up count. }
function BrotliBuildHuffmanTable(root_table: PHuffmanCode; root_bits: Integer; symbol_lists, count: PWord): LongWord;
var
  code: HuffmanCode;
  table: PHuffmanCode;
  len, symbol, step, table_bits, table_size, total_size, max_length, bits, i: Integer;
  key, key_step, sub_key, sub_key_step: LongWord;
begin
  { the longest code that is used }
  max_length := -1;
  while symbol_lists[max_length] = $FFFF do
    Dec(max_length);
  Inc(max_length, BROTLI_HUFFMAN_MAX_CODE_LENGTH + 1);

  table := root_table;
  table_bits := root_bits;
  table_size := 1 shl table_bits;
  total_size := table_size;

  { the first table; if all codes are shorter it is made smaller, and then
    repeated }
  if table_bits > max_length then
  begin
    table_bits := max_length;
    table_size := 1 shl table_bits;
  end;
  key := 0;
  key_step := $80;
  step := 2;
  for bits := 1 to table_bits do
  begin
    symbol := bits - (BROTLI_HUFFMAN_MAX_CODE_LENGTH + 1);
    for i := 1 to count[bits] do
    begin
      symbol := symbol_lists[symbol];
      code := ConstructHuffmanCode(bits, symbol);
      ReplicateValue(@table[kReverseBits[key]], step, table_size, code);
      Inc(key, key_step);
    end;
    step := step shl 1;
    key_step := key_step shr 1;
  end;
  while total_size <> table_size do
  begin
    Move(table[0], table[table_size], table_size * SizeOf(table[0]));
    table_size := table_size shl 1;
  end;

  { the second tables, and the entries of the first that say where they are }
  key_step := $80 shr (root_bits - 1);
  sub_key := $100;
  sub_key_step := $80;
  step := 2;
  for len := root_bits + 1 to max_length do
  begin
    { the list of the symbols with this length }
    symbol := len - (BROTLI_HUFFMAN_MAX_CODE_LENGTH + 1);
    while count[len] <> 0 do
    begin
      { a second table is full, or there was none yet: the next one begins }
      if sub_key = $100 then
      begin
        Inc(table, table_size);
        table_bits := NextTableBitSize(count, len, root_bits);
        table_size := 1 shl table_bits;
        Inc(total_size, table_size);
        sub_key := kReverseBits[key];
        Inc(key, key_step);
        root_table[sub_key] := ConstructHuffmanCode(table_bits + root_bits, Word(table - root_table - sub_key));
        sub_key := 0;
      end;
      symbol := symbol_lists[symbol];
      code := ConstructHuffmanCode(len - root_bits, symbol);
      ReplicateValue(@table[kReverseBits[sub_key]], step, table_size, code);
      Inc(sub_key, sub_key_step);
      Dec(count[len]);
    end;
    step := step shl 1;
    sub_key_step := sub_key_step shr 1;
  end;
  Result := total_size;
end;

{ For a code of 1 to 4 symbols, which are in val. num_symbols is one less, and 4
  is 4 with lengths 1, 2, 3, 3 instead of all 2. }
function BrotliBuildSimpleHuffmanTable(table: PHuffmanCode; root_bits: Integer; val: PWord;
  num_symbols: LongWord): LongWord;

  procedure Sort(a, b: Integer);
  var
    t: Word;
  begin
    if val[b] < val[a] then
    begin
      t := val[a];
      val[a] := val[b];
      val[b] := t;
    end;
  end;

var
  table_size, goal_size: LongWord;
  i, k: Integer;
begin
  table_size := 1;
  goal_size := LongWord(1) shl root_bits;
  { for each number of symbols the table can be written down }
  case num_symbols of
    0:
      table[0] := ConstructHuffmanCode(0, val[0]);
    1:
      begin
        Sort(0, 1);
        table[0] := ConstructHuffmanCode(1, val[0]);
        table[1] := ConstructHuffmanCode(1, val[1]);
        table_size := 2;
      end;
    2:
      begin
        Sort(1, 2);
        table[0] := ConstructHuffmanCode(1, val[0]);
        table[1] := ConstructHuffmanCode(2, val[1]);
        table[2] := ConstructHuffmanCode(1, val[0]);
        table[3] := ConstructHuffmanCode(2, val[2]);
        table_size := 4;
      end;
    3:
      begin
        for i := 0 to 2 do
          for k := i + 1 to 3 do
            Sort(i, k);
        table[0] := ConstructHuffmanCode(2, val[0]);
        table[1] := ConstructHuffmanCode(2, val[2]);
        table[2] := ConstructHuffmanCode(2, val[1]);
        table[3] := ConstructHuffmanCode(2, val[3]);
        table_size := 4;
      end;
    4:
      begin
        Sort(2, 3);
        for i := 0 to 3 do
          table[i * 2] := ConstructHuffmanCode(1, val[0]);
        table[1] := ConstructHuffmanCode(2, val[1]);
        table[3] := ConstructHuffmanCode(3, val[2]);
        table[5] := ConstructHuffmanCode(2, val[1]);
        table[7] := ConstructHuffmanCode(3, val[3]);
        table_size := 8;
      end;
  end;
  { a small table is repeated until it is large enough }
  while table_size <> goal_size do
  begin
    Move(table[0], table[table_size], table_size * SizeOf(table[0]));
    table_size := table_size shl 1;
  end;
  Result := goal_size;
end;

procedure BrotliDecoderInitCmdLut;
const
  kInsertLengthExtraBits: array[0..23] of Byte = (
    0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 12, 14, 24);
  kCopyLengthExtraBits: array[0..23] of Byte = (
    0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 7, 8, 9, 10, 24);
  kCellPos: array[0..10] of Byte = (0, 1, 0, 1, 8, 9, 2, 16, 10, 17, 18);
var
  insert_length_offsets, copy_length_offsets: array[0..23] of Word;
  i, symbol, cell_pos, copy_code, insert_code: Integer;
  item: PCmdLutElement;
begin
  { each length begins where the one before ends, with its extra bits }
  insert_length_offsets[0] := 0;
  copy_length_offsets[0] := 2;
  for i := 0 to 22 do
  begin
    insert_length_offsets[i + 1] := insert_length_offsets[i] + 1 shl kInsertLengthExtraBits[i];
    copy_length_offsets[i + 1] := copy_length_offsets[i] + 1 shl kCopyLengthExtraBits[i];
  end;
  for symbol := 0 to BROTLI_NUM_COMMAND_SYMBOLS - 1 do
  begin
    item := @kCmdLut[symbol];
    { the commands are in cells of 64, and the cell says which lengths go
      together }
    cell_pos := kCellPos[symbol shr 6];
    copy_code := (cell_pos shl 3) and $18 + symbol and 7;
    insert_code := cell_pos and $18 + (symbol shr 3) and 7;
    item.copy_len_extra_bits := kCopyLengthExtraBits[copy_code];
    item.copy_len_offset := copy_length_offsets[copy_code];
    { how the distance is read depends on whether the copy is short }
    if item.copy_len_offset > 4 then
      item.context := 3
    else
      item.context := item.copy_len_offset - 2;
    { the first two cells always use the last distance again }
    if symbol shr 6 >= 2 then
      item.distance_code := -1
    else
      item.distance_code := 0;
    item.insert_len_extra_bits := kInsertLengthExtraBits[insert_code];
    item.insert_len_offset := insert_length_offsets[insert_code];
  end;
end;

procedure InitReverseBits;
var
  i, bit: Integer;
begin
  { each byte with its bits in the opposite order }
  for i := 0 to 255 do
  begin
    kReverseBits[i] := 0;
    for bit := 0 to 7 do
      if i and (1 shl bit) <> 0 then
        kReverseBits[i] := kReverseBits[i] or ($80 shr bit);
  end;
end;

{ What the decoder knows while it works. }

function BrotliDefaultAllocFunc(opaque: Pointer; size: SizeUInt): Pointer;
begin
  Result := GetMem(size);
end;

procedure BrotliDefaultFreeFunc(opaque, address: Pointer);
begin
  FreeMem(address);
end;

procedure BrotliDecoderStateInit(s: PBrotliDecoderState; alloc_func: brotli_alloc_func;
  free_func: brotli_free_func; opaque: Pointer);
begin
  { most of it starts as 0 or nil, or as the first state }
  FillChar(s^, SizeOf(s^), 0);
  { with functions of the caller, or with those of the program }
  if Assigned(alloc_func) then
  begin
    s.alloc_func := alloc_func;
    s.free_func := free_func;
    s.memory_manager_opaque := opaque;
  end
  else
  begin
    s.alloc_func := @BrotliDefaultAllocFunc;
    s.free_func := @BrotliDefaultFreeFunc;
  end;
  { a small window that grows }
  s.canny_ringbuffer_allocation := True;
  { the four distances that count as the last ones at the beginning }
  s.dist_rb[0] := 16;
  s.dist_rb[1] := 15;
  s.dist_rb[2] := 11;
  s.dist_rb[3] := 4;
end;

function Alloc(s: PBrotliDecoderState; size: SizeUInt): Pointer; inline;
begin
  Result := s.alloc_func(s.memory_manager_opaque, size);
end;

procedure Free(s: PBrotliDecoderState; var p); inline;
begin
  s.free_func(s.memory_manager_opaque, Pointer(p));
  Pointer(p) := nil;
end;

procedure BrotliDecoderStateMetablockBegin(s: PBrotliDecoderState);
var
  i: Integer;
begin
  { the beginning of a metablock: nothing is known about its codes }
  s.meta_block_remaining_len := 0;
  for i := 0 to 2 do
  begin
    s.block_length[i] := BROTLI_BLOCK_SIZE_CAP;
    s.num_block_types[i] := 1;
    s.block_type_rb[i * 2] := 1;
    s.block_type_rb[i * 2 + 1] := 0;
  end;
  s.context_map := nil;
  s.context_modes := nil;
  s.dist_context_map := nil;
  s.context_map_slice := nil;
  s.literal_htree := nil;
  s.dist_context_map_slice := nil;
  s.dist_htree_index := 0;
  s.context_lookup := nil;
  s.literal_hgroup.codes := nil;
  s.literal_hgroup.htrees := nil;
  s.insert_copy_hgroup.codes := nil;
  s.insert_copy_hgroup.htrees := nil;
  s.distance_hgroup.codes := nil;
  s.distance_hgroup.htrees := nil;
end;

{ what belongs to one metablock only }
procedure BrotliDecoderStateCleanupAfterMetablock(s: PBrotliDecoderState);
begin
  Free(s, s.context_modes);
  Free(s, s.context_map);
  Free(s, s.dist_context_map);
  { the codes are in the same piece of memory }
  Free(s, s.literal_hgroup.htrees);
  Free(s, s.insert_copy_hgroup.htrees);
  Free(s, s.distance_hgroup.htrees);
end;

procedure BrotliDecoderStateCleanup(s: PBrotliDecoderState);
begin
  BrotliDecoderStateCleanupAfterMetablock(s);
  Free(s, s.compound_dictionary);
  Free(s, s.ringbuffer);
  Free(s, s.block_type_trees);
end;

function BrotliDecoderHuffmanTreeGroupInit(s: PBrotliDecoderState; var group: HuffmanTreeGroup;
  alphabet_size_max, alphabet_size_limit, ntrees: brotli_reg_t): Boolean;
var
  { 376 is the most the second tables can need, for codes of up to 15 bits and 8
    bits in the first table }
  max_table_size: SizeUInt;
begin
  { enough for the largest table of this alphabet }
  max_table_size := alphabet_size_limit + 376;
  group.alphabet_size_max := alphabet_size_max;
  group.alphabet_size_limit := alphabet_size_limit;
  group.num_htrees := ntrees;
  { the list of tables, and behind it the tables themselves }
  group.htrees := Alloc(s, ntrees * (max_table_size * SizeOf(HuffmanCode) + SizeOf(PHuffmanCode)));
  if group.htrees = nil then
    group.codes := nil
  else
    group.codes := PHuffmanCode(@group.htrees[ntrees]);
  Result := group.htrees <> nil;
end;

function BrotliDecoderSetParameter(state: PBrotliDecoderState; param: BrotliDecoderParameter;
  value: LongWord): Boolean;
begin
  { too late: it has begun to read }
  if state.state <> BROTLI_STATE_UNINITED then
    Exit(False);
  case param of
    BROTLI_DECODER_PARAM_DISABLE_RING_BUFFER_REALLOCATION: state.canny_ringbuffer_allocation := value = 0;
    BROTLI_DECODER_PARAM_LARGE_WINDOW: state.large_window := value <> 0;
  end;
  Result := True;
end;

function BrotliDecoderCreateInstance(alloc_func: brotli_alloc_func; free_func: brotli_free_func;
  opaque: Pointer): PBrotliDecoderState;
begin
  { one of them alone would be of no use }
  if Assigned(alloc_func) <> Assigned(free_func) then
    Exit(nil);
  if Assigned(alloc_func) then
    Result := alloc_func(opaque, SizeOf(BrotliDecoderState))
  else
    Result := BrotliDefaultAllocFunc(nil, SizeOf(BrotliDecoderState));
  if Result <> nil then
    BrotliDecoderStateInit(Result, alloc_func, free_func, opaque);
end;

procedure BrotliDecoderDestroyInstance(state: PBrotliDecoderState);
begin
  if state = nil then
    Exit;
  BrotliDecoderStateCleanup(state);
  state.free_func(state.memory_manager_opaque, state);
end;

{ Reading what comes before the data. }

{ The size of the window: 1 to 7 bits. }
function DecodeWindowBits(s: PBrotliDecoderState; br: PBrotliBitReader): BrotliDecoderErrorCode;
var
  n: brotli_reg_t;
  large_window: Boolean;
begin
  large_window := s.large_window;
  s.large_window := False;
  Result := BROTLI_DECODER_SUCCESS;
  { the most frequent sizes take the fewest bits }
  BrotliTakeBits(br, 1, n);
  if n = 0 then
  begin
    s.window_bits := 16;
    Exit;
  end;
  BrotliTakeBits(br, 3, n);
  if n <> 0 then
  begin
    s.window_bits := 17 + n;
    Exit;
  end;
  BrotliTakeBits(br, 3, n);
  if n = 0 then
    s.window_bits := 17
  else if n > 1 then
    s.window_bits := 8 + n
  else
  begin
    { this is where the large windows are }
    if not large_window then
      Exit(BROTLI_DECODER_ERROR_FORMAT_WINDOW_BITS);
    BrotliTakeBits(br, 1, n);
    if n = 1 then
      Exit(BROTLI_DECODER_ERROR_FORMAT_WINDOW_BITS);
    s.large_window := True;
  end;
end;

{ A number from 0 to 255. value has to be kept until it is read. }
function DecodeVarLenUint8(s: PBrotliDecoderState; br: PBrotliBitReader; var value: brotli_reg_t):
  BrotliDecoderErrorCode;
var
  bits: brotli_reg_t;
begin
  Result := BROTLI_DECODER_SUCCESS;
  { 0 has one bit }
  if s.substate_decode_uint8 = BROTLI_STATE_DECODE_UINT8_NONE then
  begin
    if not BrotliSafeReadBits(br, 1, bits) then
      Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
    if bits = 0 then
    begin
      value := 0;
      Exit;
    end;
    s.substate_decode_uint8 := BROTLI_STATE_DECODE_UINT8_SHORT;
  end;
  if s.substate_decode_uint8 = BROTLI_STATE_DECODE_UINT8_SHORT then
  begin
    { how many bits follow }
    if not BrotliSafeReadBits(br, 3, bits) then
      Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
    { none: it is 1 }
    if bits = 0 then
    begin
      value := 1;
      s.substate_decode_uint8 := BROTLI_STATE_DECODE_UINT8_NONE;
      Exit;
    end;
    value := bits;
    s.substate_decode_uint8 := BROTLI_STATE_DECODE_UINT8_LONG;
  end;
  if not BrotliSafeReadBits(br, value, bits) then
    Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
  value := (brotli_reg_t(1) shl value) + bits;
  s.substate_decode_uint8 := BROTLI_STATE_DECODE_UINT8_NONE;
end;

{ The start of a metablock: how long it is, and what kind. }
function DecodeMetaBlockLength(s: PBrotliDecoderState; br: PBrotliBitReader): BrotliDecoderErrorCode;
var
  bits: brotli_reg_t;
begin
  while True do
    case s.substate_metablock_header of
      BROTLI_STATE_METABLOCK_HEADER_NONE:
        begin
          { is it the last one? }
          if not BrotliSafeReadBits(br, 1, bits) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          s.is_last_metablock := bits <> 0;
          s.meta_block_remaining_len := 0;
          s.is_uncompressed := False;
          s.is_metadata := False;
          if s.is_last_metablock then
            s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_EMPTY
          else
            s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_NIBBLES;
        end;

      BROTLI_STATE_METABLOCK_HEADER_EMPTY:
        begin
          { the last one may be empty }
          if not BrotliSafeReadBits(br, 1, bits) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          if bits <> 0 then
            Break;
          s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_NIBBLES;
        end;

      BROTLI_STATE_METABLOCK_HEADER_NIBBLES:
        begin
          { the length has 4, 5 or 6 pieces of 4 bits; 3 stands for metadata }
          if not BrotliSafeReadBits(br, 2, bits) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          s.size_nibbles := bits + 4;
          s.loop_counter := 0;
          if bits = 3 then
          begin
            s.is_metadata := True;
            s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_RESERVED;
          end
          else
            s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_SIZE;
        end;

      BROTLI_STATE_METABLOCK_HEADER_SIZE:
        begin
          while s.loop_counter < s.size_nibbles do
          begin
            { four bits at a time, the lowest first }
            if not BrotliSafeReadBits(br, 4, bits) then
              Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
            { a zero at the end could have been left out }
            if (s.loop_counter + 1 = s.size_nibbles) and (s.size_nibbles > 4) and (bits = 0) then
              Exit(BROTLI_DECODER_ERROR_FORMAT_EXUBERANT_NIBBLE);
            s.meta_block_remaining_len := s.meta_block_remaining_len or (Integer(bits) shl (s.loop_counter * 4));
            Inc(s.loop_counter);
          end;
          s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_UNCOMPRESSED;
        end;

      BROTLI_STATE_METABLOCK_HEADER_UNCOMPRESSED:
        begin
          { the last one is always compressed }
          if not s.is_last_metablock then
          begin
            if not BrotliSafeReadBits(br, 1, bits) then
              Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
            s.is_uncompressed := bits <> 0;
          end;
          { the length is written as one less }
          Inc(s.meta_block_remaining_len);
          Break;
        end;

      BROTLI_STATE_METABLOCK_HEADER_RESERVED:
        begin
          if not BrotliSafeReadBits(br, 1, bits) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          { this bit must be 0 }
          if bits <> 0 then
            Exit(BROTLI_DECODER_ERROR_FORMAT_RESERVED);
          s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_BYTES;
        end;

      BROTLI_STATE_METABLOCK_HEADER_BYTES:
        begin
          { how many bytes the length of the metadata has }
          if not BrotliSafeReadBits(br, 2, bits) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          if bits = 0 then
            Break;
          s.size_nibbles := bits;
          s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_METADATA;
        end;

      BROTLI_STATE_METABLOCK_HEADER_METADATA:
        begin
          while s.loop_counter < s.size_nibbles do
          begin
            { one byte at a time }
            if not BrotliSafeReadBits(br, 8, bits) then
              Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
            if (s.loop_counter + 1 = s.size_nibbles) and (s.size_nibbles > 1) and (bits = 0) then
              Exit(BROTLI_DECODER_ERROR_FORMAT_EXUBERANT_META_NIBBLE);
            s.meta_block_remaining_len := s.meta_block_remaining_len or (Integer(bits) shl (s.loop_counter * 8));
            Inc(s.loop_counter);
          end;
          Inc(s.meta_block_remaining_len);
          Break;
        end;
    end;
  s.substate_metablock_header := BROTLI_STATE_METABLOCK_HEADER_NONE;
  Result := BROTLI_DECODER_SUCCESS;
end;

{ The symbol that bits, which are at least 15, start with. }
function DecodeSymbol(bits: brotli_reg_t; table: PHuffmanCode; br: PBrotliBitReader): brotli_reg_t; inline;
begin
  { most codes are found in the first table }
  Inc(table, bits and HUFFMAN_TABLE_MASK);
  { the others are in a second one }
  if table.bits > HUFFMAN_TABLE_BITS then
  begin
    BrotliDropBits(br, HUFFMAN_TABLE_BITS);
    Inc(table, table.value + (bits shr HUFFMAN_TABLE_BITS) and BitMask(table.bits - HUFFMAN_TABLE_BITS));
  end;
  BrotliDropBits(br, table.bits);
  Result := table.value;
end;

function ReadSymbol(table: PHuffmanCode; br: PBrotliBitReader): brotli_reg_t; inline;
begin
  BrotliFillBitWindow(br);
  Result := DecodeSymbol(br.val_, table, br);
end;

{ For when there are less than 15 bits left, which may still be enough. }
function SafeDecodeSymbol(table: PHuffmanCode; br: PBrotliBitReader; out symbol: brotli_reg_t): Boolean;
var
  val, available_bits: brotli_reg_t;
begin
  symbol := 0;
  available_bits := br.bit_pos_;
  { without any bits only a code of no bits can be read }
  if available_bits = 0 then
  begin
    symbol := table.value;
    Exit(table.bits = 0);
  end;
  val := br.val_;
  Inc(table, val and HUFFMAN_TABLE_MASK);
  { a short code: are its bits all there? }
  if table.bits <= HUFFMAN_TABLE_BITS then
  begin
    if table.bits > available_bits then
      Exit(False);
    BrotliDropBits(br, table.bits);
    symbol := table.value;
    Exit(True);
  end;
  { the second table needs more than eight bits }
  if available_bits <= HUFFMAN_TABLE_BITS then
    Exit(False);
  val := (val and BitMask(table.bits)) shr HUFFMAN_TABLE_BITS;
  Dec(available_bits, HUFFMAN_TABLE_BITS);
  Inc(table, table.value + val);
  if available_bits < table.bits then
    Exit(False);
  BrotliDropBits(br, HUFFMAN_TABLE_BITS + table.bits);
  symbol := table.value;
  Result := True;
end;

function SafeReadSymbol(table: PHuffmanCode; br: PBrotliBitReader; out symbol: brotli_reg_t): Boolean;
var
  val: brotli_reg_t;
begin
  { with 15 bits any code can be read }
  if BrotliSafeGetBits(br, 15, val) then
  begin
    symbol := DecodeSymbol(val, table, br);
    Exit(True);
  end;
  Result := SafeDecodeSymbol(table, br, symbol);
end;

{ For a code of 1 to 4 symbols, which are written out. h.symbol is one less. }
function ReadSimpleHuffmanSymbols(alphabet_size_max, alphabet_size_limit: brotli_reg_t; s: PBrotliDecoderState):
  BrotliDecoderErrorCode;
var
  h: PBrotliMetablockHeaderArena;
  max_bits, v: brotli_reg_t;
  i, k: Integer;
begin
  h := @s.header;
  max_bits := 0;
  { as many bits as the largest symbol needs }
  while (alphabet_size_max - 1) shr max_bits <> 0 do
    Inc(max_bits);
  while h.sub_loop_counter <= h.symbol do
  begin
    if not BrotliSafeReadBits(@s.br, max_bits, v) then
      Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
    { a symbol the alphabet does not have }
    if v >= alphabet_size_limit then
      Exit(BROTLI_DECODER_ERROR_FORMAT_SIMPLE_HUFFMAN_ALPHABET);
    h.symbols_lists_array[h.sub_loop_counter] := v;
    Inc(h.sub_loop_counter);
  end;
  { no symbol twice }
  for i := 0 to Integer(h.symbol) - 1 do
    for k := i + 1 to h.symbol do
      if h.symbols_lists_array[i] = h.symbols_lists_array[k] then
        Exit(BROTLI_DECODER_ERROR_FORMAT_SIMPLE_HUFFMAN_SAME);
  Result := BROTLI_DECODER_SUCCESS;
end;

{ The next symbol has a code of code_len bits, or none if that is 0. }
procedure ProcessSingleCodeLength(h: PBrotliMetablockHeaderArena; code_len: brotli_reg_t);
begin
  h.repeat_ := 0;
  if code_len <> 0 then
  begin
    { it is added to the list of symbols with this length }
    h.symbol_lists[h.next_symbol[code_len]] := h.symbol;
    h.next_symbol[code_len] := h.symbol;
    h.prev_code_len := code_len;
    { a short code leaves less room for others }
    Dec(h.space, 32768 shr code_len);
    Inc(h.code_length_histo[code_len]);
  end;
  Inc(h.symbol);
end;

{ The next few symbols are as the last that had a code, or, if code_len is 17,
  have none. Two of these after each other make one larger number. }
procedure ProcessRepeatedCodeLength(h: PBrotliMetablockHeaderArena;
  code_len, repeat_delta, alphabet_size: brotli_reg_t);
var
  old_repeat, extra_bits, new_len, last: brotli_reg_t;
  next: Integer;
begin
  extra_bits := 3;
  new_len := 0;
  { the last length again, in two bits, or zeros, in three }
  if code_len = BROTLI_REPEAT_PREVIOUS_CODE_LENGTH then
  begin
    new_len := h.prev_code_len;
    extra_bits := 2;
  end;
  { another length: it is counted from the beginning }
  if h.repeat_code_len <> new_len then
  begin
    h.repeat_ := 0;
    h.repeat_code_len := new_len;
  end;
  old_repeat := h.repeat_;
  { two in a row make a larger number }
  if h.repeat_ > 0 then
    h.repeat_ := (h.repeat_ - 2) shl extra_bits;
  Inc(h.repeat_, repeat_delta + 3);
  repeat_delta := h.repeat_ - old_repeat;
  if h.symbol + repeat_delta > alphabet_size then
  begin
    { too many. ReadHuffmanCode sees that space is not 0 }
    h.symbol := alphabet_size;
    h.space := $FFFFF;
    Exit;
  end;
  { all of them go into the list at once }
  if h.repeat_code_len <> 0 then
  begin
    last := h.symbol + repeat_delta;
    next := h.next_symbol[h.repeat_code_len];
    repeat
      h.symbol_lists[next] := h.symbol;
      next := h.symbol;
      Inc(h.symbol);
    until h.symbol = last;
    h.next_symbol[h.repeat_code_len] := next;
    Dec(h.space, repeat_delta shl (15 - h.repeat_code_len));
    Inc(h.code_length_histo[h.repeat_code_len], repeat_delta);
  end
  else
    Inc(h.symbol, repeat_delta);
end;

{ How many bits the code of each symbol has. }
function ReadSymbolCodeLengths(alphabet_size: brotli_reg_t; s: PBrotliDecoderState): BrotliDecoderErrorCode;
var
  br: PBrotliBitReader;
  h: PBrotliMetablockHeaderArena;
  p: PHuffmanCode;
  code_len, extra_bits, repeat_delta: brotli_reg_t;
begin
  br := @s.br;
  h := @s.header;
  { at least one bit is needed }
  if not BrotliWarmupBitReader(br) then
    Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
  { space is what the codes so far leave for others. Below 0 is a large number }
  while (h.symbol < alphabet_size) and (h.space > 0) do
  begin
    { near the end the careful version goes on }
    if not BrotliCheckInputAmount(br) then
      Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
    BrotliFillBitWindow(br);
    { the code of the length }
    p := @h.table[br.val_ and BitMask(BROTLI_HUFFMAN_MAX_CODE_LENGTH_CODE_LENGTH)];
    BrotliDropBits(br, p.bits);
    code_len := p.value;
    if code_len < BROTLI_REPEAT_PREVIOUS_CODE_LENGTH then
      ProcessSingleCodeLength(h, code_len)
    else
    begin
      { 2 for 16, and 3 for 17 }
      extra_bits := code_len - 14;
      BrotliTakeBits(br, extra_bits, repeat_delta);
      ProcessRepeatedCodeLength(h, code_len, repeat_delta, alphabet_size);
    end;
  end;
  Result := BROTLI_DECODER_SUCCESS;
end;

function SafeReadSymbolCodeLengths(alphabet_size: brotli_reg_t; s: PBrotliDecoderState): BrotliDecoderErrorCode;
var
  br: PBrotliBitReader;
  h: PBrotliMetablockHeaderArena;
  p: PHuffmanCode;
  code_len, extra_bits, repeat_delta, bits: brotli_reg_t;
begin
  br := @s.br;
  h := @s.header;
  { the same, but it looks whether the bits are there }
  while (h.symbol < alphabet_size) and (h.space > 0) do
  begin
    bits := br.val_;
    if br.bit_pos_ = 0 then
      bits := 0;
    p := @h.table[bits and BitMask(BROTLI_HUFFMAN_MAX_CODE_LENGTH_CODE_LENGTH)];
    code_len := p.value;
    extra_bits := 0;
    if code_len >= BROTLI_REPEAT_PREVIOUS_CODE_LENGTH then
      extra_bits := code_len - 14;
    { one byte more, and then the same once more }
    if p.bits + extra_bits > br.bit_pos_ then
    begin
      if not BrotliPullByte(br) then
        Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
      Continue;
    end;
    BrotliDropBits(br, p.bits + extra_bits);
    if code_len < BROTLI_REPEAT_PREVIOUS_CODE_LENGTH then
      ProcessSingleCodeLength(h, code_len)
    else
    begin
      repeat_delta := (bits shr p.bits) and BitMask(extra_bits);
      ProcessRepeatedCodeLength(h, code_len, repeat_delta, alphabet_size);
    end;
  end;
  Result := BROTLI_DECODER_SUCCESS;
end;

{ The code that the lengths of the codes are in. Uses repeat_ to count. }
function ReadCodeLengthCodeLengths(s: PBrotliDecoderState): BrotliDecoderErrorCode;
var
  br: PBrotliBitReader;
  h: PBrotliMetablockHeaderArena;
  ix, v: brotli_reg_t;
begin
  br := @s.br;
  h := @s.header;
  while h.sub_loop_counter < BROTLI_CODE_LENGTH_CODES do
  begin
    { at the end fewer than four bits may be enough }
    if not BrotliSafeGetBits(br, 4, ix) then
    begin
      ix := 0;
      if br.bit_pos_ <> 0 then
        ix := br.val_ and $F;
      if kCodeLengthPrefixLength[ix] > br.bit_pos_ then
        Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
    end;
    v := kCodeLengthPrefixValue[ix];
    BrotliDropBits(br, kCodeLengthPrefixLength[ix]);
    { the lengths come in the order of how often they are used }
    h.code_length_code_lengths[kCodeLengthCodeOrder[h.sub_loop_counter]] := v;
    if v <> 0 then
    begin
      Dec(h.space, 32 shr v);
      Inc(h.repeat_);
      Inc(h.code_length_histo[v]);
      { 0, or below it }
      if h.space - 1 >= 32 then
        Break;
    end;
    Inc(h.sub_loop_counter);
  end;
  { the lengths must fill the code, unless there is only one }
  if (h.repeat_ <> 1) and (h.space <> 0) then
    Exit(BROTLI_DECODER_ERROR_FORMAT_CL_SPACE);
  Result := BROTLI_DECODER_SUCCESS;
end;

{ Reads a Huffman code, and makes its table. If only some of the alphabet can be
  used alphabet_size_limit is how much. opt_table_size, if not nil, gets how many
  entries the table has. }
function ReadHuffmanCode(alphabet_size_max, alphabet_size_limit: brotli_reg_t; table: PHuffmanCode;
  opt_table_size: Pbrotli_reg_t; s: PBrotliDecoderState): BrotliDecoderErrorCode;
var
  br: PBrotliBitReader;
  h: PBrotliMetablockHeaderArena;
  bits, table_size: brotli_reg_t;
  i: Integer;
begin
  br := @s.br;
  h := @s.header;
  while True do
    case h.substate_huffman of
      BROTLI_STATE_HUFFMAN_NONE:
        begin
          if not BrotliSafeReadBits(br, 2, h.sub_loop_counter) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          { 1 is for simple codes, and others say how many lengths to leave out }
          if h.sub_loop_counter = 1 then
            h.substate_huffman := BROTLI_STATE_HUFFMAN_SIMPLE_SIZE
          else
          begin
            h.space := 32;
            h.repeat_ := 0;
            FillChar(h.code_length_histo, SizeOf(h.code_length_histo), 0);
            FillChar(h.code_length_code_lengths, SizeOf(h.code_length_code_lengths), 0);
            h.substate_huffman := BROTLI_STATE_HUFFMAN_COMPLEX;
          end;
        end;

      BROTLI_STATE_HUFFMAN_SIMPLE_SIZE:
        begin
          if not BrotliSafeReadBits(br, 2, h.symbol) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          h.sub_loop_counter := 0;
          h.substate_huffman := BROTLI_STATE_HUFFMAN_SIMPLE_READ;
        end;

      BROTLI_STATE_HUFFMAN_SIMPLE_READ:
        begin
          { the symbols themselves }
          Result := ReadSimpleHuffmanSymbols(alphabet_size_max, alphabet_size_limit, s);
          if Result <> BROTLI_DECODER_SUCCESS then
            Exit;
          h.substate_huffman := BROTLI_STATE_HUFFMAN_SIMPLE_BUILD;
        end;

      BROTLI_STATE_HUFFMAN_SIMPLE_BUILD:
        begin
          { four symbols can have two kinds of lengths }
          if h.symbol = 3 then
          begin
            if not BrotliSafeReadBits(br, 1, bits) then
              Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
            Inc(h.symbol, bits);
          end;
          table_size := BrotliBuildSimpleHuffmanTable(table, HUFFMAN_TABLE_BITS, @h.symbols_lists_array, h.symbol);
          Break;
        end;

      BROTLI_STATE_HUFFMAN_COMPLEX:
        begin
          { first the code of the lengths, and its table }
          Result := ReadCodeLengthCodeLengths(s);
          if Result <> BROTLI_DECODER_SUCCESS then
            Exit;
          BrotliBuildCodeLengthsHuffmanTable(@h.table, @h.code_length_code_lengths, @h.code_length_histo);
          FillChar(h.code_length_histo, SizeOf(h.code_length_histo), 0);
          { the lists of symbols are empty }
          for i := 0 to BROTLI_HUFFMAN_MAX_CODE_LENGTH do
          begin
            h.next_symbol[i] := i - (BROTLI_HUFFMAN_MAX_CODE_LENGTH + 1);
            h.symbol_lists[h.next_symbol[i]] := $FFFF;
          end;
          h.symbol := 0;
          { what a repeated length means before there was any }
          h.prev_code_len := BROTLI_INITIAL_REPEATED_CODE_LENGTH;
          h.repeat_ := 0;
          h.repeat_code_len := 0;
          h.space := 32768;
          h.substate_huffman := BROTLI_STATE_HUFFMAN_LENGTH_SYMBOLS;
        end;

      BROTLI_STATE_HUFFMAN_LENGTH_SYMBOLS:
        begin
          { then the lengths of all symbols, and the table }
          Result := ReadSymbolCodeLengths(alphabet_size_limit, s);
          if Result = BROTLI_DECODER_NEEDS_MORE_INPUT then
            Result := SafeReadSymbolCodeLengths(alphabet_size_limit, s);
          if Result <> BROTLI_DECODER_SUCCESS then
            Exit;
          { the lengths do not fill the code }
          if h.space <> 0 then
            Exit(BROTLI_DECODER_ERROR_FORMAT_HUFFMAN_SPACE);
          table_size := BrotliBuildHuffmanTable(table, HUFFMAN_TABLE_BITS, h.symbol_lists, @h.code_length_histo);
          Break;
        end;
    end;
  if opt_table_size <> nil then
    opt_table_size^ := table_size;
  h.substate_huffman := BROTLI_STATE_HUFFMAN_NONE;
  Result := BROTLI_DECODER_SUCCESS;
end;

function ReadBlockLength(table: PHuffmanCode; br: PBrotliBitReader): brotli_reg_t;
var
  code: brotli_reg_t;
begin
  { a code that gives the first number of a range, and extra bits }
  code := ReadSymbol(table, br);
  Result := _kBrotliPrefixCodeRanges[code].offset + BrotliReadBits(br, _kBrotliPrefixCodeRanges[code].nbits);
end;

{ Can be called again with more input, and goes on where it was. }
function SafeReadBlockLength(s: PBrotliDecoderState; var length: brotli_reg_t; table: PHuffmanCode;
  br: PBrotliBitReader): Boolean;
var
  index, bits: brotli_reg_t;
begin
  { the code was read already, if only its bits were missing }
  if s.substate_read_block_length = BROTLI_STATE_READ_BLOCK_LENGTH_NONE then
  begin
    if not SafeReadSymbol(table, br, index) then
      Exit(False);
  end
  else
    index := s.block_length_index;
  { not enough: it goes on here the next time }
  if not BrotliSafeReadBits(br, _kBrotliPrefixCodeRanges[index].nbits, bits) then
  begin
    s.block_length_index := index;
    s.substate_read_block_length := BROTLI_STATE_READ_BLOCK_LENGTH_SUFFIX;
    Exit(False);
  end;
  length := _kBrotliPrefixCodeRanges[index].offset + bits;
  s.substate_read_block_length := BROTLI_STATE_READ_BLOCK_LENGTH_NONE;
  Result := True;
end;

{ Each byte of v says where in a list a number is, which then goes to the front
  of it. The list starts as 0, 1, 2 and so on. }
procedure InverseMoveToFrontTransform(v: PByte; v_len: brotli_reg_t);
var
  mtf: array[0..255] of Byte;
  i: SizeInt;
  index, value: Byte;
begin
  for i := 0 to 255 do
    mtf[i] := i;
  for i := 0 to SizeInt(v_len) - 1 do
  begin
    { the number at this place goes to the front }
    index := v[i];
    value := mtf[index];
    v[i] := value;
    Move(mtf[0], mtf[1], index);
    mtf[0] := value;
  end;
end;

{ Reads the codes of a group, one after the other. }
function HuffmanTreeGroupDecode(group: PHuffmanTreeGroup; s: PBrotliDecoderState): BrotliDecoderErrorCode;
var
  h: PBrotliMetablockHeaderArena;
  table_size: brotli_reg_t;
begin
  h := @s.header;
  { the first call for this group }
  if h.substate_tree_group <> BROTLI_STATE_TREE_GROUP_LOOP then
  begin
    h.next := group.codes;
    h.htree_index := 0;
    h.substate_tree_group := BROTLI_STATE_TREE_GROUP_LOOP;
  end;
  while h.htree_index < group.num_htrees do
  begin
    Result := ReadHuffmanCode(group.alphabet_size_max, group.alphabet_size_limit, h.next, @table_size, s);
    if Result <> BROTLI_DECODER_SUCCESS then
      Exit;
    { where the table begins, and where the next can begin }
    group.htrees[h.htree_index] := h.next;
    Inc(h.next, table_size);
    Inc(h.htree_index);
  end;
  h.substate_tree_group := BROTLI_STATE_TREE_GROUP_NONE;
  Result := BROTLI_DECODER_SUCCESS;
end;

{ Which code each context uses. Makes room for it in context_map. }
function DecodeContextMap(context_map_size: brotli_reg_t; var num_htrees: brotli_reg_t; var context_map: PByte;
  s: PBrotliDecoderState): BrotliDecoderErrorCode;
const
  kNone = $FFFF;
var
  br: PBrotliBitReader;
  h: PBrotliMetablockHeaderArena;
  bits, reps: brotli_reg_t;
begin
  br := @s.br;
  h := @s.header;
  while True do
    case h.substate_context_map of
      BROTLI_STATE_CONTEXT_MAP_NONE:
        begin
          { how many different codes there are }
          Result := DecodeVarLenUint8(s, br, num_htrees);
          if Result <> BROTLI_DECODER_SUCCESS then
            Exit;
          Inc(num_htrees);
          h.context_index := 0;
          context_map := Alloc(s, context_map_size);
          if context_map = nil then
            Exit(BROTLI_DECODER_ERROR_ALLOC_CONTEXT_MAP);
          { with one code there is nothing to read }
          if num_htrees <= 1 then
          begin
            FillChar(context_map^, context_map_size, 0);
            Exit;
          end;
          h.substate_context_map := BROTLI_STATE_CONTEXT_MAP_READ_PREFIX;
        end;

      BROTLI_STATE_CONTEXT_MAP_READ_PREFIX:
        begin
          { 0, or 1 and 4 bits. The original wants 5 bits even for the 0, and
            there are always more after it }
          if not BrotliSafeGetBits(br, 5, bits) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          { rows of zeros can be written short }
          if bits and 1 <> 0 then
          begin
            h.max_run_length_prefix := bits shr 1 + 1;
            BrotliDropBits(br, 5);
          end
          else
          begin
            h.max_run_length_prefix := 0;
            BrotliDropBits(br, 1);
          end;
          h.substate_context_map := BROTLI_STATE_CONTEXT_MAP_HUFFMAN;
        end;

      BROTLI_STATE_CONTEXT_MAP_HUFFMAN:
        begin
          { the code in which the map is written }
          bits := num_htrees + h.max_run_length_prefix;
          Result := ReadHuffmanCode(bits, bits, @h.context_map_table, nil, s);
          if Result <> BROTLI_DECODER_SUCCESS then
            Exit;
          h.code := kNone;
          h.substate_context_map := BROTLI_STATE_CONTEXT_MAP_DECODE;
        end;

      BROTLI_STATE_CONTEXT_MAP_DECODE:
        begin
          while (h.context_index < context_map_size) or (h.code <> kNone) do
          begin
            { if there is a code, only its bits were missing }
            if h.code = kNone then
            begin
              if not SafeReadSymbol(@h.context_map_table, br, h.code) then
              begin
                h.code := kNone;
                Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
              end;
              { one number of the map }
              if (h.code = 0) or (h.code > h.max_run_length_prefix) then
              begin
                if h.code <> 0 then
                  Dec(h.code, h.max_run_length_prefix);
                context_map[h.context_index] := h.code;
                Inc(h.context_index);
                h.code := kNone;
                Continue;
              end;
            end;
            { a row of zeros }
            if not BrotliSafeReadBits(br, h.code, reps) then
              Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
            Inc(reps, brotli_reg_t(1) shl h.code);
            h.code := kNone;
            if h.context_index + reps > context_map_size then
              Exit(BROTLI_DECODER_ERROR_FORMAT_CONTEXT_MAP_REPEAT);
            FillChar(context_map[h.context_index], reps, 0);
            Inc(h.context_index, reps);
          end;
          h.substate_context_map := BROTLI_STATE_CONTEXT_MAP_TRANSFORM;
        end;

      BROTLI_STATE_CONTEXT_MAP_TRANSFORM:
        begin
          { whether the numbers were moved to the front }
          if not BrotliSafeReadBits(br, 1, bits) then
            Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
          if bits <> 0 then
            InverseMoveToFrontTransform(context_map, context_map_size);
          h.substate_context_map := BROTLI_STATE_CONTEXT_MAP_NONE;
          Exit(BROTLI_DECODER_SUCCESS);
        end;
    end;
end;

{ Reading the data. The functions here with safe also work at the end of the
  input, where they take nothing if there is not enough. Without it
  BrotliCheckInputAmount has to have said yes. }

{ The next block of literals (0), commands (1) or distances (2): its type and how
  long it is. }
function DecodeBlockTypeAndLength(safe: Boolean; s: PBrotliDecoderState; tree_type: Integer): BrotliDecoderErrorCode;
var
  type_tree, len_tree: PHuffmanCode;
  br: PBrotliBitReader;
  ringbuffer: Pbrotli_reg_t;
  max_block_type, block_type: brotli_reg_t;
  memento: BrotliBitReaderState;
begin
  max_block_type := s.num_block_types[tree_type];
  type_tree := @s.block_type_trees[tree_type * BROTLI_HUFFMAN_MAX_SIZE_258];
  len_tree := @s.block_len_trees[tree_type * BROTLI_HUFFMAN_MAX_SIZE_26];
  br := @s.br;
  ringbuffer := @s.block_type_rb[tree_type * 2];
  { with one type there can be no other block }
  if max_block_type <= 1 then
    Exit(BROTLI_DECODER_ERROR_FORMAT_BLOCK_SWITCH);
  if not safe then
  begin
    { with enough input: the type, and the length }
    block_type := ReadSymbol(type_tree, br);
    s.block_length[tree_type] := ReadBlockLength(len_tree, br);
  end
  else
  begin
    { near the end all of it is read, or nothing }
    BrotliBitReaderSaveState(br, memento);
    if not SafeReadSymbol(type_tree, br, block_type) then
      Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
    if not SafeReadBlockLength(s, s.block_length[tree_type], len_tree, br) then
    begin
      s.substate_read_block_length := BROTLI_STATE_READ_BLOCK_LENGTH_NONE;
      BrotliBitReaderRestoreState(br, memento);
      Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
    end;
  end;
  { 0 is the one before the last, and 1 the one after it }
  if block_type = 1 then
    block_type := ringbuffer[1] + 1
  else if block_type = 0 then
    block_type := ringbuffer[0]
  else
    Dec(block_type, 2);
  { the types go round }
  if block_type >= max_block_type then
    Dec(block_type, max_block_type);
  { the last two types }
  ringbuffer[0] := ringbuffer[1];
  ringbuffer[1] := block_type;
  Result := BROTLI_DECODER_SUCCESS;
end;

{ Which types of literal blocks have the same code for all contexts. }
procedure DetectTrivialLiteralBlockTypes(s: PBrotliDecoderState);
var
  i, j: Integer;
  slice: PByte;
begin
  FillChar(s.trivial_literal_contexts, SizeOf(s.trivial_literal_contexts), 0);
  for i := 0 to Integer(s.num_block_types[0]) - 1 do
  begin
    slice := @s.context_map[i shl BROTLI_LITERAL_CONTEXT_BITS];
    j := 1;
    { do all contexts have the same code as the first? }
    while (j < 1 shl BROTLI_LITERAL_CONTEXT_BITS) and (slice[j] = slice[0]) do
      Inc(j);
    if j = 1 shl BROTLI_LITERAL_CONTEXT_BITS then
      s.trivial_literal_contexts[i shr 5] := s.trivial_literal_contexts[i shr 5] or (LongWord(1) shl (i and 31));
  end;
end;

procedure PrepareLiteralDecoding(s: PBrotliDecoderState);
var
  block_type: brotli_reg_t;
begin
  { what belongs to the type of the block that begins }
  block_type := s.block_type_rb[1];
  s.context_map_slice := s.context_map + block_type shl BROTLI_LITERAL_CONTEXT_BITS;
  s.trivial_literal_context := (s.trivial_literal_contexts[block_type shr 5] shr (block_type and 31)) and 1 <> 0;
  s.literal_htree := s.literal_hgroup.htrees[s.context_map_slice[0]];
  s.context_lookup := @_kBrotliContextLookupTable[(s.context_modes[block_type] and 3) shl 9];
end;

function DecodeLiteralBlockSwitch(safe: Boolean; s: PBrotliDecoderState): BrotliDecoderErrorCode;
begin
  { a block of another type begins, and with it other codes }
  Result := DecodeBlockTypeAndLength(safe, s, 0);
  if Result = BROTLI_DECODER_SUCCESS then
    PrepareLiteralDecoding(s);
end;

function DecodeCommandBlockSwitch(safe: Boolean; s: PBrotliDecoderState): BrotliDecoderErrorCode;
begin
  Result := DecodeBlockTypeAndLength(safe, s, 1);
  if Result = BROTLI_DECODER_SUCCESS then
    s.htree_command := s.insert_copy_hgroup.htrees[s.block_type_rb[3]];
end;

function DecodeDistanceBlockSwitch(safe: Boolean; s: PBrotliDecoderState): BrotliDecoderErrorCode;
begin
  Result := DecodeBlockTypeAndLength(safe, s, 2);
  if Result = BROTLI_DECODER_SUCCESS then
  begin
    s.dist_context_map_slice := s.dist_context_map + s.block_type_rb[5] shl BROTLI_DISTANCE_CONTEXT_BITS;
    s.dist_htree_index := s.dist_context_map_slice[s.distance_context];
  end;
end;

{ The window, as a ring. With wrap what is past its end does not count. }
function UnwrittenBytes(s: PBrotliDecoderState; wrap: Boolean): SizeUInt;
var
  pos: SizeUInt;
begin
  { all that was read, less what was given }
  pos := s.pos;
  if wrap and (s.pos > s.ringbuffer_size) then
    pos := s.ringbuffer_size;
  Result := s.rb_roundtrips * SizeUInt(s.ringbuffer_size) + pos - s.partial_pos_out;
end;

{ Gives what has not been given yet. With force it asks for more room even if the
  ring buffer can still grow. }
function WriteRingBuffer(s: PBrotliDecoderState; available_out: PSizeUInt; next_out: PPByte; total_out: PSizeUInt;
  force: Boolean): BrotliDecoderErrorCode;
var
  start: PByte;
  to_write, num_written: SizeUInt;
begin
  { what was not given yet, or as much as there is room for }
  start := s.ringbuffer + (s.partial_pos_out and SizeUInt(s.ringbuffer_mask));
  to_write := UnwrittenBytes(s, True);
  num_written := available_out^;
  if num_written > to_write then
    num_written := to_write;
  { there was more than the metablock said }
  if s.meta_block_remaining_len < 0 then
    Exit(BROTLI_DECODER_ERROR_FORMAT_BLOCK_LENGTH_1);
  if next_out <> nil then
    { BrotliDecoderTakeOutput has nil there, and only wants to know where }
    if next_out^ = nil then
      next_out^ := start
    else
    begin
      Move(start^, next_out^^, num_written);
      Inc(next_out^, num_written);
    end;
  Dec(available_out^, num_written);
  Inc(s.partial_pos_out, num_written);
  if total_out <> nil then
    total_out^ := s.partial_pos_out;
  { no more room: the caller has to come again, if the ring is full }
  if num_written < to_write then
  begin
    if (s.ringbuffer_size = 1 shl s.window_bits) or force then
      Exit(BROTLI_DECODER_NEEDS_MORE_OUTPUT);
    Exit(BROTLI_DECODER_SUCCESS);
  end;
  { a full one starts again, if it cannot grow }
  if (s.ringbuffer_size = 1 shl s.window_bits) and (s.pos >= s.ringbuffer_size) then
  begin
    Dec(s.pos, s.ringbuffer_size);
    Inc(s.rb_roundtrips);
    s.should_wrap_ringbuffer := s.pos <> 0;
  end;
  Result := BROTLI_DECODER_SUCCESS;
end;

{ What was written past the end goes to the start. }
procedure WrapRingBuffer(s: PBrotliDecoderState);
begin
  if s.should_wrap_ringbuffer then
  begin
    Move(s.ringbuffer_end^, s.ringbuffer^, s.pos);
    s.should_wrap_ringbuffer := False;
  end;
end;

{ Makes the ring buffer as large as BrotliCalculateRingBufferSize said. }
function BrotliEnsureRingBuffer(s: PBrotliDecoderState): Boolean;
var
  old_ringbuffer: PByte;
begin
  { it has the right size }
  if s.ringbuffer_size = s.new_ringbuffer_size then
    Exit(True);
  old_ringbuffer := s.ringbuffer;
  { a little more, since a step may write past the end }
  s.ringbuffer := Alloc(s, SizeUInt(s.new_ringbuffer_size) + kRingBufferWriteAheadSlack);
  if s.ringbuffer = nil then
  begin
    s.ringbuffer := old_ringbuffer;
    Exit(False);
  end;
  { the two bytes before the first }
  s.ringbuffer[s.new_ringbuffer_size - 2] := 0;
  s.ringbuffer[s.new_ringbuffer_size - 1] := 0;
  { what is there already is kept }
  if old_ringbuffer <> nil then
  begin
    Move(old_ringbuffer^, s.ringbuffer^, s.pos);
    Free(s, old_ringbuffer);
  end;
  s.ringbuffer_size := s.new_ringbuffer_size;
  s.ringbuffer_mask := s.new_ringbuffer_size - 1;
  s.ringbuffer_end := s.ringbuffer + s.ringbuffer_size;
  Result := True;
end;

function SkipMetadataBlock(s: PBrotliDecoderState): BrotliDecoderErrorCode;
var
  br: PBrotliBitReader;
  buffer: array[0..7] of Byte;
  nbytes: Integer;
begin
  br := @s.br;
  Result := BROTLI_DECODER_SUCCESS;
  if s.meta_block_remaining_len = 0 then
    Exit;
  { metadata begins at a whole byte }
  Assert(br.bit_pos_ and 7 = 0);
  { first what was read ahead }
  if br.bit_pos_ >= 8 then
  begin
    nbytes := br.bit_pos_ shr 3;
    if nbytes > s.meta_block_remaining_len then
      nbytes := s.meta_block_remaining_len;
    BrotliCopyBytes(@buffer, br, nbytes);
    if Assigned(s.metadata_chunk_func) then
      s.metadata_chunk_func(s.metadata_callback_opaque, @buffer, nbytes);
    Dec(s.meta_block_remaining_len, nbytes);
    if s.meta_block_remaining_len = 0 then
      Exit;
  end;
  { the rest comes straight from the input }
  nbytes := BrotliGetRemainingBytes(br);
  if nbytes > s.meta_block_remaining_len then
    nbytes := s.meta_block_remaining_len;
  if nbytes > 0 then
  begin
    if Assigned(s.metadata_chunk_func) then
      s.metadata_chunk_func(s.metadata_callback_opaque, br.next_in, nbytes);
    Inc(br.next_in, nbytes);
    Dec(s.meta_block_remaining_len, nbytes);
    if s.meta_block_remaining_len = 0 then
      Exit;
  end;
  { more will come }
  Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
end;

function CopyUncompressedBlockToOutput(available_out: PSizeUInt; next_out: PPByte; total_out: PSizeUInt;
  s: PBrotliDecoderState): BrotliDecoderErrorCode;
var
  nbytes: Integer;
begin
  if not BrotliEnsureRingBuffer(s) then
    Exit(BROTLI_DECODER_ERROR_ALLOC_RING_BUFFER_1);
  while True do
  begin
    if s.substate_uncompressed = BROTLI_STATE_UNCOMPRESSED_NONE then
    begin
      { as much as there is, as belongs to the block, and as there is room for }
      nbytes := BrotliGetRemainingBytes(@s.br);
      if nbytes > s.meta_block_remaining_len then
        nbytes := s.meta_block_remaining_len;
      if s.pos + nbytes > s.ringbuffer_size then
        nbytes := s.ringbuffer_size - s.pos;
      BrotliCopyBytes(@s.ringbuffer[s.pos], @s.br, nbytes);
      Inc(s.pos, nbytes);
      Dec(s.meta_block_remaining_len, nbytes);
      if s.pos < 1 shl s.window_bits then
      begin
        { the block is done, or the input }
        if s.meta_block_remaining_len = 0 then
          Exit(BROTLI_DECODER_SUCCESS);
        Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
      end;
      s.substate_uncompressed := BROTLI_STATE_UNCOMPRESSED_WRITE;
    end;
    { the ring is full, and is emptied }
    Result := WriteRingBuffer(s, available_out, next_out, total_out, False);
    if Result <> BROTLI_DECODER_SUCCESS then
      Exit;
    if s.ringbuffer_size = 1 shl s.window_bits then
      s.max_distance := s.max_backward_distance;
    s.substate_uncompressed := BROTLI_STATE_UNCOMPRESSED_NONE;
  end;
end;

{ The texts attached. }

function AttachCompoundDictionary(state: PBrotliDecoderState; data: PByte; size: SizeUInt): Boolean;
var
  addon: PBrotliDecoderCompoundDictionary;
begin
  { the first text makes room for all }
  addon := state.compound_dictionary;
  if addon = nil then
  begin
    addon := Alloc(state, SizeOf(addon^));
    if addon = nil then
      Exit(False);
    addon.num_chunks := 0;
    addon.total_size := 0;
    addon.br_length := 0;
    addon.br_copied := 0;
    addon.block_bits := -1;
    addon.chunk_offsets[0] := 0;
    state.compound_dictionary := addon;
  end;
  { no more than 15 }
  if addon.num_chunks = SHARED_BROTLI_MAX_COMPOUND_DICTS then
    Exit(False);
  { only where it is, and where it would begin if all were one text }
  addon.chunks[addon.num_chunks] := data;
  Inc(addon.num_chunks);
  Inc(addon.total_size, Integer(size));
  addon.chunk_offsets[addon.num_chunks] := addon.total_size;
  Result := True;
end;

procedure EnsureCompoundDictionaryInitialized(addon: PBrotliDecoderCompoundDictionary);
var
  block_bits, cursor, index: Integer;
begin
  if addon.block_bits <> -1 then
    Exit;
  { 256 blocks }
  block_bits := 0;
  while (addon.total_size - 1) shr (block_bits + 8) <> 0 do
    Inc(block_bits);
  addon.block_bits := block_bits;
  cursor := 0;
  index := 0;
  { which text each block of bytes begins in }
  while cursor < addon.total_size do
  begin
    while addon.chunk_offsets[index + 1] < cursor do
      Inc(index);
    addon.block_map[cursor shr block_bits] := index;
    Inc(cursor, 1 shl block_bits);
  end;
end;

{ False if there is less than length from address on. }
function InitializeCompoundDictionaryCopy(s: PBrotliDecoderState; address, length: Integer): Boolean;
var
  addon: PBrotliDecoderCompoundDictionary;
  index: Integer;
begin
  addon := s.compound_dictionary;
  EnsureCompoundDictionaryInitialized(addon);
  { the text with this address }
  index := addon.block_map[address shr addon.block_bits];
  while address >= addon.chunk_offsets[index + 1] do
    Inc(index);
  if addon.total_size < address + length then
    Exit(False);
  { the distance counts as one of the last four }
  s.dist_rb[s.dist_rb_idx and 3] := s.distance_code;
  Inc(s.dist_rb_idx);
  Dec(s.meta_block_remaining_len, length);
  addon.br_index := index;
  addon.br_offset := address - addon.chunk_offsets[index];
  addon.br_length := length;
  addon.br_copied := 0;
  Result := True;
end;

function GetCompoundDictionarySize(s: PBrotliDecoderState): Integer;
begin
  Result := 0;
  if s.compound_dictionary <> nil then
    Result := s.compound_dictionary.total_size;
end;

{ Copies to pos, until all is copied or the ring buffer is full. Returns how
  much. }
function CopyFromCompoundDictionary(s: PBrotliDecoderState; pos: Integer): Integer;
var
  addon: PBrotliDecoderCompoundDictionary;
  orig_pos, space, rem_chunk_length, length: Integer;
begin
  addon := s.compound_dictionary;
  orig_pos := pos;
  while addon.br_length <> addon.br_copied do
  begin
    { how much can be copied at once: up to the end of the ring, of the text, or
      of the copy }
    space := s.ringbuffer_size - pos;
    rem_chunk_length := addon.chunk_offsets[addon.br_index + 1] - addon.chunk_offsets[addon.br_index] -
      addon.br_offset;
    length := addon.br_length - addon.br_copied;
    if length > rem_chunk_length then
      length := rem_chunk_length;
    if length > space then
      length := space;
    Move(addon.chunks[addon.br_index][addon.br_offset], s.ringbuffer[pos], length);
    Inc(pos, length);
    Inc(addon.br_offset, length);
    Inc(addon.br_copied, length);
    { the text is at its end, and the next one follows }
    if length = rem_chunk_length then
    begin
      Inc(addon.br_index);
      addon.br_offset := 0;
    end;
    { the ring is full }
    if pos = s.ringbuffer_size then
      Break;
  end;
  Result := pos - orig_pos;
end;

function BrotliDecoderAttachDictionary(state: PBrotliDecoderState; type_: BrotliSharedDictionaryType;
  data_size: SizeUInt; data: PByte): Boolean;
begin
  { too late: it has begun to read }
  if state.state <> BROTLI_STATE_UNINITED then
    Exit(False);
  Result := BrotliSharedDictionaryAttach(state.dictionary, type_, data_size, data) and
    AttachCompoundDictionary(state, data, data_size);
end;

{ The ring buffer need not be as large as the window if there is not that much
  output. }
procedure BrotliCalculateRingBufferSize(s: PBrotliDecoderState);
var
  window_size, new_ringbuffer_size, min_size, output_size: Integer;
begin
  window_size := 1 shl s.window_bits;
  { it has its full size, or there is nothing to keep }
  if (s.ringbuffer_size = window_size) or s.is_metadata then
    Exit;
  new_ringbuffer_size := window_size;
  min_size := s.ringbuffer_size;
  if min_size = 0 then
    min_size := 1024;
  { what will be in it at least }
  output_size := s.meta_block_remaining_len;
  if s.ringbuffer <> nil then
    Inc(output_size, s.pos);
  if min_size < output_size then
    min_size := output_size;
  { half as large, as long as that is enough }
  if s.canny_ringbuffer_allocation then
    while new_ringbuffer_size shr 1 >= min_size do
      new_ringbuffer_size := new_ringbuffer_size shr 1;
  s.new_ringbuffer_size := new_ringbuffer_size;
end;

{ How the contexts of each type of literal block are worked out. }
function ReadContextModes(s: PBrotliDecoderState): BrotliDecoderErrorCode;
var
  bits: brotli_reg_t;
begin
  while s.loop_counter < Integer(s.num_block_types[0]) do
  begin
    { two bits for each type }
    if not BrotliSafeReadBits(@s.br, 2, bits) then
      Exit(BROTLI_DECODER_NEEDS_MORE_INPUT);
    s.context_modes[s.loop_counter] := bits;
    Inc(s.loop_counter);
  end;
  Result := BROTLI_DECODER_SUCCESS;
end;

{ Codes 0 to 15 are one of the last four distances, or near one of the last two. }
procedure TakeDistanceFromRingBuffer(s: PBrotliDecoderState);
var
  index_delta, base, delta: Integer;
begin
  if s.distance_code <= 3 then
  begin
    { the last one does not go into the ring again, which distance_context has to
      say for the words of the dictionary }
    s.distance_context := 1 shr s.distance_code;
    s.distance_code := s.dist_rb[(s.dist_rb_idx - (s.distance_code - 3)) and 3];
    Dec(s.dist_rb_idx, s.distance_context);
  end
  else
  begin
    { near the last distance, or near the one before it }
    if s.distance_code < 10 then
    begin
      index_delta := 3;
      base := s.distance_code - 4;
    end
    else
    begin
      index_delta := 2;
      base := s.distance_code - 10;
    end;
    { -1, 1, -2, 2, -3, 3 }
    delta := ($605142 shr (4 * base)) and $F - 3;
    s.distance_code := s.dist_rb[(s.dist_rb_idx + index_delta) and 3] + delta;
    { an error, which this makes sure is seen }
    if s.distance_code <= 0 then
      s.distance_code := $7FFFFFFF;
  end;
end;

{ What the codes from 16 on mean, which depends on two numbers of the metablock. }
procedure CalculateDistanceLut(s: PBrotliDecoderState);
var
  b: PBrotliMetablockBodyArena;
  npostfix, ndirect, alphabet_size_limit, bits, half, base, i, j: brotli_reg_t;
begin
  b := @s.body;
  npostfix := s.distance_postfix_bits;
  ndirect := s.num_direct_distance_codes;
  alphabet_size_limit := s.distance_hgroup.alphabet_size_limit;
  i := BROTLI_NUM_DISTANCE_SHORT_CODES;
  j := 0;
  { the first distances have a code each }
  while j < ndirect do
  begin
    b.dist_extra_bits[i] := 0;
    b.dist_offset[i] := j + 1;
    Inc(i);
    Inc(j);
  end;
  bits := 1;
  half := 0;
  { the others are in groups, in which each second one has a bit more }
  while i < alphabet_size_limit do
  begin
    base := ndirect + ((((2 + half) shl bits) - 4) shl npostfix) + 1;
    j := 0;
    while j < brotli_reg_t(1) shl npostfix do
    begin
      b.dist_extra_bits[i] := bits;
      b.dist_offset[i] := base + j;
      Inc(i);
      Inc(j);
    end;
    Inc(bits, half);
    half := half xor 1;
  end;
end;

{ False only if safe. }
function ReadDistance(safe: Boolean; s: PBrotliDecoderState; br: PBrotliBitReader): Boolean;
var
  distance_tree: PHuffmanCode;
  code, bits: brotli_reg_t;
  memento: BrotliBitReaderState;
begin
  { the code that belongs to the context }
  distance_tree := s.distance_hgroup.htrees[s.dist_htree_index];
  if not safe then
    code := ReadSymbol(distance_tree, br)
  else
  begin
    BrotliBitReaderSaveState(br, memento);
    if not SafeReadSymbol(distance_tree, br, code) then
      Exit(False);
  end;
  { one distance less in this block }
  Dec(s.block_length[2]);
  s.distance_context := 0;
  if code < BROTLI_NUM_DISTANCE_SHORT_CODES then
  begin
    s.distance_code := code;
    TakeDistanceFromRingBuffer(s);
    Exit(True);
  end;
  { the extra bits, or all is undone }
  if not safe then
    bits := BrotliReadBits(br, s.body.dist_extra_bits[code])
  else if not BrotliSafeReadBits(br, s.body.dist_extra_bits[code], bits) then
  begin
    Inc(s.block_length[2]);
    BrotliBitReaderRestoreState(br, memento);
    Exit(False);
  end;
  s.distance_code := Integer(s.body.dist_offset[code] + bits shl s.distance_postfix_bits);
  Result := True;
end;

{ False only if safe. }
function ReadCommand(safe: Boolean; s: PBrotliDecoderState; br: PBrotliBitReader; var insert_length: Integer): Boolean;
var
  cmd_code, insert_len_extra, copy_length: brotli_reg_t;
  v: PCmdLutElement;
  memento: BrotliBitReaderState;
begin
  { the next command: how much is inserted, and how much copied }
  if not safe then
    cmd_code := ReadSymbol(s.htree_command, br)
  else
  begin
    BrotliBitReaderSaveState(br, memento);
    if not SafeReadSymbol(s.htree_command, br, cmd_code) then
      Exit(False);
  end;
  v := @kCmdLut[cmd_code];
  s.distance_code := v.distance_code;
  s.distance_context := v.context;
  s.dist_htree_index := s.dist_context_map_slice[s.distance_context];
  insert_length := v.insert_len_offset;
  { the extra bits of both lengths }
  if not safe then
  begin
    insert_len_extra := 0;
    if v.insert_len_extra_bits <> 0 then
      insert_len_extra := BrotliReadBits(br, v.insert_len_extra_bits);
    copy_length := BrotliReadBits(br, v.copy_len_extra_bits);
  end
  else if not BrotliSafeReadBits(br, v.insert_len_extra_bits, insert_len_extra) or
    not BrotliSafeReadBits(br, v.copy_len_extra_bits, copy_length) then
  begin
    BrotliBitReaderRestoreState(br, memento);
    Exit(False);
  end;
  { the lengths are complete }
  s.copy_length := Integer(copy_length) + v.copy_len_offset;
  Dec(s.block_length[1]);
  Inc(insert_length, Integer(insert_len_extra));
  Result := True;
end;

{ Reads up to num literals that all have the same code, and returns how many.
  It stops when BrotliCheckInputAmount would say no. }
function ReadLiterals(table: PHuffmanCode; br: PBrotliBitReader; dst: PByte; num: SizeInt): SizeInt;
var
  val, bit_pos: brotli_reg_t;
  next_in, guard_in, last: PByte;
  p: PHuffmanCode;
begin
  val := br.val_;
  bit_pos := br.bit_pos_;
  next_in := br.next_in;
  guard_in := br.guard_in;
  last := dst + num;
  { it stops when there is little input left, and the careful version goes on }
  while (dst < last) and (next_in < guard_in) do
  begin
    { 32 more bits, which is enough for two codes }
    if bit_pos <= 32 then
    begin
      val := val or (brotli_reg_t(LEtoN(unaligned(PLongWord(next_in)^))) shl bit_pos);
      Inc(bit_pos, 32);
      Inc(next_in, 4);
    end;
    p := @table[val and HUFFMAN_TABLE_MASK];
    { a long code: its last bits lead into a second table }
    if p.bits > HUFFMAN_TABLE_BITS then
    begin
      val := val shr HUFFMAN_TABLE_BITS;
      Dec(bit_pos, HUFFMAN_TABLE_BITS);
      Inc(p, p.value + val and BitMask(p.bits - HUFFMAN_TABLE_BITS));
    end;
    val := val shr p.bits;
    Dec(bit_pos, p.bits);
    dst^ := Byte(p.value);
    Inc(dst);
  end;
  { the reader goes on from here }
  br.val_ := val;
  br.bit_pos_ := bit_pos;
  br.next_in := next_in;
  { how many were read }
  Result := num - (last - dst);
end;

{ Copies 16 bytes, also if the two overlap. }
procedure memmove16(dst, src: PByte); inline;
var
  a, b: QWord;
begin
  { all is read before anything is written }
  a := unaligned(PQWord(src)^);
  b := unaligned(PQWord(src + 8)^);
  unaligned(PQWord(dst)^) := a;
  unaligned(PQWord(dst + 8)^) := b;
end;

{ Commands, one after the other: some literals, and then a copy of what was
  before or a word of the dictionary. Stops when there is not enough input, when
  the ring buffer is full, or when the metablock is at its end. }
function ProcessCommands(safe: Boolean; s: PBrotliDecoderState): BrotliDecoderErrorCode;
label
  CommandBegin, CommandInner, CommandPostDecodeLiterals, CommandPostWrapCopy, NextLiteralBlock, saveStateAndReturn;
var
  pos, i, n: Integer;
  br: PBrotliBitReader;
  ringbuffer: PByte;
  compound_dictionary_size: Integer;
  literal: brotli_reg_t;
  p1, p2: Byte;
  hc: PHuffmanCode;
  words: PBrotliDictionary;
  address, transform_idx: Integer;
  shift: Byte;
  word: PByte;
  src_start, src_end, dst_end: Integer;
  copy_dst, copy_src: PByte;
begin
  pos := s.pos;
  i := s.loop_counter;
  Result := BROTLI_DECODER_SUCCESS;
  br := @s.br;
  ringbuffer := s.ringbuffer;
  compound_dictionary_size := GetCompoundDictionarySize(s);

  { the quick version needs so much input that it need not look at each step }
  if not safe and not BrotliCheckInputAmount(br) then
  begin
    Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
    goto saveStateAndReturn;
  end;
  if not safe then
    BrotliWarmupBitReader(br);

  { on where it stopped the last time }
  case s.state of
    BROTLI_STATE_COMMAND_BEGIN: goto CommandBegin;
    BROTLI_STATE_COMMAND_INNER: goto CommandInner;
    BROTLI_STATE_COMMAND_POST_DECODE_LITERALS: goto CommandPostDecodeLiterals;
    BROTLI_STATE_COMMAND_POST_WRAP_COPY: goto CommandPostWrapCopy;
  else
    Exit(BROTLI_DECODER_ERROR_UNREACHABLE);
  end;

CommandBegin:
  if safe then
    s.state := BROTLI_STATE_COMMAND_BEGIN
  else if not BrotliCheckInputAmount(br) then
  begin
    s.state := BROTLI_STATE_COMMAND_BEGIN;
    Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
    goto saveStateAndReturn;
  end;
  { the block of commands is at its end, and another begins }
  if s.block_length[1] = 0 then
  begin
    Result := DecodeCommandBlockSwitch(safe, s);
    if Result <> BROTLI_DECODER_SUCCESS then
      goto saveStateAndReturn;
    goto CommandBegin;
  end;
  { how many literals; the length of the copy goes to s.copy_length }
  if not ReadCommand(safe, s, br, i) then
  begin
    Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
    goto saveStateAndReturn;
  end;
  { a command may have no literals }
  if i = 0 then
    goto CommandPostDecodeLiterals;
  Dec(s.meta_block_remaining_len, i);

CommandInner:
  if safe then
    s.state := BROTLI_STATE_COMMAND_INNER;
  { one code for all literals, whatever came before them }
  if s.trivial_literal_context then
  begin
    repeat
      if not safe and not BrotliCheckInputAmount(br) then
      begin
        s.state := BROTLI_STATE_COMMAND_INNER;
        Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
        goto saveStateAndReturn;
      end;
      { the block of literals is at its end }
      if s.block_length[0] = 0 then
        goto NextLiteralBlock;
      if not safe then
      begin
        { many at once: as many as belong to the block, and as the ring has room
          for }
        n := i;
        if n > s.ringbuffer_size - pos then
          n := s.ringbuffer_size - pos;
        if brotli_reg_t(n) > s.block_length[0] then
          n := s.block_length[0];
        n := ReadLiterals(s.literal_htree, br, ringbuffer + pos, n);
      end
      else
      begin
        { one at a time, as the input may end }
        if not SafeReadSymbol(s.literal_htree, br, literal) then
        begin
          Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
          goto saveStateAndReturn;
        end;
        ringbuffer[pos] := literal;
        n := 1;
      end;
      Dec(s.block_length[0], n);
      Inc(pos, n);
      Dec(i, n);
      { the ring is full, and must be emptied first }
      if pos = s.ringbuffer_size then
      begin
        s.state := BROTLI_STATE_COMMAND_INNER_WRITE;
        goto saveStateAndReturn;
      end;
    until i = 0;
  end
  else
  begin
    { the last two bytes choose the code of the next }
    p1 := ringbuffer[(pos - 1) and s.ringbuffer_mask];
    p2 := ringbuffer[(pos - 2) and s.ringbuffer_mask];
    repeat
      if not safe and not BrotliCheckInputAmount(br) then
      begin
        s.state := BROTLI_STATE_COMMAND_INNER;
        Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
        goto saveStateAndReturn;
      end;
      if s.block_length[0] = 0 then
        goto NextLiteralBlock;
      { the context gives a number, and the map the code for it }
      hc := s.literal_hgroup.htrees[s.context_map_slice[s.context_lookup[p1] or s.context_lookup[256 + p2]]];
      p2 := p1;
      if not safe then
        p1 := ReadSymbol(hc, br)
      else
      begin
        if not SafeReadSymbol(hc, br, literal) then
        begin
          Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
          goto saveStateAndReturn;
        end;
        p1 := literal;
      end;
      ringbuffer[pos] := p1;
      Dec(s.block_length[0]);
      Inc(pos);
      Dec(i);
      if pos = s.ringbuffer_size then
      begin
        s.state := BROTLI_STATE_COMMAND_INNER_WRITE;
        goto saveStateAndReturn;
      end;
    until i = 0;
  end;
  { the last command has literals only }
  if s.meta_block_remaining_len <= 0 then
  begin
    s.state := BROTLI_STATE_METABLOCK_DONE;
    goto saveStateAndReturn;
  end;

CommandPostDecodeLiterals:
  if safe then
    s.state := BROTLI_STATE_COMMAND_POST_DECODE_LITERALS;
  if s.distance_code >= 0 then
  begin
    { the last distance again }
    s.distance_context := Ord(s.distance_code = 0);
    Dec(s.dist_rb_idx);
    s.distance_code := s.dist_rb[s.dist_rb_idx and 3];
  end
  else
  begin
    { the block of distances is at its end }
    if s.block_length[2] = 0 then
    begin
      Result := DecodeDistanceBlockSwitch(safe, s);
      if Result <> BROTLI_DECODER_SUCCESS then
        goto saveStateAndReturn;
    end;
    if not ReadDistance(safe, s, br) then
    begin
      Result := BROTLI_DECODER_NEEDS_MORE_INPUT;
      goto saveStateAndReturn;
    end;
  end;
  { until the window is full, no distance can go back past the beginning }
  if s.max_distance <> s.max_backward_distance then
  begin
    s.max_distance := s.max_backward_distance;
    if pos < s.max_distance then
      s.max_distance := pos;
  end;
  i := s.copy_length;
  { further back than there is anything: a text attached, or the dictionary }
  if s.distance_code > s.max_distance then
  begin
    if s.distance_code > BROTLI_MAX_ALLOWED_DISTANCE then
      Exit(BROTLI_DECODER_ERROR_FORMAT_DISTANCE);
    { behind the window are the texts attached, and behind them the dictionary }
    address := s.distance_code - s.max_distance - 1 - compound_dictionary_size;
    if address < 0 then
    begin
      { the text from one that was attached }
      if not InitializeCompoundDictionaryCopy(s, -address - 1, i) then
        Exit(BROTLI_DECODER_ERROR_COMPOUND_DICTIONARY);
      Inc(pos, CopyFromCompoundDictionary(s, pos));
      if pos >= s.ringbuffer_size then
      begin
        s.state := BROTLI_STATE_COMMAND_POST_WRITE_1;
        goto saveStateAndReturn;
      end;
    end
    else
    begin
      { words have 4 to 24 bytes, and the length of the copy is that of the
        word }
      if (i < SHARED_BROTLI_MIN_DICTIONARY_WORD_LENGTH) or (i > SHARED_BROTLI_MAX_DICTIONARY_WORD_LENGTH) then
        Exit(BROTLI_DECODER_ERROR_FORMAT_DICTIONARY);
      words := BrotliGetDictionary;
      shift := words.size_bits_by_length[i];
      { it was not a distance, so it does not stay in the ring }
      Inc(s.dist_rb_idx, s.distance_context);
      if shift = 0 then
        Exit(BROTLI_DECODER_ERROR_FORMAT_DICTIONARY);
      { the upper part of the number says how the word is changed, the lower
        which word it is }
      transform_idx := address shr shift;
      if transform_idx >= BROTLI_NUM_TRANSFORMS then
        Exit(BROTLI_DECODER_ERROR_FORMAT_TRANSFORM);
      word := @words.data[Integer(words.offsets_by_length[i]) + (address and (1 shl shift - 1)) * i];
      { 0 leaves the word as it is }
      if transform_idx = 0 then
        Move(word^, ringbuffer[pos], i)
      else
      begin
        i := BrotliTransformDictionaryWord(@ringbuffer[pos], word, i, transform_idx);
        { nothing came out, and the next command would be the same: it might
          never end }
        if (i = 0) and (s.distance_code <= 120) then
          Exit(BROTLI_DECODER_ERROR_FORMAT_TRANSFORM);
      end;
      Inc(pos, i);
      Dec(s.meta_block_remaining_len, i);
      if pos >= s.ringbuffer_size then
      begin
        s.state := BROTLI_STATE_COMMAND_POST_WRITE_1;
        goto saveStateAndReturn;
      end;
    end;
  end
  else
  begin
    { the usual case: a copy from the ring }
    src_start := (pos - s.distance_code) and s.ringbuffer_mask;
    copy_dst := @ringbuffer[pos];
    copy_src := @ringbuffer[src_start];
    dst_end := pos + i;
    src_end := src_start + i;
    { the distance becomes the last one }
    s.dist_rb[s.dist_rb_idx and 3] := s.distance_code;
    Inc(s.dist_rb_idx);
    Dec(s.meta_block_remaining_len, i);
    { 16 bytes whatever i is, for there is room; if that was wrong they are
      written again }
    memmove16(copy_dst, copy_src);
    { where the two overlap, or go past the end, byte by byte }
    if ((src_end > pos) and (dst_end > src_start)) or (dst_end >= s.ringbuffer_size) or
      (src_end >= s.ringbuffer_size) then
      goto CommandPostWrapCopy;
    Inc(pos, i);
    { long ones at once, and those up to 32 bytes with a second step }
    if i > 32 then
      Move(copy_src[16], copy_dst[16], i - 16)
    else if i > 16 then
      memmove16(copy_dst + 16, copy_src + 16);
  end;
  if s.meta_block_remaining_len <= 0 then
  begin
    s.state := BROTLI_STATE_METABLOCK_DONE;
    goto saveStateAndReturn;
  end;
  goto CommandBegin;

CommandPostWrapCopy:
  { so many bytes until the ring is full }
  n := s.ringbuffer_size - pos;
  while i > 0 do
  begin
    { byte by byte, so that what was just written can be copied again }
    ringbuffer[pos] := ringbuffer[(pos - s.distance_code) and s.ringbuffer_mask];
    Inc(pos);
    Dec(i);
    Dec(n);
    if n = 0 then
    begin
      s.state := BROTLI_STATE_COMMAND_POST_WRITE_2;
      goto saveStateAndReturn;
    end;
  end;
  { the metablock is at its end }
  if s.meta_block_remaining_len <= 0 then
  begin
    s.state := BROTLI_STATE_METABLOCK_DONE;
    goto saveStateAndReturn;
  end;
  goto CommandBegin;

NextLiteralBlock:
  { another block of literals, with a code of its own }
  Result := DecodeLiteralBlockSwitch(safe, s);
  if Result <> BROTLI_DECODER_SUCCESS then
    goto saveStateAndReturn;
  goto CommandInner;

saveStateAndReturn:
  { where it goes on the next time }
  s.pos := pos;
  s.loop_counter := i;
end;

{ What is offered to the outside. }

function SaveErrorCode(s: PBrotliDecoderState; e: BrotliDecoderErrorCode; consumed_input: SizeUInt):
  BrotliDecoderResult;
begin
  s.error_code := e;
  Inc(s.used_input, consumed_input);
  { all of the small buffer was used }
  if (s.buffer_length <> 0) and (s.br.next_in = s.br.last_in) then
    s.buffer_length := 0;
  if e >= BROTLI_DECODER_SUCCESS then
    Result := BrotliDecoderResult(e)
  else
    Result := BROTLI_DECODER_RESULT_ERROR;
end;

function BrotliDecoderDecompress(encoded_size: SizeUInt; encoded_buffer: PByte; var decoded_size: SizeUInt;
  decoded_buffer: PByte): BrotliDecoderResult;
var
  s: BrotliDecoderState;
  total_out: SizeUInt;
begin
  { all in one call, with a state that is only needed here }
  BrotliDecoderStateInit(@s, nil, nil, nil);
  total_out := 0;
  Result := BrotliDecoderDecompressStream(@s, @encoded_size, @encoded_buffer, @decoded_size, @decoded_buffer,
    @total_out);
  decoded_size := total_out;
  BrotliDecoderStateCleanup(@s);
  { anything but the end is an error, as there will be no more input }
  if Result <> BROTLI_DECODER_RESULT_SUCCESS then
    Result := BROTLI_DECODER_RESULT_ERROR;
end;

function BrotliDecoderDecompressStream(s: PBrotliDecoderState; available_in: PSizeUInt; next_in: PPByte;
  available_out: PSizeUInt; next_out: PPByte; total_out: PSizeUInt): BrotliDecoderResult;
var
  code: BrotliDecoderErrorCode;
  br: PBrotliBitReader;
  input_size: SizeUInt;
  bits, size_max, size_limit: brotli_reg_t;
  hgroup: PHuffmanTreeGroup;
  literals, commands, distances: Boolean;

  procedure MoveToBuffer;
  begin
    { one byte of the input goes to the small buffer }
    s.buffer[s.buffer_length] := next_in^^;
    Inc(s.buffer_length);
    Inc(next_in^);
    Dec(available_in^);
  end;

begin
  code := BROTLI_DECODER_SUCCESS;
  br := @s.br;
  input_size := available_in^;
  if total_out <> nil then
    total_out^ := s.partial_pos_out;
  { after an error there is nothing more }
  if s.error_code < 0 then
    Exit(BROTLI_DECODER_RESULT_ERROR);
  { room, but nobody said where }
  if (available_out^ <> 0) and ((next_out = nil) or (next_out^ = nil)) then
    Exit(SaveErrorCode(s, BROTLI_DECODER_ERROR_INVALID_ARGUMENTS, input_size - available_in^));
  if available_out^ = 0 then
    next_out := nil;
  if s.buffer_length = 0 then
    BrotliBitReaderSetInput(br, next_in^, available_in^)
  else
  begin
    { there is some left from the last time, and it was not enough }
    code := BROTLI_DECODER_NEEDS_MORE_INPUT;
    BrotliBitReaderSetInput(br, @s.buffer, s.buffer_length);
  end;

  { one step after the other, until something is missing }
  while True do
  begin
    if code = BROTLI_DECODER_NEEDS_MORE_INPUT then
    begin
      if s.ringbuffer <> nil then
      begin
        { give what there is }
        code := WriteRingBuffer(s, available_out, next_out, total_out, True);
        if code < 0 then
          Break;
        code := BROTLI_DECODER_NEEDS_MORE_INPUT;
      end;
      if s.buffer_length <> 0 then
      begin
        if br.next_in = br.last_in then
        begin
          { all of the buffer is used: go on with the input itself }
          s.buffer_length := 0;
          code := BROTLI_DECODER_SUCCESS;
          BrotliBitReaderSetInput(br, next_in^, available_in^);
          Continue;
        end;
        if available_in^ = 0 then
          Break;
        { one more byte, until it is enough for this step }
        code := BROTLI_DECODER_SUCCESS;
        Assert(s.buffer_length < 8);
        MoveToBuffer;
        BrotliBitReaderSetInput(br, @s.buffer, s.buffer_length);
        Continue;
      end;
      { keep what is left, for the caller is told that all was used }
      next_in^ := br.next_in;
      available_in^ := BrotliBitReaderGetAvailIn(br);
      while available_in^ <> 0 do
        MoveToBuffer;
      Break;
    end;
    if code <> BROTLI_DECODER_SUCCESS then
    begin
      { an error, or no more room }
      if s.buffer_length <> 0 then
        { what is left of the buffer is in the bit reader }
        s.buffer_length := 0
      else
      begin
        BrotliBitReaderUnload(br);
        available_in^ := BrotliBitReaderGetAvailIn(br);
        next_in^ := br.next_in;
      end;
      Break;
    end;

    { where it was, and what comes next }
    case s.state of
      BROTLI_STATE_UNINITED:
        begin
          if not BrotliWarmupBitReader(br) then
          begin
            code := BROTLI_DECODER_NEEDS_MORE_INPUT;
            Continue;
          end;
          { the first bits say how large the window is }
          code := DecodeWindowBits(s, br);
          if code <> BROTLI_DECODER_SUCCESS then
            Continue;
          if s.large_window then
            s.state := BROTLI_STATE_LARGE_WINDOW_BITS
          else
            s.state := BROTLI_STATE_INITIALIZE;
        end;

      BROTLI_STATE_LARGE_WINDOW_BITS:
        begin
          if not BrotliSafeReadBits(br, 6, bits) then
          begin
            code := BROTLI_DECODER_NEEDS_MORE_INPUT;
            Continue;
          end;
          { the size of a large window is written down as it is }
          s.window_bits := bits;
          if (s.window_bits < BROTLI_LARGE_MIN_WBITS) or (s.window_bits > BROTLI_LARGE_MAX_WBITS) then
          begin
            code := BROTLI_DECODER_ERROR_FORMAT_WINDOW_BITS;
            Continue;
          end;
          s.state := BROTLI_STATE_INITIALIZE;
        end;

      BROTLI_STATE_INITIALIZE:
        begin
          { a little less than the window }
          s.max_backward_distance := 1 shl s.window_bits - BROTLI_WINDOW_GAP;
          { the codes for types and lengths of blocks, for all three kinds }
          s.block_type_trees := Alloc(s,
            SizeOf(HuffmanCode) * 3 * (BROTLI_HUFFMAN_MAX_SIZE_258 + BROTLI_HUFFMAN_MAX_SIZE_26));
          if s.block_type_trees = nil then
          begin
            code := BROTLI_DECODER_ERROR_ALLOC_BLOCK_TYPE_TREES;
            Continue;
          end;
          s.block_len_trees := s.block_type_trees + 3 * BROTLI_HUFFMAN_MAX_SIZE_258;
          s.state := BROTLI_STATE_METABLOCK_BEGIN;
        end;

      BROTLI_STATE_METABLOCK_BEGIN:
        begin
          BrotliDecoderStateMetablockBegin(s);
          s.state := BROTLI_STATE_METABLOCK_HEADER;
        end;

      BROTLI_STATE_METABLOCK_HEADER:
        begin
          { how long the metablock is, and whether it is compressed }
          code := DecodeMetaBlockLength(s, br);
          if code <> BROTLI_DECODER_SUCCESS then
            Continue;
          { these begin at a whole byte }
          if s.is_metadata or s.is_uncompressed then
            if not BrotliJumpToByteBoundary(br) then
            begin
              code := BROTLI_DECODER_ERROR_FORMAT_PADDING_1;
              Continue;
            end;
          if s.is_metadata then
          begin
            s.state := BROTLI_STATE_METADATA;
            { the caller may want to know of it }
            if Assigned(s.metadata_start_func) then
              s.metadata_start_func(s.metadata_callback_opaque, s.meta_block_remaining_len);
            Continue;
          end;
          { nothing is in it }
          if s.meta_block_remaining_len = 0 then
          begin
            s.state := BROTLI_STATE_METABLOCK_DONE;
            Continue;
          end;
          { now it is known how much will come at least }
          BrotliCalculateRingBufferSize(s);
          if s.is_uncompressed then
            s.state := BROTLI_STATE_UNCOMPRESSED
          else
            s.state := BROTLI_STATE_BEFORE_COMPRESSED_METABLOCK_HEADER;
        end;

      BROTLI_STATE_BEFORE_COMPRESSED_METABLOCK_HEADER:
        begin
          { nothing of the header was read yet }
          s.loop_counter := 0;
          s.header.sub_loop_counter := 0;
          s.header.symbol_lists := @s.header.symbols_lists_array[BROTLI_HUFFMAN_MAX_CODE_LENGTH + 1];
          s.header.substate_huffman := BROTLI_STATE_HUFFMAN_NONE;
          s.header.substate_tree_group := BROTLI_STATE_TREE_GROUP_NONE;
          s.header.substate_context_map := BROTLI_STATE_CONTEXT_MAP_NONE;
          s.state := BROTLI_STATE_HUFFMAN_CODE_0;
        end;

      { how many types of blocks there are, the codes for them and for how long
        blocks are, and how long the first block is; for literals, commands and
        distances }
      BROTLI_STATE_HUFFMAN_CODE_0:
        begin
          if s.loop_counter >= 3 then
          begin
            s.state := BROTLI_STATE_METABLOCK_HEADER_2;
            Continue;
          end;
          code := DecodeVarLenUint8(s, br, s.num_block_types[s.loop_counter]);
          if code <> BROTLI_DECODER_SUCCESS then
            Continue;
          Inc(s.num_block_types[s.loop_counter]);
          { with one type no codes are needed }
          if s.num_block_types[s.loop_counter] < 2 then
            Inc(s.loop_counter)
          else
            s.state := BROTLI_STATE_HUFFMAN_CODE_1;
        end;

      BROTLI_STATE_HUFFMAN_CODE_1:
        begin
          { the types have two codes more: the one before, and the next }
          size_max := s.num_block_types[s.loop_counter] + 2;
          code := ReadHuffmanCode(size_max, size_max,
            @s.block_type_trees[s.loop_counter * BROTLI_HUFFMAN_MAX_SIZE_258], nil, s);
          if code = BROTLI_DECODER_SUCCESS then
            s.state := BROTLI_STATE_HUFFMAN_CODE_2;
        end;

      BROTLI_STATE_HUFFMAN_CODE_2:
        begin
          code := ReadHuffmanCode(BROTLI_NUM_BLOCK_LEN_SYMBOLS, BROTLI_NUM_BLOCK_LEN_SYMBOLS,
            @s.block_len_trees[s.loop_counter * BROTLI_HUFFMAN_MAX_SIZE_26], nil, s);
          if code = BROTLI_DECODER_SUCCESS then
            s.state := BROTLI_STATE_HUFFMAN_CODE_3;
        end;

      BROTLI_STATE_HUFFMAN_CODE_3:
        begin
          { how long the first block is }
          if not SafeReadBlockLength(s, s.block_length[s.loop_counter],
            @s.block_len_trees[s.loop_counter * BROTLI_HUFFMAN_MAX_SIZE_26], br) then
          begin
            code := BROTLI_DECODER_NEEDS_MORE_INPUT;
            Continue;
          end;
          Inc(s.loop_counter);
          s.state := BROTLI_STATE_HUFFMAN_CODE_0;
        end;

      BROTLI_STATE_UNCOMPRESSED:
        begin
          code := CopyUncompressedBlockToOutput(available_out, next_out, total_out, s);
          if code = BROTLI_DECODER_SUCCESS then
            s.state := BROTLI_STATE_METABLOCK_DONE;
        end;

      BROTLI_STATE_METADATA:
        begin
          code := SkipMetadataBlock(s);
          if code = BROTLI_DECODER_SUCCESS then
            s.state := BROTLI_STATE_METABLOCK_DONE;
        end;

      BROTLI_STATE_METABLOCK_HEADER_2:
        begin
          if not BrotliSafeReadBits(br, 6, bits) then
          begin
            code := BROTLI_DECODER_NEEDS_MORE_INPUT;
            Continue;
          end;
          { how the codes for distances are made up }
          s.distance_postfix_bits := bits and 3;
          s.num_direct_distance_codes := (bits shr 2) shl s.distance_postfix_bits;
          { how the context is found, for each type of literals }
          s.context_modes := Alloc(s, s.num_block_types[0]);
          if s.context_modes = nil then
          begin
            code := BROTLI_DECODER_ERROR_ALLOC_CONTEXT_MODES;
            Continue;
          end;
          s.loop_counter := 0;
          s.state := BROTLI_STATE_CONTEXT_MODES;
        end;

      BROTLI_STATE_CONTEXT_MODES:
        begin
          code := ReadContextModes(s);
          if code = BROTLI_DECODER_SUCCESS then
            s.state := BROTLI_STATE_CONTEXT_MAP_1;
        end;

      BROTLI_STATE_CONTEXT_MAP_1:
        begin
          { which code belongs to which context, for literals }
          code := DecodeContextMap(s.num_block_types[0] shl BROTLI_LITERAL_CONTEXT_BITS, s.num_literal_htrees,
            s.context_map, s);
          if code <> BROTLI_DECODER_SUCCESS then
            Continue;
          DetectTrivialLiteralBlockTypes(s);
          s.state := BROTLI_STATE_CONTEXT_MAP_2;
        end;

      BROTLI_STATE_CONTEXT_MAP_2:
        begin
          { the same for distances }
          code := DecodeContextMap(s.num_block_types[2] shl BROTLI_DISTANCE_CONTEXT_BITS, s.num_dist_htrees,
            s.dist_context_map, s);
          if code <> BROTLI_DECODER_SUCCESS then
            Continue;
          size_max := BROTLI_MAX_DISTANCE_BITS;
          if s.large_window then
            size_max := BROTLI_LARGE_MAX_DISTANCE_BITS;
          { how many codes for distances there can be }
          size_max := BROTLI_NUM_DISTANCE_SHORT_CODES + s.num_direct_distance_codes +
            size_max shl (s.distance_postfix_bits + 1);
          size_limit := size_max;
          { with a large window not all of them are allowed }
          if s.large_window then
            size_limit := BrotliCalculateDistanceCodeLimit(BROTLI_MAX_ALLOWED_DISTANCE, s.distance_postfix_bits,
              s.num_direct_distance_codes).max_alphabet_size;
          { room for all codes }
          literals := BrotliDecoderHuffmanTreeGroupInit(s, s.literal_hgroup, BROTLI_NUM_LITERAL_SYMBOLS,
            BROTLI_NUM_LITERAL_SYMBOLS, s.num_literal_htrees);
          commands := BrotliDecoderHuffmanTreeGroupInit(s, s.insert_copy_hgroup, BROTLI_NUM_COMMAND_SYMBOLS,
            BROTLI_NUM_COMMAND_SYMBOLS, s.num_block_types[1]);
          distances := BrotliDecoderHuffmanTreeGroupInit(s, s.distance_hgroup, size_max, size_limit,
            s.num_dist_htrees);
          if not (literals and commands and distances) then
            Exit(SaveErrorCode(s, BROTLI_DECODER_ERROR_ALLOC_TREE_GROUPS, input_size - available_in^));
          s.loop_counter := 0;
          s.state := BROTLI_STATE_TREE_GROUP;
        end;

      BROTLI_STATE_TREE_GROUP:
        begin
          { all codes for literals, then for commands, then for distances }
          case s.loop_counter of
            0: hgroup := @s.literal_hgroup;
            1: hgroup := @s.insert_copy_hgroup;
          else
            hgroup := @s.distance_hgroup;
          end;
          code := HuffmanTreeGroupDecode(hgroup, s);
          if code <> BROTLI_DECODER_SUCCESS then
            Continue;
          Inc(s.loop_counter);
          if s.loop_counter = 3 then
            s.state := BROTLI_STATE_BEFORE_COMPRESSED_METABLOCK_BODY;
        end;

      BROTLI_STATE_BEFORE_COMPRESSED_METABLOCK_BODY:
        begin
          { all is ready for the first command }
          PrepareLiteralDecoding(s);
          s.dist_context_map_slice := s.dist_context_map;
          s.htree_command := s.insert_copy_hgroup.htrees[0];
          { now the window is needed }
          if not BrotliEnsureRingBuffer(s) then
          begin
            code := BROTLI_DECODER_ERROR_ALLOC_RING_BUFFER_2;
            Continue;
          end;
          CalculateDistanceLut(s);
          s.state := BROTLI_STATE_COMMAND_BEGIN;
        end;

      BROTLI_STATE_COMMAND_BEGIN, BROTLI_STATE_COMMAND_INNER, BROTLI_STATE_COMMAND_POST_DECODE_LITERALS,
      BROTLI_STATE_COMMAND_POST_WRAP_COPY:
        begin
          { first quickly, and if there is too little input, with care }
          code := ProcessCommands(False, s);
          if code = BROTLI_DECODER_NEEDS_MORE_INPUT then
            code := ProcessCommands(True, s);
        end;

      { the ring buffer is full }
      BROTLI_STATE_COMMAND_INNER_WRITE, BROTLI_STATE_COMMAND_POST_WRITE_1, BROTLI_STATE_COMMAND_POST_WRITE_2:
        begin
          { empties the ring as far as there is room }
          code := WriteRingBuffer(s, available_out, next_out, total_out, False);
          if code <> BROTLI_DECODER_SUCCESS then
            Continue;
          WrapRingBuffer(s);
          { it was filled once, so all distances are allowed }
          if s.ringbuffer_size = 1 shl s.window_bits then
            s.max_distance := s.max_backward_distance;
          if s.state = BROTLI_STATE_COMMAND_POST_WRITE_1 then
          begin
            if s.compound_dictionary <> nil then
              { the copy from an attached text was not finished }
              if s.compound_dictionary.br_length <> s.compound_dictionary.br_copied then
              begin
                Inc(s.pos, CopyFromCompoundDictionary(s, s.pos));
                if s.pos >= s.ringbuffer_size then
                  Continue;
              end;
            if s.meta_block_remaining_len = 0 then
              s.state := BROTLI_STATE_METABLOCK_DONE
            else
              s.state := BROTLI_STATE_COMMAND_BEGIN;
          end
          else if s.state = BROTLI_STATE_COMMAND_POST_WRITE_2 then
            s.state := BROTLI_STATE_COMMAND_POST_WRAP_COPY
          { on in the middle of the literals, or with what comes after them }
          else if s.loop_counter <> 0 then
            s.state := BROTLI_STATE_COMMAND_INNER
          else if s.meta_block_remaining_len = 0 then
            s.state := BROTLI_STATE_METABLOCK_DONE
          else
            s.state := BROTLI_STATE_COMMAND_POST_DECODE_LITERALS;
        end;

      BROTLI_STATE_METABLOCK_DONE:
        begin
          { more came out than the header said }
          if s.meta_block_remaining_len < 0 then
          begin
            code := BROTLI_DECODER_ERROR_FORMAT_BLOCK_LENGTH_2;
            Continue;
          end;
          BrotliDecoderStateCleanupAfterMetablock(s);
          { another one follows }
          if not s.is_last_metablock then
          begin
            s.state := BROTLI_STATE_METABLOCK_BEGIN;
            Continue;
          end;
          { the bits left of the last byte must be 0 }
          if not BrotliJumpToByteBoundary(br) then
          begin
            code := BROTLI_DECODER_ERROR_FORMAT_PADDING_2;
            Continue;
          end;
          { what was read ahead goes back to the caller }
          if s.buffer_length = 0 then
          begin
            BrotliBitReaderUnload(br);
            available_in^ := BrotliBitReaderGetAvailIn(br);
            next_in^ := br.next_in;
          end;
          s.state := BROTLI_STATE_DONE;
        end;

      BROTLI_STATE_DONE:
        begin
          { what the caller has not got yet }
          if s.ringbuffer <> nil then
          begin
            code := WriteRingBuffer(s, available_out, next_out, total_out, True);
            if code <> BROTLI_DECODER_SUCCESS then
              Continue;
          end;
          Break;
        end;
    end;
  end;
  Result := SaveErrorCode(s, code, input_size - available_in^);
end;

function BrotliDecoderHasMoreOutput(s: PBrotliDecoderState): Boolean;
begin
  Result := (s.error_code >= 0) and (s.ringbuffer <> nil) and (UnwrittenBytes(s, False) <> 0);
end;

function BrotliDecoderTakeOutput(s: PBrotliDecoderState; var size: SizeUInt): PByte;
var
  available_out, requested_out: SizeUInt;
  status: BrotliDecoderErrorCode;
begin
  available_out := size;
  { 0 stands for as much as there is }
  if available_out = 0 then
    available_out := 1 shl 24;
  requested_out := available_out;
  size := 0;
  if (s.ringbuffer = nil) or (s.error_code < 0) then
    Exit(nil);
  Result := nil;
  { the pointer goes into the ring itself, and nothing is copied }
  WrapRingBuffer(s);
  status := WriteRingBuffer(s, @available_out, @Result, nil, True);
  if status < 0 then
  begin
    SaveErrorCode(s, status, 0);
    Exit(nil);
  end;
  size := requested_out - available_out;
end;

function BrotliDecoderIsUsed(s: PBrotliDecoderState): Boolean;
begin
  { has it begun to read? }
  Result := (s.state <> BROTLI_STATE_UNINITED) or (s.br.bit_pos_ <> 0);
end;

function BrotliDecoderIsFinished(s: PBrotliDecoderState): Boolean;
begin
  Result := (s.state = BROTLI_STATE_DONE) and not BrotliDecoderHasMoreOutput(s);
end;

function BrotliDecoderGetErrorCode(s: PBrotliDecoderState): BrotliDecoderErrorCode;
begin
  Result := s.error_code;
end;

function BrotliDecoderErrorString(c: BrotliDecoderErrorCode): PAnsiChar;
begin
  case c of
    BROTLI_DECODER_NO_ERROR: Result := '_NO_ERROR';
    BROTLI_DECODER_SUCCESS: Result := '_SUCCESS';
    BROTLI_DECODER_NEEDS_MORE_INPUT: Result := '_NEEDS_MORE_INPUT';
    BROTLI_DECODER_NEEDS_MORE_OUTPUT: Result := '_NEEDS_MORE_OUTPUT';
    BROTLI_DECODER_ERROR_FORMAT_EXUBERANT_NIBBLE: Result := '_ERROR_FORMAT_EXUBERANT_NIBBLE';
    BROTLI_DECODER_ERROR_FORMAT_RESERVED: Result := '_ERROR_FORMAT_RESERVED';
    BROTLI_DECODER_ERROR_FORMAT_EXUBERANT_META_NIBBLE: Result := '_ERROR_FORMAT_EXUBERANT_META_NIBBLE';
    BROTLI_DECODER_ERROR_FORMAT_SIMPLE_HUFFMAN_ALPHABET: Result := '_ERROR_FORMAT_SIMPLE_HUFFMAN_ALPHABET';
    BROTLI_DECODER_ERROR_FORMAT_SIMPLE_HUFFMAN_SAME: Result := '_ERROR_FORMAT_SIMPLE_HUFFMAN_SAME';
    BROTLI_DECODER_ERROR_FORMAT_CL_SPACE: Result := '_ERROR_FORMAT_CL_SPACE';
    BROTLI_DECODER_ERROR_FORMAT_HUFFMAN_SPACE: Result := '_ERROR_FORMAT_HUFFMAN_SPACE';
    BROTLI_DECODER_ERROR_FORMAT_CONTEXT_MAP_REPEAT: Result := '_ERROR_FORMAT_CONTEXT_MAP_REPEAT';
    BROTLI_DECODER_ERROR_FORMAT_BLOCK_LENGTH_1: Result := '_ERROR_FORMAT_BLOCK_LENGTH_1';
    BROTLI_DECODER_ERROR_FORMAT_BLOCK_LENGTH_2: Result := '_ERROR_FORMAT_BLOCK_LENGTH_2';
    BROTLI_DECODER_ERROR_FORMAT_TRANSFORM: Result := '_ERROR_FORMAT_TRANSFORM';
    BROTLI_DECODER_ERROR_FORMAT_DICTIONARY: Result := '_ERROR_FORMAT_DICTIONARY';
    BROTLI_DECODER_ERROR_FORMAT_WINDOW_BITS: Result := '_ERROR_FORMAT_WINDOW_BITS';
    BROTLI_DECODER_ERROR_FORMAT_PADDING_1: Result := '_ERROR_FORMAT_PADDING_1';
    BROTLI_DECODER_ERROR_FORMAT_PADDING_2: Result := '_ERROR_FORMAT_PADDING_2';
    BROTLI_DECODER_ERROR_FORMAT_DISTANCE: Result := '_ERROR_FORMAT_DISTANCE';
    BROTLI_DECODER_ERROR_FORMAT_BLOCK_SWITCH: Result := '_ERROR_FORMAT_BLOCK_SWITCH';
    BROTLI_DECODER_ERROR_COMPOUND_DICTIONARY: Result := '_ERROR_COMPOUND_DICTIONARY';
    BROTLI_DECODER_ERROR_DICTIONARY_NOT_SET: Result := '_ERROR_DICTIONARY_NOT_SET';
    BROTLI_DECODER_ERROR_INVALID_ARGUMENTS: Result := '_ERROR_INVALID_ARGUMENTS';
    BROTLI_DECODER_ERROR_ALLOC_CONTEXT_MODES: Result := '_ERROR_ALLOC_CONTEXT_MODES';
    BROTLI_DECODER_ERROR_ALLOC_TREE_GROUPS: Result := '_ERROR_ALLOC_TREE_GROUPS';
    BROTLI_DECODER_ERROR_ALLOC_CONTEXT_MAP: Result := '_ERROR_ALLOC_CONTEXT_MAP';
    BROTLI_DECODER_ERROR_ALLOC_RING_BUFFER_1: Result := '_ERROR_ALLOC_RING_BUFFER_1';
    BROTLI_DECODER_ERROR_ALLOC_RING_BUFFER_2: Result := '_ERROR_ALLOC_RING_BUFFER_2';
    BROTLI_DECODER_ERROR_ALLOC_BLOCK_TYPE_TREES: Result := '_ERROR_ALLOC_BLOCK_TYPE_TREES';
    BROTLI_DECODER_ERROR_UNREACHABLE: Result := '_ERROR_UNREACHABLE';
  else
    Result := 'INVALID';
  end;
end;

function BrotliDecoderVersion: LongWord;
begin
  Result := (1 shl 24) or (2 shl 12) or 0;
end;

procedure BrotliDecoderSetMetadataCallbacks(state: PBrotliDecoderState;
  start_func: brotli_decoder_metadata_start_func; chunk_func: brotli_decoder_metadata_chunk_func;
  opaque: Pointer);
begin
  state.metadata_start_func := start_func;
  state.metadata_chunk_func := chunk_func;
  state.metadata_callback_opaque := opaque;
end;

initialization
  InitReverseBits;
  BrotliDecoderInitCmdLut;
end.
