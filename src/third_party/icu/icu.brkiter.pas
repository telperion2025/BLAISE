{ icu.brkiter - where characters, words, lines and sentences end. Pascal
  version of rbbi.cpp, rbbi_cache.cpp, brkiter.cpp, dictbe.cpp, brkeng.cpp,
  dictionarydata.cpp, ucptrie.cpp and bytestrie.cpp of ICU 78.3. Copyright (c)
  1999 and later Unicode, Inc.; Pascal version copyright (c) 2026 Andrew Christison.
  Unicode licence, see THIRD-PARTY.md.

  What is different here:
  - A text is always read from its beginning, as far as it is needed, and what
    was found is kept. The original can also begin somewhere in the middle, with
    rules of its own for going back, and keeps only what is near.
  - Thai, Lao, Burmese and Khmer have their dictionaries. That for Chinese and
    Japanese is not there yet, so a row of such characters is one word.
  - The rules are ready-made tables; there is nothing to make them from text. }
unit icu.brkiter;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses base.strings.string_view, base.strings.utf_string_conversion_utils;

const
  { there is no other end }
  UBRK_DONE = -1;

  { what GetRuleStatus says of the end of a word: from the number to below the
    next one. None is white space and punctuation }
  UBRK_WORD_NONE = 0;
  UBRK_WORD_NONE_LIMIT = 100;
  UBRK_WORD_NUMBER = 100;
  UBRK_WORD_LETTER = 200;
  UBRK_WORD_KANA = 300;
  UBRK_WORD_IDEO = 400;
  UBRK_WORD_IDEO_LIMIT = 500;
  { and of the end of a line: that it may, or must end there }
  UBRK_LINE_SOFT = 0;
  UBRK_LINE_SOFT_LIMIT = 100;
  UBRK_LINE_HARD = 100;
  UBRK_LINE_HARD_LIMIT = 200;

type
  { the rules there are. The Cj ones allow more in Chinese, Japanese and Korean }
  TBreakRules = (Character, Word, Line, LineNormal, LineLoose, LineNormalCj, LineLooseCj, Sentence, SentenceEl);

  { CSS calls it line-break; Default is that of the language }
  TLineBreakStrictness = (Default, Strict, Normal, Loose);

  { the tables of TBreakRules; there is one of each at most }
  TBreakData = class
  private
    { one row for each state: whether it ends here, whether it looks ahead, the
      status, and the next state for each category }
    FStates: array of System.Word;
    FRowLength: SizeInt;
    FLookAheadCount: LongWord;
    { characters from this category on need a dictionary }
    FDictionaryStart: LongWord;
    FBeginsWithState: Boolean;
    FStatusTable: array of LongInt;
    { which category a character is in }
    FIndex, FValues: array of System.Word;
    FHighStart: LongInt;
  public
    constructor Create(const Data: RawByteString);
    function Category(C: UChar32): LongWord;
  end;

  { An end is where something begins too; the beginning and the end of the text
    are among them. All numbers count UTF-16 }
  TBreakIterator = class
  private
    FData: TBreakData;
    FText: PWideChar;
    FLength: SizeInt;
    { the ends so far, and what the rules say of each }
    FEnds: array of SizeInt;
    FStatus: array of LongInt;
    FCount: SizeInt;
    { which of them is the present one }
    FIndex: SizeInt;
    { for the rules that look ahead: where each has begun to match }
    FLookAhead: array of SizeInt;
    procedure Add(End_: SizeInt; Status: LongInt);
    function HandleNext(Start: SizeInt; out Status: LongInt; out HasDictionary: Boolean): SizeInt;
    function FindWords(Start, Limit: SizeInt; Status: LongInt): Boolean;
    function ReadOn: Boolean;
    procedure Seek(Position: SizeInt);
    function Adjust(Position: SizeInt): SizeInt;
  public
    constructor Create(Rules: TBreakRules);
    { the text must stay as long as it is used here. Goes to its beginning }
    procedure SetText(const Text: TStringView16);
    function Current: SizeInt;
    { these go there and say where it is }
    function First: SizeInt;
    function Last: SizeInt;
    function Next: SizeInt;
    function Previous: SizeInt;
    { the first behind Position, and the last before it }
    function Following(Position: SizeInt): SizeInt;
    function Preceding(Position: SizeInt): SizeInt;
    { goes there, or to the next one }
    function IsBoundary(Position: SizeInt): Boolean;
    { what the rules say of the present one }
    function GetRuleStatus: LongInt;
  end;

  { Which rules a language has: Locale is one such as ja or zh-Hant }
function LineBreakRules(const Locale: RawByteString; Strictness: TLineBreakStrictness): TBreakRules;
function SentenceBreakRules(const Locale: RawByteString): TBreakRules;

implementation

