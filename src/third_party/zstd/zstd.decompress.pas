{ zstd.decompress - unpacks what Zstandard has packed, the format of RFC 8878 that servers
  call zstd.
  Ported from lib/decompress/zstd_decompress.c, zstd_decompress_block.c, huf_decompress.c,
  lib/common/entropy_common.c, fse_decompress.c, xxhash.h and
  doc/educational_decoder/zstd_decompress.c of Zstandard, commit 5233c58e, which Chromium
  150.0.7871.323 has. Copyright (c) Meta Platforms, Inc. and affiliates. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/zstd.txt.

  Packed content is a row of blocks of at most 128 KB. A block has two parts: literals, which
  are bytes that are new, and sequences, each of which says: take so many literals, then
  copy so many bytes from so far back. The literals are written with short codes for frequent
  bytes (Huffman). The three numbers of a sequence are written with codes that can be
  fractions of a bit long (FSE, finite state entropy): a machine with up to 512 states
  stands in one state, which means a symbol, and reads just enough bits to know the next.

  Both kinds of codes are read backwards, from the last byte of their part to the first,
  because the packer has to write them in the opposite order.

  What is different here:
  - A block is unpacked when all of it has come, so there is no state to keep in the
    middle of one.
  - Bits are taken straight from the bytes, eight at once, instead of being kept in a
    register.
  - There are no dictionaries, and none of the formats from before version 0.8. }
unit zstd.decompress;

{$mode delphi}{$H+}{$pointermath on}{$scopedenums on}

interface

const
  { how large a window Chromium lets a server ask for: 8 MB }
  kZstdMaxWindowLog = 23;

type
  TZstdError = (kNone, kDamaged, kWindowTooLarge, kDictionaryWanted);

  { how a machine of FSE goes on from one state: what the state means, and the next state,
    which is NewState plus as many bits as Bits says }
  TFseEntry = record
    NewState: Word;
    Bits: Byte;
    Symbol: Byte;
  end;
  PFseEntry = ^TFseEntry;

  TFseTable = record
    Log: LongInt;
    { there is one: the next block may use it again }
    IsThere: Boolean;
    Entries: array[0..511] of TFseEntry;
  end;

  { found by the next Log bits }
  THuffmanEntry = record
    Symbol: Byte;
    Bits: Byte;
  end;

  THuffmanTable = record
    Log: LongInt;
    Entries: array[0..4095] of THuffmanEntry;
  end;

  { the checksum XXH64 }
  TXXH64 = record
  private
    FState: array[0..3] of QWord;
    FRest: array[0..31] of Byte;
    FRestLength: LongInt;
    FTotal: QWord;
  public
    procedure Reset;
    procedure Update(P: PByte; Len: SizeInt);
    function Digest: QWord;
  end;

  TZstdDecoder = class
  private type
    TPart = (kMagic, kHeader, kSkip, kBlockHeader, kBlock, kChecksum);
  private
    FPart: TPart;
    FError: TZstdError;
    { What has come and is not used yet starts at FInputAt. There is always room for eight more bytes behind it, so
      that bits can be taken by eight bytes }
    FInput: PByte;
    FInputAt, FInputLength, FInputCapacity: SizeInt;
    { of the frame }
    FHasChecksum, FHasContentSize: Boolean;
    FContentSize, FMade: QWord;
    FWindow, FMaxBlock: SizeInt;
    FToSkip: QWord;
    FHash: TXXH64;
    { the last distances of copies, which can be said again with a short code }
    FRep: array[0..2] of SizeInt;
    { of the block }
    FBlockType, FBlockSize: LongInt;
    FIsLast: Boolean;
    { The end of the content so far, at least as much as the window. New bytes go to FOutputAt }
    FOutput: PByte;
    FOutputAt, FOutputCapacity: SizeInt;
    FHuffman: THuffmanTable;
    FHasHuffman: Boolean;
    FLiteralLengths, FOffsets, FMatchLengths: TFseTable;
    FLiterals: PByte;
    FLiteralsLength: SizeInt;
    function ReadHeader: Boolean;
    function Block(P: PByte; Len: SizeInt): Boolean;
    function ReadLiterals(var P: PByte; Stop: PByte): Boolean;
    function ReadSequences(P, Stop: PByte): Boolean;
    procedure MakeRoom(Len: SizeInt);
  public
    destructor Destroy; override;
    { Takes the next bytes, and puts what they give behind Output. False if they are damaged: see Error }
    function Write(P: PByte; Len: SizeInt; var Output: RawByteString): Boolean;
    { between two frames: nothing is missing }
    function IsAtEnd: Boolean;
    property Error: TZstdError read FError;
  end;

{ all at once. False if it is damaged or not complete }
function ZstdDecompress(const Input: RawByteString; out Output: RawByteString): Boolean;

implementation

