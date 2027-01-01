{ net.hpack - headers made short, as HTTP/2 sends them (RFC 7541). Both sides keep the
  same table of headers that have been there before, and send only a number for those;
  what is new is written with short codes for the letters that are common.
  Ported from quiche/http2/hpack/hpack_encoder.cc, hpack_header_table.cc, decoder/ and
  huffman/ in QUICHE 997d6543, which Chromium 150.0.7871.323 has. Copyright 2014-2023
  The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see LICENSE.

  What is different here: a block is decoded as a whole when all of it has come, and not
  piece by piece. }
unit net.hpack;

{$mode delphi}{$H+}{$pointermath on}

interface

uses net.http_util;

const
  { how large the table is that both sides have at first, and may count on }
  kDefaultHeaderTableSizeSetting = 4096;

type
  { Headers of before. The newest has the number 62, behind those that everybody knows. }
  THpackTable = record
  private
    { the newest is the last }
    FEntries: TNameValues;
    FFirst, FCount: LongInt;
    FSize, FMaxSize: SizeInt;
    procedure Evict(Size: SizeInt);
  public
    procedure Init(MaxSize: SizeInt);
    procedure SetMaxSize(MaxSize: SizeInt);
    procedure Insert(const Name, Value: RawByteString);
    function Get(Index: LongInt; out Name, Value: RawByteString): Boolean;
    { the number of the entry; or if there is none, one with the same name in NameIndex }
    function Find(const Name, Value: RawByteString; out NameIndex: LongInt): LongInt;
    property MaxSize: SizeInt read FMaxSize;
    property Size: SizeInt read FSize;
    property Count: LongInt read FCount;
  end;

  THpackDecoder = record
  private
    FTable: THpackTable;
    { what we have allowed }
    FLimit: SizeInt;
    { the table was made smaller by us, and the other side must say that it knows }
    FMustUpdate: Boolean;
  public
    procedure Init;
    { we have said how large the table may be, and the other side knows }
    procedure ApplyHeaderTableSizeSetting(Size: SizeInt);
    { False if it is not right: then the tables of both sides do not agree any more, and
      the connection is of no use }
    function Decode(const Block: RawByteString; out Headers: TNameValues): Boolean;
    property Table: THpackTable read FTable;
  end;

  THpackEncoder = record
  private
    FTable: THpackTable;
    { the smallest size since the last block, and whether it must be told }
    FMinSize: SizeInt;
    FTellSize: Boolean;
  public
    { for tests: letters are written as they are }
    PlainText: Boolean;
    procedure Init;
    procedure ApplyHeaderTableSizeSetting(Size: SizeInt);
    function Encode(const Headers: TNameValues): RawByteString;
  end;

function HuffmanEncode(const S: RawByteString): RawByteString;
function HuffmanDecode(P: PByte; Len: SizeInt; out S: RawByteString): Boolean;

implementation

{$I net.hpack_tables.inc}

const
  kStaticCount = 61;
  { what an entry counts for besides its letters }
  kEntrySizeOverhead = 32;
  { larger than this ours is never }
  kMaxEncoderTableSize = 65536;
  kLongestCode = 30;

var
  { For every length: the codes of this length, written at the left of 32 bits, are
    below the limit; and the first of them, and where its letter stands in the list of
    letters in the order of their codes. }
  Limits: array[0..kLongestCode] of QWord;
  FirstCodes, FirstSymbols: array[0..kLongestCode] of LongWord;
  Symbols: array[0..256] of Word;

procedure MakeHuffman;
var Len, I, N: LongInt;
begin
  N := 0;
  Limits[0] := 0;
  for Len := 1 to kLongestCode do
  begin
    Limits[Len] := Limits[Len - 1];
    FirstCodes[Len] := 0;
    FirstSymbols[Len] := N;
    { the letters of one length have codes in their own order }
    for I := 0 to 256 do
      if kHuffmanLengths[I] = Len then
      begin
        if FirstSymbols[Len] = LongWord(N) then FirstCodes[Len] := kHuffmanCodes[I];
        Symbols[N] := I;
        Inc(N);
        Limits[Len] := QWord(kHuffmanCodes[I] + 1) shl (32 - Len);
      end;
  end;
