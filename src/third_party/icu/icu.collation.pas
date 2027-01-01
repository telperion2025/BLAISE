{ icu.collation - which of two texts comes first, in the order of a language. After ICU 78.3's collation.h,
  collationdata.*, collationdatareader.cpp, collationiterator.*, collationcompare.cpp, collationsettings.*,
  rulebasedcollator.cpp, ucol_res.cpp and ucharstrie.cpp in source/i18n and source/common. Copyright (C) 2016 and later:
  Unicode, Inc. and others. Pascal version copyright (c) 2026 Andrew Christison. Unicode License v3, see
  licences/icu.txt.

  How it works: every character has one or more collation elements. An element has 64 bits: 32 for the letter (the
  primary weight), 16 for its accents (secondary), and 16 for its case and variants (tertiary). Two texts are compared
  by the letters first. Only if all of these are equal, accents count, and then the case. The elements of the characters
  come from a table for all languages, coll/ucadata.icu, and from a small one that says what is different in a language.
  Some elements stand for several characters together, as for ch in Czech: that is a contraction.

  What is different here: only the comparing is ported. There are no sort keys, no search in texts, and no reading of
  rules, as the data hold tables that are made from them. The short way for Latin letters is not there either. It is
  only faster and gives the same. A text whose marks are not in their usual order is normalized as a whole and not
  piece by piece. }
unit icu.collation;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch advancedrecords}{$Q-}{$R-}

interface

type
  TCollationStrength = (kPrimary, kSecondary, kTertiary, kQuaternary);
  TCaseFirst = (kOff, kLower, kUpper);

  { what can be chosen for a comparison }
  TCollationOptions = record
    Strength: TCollationStrength;
    { the case counts even if the strength is less than tertiary }
    HasCaseLevel: Boolean;
    CaseFirst: TCaseFirst;
    { 2 comes before 10 }
    IsNumeric: Boolean;
    { spaces and punctuation do not count }
    IsShifted: Boolean;
  end;

  { UTrie2 with values of 32 bits: a table with a value for every character }
  TCodePointTable = record
  private
    Index: PWord;
    Data: PLongWord;
    HighStart, HighValue: LongInt;
  public
    procedure Open(P: PByte);
    function Get(C: LongInt): LongWord;
  end;

  PCollationData = ^TCollationData;
  TCollationData = record
    { of all languages. nil if this is it }
    Base: PCollationData;
    Trie: TCodePointTable;
    CE32s: PLongWord;
    CEs: PInt64;
    { beginnings and ends of contractions, as tries }
    Contexts: PWord;
    { the elements of the pieces of Korean syllables }
    JamoCE32s: PLongWord;
    { the first byte of all numbers if they are compared as numbers }
    NumericPrimary: LongWord;
    { characters that may belong to the one before them: a set as uset_serialize writes it }
    Unsafe: PWord;
    ScriptCount: LongInt;
    ScriptsIndex, ScriptStarts: PWord;
    function IsUnsafe(C: LongInt; IsNumeric: Boolean): Boolean;
    function IsDigit(C: LongInt): Boolean;
    function LastPrimaryForGroup(Group: LongInt): LongWord;
  end;

  { what a language has }
  TCollator = class
  private
    FOwn: TCollationData;
    { FOwn, or that of all languages if this one has nothing of its own }
    FData: PCollationData;
    FOptions: LongInt;
    { primary weights up to this one are spaces and punctuation }
    FVariableTop: LongWord;
    { scripts in another order: the first byte of a primary weight becomes another one. nil if there is none }
    FReorderTable: PByte;
    FReorderRanges: PLongWord;
    FMinHighNoReorder: LongWord;
    FLocale, FKind, FFoundKind: RawByteString;
    FNext: TCollator;
    procedure Read(P: PByte; Base: PCollationData);
    function Reorder(P: LongWord): LongWord;
  public
    { as the language has it }
    function DefaultOptions: TCollationOptions;
    { -1, 0 or 1 }
    function Compare(const Left, Right: UnicodeString; const Options: TCollationOptions): LongInt;
    { which order it is, as in phonebook. '' if it is the usual one of its language }
    property FoundKind: RawByteString read FFoundKind;
  end;

{ Locale is the name of the language in the data. Kind is as in phonebook,
  or '' for the usual order. If there is no such
  order, it is another one. The collator belongs to this unit and stays }
function CollatorFor(const Locale, Kind: RawByteString): TCollator;
{ the name of the usual order of a language, most often standard }
function DefaultCollation(const Locale: RawByteString): RawByteString;

implementation

uses
  base.strings.string_view, base.strings.utf_string_conversion_utils, icu.normalizer2, icu.uloc, icu.uresbund;

const
  { --- parts of collation elements --- }

  { between the fields of a record, U+FFFE }
  kMergeSeparatorPrimary = $02000000;
  { the usual accents and the usual case: none }
  kCommonSecAndTer = $05000500;
  kCommonSecondary = $05000000;
  kCommonTertiary = $0500;
  kCaseMask = $C000;
  kOnlyTertiaryMask = $3F3F;
  { the end of a text }
  kNoCEPrimary = 1;
  kNoCEWeight16 = $0100;
  kNoCE = Int64($101000100);
  kNoCE32 = 1;
  kUnassignedByte = $FE;

  { --- the values in the table. Those with a last byte from $C0 on are special, and the last four bits say how --- }

  kSpecialByte = $C0;
  kFallbackCE32 = LongWord($C0);
  kUnassignedCE32 = LongWord($FFFFFFFF);

  { ask the table for all languages }
  kFallbackTag = 0;
  { three bytes of a primary weight }
  kLongPrimaryTag = 1;
  kLongSecondaryTag = 2;
  { a letter and an accent }
  kLatinExpansionTag = 4;
  { several elements, in short and in full }
  kExpansion32Tag = 5;
  kExpansionTag = 6;
  { it depends on what is before the character, or behind it }
  kPrefixTag = 8;
  kContractionTag = 9;
  kDigitTag = 10;
  kU0000Tag = 11;
  kHangulTag = 12;
  kLeadSurrogateTag = 13;
  { many characters in a row have weights in a row }
  kOffsetTag = 14;
  kImplicitTag = 15;

  { bits of a contraction: one character alone is not in it, and marks may stand between its last ones }
  kContractSingleNoMatch = $100;
  kContractNextIsMark = $200;
  kContractTrailingMark = $400;
  { a syllable whose pieces are all simple }
  kNoSpecialJamo = $100;

  { --- the numbers at the start of the data: where things are --- }

  kIndexesLength = 0;
  kOptionsIndex = 1;
  kJamoStart = 4;
  kReorderCodes = 5;
  kReorderTable = 6;
  kTrie = 7;
  kCEsOffset = 9;
  kCE32sOffset = 11;
  kContextsOffset = 13;
  kUnsafeOffset = 14;
  kScriptsOffset = 16;

  { --- options as bits, as they are in the data --- }

  kNumericBit = 2;
  kShiftedBit = 4;
  kAlternateMask = $C;
  kMaxVariableShift = 4;
  kMaxVariableMask = $70;
  kUpperFirstBit = $100;
  kCaseFirstBit = $200;
  kCaseLevelBit = $400;
  { accents count from the end of a word, as in Canadian French }
  kBackwardBit = $800;
  kStrengthShift = 12;

{ --- the table for characters --- }

procedure TCodePointTable.Open(P: PByte);
var
  IndexLength, DataLength: LongInt;