uses base.base64, compression_utils, icu.uchar, icu.ucase, icu.uscript;

const
{$I icu.brkiter_rules.inc}
{$I icu.brkiter_dictionaries.inc}

type
  TDictionaryScript = (Thai, Lao, Burmese, Khmer);

const
  ScriptOf: array[TDictionaryScript] of UScriptCode = (USCRIPT_THAI, USCRIPT_LAO, USCRIPT_MYANMAR, USCRIPT_KHMER);

type
  { Words as a tree, one node behind the other. A byte is a letter; the words
    are those that end at a value }
  TDictionary = class
  private
    FData: RawByteString;
    FTree: PByte;
    { the character that is letter 0 }
    FOffset: UChar32;
  public
    constructor Create(const Data: RawByteString);
  private
    { the letter for the character, or -1 }
    function Letter(C: UChar32): LongInt;
  public const
    MaxWords = 20;
  public type
    TLengths = array[0..MaxWords - 1] of SizeInt;
  public
    { The lengths of the words that P begins with, in UTF-16 and in characters;
      Prefix is how many characters were looked at }
    function Matches(P: PWideChar; MaxLength: SizeInt; out Units, Characters: TLengths; out Prefix: SizeInt): SizeInt;
  end;

var
  { made when they are first needed, and never again }
  BreakData: array[TBreakRules] of TBreakData;
  Dictionaries: array[TDictionaryScript] of TDictionary;

{ ---------------------------------------------------- what is given --- }

type
  TRow = string[112];

function Unpack(const Rows: array of TRow): RawByteString;
var Text, Packed_: RawByteString; I, N: SizeInt; OK: Boolean;
begin
  Text := '';
  SetLength(Text, SizeInt(Length(Rows)) * 112);
  N := 0;
  { the rows are one long text }
  for I := 0 to High(Rows) do
  begin
    Move(Rows[I][1], Text[N + 1], Length(Rows[I]));
    Inc(N, Length(Rows[I]));
  end;
  SetLength(Text, N);
  Result := '';
  { the text is base64 of something packed with gzip }
  OK := Base64Decode(SV(Text), Packed_) and GzipUncompress(Packed_, Result);
  CHECK(OK);
end;

function GetBreakData(Rules: TBreakRules): TBreakData;
var Data: RawByteString; Other: Pointer;
begin
  Result := BreakData[Rules];
  { it was made already }
  if Result <> nil then
  begin
    ReadDependencyBarrier;
    Exit;
  end;
  case Rules of
    TBreakRules.Character: Data := Unpack(kCharacter);
    TBreakRules.Word: Data := Unpack(kWord);
    TBreakRules.Line: Data := Unpack(kLine);
    TBreakRules.LineNormal: Data := Unpack(kLineNormal);
    TBreakRules.LineLoose: Data := Unpack(kLineLoose);
    TBreakRules.LineNormalCj: Data := Unpack(kLineNormalCj);
    TBreakRules.LineLooseCj: Data := Unpack(kLineLooseCj);
    TBreakRules.Sentence: Data := Unpack(kSentence);
  else
    Data := Unpack(kSentenceEl);
  end;
  Result := TBreakData.Create(Data);
  { another thread may have been faster }
  Other := InterlockedCompareExchange(Pointer(BreakData[Rules]), Pointer(Result), nil);
  if Other <> nil then
  begin
    Result.Free;
    Result := TBreakData(Other);
  end;
end;

function GetDictionary(Script: TDictionaryScript): TDictionary;
var Data: RawByteString; Other: Pointer;
begin
  Result := Dictionaries[Script];
  if Result <> nil then
  begin
    ReadDependencyBarrier;
    Exit;
  end;
  case Script of
    TDictionaryScript.Thai: Data := Unpack(kThai);
    TDictionaryScript.Lao: Data := Unpack(kLao);
    TDictionaryScript.Burmese: Data := Unpack(kBurmese);
  else
    Data := Unpack(kKhmer);
  end;
  Result := TDictionary.Create(Data);
  { another thread may have been faster }
  Other := InterlockedCompareExchange(Pointer(Dictionaries[Script]), Pointer(Result), nil);
  if Other <> nil then
  begin
    Result.Free;
    Result := TDictionary(Other);
  end;
end;

{ --------------------------------------------------------- TBreakData --- }

const
  RBBI_BOF_REQUIRED = 2;
  RBBI_8BITS_ROWS = 4;
  { in a row }
  Accepting = 0;
  LookAhead = 1;
  Tags = 2;
  NextState = 3;
  AcceptingUnconditional = 1;
  StopState = 0;
  StartState = 1;
  { categories that are not of characters }
  CategoryEnd = 1;
  CategoryBegin = 2;

