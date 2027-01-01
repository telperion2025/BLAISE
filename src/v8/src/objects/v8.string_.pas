{ v8.string_ - strings. After Chromium 150's v8/src/objects/string.*, string-table.*, string-comparator.* and
  v8/src/strings/string-builder.*, string-search.h. Copyright 2012 the V8 project authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: the hash is another one. A TStringBuilder writes into a string that is too long at first and
  is made shorter in the end, as a cell of the heap may have a rest. }
unit v8.string_;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { shorter ones are written out }
  kMinimumConsLength = 13;
  { a long part of a string only points into it }
  kMinimumSliceLength = 13;
  { a TStringBuilder does not copy these }
  kLongString = 1 shl 16;

type
  { the characters of a string in one piece. They stay as long as it does }
  TChars = record
    Length: LongInt;
    IsOneByte: Boolean;
    case LongInt of
      0: (One: PByte);
      1: (Two: PWideChar);
  end;

  { None of it needs to be freed }
  TStringBuilder = record
    { what is before Buffer, after long strings were added }
    Head: TTagged;
    { the characters so far. The heap string itself is written to }
    Buffer: TTagged;
    { how many characters are in Buffer, and how many fit }
    Used, Capacity: LongInt;
    IsOneByte: Boolean;
    { begins a new one. Every use needs this first }
    procedure Init(ExpectedLength: LongInt = 32);
    procedure AddChar(C: Word); inline;
    procedure AddCodePoint(C: LongWord);
    procedure AddString(V: TTagged);
    { the characters from First up to but without Last }
    procedure AddPart(V: TTagged; First, Last: LongInt);
    procedure AddChars(const C: TChars; First, Last: LongInt);
    { with nothing but ASCII }
    procedure AddAscii(Text: PAnsiChar);
    { the string. Nothing may be added after this }
    function Finish: TTagged;
    { of characters so far }
    function Count: LongInt;
  private
    { makes room for so many more, and gets wider if they do not fit into a byte }
    procedure Grow(Needed: LongInt; OneByte: Boolean);
  end;

var
  { of characters below 256 }
  SingleCharacters: array[0..255] of TTagged;

{ the caller writes the characters to P before anything else is allocated }
function AllocateOneByte(Length: LongInt; out P: PByte): TTagged;
function AllocateTwoByte(Length: LongInt; out P: PWideChar): TTagged;
{ a copy of the characters }
function NewOneByteString(P: PByte; Length: LongInt): TTagged;
{ one with bytes if all fit }
function NewTwoByteString(P: PWideChar; Length: LongInt): TTagged;
{ of characters below 256 }
function AsciiString(S: PAnsiChar): TTagged;
function StringFromUnicode(const S: UnicodeString): TTagged;
function StringFromUtf8(const S: RawByteString): TTagged;
function StringFromCharCode(C: LongWord): TTagged; inline;
function StringFromCodePoint(C: LongWord): TTagged;

function ToUnicodeString(V: TTagged): UnicodeString;
{ surrogates that are alone become U+FFFD }
function ToUtf8(V: TTagged): RawByteString;

{ the one string with these characters whose address is compared }
function Internalize(V: TTagged): TTagged;
function InternalizeAscii(S: PAnsiChar): TTagged;
function InternalizeTwoByte(P: PWideChar; Length: LongInt): TTagged;
{ 0 if there is none }
function FindInternalized(V: TTagged): TTagged;

{ it becomes one piece if it is not }
function Chars(V: TTagged): TChars;
{ one unit of 16 bits }
function CharAt(const C: TChars; Index: LongInt): LongWord; inline;
function CharCodeAt(V: TTagged; Index: LongInt): LongWord;
{ both halves of a pair of surrogates }
function CodePointAt(const C: TChars; Index: LongInt): LongWord;
{ throws if it becomes too long }
function Concat(A, B: TTagged): TTagged;
{ the characters from First up to but without Last }
function SubString(V: TTagged; First, Last: LongInt): TTagged;
{ whether they have the same characters }
function StringEquals(A, B: TTagged): Boolean;
{ less than 0 if A comes first, more than 0 if B does }
function CompareStrings(A, B: TTagged): LongInt;
function CharsEqual(const A: TChars; FirstA: LongInt; const B: TChars; FirstB, Count: LongInt): Boolean;
{ -1 if it is not there }
function FindString(const Text, Pattern: TChars; Start: LongInt): LongInt;
{ from Start on towards the front }
function FindLastString(const Text, Pattern: TChars; Start: LongInt): LongInt;

{ the word with the hash of a string or a symbol }
function HashOf(V: TTagged): LongWord; inline;
{ a number below 4294967295 written as scripts write it }
function AsArrayIndex(V: TTagged; out Index: LongWord): Boolean;
{ the same up to 2 ** 53 - 1 }
function AsIntegerIndex(V: TTagged; out Index: Double): Boolean;

implementation

uses
  v8.roots, v8.heap, v8.isolate, v8.message_template;