begin
  { behind Tri2 and the options }
  IndexLength := PWord(P)[3];
  DataLength := LongInt(PWord(P)[4]) shl 2;
  HighStart := LongInt(PWord(P)[7]) shl 11;
  Index := PWord(P + 16);
  Data := PLongWord(Index + IndexLength);
  { all characters from HighStart on have the same value, which is near the end }
  HighValue := DataLength - 4;
end;

function TCodePointTable.Get(C: LongInt): LongWord;
var
  Block: LongInt;
begin
  if C < $D800 then
    Block := Index[C shr 5]
  else if C < $DC00 then
    { a half pair alone has another value than one in a pair }
    Block := Index[(C shr 5) + ($800 - ($D800 shr 5))]
  else if C < $10000 then
    Block := Index[C shr 5]
  else if C >= HighStart then
    Exit(Data[HighValue])
  else
    Block := Index[Index[($840 - $20) + (C shr 11)] + ((C shr 5) and $3F)];
  Result := Data[(Block shl 2) + (C and $1F)];
end;

{ --- values --- }

function IsSpecial(V: LongWord): Boolean; inline;
begin
  Result := (V and $FF) >= kSpecialByte;
end;

function TagOf(V: LongWord): LongInt; inline;
begin
  Result := V and $F;
end;

function IndexOf(V: LongWord): LongInt; inline;
begin
  Result := V shr 13;
end;

function LengthOf(V: LongWord): LongInt; inline;
begin
  Result := (V shr 8) and 31;
end;

{ an element with only a primary weight }
function MakeCE(Primary: LongWord): Int64; inline;
begin
  Result := Int64((QWord(Primary) shl 32) or kCommonSecAndTer);
end;

{ ppppsstt becomes pppp0000ss00tt00 }
function SimpleCE(V: LongWord): Int64; inline;
begin
  Result := Int64((QWord(V and $FFFF0000) shl 32) or (QWord(V and $FF00) shl 16) or ((V and $FF) shl 8));
end;

{ ceFromCE32: V is simple or long }
function CEOf(V: LongWord): Int64;
begin
  if not IsSpecial(V) then
    Result := SimpleCE(V)
  else if TagOf(V) = kLongPrimaryTag then
    Result := MakeCE(V and $FFFFFF00)
  else
    Result := V and $FFFFFF00;
end;

{ getCEFromOffsetCE32. Data has the weight of a first character, and how far apart the following ones are }
function OffsetCE(C: LongInt; Data: Int64): Int64;
var
  Primary, P: LongWord;
  Lower, Offset: LongInt;
begin
  Primary := LongWord(QWord(Data) shr 32);
  Lower := LongInt(LongWord(QWord(Data) and $FFFFFFFF));
  Offset := (C - (Lower shr 8)) * (Lower and $7F) + LongInt((Primary shr 8) and $FF) - 2;
  { weights are numbers whose digits are bytes, but not all bytes are used }
  P := LongWord(Offset mod 254 + 2) shl 8;
  Offset := Offset div 254;
  if Lower and $80 <> 0 then
  begin
    Inc(Offset, LongInt((Primary shr 16) and $FF) - 4);
    P := P or (LongWord(Offset mod 251 + 4) shl 16);
    Offset := Offset div 251;
  end
  else
  begin
    Inc(Offset, LongInt((Primary shr 16) and $FF) - 2);
    P := P or (LongWord(Offset mod 254 + 2) shl 16);
    Offset := Offset div 254;
  end;
  Result := MakeCE(P or ((Primary and $FF000000) + (LongWord(Offset) shl 24)));
end;

{ unassignedCEFromCodePoint: characters that are not in the table come after all others, by their numbers }
function UnassignedCE(C: LongInt): Int64;
var
  P: LongWord;
begin
  Inc(C);
  P := 2 + (C mod 18) * 14;
  C := C div 18;
  P := P or (LongWord(2 + C mod 254) shl 8);
  C := C div 254;
  P := P or (LongWord(4 + C mod 251) shl 16);
  Result := MakeCE(P or (LongWord(kUnassignedByte) shl 24));
end;

{ --- tries for texts --- }

type
  TTrieAnswer = (kNoMatch, kNoValue, kFinalValue, kValue);

  { UCharsTrie: the state while a trie is followed, character by character }
  TCharsTrie = record
    Start, Pos: PWord;
    { of a piece without branches, minus 1 }
    Remaining: LongInt;
    procedure Open(P: PWord);
    procedure Reset;
    function Next(C: LongWord): TTrieAnswer;
    function NextCodePoint(C: LongInt): TTrieAnswer;
    function Value: LongWord;
  private
    function Branch(P: PWord; Length: LongInt; C: LongWord): TTrieAnswer;
    function AnswerAt(P: PWord): TTrieAnswer;
  end;

const
  { nodes of up to 5 branches are searched one by one }
  kMaxLinearBranches = 5;
  kMinLinearMatch = $30;
  kMinValueLead = $40;
  kFinalBit = $8000;
  { how long a number is depends on its first piece. There are three ways to write them, and each has two limits }
  kTwoUnitValue = $4000;
  kThreeUnitValue = $7FFF;
  kTwoUnitNodeValue = $4040;
  kThreeUnitNodeValue = $7FC0;
  kTwoUnitDelta = $FC00;
  kThreeUnitDelta = $FFFF;

function JumpByDelta(P: PWord): PWord;
var
  Delta: LongInt;
begin
  Delta := P^;
  Inc(P);
  if Delta = kThreeUnitDelta then
  begin
    Delta := (LongInt(P[0]) shl 16) or P[1];
    Inc(P, 2);
  end
  else if Delta >= kTwoUnitDelta then
  begin
    Delta := ((Delta - kTwoUnitDelta) shl 16) or P^;
    Inc(P);
  end;
  Result := P + Delta;
end;

function SkipDelta(P: PWord): PWord;
begin
  Result := P + 1;
  if P^ = kThreeUnitDelta then
    Inc(Result, 2)
  else if P^ >= kTwoUnitDelta then
    Inc(Result);
end;

{ Lead is what stands before P, without the bit for the end }
function ReadValue(P: PWord; Lead: LongInt): LongWord;
begin
  if Lead < kTwoUnitValue then
    Result := Lead
  else if Lead < kThreeUnitValue then
    Result := (LongWord(Lead - kTwoUnitValue) shl 16) or P^
  else
    Result := (LongWord(P[0]) shl 16) or P[1];
end;

function SkipValue(P: PWord; Lead: LongInt): PWord;
begin
  Result := P;
  if Lead >= kThreeUnitValue then
    Inc(Result, 2)
  else if Lead >= kTwoUnitValue then
    Inc(Result);
end;

{ the same in a node that also has something behind it }
function ReadNodeValue(P: PWord; Lead: LongInt): LongWord;
begin
  if Lead < kTwoUnitNodeValue then
    Result := (Lead shr 6) - 1
  else if Lead < kThreeUnitNodeValue then
    Result := (LongWord((Lead and $7FC0) - kTwoUnitNodeValue) shl 10) or P^
  else
    Result := (LongWord(P[0]) shl 16) or P[1];
end;

function SkipNodeValue(P: PWord; Lead: LongInt): PWord;
begin
  Result := P;
  if Lead >= kThreeUnitNodeValue then
    Inc(Result, 2)
  else if Lead >= kTwoUnitNodeValue then
    Inc(Result);
end;

