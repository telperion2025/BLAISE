{ v8.regexp_compiler - makes instructions from the tree of a regular expression. In place of Chromium 150's
  v8/src/regexp/regexp-compiler.cc and regexp-compiler-tonode.cc. Copyright 2019 the V8 project authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here: see v8.regexp_bytecodes. Of what the original does to be fast there is this: before trying an
  alternative or another round of a loop the next character is looked at, and characters that cannot begin a match are
  passed over. }
unit v8.regexp_compiler;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.regexp_error, v8.regexp_flags, v8.regexp_parser;

type
  TRegExpCode = array of LongInt;

{ Code gets the header, the instructions, and then classes and filters }
function CompileRegExp(const Data: TRegExpCompileData; Flags: TRegExpFlags; out Code: TRegExpCode): TRegExpError;

implementation

uses
  v8.isolate, v8.regexp_ast, v8.regexp_bytecodes, v8.zone;

const
  { an expression that needs more than this is refused }
  kMaxCodeWords = 4 * 1024 * 1024;
  kMaxRegisters = 65535;
  { how far FirstOf looks: levels of the tree, and what can be empty one after the other }
  kMaxLookahead = 16;

type
  { 256 bits and one more, as in v8.regexp_bytecodes }
  TFilter = array[0..kFilterWords - 1] of LongWord;

  TCompiler = record
    Code: TRegExpCode;
    Count: LongInt;
    { classes and filters }
    Data: TRegExpCode;
    DataCount: LongInt;
    { of FirstOf }
    Depth: LongInt;
    RegisterCount: LongInt;
    Flags: TRegExpFlags;
    { inside a lookbehind, where everything is read from right to left }
    IsBack: Boolean;
    Error: TRegExpError;

    { whether u or v is set }
    function IsUnicode: Boolean; inline;
    function IgnoresCase: Boolean; inline;
    { one more word of code }
    procedure Word_(W: LongInt); inline;
    { an instruction, with a number in the upper bits }
    procedure Emit(B: TRegExpBytecode; Number: LongInt = 0);
    { the number of the first one }
    function NewRegisters(N: LongInt): LongInt;
    procedure DataWord(W: LongInt);
    { the place of it in the data }
    function AddFilter(const F: TFilter): LongInt;
    function AddClass(const R: TCharacterRanges): LongInt;
    { C, and with i also its other cases }
    procedure FoldedCharacter(C: LongInt; out R: TCharacterRanges);
    { the characters as they are in the end: with other cases, and turned round if it is negated }
    function ClassOf(Node: TRegExpClass): TCharacterRanges;

    { --- what a match can begin with --- }
    procedure AddUnits(var F: TFilter; First, Last: LongInt);
    procedure AddRanges(var F: TFilter; const R: TCharacterRanges);
    { False if it can also match nothing, or that is not known. F is then not of use }
    function FirstOf(Tree: TRegExpTree; var F: TFilter): Boolean;
    function FirstOfList(List: TRegExpList; From: LongInt; var F: TFilter): Boolean;

    { one instruction or two that match C }
    procedure Character(C: LongInt);
    procedure ClassRanges(const R: TCharacterRanges);
    procedure ClassNode(Node: TRegExpClass);
    procedure Alternatives(List: TRegExpList);
    procedure Assertion(Node: TRegExpAssertion);
    function IsOneCharacter(Tree: TRegExpTree): Boolean;
    procedure Quantifier(Node: TRegExpQuantifier; const Follow: TFilter; HasFollow: Boolean);
    procedure Lookaround(Node: TRegExpLookaround);
    procedure BackReference(Node: TRegExpBackReference);
    { writes the code for a part of the tree }
    procedure Node(Tree: TRegExpTree); overload;
    { Follow has the characters that can come behind it. It is only valid with HasFollow }
    procedure Node(Tree: TRegExpTree; const Follow: TFilter; HasFollow: Boolean); overload;
  end;

const
  kNoFilter: TFilter = (0, 0, 0, 0, 0, 0, 0, 0, 0);