const
  { a small number, so that nobody takes it for a string }
  kDeletedEntry = 2;

var
  { internalized strings. They go if nobody has them }
  Table: PLongWord;
  TableCapacity, TableCount: LongInt;

{ the type with two bytes always follows the one with one byte }
function MapFor(InstanceType: TInstanceType; IsOneByte: Boolean): TTagged; inline;
begin
  Result := Maps[TInstanceType(Ord(InstanceType) + Ord(not IsOneByte))];
end;

function IsOneByteType(InstanceType: TInstanceType): Boolean; inline;
begin
  Result := Ord(InstanceType) and 1 = 0;
end;

procedure CheckLength(Length: Int64); inline;
begin
  { a longer one is a RangeError in a script }
  if Length > kMaxStringLength then
    ThrowRangeError(TMessageTemplate.kInvalidStringLength);
end;

function AllocateOneByte(Length: LongInt; out P: PByte): TTagged;
begin
  CheckLength(Length);
  { it may have to become a THIN_ONE_BYTE_STRING }
  Result := AllocateRaw(Maps[TInstanceType.SEQ_ONE_BYTE_STRING], kStringHeaderSize + PtrUInt(Length));
  PString(At(Result)).Length := Length;
  P := @POneByteString(At(Result)).Chars[0];
end;

function AllocateTwoByte(Length: LongInt; out P: PWideChar): TTagged;
begin
  CheckLength(Length);
  Result := AllocateRaw(Maps[TInstanceType.SEQ_TWO_BYTE_STRING], kStringHeaderSize + PtrUInt(Length) * 2);
  PString(At(Result)).Length := Length;
  P := @PTwoByteString(At(Result)).Chars[0];
end;

function NewOneByteString(P: PByte; Length: LongInt): TTagged;
var
  Q: PByte;
begin
  { the empty string and single characters exist only once }
  if Length <= 1 then
  begin
    if Length <= 0 then
      Exit(EmptyString);
    Exit(SingleCharacters[P^]);
  end;
  Result := AllocateOneByte(Length, Q);
  Move(P^, Q^, Length);
end;

{ whether every character is below 256 }
function AllOneByte(P: PWideChar; Length: LongInt): Boolean;
var
  I: LongInt;
begin
  I := 0;
  while I + 4 <= Length do
  begin
    { four characters at once: none may have a bit in its upper byte }
    if PQWord(P + I)^ and QWord($FF00FF00FF00FF00) <> 0 then
      Exit(False);
    Inc(I, 4);
  end;
  while I < Length do
  begin
    if Ord(P[I]) > 255 then
      Exit(False);
    Inc(I);
  end;
  Result := True;
end;