procedure TCharsTrie.Open(P: PWord);
begin
  Start := P;
  Reset;
end;

procedure TCharsTrie.Reset;
begin
  Pos := Start;
  Remaining := -1;
end;

{ what is known at the node P }
function TCharsTrie.AnswerAt(P: PWord): TTrieAnswer;
begin
  if P^ < kMinValueLead then
    Result := TTrieAnswer.kNoValue
  else if P^ and kFinalBit <> 0 then
    Result := TTrieAnswer.kFinalValue
  else
    Result := TTrieAnswer.kValue;
end;

function TCharsTrie.Branch(P: PWord; Length: LongInt; C: LongWord): TTrieAnswer;
var
  Node, Delta: LongInt;
begin
  if Length = 0 then
  begin
    Length := P^;
    Inc(P);
  end;
  Inc(Length);
  { halves until only a few are left }
  while Length > kMaxLinearBranches do
  begin
    if C < P^ then
    begin
      Length := Length shr 1;
      P := JumpByDelta(P + 1);
    end
    else
    begin
      Length := Length - Length shr 1;
      P := SkipDelta(P + 1);
    end;
  end;
  repeat
    if C = P^ then
    begin
      Inc(P);
      Node := P^;
      if Node and kFinalBit <> 0 then
        Result := TTrieAnswer.kFinalValue
      else
      begin
        { the number says how far it is to where it goes on }
        Inc(P);
        Delta := LongInt(ReadValue(P, Node));
        P := SkipValue(P, Node) + Delta;
        Result := AnswerAt(P);
      end;
      Pos := P;
      Exit;
    end;
    Dec(Length);
    Inc(P);
    P := SkipValue(P + 1, P^ and $7FFF);
  until Length <= 1;
  { the last one needs no number, as what follows stands right behind it }
  if C = P^ then
  begin
    Pos := P + 1;
    Exit(AnswerAt(Pos));
  end;
  Pos := nil;
  Result := TTrieAnswer.kNoMatch;
end;

function TCharsTrie.Next(C: LongWord): TTrieAnswer;
var
  P: PWord;
  Node: LongInt;
begin
  if Pos = nil then
    Exit(TTrieAnswer.kNoMatch);
  P := Pos;
  if Remaining < 0 then
  begin
    Node := P^;
    Inc(P);
    while Node >= kMinValueLead do
    begin
      if Node and kFinalBit <> 0 then
      begin
        Pos := nil;
        Exit(TTrieAnswer.kNoMatch);
      end;
      P := SkipNodeValue(P, Node);
      Node := Node and $3F;
    end;
    if Node < kMinLinearMatch then
      Exit(Branch(P, Node, C));
    Remaining := Node - kMinLinearMatch;
  end;
  { in a row of characters }
  if C <> P^ then
  begin
    Pos := nil;
    Exit(TTrieAnswer.kNoMatch);
  end;
  Inc(P);
  Dec(Remaining);
  Pos := P;
  if Remaining < 0 then
    Result := AnswerAt(P)
  else
    Result := TTrieAnswer.kNoValue;
end;

function TCharsTrie.NextCodePoint(C: LongInt): TTrieAnswer;
begin
  if C < $10000 then
    Exit(Next(C));
  Result := Next($D7C0 + (C shr 10));
  if Result in [TTrieAnswer.kNoValue, TTrieAnswer.kValue] then
    Result := Next($DC00 or (C and $3FF))
  else
    Result := TTrieAnswer.kNoMatch;
end;

function TCharsTrie.Value: LongWord;
begin
  if Pos^ and kFinalBit <> 0 then
    Result := ReadValue(Pos + 1, Pos^ and $7FFF)
  else
    Result := ReadNodeValue(Pos + 1, Pos^);
end;

{ --- marks --- }

{ getFCD16: the combining class of the first character that C is made of in the high byte, and that of the last one }
function ClassesOf(C: LongInt): LongInt;
var
  A, B, First, Last: UChar32;
begin
  if C < $C0 then
    Exit(0);
  { some that are marks themselves are made of two }
  if C < $300 then
    First := 0
  else
    First := GetCombiningClass(C);
  Last := First;
  if GetRawDecomposition(C, A, B) then
  begin
    First := ClassesOf(A) shr 8;
    if B <> 0 then
      Last := ClassesOf(B) and $FF
    else
      Last := ClassesOf(A) and $FF;
  end;
  Result := (First shl 8) or Last;
end;

function CodePointAt(const S: UnicodeString; Position: SizeInt): LongInt; inline;
begin
  Result := Ord(S[Position]);
  if (Result and $FC00 = $D800) and (Position < Length(S)) and (Ord(S[Position + 1]) and $FC00 = $DC00) then
    Result := ((Result - $D7C0) shl 10) or (Ord(S[Position + 1]) and $3FF);
end;

{ whether all marks stand in the order in which they are in NFD, if one takes the characters apart }
function IsInOrder(const S: UnicodeString): Boolean;
var
  I: SizeInt;
  Previous, Classes: LongInt;
  C: LongInt;
begin
  Previous := 0;
  I := 1;
  while I <= Length(S) do
  begin
    if S[I] < #$C0 then
    begin
      Previous := 0;
      Inc(I);
      Continue;
    end;
    C := CodePointAt(S, I);
    Classes := ClassesOf(C);
    if (Classes > $FF) and (Previous > Classes shr 8) then
      Exit(False);
    { these vowels of Tibetan are always taken apart }
    if (C = $F73) or (C = $F75) or (C = $F81) then
      Exit(False);
    Previous := Classes and $FF;
    Inc(I, 1 + Ord(C > $FFFF));
  end;
  Result := True;
end;

{ --- the data --- }

function TCollationData.IsDigit(C: LongInt): Boolean;
var
  V: LongWord;
begin
  if C < $660 then
    Exit((C >= Ord('0')) and (C <= Ord('9')));
  V := Trie.Get(C);
  Result := IsSpecial(V) and (TagOf(V) = kDigitTag);
end;

{ whether C is in a set that is a list of numbers: those where it begins and those where it ends, in turn }
function IsInSet(P: PWord; C: LongInt): Boolean;
var
  Total, Small, First, Last, Middle: LongInt;

  { how far the list is up to C }
  function Limit(Index: LongInt): LongInt;
  begin
    if Index < Small then
      Result := P[Index]
    else
      Result := (LongInt(P[Small + 2 * (Index - Small)]) shl 16) or P[Small + 2 * (Index - Small) + 1];
  end;

begin
  Total := P^ and $7FFF;
  Small := Total;
  if P^ and $8000 <> 0 then
  begin
    { numbers above $FFFF are there too, and take two places each }
    Small := P[1];
    Inc(P);
  end;
  Inc(P);
  First := 0;
  Last := Small + (Total - Small) div 2;
  while First < Last do
  begin
    Middle := (First + Last) div 2;
    if Limit(Middle) <= C then
      First := Middle + 1
    else
      Last := Middle;
  end;
  Result := Odd(First);
end;

{ whether a comparison may not begin at this character, as what is before it changes its elements }
function TCollationData.IsUnsafe(C: LongInt; IsNumeric: Boolean): Boolean;
begin
  if (Unsafe <> nil) and IsInSet(Unsafe, C) then
    Exit(True);
  if Base <> nil then
    Exit(Base.IsUnsafe(C, False) or (IsNumeric and IsDigit(C)));
  Result := (C and $F800 = $D800) or (ClassesOf(C) > $FF) or (IsNumeric and IsDigit(C));