{ whether it lets less than half of the characters of ASCII through, or not all others }
function IsUseful(const F: TFilter): Boolean;
{ words 0 to 3 have the bits of 128 characters. The word 8 stands for all above 255 }
begin
  Result := (PopCnt(F[0]) + PopCnt(F[1]) + PopCnt(F[2]) + PopCnt(F[3]) <= 96) or (F[8] = 0);
end;

function AreDisjoint(const A, B: TFilter): Boolean;
var
  I: LongInt;
begin
  { no character is in both }
  for I := 0 to kFilterWords - 1 do
    if A[I] and B[I] <> 0 then
      Exit(False);
  Result := True;
end;

function TCompiler.IsUnicode: Boolean;
begin
  Result := (TRegExpFlag.kUnicode in Flags) or (TRegExpFlag.kUnicodeSets in Flags);
end;

function TCompiler.IgnoresCase: Boolean;
begin
  Result := TRegExpFlag.kIgnoreCase in Flags;
end;

{ --- writing --- }

procedure TCompiler.Word_(W: LongInt);
begin
  { make it twice as large and a little more }
  if Count = Length(Code) then
    SetLength(Code, 2 * Count + 64);
  Code[Count] := W;
  Inc(Count);
end;

procedure TCompiler.Emit(B: TRegExpBytecode; Number: LongInt);
begin
  { it goes on without getting longer, and the error is seen later }
  if Count > kMaxCodeWords then
  begin
    if Error = TRegExpError.kNone then
      Error := TRegExpError.kTooLarge;
    Count := kMaxCodeWords;
  end;
  Word_(Number shl 8 or Ord(B));
end;

function TCompiler.NewRegisters(N: LongInt): LongInt;
begin
  Result := RegisterCount;
  Inc(RegisterCount, N);
  { too many: use the old ones again until the error is seen }
  if RegisterCount > kMaxRegisters then
  begin
    Error := TRegExpError.kTooLarge;
    RegisterCount := Result;
  end;
end;

procedure TCompiler.DataWord(W: LongInt);
begin
  if DataCount = Length(Data) then
    SetLength(Data, 2 * DataCount + 64);
  Data[DataCount] := W;
  Inc(DataCount);
end;

function TCompiler.AddFilter(const F: TFilter): LongInt;
var
  I: LongInt;
begin
  Result := DataCount;
  for I := 0 to kFilterWords - 1 do
    DataWord(LongInt(F[I]));
end;

function TCompiler.AddClass(const R: TCharacterRanges): LongInt;
var
  F: TFilter;
  I, N: LongInt;
begin
  F := kNoFilter;
  N := 0;
  for I := 0 to R.Count - 1 do
  { the filter answers for characters below 256 at once }
  begin
    AddUnits(F, R[I].First, R[I].Last);
    if R[I].Last > 255 then
      Inc(N);
  end;
  Result := AddFilter(F);
  DataWord(N);
  { the ranges are in order, so those with large characters are at the end }
  for I := R.Count - N to R.Count - 1 do
  begin
    DataWord(R[I].First);
    DataWord(R[I].Last);
  end;
  if DataCount > kMaxCodeWords then
    Error := TRegExpError.kTooLarge;
end;

{ --- what a match can begin with --- }

procedure TCompiler.AddUnits(var F: TFilter; First, Last: LongInt);
var
  I: LongInt;
begin
  { all characters above 255 share one bit }
  if Last > 255 then
  begin
    F[8] := 1;
    Last := 255;
  end;
  for I := First to Last do
    F[I shr 5] := F[I shr 5] or LongWord(1) shl (I and 31);
end;

procedure TCompiler.AddRanges(var F: TFilter; const R: TCharacterRanges);
var
  I: LongInt;
begin
  for I := 0 to R.Count - 1 do
    AddUnits(F, R[I].First, R[I].Last);
end;

function TCompiler.FirstOfList(List: TRegExpList; From: LongInt; var F: TFilter): Boolean;
var
  I: LongInt;