constructor TBreakData.Create(const Data: RawByteString);
var
  P: PByte; Table, Trie, Categories, States, RowBytes, Flags, I, J, Options, IndexLength, ValueCount: LongWord;

  function Get(At: LongWord): LongWord;
  begin
    CHECK(At + 4 <= LongWord(Length(Data)));
    Result := LEtoN(PLongWord(P + At)^);
  end;

  function Get16(At: LongWord): LongWord;
  begin
    CHECK(At + 2 <= LongWord(Length(Data)));
    Result := LEtoN(PWord(P + At)^);
  end;

  function Get8(At: LongWord): LongWord;
  begin
    CHECK(At < LongWord(Length(Data)));
    Result := P[At];
  end;

begin
  P := PByte(Data);
  { magic number, version, length, number of categories; then where the tables
    are and how long }
  CHECK((Get(0) = $B1A0) and (P[4] = 6));
  Categories := Get(12);
  Table := Get(16);
  Trie := Get(32);
  I := Get(48);
  { the numbers GetRuleStatus gives }
  SetLength(FStatusTable, Get(52) div 4);
  for J := 0 to High(FStatusTable) do FStatusTable[J] := LongInt(Get(I + 4 * J));

  { the size of the table, and what is special about it }
  States := Get(Table);
  RowBytes := Get(Table + 4);
  FDictionaryStart := Get(Table + 8);
  FLookAheadCount := Get(Table + 12);
  Flags := Get(Table + 16);
  FBeginsWithState := Flags and RBBI_BOF_REQUIRED <> 0;
  FRowLength := NextState + Categories;
  { each row is made 16 bits wide, however it was written }
  SetLength(FStates, States * FRowLength);
  for I := 0 to States - 1 do
    for J := 0 to FRowLength - 1 do
      if Flags and RBBI_8BITS_ROWS <> 0 then FStates[I * FRowLength + J] := Get8(Table + 20 + I * RowBytes + J)
      else FStates[I * FRowLength + J] := Get16(Table + 20 + I * RowBytes + 2 * J);

  { a UCPTrie of the fast type, with values of 8 or 16 bits }
  CHECK(Get(Trie) = $54726933);
  Options := Get16(Trie + 4);
  CHECK((Options shr 6 and 3 = 0) and (Options and 7 in [0, 2]));
  IndexLength := Get16(Trie + 6);
  ValueCount := (Options and $F000) shl 4 or Get16(Trie + 8);
  { from here on all characters have the same category }
  FHighStart := Get16(Trie + 14) shl 9;
  SetLength(FIndex, IndexLength);
  SetLength(FValues, ValueCount);
  for I := 0 to IndexLength - 1 do FIndex[I] := Get16(Trie + 16 + 2 * I);
  for I := 0 to ValueCount - 1 do
    if Options and 7 = 2 then FValues[I] := Get8(Trie + 16 + 2 * IndexLength + I)
    else FValues[I] := Get16(Trie + 16 + 2 * IndexLength + 2 * I);
end;

function TBreakData.Category(C: UChar32): LongWord;
var I, Block, DataBlock: LongInt;
begin
  { most characters: one step }
  if C <= $FFFF then Exit(FValues[FIndex[C shr 6] + C and 63]);
  { far above, where nothing is }
  if C >= FHighStart then Exit(FValues[High(FValues) - 1]);
  { three steps; the first has nothing for the characters above }
  Block := FIndex[FIndex[C shr 14 + 1024 - 4] + C shr 9 and 31];
  I := C shr 4 and 31;
  if Block and $8000 = 0 then DataBlock := FIndex[Block + I]
  else
  begin
    { 18 bits: eight entries, with their upper bits in one before them }
    Block := Block and $7FFF + I and not 7 + I shr 3;
    I := I and 7;
    DataBlock := FIndex[Block] shl (2 + 2 * I) and $30000 or FIndex[Block + 1 + I];
  end;
  Result := FValues[DataBlock + C and 15];
end;

{ -------------------------------------------------------- TDictionary --- }

constructor TDictionary.Create(const Data: RawByteString);
var P: PLongInt; Transform: LongInt;
begin
  FData := Data;
  { the numbers at the beginning say where the parts are }
  P := PLongInt(FData);
  FTree := PByte(FData) + LEtoN(P[0]);
  { a tree of bytes, with letters that begin at some character }
  CHECK(LEtoN(P[4]) and 7 = 0);
  Transform := LEtoN(P[5]);
  CHECK(Transform and $7F000000 = $1000000);
  FOffset := Transform and $1FFFFF;
end;

function TDictionary.Letter(C: UChar32): LongInt;
begin
  { the joiner and the non-joiner }
  if C = $200D then Exit($FF);
  if C = $200C then Exit($FE);
  Result := C - FOffset;
  { not a letter of this script }
  if (Result < 0) or (Result > $FD) then Result := -1;