procedure Narrow(P: PWideChar; Q: PByte; Count: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    Q[I] := Byte(Ord(P[I]));
end;

procedure Widen(P: PByte; Q: PWideChar; Count: LongInt);
var
  I: LongInt;
begin
  for I := 0 to Count - 1 do
    Q[I] := WideChar(P[I]);
end;

function NewTwoByteString(P: PWideChar; Length: LongInt): TTagged;
var
  Q: PByte;
  R: PWideChar;
begin
  if Length <= 0 then
    Exit(EmptyString);
  { bytes take half of the room, so they are used whenever it is possible }
  if AllOneByte(P, Length) then
  begin
    if Length = 1 then
      Exit(SingleCharacters[Ord(P^)]);
    Result := AllocateOneByte(Length, Q);
    Narrow(P, Q, Length);
  end
  else
  begin
    Result := AllocateTwoByte(Length, R);
    Move(P^, R^, Length * 2);
  end;
end;

function AsciiString(S: PAnsiChar): TTagged;
begin
  Result := NewOneByteString(PByte(S), StrLen(S));
end;

function StringFromUnicode(const S: UnicodeString): TTagged;
begin
  Result := NewTwoByteString(PWideChar(S), Length(S));
end;

function StringFromUtf8(const S: RawByteString): TTagged;
begin
  Result := StringFromUnicode(UTF8Decode(S));
end;

function StringFromCharCode(C: LongWord): TTagged;
var
  P: PWideChar;
begin
  if C < 256 then
    Exit(SingleCharacters[C]);
  Result := AllocateTwoByte(1, P);
  P^ := WideChar(C);
end;

function StringFromCodePoint(C: LongWord): TTagged;
var
  P: PWideChar;
begin
  { the common case needs one unit }
  if C < $10000 then
    Exit(StringFromCharCode(C));
  Result := AllocateTwoByte(2, P);
  { a pair of surrogates. $D7C0 is $D800 without the $10000 that is taken off }
  P[0] := WideChar($D7C0 + C shr 10);
  P[1] := WideChar($DC00 + C and $3FF);
end;

{ --- characters --- }

{ writes V to P, which has characters of one byte or two }
procedure WriteTo(V: TTagged; P: Pointer; IsOneByte: Boolean; First, Last: LongInt);
var
  S: PString;
  Kind: TInstanceType;
  Border: LongInt;

  { converts between one byte and two if it has to }
  procedure Copy(Source: Pointer; SourceIsOneByte: Boolean);
  begin
    if SourceIsOneByte then
    begin
      if IsOneByte then
        Move(PByte(Source)[First], P^, Last - First)
      else
        Widen(PByte(Source) + First, P, Last - First);
    end
    else if IsOneByte then
      Narrow(PWideChar(Source) + First, P, Last - First)
    else
      Move(PWideChar(Source)[First], P^, PtrUInt(Last - First) * 2);
  end;

begin
  { each round goes one step closer to the characters }
  while First < Last do
  begin
    S := At(V);
    Kind := TypeOf(V);
    case Kind of
      TInstanceType.INTERNALIZED_ONE_BYTE_STRING, TInstanceType.SEQ_ONE_BYTE_STRING:
        begin
          Copy(@POneByteString(S).Chars[0], True);
          Exit;
        end;
      TInstanceType.INTERNALIZED_TWO_BYTE_STRING, TInstanceType.SEQ_TWO_BYTE_STRING:
        begin
          Copy(@PTwoByteString(S).Chars[0], False);
          Exit;
        end;
      TInstanceType.THIN_ONE_BYTE_STRING, TInstanceType.THIN_TWO_BYTE_STRING:
        { it only points to the internalized string }
        V := PThinString(S).Actual;
      TInstanceType.SLICED_ONE_BYTE_STRING, TInstanceType.SLICED_TWO_BYTE_STRING:
        begin
          { the same characters, counted in the string that it is a part of }
          V := PSlicedString(S).Parent;
          Inc(First, SmiValue(PSlicedString(S).Offset));
          Inc(Last, SmiValue(PSlicedString(S).Offset));
        end;
    else
      { the shorter side is a call, so that there are few within each other }
      Border := StringLength(PConsString(S).First);
      { all of it is in the first half, or in the second }
      if Last <= Border then
        V := PConsString(S).First
      else if First >= Border then
      begin
        V := PConsString(S).Second;
        Dec(First, Border);
        Dec(Last, Border);
      end
      { the part is in both halves }
      else if Border - First > Last - Border then
      begin
        if IsOneByte then
          WriteTo(PConsString(S).Second, PByte(P) + (Border - First), True, 0, Last - Border)
        else
          WriteTo(PConsString(S).Second, PWideChar(P) + (Border - First), False, 0, Last - Border);
        V := PConsString(S).First;
        Last := Border;
      end
      else
      begin
        WriteTo(PConsString(S).First, P, IsOneByte, First, Border);
        if IsOneByte then
          Inc(PByte(P), Border - First)
        else
          Inc(PWideChar(P), Border - First);
        V := PConsString(S).Second;
        First := 0;
        Dec(Last, Border);
      end;
    end;
  end;
end;

{ a string that has its characters itself }
function Flatten(V: TTagged): TTagged;
var
  S: PConsString;
  P: PByte;
  Q: PWideChar;
begin
  while True do
  begin
    S := At(V);
    case TypeOf(V) of
      TInstanceType.THIN_ONE_BYTE_STRING, TInstanceType.THIN_TWO_BYTE_STRING:
        V := PThinString(S).Actual;
      TInstanceType.CONS_ONE_BYTE_STRING:
        begin
          { it was joined before if the second half is empty }
          if S.Second <> EmptyString then
          begin
            Result := AllocateOneByte(S.Length, P);
            WriteTo(V, P, True, 0, S.Length);
            S.First := Result;
            S.Second := EmptyString;
            Exit;
          end;
          V := S.First;
        end;
      TInstanceType.CONS_TWO_BYTE_STRING:
        begin
          if S.Second <> EmptyString then
          begin
            Result := AllocateTwoByte(S.Length, Q);
            WriteTo(V, Q, False, 0, S.Length);
            S.First := Result;
            S.Second := EmptyString;
            Exit;
          end;
          V := S.First;
        end;
    else
      Exit(V);
    end;
  end;
end;

{ where the characters are, whatever kind of string it is }
function Chars(V: TTagged): TChars;
var
  Offset: LongInt;
  Kind: TInstanceType;
begin
  Result.Length := StringLength(V);
  Kind := TypeOf(V);
  Offset := 0;
  { the first kinds have their characters themselves }
  if Kind > TInstanceType.SEQ_TWO_BYTE_STRING then
  begin
    V := Flatten(V);
    Kind := TypeOf(V);
    { a slice points into another string }
    if Kind >= TInstanceType.SLICED_ONE_BYTE_STRING then
    begin
      Offset := SmiValue(PSlicedString(At(V)).Offset);
      V := PSlicedString(At(V)).Parent;
      Kind := TypeOf(V);
      { the parent was a flat one, but may have been internalized since }
      if Kind >= TInstanceType.THIN_ONE_BYTE_STRING then
      begin
        V := PThinString(At(V)).Actual;
        Kind := TypeOf(V);
      end;
    end;
  end;
  Result.IsOneByte := IsOneByteType(Kind);
  if Result.IsOneByte then
    Result.One := @POneByteString(At(V)).Chars[Offset]
  else
    Result.Two := @PTwoByteString(At(V)).Chars[Offset];
end;

function CharAt(const C: TChars; Index: LongInt): LongWord;
begin
  if C.IsOneByte then
    Result := C.One[Index]
  else
    Result := Ord(C.Two[Index]);
end;

{ most strings are flat, and need no more than a look }
function CharCodeAt(V: TTagged; Index: LongInt): LongWord;
begin
  case TypeOf(V) of
    TInstanceType.INTERNALIZED_ONE_BYTE_STRING, TInstanceType.SEQ_ONE_BYTE_STRING:
      Result := POneByteString(At(V)).Chars[Index];
    TInstanceType.INTERNALIZED_TWO_BYTE_STRING, TInstanceType.SEQ_TWO_BYTE_STRING:
      Result := Ord(PTwoByteString(At(V)).Chars[Index]);
  else
    Result := CharAt(Chars(V), Index);
  end;
end;

function CodePointAt(const C: TChars; Index: LongInt): LongWord;
var
  Second: LongWord;
begin
  Result := CharAt(C, Index);
  { the first half of a pair, and the second half behind it }
  if (Result and $FC00 = $D800) and (Index + 1 < C.Length) then
  begin
    Second := CharAt(C, Index + 1);
    if Second and $FC00 = $DC00 then
      Result := (Result - $D7C0) shl 10 + Second and $3FF;
  end;
end;

function ToUnicodeString(V: TTagged): UnicodeString;
begin
  { room for all, and then the characters are written into it }
  Result := '';
  SetLength(Result, StringLength(V));
  if Result <> '' then
    WriteTo(V, PWideChar(Result), False, 0, Length(Result));
end;

function ToUtf8(V: TTagged): RawByteString;
var
  C: TChars;
  I, N: LongInt;
  Code: LongWord;

  { one byte of the result }
  procedure Add(B: LongWord);
  begin
    Inc(N);
    Result[N] := AnsiChar(B);
  end;

begin
  C := Chars(V);
  Result := '';
  { the most bytes that may come: 2 for a character below 256, 3 for others }
  if C.IsOneByte then
    SetLength(Result, Int64(C.Length) * 2)
  else
    SetLength(Result, Int64(C.Length) * 3);
  N := 0;
  I := 0;
  while I < C.Length do
  begin
    Code := CodePointAt(C, I);
    Inc(I);
    { 1 byte for ASCII, and up to 4 for the others }
    if Code < $80 then
      Add(Code)
    else if Code < $800 then
    begin
      Add($C0 or Code shr 6);
      Add($80 or Code and $3F);
    end
    else if Code < $10000 then
    begin
      { half of a pair cannot be written in UTF-8 }
      if Code and $F800 = $D800 then
        Code := $FFFD;
      Add($E0 or Code shr 12);
      Add($80 or (Code shr 6) and $3F);
      Add($80 or Code and $3F);
    end
    else
    { a pair took two units }
    begin
      Inc(I);
      Add($F0 or Code shr 18);
      Add($80 or (Code shr 12) and $3F);
      Add($80 or (Code shr 6) and $3F);
      Add($80 or Code and $3F);
    end;
  end;
  SetLength(Result, N);
end;

{ --- hashes --- }

{ up to ten digits, and nothing before that is 0 unless it is all }
function ParseArrayIndex(const C: TChars; out Index: LongWord): Boolean;
var
  I: LongInt;
  Digit: LongWord;
  Value: QWord;
begin
  Index := 0;
  if (C.Length = 0) or (C.Length > 10) then
    Exit(False);
  { 48 is the digit 0 }
  Digit := CharAt(C, 0) - 48;
  if (Digit > 9) or ((Digit = 0) and (C.Length > 1)) then
    Exit(False);
  Value := Digit;
  for I := 1 to C.Length - 1 do
  begin
    Digit := CharAt(C, I) - 48;
    if Digit > 9 then
      Exit(False);
    Value := Value * 10 + Digit;
  end;
  Index := LongWord(Value);
  { the largest number is no index, because the length has to be larger than any index }
  Result := Value < kMaxUInt32;
end;

{ the hash says also whether the string is an index }
function HashOfChars(const C: TChars): LongWord;
var
  I: LongInt;
  H, Index: LongWord;
begin
  if (C.Length <= 10) and ParseArrayIndex(C, Index) then
  begin
    { one that does not fit is still known to be one }
    if C.Length < 10 then
      Exit(Index shl kHashShift or kHashIsKnown or kHashIsIndex);
    Exit(LongWord(Index * $9E3779B1) shr 4 shl kHashShift or kHashIsKnown or kHashIsIndex);
  end;
  { FNV: xor with each character, and multiply with a prime number }
  H := $811C9DC5 + LongWord(C.Length);
  if C.IsOneByte then
    for I := 0 to C.Length - 1 do
      H := LongWord((H xor C.One[I]) * 16777619)
  else
    for I := 0 to C.Length - 1 do
      H := LongWord((H xor Ord(C.Two[I])) * 16777619);
  { the upper bits get into the lower ones }
  H := H xor (H shr 15);
  Result := H shl kHashShift or kHashIsKnown;
end;

{ it is kept in the string, so that it is only done once }
function MakeHash(V: TTagged): LongWord;
begin
  Result := HashOfChars(Chars(V));
  PName(At(V)).Hash := Result;
end;

function HashOf(V: TTagged): LongWord;
begin
  Result := PName(At(V)).Hash;
  if Result = 0 then
    Result := MakeHash(V);
end;

function AsArrayIndex(V: TTagged; out Index: LongWord): Boolean;
var
  Hash: LongWord;
begin
  Hash := HashOf(V);
  if Hash and kHashIsIndex = 0 then
    Exit(False);
  { the number is in the hash }
  if StringLength(V) < 10 then
  begin
    Index := Hash shr kHashShift;
    Exit(True);
  end;
  { one with ten digits does not fit into the hash }
  Result := ParseArrayIndex(Chars(V), Index);
end;

function AsIntegerIndex(V: TTagged; out Index: Double): Boolean;
var
  C: TChars;
  I: LongInt;
  Digit: LongWord;
begin
  C := Chars(V);
  { 2 ** 53 has 16 digits }
  if (C.Length = 0) or (C.Length > 16) then
    Exit(False);
  Index := 0;
  for I := 0 to C.Length - 1 do
  begin
    Digit := CharAt(C, I) - 48;
    if (Digit > 9) or ((Digit = 0) and (I = 0) and (C.Length > 1)) then
      Exit(False);
    Index := Index * 10 + Digit;
  end;
  Result := Index <= kMaxSafeInteger;
end;

{ --- the table --- }

{ called after the garbage collector has marked, and before it frees anything }
procedure ForgetStrings;
var
  I: LongInt;
begin
  for I := 0 to TableCapacity - 1 do
    { nobody else has this string }
    if (Table[I] and 1 <> 0) and not IsMarked(TTagged(Table[I])) then
      Table[I] := kDeletedEntry;
end;

{ also gets rid of deleted places }
procedure GrowTable;
var
  Old: PLongWord;
  OldCapacity, I: LongInt;
  J: LongWord;
begin
  Old := Table;
  OldCapacity := TableCapacity;
  TableCount := 0;
  for I := 0 to OldCapacity - 1 do
    if Old[I] and 1 <> 0 then
      Inc(TableCount);
  if TableCapacity = 0 then
    TableCapacity := 4096;
  { at most half full afterwards }
  while TableCount * 2 >= TableCapacity do
    TableCapacity := TableCapacity * 2;
  Table := AllocMem(PtrUInt(TableCapacity) * 4);
  for I := 0 to OldCapacity - 1 do
    if Old[I] and 1 <> 0 then
    begin
      { all have different characters, so the first free place will do }
      J := (PName(At(TTagged(Old[I]))).Hash shr kHashShift) and LongWord(TableCapacity - 1);
      while Table[J] <> 0 do
        J := (J + 1) and LongWord(TableCapacity - 1);
      Table[J] := Old[I];
    end;
  if Old <> nil then
    FreeMem(Old);
end;

function CharsEqual(const A: TChars; FirstA: LongInt; const B: TChars; FirstB, Count: LongInt): Boolean;
var
  I: LongInt;
begin
  { with the same width memory can be compared }
  if A.IsOneByte and B.IsOneByte then
    Exit(CompareByte(A.One[FirstA], B.One[FirstB], Count) = 0);
  if not A.IsOneByte and not B.IsOneByte then
    Exit(CompareWord(A.Two[FirstA], B.Two[FirstB], Count) = 0);
  for I := 0 to Count - 1 do
    if CharAt(A, FirstA + I) <> CharAt(B, FirstB + I) then
      Exit(False);
  Result := True;
end;

{ where it is, or else -1 }
function Lookup(const C: TChars; Hash: LongWord): LongInt;
var
  J: LongWord;
  V: TTagged;
begin
  { the search ends at a place that was never used }
  J := (Hash shr kHashShift) and LongWord(TableCapacity - 1);
  while Table[J] <> 0 do
  begin
    V := TTagged(Table[J]);
    { the hash and the length sort out nearly all others }
    if (V and 1 <> 0) and (PString(At(V)).Hash = Hash) and (PString(At(V)).Length = C.Length) and
      CharsEqual(Chars(V), 0, C, 0, C.Length) then
      Exit(J);
    J := (J + 1) and LongWord(TableCapacity - 1);
  end;
  Result := -1;
end;

procedure Insert(V: TTagged; Hash: LongWord);
var
  J: LongWord;
begin
  { a quarter stays free }
  if TableCount * 4 >= TableCapacity * 3 then
    GrowTable;
  J := (Hash shr kHashShift) and LongWord(TableCapacity - 1);
  { a free or deleted place }
  while Table[J] and 1 <> 0 do
    J := (J + 1) and LongWord(TableCapacity - 1);
  if Table[J] = 0 then
    Inc(TableCount);
  Table[J] := V;
end;

function Internalize(V: TTagged): TTagged;
var
  Kind: TInstanceType;
  Hash: LongWord;
  C: TChars;
  Index: LongInt;
  P: PString;
begin
  P := At(V);
  Kind := TypeOf(V);
  { it is one already, or it is known which one it is }
  if IsInternalized(Kind) then
    Exit(V);
  if Kind >= TInstanceType.THIN_ONE_BYTE_STRING then
    Exit(PThinString(P).Actual);
  C := Chars(V);
  Hash := HashOf(V);
  { whether one with these characters exists }
  Index := Lookup(C, Hash);
  if Index >= 0 then
    Result := TTagged(Table[Index])
  else
  begin
    if Kind <= TInstanceType.SEQ_TWO_BYTE_STRING then
    begin
      { it becomes the one itself }
      P.Map := MapFor(TInstanceType.INTERNALIZED_ONE_BYTE_STRING, IsOneByteType(Kind));
      Insert(V, Hash);
      Exit(V);
    end;
    { a pair or a slice cannot become one, so a copy is made }
    if C.IsOneByte then
    begin
      Result := AllocateRaw(Maps[TInstanceType.INTERNALIZED_ONE_BYTE_STRING], kStringHeaderSize + PtrUInt(C.Length));
      Move(C.One^, POneByteString(At(Result)).Chars[0], C.Length);
    end
    else
    begin
      Result := AllocateRaw(Maps[TInstanceType.INTERNALIZED_TWO_BYTE_STRING],
        kStringHeaderSize + PtrUInt(C.Length) * 2);
      Move(C.Two^, PTwoByteString(At(Result)).Chars[0], PtrUInt(C.Length) * 2);
    end;
    PString(At(Result)).Length := C.Length;
    PString(At(Result)).Hash := Hash;
    Insert(Result, Hash);
  end;
  { a cell has room for this always }
  PThinString(P).Actual := Result;
  P.Map := MapFor(TInstanceType.THIN_ONE_BYTE_STRING, IsOneByteType(TypeOf(Result)));
end;

function FindInternalized(V: TTagged): TTagged;
var
  Index: LongInt;
begin
  if IsInternalized(TypeOf(V)) then
    Exit(V);
  Index := Lookup(Chars(V), HashOf(V));
  if Index < 0 then
    Exit(0);
  Result := TTagged(Table[Index]);
end;

function InternalizeChars(const C: TChars): TTagged;
var
  Hash: LongWord;
  Index: LongInt;
  P: PByte;
  Q: PWideChar;
begin
  { the first time }
  if Table = nil then
  begin
    GrowTable;
    AddWeakCallback(ForgetStrings);
    RegisterRoots(@SingleCharacters, 256);
  end;
  { look before anything is allocated }
  Hash := HashOfChars(C);
  Index := Lookup(C, Hash);
  if Index >= 0 then
    Exit(TTagged(Table[Index]));
  if C.IsOneByte then
  begin
    Result := AllocateOneByte(C.Length, P);
    Move(C.One^, P^, C.Length);
  end
  else if AllOneByte(C.Two, C.Length) then
  begin
    Result := AllocateOneByte(C.Length, P);
    Narrow(C.Two, P, C.Length);
  end
  else
  begin
    Result := AllocateTwoByte(C.Length, Q);
    Move(C.Two^, Q^, C.Length * 2);
  end;
  { with its hash and its map it becomes internalized }
  PString(At(Result)).Hash := Hash;
  PTagged(At(Result))^ := MapFor(TInstanceType.INTERNALIZED_ONE_BYTE_STRING, IsOneByteType(TypeOf(Result)));
  Insert(Result, Hash);
end;

function InternalizeAscii(S: PAnsiChar): TTagged;
var
  C: TChars;
begin
  C.Length := StrLen(S);
  C.IsOneByte := True;
  C.One := PByte(S);
  Result := InternalizeChars(C);
end;

function InternalizeTwoByte(P: PWideChar; Length: LongInt): TTagged;
var
  C: TChars;
begin
  C.Length := Length;
  C.IsOneByte := False;
  C.Two := P;
  Result := InternalizeChars(C);
end;

{ --- new strings from others --- }

function Concat(A, B: TTagged): TTagged;
var
  LengthA, LengthB: LongInt;
  IsOneByte: Boolean;
  P: PByte;
  Q: PWideChar;
  C: PConsString;
begin
  LengthA := StringLength(A);
  LengthB := StringLength(B);
  { nothing to join }
  if LengthA = 0 then
    Exit(B);
  if LengthB = 0 then
    Exit(A);
  CheckLength(Int64(LengthA) + LengthB);
  IsOneByte := IsOneByteType(TypeOf(A)) and IsOneByteType(TypeOf(B));
  { a short one is cheaper to copy than to point at }
  if LengthA + LengthB < kMinimumConsLength then
  begin
    if IsOneByte then
    begin
      Result := AllocateOneByte(LengthA + LengthB, P);
      WriteTo(A, P, True, 0, LengthA);
      WriteTo(B, P + LengthA, True, 0, LengthB);
    end
    else
    begin
      Result := AllocateTwoByte(LengthA + LengthB, Q);
      WriteTo(A, Q, False, 0, LengthA);
      WriteTo(B, Q + LengthA, False, 0, LengthB);
    end;
    Exit;
  end;
  { a pair. It keeps both strings alive until it is made flat }
  Result := AllocateRaw(MapFor(TInstanceType.CONS_ONE_BYTE_STRING, IsOneByte), SizeOf(TConsString));
  C := At(Result);
  C.Length := LengthA + LengthB;
  C.First := A;
  C.Second := B;
end;

function SubString(V: TTagged; First, Last: LongInt): TTagged;
var
  C: TChars;
  Slice: PSlicedString;
  Parent: TTagged;
  Offset: LongInt;
begin
  if Last <= First then
    Exit(EmptyString);
  { all of it }
  if (First = 0) and (Last = StringLength(V)) then
    Exit(V);
  C := Chars(V);
  if Last - First = 1 then
    Exit(StringFromCharCode(CharAt(C, First)));
  { a copy is no larger than what points to the string would be }
  if Last - First < kMinimumSliceLength then
  begin
    if C.IsOneByte then
      Exit(NewOneByteString(C.One + First, Last - First));
    Exit(NewTwoByteString(C.Two + First, Last - First));
  end;
  { a slice of a slice points to the string itself }
  Parent := Flatten(V);
  Offset := First;
  if (TypeOf(Parent) = TInstanceType.SLICED_ONE_BYTE_STRING) or
    (TypeOf(Parent) = TInstanceType.SLICED_TWO_BYTE_STRING) then
  begin
    Inc(Offset, SmiValue(PSlicedString(At(Parent)).Offset));
    Parent := PSlicedString(At(Parent)).Parent;
  end;
  Result := AllocateRaw(MapFor(TInstanceType.SLICED_ONE_BYTE_STRING, C.IsOneByte), SizeOf(TSlicedString));
  Slice := At(Result);
  Slice.Length := Last - First;
  Slice.Parent := Parent;
  Slice.Offset := Smi(Offset);
end;

{ --- comparing --- }

function StringEquals(A, B: TTagged): Boolean;
var
  HashA, HashB: LongWord;
begin
  if A = B then
    Exit(True);
  if StringLength(A) <> StringLength(B) then
    Exit(False);
  { two internalized ones would be the same string }
  if IsInternalized(TypeOf(A)) and IsInternalized(TypeOf(B)) then
    Exit(False);
  HashA := PName(At(A)).Hash;
  HashB := PName(At(B)).Hash;
  { different hashes mean different characters }
  if (HashA <> 0) and (HashB <> 0) and (HashA <> HashB) then
    Exit(False);
  Result := CharsEqual(Chars(A), 0, Chars(B), 0, StringLength(A));
end;

function CompareStrings(A, B: TTagged): LongInt;
var
  CA, CB: TChars;
  I, Count: LongInt;
begin
  if A = B then
    Exit(0);
  CA := Chars(A);
  CB := Chars(B);
  Count := CA.Length;
  if CB.Length < Count then
    Count := CB.Length;
  { bytes can be compared as they are }
  if CA.IsOneByte and CB.IsOneByte then
  begin
    Result := CompareByte(CA.One^, CB.One^, Count);
    if Result <> 0 then
      Exit;
  end
  else
    for I := 0 to Count - 1 do
    begin
      Result := LongInt(CharAt(CA, I)) - LongInt(CharAt(CB, I));
      if Result <> 0 then
        Exit;
    end;
  { the shorter one comes first if it is the beginning of the other one }
  Result := CA.Length - CB.Length;
end;

function FindString(const Text, Pattern: TChars; Start: LongInt): LongInt;
var
  I, Last, Found: LongInt;
  First: LongWord;
begin
  if Pattern.Length = 0 then
    Exit(Start);
  First := CharAt(Pattern, 0);
  Last := Text.Length - Pattern.Length;
  { a character with two bytes is not in a string with one byte each }
  if Text.IsOneByte and (First > 255) then
    Exit(-1);
  { look for the first character, and then compare the rest }
  I := Start;
  while I <= Last do
  begin
    if Text.IsOneByte then
      Found := IndexByte(Text.One[I], Last - I + 1, First)
    else
      Found := IndexWord(Text.Two[I], Last - I + 1, First);
    if Found < 0 then
      Exit(-1);
    Inc(I, Found);
    if CharsEqual(Text, I + 1, Pattern, 1, Pattern.Length - 1) then
      Exit(I);
    Inc(I);
  end;
  Result := -1;
end;

function FindLastString(const Text, Pattern: TChars; Start: LongInt): LongInt;
begin
  Result := Text.Length - Pattern.Length;
  if Start < Result then
    Result := Start;
  while (Result >= 0) and not CharsEqual(Text, Result, Pattern, 0, Pattern.Length) do
    Dec(Result);
  if Result < 0 then
    Result := -1;
end;

{ --- TStringBuilder --- }

procedure TStringBuilder.Init(ExpectedLength: LongInt);
var
  P: PByte;
begin
  { a little room, so that it does not have to grow right away }
  if ExpectedLength < 16 then
    ExpectedLength := 16;
  Head := EmptyString;
  Used := 0;
  Capacity := ExpectedLength;
  IsOneByte := True;
  Buffer := AllocateOneByte(Capacity, P);
end;

procedure TStringBuilder.Grow(Needed: LongInt; OneByte: Boolean);
var
  Next: TTagged;
  NewCapacity: Int64;
  P: PByte;
  Q: PWideChar;
begin
  CheckLength(Int64(Used) + Needed);
  { keep the size if only the width changes }
  NewCapacity := Capacity;
  if Int64(Used) + Needed > NewCapacity then
    NewCapacity := (Int64(Used) + Needed) * 2;
  if NewCapacity > kMaxStringLength then
    NewCapacity := kMaxStringLength;
  { one byte is still enough }
  if IsOneByte and OneByte then
  begin
    Next := AllocateOneByte(NewCapacity, P);
    Move(POneByteString(At(Buffer)).Chars[0], P^, Used);
  end
  else
  { or all that is there becomes wider }
  begin
    Next := AllocateTwoByte(NewCapacity, Q);
    if IsOneByte then
      Widen(@POneByteString(At(Buffer)).Chars[0], Q, Used)
    else
      Move(PTwoByteString(At(Buffer)).Chars[0], Q^, PtrUInt(Used) * 2);
    IsOneByte := False;
  end;
  Buffer := Next;
  Capacity := NewCapacity;
end;

procedure TStringBuilder.AddChar(C: Word);
begin
  { no room, or a character that does not fit }
  if (Used = Capacity) or (IsOneByte and (C > 255)) then
    Grow(1, C <= 255);
  if IsOneByte then
    POneByteString(At(Buffer)).Chars[Used] := C
  else
    PTwoByteString(At(Buffer)).Chars[Used] := WideChar(C);
  Inc(Used);
end;

procedure TStringBuilder.AddCodePoint(C: LongWord);
begin
  if C >= $10000 then
  begin
    AddChar($D7C0 + C shr 10);
    AddChar($DC00 + C and $3FF);
  end
  else
    AddChar(C);
end;

function TStringBuilder.Count: LongInt;
begin
  Result := StringLength(Head) + Used;
end;

procedure TStringBuilder.AddString(V: TTagged);
var
  Long: TTagged;
begin
  if StringLength(V) >= kLongString then
  begin
    { it is not copied }
    Long := Concat(Finish, V);
    Init;
    Head := Long;
    Exit;
  end;
  AddPart(V, 0, StringLength(V));
end;

procedure TStringBuilder.AddPart(V: TTagged; First, Last: LongInt);
var
  OneByte: Boolean;
begin
  if Last <= First then
    Exit;
  OneByte := IsOneByteType(TypeOf(V));
  if (Last - First > Capacity - Used) or (IsOneByte and not OneByte) then
    Grow(Last - First, OneByte);
  if IsOneByte then
    WriteTo(V, @POneByteString(At(Buffer)).Chars[Used], True, First, Last)
  else
    WriteTo(V, @PTwoByteString(At(Buffer)).Chars[Used], False, First, Last);
  Inc(Used, Last - First);
end;

procedure TStringBuilder.AddChars(const C: TChars; First, Last: LongInt);
var
  I: LongInt;
begin
  if Last <= First then
    Exit;
  if (Last - First > Capacity - Used) or (IsOneByte and not C.IsOneByte) then
    Grow(Last - First, C.IsOneByte);
  if IsOneByte then
    Move(C.One[First], POneByteString(At(Buffer)).Chars[Used], Last - First)
  else
    for I := First to Last - 1 do
      PTwoByteString(At(Buffer)).Chars[Used + I - First] := WideChar(CharAt(C, I));
  Inc(Used, Last - First);
end;

procedure TStringBuilder.AddAscii(Text: PAnsiChar);
begin
  while Text^ <> #0 do
  begin
    AddChar(Ord(Text^));
    Inc(Text);
  end;
end;

function TStringBuilder.Finish: TTagged;
begin
  { the buffer is full enough to be the string itself. Only its length changes }
  if (Used > 1) and (Used >= Capacity div 2) and (Head = EmptyString) then
  begin
    PString(At(Buffer)).Length := Used;
    Exit(Buffer);
  end;
  { otherwise a copy of the right size }
  if IsOneByte then
    Result := NewOneByteString(@POneByteString(At(Buffer)).Chars[0], Used)
  else
    Result := NewTwoByteString(@PTwoByteString(At(Buffer)).Chars[0], Used);
  if Head <> EmptyString then
    Result := Concat(Head, Result);
end;

end.