begin
  for I := From to List.Nodes.Count - 1 do
  begin
    { too much to look at, so let everything through }
    if I - From = kMaxLookahead then
    begin
      AddUnits(F, 0, 256);
      Exit(True);
    end;
    { this part always reads something, so what is behind it does not matter }
    if FirstOf(List.Nodes[I], F) then
      Exit(True);
  end;
  Result := False;
end;

function TCompiler.FirstOf(Tree: TRegExpTree; var F: TFilter): Boolean;
var
  I: LongInt;
  R: TCharacterRanges;
  Before: TRegExpFlags;
begin
  { deep trees would take too long }
  if Depth = kMaxLookahead then
  begin
    AddUnits(F, 0, 256);
    Exit(True);
  end;
  Inc(Depth);
  Result := False;
  case Tree.Kind of
    TRegExpNodeKind.kAtom:
      begin
        FoldedCharacter(TRegExpAtom(Tree).Characters[0], R);
        AddRanges(F, R);
        Result := True;
      end;
    { any of its characters or strings }
    TRegExpNodeKind.kClass:
      begin
        AddRanges(F, ClassOf(TRegExpClass(Tree)));
        Result := True;
        for I := 0 to TRegExpClass(Tree).Strings.Count - 1 do
          { with the empty string it may match nothing }
          if TRegExpClass(Tree).Strings[I].Folded.Count = 0 then
            Result := False
          else
          begin
            FoldedCharacter(TRegExpClass(Tree).Strings[I].Folded[0], R);
            AddRanges(F, R);
          end;
      end;
    { it can begin like any of them }
    TRegExpNodeKind.kDisjunction:
      begin
        Result := True;
        for I := 0 to TRegExpList(Tree).Nodes.Count - 1 do
          if not FirstOf(TRegExpList(Tree).Nodes[I], F) then
            Result := False;
      end;
    TRegExpNodeKind.kAlternative:
      Result := FirstOfList(TRegExpList(Tree), 0, F);
    TRegExpNodeKind.kQuantifier:
      if TRegExpQuantifier(Tree).Max > 0 then
        { a body that need not be there does not decide it alone }
        Result := FirstOf(TRegExpQuantifier(Tree).Body, F) and (TRegExpQuantifier(Tree).Min > 0);
    TRegExpNodeKind.kCapture:
      Result := FirstOf(TRegExpCapture(Tree).Body, F);
    TRegExpNodeKind.kGroup:
      begin
        { a group may have flags of its own }
        Before := Flags;
        Flags := TRegExpGroup(Tree).Flags;
        Result := FirstOf(TRegExpGroup(Tree).Body, F);
        Flags := Before;
      end;
    TRegExpNodeKind.kBackReference:
      { anything }
      AddUnits(F, 0, 256);
  end;
  Dec(Depth);
end;

{ --- characters --- }

{ all that are the same as C }
procedure TCompiler.FoldedCharacter(C: LongInt; out R: TCharacterRanges);
begin
  R.Clear;
  R.Add(CharacterRange(C, C));
  { with i a character stands for its other cases too }
  if IgnoresCase then
    AddCaseEquivalents(R, IsUnicode);
end;

function TCompiler.ClassOf(Node: TRegExpClass): TCharacterRanges;
begin
  { this is done once for each class, as FirstOf and the code both ask for it }
  if IgnoresCase and not Node.IsCaseFolded then
    AddCaseEquivalents(Node.Ranges, IsUnicode)
  else
    CanonicalizeRanges(Node.Ranges);
  Node.IsCaseFolded := True;
  Result := Node.Ranges;
  if Node.IsNegated then
    Result := NegateRanges(Result);
end;

procedure TCompiler.Character(C: LongInt);
var
  R: TCharacterRanges;
  Kind: TRegExpBytecode;