end;

function HuffmanEncode(const S: RawByteString): RawByteString;
var
  I, At: SizeInt;
  Bits: QWord;
  Count, C: LongInt;
begin
  Count := 0;
  for I := 1 to Length(S) do Inc(Count, kHuffmanLengths[Ord(S[I])]);
  SetLength(Result, (Count + 7) div 8);
  Bits := 0;
  Count := 0;
  At := 1;
  for I := 1 to Length(S) do
  begin
    C := Ord(S[I]);
    Bits := Bits shl kHuffmanLengths[C] or kHuffmanCodes[C];
    Inc(Count, kHuffmanLengths[C]);
    while Count >= 8 do
    begin
      Dec(Count, 8);
      Result[At] := AnsiChar(Bits shr Count and $FF);
      Inc(At);
    end;
  end;
  { the rest is filled with the beginning of the code for the end, which is all ones }
  if Count > 0 then Result[At] := AnsiChar((Bits shl (8 - Count) or ($FF shr Count)) and $FF);
end;

function HuffmanDecode(P: PByte; Len: SizeInt; out S: RawByteString): Boolean;
var
  Bits: QWord;
  Count, L: LongInt;
  Code: LongWord;
  N: SizeInt;
  Symbol: Word;
begin
  { the shortest code has 5 bits }
  SetLength(S, Len * 8 div 5);
  N := 0;
  Bits := 0;
  Count := 0;
  repeat
    while (Count <= 32) and (Len > 0) do
    begin
      Bits := Bits shl 8 or P^;
      Inc(P);
      Dec(Len);
      Inc(Count, 8);
    end;
    if Count >= 32 then Code := Bits shr (Count - 32) and $FFFFFFFF
    { behind the end there are ones, which no letter has }
    else Code := (Bits shl (32 - Count) or (QWord(1) shl (32 - Count) - 1)) and $FFFFFFFF;
    L := 5;
    while (L <= kLongestCode) and (Code >= Limits[L]) do Inc(L);
    if (L > kLongestCode) or (L > Count) then Break;
    Symbol := Symbols[FirstSymbols[L] + (Code shr (32 - L) - FirstCodes[L])];
    if Symbol = 256 then Exit(False);
    Inc(N);
    S[N] := AnsiChar(Symbol);
    Dec(Count, L);
    Bits := Bits and (QWord(1) shl Count - 1);
  until False;
  SetLength(S, N);
  { less than a byte may be left, and only ones }
  Result := (Count < 8) and (Bits = QWord(1) shl Count - 1);
end;

{ ---- THpackTable ---- }

procedure THpackTable.Init(MaxSize: SizeInt);
begin
  FEntries := nil;
  FFirst := 0;
  FCount := 0;
  FSize := 0;
  FMaxSize := MaxSize;
end;

function EntrySize(const Entry: TNameValue): SizeInt;
begin
  Result := Length(Entry.Name) + Length(Entry.Value) + kEntrySizeOverhead;
end;

{ takes away the oldest until there is only so much }
procedure THpackTable.Evict(Size: SizeInt);
begin
  while (FCount > 0) and (FSize > Size) do
  begin
    Dec(FSize, EntrySize(FEntries[FFirst]));
    FEntries[FFirst].Name := '';
    FEntries[FFirst].Value := '';
    Inc(FFirst);
    Dec(FCount);
  end;
end;

procedure THpackTable.SetMaxSize(MaxSize: SizeInt);
begin
  FMaxSize := MaxSize;
  Evict(MaxSize);
end;

procedure THpackTable.Insert(const Name, Value: RawByteString);
var
  Entry: TNameValue;
  I: LongInt;
begin
  Entry.Name := Name;
  Entry.Value := Value;
  { one that is too large empties the table, and is not in it either }
  Evict(FMaxSize - EntrySize(Entry));
  if EntrySize(Entry) > FMaxSize then Exit;
  if FFirst + FCount = Length(FEntries) then
    if FFirst > FCount then
    begin
      { there is room at the beginning }
      for I := 0 to FCount - 1 do FEntries[I] := FEntries[FFirst + I];
      FFirst := 0;
    end
    else SetLength(FEntries, 2 * Length(FEntries) + 16);
  FEntries[FFirst + FCount] := Entry;
  Inc(FCount);
  Inc(FSize, EntrySize(Entry));