const
  kMagic = LongWord($FD2FB528);
  { the last four bits may be anything: a frame that is to be skipped }
  kSkippableMagic = LongWord($184D2A50);
  kMaxBlockSize = 128 * 1024;
  { room behind each buffer, for copying a little too much }
  kSlack = 32;

  { For each code of a length of literals: the smallest length, and how many bits follow that say what to add }
  kLiteralLengthBase: array[0..35] of LongWord = (0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 18, 20, 22,
    24, 28, 32, 40, 48, 64, 128, 256, 512, 1024, 2048, 4096, 8192, 16384, 32768, 65536);
  kLiteralLengthBits: array[0..35] of Byte = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 3, 3, 4,
    6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16);
  { and the same for the length of a copy }
  kMatchLengthBase: array[0..52] of LongWord = (3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22,
    23, 24, 25, 26, 27, 28, 29, 30, 31, 32, 33, 34, 35, 37, 39, 41, 43, 47, 51, 59, 67, 83, 99, 131, 259, 515, 1027,
    2051, 4099, 8195, 16387, 32771, 65539);
  kMatchLengthBits: array[0..52] of Byte = (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 3, 3, 4, 4, 5, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16);

  { how often each code comes, if a block says nothing about it: of 64, 64 and 32. -1 is less often than once }
  kDefaultLiteralLengths: array[0..35] of SmallInt = (4, 3, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 1, 2, 2, 2, 2, 2, 2,
    2, 2, 2, 3, 2, 1, 1, 1, 1, 1, -1, -1, -1, -1);
  kDefaultMatchLengths: array[0..52] of SmallInt = (1, 4, 3, 2, 2, 2, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, -1, -1, -1, -1, -1, -1, -1);
  kDefaultOffsets: array[0..28] of SmallInt = (1, 1, 1, 1, 1, 1, 2, 2, 2, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1,
    -1, -1, -1, -1, -1);

  kMaxLiteralLengthLog = 9;
  kMaxMatchLengthLog = 9;
  kMaxOffsetLog = 8;
  kMaxOffsetCode = 31;
  kMaxHuffmanLog = 12;

{ --- the checksum --- }

const
  kPrime1 = QWord($9E3779B185EBCA87);
  kPrime2 = QWord($C2B2AE3D27D4EB4F);
  kPrime3 = QWord($165667B19E3779F9);
  kPrime4 = QWord($85EBCA77C2B2AE63);
  kPrime5 = QWord($27D4EB2F165667C5);

{ These multiply and add beyond 64 bits, and only the lower bits count }
{$push}{$Q-}{$R-}

function Round(Sum, Input: QWord): QWord; inline;
begin
  Result := RolQWord(Sum + Input * kPrime2, 31) * kPrime1;
end;

procedure TXXH64.Reset;
begin
  { kPrime1 + kPrime2, and 0 - kPrime1 below: without what goes beyond 64 bits }
  FState[0] := QWord($60EA27EEADC0B5D6);
  FState[1] := kPrime2;
  FState[2] := 0;
  FState[3] := QWord($61C8864E7A143579);
  FRestLength := 0;
  FTotal := 0;
end;

procedure TXXH64.Update(P: PByte; Len: SizeInt);
var
  Part: SizeInt;
  A, B, C, D: QWord;
begin
  Inc(FTotal, Len);
  if FRestLength > 0 then
  begin
    Part := 32 - FRestLength;
    if Part > Len then
      Part := Len;
    Move(P^, FRest[FRestLength], Part);
    Inc(FRestLength, Part);
    Inc(P, Part);
    Dec(Len, Part);
    if FRestLength < 32 then
      Exit;
    FRestLength := 0;
    FState[0] := Round(FState[0], PQWord(@FRest[0])^);
    FState[1] := Round(FState[1], PQWord(@FRest[8])^);
    FState[2] := Round(FState[2], PQWord(@FRest[16])^);
    FState[3] := Round(FState[3], PQWord(@FRest[24])^);
  end;
  A := FState[0];
  B := FState[1];
  C := FState[2];
  D := FState[3];
  while Len >= 32 do
  begin
    A := Round(A, unaligned(PQWord(P)^));
    B := Round(B, unaligned(PQWord(P + 8)^));
    C := Round(C, unaligned(PQWord(P + 16)^));
    D := Round(D, unaligned(PQWord(P + 24)^));
    Inc(P, 32);
    Dec(Len, 32);
  end;
  FState[0] := A;
  FState[1] := B;
  FState[2] := C;
  FState[3] := D;
  if Len > 0 then
    Move(P^, FRest[0], Len);
  FRestLength := Len;
end;

function TXXH64.Digest: QWord;
var
  I: LongInt;
begin
  if FTotal >= 32 then
  begin
    Result := RolQWord(FState[0], 1) + RolQWord(FState[1], 7) + RolQWord(FState[2], 12) + RolQWord(FState[3], 18);
    for I := 0 to 3 do
      Result := (Result xor Round(0, FState[I])) * kPrime1 + kPrime4;
  end
  else
    Result := kPrime5;
  Result := Result + FTotal;
  I := 0;
  while I + 8 <= FRestLength do
  begin
    Result := RolQWord(Result xor Round(0, unaligned(PQWord(@FRest[I])^)), 27) * kPrime1 + kPrime4;
    Inc(I, 8);
  end;
  if I + 4 <= FRestLength then
  begin
    Result := RolQWord(Result xor (QWord(unaligned(PLongWord(@FRest[I])^)) * kPrime1), 23) * kPrime2 + kPrime3;
    Inc(I, 4);
  end;
  while I < FRestLength do
  begin
    Result := RolQWord(Result xor (QWord(FRest[I]) * kPrime5), 11) * kPrime1;
    Inc(I);
  end;
  Result := (Result xor (Result shr 33)) * kPrime2;
  Result := (Result xor (Result shr 29)) * kPrime3;
  Result := Result xor (Result shr 32);
