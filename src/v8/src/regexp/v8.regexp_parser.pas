{ v8.regexp_parser - reads a regular expression. After Chromium 150's v8/src/regexp/regexp-parser.cc. Copyright 2016 the
  V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.

  What is different here: classes with v are computed at once (see v8.regexp_ast), and behind a group with flags of its
  own the ones from before hold again. In the original they do so only for some things: (?i:a)[b] with v matches "aB"
  there. A single character in \q is the same as its other cases, too, as the standard says, but not in the original. }
unit v8.regexp_parser;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.regexp_ast, v8.regexp_error, v8.regexp_flags;

const
  { of captures }
  kMaxCaptures = $7FFF;

type
  TRegExpCompileData = record
    Tree: TRegExpTree;
    { it is nothing but characters, written as they are }
    IsSimple: Boolean;
    ContainsAnchor: Boolean;
    CaptureCount: LongInt;
    { sorted by their names }
    NamedCaptures: TRegExpCaptures;
    Error: TRegExpError;
    ErrorPosition: LongInt;
  end;

{ The text has Length bytes or words. The tree is in ActiveZone. False if there is an error }
function ParseRegExp(Text: Pointer; Length: LongInt; IsOneByte: Boolean; Flags: TRegExpFlags;
  out Data: TRegExpCompileData): Boolean;

implementation

uses
  icu.ucase, icu.uniset, v8.char_predicates, v8.isolate, v8.zone;

const
  kEndMarker = 1 shl 21;

type
  TSubexpressionType = (kInitial, kCapture, kPositiveLookaround, kNegativeLookaround, kGrouping);

  TClassSetOperandType = (kClassSetCharacter, kClassStringDisjunction, kNestedClass, kCharacterClassEscape,
    kClassSetRange);

  TInterval = record
    First, Last: LongInt;
  end;

  { what is read so far of one group }
  TParserState = class(TZoneObject)
  public
    Previous: TParserState;
    GroupType: TSubexpressionType;
    IsBehind: Boolean;
    CaptureIndex: LongInt;
    Name: TCharacters;
    IsNamed: Boolean;
    Flags: TRegExpFlags;
    { captures that take no part if this alternative does }
    NonParticipating: TZoneList<TInterval>;

    { characters that may still become part of a longer atom }
    Characters: TCharacters;
    Terms, Alternatives: TRegExpTrees;
    { () and the like, for which nothing was added }
    IsPendingEmpty: Boolean;

    procedure AddCharacter(C: LongInt);
    procedure AddTree(Tree: TRegExpTree);
    procedure FlushCharacters;
    procedure FinishAlternative;
    function ToTree: TRegExpTree;
    { False if it cannot be repeated }
    function AddQuantifier(Min, Max: LongInt; QuantifierType: TQuantifierType; IsUnicode: Boolean): Boolean;
    procedure NewAlternative(CapturesStarted: LongInt);
    function IsInsideCapture(Index: LongInt): Boolean; overload;
    function IsInsideCapture(const AName: TCharacters): Boolean; overload;
  end;

  { the captures with one name }
  TNameEntry = record
    Name: TCharacters;
    Indices: TZoneList<LongInt>;
  end;

  TRegExpParser = record
    Input: Pointer;
    InputLength: LongInt;
    IsOneByte: Boolean;
    Flags: TRegExpFlags;
    Current, NextPosition: LongInt;
    HasMore, Failed, IsUnicodeForced: Boolean;
    Error: TRegExpError;
    ErrorPosition: LongInt;
    CapturesStarted, CaptureCount: LongInt;
    IsScannedForCaptures, HasNamed, ContainsAnchor: Boolean;
    Captures: TRegExpCaptures;
    { sorted }
    Names: TZoneList<TNameEntry>;
    NamedReferences: TZoneList<TRegExpBackReference>;

    function InputAt(Index: LongInt): LongInt; inline;
    function IsUnicodeMode: Boolean; inline;
    function IgnoresCase: Boolean; inline;
    function HasSets: Boolean; inline;
    function ReadAt(var Position: LongInt): LongInt;
    function Peek: LongInt;
    procedure Advance; overload;
    procedure Advance(Distance: LongInt); overload;
    procedure Reset(Position: LongInt);
    procedure RewindByOne;
    function Position: LongInt;
    procedure Fail(AError: TRegExpError);

    function ParseDisjunction: TRegExpTree;
    function ParseEscape(State: TParserState; out IsAssertion: Boolean): Boolean;
    function ParseOpenParenthesis(State: TParserState): TParserState;
    procedure CloseGroup(var State: TParserState);
    procedure ScanForCaptures(InClass: Boolean);
    function HasNamedCaptures(InClass: Boolean): Boolean;
    function ParseBackReferenceIndex(out Index: LongInt): Boolean;
    function ParseCaptureGroupName(out Name: TCharacters): Boolean;
    function FindName(const Name: TCharacters; out Index: LongInt): Boolean;
    procedure CreateNamedCapture(State: TParserState; Index: LongInt);
    procedure ParseNamedBackReference(State: TParserState);
    procedure PatchNamedBackReferences;
    function GetCapture(Index: LongInt): TRegExpCapture;
    function ParseNumber: LongInt;
    function ParseIntervalQuantifier(out Min, Max: LongInt): Boolean;
    function ParseOctalLiteral: LongInt;
    function ParseHexEscape(Length: LongInt; out Value: LongInt): Boolean;
    function ParseUnicodeEscape(out Value: LongInt): Boolean;
    function ParseCharacterEscape(InClass: Boolean): LongInt;
    function ParsePropertyName(out Name, Value: RawByteString): Boolean;
    function AddProperty(var Ranges: TCharacterRanges; Strings: Pointer; IsNegated: Boolean;
      const Name, Value: RawByteString): Boolean;
    { Strings is nil or a pointer to TClassStrings }
    function TryParseClassEscape(Next: LongInt; InClass: Boolean; var Ranges: TCharacterRanges; Strings: Pointer;
      WithCases: Boolean): Boolean;
    procedure ParseClassRanges(var Ranges: TCharacterRanges; WithCases: Boolean);
    procedure ParseClassAtom(var Ranges: TCharacterRanges; WithCases: Boolean; out C: LongInt; out IsClass: Boolean);
    function ParseCharacterClass: TRegExpClass;
    procedure AddFoldedRange(var Ranges: TCharacterRanges; First, Last: LongInt);
    procedure ParseClassStringDisjunction(var Ranges: TCharacterRanges; var Strings: TClassStrings);
    function ParseClassSetCharacter: LongInt;
    { nil if it is in Ranges, Strings or C }
    function ParseClassSetOperand(out OperandType: TClassSetOperandType; var Ranges: TCharacterRanges;
      var Strings: TClassStrings; out C: LongInt): TRegExpClass; overload;
    function ParseClassSetOperand(out OperandType: TClassSetOperandType): TRegExpClass; overload;
    function ParseClassUnion(IsNegated: Boolean; First: TRegExpClass; LastType: TClassSetOperandType;
      Ranges: TCharacterRanges; Strings: TClassStrings; C: LongInt): TRegExpClass;
    function ParseClassOperation(IsNegated: Boolean; First: TRegExpClass; Operator_: LongInt): TRegExpClass;
  end;