end;

function TCollationData.LastPrimaryForGroup(Group: LongInt): LongWord;
var
  Index: LongInt;
begin
  { the groups for spaces, punctuation and so on stand behind the scripts }
  Index := ScriptsIndex[ScriptCount + Group];
  if Index = 0 then
    Exit(0);
  Result := (LongWord(ScriptStarts[Index + 1]) shl 16) - 1;
end;

{ --- the elements of a text --- }

type
  TCodePoints = array of LongInt;

  { CollationIterator: gives the elements of a text one after another, and keeps them for the other levels }
  TElements = record
    Data: PCollationData;
    Text: UnicodeString;
    { the next character }
    Pos: SizeInt;
    IsNumeric: Boolean;
    CEs: array of Int64;
    Count, Next: LongInt;
    { --- SkippedState: marks that a contraction has left out, which come after it. Old ones are read instead of the
      text, New ones are being found --- }
    HasSkipped: Boolean;
    Old, New: TCodePoints;
    OldCount, NewCount, SkippedPos, NewAtMatch: LongInt;
    TrieState: TCharsTrie;
    procedure Open(AData: PCollationData; const AText: UnicodeString; Start: SizeInt; ANumeric: Boolean);
    function NextCE: Int64;
    procedure SetCurrent(CE: Int64);
  private
    procedure Append(CE: Int64);
    function NextChar: LongInt;
    procedure Forward(Number: LongInt);
    procedure Back(Number: LongInt);
    function PreviousChar: LongInt;
    procedure AppendFor(D: PCollationData; C: LongInt; V: LongWord);
    function ForPrefix(D: PCollationData; V: LongWord): LongWord;
    function NextUnskipped: LongInt;
    procedure BackUnskipped(Number: LongInt);
    function ForContraction(D: PCollationData; V: LongWord; P: PWord; Found: LongWord; C: LongInt): LongWord;
    function ForDivided(D: PCollationData; var Suffixes: TCharsTrie; Found: LongWord; LookAhead, C: LongInt): LongWord;
    procedure Skip(C: LongInt);
    procedure ReplaceMatch;
    procedure AppendNumber(V: LongWord);
    procedure AppendDigits(const Digits: RawByteString);
  end;

procedure TElements.Open(AData: PCollationData; const AText: UnicodeString; Start: SizeInt; ANumeric: Boolean);
begin
  Data := AData;
  Text := AText;
  Pos := Start;
  IsNumeric := ANumeric;
  Count := 0;
  Next := 0;
  HasSkipped := False;
  OldCount := 0;
  SkippedPos := 0;
end;

procedure TElements.Append(CE: Int64);
begin
  if Count = Length(CEs) then
    SetLength(CEs, 2 * Count + 32);
  CEs[Count] := CE;
  Inc(Count);
end;

{ -1 at the end }
function TElements.NextChar: LongInt;
begin
  if Pos > Length(Text) then
    Exit(-1);
  Result := CodePointAt(Text, Pos);
  Inc(Pos, 1 + Ord(Result > $FFFF));
end;

function TElements.PreviousChar: LongInt;
begin
  if Pos <= 1 then
    Exit(-1);
  Dec(Pos);
  if (Ord(Text[Pos]) and $FC00 = $DC00) and (Pos > 1) and (Ord(Text[Pos - 1]) and $FC00 = $D800) then
    Dec(Pos);
  Result := CodePointAt(Text, Pos);
end;

procedure TElements.Forward(Number: LongInt);
begin
  while (Number > 0) and (NextChar >= 0) do
    Dec(Number);
end;

procedure TElements.Back(Number: LongInt);
begin
  while (Number > 0) and (PreviousChar >= 0) do
    Dec(Number);
end;

function TElements.NextCE: Int64;
var
  C: LongInt;
  V: LongWord;
  D: PCollationData;
begin
  if Next = Count then
  begin
    C := NextChar;
    if C < 0 then
      Append(kNoCE)
    else
    begin
      D := Data;
      V := D.Trie.Get(C);
      if V = kFallbackCE32 then
      begin
        D := D.Base;
        V := D.Trie.Get(C);
      end;
      if not IsSpecial(V) then
        Append(SimpleCE(V))
      else
        AppendFor(D, C, V);
    end;
  end;
  Result := CEs[Next];
  Inc(Next);
end;

procedure TElements.SetCurrent(CE: Int64);
begin
  CEs[Next - 1] := CE;
end;

{ appendCEsFromCE32: V is the value of C in D. C is -1 for a piece of a Korean syllable }
procedure TElements.AppendFor(D: PCollationData; C: LongInt; V: LongWord);
var
  I, NextC, L, Vowel, T: LongInt;
  P: PWord;
  Usual: LongWord;
begin
  while IsSpecial(V) do
    case TagOf(V) of
      kLongPrimaryTag, kLongSecondaryTag:
        begin
          Append(CEOf(V));
          Exit;
        end;
      kLatinExpansionTag:
        begin
          Append(Int64((QWord(V and $FF000000) shl 32) or kCommonSecondary or ((V and $FF0000) shr 8)));
          Append(Int64((V and $FF00) shl 16) or kCommonTertiary);
          Exit;
        end;
      kExpansion32Tag:
        begin
          for I := 0 to LengthOf(V) - 1 do
            Append(CEOf(D.CE32s[IndexOf(V) + I]));
          Exit;
        end;
      kExpansionTag:
        begin
          for I := 0 to LengthOf(V) - 1 do
            Append(D.CEs[IndexOf(V) + I]);
          Exit;
        end;
      kPrefixTag:
        begin
          Back(1);
          V := ForPrefix(D, V);
          Forward(1);
        end;
      kContractionTag:
        begin
          P := D.Contexts + IndexOf(V);
          { if nothing follows that belongs to it }
          Usual := (LongWord(P[0]) shl 16) or P[1];
          NextC := NextUnskipped;
          if (NextC >= 0) and (V and kContractNextIsMark <> 0) and (ClassesOf(NextC) <= $FF) then
          begin
            { only marks could follow, and this is none }
            BackUnskipped(1);
            NextC := -1;
          end;
          if NextC < 0 then
            V := Usual
          else
          begin
            V := ForContraction(D, V, P + 2, Usual, NextC);
            { all is done already }
            if V = kNoCE32 then
              Exit;
          end;
        end;
      kDigitTag:
        begin
          if IsNumeric then
          begin
            AppendNumber(V);
            Exit;
          end;
          V := D.CE32s[IndexOf(V)];
        end;
      kU0000Tag: V := D.CE32s[0];
      kHangulTag:
        begin
          Dec(C, $AC00);
          T := C mod 28;
          Vowel := C div 28 mod 21;
          L := C div (28 * 21);
          if V and kNoSpecialJamo <> 0 then
          begin
            Append(CEOf(D.JamoCE32s[L]));
            Append(CEOf(D.JamoCE32s[19 + Vowel]));
            if T <> 0 then
              Append(CEOf(D.JamoCE32s[39 + T]));
            Exit;
          end;
          AppendFor(D, -1, D.JamoCE32s[L]);
          AppendFor(D, -1, D.JamoCE32s[19 + Vowel]);
          if T = 0 then
            Exit;
          V := D.JamoCE32s[39 + T];
          C := -1;
        end;
      { half a pair alone }
      kLeadSurrogateTag: V := kUnassignedCE32;
      kOffsetTag:
        begin
          Append(OffsetCE(C, D.CEs[IndexOf(V)]));
          Exit;
        end;
      kImplicitTag:
        begin
          Append(UnassignedCE(C));
          Exit;
        end;
    else
      { no table has these }
      Exit;
    end;
  Append(SimpleCE(V));