end;

{$pop}

{ --- bits that are read backwards --- }

type
  TBackwardBits = record
    First: PByte;
    { how many are left. Below 0 more has been read than there was, and those are zeros }
    Left: SizeInt;
    { The highest bit of the last byte that is set only marks where the others end. False if there is none }
    function Start(P: PByte; Len: SizeInt): Boolean;
    function Read(Count: LongInt): LongWord; inline;
    { the same, but they stay }
    function Peek(Count: LongInt): LongWord; inline;
    { for when there are fewer left than Count }
    function PeekSlowly(Count: LongInt): LongWord;
  end;

function TBackwardBits.Start(P: PByte; Len: SizeInt): Boolean;
begin
  First := P;
  Left := 0;
  Result := (Len > 0) and (P[Len - 1] <> 0);
  if Result then
    Left := (Len - 1) * 8 + BsrByte(P[Len - 1]);
end;

function TBackwardBits.PeekSlowly(Count: LongInt): LongWord;
begin
  if Left <= 0 then
    Exit(0);
  { those that are left are the highest of the number }
  Result := (LongWord(unaligned(PQWord(First)^) and ((QWord(1) shl Left) - 1))) shl (Count - Left);
end;

function TBackwardBits.Peek(Count: LongInt): LongWord;
var
  At: SizeInt;
begin
  At := Left - Count;
  if At < 0 then
    Exit(PeekSlowly(Count));
  Result := LongWord((unaligned(PQWord(First + At shr 3)^) shr (At and 7)) and ((QWord(1) shl Count) - 1));
end;

function TBackwardBits.Read(Count: LongInt): LongWord;
begin
  Result := Peek(Count);
  Dec(Left, Count);
end;

{ --- FSE --- }

{ Reads how often each symbol comes. The better one knows how much is left to be given away, the fewer bits a number
  needs, so their count goes down on the way. P is then behind it }
function ReadCounts(var P: PByte; Stop: PByte; MaxLog, MaxSymbol: LongInt; out Counts: array of SmallInt;
  out Log, Symbols: LongInt): Boolean;
var
  Bits: PByte;
  At, Total: SizeInt;
  Left, Value, Width, Mask, Threshold, Count, Zeros: LongInt;

  { from the lowest bit on, unlike the others here }
  function Take(Count: LongInt): LongInt;
  begin
    Result := 0;
    if At + Count <= Total then
      Result := (unaligned(PQWord(Bits + At shr 3)^) shr (At and 7)) and ((1 shl Count) - 1);
    Inc(At, Count);
  end;

begin
  Result := False;
  Log := 0;
  Symbols := 0;
  FillChar(Counts, SizeOf(Counts), 0);
  Bits := P;
  At := 0;
  Total := (Stop - P) * 8;
  Log := Take(4) + 5;
  if Log > MaxLog then
    Exit;
  Left := 1 shl Log;
  while (Left > 0) and (Symbols <= MaxSymbol) and (At <= Total) do
  begin
    Width := BsrDWord(LongWord(Left + 1)) + 1;
    { All numbers from 0 to Left + 1 are possible, and that is not a power of two. So the smaller ones have a bit less }
    Mask := (1 shl (Width - 1)) - 1;
    Threshold := (1 shl Width) - 1 - (Left + 1);
    Value := Take(Width - 1);
    if Value >= Threshold then
    begin
      Value := Value or (Take(1) shl (Width - 1));
      if Value > Mask then
        Dec(Value, Threshold);
    end;
    { 0 means less than once }
    Count := Value - 1;
    if Count < 0 then
      Dec(Left)
    else
      Dec(Left, Count);
    Counts[Symbols] := Count;
    Inc(Symbols);
    if Count = 0 then
      { how many more never come: a 3 says that it goes on }
      repeat
        Zeros := Take(2);
        Inc(Symbols, Zeros);
        if Symbols > MaxSymbol + 1 then
          Exit;
      until (Zeros < 3) or (At > Total);
  end;
  if (Left <> 0) or (At > Total) then
    Exit;
  Inc(P, (At + 7) shr 3);
  Result := True;
end;

{ Spreads the symbols over the states, each as often as it comes }
procedure BuildFse(out Table: TFseTable; const Counts: array of SmallInt; Symbols, Log: LongInt);
var
  Size, Step, Mask, High_, At, Symbol, I, State: LongInt;
  Next: array[0..255] of Word;
