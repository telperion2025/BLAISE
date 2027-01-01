{ brotli.common - what taking Brotli apart and making it have in common: its
  dictionary, what can be done to a word of it, and how the bytes before one
  choose its code. Ported from third_party/brotli/common/constants.h, .c,
  context.h, .c, dictionary.h, .c, dictionary_inc.h, transform.h, .c and
  shared_dictionary.c, Chromium 150.0.7871.323, which has Brotli 1.2.0.
  Copyright (c) 2009, 2010, 2013-2016 by the Brotli Authors; Pascal version
  copyright (c) 2026 Andrew Christison. MIT licence, see licences/brotli.txt.

  Names are the original's. What is different here:
  - Dictionaries with their own words, or their own changes to words, can only
    be read by a Brotli built as an experiment, which Chromium does not do. So
    there is always one list of words and one of changes, and
    BrotliSharedDictionary has only the texts attached to it. The change
    "shift", which only those have, is left out as well.
  - Most of the table of contexts is made when the program starts. }
unit brotli.common;

{$mode delphi}{$H+}{$implicitexceptions off}{$Q-}{$R-}{$pointermath on}

interface

const
  { the numbers of the format: how many codes there are of each kind }
  BROTLI_CONTEXT_MAP_MAX_RLE = 16;
  BROTLI_MAX_NUMBER_OF_BLOCK_TYPES = 256;
  BROTLI_NUM_LITERAL_SYMBOLS = 256;
  BROTLI_NUM_COMMAND_SYMBOLS = 704;
  BROTLI_NUM_BLOCK_LEN_SYMBOLS = 26;
  BROTLI_REPEAT_PREVIOUS_CODE_LENGTH = 16;
  BROTLI_REPEAT_ZERO_CODE_LENGTH = 17;
  BROTLI_CODE_LENGTH_CODES = BROTLI_REPEAT_ZERO_CODE_LENGTH + 1;
  BROTLI_INITIAL_REPEATED_CODE_LENGTH = 8;

  { a "large window" is not in the standard, and has to be asked for }
  BROTLI_LARGE_MAX_DISTANCE_BITS = 62;
  BROTLI_LARGE_MIN_WBITS = 10;
  BROTLI_LARGE_MAX_WBITS = 30;

  BROTLI_NUM_DISTANCE_SHORT_CODES = 16;
  BROTLI_MAX_DISTANCE_BITS = 24;
  BROTLI_MAX_ALLOWED_DISTANCE = $7FFFFFFC;
  BROTLI_LITERAL_CONTEXT_BITS = 6;
  BROTLI_DISTANCE_CONTEXT_BITS = 2;
  { the furthest one can go back is this much less than the window }
  BROTLI_WINDOW_GAP = 16;

  { the words of the dictionary have 4 to 24 bytes }
  BROTLI_MIN_DICTIONARY_WORD_LENGTH = 4;
  BROTLI_MAX_DICTIONARY_WORD_LENGTH = 24;
  SHARED_BROTLI_MIN_DICTIONARY_WORD_LENGTH = 4;
  SHARED_BROTLI_MAX_DICTIONARY_WORD_LENGTH = 31;
  SHARED_BROTLI_MAX_COMPOUND_DICTS = 15;

  { how many changes there are to a word }
  BROTLI_NUM_TRANSFORMS = 121;

type
  { nil for GetMem and FreeMem }
  brotli_alloc_func = function(opaque: Pointer; size: SizeUInt): Pointer;
  brotli_free_func = procedure(opaque, address: Pointer);

  { which codes a distance can have when it may not be over max_distance }
  BrotliDistanceCodeLimit = record
    max_alphabet_size: LongWord;
    max_distance: LongWord;
  end;

  { a length is offset, and nbits more bits }
  BrotliPrefixCodeRange = record
    offset: Word;
    nbits: Byte;
  end;

  { the four ways in which the last two bytes choose the code of the next }
  ContextType = (CONTEXT_LSB6, CONTEXT_MSB6, CONTEXT_UTF8, CONTEXT_SIGNED);

  BrotliDictionary = record
    { how many bits number the words of each length; 0 if there are none }
    size_bits_by_length: array[0..31] of Byte;
    offsets_by_length: array[0..31] of LongWord;
    data_size: SizeUInt;
    data: PByte;
  end;
  PBrotliDictionary = ^BrotliDictionary;

  { texts that whoever compressed had as well, and can go back into }
  BrotliSharedDictionaryType = (BROTLI_SHARED_DICTIONARY_RAW, BROTLI_SHARED_DICTIONARY_SERIALIZED);

  BrotliSharedDictionary = record
    num_prefix: LongWord;
    prefix_size: array[0..SHARED_BROTLI_MAX_COMPOUND_DICTS - 1] of SizeUInt;
    prefix: array[0..SHARED_BROTLI_MAX_COMPOUND_DICTS - 1] of PByte;
  end;