end;

function TDictionary.Matches(P: PWideChar; MaxLength: SizeInt; out Units, Characters: TLengths;
  out Prefix: SizeInt): SizeInt;
const
  { what a node begins with: below 16 a choice of letters, then letters that
    follow each other, then a value }
  MinLinearMatch = 16;
  MinValue = 32;
  MaxLinearChoice = 5;
var
  Pos: PByte; I: SizeInt; Remaining, C: LongInt;

  { behind a value, whose first byte Lead was read }
  procedure SkipValue(Lead: LongInt);
  begin
    if Lead < $51 * 2 then Exit;
    if Lead < $6C * 2 then Inc(Pos)
    else if Lead < $7E * 2 then Inc(Pos, 2)
    else Inc(Pos, 3 + Lead shr 1 and 1);
  end;

  { a value as a distance, whose first byte Lead was read }
  function ReadValue(Lead: LongInt): LongInt;
  begin
    if Lead < $51 then Result := Lead - 16
    else if Lead < $6C then Result := (Lead - $51) shl 8 or Pos[0]
    else if Lead < $7E then Result := (Lead - $6C) shl 16 or Pos[0] shl 8 or Pos[1]
    else if Lead = $7E then Result := Pos[0] shl 16 or Pos[1] shl 8 or Pos[2]
    else Result := Pos[0] shl 24 or Pos[1] shl 16 or Pos[2] shl 8 or Pos[3];
    SkipValue(Lead * 2);
  end;

  procedure Jump(Follow: Boolean);
  var Delta: LongInt;
  begin
    { the first byte says how many more there are }
    Delta := Pos[0];
    Inc(Pos);
    if Delta >= $C0 then
      if Delta < $F0 then
      begin
        Delta := (Delta - $C0) shl 8 or Pos[0];
        Inc(Pos);
      end
      else if Delta < $FE then
      begin
        Delta := (Delta - $F0) shl 16 or Pos[0] shl 8 or Pos[1];
        Inc(Pos, 2);
      end
      else if Delta = $FE then
      begin
        Delta := Pos[0] shl 16 or Pos[1] shl 8 or Pos[2];
        Inc(Pos, 3);
      end
      else
      begin
        Delta := Pos[0] shl 24 or Pos[1] shl 16 or Pos[2] shl 8 or Pos[3];
        Inc(Pos, 4);
      end;
    { or it only goes past them }
    if Follow then Inc(Pos, Delta);
  end;

  { to the node behind this letter }
  function Choose(Count, C: LongInt): Boolean;
  var Lead: LongInt;
  begin
    { 0 stands for a number that did not fit into the node }
    if Count = 0 then
    begin
      Count := Pos[0];
      Inc(Pos);
    end;
    Inc(Count);
    { half of them each time }
    while Count > MaxLinearChoice do
    begin
      Inc(Pos);
      if C < Pos[-1] then
      begin
        Count := Count shr 1;
        Jump(True);
      end
      else
      begin
        Dec(Count, Count shr 1);
        Jump(False);
      end;
    end;
    { the last few are looked at one after the other }
    repeat
      Inc(Pos);
      if C = Pos[-1] then
      begin
        { a final value stays to be read, any other one is where it goes on }
        if Pos[0] and 1 = 0 then
        begin
          Lead := Pos[0] shr 1;
          Inc(Pos);
          Lead := ReadValue(Lead);
          Inc(Pos, Lead);
        end;
        Exit(True);
      end;
      Dec(Count);
      Lead := Pos[0];
      Inc(Pos);
      SkipValue(Lead);
    until Count <= 1;
    { the last letter has no value behind it }
    Inc(Pos);
    Result := C = Pos[-1];
  end;

  function Next(C: LongInt): Boolean;
  var Node: LongInt;
  begin
    { in the middle of letters that follow each other }
    if Remaining >= 0 then
    begin
      Inc(Pos);
      Dec(Remaining);
      Exit(C = Pos[-1]);
    end;
    { a value may be before the next choice }
    while True do
    begin
      Node := Pos[0];
      Inc(Pos);
      if Node < MinLinearMatch then Exit(Choose(Node, C));
      if Node < MinValue then
      begin
        Remaining := Node - MinLinearMatch - 1;
        Inc(Pos);
        Exit(C = Pos[-1]);
      end;
      { final }
      if Node and 1 <> 0 then Exit(False);
      SkipValue(Node);
    end;
  end;

begin
  Result := 0;
  Prefix := 0;
  Pos := FTree;
  Remaining := -1;
  I := 0;
  while I < MaxLength do
  begin
    C := Letter(U16Next(P, I, MaxLength));
    Inc(Prefix);
    if (C < 0) or not Next(C) then Exit;
    { a word ends here }
    if (Remaining < 0) and (Pos[0] >= MinValue) then
    begin
      if Result < MaxWords then
      begin
        Units[Result] := I;
        Characters[Result] := Prefix;
        Inc(Result);
      end;
      { no longer word begins with this one }
      if Pos[0] and 1 <> 0 then Exit;
    end;
  end;