begin
  FoldedCharacter(C, R);
  { half of a pair, or a pair with other cases, has to be read as a whole character }
  if IsUnicode and ((C > $FFFF) or (C and $F800 = $D800)) and not ((C > $FFFF) and (R.Count = 1) and
    (R[0].First = R[0].Last)) then
  begin
    ClassRanges(R);
    Exit;
  end;
  if C > $FFFF then
  begin
    { a pair is where only this character is, as no position is within a pair }
    if IsBack then
    begin
      Emit(TRegExpBytecode.kCharBack, $DC00 + C and $3FF);
      Emit(TRegExpBytecode.kCharBack, $D7C0 + C shr 10);
    end
    else
    begin
      Emit(TRegExpBytecode.kChar, $D7C0 + C shr 10);
      Emit(TRegExpBytecode.kChar, $DC00 + C and $3FF);
    end;
    Exit;
  end;
  Kind := TRegExpBytecode.kChar;
  { most letters have exactly one other case }
  if (R.Count = 2) and (R[0].First = R[0].Last) and (R[1].First = R[1].Last) then
    Kind := TRegExpBytecode.kChar2
  else if (R.Count <> 1) or (R[0].First <> R[0].Last) then
  begin
    ClassRanges(R);
    Exit;
  end;
  { the instructions that read backwards are in the same order }
  if IsBack then
    Kind := TRegExpBytecode(Ord(Kind) + Ord(TRegExpBytecode.kCharBack));
  Emit(Kind, R[0].First);
  if R.Count = 2 then
    Word_(R[1].First);
end;

procedure TCompiler.ClassRanges(const R: TCharacterRanges);
var
  Kind: TRegExpBytecode;
  Where: LongInt;
begin
  if R.Count = 0 then
  begin
    { an empty class never matches }
    Emit(TRegExpBytecode.kFail);
    Exit;
  end;
  Kind := TRegExpBytecode.kClass;
  Where := 0;
  { all characters: no class is needed }
  if (R.Count = 1) and (R[0].First = 0) and (R[0].Last = kMaxCodePoint) then
    Kind := TRegExpBytecode.kAny
  else
    Where := AddClass(R);
  { these read pairs as one character }
  if IsUnicode then
    Inc(Kind, 2);
  if IsBack then
    Inc(Kind, Ord(TRegExpBytecode.kCharBack));
  Emit(Kind, Where);
end;

procedure TCompiler.ClassNode(Node: TRegExpClass);
var
  Nodes, Characters: TRegExpTrees;
  I, J: LongInt;
  Ranges: TRegExpClass;
  OneCharacter: TCharacters;
begin
  { the usual case }
  if Node.Strings.Count = 0 then
  begin
    ClassRanges(ClassOf(Node));
    Exit;
  end;
  { the strings are alternatives, the empty one is the last }
  Nodes.Clear;
  for I := 0 to Node.Strings.Count - 1 do
  begin
    { single characters come behind all longer strings, but before the empty one }
    if (Node.Strings[I].Folded.Count = 0) or (I = Node.Strings.Count - 1) then
      if Node.Ranges.Count > 0 then
        if Node.Strings[I].Folded.Count = 0 then
        begin
          Ranges := TRegExpClass.Create(Node.Ranges);
          Ranges.IsCaseFolded := True;
          Nodes.Add(Ranges);
        end;
    if Node.Strings[I].Folded.Count = 0 then
      Nodes.Add(TRegExpTree.Create(TRegExpNodeKind.kEmpty, 0, 0))
    else
    begin
      { the string becomes one atom for each character, as with i each one is a class }
      Characters.Clear;
      for J := 0 to Node.Strings[I].Folded.Count - 1 do
      begin
        OneCharacter.Clear;
        OneCharacter.Add(Node.Strings[I].Folded[J]);
        Characters.Add(TRegExpAtom.Create(OneCharacter));
      end;
      Nodes.Add(TRegExpList.Create(TRegExpNodeKind.kAlternative, Characters));
    end;
  end;
  { no empty string, so the single characters are last }
  if (Node.Ranges.Count > 0) and (Node.Strings.Last.Folded.Count > 0) then
  begin
    Ranges := TRegExpClass.Create(Node.Ranges);
    Ranges.IsCaseFolded := True;
    Nodes.Add(Ranges);
  end;
  { from here on it is an ordinary list of alternatives }
  Alternatives(TRegExpList.Create(TRegExpNodeKind.kDisjunction, Nodes));
end;

{ --- the rest --- }