begin
  Table.Log := Log;
  Table.IsThere := True;
  Size := 1 shl Log;
  High_ := Size;
  { the rare ones get one state each, at the end }
  for Symbol := 0 to Symbols - 1 do
    if Counts[Symbol] < 0 then
    begin
      Dec(High_);
      Table.Entries[High_].Symbol := Symbol;
      Next[Symbol] := 1;
    end
    else
      Next[Symbol] := Counts[Symbol];
  { this step reaches every state once }
  Step := Size shr 1 + Size shr 3 + 3;
  Mask := Size - 1;
  At := 0;
  for Symbol := 0 to Symbols - 1 do
    for I := 1 to Counts[Symbol] do
    begin
      Table.Entries[At].Symbol := Symbol;
      repeat
        At := (At + Step) and Mask;
      until At < High_;
    end;
  for I := 0 to Size - 1 do
  begin
    Symbol := Table.Entries[I].Symbol;
    State := Next[Symbol];
    Inc(Next[Symbol]);
    Table.Entries[I].Bits := Log - BsrDWord(LongWord(State));
    Table.Entries[I].NewState := State shl Table.Entries[I].Bits - Size;
  end;
end;

{ --- literals --- }

{ How long the code of each byte is, is itself written with a code. A weight of 0 says that the byte does not come,
  and otherwise more is more often. The last weight is not said, since only one makes all codes fit }
function ReadHuffmanTable(var P: PByte; Stop: PByte; out Table: THuffmanTable): Boolean;
var
  Weights: array[0..255] of Byte;
  Starts, HowMany: array[0..kMaxHuffmanLog + 1] of LongInt;
  Counts: array[0..15] of SmallInt;
  Fse: TFseTable;
  Bits: TBackwardBits;
  Q: PByte;
  Size, Count, I, J, Log, Symbols, Sum, Rest, At, Span: LongInt;
  State: array[0..1] of LongInt;
  Entry: THuffmanEntry;
begin
  Result := False;
  if P >= Stop then
    Exit;
  Size := P^;
  Inc(P);
  Count := 0;
  if Size >= 128 then
  begin
    { four bits for each }
    Count := Size - 127;
    Size := (Count + 1) div 2;
    if Stop - P < Size then
      Exit;
    for I := 0 to Count - 1 do
      if Odd(I) then
        Weights[I] := P[I div 2] and 15
      else
        Weights[I] := P[I div 2] shr 4;
    Inc(P, Size);
  end
  else
  begin
    if Stop - P < Size then
      Exit;
    Q := P;
    Inc(P, Size);
    if not ReadCounts(Q, P, 6, High(Counts), Counts, Log, Symbols) then
      Exit;
    BuildFse(Fse, Counts, Symbols, Log);
    if not Bits.Start(Q, P - Q) then
      Exit;
    { two machines take turns until there are no more bits, and then what the other one stands for is the last }
    State[0] := Bits.Read(Log);
    State[1] := Bits.Read(Log);
    if Bits.Left < 0 then
      Exit;
    I := 0;
    repeat
      if Count > 253 then
        Exit;
      Weights[Count] := Fse.Entries[State[I]].Symbol;
      Inc(Count);
      State[I] := Fse.Entries[State[I]].NewState + LongInt(Bits.Read(Fse.Entries[State[I]].Bits));
      I := 1 - I;
    until Bits.Left < 0;
    Weights[Count] := Fse.Entries[State[I]].Symbol;
    Inc(Count);
  end;

  FillChar(HowMany, SizeOf(HowMany), 0);
  Sum := 0;
  for I := 0 to Count - 1 do
  begin
    if Weights[I] > kMaxHuffmanLog then
      Exit;
    Inc(HowMany[Weights[I]]);
    if Weights[I] > 0 then
      Inc(Sum, 1 shl (Weights[I] - 1));
  end;
  if Sum = 0 then
    Exit;
  Log := BsrDWord(LongWord(Sum)) + 1;
  if (Log > kMaxHuffmanLog) or (Count > 255) then
    Exit;
  Rest := 1 shl Log - Sum;
  if Rest and (Rest - 1) <> 0 then
    Exit;
  Weights[Count] := BsrDWord(LongWord(Rest)) + 1;
  Inc(HowMany[Weights[Count]]);
  Inc(Count);
  { the longest codes always come in pairs }
  if (HowMany[1] < 2) or Odd(HowMany[1]) then
    Exit;

  Table.Log := Log;
  At := 0;
  for I := 1 to Log do
  begin
    Starts[I] := At;
    Inc(At, HowMany[I] shl (I - 1));
  end;
  for I := 0 to Count - 1 do
    if Weights[I] > 0 then
    begin
      Entry.Symbol := I;
      Entry.Bits := Log + 1 - Weights[I];
      Span := 1 shl (Weights[I] - 1);
      At := Starts[Weights[I]];
      for J := At to At + Span - 1 do
        Table.Entries[J] := Entry;
      Inc(Starts[Weights[I]], Span);
    end;
  Result := True;
end;

{ Exactly Count bytes, for which all bits have to be used }
function DecodeHuffman(const Table: THuffmanTable; P: PByte; Len: SizeInt; Output: PByte; Count: SizeInt): Boolean;
var
  Bits: TBackwardBits;
  Stop: PByte;
  Entry: THuffmanEntry;
  Log: LongInt;
  Four: QWord;
  At: SizeInt;
  I: LongInt;