end;

{ --------------------------------------------- words from dictionaries --- }

type
  { the words that may begin somewhere, the longest first }
  TPossibleWord = record
    Count, Prefix, Offset, Mark, Current: SizeInt;
    Units, Characters: TDictionary.TLengths;
    { they are looked for at I, which goes behind the longest }
    function Candidates(Dictionary: TDictionary; P: PWideChar; var I: SizeInt; Limit: SizeInt): SizeInt;
    function AcceptMarked(var I: SizeInt): SizeInt;
    { to the next shorter one }
    function BackUp(var I: SizeInt): Boolean;
  end;

function TPossibleWord.Candidates(Dictionary: TDictionary; P: PWideChar; var I: SizeInt; Limit: SizeInt): SizeInt;
begin
  { the same place as the last time needs no new search }
  if I <> Offset then
  begin
    Offset := I;
    Count := Dictionary.Matches(P + I, Limit - I, Units, Characters, Prefix);
  end;
  { as if the longest one was right }
  if Count > 0 then Inc(I, Units[Count - 1]);
  Current := Count - 1;
  Mark := Current;
  Result := Count;
end;

function TPossibleWord.AcceptMarked(var I: SizeInt): SizeInt;
begin
  I := Offset + Units[Mark];
  Result := Units[Mark];
end;

function TPossibleWord.BackUp(var I: SizeInt): Boolean;
begin
  Result := Current > 0;
  if not Result then Exit;
  { the next shorter one }
  Dec(Current);
  I := Offset + Units[Current];
end;

{ belongs to the script and needs a dictionary }
function IsLetter(C: UChar32; Script: TDictionaryScript): Boolean;
begin
  Result := (u_lineBreak(C) = TLineBreak.SA) and (uscript_getScript(C) = ScriptOf[Script]);
end;

{ stays with what is before it }
function IsMarkOf(C: UChar32; Script: TDictionaryScript): Boolean;
begin
  Result := (C = $20) or IsLetter(C, Script) and IsMark(C);
end;

function CanBeginWord(C: UChar32; Script: TDictionaryScript): Boolean;
begin
  case Script of
    TDictionaryScript.Thai:
      { consonants, and vowels written before them }
      case C of
        $E01..$E2E, $E40..$E44: Exit(True);
      end;
    TDictionaryScript.Lao:
      case C of
        $E81..$EAE, $EDC..$EDD, $EC0..$EC4: Exit(True);
      end;
    TDictionaryScript.Burmese:
      case C of
        $1000..$102A: Exit(True);
      end;
    TDictionaryScript.Khmer:
      case C of
        $1780..$17B3: Exit(True);
      end;
  end;
  Result := False;
end;

function CanEndWord(C: UChar32; Script: TDictionaryScript): Boolean;
begin
  Result := IsLetter(C, Script);
  if not Result then Exit;
  case Script of
    TDictionaryScript.Thai:
      { vowels that need a consonant behind them }
      case C of
        $E31, $E40..$E44: Result := False;
      end;
    TDictionaryScript.Lao:
      case C of
        $EC0..$EC4: Result := False;
      end;
    TDictionaryScript.Khmer:
      { the next letter goes below it }
      if C = $17D2 then Result := False;
  else
    Result := True;
  end;
end;

{ Thai signs for "and so on" and for repeating }
const
  THAI_PAIYANNOI = $E2F;
  THAI_MAIYAMOK = $E46;

type
  TPositions = record
    A: array of SizeInt;
    N: SizeInt;
    procedure Add(X: SizeInt);
  end;

procedure TPositions.Add(X: SizeInt);
begin
  { room for more }
  if N = Length(A) then SetLength(A, 16 + 2 * N);
  A[N] := X;
  Inc(N);
end;

{ Of the words that fit, the longest is taken with which two more fit behind
  it. What is in no word goes to the word before it if that is short }
procedure DivideUp(Script: TDictionaryScript; P: PWideChar; Start, Limit: SizeInt; var Found: TPositions);
const
  WordsAhead = 3;
  CombineBelow = 3;
  MinSpan = 4;
