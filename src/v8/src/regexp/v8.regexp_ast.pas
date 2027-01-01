{ v8.regexp_ast - the tree of a regular expression, and sets of characters. After Chromium 150's
  v8/src/regexp/regexp-ast.h, regexp-ast.cc, special-case.h and the part of regexp-compiler-tonode.cc about
  CharacterRange. Copyright 2016 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see licences/v8.txt.

  What is different here: with u or v an atom has whole characters, not halves of surrogate pairs, so nothing has to be
  taken apart. What a class with v stands for is computed while it is read. Which characters differ only in case comes
  from the case mapping itself, and so there are no lists of exceptions to ICU's. }
unit v8.regexp_ast;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.regexp_flags, v8.zone;

const
  kMaxCodePoint = $10FFFF;
  { as often as it likes }
  kRegExpInfinity = MaxInt;

type
  { characters that follow each other. Both ends belong to it }
  TCharacterRange = record
    First, Last: LongInt;
  end;
  TCharacterRanges = TZoneList<TCharacterRange>;
  PCharacterRanges = ^TCharacterRanges;
  TCharacters = TZoneList<LongInt>;

  { \d and the like. What is there under a capital letter is all that is not in the other one }
  TStandardCharacterSet = (kWhitespace, kNotWhitespace, kWord, kNotWord, kDigit, kNotDigit, kLineTerminator,
    kNotLineTerminator, kEverything);

  TRegExpNodeKind = (kEmpty, kDisjunction, kAlternative, kAssertion, kAtom, kClass, kQuantifier, kCapture, kGroup,
    kLookaround, kBackReference);

  TRegExpTree = class(TZoneObject)
  protected
    { counts the captures of Child as captures of this one too }
    procedure AddCaptures(Child: TRegExpTree);
  public
    Kind: TRegExpNodeKind;
    { how many characters it matches, or kRegExpInfinity }
    MinMatch, MaxMatch: LongInt;
    { of the captures in it; 0 if there are none }
    FirstCapture, LastCapture: LongInt;
    constructor Create(AKind: TRegExpNodeKind; AMin, AMax: LongInt);
  end;
  TRegExpTrees = TZoneList<TRegExpTree>;

  { of kDisjunction or kAlternative }
  TRegExpList = class(TRegExpTree)
  public
    Nodes: TRegExpTrees;
    constructor Create(AKind: TRegExpNodeKind; const ANodes: TRegExpTrees);
  end;

  { ^ and $ mean lines with the flag m, and the whole text without it }
  TAssertionType = (kStartOfLine, kStartOfInput, kEndOfLine, kEndOfInput, kBoundary, kNonBoundary);

  TRegExpAssertion = class(TRegExpTree)
  public
    AssertionType: TAssertionType;
    constructor Create(AType: TAssertionType);
  end;

  { characters that have to be there one after the other }
  TRegExpAtom = class(TRegExpTree)
  public
    Characters: TCharacters;
    constructor Create(const ACharacters: TCharacters);
  end;

  { several characters that count as one in a class }
  TClassString = record
    { as they are compared }
    Folded: TCharacters;
  end;
  { the longest first }
  TClassStrings = TZoneList<TClassString>;

  TRegExpClass = class(TRegExpTree)
  public
    Ranges: TCharacterRanges;
    Strings: TClassStrings;
    IsNegated: Boolean;
    { those that differ only in case are there already }
    IsCaseFolded: Boolean;
    { of an expression with v: some could be there, going by how it is written }
    MayContainStrings: Boolean;
    constructor Create(const ARanges: TCharacterRanges; ANegated: Boolean = False);
    { with v }
    constructor CreateSet(const ARanges: TCharacterRanges; const AStrings: TClassStrings);
    { all that is in either }
    procedure Unite(Other: TRegExpClass);
    { only what is in both }
    procedure Intersect(Other: TRegExpClass);
    { without what is in the other one }
    procedure Subtract(Other: TRegExpClass);
    { after Ranges or Strings were changed }
    procedure Measure;
  end;

  { whether it takes as much as it can, or as little }
  TQuantifierType = (kGreedy, kNonGreedy);

  TRegExpQuantifier = class(TRegExpTree)
  public
    Min, Max: LongInt;
    QuantifierType: TQuantifierType;
    Body: TRegExpTree;
    constructor Create(AMin, AMax: LongInt; AType: TQuantifierType; ABody: TRegExpTree);
  end;

  { a part in round brackets, whose text is kept }
  TRegExpCapture = class(TRegExpTree)
  private
    FBody: TRegExpTree;
    procedure SetBody(Value: TRegExpTree);
  public
    Index: LongInt;
    { UTF-16 }
    Name: TCharacters;
    IsNamed: Boolean;
    constructor Create(AIndex: LongInt);
    property Body: TRegExpTree read FBody write SetBody;
  end;
  TRegExpCaptures = TZoneList<TRegExpCapture>;

  { where other flags hold }
  TRegExpGroup = class(TRegExpTree)
  public
    Body: TRegExpTree;
    Flags: TRegExpFlags;
    constructor Create(ABody: TRegExpTree; AFlags: TRegExpFlags);
  end;

  { looks ahead or behind without moving on }
  TRegExpLookaround = class(TRegExpTree)
  public
    Body: TRegExpTree;
    IsPositive, IsBehind: Boolean;
    { of the captures in it }
    CaptureFrom, CaptureCount: LongInt;
    constructor Create(ABody: TRegExpTree; APositive, ABehind: Boolean; AFrom, ACount: LongInt);
  end;

  { \1 or \k with a name: the same text once more }
  TRegExpBackReference = class(TRegExpTree)
  public
    { several if they have the same name }
    Captures: TRegExpCaptures;
    Name: TCharacters;
    constructor Create;
  end;

function CharacterRange(First, Last: LongInt): TCharacterRange;
{ in order, none next to another }
procedure CanonicalizeRanges(var R: TCharacterRanges);
{ These take ranges that are in order }
function NegateRanges(const R: TCharacterRanges): TCharacterRanges;
function IntersectRanges(const A, B: TCharacterRanges): TCharacterRanges;
function RangesContain(const R: TCharacterRanges; C: LongInt): Boolean;
{ WithCases: also those that differ from them only in case, with u and i }
procedure AddClassEscape(Kind: TStandardCharacterSet; var R: TCharacterRanges; WithCases: Boolean);

{ --- upper and lower case --- }

{ Canonicalize of the standard: characters with the same result are the same with i. IsUnicode is with u or v }
function CanonicalizeCharacter(C: LongInt; IsUnicode: Boolean): LongInt;
{ all that differ from one of them only in case; the result is in order }
procedure AddCaseEquivalents(var R: TCharacterRanges; IsUnicode: Boolean);
{ longer ones come first, and then by their characters }
function CompareClassStrings(const A, B: TCharacters): LongInt;
{ it stays sorted, and nothing is in it twice }
procedure AddClassString(var Strings: TClassStrings; const Folded: TCharacters);

implementation

uses
  icu.ucase;

const
  { each the first one and the one behind the last }
  kSpaceRanges: array[0..19] of LongInt = (9, $E, $20, $21, $A0, $A1, $1680, $1681, $2000, $200B, $2028, $202A, $202F,
    $2030, $205F, $2060, $3000, $3001, $FEFF, $FF00);
  kWordRanges: array[0..7] of LongInt = (Ord('0'), Ord('9') + 1, Ord('A'), Ord('Z') + 1, Ord('_'), Ord('_') + 1,
    Ord('a'), Ord('z') + 1);
  kDigitRanges: array[0..1] of LongInt = (Ord('0'), Ord('9') + 1);
  kLineTerminatorRanges: array[0..5] of LongInt = ($A, $B, $D, $E, $2028, $202A);

  { behind this one no character has another case }
  kLastCased = $1E943;

type
  { a character and what it becomes }
  TCasePair = record
    Character, Canonical: LongInt;
  end;
  TCasePairs = array of TCasePair;

var
  { those that change, in order of their numbers; without u and with it }
  CasePairs: array[Boolean] of TCasePairs;

function CharacterRange(First, Last: LongInt): TCharacterRange;
begin
  Result.First := First;
  Result.Last := Last;
end;

procedure CanonicalizeRanges(var R: TCharacterRanges);

  { by the first character }
  procedure Sort(L, H: LongInt);
  var
    I, J, Middle: LongInt;
    T: TCharacterRange;
  begin
    while L < H do
    begin
      I := L;
      J := H;
      Middle := R[L + (H - L) div 2].First;
      { divide them into smaller ones and larger ones }
      repeat
        while R[I].First < Middle do
          Inc(I);
        while R[J].First > Middle do
          Dec(J);
        if I <= J then
        begin
          T := R[I];
          R[I] := R[J];
          R[J] := T;
          Inc(I);
          Dec(J);
        end;
      until I > J;
      if J - L < H - I then
      begin
        Sort(L, J);
        L := I;
      end
      else
      begin
        Sort(I, H);
        H := J;
      end;
    end;
  end;

var
  I, N: LongInt;
begin
  { often they are in order already }
  I := 1;
  while (I < R.Count) and (R[I].First > R[I - 1].Last + 1) do
    Inc(I);
  if I >= R.Count then
    Exit;
  Sort(0, R.Count - 1);
  { join those that touch or overlap. N is the last one that is finished }
  N := 0;
  for I := 1 to R.Count - 1 do
    if R[I].First <= R[N].Last + 1 then
    begin
      { the new one may lie inside the old one }
      if R[I].Last > R[N].Last then
        R.At(N).Last := R[I].Last;
    end
    else
    begin
      Inc(N);
      R[N] := R[I];
    end;
  R.Rewind(N + 1);
end;

function NegateRanges(const R: TCharacterRanges): TCharacterRanges;
var
  I, First: LongInt;
begin
  Result.Clear;
  { the first character that is not decided yet }
  First := 0;
  for I := 0 to R.Count - 1 do
  begin
    { there is a gap before this range }
    if R[I].First > First then
      Result.Add(CharacterRange(First, R[I].First - 1));
    First := R[I].Last + 1;
  end;
  { what is behind the last one }
  if First <= kMaxCodePoint then
    Result.Add(CharacterRange(First, kMaxCodePoint));
end;

function IntersectRanges(const A, B: TCharacterRanges): TCharacterRanges;
var
  I, J, First, Last: LongInt;
begin
  Result.Clear;
  I := 0;
  J := 0;
  { go through both at once }
  while (I < A.Count) and (J < B.Count) do
  begin
    First := A[I].First;
    { the part that both share }
    if B[J].First > First then
      First := B[J].First;
    Last := A[I].Last;
    if B[J].Last < Last then
      Last := B[J].Last;
    if First <= Last then
      Result.Add(CharacterRange(First, Last));
    { the one that ends first has nothing more to share }
    if A[I].Last < B[J].Last then
      Inc(I)
    else
      Inc(J);
  end;
end;

function RangesContain(const R: TCharacterRanges; C: LongInt): Boolean;
var
  L, H, M: LongInt;
begin
  { look in the middle, and go on in one half }
  L := 0;
  H := R.Count - 1;
  while L <= H do
  begin
    M := (L + H) div 2;
    if R[M].Last < C then
      L := M + 1
    else if R[M].First > C then
      H := M - 1
    else
      Exit(True);
  end;
  Result := False;
end;

procedure AddClassEscape(Kind: TStandardCharacterSet; var R: TCharacterRanges; WithCases: Boolean);
var
  New: TCharacterRanges;

  procedure Add(const Bounds: array of LongInt);
  var
    I: LongInt;
  begin
    { the lists have the first character behind each range }
    for I := 0 to High(Bounds) div 2 do
      New.Add(CharacterRange(Bounds[2 * I], Bounds[2 * I + 1] - 1));
  end;

begin
  New.Clear;
  case Kind of
    TStandardCharacterSet.kWhitespace, TStandardCharacterSet.kNotWhitespace:
      Add(kSpaceRanges);
    TStandardCharacterSet.kWord, TStandardCharacterSet.kNotWord:
      begin
        Add(kWordRanges);
        { with u and i two more characters count as letters: the long s and the Kelvin sign }
        if WithCases then
          AddCaseEquivalents(New, True);
      end;
    TStandardCharacterSet.kDigit, TStandardCharacterSet.kNotDigit:
      Add(kDigitRanges);
    TStandardCharacterSet.kLineTerminator, TStandardCharacterSet.kNotLineTerminator:
      Add(kLineTerminatorRanges);
    TStandardCharacterSet.kEverything:
      New.Add(CharacterRange(0, kMaxCodePoint));
  end;
  { a capital letter means all others }
  if Kind in [TStandardCharacterSet.kNotWhitespace, TStandardCharacterSet.kNotWord, TStandardCharacterSet.kNotDigit,
    TStandardCharacterSet.kNotLineTerminator] then
    New := NegateRanges(New);
  R.AddAll(New);
end;

{ --- upper and lower case --- }

function CanonicalizeCharacter(C: LongInt; IsUnicode: Boolean): LongInt;
var
  S: PWideChar;
begin
  { with u the simple case folding of Unicode is used }
  if IsUnicode then
    Exit(u_foldCase(C));
  { ASCII is by far the most common }
  if C < 128 then
  begin
    if (C >= Ord('a')) and (C <= Ord('z')) then
      Dec(C, 32);
    Exit(C);
  end;
  { without u it is the upper case }
  Result := ucase_toFullUpper(C, nil, S, TCaseLocale.Root);
  { it stays as it is, it becomes several characters, or one of ASCII }
  if (Result < 128) or ((Result > $FFFF) <> (C > $FFFF)) then
    Result := C;
end;

procedure MakeCasePairs(IsUnicode: Boolean);
var
  C, D, N: LongInt;
begin
  N := 0;
  { there are about 1400 of them }
  SetLength(CasePairs[IsUnicode], 2048);
  C := 0;
  while C <= kLastCased do
  begin
    { nothing between has one }
    if C = $3400 then
      C := $A640
    else if C = $AC00 then
      C := $FB00;
    D := CanonicalizeCharacter(C, IsUnicode);
    if D <> C then
    { the array doubles when it is full }
    begin
      if N = Length(CasePairs[IsUnicode]) then
        SetLength(CasePairs[IsUnicode], 2 * N);
      CasePairs[IsUnicode][N].Character := C;
      CasePairs[IsUnicode][N].Canonical := D;
      Inc(N);
    end;
    Inc(C);
  end;
  SetLength(CasePairs[IsUnicode], N);
end;

procedure AddCaseEquivalents(var R: TCharacterRanges; IsUnicode: Boolean);
var
  I, J, Count, C: LongInt;
  New, Canonical: TCharacterRanges;
  Pair: TCasePair;
begin
  { the ranges have to be in order for the search }
  CanonicalizeRanges(R);
  { nothing, or everything: there is nothing to add }
  if (R.Count = 0) or ((R.Count = 1) and (R[0].First = 0) and (R[0].Last = kMaxCodePoint)) then
    Exit;
  if not IsUnicode and (R[R.Count - 1].Last < 128) then
  begin
    { the letters of ASCII are only like others of ASCII }
    Count := R.Count;
    for I := 0 to Count - 1 do
      { first the capital letters, and then the small ones }
      for J := 0 to 1 do
      begin
        C := Ord('A') + 32 * J;
        { the part of the range that has letters }
        Pair.Character := R[I].First;
        if Pair.Character < C then
          Pair.Character := C;
        Pair.Canonical := R[I].Last;
        if Pair.Canonical > C + 25 then
          Pair.Canonical := C + 25;
        if Pair.Character <= Pair.Canonical then
          { 32 is the only difference between a capital and a small letter in ASCII }
          R.Add(CharacterRange(Pair.Character xor 32, Pair.Canonical xor 32));
      end;
    CanonicalizeRanges(R);
    Exit;
  end;
  { the list is made when it is needed first }
  if CasePairs[IsUnicode] = nil then
    MakeCasePairs(IsUnicode);
  { what they become, and then all that becomes that }
  New.Clear;
  for Pair in CasePairs[IsUnicode] do
    if RangesContain(R, Pair.Character) then
      New.Add(CharacterRange(Pair.Canonical, Pair.Canonical));
  Canonical := R;
  { its own list from here on }
  Canonical.Clear;
  Canonical.AddAll(R);
  Canonical.AddAll(New);
  CanonicalizeRanges(Canonical);
  { a character in R that changes is not what others become, so Canonical has none too many }
  New.Clear;
  for Pair in CasePairs[IsUnicode] do
    { the character becomes one of those that are there }
    if RangesContain(Canonical, Pair.Canonical) then
      New.Add(CharacterRange(Pair.Character, Pair.Character));
  Canonical.AddAll(New);
  CanonicalizeRanges(Canonical);
  R := Canonical;
end;

{ --- strings of classes --- }

function CompareClassStrings(const A, B: TCharacters): LongInt;
var
  I: LongInt;
begin
  { the longer one comes first }
  Result := B.Count - A.Count;
  I := 0;
  while (Result = 0) and (I < A.Count) do
  begin
    Result := A[I] - B[I];
    Inc(I);
  end;
end;

{ where it is, or where it belongs }
function FindClassString(const Strings: TClassStrings; const S: TCharacters; out Index: LongInt): Boolean;
var
  L, H, M, Order: LongInt;
begin
  L := 0;
  H := Strings.Count - 1;
  while L <= H do
  begin
    M := (L + H) div 2;
    Order := CompareClassStrings(Strings[M].Folded, S);
    if Order = 0 then
    begin
      Index := M;
      Exit(True);
    end;
    if Order < 0 then
      L := M + 1
    else
      H := M - 1;
  end;
  { it is not there, and would go here }
  Index := L;
  Result := False;
end;

procedure AddClassString(var Strings: TClassStrings; const Folded: TCharacters);
var
  I: LongInt;
  S: TClassString;
begin
  { it is there already }
  if FindClassString(Strings, Folded, I) then
    Exit;
  S.Folded := Folded;
  Strings.InsertAt(I, S);
end;

{ --- the tree --- }

{ stops at infinity }
function Sum(A, B: LongInt): LongInt;
begin
  if A > kRegExpInfinity - B then
    Exit(kRegExpInfinity);
  Result := A + B;
end;

function Product(A, B: LongInt): LongInt;
begin
  { checked before multiplying, so that nothing overflows }
  if (A <> 0) and (B > kRegExpInfinity div A) then
    Exit(kRegExpInfinity);
  Result := A * B;
end;

constructor TRegExpTree.Create(AKind: TRegExpNodeKind; AMin, AMax: LongInt);
begin
  inherited Create;
  Kind := AKind;
  MinMatch := AMin;
  MaxMatch := AMax;
end;

procedure TRegExpTree.AddCaptures(Child: TRegExpTree);
begin
  { it has none }
  if Child.FirstCapture = 0 then
    Exit;
  { the numbers of the captures in a part always follow each other }
  if (FirstCapture = 0) or (Child.FirstCapture < FirstCapture) then
    FirstCapture := Child.FirstCapture;
  if Child.LastCapture > LastCapture then
    LastCapture := Child.LastCapture;
end;

constructor TRegExpList.Create(AKind: TRegExpNodeKind; const ANodes: TRegExpTrees);
var
  I: LongInt;
begin
  inherited Create(AKind, 0, 0);
  Nodes := ANodes;
  for I := 0 to Nodes.Count - 1 do
    AddCaptures(Nodes[I]);
  for I := 0 to Nodes.Count - 1 do
    { one after the other: the lengths are added }
    if AKind = TRegExpNodeKind.kAlternative then
    begin
      MinMatch := Sum(MinMatch, Nodes[I].MinMatch);
      MaxMatch := Sum(MaxMatch, Nodes[I].MaxMatch);
    end
    else
    begin
      { one of several: the shortest and the longest count }
      if (I = 0) or (Nodes[I].MinMatch < MinMatch) then
        MinMatch := Nodes[I].MinMatch;
      if Nodes[I].MaxMatch > MaxMatch then
        MaxMatch := Nodes[I].MaxMatch;
    end;
end;

constructor TRegExpAssertion.Create(AType: TAssertionType);
begin
  inherited Create(TRegExpNodeKind.kAssertion, 0, 0);
  AssertionType := AType;
end;

constructor TRegExpAtom.Create(const ACharacters: TCharacters);
begin
  inherited Create(TRegExpNodeKind.kAtom, ACharacters.Count, ACharacters.Count);
  Characters := ACharacters;
end;

constructor TRegExpClass.Create(const ARanges: TCharacterRanges; ANegated: Boolean);
begin
  inherited Create(TRegExpNodeKind.kClass, 1, 1);
  Ranges := ARanges;
  IsNegated := ANegated;
end;

constructor TRegExpClass.CreateSet(const ARanges: TCharacterRanges; const AStrings: TClassStrings);
begin
  Create(ARanges);
  CanonicalizeRanges(Ranges);
  Strings := AStrings;
  { with v this is already done while reading }
  IsCaseFolded := True;
  Measure;
end;

procedure TRegExpClass.Measure;
begin
  MinMatch := 1;
  MaxMatch := 1;
  MayContainStrings := Strings.Count > 0;
  if Strings.Count = 0 then
    Exit;
  { the longest is first, so an empty one is at the end }
  if Strings.Last.Folded.Count = 0 then
    MinMatch := 0;
  { one of them is longer than a single character }
  if Strings[0].Folded.Count > 1 then
    MaxMatch := Strings[0].Folded.Count;
end;

procedure TRegExpClass.Unite(Other: TRegExpClass);
var
  I: LongInt;
begin
  Ranges.AddAll(Other.Ranges);
  CanonicalizeRanges(Ranges);
  for I := 0 to Other.Strings.Count - 1 do
    AddClassString(Strings, Other.Strings[I].Folded);
  Measure;
end;

procedure TRegExpClass.Intersect(Other: TRegExpClass);
var
  I, J: LongInt;
  Kept: TClassStrings;
begin
  Ranges := IntersectRanges(Ranges, Other.Ranges);
  Kept.Clear;
  for I := 0 to Strings.Count - 1 do
    if FindClassString(Other.Strings, Strings[I].Folded, J) then
      Kept.Add(Strings[I]);
  Strings := Kept;
  Measure;
end;

procedure TRegExpClass.Subtract(Other: TRegExpClass);
var
  I, J: LongInt;
  Kept: TClassStrings;
begin
  { to take something away, keep what the other one does not have }
  Ranges := IntersectRanges(Ranges, NegateRanges(Other.Ranges));
  Kept.Clear;
  for I := 0 to Strings.Count - 1 do
    if not FindClassString(Other.Strings, Strings[I].Folded, J) then
      Kept.Add(Strings[I]);
  Strings := Kept;
  Measure;
end;

constructor TRegExpQuantifier.Create(AMin, AMax: LongInt; AType: TQuantifierType; ABody: TRegExpTree);
begin
  { so many times what the body matches }
  inherited Create(TRegExpNodeKind.kQuantifier, Product(AMin, ABody.MinMatch), Product(AMax, ABody.MaxMatch));
  Min := AMin;
  Max := AMax;
  QuantifierType := AType;
  Body := ABody;
  AddCaptures(Body);
end;

constructor TRegExpCapture.Create(AIndex: LongInt);
begin
  inherited Create(TRegExpNodeKind.kCapture, 0, 0);
  Index := AIndex;
  FirstCapture := Index;
  LastCapture := Index;
end;

procedure TRegExpCapture.SetBody(Value: TRegExpTree);
begin
  FBody := Value;
  MinMatch := Value.MinMatch;
  MaxMatch := Value.MaxMatch;
  AddCaptures(Value);
end;

constructor TRegExpGroup.Create(ABody: TRegExpTree; AFlags: TRegExpFlags);
begin
  inherited Create(TRegExpNodeKind.kGroup, ABody.MinMatch, ABody.MaxMatch);
  Body := ABody;
  Flags := AFlags;
  AddCaptures(Body);
end;

constructor TRegExpLookaround.Create(ABody: TRegExpTree; APositive, ABehind: Boolean; AFrom, ACount: LongInt);
begin
  inherited Create(TRegExpNodeKind.kLookaround, 0, 0);
  Body := ABody;
  AddCaptures(Body);
  IsPositive := APositive;
  IsBehind := ABehind;
  CaptureFrom := AFrom;
  CaptureCount := ACount;
end;

constructor TRegExpBackReference.Create;
begin
  { the group may be read only later, so how much it matches is not known }
  inherited Create(TRegExpNodeKind.kBackReference, 0, kRegExpInfinity);
end;

end.