function IsDigit(C: LongInt): Boolean; inline;
begin
  Result := (C >= Ord('0')) and (C <= Ord('9'));
end;

function IsOctal(C: LongInt): Boolean; inline;
begin
  Result := (C >= Ord('0')) and (C <= Ord('7'));
end;

{ -1 if it is none }
function HexValue(C: LongInt): LongInt;
begin
  case C of
    Ord('0')..Ord('9'): Result := C - Ord('0');
    Ord('a')..Ord('f'): Result := C - Ord('a') + 10;
    Ord('A')..Ord('F'): Result := C - Ord('A') + 10;
  else
    Result := -1;
  end;
end;

function IsOneOf(C: LongInt; const Text: ShortString): Boolean;
begin
  Result := (C > 0) and (C < 128) and (Pos(AnsiChar(C), Text) > 0);
end;

function CompareNames(const A, B: TCharacters): LongInt;
var
  I: LongInt;
begin
  I := 0;
  while (I < A.Count) and (I < B.Count) do
  begin
    if A[I] <> B[I] then
      Exit(A[I] - B[I]);
    Inc(I);
  end;
  Result := A.Count - B.Count;
end;

{ --- TParserState --- }

procedure TParserState.AddCharacter(C: LongInt);
begin
  IsPendingEmpty := False;
  Characters.Add(C);
end;

procedure TParserState.FlushCharacters;
begin
  if Characters.Count = 0 then
    Exit;
  Terms.Add(TRegExpAtom.Create(Characters));
  Characters.Clear;
end;

procedure TParserState.AddTree(Tree: TRegExpTree);
begin
  if Tree.Kind = TRegExpNodeKind.kEmpty then
  begin
    IsPendingEmpty := True;
    Exit;
  end;
  IsPendingEmpty := False;
  FlushCharacters;
  Terms.Add(Tree);
end;

procedure TParserState.FinishAlternative;
begin
  FlushCharacters;
  if Terms.Count = 0 then
    Alternatives.Add(TRegExpTree.Create(TRegExpNodeKind.kEmpty, 0, 0))
  else if Terms.Count = 1 then
    Alternatives.Add(Terms[0])
  else
    Alternatives.Add(TRegExpList.Create(TRegExpNodeKind.kAlternative, Terms));
  Terms.Clear;
end;

function TParserState.ToTree: TRegExpTree;
begin
  FinishAlternative;
  if Alternatives.Count = 1 then
    Exit(Alternatives[0]);
  Result := TRegExpList.Create(TRegExpNodeKind.kDisjunction, Alternatives);
end;

function TParserState.AddQuantifier(Min, Max: LongInt; QuantifierType: TQuantifierType; IsUnicode: Boolean): Boolean;
var
  Atom: TRegExpTree;
  Last: TCharacters;
begin
  Result := True;
  if IsPendingEmpty then
  begin
    IsPendingEmpty := False;
    Exit;
  end;
  if Characters.Count > 0 then
  begin
    { it belongs to the last one only }
    Last.Clear;
    Last.Add(Characters.RemoveLast);
    FlushCharacters;
    Atom := TRegExpAtom.Create(Last);
  end
  else
  begin
    Atom := Terms.RemoveLast;
    if (Atom.Kind = TRegExpNodeKind.kLookaround) and (IsUnicode or TRegExpLookaround(Atom).IsBehind) then
      Exit(False);
    if Atom.MaxMatch = 0 then
    begin
      { once is as good as more often }
      if Min > 0 then
        Terms.Add(Atom);
      Exit;
    end;
  end;
  Terms.Add(TRegExpQuantifier.Create(Min, Max, QuantifierType, Atom));
end;

procedure TParserState.NewAlternative(CapturesStarted: LongInt);
var
  I: TInterval;
begin
  FinishAlternative;
  IsPendingEmpty := False;
  if CaptureIndex = CapturesStarted then
    Exit;
  I.First := CaptureIndex + 1;
  I.Last := CapturesStarted;
  if (NonParticipating.Count > 0) and (NonParticipating.Last.Last + 1 = I.Last) then
  begin
    if NonParticipating.Last.First < I.First then
      I.First := NonParticipating.Last.First;
    NonParticipating.RemoveLast;
  end;
  NonParticipating.Add(I);
end;

function TParserState.IsInsideCapture(Index: LongInt): Boolean;
var
  S: TParserState;
begin
  S := Self;
  while S <> nil do
  begin
    if S.GroupType = TSubexpressionType.kCapture then
    begin
      if Index = S.CaptureIndex then
        Exit(True);
      if Index > S.CaptureIndex then
        Exit(False);
    end;
    S := S.Previous;
  end;
  Result := False;
end;

function TParserState.IsInsideCapture(const AName: TCharacters): Boolean;
var
  S: TParserState;
begin
  S := Self;
  while S <> nil do
  begin
    if S.IsNamed and (CompareNames(S.Name, AName) = 0) then
      Exit(True);
    S := S.Previous;
  end;
  Result := False;
end;

{ --- going through the text --- }

function TRegExpParser.InputAt(Index: LongInt): LongInt;
begin
  if IsOneByte then
    Result := PByte(Input)[Index]
  else
    Result := PWord(Input)[Index];
end;

function TRegExpParser.IsUnicodeMode: Boolean;
begin
  Result := IsUnicodeForced or (TRegExpFlag.kUnicode in Flags) or (TRegExpFlag.kUnicodeSets in Flags);
end;

function TRegExpParser.IgnoresCase: Boolean;
begin
  Result := TRegExpFlag.kIgnoreCase in Flags;
end;

function TRegExpParser.HasSets: Boolean;
begin
  Result := TRegExpFlag.kUnicodeSets in Flags;
end;

function TRegExpParser.ReadAt(var Position: LongInt): LongInt;
var
  Trail: LongInt;
begin
  Result := InputAt(Position);
  Inc(Position);
  if (Result and $FC00 = $D800) and IsUnicodeMode and (Position < InputLength) then
  begin
    Trail := InputAt(Position);
    if Trail and $FC00 = $DC00 then
    begin
      Inc(Position);
      Result := (Result and $3FF) shl 10 + (Trail and $3FF) + $10000;
    end;
  end;
end;

function TRegExpParser.Peek: LongInt;
var
  P: LongInt;
begin
  if NextPosition >= InputLength then
    Exit(kEndMarker);
  P := NextPosition;
  Result := ReadAt(P);
end;

procedure TRegExpParser.Advance;
begin
  if NextPosition < InputLength then
  begin
    if IsStackLow then
      Fail(TRegExpError.kStackOverflow)
    else
      Current := ReadAt(NextPosition);
  end
  else
  begin
    Current := kEndMarker;
    { so that Position is the length }
    NextPosition := InputLength + 1;
    HasMore := False;
  end;
end;

procedure TRegExpParser.Advance(Distance: LongInt);
begin
  Inc(NextPosition, Distance - 1);
  Advance;
end;

procedure TRegExpParser.Reset(Position: LongInt);
begin
  NextPosition := Position;
  HasMore := Position < InputLength;
  Advance;
end;

procedure TRegExpParser.RewindByOne;
begin
  if not HasMore then
    Exit;
  if Current > $FFFF then
    Advance(-2)
  else
    Advance(-1);