begin
  Result := False;
  if not Bits.Start(P, Len) then
    Exit;
  Log := Table.Log;
  Stop := Output + Count;
  { Eight bytes hold at least 57 bits, which are enough for four codes }
  while (Stop - Output >= 4) and (Bits.Left >= 56) do
  begin
    At := Bits.Left - 56;
    Four := unaligned(PQWord(P + At shr 3)^) shr (At and 7);
    At := 56;
    for I := 0 to 3 do
    begin
      Entry := Table.Entries[(Four shr (At - Log)) and ((1 shl Log) - 1)];
      Output[I] := Entry.Symbol;
      Dec(At, Entry.Bits);
    end;
    Inc(Output, 4);
    Dec(Bits.Left, 56 - At);
  end;
  while Output < Stop do
  begin
    Entry := Table.Entries[Bits.Peek(Log)];
    Dec(Bits.Left, Entry.Bits);
    Output^ := Entry.Symbol;
    Inc(Output);
  end;
  Result := Bits.Left = 0;
end;

function TZstdDecoder.ReadLiterals(var P: PByte; Stop: PByte): Boolean;
var
  Kind, Format, HeaderSize, Shift, I: LongInt;
  Header: QWord;
  Size, Packed_, Part, Sizes: SizeInt;
  Q, QStop, Output: PByte;
begin
  Result := False;
  if P >= Stop then
    Exit;
  Kind := P^ and 3;
  Format := P^ shr 2 and 3;
  if Kind < 2 then
  begin
    { as they are, or one byte many times }
    case Format of
      1:
        HeaderSize := 2;
      3:
        HeaderSize := 3;
    else
      HeaderSize := 1;
    end;
    if Stop - P < HeaderSize then
      Exit;
    Header := unaligned(PQWord(P)^) and ((QWord(1) shl (8 * HeaderSize)) - 1);
    if HeaderSize = 1 then
      Size := Header shr 3
    else
      Size := Header shr 4;
    Inc(P, HeaderSize);
    if Size > FMaxBlock then
      Exit;
    if Kind = 0 then
      Packed_ := Size
    else
      Packed_ := 1;
    if Stop - P < Packed_ then
      Exit;
    if Kind = 0 then
      Move(P^, FLiterals^, Size)
    else
      FillChar(FLiterals^, Size, P^);
    Inc(P, Packed_);
    FLiteralsLength := Size;
    Exit(True);
  end;
  { two sizes: of the literals, and of their codes }
  case Format of
    2:
      Shift := 14;
    3:
      Shift := 18;
  else
    Shift := 10;
  end;
  HeaderSize := (4 + 2 * Shift) div 8;
  if Stop - P < HeaderSize then
    Exit;
  Header := unaligned(PQWord(P)^) and ((QWord(1) shl (8 * HeaderSize)) - 1);
  Size := (Header shr 4) and ((1 shl Shift) - 1);
  Packed_ := Header shr (4 + Shift);
  Inc(P, HeaderSize);
  if (Size > FMaxBlock) or (Stop - P < Packed_) then
    Exit;
  Q := P;
  QStop := P + Packed_;
  P := QStop;
  if Kind = 2 then
  begin
    if not ReadHuffmanTable(Q, QStop, FHuffman) then
      Exit;
    FHasHuffman := True;
  end
  else if not FHasHuffman then
    Exit;
  FLiteralsLength := Size;
  if Format = 0 then
    Exit(DecodeHuffman(FHuffman, Q, QStop - Q, FLiterals, Size));
  { Four rows of codes, which a processor could read at the same time. Before them are the sizes of the first three }
  if (QStop - Q < 6) or (Size < 6) then
    Exit;
  Output := FLiterals;
  Part := (Size + 3) div 4;
  Sizes := 0;
  Header := unaligned(PQWord(Q)^);
  Inc(Q, 6);
  for I := 0 to 3 do
  begin
    if I < 3 then
      Sizes := (Header shr (16 * I)) and $FFFF
    else
    begin
      Sizes := QStop - Q;
      Part := Size - 3 * Part;
    end;
    if (Part < 0) or (QStop - Q < Sizes) or not DecodeHuffman(FHuffman, Q, Sizes, Output, Part) then
      Exit;
    Inc(Q, Sizes);
    Inc(Output, Part);
  end;
  Result := True;
end;

{ --- sequences --- }

{ One of the three tables, in the way that Mode says }
function ReadTable(var P: PByte; Stop: PByte; Mode, MaxLog, MaxSymbol: LongInt; const Defaults: array of SmallInt;
  DefaultLog: LongInt; var Table: TFseTable): Boolean;
var
  Counts: array[0..63] of SmallInt;
  Log, Symbols: LongInt;
begin
  Result := True;
  case Mode of
    0:
      BuildFse(Table, Defaults, Length(Defaults), DefaultLog);
    1:
      begin
        { always the same }
        if (P >= Stop) or (P^ > MaxSymbol) then
          Exit(False);
        Table.Log := 0;
        Table.IsThere := True;
        Table.Entries[0].Symbol := P^;
        Table.Entries[0].Bits := 0;
        Table.Entries[0].NewState := 0;
        Inc(P);
      end;
    2:
      begin
        Result := ReadCounts(P, Stop, MaxLog, MaxSymbol, Counts, Log, Symbols);
        if Result then
          BuildFse(Table, Counts, Symbols, Log);
      end;
  else
    { the one from before }
    Result := Table.IsThere;
  end;