var
  Dictionary: TDictionary; Words: array[0..WordsAhead - 1] of TPossibleWord; N, I, At, Remaining, Skipped, Old: SizeInt;
  Units, Characters, Count: SizeInt; Last, C: UChar32;

  function Peek: UChar32;
  var J: SizeInt;
  begin
    J := I;
    Result := U16Next(P, J, Limit);
  end;

  { of the present word: the longest with two behind it, or else with one }
  procedure MarkBest;
  begin
    if I >= Limit then Exit;
    repeat
      { a second word behind this one? }
      if Words[(N + 1) mod WordsAhead].Candidates(Dictionary, P, I, Limit) > 0 then
      begin
        Words[N mod WordsAhead].Mark := Words[N mod WordsAhead].Current;
        if I >= Limit then Exit;
        repeat
          { and a third? Then this one is good }
          if Words[(N + 2) mod WordsAhead].Candidates(Dictionary, P, I, Limit) > 0 then
          begin
            Words[N mod WordsAhead].Mark := Words[N mod WordsAhead].Current;
            Exit;
          end;
        until not Words[(N + 1) mod WordsAhead].BackUp(I);
      end;
    until not Words[N mod WordsAhead].BackUp(I);
  end;

  { the sign Sign, if it does not follow itself }
  procedure TakeSuffix;
  begin
    { a word follows, so the sign is not looked for }
    if Words[N mod WordsAhead].Candidates(Dictionary, P, I, Limit) > 0 then
    begin
      I := At + Units;
      Exit;
    end;
    C := Peek;
    if (C <> THAI_PAIYANNOI) and (C <> THAI_MAIYAMOK) then
    begin
      I := At + Units;
      Exit;
    end;
    { both are one unit, and there is a word before them }
    Last := Ord(P[I - 1]);
    { "and so on", at the end of a word }
    if (C = THAI_PAIYANNOI) and (Last <> THAI_PAIYANNOI) and (Last <> THAI_MAIYAMOK) then
    begin
      Inc(I);
      Inc(Units);
      if I < Limit then C := Peek else C := 0;
    end;
    { the sign for repeating }
    if (C = THAI_MAIYAMOK) and (P[I - 1] <> WideChar(THAI_MAIYAMOK)) then
    begin
      Inc(I);
      Inc(Units);
    end;
  end;

begin
  { too short to have two words in it }
  if Limit - Start < MinSpan + Ord(Script = TDictionaryScript.Thai) then Exit;
  Dictionary := GetDictionary(Script);
  { no word was looked for yet }
  for N := 0 to WordsAhead - 1 do
  begin
    Words[N] := Default(TPossibleWord);
    Words[N].Offset := -1;
  end;
  N := 0;
  I := Start;
  while I < Limit do
  begin
    At := I;
    Units := 0;
    Characters := 0;
    { all words that begin here }
    Count := Words[N mod WordsAhead].Candidates(Dictionary, P, I, Limit);
    if Count > 0 then
    begin
      { one of them, the best if there are several }
      if Count > 1 then MarkBest;
      Units := Words[N mod WordsAhead].AcceptMarked(I);
      Characters := Words[N mod WordsAhead].Characters[Words[N mod WordsAhead].Mark];
      Inc(N);
    end;
    { short, or nothing: does what follows belong to it? }
    if (I < Limit) and (Characters < CombineBelow) then
      if (Words[N mod WordsAhead].Candidates(Dictionary, P, I, Limit) <= 0) and
        ((Units = 0) or (Words[N mod WordsAhead].Prefix < CombineBelow)) then
      begin
        { up to where a word could end and one from the dictionary begins }
        Remaining := Limit - (At + Units);
        Skipped := 0;
        while True do
        begin
          Old := I;
          { one character more belongs to it }
          Last := U16Next(P, I, Limit);
          Inc(Skipped, I - Old);
          Dec(Remaining, I - Old);
          if Remaining <= 0 then Break;
          C := Peek;
          if CanEndWord(Last, Script) and CanBeginWord(C, Script) then
          begin
            Count := Words[(N + 1) mod WordsAhead].Candidates(Dictionary, P, I, Limit);
            I := At + Units + Skipped;
            if Count > 0 then Break;
          end;
        end;
        { a word that is in no dictionary }
        if Units <= 0 then Inc(N);
        Inc(Units, Skipped);
      end
      else
        I := At + Units;
    { never end before a mark }
    while (I < Limit) and IsMarkOf(Peek, Script) do
    begin
      Old := I;
      U16Next(P, I, Limit);
      Inc(Units, I - Old);
    end;
    { signs behind a Thai word belong to it }
    if (Script = TDictionaryScript.Thai) and (I < Limit) and (Units > 0) then TakeSuffix;
    if Units > 0 then Found.Add(At + Units);
  end;
  { the end of the range is known }
  if (Found.N > 0) and (Found.A[Found.N - 1] >= Limit) then Dec(Found.N);
end;

{ ----------------------------------------------------- TBreakIterator --- }

constructor TBreakIterator.Create(Rules: TBreakRules);
begin
  inherited Create;
  FData := GetBreakData(Rules);
  SetLength(FLookAhead, FData.FLookAheadCount);
  SetText(TStringView16.NoView);