end;

function THpackTable.Get(Index: LongInt; out Name, Value: RawByteString): Boolean;
begin
  Result := (Index >= 1) and (Index <= kStaticCount + FCount);
  if not Result then Exit;
  if Index <= kStaticCount then
  begin
    Name := kStaticTable[Index, 0];
    Value := kStaticTable[Index, 1];
  end
  else
  begin
    Index := FFirst + FCount - (Index - kStaticCount);
    Name := FEntries[Index].Name;
    Value := FEntries[Index].Value;
  end;
end;

function THpackTable.Find(const Name, Value: RawByteString; out NameIndex: LongInt): LongInt;
var I: LongInt;
begin
  NameIndex := 0;
  for I := 1 to kStaticCount do
    if kStaticTable[I, 0] = Name then
    begin
      if NameIndex = 0 then NameIndex := I;
      if kStaticTable[I, 1] = Value then Exit(I);
    end;
  for I := FFirst + FCount - 1 downto FFirst do
    if FEntries[I].Name = Name then
    begin
      Result := kStaticCount + FFirst + FCount - I;
      if FEntries[I].Value = Value then Exit;
      if NameIndex = 0 then NameIndex := Result;
    end;
  Result := 0;
end;

{ ---- THpackDecoder ---- }

procedure THpackDecoder.Init;
begin
  FTable.Init(kDefaultHeaderTableSizeSetting);
  FLimit := kDefaultHeaderTableSizeSetting;
  FMustUpdate := False;
end;

procedure THpackDecoder.ApplyHeaderTableSizeSetting(Size: SizeInt);
begin
  FLimit := Size;
  FMustUpdate := Size < FTable.MaxSize;
end;

function THpackDecoder.Decode(const Block: RawByteString; out Headers: TNameValues): Boolean;
var
  P, Finish: PByte;
  N: LongInt;

  { A number that begins in the last Bits bits of a byte. If they are all ones there is
    more of it in the next bytes, 7 bits in each. }
  function ReadVarint(Bits: LongInt; out Value: LongWord): Boolean;
  var
    Shift: LongInt;
    Sum: QWord;
    B: Byte;
  begin
    Sum := P^ and (1 shl Bits - 1);
    Inc(P);
    if Sum = QWord(1) shl Bits - 1 then
    begin
      Shift := 0;
      repeat
        if (P >= Finish) or (Shift > 28) then Exit(False);
        B := P^;
        Inc(P);
        Inc(Sum, QWord(B and $7F) shl Shift);
        Inc(Shift, 7);
      until B < $80;
    end;
    Result := Sum <= High(LongInt);
    if Result then Value := Sum;
  end;

  function ReadString(out S: RawByteString): Boolean;
  var
    Huffman: Boolean;
    Len: LongWord;
  begin
    if P >= Finish then Exit(False);
    Huffman := P^ and $80 <> 0;
    if not ReadVarint(7, Len) or (Len > Finish - P) then Exit(False);
    if Huffman then Result := HuffmanDecode(P, Len, S)
    else
    begin
      SetString(S, PAnsiChar(P), Len);
      Result := True;
    end;
    Inc(P, Len);
  end;

  procedure Add(const Name, Value: RawByteString);
  begin
    if N = Length(Headers) then SetLength(Headers, 2 * N + 16);
    Headers[N].Name := Name;
    Headers[N].Value := Value;
    Inc(N);
  end;

var
  Index: LongWord;
  Name, Value: RawByteString;
  Indexed: Boolean;