end;

{ Copies within the content. From may overlap To_: a distance of 1 repeats the last byte. It may write up to 16 bytes
  too many }
procedure CopyMatch(To_: PByte; Distance, Len: SizeInt); inline;
var
  From, Stop: PByte;
begin
  From := To_ - Distance;
  Stop := To_ + Len;
  if Distance >= 16 then
    repeat
      unaligned(PQWord(To_)^) := unaligned(PQWord(From)^);
      unaligned(PQWord(To_ + 8)^) := unaligned(PQWord(From + 8)^);
      Inc(To_, 16);
      Inc(From, 16);
    until To_ >= Stop
  else if Distance >= 8 then
    repeat
      unaligned(PQWord(To_)^) := unaligned(PQWord(From)^);
      Inc(To_, 8);
      Inc(From, 8);
    until To_ >= Stop
  else
    repeat
      To_^ := From^;
      Inc(To_);
      Inc(From);
    until To_ >= Stop;
end;

function TZstdDecoder.ReadSequences(P, Stop: PByte): Boolean;
var
  Count, I, Modes, Code, Which: LongInt;
  LL, OF_, ML: PFseEntry;
  Bits: TBackwardBits;
  Literals, Out_, OutStop: PByte;
  LiteralsLeft, Distance, Copied, Taken, Available: SizeInt;
  Value: LongWord;
begin
  Result := False;
  if P >= Stop then
    Exit;
  Count := P^;
  Inc(P);
  if Count = 255 then
  begin
    if Stop - P < 2 then
      Exit;
    Count := P[0] + P[1] shl 8 + $7F00;
    Inc(P, 2);
  end
  else if Count >= 128 then
  begin
    if P >= Stop then
      Exit;
    Count := (Count - 128) shl 8 + P^;
    Inc(P);
  end;
  Literals := FLiterals;
  LiteralsLeft := FLiteralsLength;
  Out_ := FOutput + FOutputAt;
  OutStop := Out_ + FMaxBlock;
  if Count = 0 then
  begin
    if P <> Stop then
      Exit;
  end
  else
  begin
    if P >= Stop then
      Exit;
    Modes := P^;
    Inc(P);
    if Modes and 3 <> 0 then
      Exit;
    if not ReadTable(P, Stop, Modes shr 6, kMaxLiteralLengthLog, High(kLiteralLengthBase), kDefaultLiteralLengths, 6,
      FLiteralLengths) or
      not ReadTable(P, Stop, Modes shr 4 and 3, kMaxOffsetLog, kMaxOffsetCode, kDefaultOffsets, 5, FOffsets) or
      not ReadTable(P, Stop, Modes shr 2 and 3, kMaxMatchLengthLog, High(kMatchLengthBase), kDefaultMatchLengths, 6,
      FMatchLengths) then
      Exit;
    if not Bits.Start(P, Stop - P) then
      Exit;
    LL := @FLiteralLengths.Entries[Bits.Read(FLiteralLengths.Log)];
    OF_ := @FOffsets.Entries[Bits.Read(FOffsets.Log)];
    ML := @FMatchLengths.Entries[Bits.Read(FMatchLengths.Log)];
    { how much of the content can still be copied from }
    Available := FOutputAt;
    for I := 1 to Count do
    begin
      Code := OF_.Symbol;
      Value := LongWord(1) shl Code + Bits.Read(Code);
      Copied := kMatchLengthBase[ML.Symbol] + Bits.Read(kMatchLengthBits[ML.Symbol]);
      Taken := kLiteralLengthBase[LL.Symbol] + Bits.Read(kLiteralLengthBits[LL.Symbol]);
      if Bits.Left < 0 then
        Exit;
      if Value > 3 then
      begin
        Distance := SizeInt(Value) - 3;
        FRep[2] := FRep[1];
        FRep[1] := FRep[0];
        FRep[0] := Distance;
      end
      else
      begin
        { One of the last three. Without literals in between the last one would only make that copy longer, so then
          the numbers mean the next ones, and 3 the last less 1 }
        Which := LongInt(Value) - 1;
        if Taken = 0 then
          Inc(Which);
        if Which = 3 then
          Distance := FRep[0] - 1
        else
          Distance := FRep[Which];
        if Distance = 0 then
          Exit;
        if Which > 1 then
          FRep[2] := FRep[1];
        if Which > 0 then
          FRep[1] := FRep[0];
        FRep[0] := Distance;
      end;
      if I < Count then
      begin
        LL := @FLiteralLengths.Entries[LL.NewState + Bits.Read(LL.Bits)];
        ML := @FMatchLengths.Entries[ML.NewState + Bits.Read(ML.Bits)];
        OF_ := @FOffsets.Entries[OF_.NewState + Bits.Read(OF_.Bits)];
      end;
      if (Taken > LiteralsLeft) or (OutStop - Out_ < Taken + Copied) then
        Exit;
      if Taken > 0 then
      begin
        if Taken <= 16 then
        begin
          { there is room behind both }
          unaligned(PQWord(Out_)^) := unaligned(PQWord(Literals)^);
          unaligned(PQWord(Out_ + 8)^) := unaligned(PQWord(Literals + 8)^);
        end
        else
          Move(Literals^, Out_^, Taken);
        Inc(Literals, Taken);
        Dec(LiteralsLeft, Taken);
        Inc(Out_, Taken);
        Inc(Available, Taken);
      end;
      if (Distance > Available) or (Distance > FWindow) and (FMade + QWord(Out_ - FOutput - FOutputAt) > QWord(FWindow))
        then
        Exit;
      CopyMatch(Out_, Distance, Copied);
      Inc(Out_, Copied);
      Inc(Available, Copied);
    end;
    if Bits.Left <> 0 then
      Exit;
  end;
  { the literals that are left are the end of the block }
  if OutStop - Out_ < LiteralsLeft then
    Exit;
  Move(Literals^, Out_^, LiteralsLeft);
  Inc(Out_, LiteralsLeft);
  FBlockSize := Out_ - (FOutput + FOutputAt);
  Result := True;