const
  _kBrotliPrefixCodeRanges: array[0..BROTLI_NUM_BLOCK_LEN_SYMBOLS - 1] of BrotliPrefixCodeRange = (
    (offset: 1; nbits: 2), (offset: 5; nbits: 2), (offset: 9; nbits: 2), (offset: 13; nbits: 2),
    (offset: 17; nbits: 3), (offset: 25; nbits: 3), (offset: 33; nbits: 3), (offset: 41; nbits: 3),
    (offset: 49; nbits: 4), (offset: 65; nbits: 4), (offset: 81; nbits: 4), (offset: 97; nbits: 4),
    (offset: 113; nbits: 5), (offset: 145; nbits: 5), (offset: 177; nbits: 5), (offset: 209; nbits: 5),
    (offset: 241; nbits: 6), (offset: 305; nbits: 6), (offset: 369; nbits: 7), (offset: 497; nbits: 8),
    (offset: 753; nbits: 9), (offset: 1265; nbits: 10), (offset: 2289; nbits: 11), (offset: 4337; nbits: 12),
    (offset: 8433; nbits: 13), (offset: 16625; nbits: 24));

var
  { for each ContextType 256 for the last byte, then 256 for the one before
    it. The two together, with or, are the context }
  _kBrotliContextLookupTable: array[0..2047] of Byte;

{ npostfix is at most 3, and ndirect at most 120. }
function BrotliCalculateDistanceCodeLimit(max_distance, npostfix, ndirect: LongWord): BrotliDistanceCodeLimit;

function BrotliGetDictionary: PBrotliDictionary;

{ Writes word, of len bytes, changed in the way transform_idx says, at dst.
  Returns how many bytes that is. Needs room for 13 bytes more than the word. }
function BrotliTransformDictionaryWord(dst, word: PByte; len, transform_idx: Integer): Integer;

{ False if there are too many, or if type_ is not the raw one. data has to stay
  where it is, for it is not copied. }
function BrotliSharedDictionaryAttach(var dict: BrotliSharedDictionary; type_: BrotliSharedDictionaryType;
  data_size: SizeUInt; data: PByte): Boolean;

implementation