{ each alternative is tried in turn: remember the next one, and go into this one }
procedure TCompiler.Alternatives(List: TRegExpList);
var
  I, Split, Peek: LongInt;
  Ends: TZoneList<LongInt>;
  F: TFilter;
begin
  Ends.Clear;
  for I := 0 to List.Nodes.Count - 1 do
  begin
    Peek := -1;
    Split := -1;
    { the last one needs no way out }
    if I < List.Nodes.Count - 1 then
    begin
      F := kNoFilter;
      { do not even try it if the next character cannot begin it }
      if not IsBack and FirstOf(List.Nodes[I], F) and IsUseful(F) then
      begin
        Peek := Count;
        Emit(TRegExpBytecode.kPeek);
        Word_(AddFilter(F));
      end;
      Split := Count;
      Emit(TRegExpBytecode.kSplit);
    end;
    Node(List.Nodes[I]);
    if Error <> TRegExpError.kNone then
      Exit;
    { when it has matched, jump behind all of them }
    if Split >= 0 then
    begin
      Ends.Add(Count);
      Emit(TRegExpBytecode.kJump);
      { the place of the next alternative is known only now }
      Code[Split] := Code[Split] or Count shl 8;
      if Peek >= 0 then
        Code[Peek] := Code[Peek] or Count shl 8;
    end;
  end;
  for I := 0 to Ends.Count - 1 do
    Code[Ends[I]] := Code[Ends[I]] or Count shl 8;
end;

procedure TCompiler.Assertion(Node: TRegExpAssertion);
var
  R: TCharacterRanges;
begin
  case Node.AssertionType of
    TAssertionType.kStartOfInput:
      Emit(TRegExpBytecode.kStartOfInput);
    TAssertionType.kStartOfLine:
      Emit(TRegExpBytecode.kStartOfLine);
    TAssertionType.kEndOfInput:
      Emit(TRegExpBytecode.kEndOfInput);
    TAssertionType.kEndOfLine:
      Emit(TRegExpBytecode.kEndOfLine);
  else
    R.Clear;
    { the characters that make up words }
    AddClassEscape(TStandardCharacterSet.kWord, R, IsUnicode and IgnoresCase);
    if Node.AssertionType = TAssertionType.kBoundary then
      Emit(TRegExpBytecode.kBoundary, AddClass(R))
    else
      Emit(TRegExpBytecode.kNonBoundary, AddClass(R));
  end;
end;

{ which one instruction matches }
function TCompiler.IsOneCharacter(Tree: TRegExpTree): Boolean;
var
  C: LongInt;
begin
  case Tree.Kind of
    TRegExpNodeKind.kAtom:
      begin
        C := TRegExpAtom(Tree).Characters[0];
        { one that fits into a single unit }
        Result := (TRegExpAtom(Tree).Characters.Count = 1) and (C <= $FFFF) and (C and $F800 <> $D800);
      end;
    TRegExpNodeKind.kClass:
      Result := TRegExpClass(Tree).Strings.Count = 0;
  else
    Result := False;
  end;
end;