end;

{ --- frames and blocks --- }

destructor TZstdDecoder.Destroy;
begin
  FreeMem(FInput);
  FreeMem(FOutput);
  FreeMem(FLiterals);
  inherited;
end;

{ Room for Len more bytes. What is further back than the window is forgotten }
procedure TZstdDecoder.MakeRoom(Len: SizeInt);
var
  Wanted, Kept: SizeInt;
begin
  if FOutputAt + Len <= FOutputCapacity then
    Exit;
  { grows to twice the window, so that the window is moved seldom }
  Wanted := FOutputCapacity * 2;
  if Wanted < 4 * kMaxBlockSize then
    Wanted := 4 * kMaxBlockSize;
  if Wanted > FWindow * 2 + 4 * kMaxBlockSize then
    Wanted := FWindow * 2 + 4 * kMaxBlockSize;
  if Wanted > FOutputCapacity then
  begin
    ReallocMem(FOutput, Wanted + kSlack);
    FOutputCapacity := Wanted;
  end;
  if FOutputAt + Len <= FOutputCapacity then
    Exit;
  Kept := FWindow;
  if Kept > FOutputAt then
    Kept := FOutputAt;
  Move(FOutput[FOutputAt - Kept], FOutput^, Kept);
  FOutputAt := Kept;
end;

{ what is said about a frame at its beginning. False if there is not enough of it, or with an error }
function TZstdDecoder.ReadHeader: Boolean;
const
  kDictionarySizes: array[0..3] of LongInt = (0, 1, 2, 4);
  kContentSizes: array[0..3] of LongInt = (0, 2, 4, 8);
var
  P: PByte;
  Flags, Size, DictionarySize, ContentSize, Log: LongInt;
  Window: QWord;
  IsSingle: Boolean;
begin
  Result := False;
  P := FInput + FInputAt;
  if FInputLength - FInputAt < 1 then
    Exit;
  Flags := P^;
  { the whole content is the window }
  IsSingle := Flags and $20 <> 0;
  DictionarySize := kDictionarySizes[Flags and 3];
  ContentSize := kContentSizes[Flags shr 6];
  if IsSingle and (ContentSize = 0) then
    ContentSize := 1;
  Size := 1 + DictionarySize + ContentSize;
  if not IsSingle then
    Inc(Size);
  if FInputLength - FInputAt < Size then
    Exit;
  if Flags and 8 <> 0 then
  begin
    FError := TZstdError.kDamaged;
    Exit;
  end;
  Inc(P);
  Window := 0;
  if not IsSingle then
  begin
    Log := 10 + P^ shr 3;
    Window := QWord(1) shl Log;
    Inc(Window, Window shr 3 * QWord(P^ and 7));
    Inc(P);
  end;
  if (DictionarySize > 0) and (unaligned(PQWord(P)^) and ((QWord(1) shl (8 * DictionarySize)) - 1) <> 0) then
  begin
    FError := TZstdError.kDictionaryWanted;
    Exit;
  end;
  Inc(P, DictionarySize);
  FHasContentSize := ContentSize > 0;
  FContentSize := 0;
  case ContentSize of
    1:
      FContentSize := P^;
    2:
      FContentSize := unaligned(PWord(P)^) + 256;
    4:
      FContentSize := unaligned(PLongWord(P)^);
    8:
      FContentSize := unaligned(PQWord(P)^);
  end;
  if IsSingle then
    Window := FContentSize;
  if Window > QWord(1) shl kZstdMaxWindowLog then
  begin
    FError := TZstdError.kWindowTooLarge;
    Exit;
  end;
  FWindow := Window;
  { a block may not be longer than the window }
  FMaxBlock := kMaxBlockSize;
  if FWindow < FMaxBlock then
    FMaxBlock := FWindow;
  FHasChecksum := Flags and 4 <> 0;
  FHash.Reset;
  FMade := 0;
  FRep[0] := 1;
  FRep[1] := 4;
  FRep[2] := 8;
  FHasHuffman := False;
  FLiteralLengths.IsThere := False;
  FOffsets.IsThere := False;
  FMatchLengths.IsThere := False;
  FOutputAt := 0;
  if FLiterals = nil then
    FLiterals := GetMem(kMaxBlockSize + kSlack);
  Inc(FInputAt, Size);
  Result := True;
end;