end;

{ getCE32FromPrefix: looks at the characters before the one at Pos }
function TElements.ForPrefix(D: PCollationData; V: LongWord): LongWord;
var
  P: PWord;
  Prefixes: TCharsTrie;
  Answer: TTrieAnswer;
  C, LookBehind: LongInt;
begin
  P := D.Contexts + IndexOf(V);
  Result := (LongWord(P[0]) shl 16) or P[1];
  Prefixes.Open(P + 2);
  LookBehind := 0;
  repeat
    C := PreviousChar;
    if C < 0 then
      Break;
    Inc(LookBehind);
    Answer := Prefixes.NextCodePoint(C);
    if Answer in [TTrieAnswer.kFinalValue, TTrieAnswer.kValue] then
      Result := Prefixes.Value;
  until not (Answer in [TTrieAnswer.kNoValue, TTrieAnswer.kValue]);
  Forward(LookBehind);
end;

{ --- contractions --- }

{ nextSkippedCodePoint: from those that were left out, and then from the text }
function TElements.NextUnskipped: LongInt;
begin
  if HasSkipped and (SkippedPos < OldCount) then
  begin
    Result := Old[SkippedPos];
    Inc(SkippedPos);
    Exit;
  end;
  Result := NextChar;
  if HasSkipped and (OldCount > 0) and (Result >= 0) then
    Inc(SkippedPos);
end;

procedure TElements.BackUnskipped(Number: LongInt);
var
  Beyond: LongInt;
begin
  if HasSkipped and (OldCount > 0) then
  begin
    { those that came from the text go back there }
    Beyond := SkippedPos - OldCount;
    Dec(SkippedPos, Number);
    if Beyond <= 0 then
      Exit;
    if Beyond < Number then
      Number := Beyond;
  end;
  Back(Number);
end;

procedure TElements.Skip(C: LongInt);
begin
  if NewCount = Length(New) then
    SetLength(New, 2 * NewCount + 8);
  New[NewCount] := C;
  Inc(NewCount);
end;

{ what has been read is replaced by what was left out of it before the last match }
procedure TElements.ReplaceMatch;
var
  Rest: TCodePoints;
  I, RestCount: LongInt;
begin
  RestCount := OldCount - SkippedPos;
  if RestCount < 0 then
    RestCount := 0;
  Rest := nil;
  SetLength(Rest, NewAtMatch + RestCount);
  for I := 0 to NewAtMatch - 1 do
    Rest[I] := New[I];
  for I := 0 to RestCount - 1 do
    Rest[NewAtMatch + I] := Old[SkippedPos + I];
  Old := Rest;
  OldCount := Length(Rest);
  SkippedPos := 0;
end;

{ nextCE32FromContraction. P is the trie of what may follow, Found the value if nothing does, and C the character
  behind the first one }
function TElements.ForContraction(D: PCollationData; V: LongWord; P: PWord; Found: LongWord; C: LongInt): LongWord;
var
  { characters that were read, and how many since the last match }
  LookAhead, SinceMatch, NextC: LongInt;
  Suffixes: TCharsTrie;
  Answer: TTrieAnswer;
begin
  LookAhead := 1;
  SinceMatch := 1;
  Suffixes.Open(P);
  if HasSkipped and (OldCount > 0) then
    TrieState := Suffixes;
  Answer := Suffixes.NextCodePoint(C);
  repeat
    if Answer in [TTrieAnswer.kFinalValue, TTrieAnswer.kValue] then
    begin
      Found := Suffixes.Value;
      if Answer = TTrieAnswer.kFinalValue then
        Exit(Found);
      C := NextUnskipped;
      if C < 0 then
        Exit(Found);
      if HasSkipped and (OldCount > 0) then
        TrieState := Suffixes;
      SinceMatch := 1;
    end
    else
    begin
      NextC := -1;
      if Answer <> TTrieAnswer.kNoMatch then
        NextC := NextUnskipped;
      if NextC < 0 then
      begin
        { marks may stand between, if they go to another place than the one that is wanted }
        if (V and kContractTrailingMark <> 0) and ((V and kContractSingleNoMatch = 0) or (SinceMatch < LookAhead)) then
        begin
          if SinceMatch > 1 then
          begin
            { back to the first character behind the match }
            BackUnskipped(SinceMatch);
            C := NextUnskipped;
            Dec(LookAhead, SinceMatch - 1);
            SinceMatch := 1;
          end;
          if ClassesOf(C) > $FF then
            Exit(ForDivided(D, Suffixes, Found, LookAhead, C));
        end;
        Break;
      end;
      C := NextC;
      Inc(SinceMatch);
    end;
    Inc(LookAhead);
    Answer := Suffixes.NextCodePoint(C);
  until False;
  BackUnskipped(SinceMatch);
  Result := Found;
end;

{ nextCE32FromDiscontiguousContraction: C did not match, but it is a mark, and one of the marks behind it may }
function TElements.ForDivided(D: PCollationData; var Suffixes: TCharsTrie; Found: LongWord; LookAhead, C: LongInt):
  LongWord;
var
  Classes, NextC, SinceMatch, I: LongInt;
  PreviousClass: Byte;
  Answer: TTrieAnswer;
  IsFirst: Boolean;
begin
  Result := Found;
  Classes := ClassesOf(C);
  NextC := NextUnskipped;
  if NextC < 0 then
  begin
    { there is nothing behind it }
    BackUnskipped(1);
    Exit;
  end;
  Inc(LookAhead);
  PreviousClass := Classes and $FF;
  Classes := ClassesOf(NextC);
  if Classes <= $FF then
  begin
    { the next one is no mark }
    BackUnskipped(2);
    Exit;
  end;
  if not HasSkipped or (OldCount = 0) then
  begin
    HasSkipped := True;
    { the trie as it was before C }
    Suffixes.Reset;
    if LookAhead > 2 then
    begin
      Back(LookAhead);
      Suffixes.NextCodePoint(NextChar);
      for I := 3 to LookAhead - 1 do
        Suffixes.NextCodePoint(NextChar);
      Forward(2);
    end;
    TrieState := Suffixes;
  end
  else
    Suffixes := TrieState;
  NewCount := 0;
  NewAtMatch := 0;
  Skip(C);
  SinceMatch := 2;
  C := NextC;
  repeat
    Answer := TTrieAnswer.kNoMatch;
    { a mark of the same class cannot move before the other }
    if PreviousClass < Classes shr 8 then
      Answer := Suffixes.NextCodePoint(C);
    if Answer in [TTrieAnswer.kFinalValue, TTrieAnswer.kValue] then
    begin
      Result := Suffixes.Value;
      SinceMatch := 0;
      NewAtMatch := NewCount;
      if Answer = TTrieAnswer.kFinalValue then
        Break;
      TrieState := Suffixes;
    end
    else
    begin
      Skip(C);
      Suffixes := TrieState;
      PreviousClass := Classes and $FF;
    end;
    C := NextUnskipped;
    if C < 0 then
      Break;
    Inc(SinceMatch);
    Classes := ClassesOf(C);
  until Classes <= $FF;
  BackUnskipped(SinceMatch);
  IsFirst := OldCount = 0;
  ReplaceMatch;
  if not IsFirst or (OldCount = 0) then
    Exit;
  { now the elements of those that were left out, which may have contractions themselves }
  C := -1;
  repeat
    AppendFor(D, C, Result);
    if SkippedPos >= OldCount then
      Break;
    C := Old[SkippedPos];
    Inc(SkippedPos);
    D := Data;
    Result := D.Trie.Get(C);
    if Result = kFallbackCE32 then
    begin
      D := D.Base;
      Result := D.Trie.Get(C);
    end;
  until False;
  OldCount := 0;
  SkippedPos := 0;
  Result := kNoCE32;