procedure TCompiler.Quantifier(Node: TRegExpQuantifier; const Follow: TFilter; HasFollow: Boolean);
var
  Body: TRegExpTree;
  IsGreedy, NeedsClear, CanBeEmpty: Boolean;
  Loop_, Split, Peek, Less, Full, Counter, StartRegister: LongInt;

  { the body is not tried if the next character cannot begin it }
  procedure LookAtNext;
  var
    F: TFilter;
  begin
    { a filter is only of use if it stops something }
    F := kNoFilter;
    Peek := -1;
    if IsBack or not FirstOf(Body, F) or not IsUseful(F) then
      Exit;
    Peek := Count;
    Emit(TRegExpBytecode.kPeek);
    Word_(AddFilter(F));
  end;

  procedure JumpHereFrom(Where: LongInt);
  begin
    if Where >= 0 then
      Code[Where] := Code[Where] or Count shl 8;
  end;

  { the code of the body, once }
  procedure OneRound;
  begin
    { what the groups matched in the round before is forgotten }
    if NeedsClear then
    begin
      Emit(TRegExpBytecode.kClear, 2 * Body.FirstCapture);
      Word_(2 * (Body.LastCapture - Body.FirstCapture + 1));
    end;
    { remember where this round begins, to notice if it reads nothing }
    if CanBeEmpty then
      Emit(TRegExpBytecode.kSave, StartRegister);
    Self.Node(Body);
    if CanBeEmpty then
    begin
      Emit(TRegExpBytecode.kEmptyCheck, StartRegister);
      Word_(Counter);
      Word_(Node.Min);
    end;
  end;

  { a loop that a single instruction does by itself, as in [a-z]* }
  procedure OneCharacter;
  var
    F: TFilter;
    Kind: TRegExpBytecode;
    Filter: LongInt;
  begin
    Kind := TRegExpBytecode.kGreedy;
    if not IsGreedy then
      Kind := TRegExpBytecode.kLazy;
    Filter := -1;
    if HasFollow and not IsBack then
    begin
      F := kNoFilter;
      FirstOf(Body, F);
      { what follows cannot be one of these characters, so giving one back would never help }
      if IsGreedy and AreDisjoint(F, Follow) then
        Kind := TRegExpBytecode.kPossessive
      else if IsUseful(Follow) then
        Filter := AddFilter(Follow);
    end;
    { the interpreter knows this layout: least, most, where to go on, filter, and then the body }
    Emit(Kind);
    Word_(Node.Min);
    Word_(Node.Max);
    Less := Count;
    Word_(0);
    Word_(Filter);
    Self.Node(Body);
    Code[Less] := Count;
  end;

begin
  Body := Node.Body;
  { as when it is repeated zero times: nothing at all }
  if Node.Max = 0 then
    Exit;
  { exactly once is no loop }
  if (Node.Max = 1) and (Node.Min = 1) then
  begin
    Self.Node(Body, Follow, HasFollow);
    Exit;
  end;
  IsGreedy := Node.QuantifierType = TQuantifierType.kGreedy;
  if IsOneCharacter(Body) then
  begin
    OneCharacter;
    Exit;
  end;

  { a body without groups has nothing to forget }
  NeedsClear := (Body.FirstCapture > 0) and (Node.Max > 1);
  CanBeEmpty := Body.MinMatch = 0;
  StartRegister := -1;
  if CanBeEmpty then
    StartRegister := NewRegisters(1);
  Counter := -1;
  { a + is common, and needs no counter: do the body first, and then decide }
  if (Node.Min = 1) and (Node.Max = kRegExpInfinity) and not CanBeEmpty then
  begin
    Loop_ := Count;
    OneRound;
    LookAtNext;
    if IsGreedy then
      Emit(TRegExpBytecode.kSplitBack, Loop_)
    else
      Emit(TRegExpBytecode.kSplit, Loop_);
    JumpHereFrom(Peek);
    Exit;
  end;

  { count the rounds only if the number matters }
  if (Node.Min > 0) or ((Node.Max > 1) and (Node.Max < kRegExpInfinity)) then
  begin
    Counter := NewRegisters(1);
    Emit(TRegExpBytecode.kSet, Counter);
    Word_(0);
  end;
  Loop_ := Count;
  Less := -1;
  if Node.Min > 0 then
  begin
    { no choice before that }
    Emit(TRegExpBytecode.kJumpIfLess, Counter);
    Word_(Node.Min);
    Less := Count;
    Word_(0);
  end;
  { stop at the largest number }
  Full := -1;
  if (Counter >= 0) and (Node.Max < kRegExpInfinity) then
  begin
    { over the jump to the end }
    Emit(TRegExpBytecode.kJumpIfLess, Counter);
    Word_(Node.Max);
    Word_(Count + 2);
    Full := Count;
    Emit(TRegExpBytecode.kJump);
  end;
  LookAtNext;
  Split := Count;
  { greedy: go into the body, and remember the way out. Otherwise the other way round }
  if IsGreedy then
    Emit(TRegExpBytecode.kSplit)
  else
    Emit(TRegExpBytecode.kSplitBack);
  { from here on the first rounds run without a choice }
  if Less >= 0 then
    Code[Less] := Count;
  OneRound;
  if Counter >= 0 then
    Emit(TRegExpBytecode.kIncrement, Counter);
  { back to the start. With at most one round there is no need for it }
  if Node.Max > 1 then
    Emit(TRegExpBytecode.kJump, Loop_);
  { all ways out lead here }
  JumpHereFrom(Split);
  JumpHereFrom(Peek);
  JumpHereFrom(Full);