{ Unpacks one. Its content is then at FOutput + FOutputAt, FBlockSize bytes }
function TZstdDecoder.Block(P: PByte; Len: SizeInt): Boolean;
var
  Stop: PByte;
begin
  MakeRoom(FMaxBlock);
  Stop := P + Len;
  case FBlockType of
    0:
      begin
        Move(P^, FOutput[FOutputAt], FBlockSize);
        Result := True;
      end;
    1:
      begin
        FillChar(FOutput[FOutputAt], FBlockSize, P^);
        Result := True;
      end;
  else
    Result := ReadLiterals(P, Stop) and ReadSequences(P, Stop);
  end;
end;

function TZstdDecoder.Write(P: PByte; Len: SizeInt; var Output: RawByteString): Boolean;
var
  Left, Old, Size: SizeInt;
  Header: LongWord;
begin
  if FError <> TZstdError.kNone then
    Exit(False);
  { what is left goes to the front, and the new bytes behind it }
  Left := FInputLength - FInputAt;
  if (FInputAt > 0) and (Left > 0) then
    Move(FInput[FInputAt], FInput^, Left);
  FInputAt := 0;
  FInputLength := Left + Len;
  if FInputLength + 8 > FInputCapacity then
  begin
    FInputCapacity := (FInputLength + 8) * 2;
    ReallocMem(FInput, FInputCapacity);
  end;
  if Len > 0 then
    Move(P^, FInput[Left], Len);
  FillChar(FInput[FInputLength], 8, 0);

  Result := False;
  repeat
    P := FInput + FInputAt;
    Left := FInputLength - FInputAt;
    case FPart of
      TPart.kMagic:
        begin
          if Left < 4 then
            Break;
          Header := unaligned(PLongWord(P)^);
          if Header = kMagic then
          begin
            FPart := TPart.kHeader;
            Inc(FInputAt, 4);
          end
          else if Header and $FFFFFFF0 = kSkippableMagic then
          begin
            if Left < 8 then
              Break;
            FToSkip := unaligned(PLongWord(P + 4)^);
            Inc(FInputAt, 8);
            FPart := TPart.kSkip;
          end
          else
            FError := TZstdError.kDamaged;
        end;
      TPart.kHeader:
        if ReadHeader then
          FPart := TPart.kBlockHeader
        else if FError = TZstdError.kNone then
          Break;
      TPart.kSkip:
        begin
          if QWord(Left) < FToSkip then
          begin
            Dec(FToSkip, Left);
            FInputAt := FInputLength;
            Break;
          end;
          Inc(FInputAt, FToSkip);
          FPart := TPart.kMagic;
        end;
      TPart.kBlockHeader:
        begin
          if Left < 3 then
            Break;
          Header := unaligned(PLongWord(P)^) and $FFFFFF;
          Inc(FInputAt, 3);
          FIsLast := Header and 1 <> 0;
          FBlockType := Header shr 1 and 3;
          FBlockSize := Header shr 3;
          if (FBlockType = 3) or (FBlockSize > FMaxBlock) then
            FError := TZstdError.kDamaged;
          FPart := TPart.kBlock;
        end;
      TPart.kBlock:
        begin
          Size := FBlockSize;
          if FBlockType = 1 then
            Size := 1;
          if Left < Size then
            Break;
          if not Block(P, Size) or
            FHasContentSize and (FMade + QWord(FBlockSize) > FContentSize) then
          begin
            FError := TZstdError.kDamaged;
            Exit;
          end;
          Inc(FInputAt, Size);
          if FBlockSize > 0 then
          begin
            Old := Length(Output);
            SetLength(Output, Old + FBlockSize);
            Move(FOutput[FOutputAt], Output[Old + 1], FBlockSize);
            if FHasChecksum then
              FHash.Update(FOutput + FOutputAt, FBlockSize);
            Inc(FOutputAt, FBlockSize);
            Inc(FMade, FBlockSize);
          end;
          FPart := TPart.kBlockHeader;
          if FIsLast then
          begin
            if FHasContentSize and (FMade <> FContentSize) then
              FError := TZstdError.kDamaged;
            if FHasChecksum then
              FPart := TPart.kChecksum
            else
              FPart := TPart.kMagic;
          end;
        end;
      TPart.kChecksum:
        begin
          if Left < 4 then
            Break;
          if unaligned(PLongWord(P)^) <> LongWord(FHash.Digest and $FFFFFFFF) then
            FError := TZstdError.kDamaged;
          Inc(FInputAt, 4);
          FPart := TPart.kMagic;
        end;
    end;
  until FError <> TZstdError.kNone;
  Result := FError = TZstdError.kNone;
end;

function TZstdDecoder.IsAtEnd: Boolean;
begin
  Result := (FError = TZstdError.kNone) and (FPart = TPart.kMagic) and (FInputAt = FInputLength);
end;

function ZstdDecompress(const Input: RawByteString; out Output: RawByteString): Boolean;
var
  Decoder: TZstdDecoder;
begin
  Output := '';
  Decoder := TZstdDecoder.Create;
  Result := Decoder.Write(PByte(PAnsiChar(Input)), Length(Input), Output) and Decoder.IsAtEnd;
  Decoder.Free;
end;

end.