end;

function TRegExpParser.Position: LongInt;
begin
  Result := NextPosition - 1;
  if (Current <> kEndMarker) and (Current > $FFFF) then
    Dec(Result);
end;

procedure TRegExpParser.Fail(AError: TRegExpError);
begin
  if Failed then
    Exit;
  Failed := True;
  Error := AError;
  ErrorPosition := Position;
  { so that everything comes to an end }
  Current := kEndMarker;
  NextPosition := InputLength;
  HasMore := False;
end;

{ --- groups --- }

function TRegExpParser.ParseDisjunction: TRegExpTree;
var
  Class_: TRegExpClass;
  State: TParserState;
  Ranges: TCharacterRanges;
  Min, Max: LongInt;
  QuantifierType: TQuantifierType;
  IsAssertion: Boolean;
begin
  Result := nil;
  State := TParserState.Create;
  State.Flags := Flags;
  while not Failed do
  begin
    case Current of
      kEndMarker:
        begin
          if State.Previous <> nil then
          begin
            Fail(TRegExpError.kUnterminatedGroup);
            Exit;
          end;
          Exit(State.ToTree);
        end;
      Ord(')'):
        begin
          if State.Previous = nil then
          begin
            Fail(TRegExpError.kUnmatchedParen);
            Exit;
          end;
          CloseGroup(State);
        end;
      Ord('|'):
        begin
          Advance;
          State.NewAlternative(CapturesStarted);
          Continue;
        end;
      Ord('*'), Ord('+'), Ord('?'):
        begin
          Fail(TRegExpError.kNothingToRepeat);
          Exit;
        end;
      Ord('^'):
        begin
          Advance;
          if TRegExpFlag.kMultiline in State.Flags then
            State.AddTree(TRegExpAssertion.Create(TAssertionType.kStartOfLine))
          else
            State.AddTree(TRegExpAssertion.Create(TAssertionType.kStartOfInput));
          ContainsAnchor := True;
          Continue;
        end;
      Ord('$'):
        begin
          Advance;
          if TRegExpFlag.kMultiline in State.Flags then
            State.AddTree(TRegExpAssertion.Create(TAssertionType.kEndOfLine))
          else
            State.AddTree(TRegExpAssertion.Create(TAssertionType.kEndOfInput));
          Continue;
        end;
      Ord('.'):
        begin
          Advance;
          Ranges.Clear;
          if TRegExpFlag.kDotAll in State.Flags then
            AddClassEscape(TStandardCharacterSet.kEverything, Ranges, False)
          else
            AddClassEscape(TStandardCharacterSet.kNotLineTerminator, Ranges, False);
          State.AddTree(TRegExpClass.Create(Ranges));
        end;
      Ord('('):
        begin
          State := ParseOpenParenthesis(State);
          if Failed then
            Exit;
          Flags := State.Flags;
          Continue;
        end;
      Ord('['):
        begin
          Class_ := ParseCharacterClass;
          if Failed then
            Exit;
          State.AddTree(Class_);
        end;
      Ord('\'):
        begin
          if not ParseEscape(State, IsAssertion) then
            Exit;
          if IsAssertion then
            Continue;
        end;
    else
      if (Current = Ord('{')) and ParseIntervalQuantifier(Min, Max) then
      begin
        Fail(TRegExpError.kNothingToRepeat);
        Exit;
      end;
      if IsUnicodeMode and IsOneOf(Current, '{}]') then
      begin
        Fail(TRegExpError.kLoneQuantifierBrackets);
        Exit;
      end;
      State.AddCharacter(Current);
      Advance;
    end;

    Min := 0;
    Max := kRegExpInfinity;
    case Current of
      Ord('*'):
        Advance;
      Ord('+'):
        begin
          Min := 1;
          Advance;
        end;
      Ord('?'):
        begin
          Max := 1;
          Advance;
        end;
      Ord('{'):
        if ParseIntervalQuantifier(Min, Max) then
        begin
          if Max < Min then
          begin
            Fail(TRegExpError.kRangeOutOfOrder);
            Exit;
          end;
        end
        else if IsUnicodeMode then
        begin
          Fail(TRegExpError.kIncompleteQuantifier);
          Exit;
        end
        else
          Continue;
    else
      Continue;
    end;
    QuantifierType := TQuantifierType.kGreedy;
    if Current = Ord('?') then
    begin
      QuantifierType := TQuantifierType.kNonGreedy;
      Advance;
    end;
    if not State.AddQuantifier(Min, Max, QuantifierType, IsUnicodeMode) then
    begin
      Fail(TRegExpError.kInvalidQuantifier);
      Exit;
    end;
  end;
end;

{ False if there is an error }
function TRegExpParser.ParseEscape(State: TParserState; out IsAssertion: Boolean): Boolean;
var
  Escaped, Index: LongInt;
  Ranges: TCharacterRanges;
  Strings: TClassStrings;
  Reference: TRegExpBackReference;
begin
  IsAssertion := False;
  Escaped := Peek;
  case Escaped of
    kEndMarker:
      Fail(TRegExpError.kEscapeAtEndOfPattern);
    Ord('1')..Ord('9'):
      begin
        if ParseBackReferenceIndex(Index) then
        begin
          if State.IsInsideCapture(Index) then
            { it cannot have matched anything yet }
            State.AddTree(TRegExpTree.Create(TRegExpNodeKind.kEmpty, 0, 0))
          else
          begin
            Reference := TRegExpBackReference.Create;
            Reference.Captures.Add(GetCapture(Index));
            State.AddTree(Reference);
          end;
        end
        else if Failed then
        else if IsUnicodeMode then
          Fail(TRegExpError.kInvalidEscape)
        else if Escaped >= Ord('8') then
        begin
          State.AddCharacter(Escaped);
          Advance(2);
        end
        else
        begin
          Advance;
          State.AddCharacter(ParseOctalLiteral);
        end;
      end;
    Ord('0'):
      begin
        Advance;
        if IsUnicodeMode and IsDigit(Peek) then
          Fail(TRegExpError.kInvalidDecimalEscape)
        else
          State.AddCharacter(ParseOctalLiteral);
      end;
    Ord('b'), Ord('B'):
      begin
        Advance(2);
        if Escaped = Ord('b') then
          State.AddTree(TRegExpAssertion.Create(TAssertionType.kBoundary))
        else
          State.AddTree(TRegExpAssertion.Create(TAssertionType.kNonBoundary));
        IsAssertion := True;
      end;
    Ord('d'), Ord('D'), Ord('s'), Ord('S'), Ord('w'), Ord('W'):
      begin
        Ranges.Clear;
        TryParseClassEscape(Escaped, False, Ranges, nil, IsUnicodeMode and IgnoresCase);
        State.AddTree(TRegExpClass.Create(Ranges));
      end;
    Ord('p'), Ord('P'):
      begin
        Ranges.Clear;
        Strings.Clear;
        if not TryParseClassEscape(Escaped, False, Ranges, @Strings, IgnoresCase) then
        begin
          { it is only a letter }
          Advance(2);
          State.AddCharacter(Escaped);
        end
        else if HasSets then
          State.AddTree(TRegExpClass.CreateSet(Ranges, Strings))
        else
          State.AddTree(TRegExpClass.Create(Ranges));
      end;
  else
    if (Escaped = Ord('k')) and (IsUnicodeMode or HasNamedCaptures(False)) then
    begin
      Advance(2);
      ParseNamedBackReference(State);
    end
    else if not Failed then
      State.AddCharacter(ParseCharacterEscape(False));
  end;
  Result := not Failed;
end;

procedure TRegExpParser.CloseGroup(var State: TParserState);
var
  Body: TRegExpTree;
  Capture: TRegExpCapture;
begin
  Advance;
  Body := State.ToTree;
  case State.GroupType of
    TSubexpressionType.kCapture:
      begin
        if State.IsNamed then
          CreateNamedCapture(State, State.CaptureIndex);
        if Failed then
          Exit;
        Capture := GetCapture(State.CaptureIndex);
        Capture.Body := Body;
        Body := Capture;
      end;
    TSubexpressionType.kGrouping:
      Body := TRegExpGroup.Create(Body, State.Flags);
  else
    Body := TRegExpLookaround.Create(Body, State.GroupType = TSubexpressionType.kPositiveLookaround, State.IsBehind,
      State.CaptureIndex + 1, CapturesStarted - State.CaptureIndex);
  end;
  State := State.Previous;
  Flags := State.Flags;
  State.AddTree(Body);
end;

function TRegExpParser.ParseOpenParenthesis(State: TParserState): TParserState;
var
  GroupType: TSubexpressionType;
  NewFlags, Modifiers: TRegExpFlags;
  Flag: TRegExpFlag;
  IsNamed, IsBehind, IsParsingModifiers, IsSetting: Boolean;
  Name: TCharacters;
  Next: LongInt;
begin
  Result := nil;
  IsBehind := State.IsBehind;
  IsNamed := False;
  GroupType := TSubexpressionType.kCapture;
  NewFlags := State.Flags;
  Modifiers := [];
  IsParsingModifiers := False;
  IsSetting := True;
  Name.Clear;
  Advance;
  if Current = Ord('?') then
    repeat
      Next := Peek;
      case Next of
        Ord('-'):
          begin
            Advance;
            IsParsingModifiers := True;
            if not IsSetting then
            begin
              Fail(TRegExpError.kMultipleFlagDashes);
              Exit;
            end;
            IsSetting := False;
          end;
        Ord('m'), Ord('i'), Ord('s'):
          begin
            Advance;
            IsParsingModifiers := True;
            RegExpFlagFromChar(Next, Flag);
            if Flag in Modifiers then
            begin
              Fail(TRegExpError.kRepeatedFlag);
              Exit;
            end;
            Include(Modifiers, Flag);
            if IsSetting then
              Include(NewFlags, Flag)
            else
              Exclude(NewFlags, Flag);
          end;
        Ord(':'):
          begin
            Advance(2);
            IsParsingModifiers := False;
            GroupType := TSubexpressionType.kGrouping;
          end;
        Ord('='), Ord('!'), Ord('<'):
          begin
            if Next = Ord('<') then
              Advance
            else
              Advance(2);
            if IsParsingModifiers then
            begin
              Fail(TRegExpError.kInvalidGroup);
              Exit;
            end;
            if Next = Ord('<') then
            begin
              Next := Peek;
              if (Next <> Ord('=')) and (Next <> Ord('!')) then
              begin
                IsNamed := True;
                HasNamed := True;
                Advance;
                Break;
              end;
              IsBehind := True;
              Advance(2);
            end
            else
              IsBehind := False;
            if Next = Ord('=') then
              GroupType := TSubexpressionType.kPositiveLookaround
            else
              GroupType := TSubexpressionType.kNegativeLookaround;
          end;
      else
        Fail(TRegExpError.kInvalidGroup);
        Exit;
      end;
    until not IsParsingModifiers;
  if not IsSetting and (Modifiers = []) then
  begin
    Fail(TRegExpError.kInvalidFlagGroup);
    Exit;
  end;
  if GroupType = TSubexpressionType.kCapture then
  begin
    if CapturesStarted >= kMaxCaptures then
    begin
      Fail(TRegExpError.kTooManyCaptures);
      Exit;
    end;
    Inc(CapturesStarted);
    if IsNamed and not ParseCaptureGroupName(Name) then
      Exit;
  end;
  Result := TParserState.Create;
  Result.Previous := State;
  Result.GroupType := GroupType;
  Result.IsBehind := IsBehind;
  Result.CaptureIndex := CapturesStarted;
  Result.Name := Name;
  Result.IsNamed := IsNamed;
  Result.Flags := NewFlags;
  Result.NonParticipating.AddAll(State.NonParticipating);
end;

{ How many there are, before they are read }
procedure TRegExpParser.ScanForCaptures(InClass: Boolean);
var
  Saved, Count, C, Level: LongInt;
begin
  Saved := Position;
  Count := CapturesStarted;
  if InClass then
    while Current <> kEndMarker do
    begin
      C := Current;
      Advance;
      if C = Ord('\') then
        Advance
      else if C = Ord(']') then
        Break;
    end;
  while Current <> kEndMarker do
  begin
    C := Current;
    Advance;
    case C of
      Ord('\'):
        Advance;
      Ord('['):
        begin
          Level := 0;
          while Current <> kEndMarker do
          begin
            C := Current;
            Advance;
            if C = Ord('\') then
              Advance
            else if C = Ord('[') then
              Inc(Level, Ord(HasSets))
            else if C = Ord(']') then
            begin
              if Level = 0 then
                Break;
              Dec(Level);
            end;
          end;
        end;
      Ord('('):
        begin
          if Current = Ord('?') then
          begin
            Advance;
            if Current <> Ord('<') then
              Continue;
            Advance;
            if (Current = Ord('=')) or (Current = Ord('!')) then
              Continue;
            HasNamed := True;
          end;
          Inc(Count);
        end;
    end;
  end;
  CaptureCount := Count;
  IsScannedForCaptures := True;
  Reset(Saved);
end;

function TRegExpParser.HasNamedCaptures(InClass: Boolean): Boolean;
begin
  if not HasNamed and not IsScannedForCaptures then
    ScanForCaptures(InClass);
  Result := HasNamed;
end;

function TRegExpParser.ParseBackReferenceIndex(out Index: LongInt): Boolean;
var
  Start: LongInt;
begin
  Start := Position;
  Index := Peek - Ord('0');
  Advance(2);
  while IsDigit(Current) do
  begin
    Index := 10 * Index + Current - Ord('0');
    if Index > kMaxCaptures then
    begin
      Reset(Start);
      Exit(False);
    end;
    Advance;
  end;
  if Index > CapturesStarted then
  begin
    if not IsScannedForCaptures then
      ScanForCaptures(False);
    if Index > CaptureCount then
    begin
      Reset(Start);
      Exit(False);
    end;
  end;
  Result := True;
end;

{ --- names of groups --- }

function TRegExpParser.ParseCaptureGroupName(out Name: TCharacters): Boolean;
var
  C: LongInt;
  IsAtStart: Boolean;

  procedure Add;
  begin
    if C > $FFFF then
    begin
      Name.Add($D7C0 + C shr 10);
      Name.Add($DC00 + C and $3FF);
    end
    else
      Name.Add(C);
  end;

begin
  Name.Clear;
  Result := False;
  { the first character is read once more, as a whole one }
  RewindByOne;
  IsUnicodeForced := True;
  IsAtStart := True;
  repeat
    Advance;
    C := Current;
    if (C = Ord('\')) and (Peek = Ord('u')) then
    begin
      Advance(2);
      if not ParseUnicodeEscape(C) then
      begin
        Fail(TRegExpError.kInvalidUnicodeEscape);
        Break;
      end;
      RewindByOne;
    end;
    if (C = Ord('>')) and not IsAtStart then
    begin
      Result := True;
      Break;
    end;
    if (C = Ord('\')) or (C = kEndMarker) or (IsAtStart and not IsIdentifierStart(C)) or not IsIdentifierPart(C) then
    begin
      Fail(TRegExpError.kInvalidCaptureGroupName);
      Break;
    end;
    Add;
    IsAtStart := False;
  until False;
  IsUnicodeForced := False;
  if Result then
    Advance;
end;

function TRegExpParser.FindName(const Name: TCharacters; out Index: LongInt): Boolean;
var
  Order: LongInt;
begin
  Index := 0;
  while Index < Names.Count do
  begin
    Order := CompareNames(Names[Index].Name, Name);
    if Order >= 0 then
      Exit(Order = 0);
    Inc(Index);
  end;
  Result := False;
end;

procedure TRegExpParser.CreateNamedCapture(State: TParserState; Index: LongInt);
var
  Capture: TRegExpCapture;
  Entry: TNameEntry;
  Where, I, J: LongInt;
  IsDuplicate: Boolean;
begin
  Capture := GetCapture(Index);
  Capture.Name := State.Name;
  Capture.IsNamed := True;
  if FindName(State.Name, Where) then
  begin
    for I := 0 to Names[Where].Indices.Count - 1 do
    begin
      IsDuplicate := True;
      for J := 0 to State.NonParticipating.Count - 1 do
        if (Names[Where].Indices[I] >= State.NonParticipating[J].First) and
          (Names[Where].Indices[I] <= State.NonParticipating[J].Last) then
        begin
          IsDuplicate := False;
          Break;
        end;
      if IsDuplicate then
      begin
        Fail(TRegExpError.kDuplicateCaptureGroupName);
        Exit;
      end;
    end;
  end
  else
  begin
    Entry.Name := State.Name;
    Entry.Indices.Clear;
    Names.InsertAt(Where, Entry);
  end;
  if (State.Previous <> nil) and State.Previous.IsInsideCapture(State.Name) then
  begin
    Fail(TRegExpError.kDuplicateCaptureGroupName);
    Exit;
  end;
  Names.At(Where).Indices.Add(Index);
end;

procedure TRegExpParser.ParseNamedBackReference(State: TParserState);
var
  Name: TCharacters;
  Reference: TRegExpBackReference;
begin
  if Current <> Ord('<') then
  begin
    Fail(TRegExpError.kInvalidNamedReference);
    Exit;
  end;
  Advance;
  if not ParseCaptureGroupName(Name) then
    Exit;
  if State.IsInsideCapture(Name) then
  begin
    State.AddTree(TRegExpTree.Create(TRegExpNodeKind.kEmpty, 0, 0));
    Exit;
  end;
  Reference := TRegExpBackReference.Create;
  Reference.Name := Name;
  State.AddTree(Reference);
  NamedReferences.Add(Reference);
end;

procedure TRegExpParser.PatchNamedBackReferences;
var
  I, J, Where: LongInt;
begin
  for I := 0 to NamedReferences.Count - 1 do
  begin
    if not FindName(NamedReferences[I].Name, Where) then
    begin
      Fail(TRegExpError.kInvalidNamedCaptureReference);
      Exit;
    end;
    for J := 0 to Names[Where].Indices.Count - 1 do
      NamedReferences[I].Captures.Add(GetCapture(Names[Where].Indices[J]));
  end;
end;

function TRegExpParser.GetCapture(Index: LongInt): TRegExpCapture;
begin
  while Captures.Count < Index do
    Captures.Add(TRegExpCapture.Create(Captures.Count + 1));
  Result := Captures[Index - 1];
end;

{ --- numbers and escapes --- }

{ up to kRegExpInfinity }
function TRegExpParser.ParseNumber: LongInt;
var
  Next: LongInt;
begin
  Result := 0;
  while IsDigit(Current) do
  begin
    Next := Current - Ord('0');
    if Result > (kRegExpInfinity - Next) div 10 then
    begin
      repeat
        Advance;
      until not IsDigit(Current);
      Exit(kRegExpInfinity);
    end;
    Result := 10 * Result + Next;
    Advance;
  end;
end;

(* {3}, {3,} or {3,4}. False if it is something else: then nothing was read *)
function TRegExpParser.ParseIntervalQuantifier(out Min, Max: LongInt): Boolean;
var
  Start: LongInt;
begin
  Start := Position;
  Min := 0;
  Max := 0;
  Advance;
  if IsDigit(Current) then
  begin
    Min := ParseNumber;
    Max := Min;
    if Current = Ord(',') then
    begin
      Advance;
      if Current = Ord('}') then
        Max := kRegExpInfinity
      else
        Max := ParseNumber;
    end;
    if Current = Ord('}') then
    begin
      Advance;
      Exit(True);
    end;
  end;
  Reset(Start);
  Result := False;
end;

{ up to 0377 }
function TRegExpParser.ParseOctalLiteral: LongInt;
begin
  Result := Current - Ord('0');
  Advance;
  if IsOctal(Current) then
  begin
    Result := Result * 8 + Current - Ord('0');
    Advance;
    if (Result < 32) and IsOctal(Current) then
    begin
      Result := Result * 8 + Current - Ord('0');
      Advance;
    end;
  end;
end;

function TRegExpParser.ParseHexEscape(Length: LongInt; out Value: LongInt): Boolean;
var
  Start, I, D: LongInt;
begin
  Start := Position;
  Value := 0;
  for I := 1 to Length do
  begin
    D := HexValue(Current);
    if D < 0 then
    begin
      Reset(Start);
      Exit(False);
    end;
    Value := Value * 16 + D;
    Advance;
  end;
  Result := True;
end;

{ behind \u }
function TRegExpParser.ParseUnicodeEscape(out Value: LongInt): Boolean;
var
  Start, Trail, D: LongInt;
begin
  Start := Position;
  if (Current = Ord('{')) and IsUnicodeMode then
  begin
    Advance;
    Value := 0;
    D := HexValue(Current);
    if D >= 0 then
    begin
      while (D >= 0) and (Value <= kMaxCodePoint) do
      begin
        Value := Value * 16 + D;
        if Value > kMaxCodePoint then
          Break;
        Advance;
        D := HexValue(Current);
      end;
      if (Value <= kMaxCodePoint) and (Current = Ord('}')) then
      begin
        Advance;
        Exit(True);
      end;
    end;
    Reset(Start);
    Exit(False);
  end;
  Result := ParseHexEscape(4, Value);
  if Result and IsUnicodeMode and (Value and $FC00 = $D800) and (Current = Ord('\')) then
  begin
    { the other half may be behind it }
    Start := Position;
    if Peek = Ord('u') then
    begin
      Advance(2);
      if ParseHexEscape(4, Trail) and (Trail and $FC00 = $DC00) then
      begin
        Value := (Value and $3FF) shl 10 + (Trail and $3FF) + $10000;
        Exit;
      end;
    end;
    Reset(Start);
  end;
end;

{ from the \ on }
function TRegExpParser.ParseCharacterEscape(InClass: Boolean): LongInt;
var
  C, Control: LongInt;
begin
  Advance;
  C := Current;
  Result := 0;
  case C of
    Ord('f'):
      begin
        Advance;
        Exit(12);
      end;
    Ord('n'):
      begin
        Advance;
        Exit(10);
      end;
    Ord('r'):
      begin
        Advance;
        Exit(13);
      end;
    Ord('t'):
      begin
        Advance;
        Exit(9);
      end;
    Ord('v'):
      begin
        Advance;
        Exit(11);
      end;
    Ord('c'):
      begin
        Control := Peek;
        if ((Control and not 32) >= Ord('A')) and ((Control and not 32) <= Ord('Z')) then
        begin
          Advance(2);
          Exit(Control and $1F);
        end;
        if IsUnicodeMode then
        begin
          Fail(TRegExpError.kInvalidUnicodeEscape);
          Exit;
        end;
        if InClass and (IsDigit(Control) or (Control = Ord('_'))) then
        begin
          Advance(2);
          Exit(Control and $1F);
        end;
        { the c is read again }
        Exit(Ord('\'));
      end;
    Ord('0')..Ord('7'):
      begin
        if (C = Ord('0')) and not IsDigit(Peek) then
        begin
          Advance;
          Exit(0);
        end;
        if IsUnicodeMode then
        begin
          Fail(TRegExpError.kInvalidDecimalEscape);
          Exit;
        end;
        Exit(ParseOctalLiteral);
      end;
    Ord('x'):
      begin
        Advance;
        if ParseHexEscape(2, Result) then
          Exit;
        if IsUnicodeMode then
          Fail(TRegExpError.kInvalidEscape);
        Exit(Ord('x'));
      end;
    Ord('u'):
      begin
        Advance;
        if ParseUnicodeEscape(Result) then
          Exit;
        if IsUnicodeMode then
          Fail(TRegExpError.kInvalidUnicodeEscape);
        Exit(Ord('u'));
      end;
  end;
  if HasSets and InClass and IsOneOf(C, '&-!#%,:;<=>@`~') then
  begin
    Advance;
    Exit(C);
  end;
  if IsUnicodeMode then
  begin
    if IsOneOf(C, '^$\.*+?()[]{}|/') then
      Advance
    else
      Fail(TRegExpError.kInvalidEscape);
    Exit(C);
  end;
  Advance;
  if (C = Ord('k')) and HasNamedCaptures(InClass) then
    Fail(TRegExpError.kInvalidEscape);
  Result := C;
end;

{ --- \p --- }

function TRegExpParser.ParsePropertyName(out Name, Value: RawByteString): Boolean;

  function Read(out S: RawByteString; WithEquals: Boolean): Boolean;
  begin
    S := '';
    Advance;
    while (Current <> Ord('}')) and not (WithEquals and (Current = Ord('='))) do
    begin
      if (Current > 127) or not (AnsiChar(Current) in ['a'..'z', 'A'..'Z', '0'..'9', '_']) or
        (NextPosition >= InputLength) then
        Exit(False);
      S := S + AnsiChar(Current);
      Advance;
    end;
    Result := True;
  end;

begin
  Name := '';
  Value := '';
  if (Current <> Ord('{')) or not Read(Name, True) then
    Exit(False);
  if Current = Ord('=') then
  begin
    if not Read(Value, False) then
      Exit(False);
    { so that it is not taken for none }
    if Value = '' then
      Value := '=';
  end;
  Advance;
  Result := True;
end;

function TRegExpParser.AddProperty(var Ranges: TCharacterRanges; Strings: Pointer; IsNegated: Boolean;
  const Name, Value: RawByteString): Boolean;
var
  Found: TCharacterRanges;

  procedure AddSet(Index: LongInt);
  var
    R: TCodePointRanges;
    S: TArray<TCodePoints>;
    I, J: LongInt;
    Folded: TCharacters;
  begin
    ReadNamedSet(Index, R, S);
    for I := 0 to High(R) do
      Found.Add(CharacterRange(R[I].First, R[I].Last));
    for I := 0 to High(S) do
    begin
      Folded.Clear;
      for J := 0 to High(S[I]) do
        if IgnoresCase then
          Folded.Add(u_foldCase(S[I][J]))
        else
          Folded.Add(S[I][J]);
      AddClassString(TClassStrings(Strings^), Folded);
    end;
  end;

const
  kSequences: array[0..5] of RawByteString = ('Basic_Emoji', 'Emoji_Keycap_Sequence', 'RGI_Emoji_Modifier_Sequence',
    'RGI_Emoji_Flag_Sequence', 'RGI_Emoji_Tag_Sequence', 'RGI_Emoji_ZWJ_Sequence');
var
  Index, I: LongInt;
  IsSequence: Boolean;
begin
  Found.Clear;
  Index := -1;
  Result := True;
  if Value <> '' then
  begin
    if (Name = 'gc') or (Name = 'General_Category') then
      Index := FindNamedSet('gc=' + Value)
    else if (Name = 'sc') or (Name = 'Script') then
      Index := FindNamedSet('sc=' + Value)
    else if (Name = 'scx') or (Name = 'Script_Extensions') then
      Index := FindNamedSet('scx=' + Value);
    if Index < 0 then
      Exit(False);
    AddSet(Index);
  end
  else
  begin
    Index := FindNamedSet('gc=' + Name);
    if Index >= 0 then
      AddSet(Index)
    else if Name = 'Any' then
      Found.Add(CharacterRange(0, kMaxCodePoint))
    else if Name = 'ASCII' then
      Found.Add(CharacterRange(0, 127))
    else if Name = 'Assigned' then
    begin
      AddSet(FindNamedSet('gc=Cn'));
      Found := NegateRanges(Found);
    end
    else
    begin
      IsSequence := Name = 'RGI_Emoji';
      for I := 0 to High(kSequences) do
        IsSequence := IsSequence or (Name = kSequences[I]);
      if IsSequence and (IsNegated or not HasSets) then
        Exit(False);
      if Name = 'RGI_Emoji' then
        for I := 0 to High(kSequences) do
          AddSet(FindNamedSet(kSequences[I]))
      else
      begin
        if Pos('=', Name) = 0 then
          Index := FindNamedSet(Name);
        if Index < 0 then
          Exit(False);
        AddSet(Index);
      end;
    end;
  end;
  if HasSets and IgnoresCase then
    AddCaseEquivalents(Found, True)
  else
    CanonicalizeRanges(Found);
  if IsNegated then
    Found := NegateRanges(Found);
  Ranges.AddAll(Found);
end;

{ --- classes --- }

function TRegExpParser.TryParseClassEscape(Next: LongInt; InClass: Boolean; var Ranges: TCharacterRanges;
  Strings: Pointer; WithCases: Boolean): Boolean;
var
  Kind: TStandardCharacterSet;
  Name, Value: RawByteString;
begin
  Result := True;
  case Next of
    Ord('d'): Kind := TStandardCharacterSet.kDigit;
    Ord('D'): Kind := TStandardCharacterSet.kNotDigit;
    Ord('s'): Kind := TStandardCharacterSet.kWhitespace;
    Ord('S'): Kind := TStandardCharacterSet.kNotWhitespace;
    Ord('w'): Kind := TStandardCharacterSet.kWord;
    Ord('W'): Kind := TStandardCharacterSet.kNotWord;
    Ord('p'), Ord('P'):
      begin
        if not IsUnicodeMode then
          Exit(False);
        Advance(2);
        if not ParsePropertyName(Name, Value) or
          not AddProperty(Ranges, Strings, Next = Ord('P'), Name, Value) then
          if InClass then
            Fail(TRegExpError.kInvalidClassPropertyName)
          else
            Fail(TRegExpError.kInvalidPropertyName);
        Exit;
      end;
  else
    Exit(False);
  end;
  AddClassEscape(Kind, Ranges, WithCases);
  Advance(2);
end;

{ one character, or something like \d }
procedure TRegExpParser.ParseClassAtom(var Ranges: TCharacterRanges; WithCases: Boolean; out C: LongInt;
  out IsClass: Boolean);
var
  Next: LongInt;
begin
  IsClass := False;
  C := Current;
  if C <> Ord('\') then
  begin
    Advance;
    Exit;
  end;
  Next := Peek;
  if Next = kEndMarker then
  begin
    Fail(TRegExpError.kEscapeAtEndOfPattern);
    Exit;
  end;
  if Next = Ord('b') then
  begin
    C := 8;
    Advance(2);
    Exit;
  end;
  if (Next = Ord('-')) and IsUnicodeMode then
  begin
    C := Next;
    Advance(2);
    Exit;
  end;
  IsClass := TryParseClassEscape(Next, True, Ranges, nil, WithCases);
  if not IsClass then
    C := ParseCharacterEscape(True);
end;

procedure TRegExpParser.ParseClassRanges(var Ranges: TCharacterRanges; WithCases: Boolean);
var
  A, B: LongInt;
  IsClassA, IsClassB: Boolean;
begin
  while HasMore and (Current <> Ord(']')) do
  begin
    ParseClassAtom(Ranges, WithCases, A, IsClassA);
    if Failed then
      Exit;
    if Current <> Ord('-') then
    begin
      if not IsClassA then
        Ranges.Add(CharacterRange(A, A));
      Continue;
    end;
    Advance;
    if not HasMore then
      Exit;
    if Current = Ord(']') then
    begin
      if not IsClassA then
        Ranges.Add(CharacterRange(A, A));
      Ranges.Add(CharacterRange(Ord('-'), Ord('-')));
      Exit;
    end;
    ParseClassAtom(Ranges, WithCases, B, IsClassB);
    if Failed then
      Exit;
    if IsClassA or IsClassB then
    begin
      if IsUnicodeMode then
      begin
        Fail(TRegExpError.kInvalidCharacterClass);
        Exit;
      end;
      if not IsClassA then
        Ranges.Add(CharacterRange(A, A));
      Ranges.Add(CharacterRange(Ord('-'), Ord('-')));
      if not IsClassB then
        Ranges.Add(CharacterRange(B, B));
      Continue;
    end;
    if A > B then
    begin
      Fail(TRegExpError.kOutOfOrderCharacterClass);
      Exit;
    end;
    Ranges.Add(CharacterRange(A, B));
  end;
end;

function TRegExpParser.ParseCharacterClass: TRegExpClass;
var
  IsNegated: Boolean;
  Ranges: TCharacterRanges;
  Strings: TClassStrings;
  OperandType: TClassSetOperandType;
  C: LongInt;
begin
  Result := nil;
  Advance;
  IsNegated := Current = Ord('^');
  if IsNegated then
    Advance;
  Ranges.Clear;
  if not HasSets then
  begin
    ParseClassRanges(Ranges, IsUnicodeMode and IgnoresCase);
    if Failed then
      Exit;
    if not HasMore then
    begin
      Fail(TRegExpError.kUnterminatedCharacterClass);
      Exit;
    end;
    Advance;
    Exit(TRegExpClass.Create(Ranges, IsNegated));
  end;
  Strings.Clear;
  if Current = Ord(']') then
  begin
    Advance;
    if IsNegated then
      Ranges.Add(CharacterRange(0, kMaxCodePoint));
    Exit(TRegExpClass.CreateSet(Ranges, Strings));
  end;
  Result := ParseClassSetOperand(OperandType, Ranges, Strings, C);
  if Failed then
    Exit(nil);
  if ((Current = Ord('-')) or (Current = Ord('&'))) and (Peek = Current) then
  begin
    if Result = nil then
    begin
      if OperandType = TClassSetOperandType.kClassSetCharacter then
        AddFoldedRange(Ranges, C, C);
      Result := TRegExpClass.CreateSet(Ranges, Strings);
    end;
    Exit(ParseClassOperation(IsNegated, Result, Current));
  end;
  Result := ParseClassUnion(IsNegated, Result, OperandType, Ranges, Strings, C);
end;

procedure TRegExpParser.AddFoldedRange(var Ranges: TCharacterRanges; First, Last: LongInt);
var
  R: TCharacterRanges;
begin
  R.Clear;
  R.Add(CharacterRange(First, Last));
  if IgnoresCase then
    AddCaseEquivalents(R, True);
  Ranges.AddAll(R);
end;

(* \q{...} *)
procedure TRegExpParser.ParseClassStringDisjunction(var Ranges: TCharacterRanges; var Strings: TClassStrings);
var
  S: TCharacters;
  C: LongInt;

  procedure AddString;
  begin
    if S.Count = 1 then
      AddFoldedRange(Ranges, S[0], S[0])
    else
      AddClassString(Strings, S);
    S.Clear;
  end;

begin
  Advance(2);
  if Current <> Ord('{') then
  begin
    Fail(TRegExpError.kInvalidEscape);
    Exit;
  end;
  Advance;
  S.Clear;
  while HasMore and (Current <> Ord('}')) do
    if Current = Ord('|') then
    begin
      AddString;
      Advance;
    end
    else
    begin
      C := ParseClassSetCharacter;
      if Failed then
        Exit;
      if IgnoresCase then
        C := u_foldCase(C);
      S.Add(C);
    end;
  AddString;
  Advance;
end;

function TRegExpParser.ParseClassSetCharacter: LongInt;
begin
  Result := Current;
  if Result = Ord('\') then
    case Peek of
      Ord('b'):
        begin
          Advance(2);
          Exit(8);
        end;
      kEndMarker:
        begin
          Fail(TRegExpError.kEscapeAtEndOfPattern);
          Exit;
        end;
    else
      Exit(ParseCharacterEscape(True));
    end;
  if IsOneOf(Result, '()[]{}/-\|') then
    Fail(TRegExpError.kInvalidCharacterInClass)
  else if IsOneOf(Result, '&!#$%*+,.:;<=>?@^`~') and (Peek = Result) then
    Fail(TRegExpError.kInvalidClassSetOperation)
  else
    Advance;
end;

function TRegExpParser.ParseClassSetOperand(out OperandType: TClassSetOperandType; var Ranges: TCharacterRanges;
  var Strings: TClassStrings; out C: LongInt): TRegExpClass;
var
  Next: LongInt;
begin
  Result := nil;
  C := 0;
  if Current = Ord('\') then
  begin
    Next := Peek;
    if Next = Ord('q') then
    begin
      OperandType := TClassSetOperandType.kClassStringDisjunction;
      ParseClassStringDisjunction(Ranges, Strings);
      Exit;
    end;
    if TryParseClassEscape(Next, True, Ranges, @Strings, IgnoresCase) then
    begin
      OperandType := TClassSetOperandType.kCharacterClassEscape;
      Exit;
    end;
  end;
  if Current = Ord('[') then
  begin
    OperandType := TClassSetOperandType.kNestedClass;
    Exit(ParseCharacterClass);
  end;
  OperandType := TClassSetOperandType.kClassSetCharacter;
  C := ParseClassSetCharacter;
end;

function TRegExpParser.ParseClassSetOperand(out OperandType: TClassSetOperandType): TRegExpClass;
var
  Ranges: TCharacterRanges;
  Strings: TClassStrings;
  C: LongInt;
begin
  Ranges.Clear;
  Strings.Clear;
  Result := ParseClassSetOperand(OperandType, Ranges, Strings, C);
  if Failed or (Result <> nil) then
    Exit;
  if OperandType = TClassSetOperandType.kClassSetCharacter then
    AddFoldedRange(Ranges, C, C);
  Result := TRegExpClass.CreateSet(Ranges, Strings);
end;

function TRegExpParser.ParseClassUnion(IsNegated: Boolean; First: TRegExpClass; LastType: TClassSetOperandType;
  Ranges: TCharacterRanges; Strings: TClassStrings; C: LongInt): TRegExpClass;
var
  Operand, All: TRegExpClass;
  From: LongInt;
  MayContainStrings: Boolean;
begin
  Result := nil;
  All := First;
  MayContainStrings := (First <> nil) and First.MayContainStrings;
  while HasMore and (Current <> Ord(']')) do
    if Current = Ord('-') then
    begin
      if Peek = Ord('-') then
      begin
        Fail(TRegExpError.kInvalidClassSetOperation);
        Exit;
      end;
      Advance;
      if not HasMore then
        Break;
      if LastType <> TClassSetOperandType.kClassSetCharacter then
      begin
        Fail(TRegExpError.kInvalidCharacterClass);
        Exit;
      end;
      From := C;
      ParseClassSetOperand(LastType, Ranges, Strings, C);
      if Failed then
        Exit;
      if LastType <> TClassSetOperandType.kClassSetCharacter then
      begin
        Fail(TRegExpError.kInvalidCharacterClass);
        Exit;
      end;
      if From > C then
      begin
        Fail(TRegExpError.kOutOfOrderCharacterClass);
        Exit;
      end;
      AddFoldedRange(Ranges, From, C);
      LastType := TClassSetOperandType.kClassSetRange;
    end
    else
    begin
      if LastType = TClassSetOperandType.kClassSetCharacter then
        AddFoldedRange(Ranges, C, C);
      Operand := ParseClassSetOperand(LastType, Ranges, Strings, C);
      if Failed then
        Exit;
      if Operand <> nil then
      begin
        MayContainStrings := MayContainStrings or Operand.MayContainStrings;
        if All = nil then
          All := Operand
        else
          All.Unite(Operand);
      end;
    end;
  if not HasMore then
  begin
    Fail(TRegExpError.kUnterminatedCharacterClass);
    Exit;
  end;
  if LastType = TClassSetOperandType.kClassSetCharacter then
    AddFoldedRange(Ranges, C, C);
  MayContainStrings := MayContainStrings or (Strings.Count > 0);
  Advance;
  if IsNegated and MayContainStrings then
  begin
    Fail(TRegExpError.kNegatedCharacterClassWithStrings);
    Exit;
  end;
  Result := TRegExpClass.CreateSet(Ranges, Strings);
  if All <> nil then
    Result.Unite(All);
  if IsNegated then
    Result.Ranges := NegateRanges(Result.Ranges);
  Result.MayContainStrings := MayContainStrings;
end;

{ A--B or A&&B }
function TRegExpParser.ParseClassOperation(IsNegated: Boolean; First: TRegExpClass; Operator_: LongInt): TRegExpClass;
var
  Operand: TRegExpClass;
  OperandType: TClassSetOperandType;
  MayContainStrings: Boolean;
begin
  Result := First;
  MayContainStrings := First.MayContainStrings;
  if IsNegated and MayContainStrings and (Operator_ = Ord('-')) then
  begin
    Fail(TRegExpError.kNegatedCharacterClassWithStrings);
    Exit;
  end;
  while HasMore and (Current <> Ord(']')) do
  begin
    if (Current <> Operator_) or (Peek <> Operator_) then
    begin
      Fail(TRegExpError.kInvalidClassSetOperation);
      Exit;
    end;
    Advance(2);
    if (Operator_ = Ord('&')) and (Current = Operator_) then
    begin
      Fail(TRegExpError.kInvalidCharacterInClass);
      Exit;
    end;
    Operand := ParseClassSetOperand(OperandType);
    if Failed then
      Exit;
    if Operator_ = Ord('&') then
    begin
      MayContainStrings := MayContainStrings and Operand.MayContainStrings;
      Result.Intersect(Operand);
    end
    else
      Result.Subtract(Operand);
  end;
  if not HasMore then
  begin
    Fail(TRegExpError.kUnterminatedCharacterClass);
    Exit;
  end;
  if IsNegated and MayContainStrings then
  begin
    Fail(TRegExpError.kNegatedCharacterClassWithStrings);
    Exit;
  end;
  Advance;
  if IsNegated then
    Result.Ranges := NegateRanges(Result.Ranges);
  Result.MayContainStrings := MayContainStrings;
end;

{ --- all of it --- }

function ParseRegExp(Text: Pointer; Length: LongInt; IsOneByte: Boolean; Flags: TRegExpFlags;
  out Data: TRegExpCompileData): Boolean;
var
  P: TRegExpParser;
  I, J: LongInt;
begin
  P := Default(TRegExpParser);
  P.Input := Text;
  P.InputLength := Length;
  P.IsOneByte := IsOneByte;
  P.Flags := Flags;
  P.HasMore := Length > 0;
  P.Advance;
  Data := Default(TRegExpCompileData);
  Data.Tree := P.ParseDisjunction;
  if not P.Failed then
    P.PatchNamedBackReferences;
  Data.Error := P.Error;
  Data.ErrorPosition := P.ErrorPosition;
  Result := not P.Failed;
  if not Result then
    Exit;
  Data.CaptureCount := P.CapturesStarted;
  Data.ContainsAnchor := P.ContainsAnchor;
  Data.IsSimple := (Data.Tree.Kind = TRegExpNodeKind.kAtom) and (TRegExpAtom(Data.Tree).Characters.Count = Length) and
    (P.CapturesStarted = 0);
  for I := 0 to P.Names.Count - 1 do
    for J := 0 to P.Names[I].Indices.Count - 1 do
      Data.NamedCaptures.Add(P.GetCapture(P.Names[I].Indices[J]));
end;

end.