end;

procedure TBreakIterator.SetText(const Text: TStringView16);
begin
  { the beginning is always an end }
  FText := Text.Data;
  FLength := Text.Len;
  FCount := 0;
  FIndex := 0;
  Add(0, 0);
end;

procedure TBreakIterator.Add(End_: SizeInt; Status: LongInt);
begin
  if FCount = Length(FEnds) then
  begin
    SetLength(FEnds, 16 + 2 * FCount);
    SetLength(FStatus, Length(FEnds));
  end;
  FEnds[FCount] := End_;
  FStatus[FCount] := Status;
  Inc(FCount);
end;

{ The end behind Start as the rules have it, or UBRK_DONE }
function TBreakIterator.HandleNext(Start: SizeInt; out Status: LongInt; out HasDictionary: Boolean): SizeInt;
type
  TMode = (AtStart, Run, AtEnd);
var
  I: SizeInt; C: UChar32; Row: ^System.Word; Category, State, Rule: LongWord; Mode: TMode;
begin
  Status := 0;
  HasDictionary := False;
  if Start >= FLength then Exit(UBRK_DONE);
  Result := Start;
  I := Start;
  { the first character, and the state to begin with }
  C := U16Next(FText, I, FLength);
  Row := @FData.FStates[StartState * FData.FRowLength];
  Mode := TMode.Run;
  Category := 0;
  if FData.FBeginsWithState then
  begin
    { some rules have to know where the text begins }
    Category := CategoryBegin;
    Mode := TMode.AtStart;
  end;
  while True do
  begin
    if C < 0 then
    begin
      { the end is a category of its own, once }
      if Mode = TMode.AtEnd then Break;
      Mode := TMode.AtEnd;
      Category := CategoryEnd;
    end;
    if Mode = TMode.Run then
    begin
      { the category of the character, and whether a dictionary will be needed }
      Category := FData.Category(C);
      if Category >= FData.FDictionaryStart then HasDictionary := True;
    end;
    { the next state }
    State := Row[NextState + Category];
    Row := @FData.FStates[State * FData.FRowLength];
    if Row[Accepting] = AcceptingUnconditional then
    begin
      { the text may end here, but perhaps also further on }
      if Mode <> TMode.AtStart then Result := I;
      Status := Row[Tags];
    end
    else if Row[Accepting] > AcceptingUnconditional then
      { the text that must follow is there; the end is before that }
      if FLookAhead[Row[Accepting]] >= 0 then
      begin
        Status := Row[Tags];
        Exit(FLookAhead[Row[Accepting]]);
      end;
    { a rule that looks ahead may end here, if the rest fits }
    Rule := Row[LookAhead];
    if Rule > AcceptingUnconditional then FLookAhead[Rule] := I;
    { no rule goes on }
    if State = StopState then Break;
    if Mode = TMode.Run then
    begin
      if I < FLength then C := U16Next(FText, I, FLength) else C := -1;
    end
    else if Mode = TMode.AtStart then Mode := TMode.Run;
  end;
  if Result = Start then
  begin
    { no rule fits: one character }
    U16Next(FText, Result, FLength);
    Status := 0;
  end;
end;

{ The words between two ends, from the dictionaries; False if there are none }
function TBreakIterator.FindWords(Start, Limit: SizeInt; Status: LongInt): Boolean;
var I, J, Begin_: SizeInt; C: UChar32; S, Script: TDictionaryScript; Known: Boolean; Other: UScriptCode;
  Found: TPositions;
begin
  if Limit - Start <= 1 then Exit(False);
  Found := Default(TPositions);
  I := Start;
  while I < Limit do
  begin
    { the first character that needs a dictionary }
    J := I;
    C := U16Next(FText, J, Limit);
    if FData.Category(C) < FData.FDictionaryStart then
    begin
      I := J;
      Continue;
    end;
    { which script it is, and whether there is a dictionary for it }
    Other := uscript_getScript(C);
    Known := False;
    Script := TDictionaryScript.Thai;
    for S in TDictionaryScript do
      if ScriptOf[S] = Other then
      begin
        Script := S;
        Known := True;
      end;
    { all that is in this script }
    Begin_ := I;
    repeat
      I := J;
      if I >= Limit then Break;
      C := U16Next(FText, J, Limit);
    until Known and not IsLetter(C, Script) or not Known and (uscript_getScript(C) <> Other);
    if Known then DivideUp(Script, FText, Begin_, I, Found);
  end;
  Result := Found.N > 0;
  { the words found, and the end that was there before }
  for I := 0 to Found.N - 1 do Add(Found.A[I], Status);
  if Result and (Limit > FEnds[FCount - 1]) then Add(Limit, Status);
end;