begin
  Headers := nil;
  N := 0;
  P := PByte(PAnsiChar(Block));
  Finish := P + Length(Block);
  Result := False;
  while P < Finish do
  begin
    if P^ and $E0 = $20 then
    begin
      { another size of the table; only at the beginning }
      if (N > 0) or not ReadVarint(5, Index) or (Index > FLimit) then Exit;
      FTable.SetMaxSize(Index);
      FMustUpdate := False;
      Continue;
    end;
    if FMustUpdate then Exit;
    if P^ and $80 <> 0 then
    begin
      { all of it is in the table }
      if not ReadVarint(7, Index) or not FTable.Get(Index, Name, Value) then Exit;
      Add(Name, Value);
      Continue;
    end;
    Indexed := P^ and $40 <> 0;
    if not ReadVarint(4 + 2 * Ord(Indexed), Index) then Exit;
    if Index = 0 then
    begin
      if not ReadString(Name) then Exit;
    end
    else if not FTable.Get(Index, Name, Value) then Exit;
    if not ReadString(Value) then Exit;
    Add(Name, Value);
    if Indexed then FTable.Insert(Name, Value);
  end;
  SetLength(Headers, N);
  Result := not FMustUpdate;
end;

{ ---- THpackEncoder ---- }

procedure THpackEncoder.Init;
begin
  FTable.Init(kDefaultHeaderTableSizeSetting);
  FTellSize := False;
  PlainText := False;
end;

procedure THpackEncoder.ApplyHeaderTableSizeSetting(Size: SizeInt);
begin
  if Size > kMaxEncoderTableSize then Size := kMaxEncoderTableSize;
  if Size = FTable.MaxSize then Exit;
  if not FTellSize or (Size < FMinSize) then FMinSize := Size;
  FTellSize := True;
  FTable.SetMaxSize(Size);
end;

function THpackEncoder.Encode(const Headers: TNameValues): RawByteString;

  procedure AddVarint(First: Byte; Bits: LongInt; Value: LongWord);
  var Max: LongWord;
  begin
    Max := 1 shl Bits - 1;
    if Value < Max then
    begin
      Result := Result + AnsiChar(First or Value);
      Exit;
    end;
    Result := Result + AnsiChar(First or Max);
    Dec(Value, Max);
    while Value >= $80 do
    begin
      Result := Result + AnsiChar(Value and $7F or $80);
      Value := Value shr 7;
    end;
    Result := Result + AnsiChar(Value);
  end;

  procedure AddString(const S: RawByteString);
  var Short: RawByteString;
  begin
    if not PlainText then
    begin
      Short := HuffmanEncode(S);
      if Length(Short) < Length(S) then
      begin
        AddVarint($80, 7, Length(Short));
        Result := Result + Short;
        Exit;
      end;
    end;
    AddVarint(0, 7, Length(S));
    Result := Result + S;
  end;

  procedure AddHeader(const Name, Value: RawByteString);
  var
    Index, NameIndex: LongInt;
    Keep: Boolean;
  begin
    Index := FTable.Find(Name, Value, NameIndex);
    if Index > 0 then
    begin
      AddVarint($80, 7, Index);
      Exit;
    end;
    { the address of a page will hardly come again, but all else will }
    Keep := (Name <> '') and ((Name[1] <> ':') or (Name = ':authority'));
    if Keep then AddVarint($40, 6, NameIndex) else AddVarint(0, 4, NameIndex);
    if NameIndex = 0 then AddString(Name);
    AddString(Value);
    if Keep then FTable.Insert(Name, Value);
  end;

  { one by one, since mostly only some of them change }
  procedure AddCookies(const Value: RawByteString);
  var At, Semicolon: SizeInt;
  begin
    At := 1;
    repeat
      Semicolon := Pos(RawByteString(';'), Value, At);
      if Semicolon = 0 then Break;
      AddHeader('cookie', Copy(Value, At, Semicolon - At));
      At := Semicolon + 1;
      if (At <= Length(Value)) and (Value[At] = ' ') then Inc(At);
    until False;
    AddHeader('cookie', Copy(Value, At, MaxInt));
  end;

var I: SizeInt;
begin
  Result := '';
  if FTellSize then
  begin
    if FMinSize < FTable.MaxSize then AddVarint($20, 5, FMinSize);
    AddVarint($20, 5, FTable.MaxSize);
    FTellSize := False;
  end;
  for I := 0 to High(Headers) do
    if Headers[I].Name = 'cookie' then AddCookies(TrimLWS(Headers[I].Value))
    else AddHeader(Headers[I].Name, Headers[I].Value);
end;

initialization
  MakeHuffman;
end.