end;

procedure TCompiler.Lookaround(Node: TRegExpLookaround);
var
  Registers, Split: LongInt;
  Before: Boolean;
begin
  { one for the height of the stack, and one for the position }
  Registers := NewRegisters(2);
  Emit(TRegExpBytecode.kLookaroundStart, Registers);
  Split := -1;
  { a negative one goes on here if its body does not match }
  if not Node.IsPositive then
  begin
    Split := Count;
    Emit(TRegExpBytecode.kSplit);
  end;
  Before := IsBack;
  IsBack := Node.IsBehind;
  Self.Node(Node.Body);
  IsBack := Before;
  if Node.IsPositive then
    Emit(TRegExpBytecode.kLookaroundSucceed, Registers)
  else
    Emit(TRegExpBytecode.kLookaroundFail, Registers);
  Word_(2 * Node.CaptureFrom);
  Word_(2 * Node.CaptureCount);
  if Split >= 0 then
    Code[Split] := Code[Split] or Count shl 8;
end;

procedure TCompiler.BackReference(Node: TRegExpBackReference);
var
  I: LongInt;
begin
  Emit(TRegExpBytecode.kBackReference, Ord(IgnoresCase) * kReferenceIgnoreCase or
    Ord(IsUnicode) * kReferenceUnicode or Ord(IsBack) * kReferenceBack);
  Word_(Node.Captures.Count);
  for I := 0 to Node.Captures.Count - 1 do
    Word_(2 * Node.Captures[I].Index);
end;

{ without knowing what follows }
procedure TCompiler.Node(Tree: TRegExpTree);
begin
  Node(Tree, kNoFilter, False);
end;

procedure TCompiler.Node(Tree: TRegExpTree; const Follow: TFilter; HasFollow: Boolean);
var
  I, R: LongInt;
  List: TRegExpList;
  F: TFilter;
  Before: TRegExpFlags;
begin
  { an error for a script, and not a crash }
  if IsStackLow then
    Error := TRegExpError.kAnalysisStackOverflow;
  if Error <> TRegExpError.kNone then
    Exit;
  case Tree.Kind of
    TRegExpNodeKind.kAtom:
      { backwards the last one is read first }
      if IsBack then
        for I := TRegExpAtom(Tree).Characters.Count - 1 downto 0 do
          Character(TRegExpAtom(Tree).Characters[I])
      else
        for I := 0 to TRegExpAtom(Tree).Characters.Count - 1 do
          Character(TRegExpAtom(Tree).Characters[I]);
    TRegExpNodeKind.kClass:
      ClassNode(TRegExpClass(Tree));
    TRegExpNodeKind.kDisjunction:
      Alternatives(TRegExpList(Tree));
    TRegExpNodeKind.kAlternative:
      begin
        List := TRegExpList(Tree);
        if IsBack then
          for I := List.Nodes.Count - 1 downto 0 do
            Node(List.Nodes[I])
        else
          for I := 0 to List.Nodes.Count - 1 do
            if List.Nodes[I].Kind in [TRegExpNodeKind.kQuantifier, TRegExpNodeKind.kCapture, TRegExpNodeKind.kGroup]
              then
            begin
              { what the parts behind it can begin with }
              F := kNoFilter;
              if FirstOfList(List, I + 1, F) then
                Node(List.Nodes[I], F, True)
              else
                Node(List.Nodes[I]);
            end
            else
              Node(List.Nodes[I]);
      end;
    TRegExpNodeKind.kAssertion:
      Assertion(TRegExpAssertion(Tree));
    TRegExpNodeKind.kQuantifier:
      Quantifier(TRegExpQuantifier(Tree), Follow, HasFollow);
    TRegExpNodeKind.kCapture:
      begin
        R := 2 * TRegExpCapture(Tree).Index;
        { backwards the end of the group is reached first }
        Emit(TRegExpBytecode.kSave, R + Ord(IsBack));
        Node(TRegExpCapture(Tree).Body, Follow, HasFollow);
        Emit(TRegExpBytecode.kSave, R + 1 - Ord(IsBack));
      end;
    TRegExpNodeKind.kGroup:
      begin
        Before := Flags;
        Flags := TRegExpGroup(Tree).Flags;
        Node(TRegExpGroup(Tree).Body, Follow, HasFollow);
        Flags := Before;
      end;
    TRegExpNodeKind.kLookaround:
      Lookaround(TRegExpLookaround(Tree));
    TRegExpNodeKind.kBackReference:
      BackReference(TRegExpBackReference(Tree));
  end;