const
  { what is done to a word: 1 to 9 leave out as many bytes at its end, 12 to 20
    leave out 1 to 9 at its start, and 0 does nothing }
  BROTLI_TRANSFORM_OMIT_LAST_9 = 9;
  BROTLI_TRANSFORM_UPPERCASE_FIRST = 10;
  BROTLI_TRANSFORM_UPPERCASE_ALL = 11;
  BROTLI_TRANSFORM_OMIT_FIRST_1 = 12;
  BROTLI_TRANSFORM_OMIT_FIRST_9 = 20;

  { what goes before or after a word, each with its length before it. The last
    one is empty: this array is a byte longer than the text, and that is a 0 }
  kPrefixSuffix: array[0..216] of AnsiChar =
    #1' '#2', '#8' of the '#4' of '#2's '#1'.'#5' and '#4' in '#1'"'#4' to '#2'">'#1#10#2'. '#1']'#5' for ' +
    #3' a '#6' that '#1''''#6' with '#6' from '#4' by '#1'('#6'. The '#4' on '#4' as '#4' is '#4'ing '#2#10#9 +
    #1':'#3'ed '#2'="'#4' at '#3'ly '#1','#2'='''#5'.com/'#7'. This '#5' not '#3'er '#3'al '#4'ful '#4'ive ' +
    #5'less '#4'est '#4'ize '#2#$C2#$A0#4'ous '#5' the '#2'e ';

  kPrefixSuffixMap: array[0..49] of Byte = (
    $00, $02, $05, $0E, $13, $16, $18, $1E, $23, $25, $2A, $2D, $2F, $32, $34, $3A, $3E, $45, $47, $4E,
    $55, $5A, $5C, $63, $68, $6D, $72, $77, $7A, $7C, $80, $83, $88, $8C, $8E, $91, $97, $9F, $A5, $A9,
    $AD, $B2, $B7, $BD, $C2, $C7, $CA, $CF, $D5, $D8);

  { for each change what goes before the word, what is done to it, and what goes
    after it }
  kTransformsData: array[0..BROTLI_NUM_TRANSFORMS * 3 - 1] of Byte = (
    49, 0, 49,  49, 0, 0,  0, 0, 0,  49, 12, 49,  49, 10, 0,  49, 0, 47,  0, 0, 49,
    4, 0, 0,  49, 0, 3,  49, 10, 49,  49, 0, 6,  49, 13, 49,  49, 1, 49,  1, 0, 0,
    49, 0, 1,  0, 10, 0,  49, 0, 7,  49, 0, 9,  48, 0, 0,  49, 0, 8,  49, 0, 5,
    49, 0, 10,  49, 0, 11,  49, 3, 49,  49, 0, 13,  49, 0, 14,  49, 14, 49,  49, 2, 49,
    49, 0, 15,  49, 0, 16,  0, 10, 49,  49, 0, 12,  5, 0, 49,  0, 0, 1,  49, 15, 49,
    49, 0, 18,  49, 0, 17,  49, 0, 19,  49, 0, 20,  49, 16, 49,  49, 17, 49,  47, 0, 49,
    49, 4, 49,  49, 0, 22,  49, 11, 49,  49, 0, 23,  49, 0, 24,  49, 0, 25,  49, 7, 49,
    49, 1, 26,  49, 0, 27,  49, 0, 28,  0, 0, 12,  49, 0, 29,  49, 20, 49,  49, 18, 49,
    49, 6, 49,  49, 0, 21,  49, 10, 1,  49, 8, 49,  49, 0, 31,  49, 0, 32,  47, 0, 3,
    49, 5, 49,  49, 9, 49,  0, 10, 1,  49, 10, 8,  5, 0, 21,  49, 11, 0,  49, 10, 10,
    49, 0, 30,  0, 0, 5,  35, 0, 49,  47, 0, 2,  49, 10, 17,  49, 0, 36,  49, 0, 33,
    5, 0, 0,  49, 10, 21,  49, 10, 5,  49, 0, 37,  0, 0, 30,  49, 0, 38,  0, 11, 0,
    49, 0, 39,  0, 11, 49,  49, 0, 34,  49, 11, 8,  49, 10, 12,  0, 0, 21,  49, 0, 40,
    0, 10, 12,  49, 0, 41,  49, 0, 42,  49, 11, 17,  49, 0, 43,  0, 10, 5,  49, 11, 10,
    0, 0, 34,  49, 10, 33,  49, 0, 44,  49, 11, 5,  45, 0, 49,  0, 0, 33,  49, 10, 30,
    49, 11, 30,  49, 0, 46,  49, 11, 1,  49, 10, 34,  0, 10, 33,  0, 11, 30,  0, 11, 1,
    49, 11, 33,  49, 11, 21,  49, 11, 12,  0, 11, 5,  49, 11, 34,  0, 11, 12,
    0, 10, 30,  0, 11, 34,  0, 10, 34);

  { CONTEXT_UTF8, the last byte, as far as it is ASCII }
  kUtf8Context: array[0..127] of Byte = (
    0, 0, 0, 0, 0, 0, 0, 0, 0, 4, 4, 0, 0, 4, 0, 0,
    0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    8, 12, 16, 12, 12, 20, 12, 16, 24, 28, 12, 12, 32, 12, 36, 12,
    44, 44, 44, 44, 44, 44, 44, 44, 44, 44, 32, 32, 24, 40, 28, 12,
    12, 48, 52, 52, 52, 48, 52, 52, 52, 48, 52, 52, 52, 52, 52, 48,
    52, 52, 52, 52, 52, 48, 52, 52, 52, 52, 52, 24, 12, 28, 12, 12,
    12, 56, 60, 60, 60, 56, 60, 60, 60, 56, 60, 60, 60, 60, 60, 56,
    60, 60, 60, 60, 60, 56, 60, 60, 60, 60, 60, 24, 12, 28, 12, 0);

  kBrotliDictionaryData: array[0..122783] of Byte = (
{$i brotli.dictionary.inc}
  );

  kBrotliDictionary: BrotliDictionary = (
    size_bits_by_length: (
      0, 0, 0, 0, 10, 10, 11, 11, 10, 10, 10, 10, 10, 9, 9, 8, 7, 7, 8, 7, 7, 6, 6, 5, 5, 0, 0, 0, 0, 0, 0, 0);
    offsets_by_length: (
      0, 0, 0, 0, 0, 4096, 9216, 21504, 35840, 44032, 53248, 63488, 74752, 87040, 93696, 100864, 104704, 106752,
      108928, 113536, 115968, 118528, 119872, 121280, 122016, 122784, 122784, 122784, 122784, 122784, 122784,
      122784);
    data_size: 122784;
    data: @kBrotliDictionaryData);