end;

{ --- numbers --- }

{ appendNumericCEs: V is the value of the first digit }
procedure TElements.AppendNumber(V: LongWord);
var
  Digits: RawByteString;
  C: LongInt;
  First, Count_: SizeInt;
begin
  Digits := '';
  repeat
    Digits := Digits + AnsiChar((V shr 8) and $F);
    C := NextChar;
    if C < 0 then
      Break;
    V := Data.Trie.Get(C);
    if V = kFallbackCE32 then
      V := Data.Base.Trie.Get(C);
    if not IsSpecial(V) or (TagOf(V) <> kDigitTag) then
    begin
      Back(1);
      Break;
    end;
  until False;
  First := 1;
  repeat
    { zeros in front do not count }
    while (First < Length(Digits)) and (Digits[First] = #0) do
      Inc(First);
    Count_ := Length(Digits) - First + 1;
    if Count_ > 254 then
      Count_ := 254;
    AppendDigits(System.Copy(Digits, First, Count_));
    Inc(First, Count_);
  until First > Length(Digits);
end;

{ appendNumericSegmentCEs: a longer number has a larger first byte, so it comes later }
procedure TElements.AppendDigits(const Digits: RawByteString);
var
  Value, I, Last, Shift: LongInt;
  Primary, Pair: LongWord;
begin
  Last := Length(Digits);
  if Last <= 7 then
  begin
    Value := 0;
    for I := 1 to Last do
      Value := Value * 10 + Ord(Digits[I]);
    { one byte for the smallest numbers }
    if Value < 74 then
    begin
      Append(MakeCE(Data.NumericPrimary or (LongWord(2 + Value) shl 16)));
      Exit;
    end;
    Dec(Value, 74);
    if Value < 40 * 254 then
    begin
      Append(MakeCE(Data.NumericPrimary or (LongWord(76 + Value div 254) shl 16) or
        (LongWord(2 + Value mod 254) shl 8)));
      Exit;
    end;
    Dec(Value, 40 * 254);
    if Value < 16 * 254 * 254 then
    begin
      Append(MakeCE(Data.NumericPrimary or LongWord(2 + Value mod 254) or
        (LongWord(2 + Value div 254 mod 254) shl 8) or (LongWord(116 + Value div (254 * 254) mod 254) shl 16)));
      Exit;
    end;
  end;
  { two digits in a byte, behind a byte that says how many bytes there are }
  Primary := Data.NumericPrimary or (LongWord(132 - 4 + (Last + 1) div 2) shl 16);
  while (Digits[Last] = #0) and (Digits[Last - 1] = #0) do
    Dec(Last, 2);
  if Odd(Last) then
  begin
    Pair := Ord(Digits[1]);
    I := 2;
  end
  else
  begin
    Pair := Ord(Digits[1]) * 10 + Ord(Digits[2]);
    I := 3;
  end;
  Pair := 11 + 2 * Pair;
  Shift := 8;
  while I <= Last do
  begin
    if Shift = 0 then
    begin
      Append(MakeCE(Primary or Pair));
      Primary := Data.NumericPrimary;
      Shift := 16;
    end
    else
    begin
      Primary := Primary or (Pair shl Shift);
      Dec(Shift, 8);
    end;
    Pair := 11 + 2 * LongWord(Ord(Digits[I]) * 10 + Ord(Digits[I + 1]));
    Inc(I, 2);
  end;
  { the last one is even, so a number that goes on comes later }
  Append(MakeCE(Primary or ((Pair - 1) shl Shift)));
end;

{ --- the comparison --- }

var
  { they keep their memory, so that most comparisons need none }
  LeftElements, RightElements: TElements;

{ the next primary weight that counts. Spaces and punctuation up to VariableTop lose everything but their primary
  weight, and marks behind them go too }
function NextPrimary(var E: TElements; VariableTop: LongWord; var AnyVariable: Boolean): LongWord;
var
  CE: Int64;
begin
  repeat
    CE := E.NextCE;
    Result := LongWord(QWord(CE) shr 32);
    if (Result >= VariableTop) or (Result <= kMergeSeparatorPrimary) then
      Continue;
    AnyVariable := True;
    repeat
      E.SetCurrent(Int64(QWord(CE) and QWord($FFFFFFFF00000000)));
      repeat
        CE := E.NextCE;
        Result := LongWord(QWord(CE) shr 32);
        if Result = 0 then
          E.SetCurrent(0);
      until Result <> 0;
    until (Result >= VariableTop) or (Result <= kMergeSeparatorPrimary);
  until Result <> 0;
end;

function Sign(Left, Right: LongWord): LongInt; inline;
begin
  if Left < Right then
    Result := -1
  else
    Result := 1;
end;

{ accents, from the first to the last }
function CompareSecondary(const Left, Right: TElements): LongInt;
var
  I, J: LongInt;
  A, B: LongWord;
begin
  I := 0;
  J := 0;
  repeat
    repeat
      A := LongWord(QWord(Left.CEs[I]) and $FFFFFFFF) shr 16;
      Inc(I);
    until A <> 0;
    repeat
      B := LongWord(QWord(Right.CEs[J]) and $FFFFFFFF) shr 16;
      Inc(J);
    until B <> 0;
    if A <> B then
      Exit(Sign(A, B));
  until A = kNoCEWeight16;
  Result := 0;
end;

{ accents from the last to the first, but only within the pieces between U+FFFE }
function CompareSecondaryBackward(const Left, Right: TElements): LongInt;

  { where the piece that begins at I ends }
  function LimitOf(const E: TElements; I: LongInt; out P: LongWord): LongInt;
  begin
    Result := I;
    repeat
      P := LongWord(QWord(E.CEs[Result]) shr 32);
      if (P <= kMergeSeparatorPrimary) and (P <> 0) then
        Exit;
      Inc(Result);
    until False;
  end;

  function Previous(const E: TElements; Start: LongInt; var I: LongInt): LongWord;
  begin
    Result := 0;
    while (Result = 0) and (I > Start) do
    begin
      Dec(I);
      Result := LongWord(QWord(E.CEs[I]) and $FFFFFFFF) shr 16;
    end;
  end;

var
  LeftStart, RightStart, LeftLimit, RightLimit, I, J: LongInt;
  A, B, P: LongWord;
begin
  LeftStart := 0;
  RightStart := 0;
  repeat
    LeftLimit := LimitOf(Left, LeftStart, P);
    RightLimit := LimitOf(Right, RightStart, P);
    I := LeftLimit;
    J := RightLimit;
    repeat
      A := Previous(Left, LeftStart, I);
      B := Previous(Right, RightStart, J);
      if A <> B then
        Exit(Sign(A, B));
    until A = 0;
    LeftStart := LeftLimit + 1;
    RightStart := RightLimit + 1;
  until P = kNoCEPrimary;
  Result := 0;
end;

{ the case of letters, on a level of its own }
function CompareCase(const Left, Right: TElements; Options: LongInt): LongInt;

  { the lower half of the next element that counts }
  function NextLower(const E: TElements; var I: LongInt): LongWord;
  var
    CE: QWord;
    IsCounted: Boolean;
  begin
    repeat
      CE := QWord(E.CEs[I]);
      Inc(I);
      Result := LongWord(CE and $FFFFFFFF);
      if Options shr kStrengthShift = Ord(TCollationStrength.kPrimary) then
        { only letters, and no marks }
        IsCounted := (CE shr 32 <> 0) and (Result <> 0)
      else
        IsCounted := Result > $FFFF;
    until IsCounted;
  end;

var
  I, J: LongInt;
  A, B: LongWord;
begin
  I := 0;
  J := 0;
  repeat
    A := NextLower(Left, I);
    B := NextLower(Right, J);
    if A and kCaseMask <> B and kCaseMask then
    begin
      Result := Sign(A and kCaseMask, B and kCaseMask);
      if Options and kUpperFirstBit <> 0 then
        Result := -Result;
      Exit;
    end;
  until A shr 16 = kNoCEWeight16;
  Result := 0;
end;

{ the case and variants of letters. AnyQuaternary gets all bits that were seen }
function CompareTertiary(const Left, Right: TElements; Options: LongInt; out AnyQuaternary: LongWord): LongInt;
var
  Mask: LongWord;

  function NextTertiary(const E: TElements; var I: LongInt; out Lower: LongWord): LongWord;
  begin
    repeat
      Lower := LongWord(QWord(E.CEs[I]) and $FFFFFFFF);
      Inc(I);
      AnyQuaternary := AnyQuaternary or Lower;
      Result := Lower and Mask;
    until Result <> 0;
  end;

  { with large letters first, the two bits for the case are turned around }
  procedure Turn(var Tertiary: LongWord; Lower: LongWord);
  begin
    if Tertiary <= kNoCEWeight16 then
      Exit;
    if Lower > $FFFF then
      Tertiary := Tertiary xor kCaseMask
    else
      { a mark comes after all letters }
      Inc(Tertiary, $4000);
  end;

var
  I, J: LongInt;
  A, B, LowerA, LowerB: LongWord;
begin
  Mask := kOnlyTertiaryMask;
  if Options and (kCaseLevelBit or kCaseFirstBit) = kCaseFirstBit then
    Mask := Mask or kCaseMask;
  AnyQuaternary := 0;
  I := 0;
  J := 0;
  repeat
    A := NextTertiary(Left, I, LowerA);
    B := NextTertiary(Right, J, LowerB);
    if A <> B then
    begin
      if Options and (kCaseLevelBit or kCaseFirstBit or kUpperFirstBit) = kCaseFirstBit or kUpperFirstBit then
      begin
        Turn(A, LowerA);
        Turn(B, LowerB);
      end;
      Exit(Sign(A, B));
    end;
  until A = kNoCEWeight16;
  Result := 0;
end;

function TCollator.Reorder(P: LongWord): LongWord;
var
  B: Byte;
  Range: PLongWord;
begin
  B := FReorderTable[P shr 24];
  if (B <> 0) or (P <= kNoCEPrimary) then
    Exit((LongWord(B) shl 24) or (P and $FFFFFF));
  { the scripts with this first byte do not all go to the same place }
  if P >= FMinHighNoReorder then
    Exit(P);
  Range := FReorderRanges;
  while (P or $FFFF) >= Range^ do
    Inc(Range);
  Result := P + (Range^ shl 24);
end;

{ primary weights again, in which spaces and punctuation now count. Everything else is above them }
function CompareQuaternary(Collator: TCollator; const Left, Right: TElements): LongInt;

  function NextQuaternary(const E: TElements; var I: LongInt): LongWord;
  var
    CE: QWord;
  begin
    repeat
      CE := QWord(E.CEs[I]);
      Inc(I);
      Result := LongWord(CE and $FFFF);
      if Result <= kNoCEWeight16 then
        { it was made variable, or it is the end }
        Result := LongWord(CE shr 32)
      else
        { Japanese has two bits for a difference here }
        Result := Result or $FFFFFF3F;
    until Result <> 0;
  end;

var
  I, J: LongInt;
  A, B: LongWord;
begin
  I := 0;
  J := 0;
  repeat
    A := NextQuaternary(Left, I);
    B := NextQuaternary(Right, J);
    if A <> B then
    begin
      if Collator.FReorderTable <> nil then
      begin
        A := Collator.Reorder(A);
        B := Collator.Reorder(B);
      end;
      Exit(Sign(A, B));
    end;
  until A = kNoCEPrimary;
  Result := 0;
end;

function TCollator.DefaultOptions: TCollationOptions;
begin
  Result.Strength := TCollationStrength.kTertiary;
  if FOptions shr kStrengthShift <= Ord(TCollationStrength.kQuaternary) then
    Result.Strength := TCollationStrength(FOptions shr kStrengthShift);
  Result.HasCaseLevel := FOptions and kCaseLevelBit <> 0;
  Result.CaseFirst := TCaseFirst.kOff;
  if FOptions and kCaseFirstBit <> 0 then
    if FOptions and kUpperFirstBit <> 0 then
      Result.CaseFirst := TCaseFirst.kUpper
    else
      Result.CaseFirst := TCaseFirst.kLower;
  Result.IsNumeric := FOptions and kNumericBit <> 0;
  Result.IsShifted := FOptions and kAlternateMask <> 0;
end;

{ how much is equal at the start, so that a comparison can begin behind it. The first character that differs, from 1 }
function StartOf(Data: PCollationData; const Left, Right: UnicodeString; IsNumeric: Boolean): SizeInt;
var
  Shorter: SizeInt;

  function IsUnsafeIn(const S: UnicodeString; Position: SizeInt): Boolean;
  begin
    Result := (Position <= Length(S)) and Data.IsUnsafe(Ord(S[Position]), IsNumeric);
  end;

begin
  Shorter := Length(Left);
  if Length(Right) < Shorter then
    Shorter := Length(Right);
  Result := 1;
  while (Result <= Shorter) and (Left[Result] = Right[Result]) do
    Inc(Result);
  if (Result > 1) and (IsUnsafeIn(Left, Result) or IsUnsafeIn(Right, Result)) then
    { this one may belong to those before it }
    repeat
      Dec(Result);
    until (Result = 1) or not IsUnsafeIn(Left, Result);
end;

function TCollator.Compare(const Left, Right: UnicodeString; const Options: TCollationOptions): LongInt;
var
  Bits: LongInt;
  A, B, VariableTop, Quaternary: LongWord;
  AnyVariable: Boolean;
  Start: SizeInt;

  { the letters of a text with marks in the wrong order }
  function Ordered(const S: UnicodeString): UnicodeString;
  begin
    if IsInOrder(S) then
      Result := S
    else
      Result := Normalize(TNormalizer2.NFD, SV(S));
  end;

begin
  if Left = Right then
    Exit(0);
  Bits := (Ord(Options.Strength) shl kStrengthShift) or (FOptions and kBackwardBit);
  if Options.HasCaseLevel then
    Bits := Bits or kCaseLevelBit;
  if Options.CaseFirst <> TCaseFirst.kOff then
    Bits := Bits or kCaseFirstBit;
  if Options.CaseFirst = TCaseFirst.kUpper then
    Bits := Bits or kUpperFirstBit;
  VariableTop := 0;
  if Options.IsShifted then
    VariableTop := FVariableTop + 1;
  LeftElements.Open(FData, Ordered(Left), 1, Options.IsNumeric);
  RightElements.Open(FData, Ordered(Right), 1, Options.IsNumeric);
  Start := StartOf(FData, LeftElements.Text, RightElements.Text, Options.IsNumeric);
  LeftElements.Pos := Start;
  RightElements.Pos := Start;
  AnyVariable := False;
  repeat
    A := NextPrimary(LeftElements, VariableTop, AnyVariable);
    B := NextPrimary(RightElements, VariableTop, AnyVariable);
    if A <> B then
    begin
      if FReorderTable <> nil then
      begin
        A := Reorder(A);
        B := Reorder(B);
      end;
      Exit(Sign(A, B));
    end;
  until A = kNoCEPrimary;
  Result := 0;
  if Options.Strength >= TCollationStrength.kSecondary then
    if Bits and kBackwardBit <> 0 then
      Result := CompareSecondaryBackward(LeftElements, RightElements)
    else
      Result := CompareSecondary(LeftElements, RightElements);
  if (Result = 0) and Options.HasCaseLevel then
    Result := CompareCase(LeftElements, RightElements, Bits);
  if (Result <> 0) or (Options.Strength < TCollationStrength.kTertiary) then
    Exit;
  Result := CompareTertiary(LeftElements, RightElements, Bits, Quaternary);
  if (Result <> 0) or (Options.Strength < TCollationStrength.kQuaternary) then
    Exit;
  if AnyVariable or (Quaternary and $C0 <> 0) then
    Result := CompareQuaternary(Self, LeftElements, RightElements);
end;

{ --- where the data come from --- }

procedure TCollator.Read(P: PByte; Base: PCollationData);
var
  Indexes: PLongInt;

  { Size is of this piece }
  function Piece(Index: LongInt; out Size: LongInt): PByte;
  begin
    Size := 0;
    if Index + 1 < Indexes[kIndexesLength] then
      Size := Indexes[Index + 1] - Indexes[Index];
    if Size <= 0 then
      Exit(nil);
    Result := P + Indexes[Index];
  end;

var
  Size, Count, RangeCount: LongInt;
  Place: PByte;
  Codes: PLongWord;
begin
  Indexes := PLongInt(P);
  FOptions := Indexes[kOptionsIndex] and $FFFF;
  FData := Base;
  Place := Piece(kTrie, Size);
  if Size >= 8 then
  begin
    FillChar(FOwn, SizeOf(FOwn), 0);
    FData := @FOwn;
    FOwn.Base := Base;
    FOwn.NumericPrimary := LongWord(Indexes[kOptionsIndex]) and $FF000000;
    FOwn.Trie.Open(Place);
    FOwn.CEs := PInt64(Piece(kCEsOffset, Size));
    FOwn.CE32s := PLongWord(Piece(kCE32sOffset, Size));
    FOwn.Contexts := PWord(Piece(kContextsOffset, Size));
    FOwn.Unsafe := PWord(Piece(kUnsafeOffset, Size));
    if Base <> nil then
    begin
      FOwn.JamoCE32s := Base.JamoCE32s;
      FOwn.ScriptCount := Base.ScriptCount;
      FOwn.ScriptsIndex := Base.ScriptsIndex;
      FOwn.ScriptStarts := Base.ScriptStarts;
    end;
    if (Indexes[kIndexesLength] > kJamoStart) and (Indexes[kJamoStart] >= 0) then
      FOwn.JamoCE32s := FOwn.CE32s + Indexes[kJamoStart];
    Place := Piece(kScriptsOffset, Size);
    if Size >= 2 then
    begin
      FOwn.ScriptCount := PWord(Place)^;
      FOwn.ScriptsIndex := PWord(Place) + 1;
      { there is room for 16 groups besides the scripts }
      FOwn.ScriptStarts := FOwn.ScriptsIndex + FOwn.ScriptCount + 16;
    end;
  end;
  FVariableTop := FData.LastPrimaryForGroup((FOptions and kMaxVariableMask) shr kMaxVariableShift);
  { scripts in another order }
  FReorderTable := nil;
  Codes := PLongWord(Piece(kReorderCodes, Size));
  Count := Size div 4;
  Place := Piece(kReorderTable, Size);
  if (Count = 0) or (Size < 256) then
    Exit;
  FReorderTable := Place;
  { behind the codes stand ranges, which have something in their upper half }
  RangeCount := 0;
  while (RangeCount < Count) and (Codes[Count - RangeCount - 1] and $FFFF0000 <> 0) do
    Inc(RangeCount);
  FReorderRanges := Codes + (Count - RangeCount);
  FMinHighNoReorder := 0;
  if RangeCount = 0 then
    Exit;
  { only from the first one on that begins within a byte }
  while (RangeCount > 0) and (FReorderRanges^ and $FF0000 = 0) do
  begin
    Inc(FReorderRanges);
    Dec(RangeCount);
  end;
  if RangeCount > 0 then
    FMinHighNoReorder := FReorderRanges[RangeCount - 1] and $FFFF0000;
end;

var
  Collators: TCollator;
  { that of all languages }
  Root: TCollator;

function RootCollator: TCollator;
var
  Size: LongInt;
begin
  if Root = nil then
  begin
    Root := TCollator.Create;
    Root.Read(DataFile('coll/ucadata.icu', Size), nil);
  end;
  Result := Root;
end;

function DefaultCollation(const Locale: RawByteString): RawByteString;
begin
  Result := AsciiText(FindText('coll', Locale, 'collations/default'));
  if Result = '' then
    Result := 'standard';
end;

{ the kinds are tried in the order of CollationLoader }
function Load(const Locale, Kind: RawByteString): TCollator;
var
  Usual, Found: RawByteString;
  Table: TResource;
  Size: LongInt;
  Bytes: PByte;

  function Try_(const Name: RawByteString): Boolean;
  begin
    Found := Name;
    Table := FindResource('coll', Locale, 'collations/' + Name);
    Result := Table.Exists;
  end;

begin
  Usual := DefaultCollation(Locale);
  Result := TCollator.Create;
  Found := Kind;
  if Found = '' then
    Found := Usual;
  if not Try_(Found) then
    { searchjl can be replaced by search }
    if not ((System.Copy(Found, 1, 6) = 'search') and Try_('search')) then
      if not Try_(Usual) then
        Try_('standard');
  Bytes := nil;
  if Table.Exists and Table.Get('%%CollationBin').Exists then
    Bytes := Table.Get('%%CollationBin').Bytes(Size);
  if Bytes <> nil then
    { behind a head with the version, whose length comes first }
    Result.Read(Bytes + PWord(Bytes)^, RootCollator.FData)
  else
  begin
    { the language has the order of all languages }
    Result.FData := RootCollator.FData;
    Result.FOptions := RootCollator.FOptions;
    Result.FVariableTop := RootCollator.FVariableTop;
  end;
  if Found <> Usual then
    Result.FFoundKind := Found;
end;

function CollatorFor(const Locale, Kind: RawByteString): TCollator;
begin
  Result := Collators;
  while Result <> nil do
  begin
    if (Result.FLocale = Locale) and (Result.FKind = Kind) then
      Exit;
    Result := Result.FNext;
  end;
  Result := Load(Locale, Kind);
  Result.FLocale := Locale;
  Result.FKind := Kind;
  Result.FNext := Collators;
  Collators := Result;
end;

end.