end;

{ every match begins with ^ }
function IsAnchoredAtStart(Tree: TRegExpTree): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if IsStackLow then
    Exit;
  case Tree.Kind of
    TRegExpNodeKind.kAssertion:
      Result := TRegExpAssertion(Tree).AssertionType = TAssertionType.kStartOfInput;
    TRegExpNodeKind.kDisjunction:
      begin
        for I := 0 to TRegExpList(Tree).Nodes.Count - 1 do
          { every alternative needs it }
          if not IsAnchoredAtStart(TRegExpList(Tree).Nodes[I]) then
            Exit;
        Result := True;
      end;
    TRegExpNodeKind.kAlternative:
      for I := 0 to TRegExpList(Tree).Nodes.Count - 1 do
      begin
        if IsAnchoredAtStart(TRegExpList(Tree).Nodes[I]) then
          Exit(True);
        { something is read before it, so that ^ cannot match there }
        if TRegExpList(Tree).Nodes[I].MaxMatch > 0 then
          Exit;
      { this one reads nothing, so look at the next }
      end;
    TRegExpNodeKind.kCapture:
      Result := IsAnchoredAtStart(TRegExpCapture(Tree).Body);
    TRegExpNodeKind.kGroup:
      Result := IsAnchoredAtStart(TRegExpGroup(Tree).Body);
  end;
end;

function CompileRegExp(const Data: TRegExpCompileData; Flags: TRegExpFlags; out Code: TRegExpCode): TRegExpError;
var
  C: TCompiler;
  I: LongInt;
  H: PRegExpHeader;
  F: TFilter;
begin
  { all fields are 0 }
  C := Default(TCompiler);
  C.Flags := Flags;
  { the first ones belong to the match and its groups }
  C.RegisterCount := 2 * (Data.CaptureCount + 1);
  { the header is filled in at the end }
  for I := 1 to kRegExpHeaderWords do
    C.Word_(0);
  I := -1;
  F := kNoFilter;
  { this lets the search skip characters that cannot begin a match }
  if C.FirstOf(Data.Tree, F) and IsUseful(F) then
    I := C.AddFilter(F);
  { the whole match counts as group 0 }
  C.Emit(TRegExpBytecode.kSave, 0);
  C.Node(Data.Tree);
  C.Emit(TRegExpBytecode.kSave, 1);
  C.Emit(TRegExpBytecode.kAccept);
  Result := C.Error;
  if Result <> TRegExpError.kNone then
    Exit;
  H := @C.Code[0];
  H.FirstFilter := I;
  H.RegisterCount := C.RegisterCount;
  H.CaptureCount := Data.CaptureCount;
  H.IsAnchored := Ord(IsAnchoredAtStart(Data.Tree));
  H.IsUnicode := Ord(C.IsUnicode);
  H.MinLength := Data.Tree.MinMatch;
  H.DataStart := C.Count;
  SetLength(C.Code, C.Count + C.DataCount);
  { classes and filters come behind the code }
  for I := 0 to C.DataCount - 1 do
    C.Code[C.Count + I] := C.Data[I];
  Code := C.Code;
end;

end.