function BrotliCalculateDistanceCodeLimit(max_distance, npostfix, ndirect: LongWord): BrotliDistanceCodeLimit;
var
  offset, ndistbits, tmp, half, group, postfix, extra, start: LongWord;
begin
  if max_distance <= ndirect then
  begin
    Result.max_alphabet_size := max_distance + BROTLI_NUM_DISTANCE_SHORT_CODES;
    Result.max_distance := max_distance;
    Exit;
  end;
  { which code has the first distance that is too far }
  offset := max_distance - ndirect;
  postfix := LongWord(1) shl npostfix - 1;
  offset := offset shr npostfix + 4;
  ndistbits := 0;
  tmp := offset div 2;
  while tmp <> 0 do
  begin
    Inc(ndistbits);
    tmp := tmp shr 1;
  end;
  Dec(ndistbits);
  { each group has two halves, with as many extra bits }
  half := (offset shr ndistbits) and 1;
  group := ((ndistbits - 1) shl 1) or half;
  { not even the first group can be used }
  if group = 0 then
  begin
    Result.max_alphabet_size := ndirect + BROTLI_NUM_DISTANCE_SHORT_CODES;
    Result.max_distance := ndirect;
    Exit;
  end;
  { the group before that one is the last that can be used }
  Dec(group);
  ndistbits := group shr 1 + 1;
  extra := LongWord(1) shl ndistbits - 1;
  start := LongWord(1) shl (ndistbits + 1) - 4;
  Inc(start, (group and 1) shl ndistbits);
  { the last code of that group, and the longest distance it can say }
  Result.max_alphabet_size := ((group shl npostfix) or postfix) + ndirect + BROTLI_NUM_DISTANCE_SHORT_CODES + 1;
  Result.max_distance := (start + extra) shl npostfix + postfix + ndirect + 1;
end;

function BrotliGetDictionary: PBrotliDictionary;
begin
  Result := @kBrotliDictionary;
end;

{ Not quite capitals, for anything but ASCII, but it can be undone. Returns how
  many bytes the character has. }
function ToUpperCase(p: PByte): Integer;
begin
  { a letter of one byte }
  if p[0] < $C0 then
  begin
    if (p[0] >= Ord('a')) and (p[0] <= Ord('z')) then
      p[0] := p[0] xor 32;
    Exit(1);
  end;
  { one of two bytes, or of three }
  if p[0] < $E0 then
  begin
    p[1] := p[1] xor 32;
    Exit(2);
  end;
  p[2] := p[2] xor 5;
  Result := 3;
end;