{ Finds more ends; False if there are no more }
function TBreakIterator.ReadOn: Boolean;
var From, End_: SizeInt; Status: LongInt; HasDictionary: Boolean;
begin
  { on from the last end that is known }
  From := FEnds[FCount - 1];
  End_ := HandleNext(From, Status, HasDictionary);
  Result := End_ <> UBRK_DONE;
  { words from a dictionary take the place of one long one }
  if Result and not (HasDictionary and FindWords(From, End_, Status)) then Add(End_, Status);
end;

{ to the last end that is not behind Position }
procedure TBreakIterator.Seek(Position: SizeInt);
var A, B, M: SizeInt;
begin
  { as far as Position, and then half of them each time }
  while (FEnds[FCount - 1] < Position) and ReadOn do;
  A := 0;
  B := FCount - 1;
  while A < B do
  begin
    M := (A + B + 1) shr 1;
    if FEnds[M] <= Position then A := M else B := M - 1;
  end;
  FIndex := A;
end;

{ to the beginning of the character, and into the text }
function TBreakIterator.Adjust(Position: SizeInt): SizeInt;
begin
  Result := Position;
  if Result > FLength then Exit(FLength);
  { not between the two halves of a surrogate pair }
  if (Result > 0) and (Result < FLength) and (Ord(FText[Result]) and $FC00 = $DC00) and
    (Ord(FText[Result - 1]) and $FC00 = $D800) then Dec(Result);
end;

function TBreakIterator.Current: SizeInt;
begin
  Result := FEnds[FIndex];
end;

function TBreakIterator.First: SizeInt;
begin
  FIndex := 0;
  Result := 0;
end;

function TBreakIterator.Last: SizeInt;
begin
  Seek(FLength);
  Result := Current;
end;

function TBreakIterator.Next: SizeInt;
begin
  { the next one may not have been looked for yet }
  if (FIndex = FCount - 1) and not ReadOn then Exit(UBRK_DONE);
  Inc(FIndex);
  Result := Current;
end;

function TBreakIterator.Previous: SizeInt;
begin
  if FIndex = 0 then Exit(UBRK_DONE);
  Dec(FIndex);
  Result := Current;
end;

function TBreakIterator.Following(Position: SizeInt): SizeInt;
begin
  if Position < 0 then Exit(First);
  { the last one up to there, and one more }
  Seek(Adjust(Position));
  Result := Next;
end;

function TBreakIterator.Preceding(Position: SizeInt): SizeInt;
begin
  if Position > FLength then Exit(Last);
  if Position <= 0 then
  begin
    First;
    Exit(UBRK_DONE);
  end;
  Position := Adjust(Position);
  Seek(Position);
  { it must be before Position, and not at it }
  if Current = Position then Result := Previous else Result := Current;
end;

function TBreakIterator.IsBoundary(Position: SizeInt): Boolean;
begin
  if Position < 0 then
  begin
    First;
    Exit(False);
  end;
  Seek(Adjust(Position));
  Result := Current = Position;
  { to the next one if there is none }
  if not Result then Next;
end;

function TBreakIterator.GetRuleStatus: LongInt;
var I: LongInt;
begin
  { the last of several }
  I := FStatus[FIndex];
  Result := FData.FStatusTable[I + FData.FStatusTable[I]];
end;

{ ----------------------------------------------------------- languages --- }

function Language(const Locale: RawByteString): RawByteString;
var I: SizeInt;
begin
  I := 1;
  { the letters before the hyphen }
  while (I <= Length(Locale)) and (Locale[I] in ['a'..'z', 'A'..'Z']) do Inc(I);
  Result := LowerCase(Copy(Locale, 1, I - 1));
end;

function LineBreakRules(const Locale: RawByteString; Strictness: TLineBreakStrictness): TBreakRules;
var L: RawByteString; Cj: Boolean;
begin
  L := Language(Locale);
  { Chinese, Japanese and Korean allow more }
  Cj := (L = 'zh') or (L = 'ja') or (L = 'ko');
  case Strictness of
    TLineBreakStrictness.Strict: Result := TBreakRules.Line;
    TLineBreakStrictness.Loose: if Cj then Result := TBreakRules.LineLooseCj else Result := TBreakRules.LineLoose;
    TLineBreakStrictness.Normal: if Cj then Result := TBreakRules.LineNormalCj else Result := TBreakRules.LineNormal;
  else
    { so it is in Chromium's data }
    if L = 'zh' then Result := TBreakRules.LineNormalCj else Result := TBreakRules.LineNormal;
  end;
end;

function SentenceBreakRules(const Locale: RawByteString): TBreakRules;
begin
  { Greek has another question mark }
  if Language(Locale) = 'el' then Result := TBreakRules.SentenceEl else Result := TBreakRules.Sentence;
end;

end.