function BrotliTransformDictionaryWord(dst, word: PByte; len, transform_idx: Integer): Integer;
var
  t, skip: Integer;
  uppercase: PByte;
  size: Integer;

  { the text before or after the word }
  procedure Add(id: Byte);
  var
    from: PByte;
  begin
    from := @kPrefixSuffix[kPrefixSuffixMap[id]];
    Move(from[1], dst[size], from[0]);
    Inc(size, from[0]);
  end;

begin
  size := 0;
  Add(kTransformsData[transform_idx * 3]);
  t := kTransformsData[transform_idx * 3 + 1];
  { which bytes of the word are left out }
  if t <= BROTLI_TRANSFORM_OMIT_LAST_9 then
    Dec(len, t)
  else if (t >= BROTLI_TRANSFORM_OMIT_FIRST_1) and (t <= BROTLI_TRANSFORM_OMIT_FIRST_9) then
  begin
    skip := t - (BROTLI_TRANSFORM_OMIT_FIRST_1 - 1);
    Inc(word, skip);
    Dec(len, skip);
  end;
  { the word itself, perhaps with capitals }
  if len > 0 then
  begin
    uppercase := @dst[size];
    Move(word^, uppercase^, len);
    Inc(size, len);
    if t = BROTLI_TRANSFORM_UPPERCASE_FIRST then
      ToUpperCase(uppercase)
    else if t = BROTLI_TRANSFORM_UPPERCASE_ALL then
      while len > 0 do
      begin
        skip := ToUpperCase(uppercase);
        Inc(uppercase, skip);
        Dec(len, skip);
      end;
  end;
  Add(kTransformsData[transform_idx * 3 + 2]);
  Result := size;
end;

function BrotliSharedDictionaryAttach(var dict: BrotliSharedDictionary; type_: BrotliSharedDictionaryType;
  data_size: SizeUInt; data: PByte): Boolean;
begin
  { only plain texts, and no more than 15 }
  if (type_ <> BROTLI_SHARED_DICTIONARY_RAW) or (dict.num_prefix >= SHARED_BROTLI_MAX_COMPOUND_DICTS) then
    Exit(False);
  dict.prefix_size[dict.num_prefix] := data_size;
  dict.prefix[dict.num_prefix] := data;
  Inc(dict.num_prefix);
  Result := True;
end;

procedure MakeContextLookupTable;

  { for CONTEXT_UTF8, the byte before the last }
  function Utf8Second(b: Byte): Byte;
  begin
    { letters, then digits and capitals, then other signs, then spaces }
    case b of
      Ord('a')..Ord('z'): Result := 3;
      Ord('0')..Ord('9'), Ord('A')..Ord('Z'), $E0..$FF: Result := 2;
      0..32, 127..$DF: Result := 0;
    else
      Result := 1;
    end;
  end;

  { for CONTEXT_SIGNED: the byte is a number from -128 to 127 }
  function Signed(b: Byte): Byte;
  begin
    { numbers near 0 are told apart better than large ones }
    case b of
      0: Result := 0;
      1..15: Result := 1;
      16..63: Result := 2;
      64..127: Result := 3;
      128..191: Result := 4;
      192..239: Result := 5;
      240..254: Result := 6;
    else
      Result := 7;
    end;
  end;

var
  b: Integer;
begin
  { CONTEXT_LSB6 and CONTEXT_MSB6 do not use the byte before the last }
  for b := 0 to 255 do
  begin
    { the lower six bits of the last byte, or its upper six }
    _kBrotliContextLookupTable[b] := b and $3F;
    _kBrotliContextLookupTable[512 + b] := b shr 2;
    { bytes that are not ASCII: the first of a character, or one that follows }
    if b < $80 then
      _kBrotliContextLookupTable[1024 + b] := kUtf8Context[b]
    else
      _kBrotliContextLookupTable[1024 + b] := (Ord(b >= $C0) shl 1) or (b and 1);
    _kBrotliContextLookupTable[1280 + b] := Utf8Second(b);
    _kBrotliContextLookupTable[1536 + b] := Signed(b) shl 3;
    _kBrotliContextLookupTable[1792 + b] := Signed(b);
  end;
end;

initialization
  MakeContextLookupTable;
end.
