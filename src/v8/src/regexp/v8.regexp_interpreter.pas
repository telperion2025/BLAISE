{ v8.regexp_interpreter - looks for a match. In place of Chromium 150's v8/src/regexp/regexp-interpreter.cc. Copyright
  2011 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.

  What is still to be tried is on a stack of numbers, two for each entry: a position and the place of an instruction, or
  what a register was and the register, as -1 - its number. An entry with kGreedyRetry or kLazyRetry has two more below
  it. }
unit v8.regexp_interpreter;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

type
  TRegExpResult = (kFailure, kSuccess, kStackOverflow);

{ Text has Length bytes or words. The match begins at Start or, if not IsSticky, later. Registers then has where each
  capture begins and ends, or -1; there must be room for all of the header's RegisterCount }
function MatchRegExp(Code: PLongInt; Text: Pointer; Length: LongInt; IsOneByte: Boolean; Start: LongInt;
  IsSticky: Boolean; Registers: PLongInt): TRegExpResult;

implementation

uses
  v8.regexp_ast, v8.regexp_bytecodes;

const
  { of V8: 64 megabytes }
  kMaxStackWords = 16 * 1024 * 1024;

var
  { kept between matches, because making it each time would be slow }
  Stack: array of LongInt;

type
  { made twice: for text with bytes and for text with two bytes }
  TMatcher<T> = record
  private type
    P = ^T;
  public
    Code, Data: PLongInt;
    Text: P;
    Length: LongInt;
    { whether C is in the class at that place in the data }
    function InClass(Where, C: LongInt): Boolean; inline;
    { the character at Position, without reading it }
    function InFilter(Where, Position: LongInt): Boolean; inline;
    { a whole character from left to right }
    function ReadPoint(var Position: LongInt): LongInt;
    { a whole character from right to left }
    function ReadPointBack(var Position: LongInt): LongInt;
    { at an instruction for one character }
    function One(PC: LongInt; var Position: LongInt): Boolean;
    { undoes the last step of a loop }
    function Previous(PC, Position: LongInt): LongInt;
    { a back reference }
    function Refer(PC: LongInt; Registers: PLongInt; var Position: LongInt): Boolean;
    { tries it at one position only }
    function Run(Position: LongInt; Registers: PLongInt): TRegExpResult;
    { tries it at one position after the other }
    function Search(Start: LongInt; IsSticky: Boolean; Registers: PLongInt): TRegExpResult;
  end;

function HasBit(F: PLongInt; C: LongInt): Boolean; inline;
begin
  { all of these share one bit }
  if C > 255 then
    C := 256;
  Result := LongWord(F[C shr 5]) shr (C and 31) and 1 <> 0;
end;

{ of those above 255 }
function InRanges(R: PLongInt; C: LongInt): Boolean;
var
  L, H, M: LongInt;
begin
  L := 0;
  { how many ranges there are, and then their first and last characters }
  H := R[0] - 1;
  Inc(R);
  while L <= H do
  begin
    M := (L + H) shr 1;
    if C > R[2 * M + 1] then
      L := M + 1
    else if C < R[2 * M] then
      H := M - 1
    else
      Exit(True);
  end;
  Result := False;
end;

function TMatcher<T>.InClass(Where, C: LongInt): Boolean;
begin
  { this check needs one look }
  if C < 256 then
    Result := LongWord(Data[Where + C shr 5]) shr (C and 31) and 1 <> 0
  else
    Result := InRanges(Data + Where + kFilterWords, C);
end;

function TMatcher<T>.InFilter(Where, Position: LongInt): Boolean;
begin
  { at the end there is no next character }
  Result := (Position < Length) and HasBit(Data + Where, Text[Position]);
end;

function TMatcher<T>.ReadPoint(var Position: LongInt): LongInt;
begin
  Result := Text[Position];
  Inc(Position);
  { text with bytes has no pairs. The compiler leaves this out there }
  if (SizeOf(T) = 2) and (Result and $FC00 = $D800) and (Position < Length) and
    (LongInt(Text[Position]) and $FC00 = $DC00) then
  begin
    { put the two halves together }
    Result := (Result and $3FF) shl 10 + (LongInt(Text[Position]) and $3FF) + $10000;
    Inc(Position);
  end;
end;

function TMatcher<T>.ReadPointBack(var Position: LongInt): LongInt;
begin
  Dec(Position);
  Result := Text[Position];
  if (SizeOf(T) = 2) and (Result and $FC00 = $DC00) and (Position > 0) and
    (LongInt(Text[Position - 1]) and $FC00 = $D800) then
  begin
    Dec(Position);
    Result := (LongInt(Text[Position]) and $3FF) shl 10 + (Result and $3FF) + $10000;
  end;
end;

function TMatcher<T>.One(PC: LongInt; var Position: LongInt): Boolean;
var
  Kind: TRegExpBytecode;
  Number, C: LongInt;
begin
  Kind := TRegExpBytecode(Code[PC] and 255);
  Number := Code[PC] shr 8;
  { the ones that go backwards are all behind these }
  if Kind >= TRegExpBytecode.kCharBack then
  begin
    if (Position = 0) or (Kind = TRegExpBytecode.kFail) then
      Exit(False);
    { now it is the same kind as the one that goes forwards }
    Kind := TRegExpBytecode(Ord(Kind) - Ord(TRegExpBytecode.kCharBack));
    if Kind >= TRegExpBytecode.kAnyU then
      C := ReadPointBack(Position)
    else
    begin
      Dec(Position);
      C := Text[Position];
    end;
  end
  { nothing left to read }
  else if Position >= Length then
    Exit(False)
  else if Kind >= TRegExpBytecode.kAnyU then
    C := ReadPoint(Position)
  else
  begin
    C := Text[Position];
    Inc(Position);
  end;
  case Kind of
    { the length of the instruction does not matter here }
    TRegExpBytecode.kChar:
      Result := C = Number;
    TRegExpBytecode.kChar2:
      Result := (C = Number) or (C = Code[PC + 1]);
    TRegExpBytecode.kClass, TRegExpBytecode.kClassU:
      Result := InClass(Number, C);
  else
    Result := True;
  end;
end;

{ the position before the last character that One read }
function TMatcher<T>.Previous(PC, Position: LongInt): LongInt;
begin
  Result := Position;
  { a pair is two units, so that has to be read again }
  case TRegExpBytecode(Code[PC] and 255) of
    TRegExpBytecode.kAnyU, TRegExpBytecode.kClassU:
      ReadPointBack(Result);
    TRegExpBytecode.kAnyUBack, TRegExpBytecode.kClassUBack:
      ReadPoint(Result);
    TRegExpBytecode.kCharBack..TRegExpBytecode.kClassBack:
      Inc(Result);
  else
    Dec(Result);
  end;
end;

function TMatcher<T>.Refer(PC: LongInt; Registers: PLongInt; var Position: LongInt): Boolean;
var
  Flags, I, First, Last, Count, Where, A, B: LongInt;
begin
  Flags := Code[PC] shr 8;
  Result := True;
  First := -1;
  Last := -1;
  { of several groups with one name at most one has matched }
  for I := 0 to Code[PC + 1] - 1 do
  begin
    First := Registers[Code[PC + 2 + I]];
    Last := Registers[Code[PC + 2 + I] + 1];
    if (First >= 0) and (Last >= 0) then
      Break;
  end;
  { a group without a match always fits }
  if (First < 0) or (Last < 0) then
    Exit;
  Count := Last - First;
  { behind the position, or before it }
  if Flags and kReferenceBack <> 0 then
    Where := Position - Count
  else
    Where := Position;
  if (Where < 0) or (Where + Count > Length) then
    Exit(False);
  I := 0;
  while I < Count do
  begin
    A := Text[First + I];
    B := Text[Where + I];
    { equal units need no more, unless they may be halves of pairs }
    if (A <> B) or (Flags and kReferenceUnicode <> 0) and (A and $F800 = $D800) then
    begin
      if Flags and kReferenceIgnoreCase = 0 then
      begin
        if A <> B then
          Exit(False);
      end
      else if Flags and kReferenceUnicode <> 0 then
      begin
        { pairs in it are as long as those of the other case }
        A := First + I;
        B := Where + I;
        if CanonicalizeCharacter(ReadPoint(A), True) <> CanonicalizeCharacter(ReadPoint(B), True) then
          Exit(False);
        I := A - First;
        Continue;
      end
      else if CanonicalizeCharacter(A, False) <> CanonicalizeCharacter(B, False) then
        Exit(False);
    end;
    Inc(I);
  end;
  if Flags and kReferenceBack <> 0 then
    Position := Where
  else
    Position := Where + Count;
  { not half of a pair }
  if (SizeOf(T) = 2) and (Flags and kReferenceUnicode <> 0) and (Position > 0) and (Position < Length) and
    (LongInt(Text[Position]) and $FC00 = $DC00) and (LongInt(Text[Position - 1]) and $FC00 = $D800) then
    Result := False;
end;

function IsNewline(C: LongInt): Boolean; inline;
begin
  Result := (C = 10) or (C = 13) or (C = $2028) or (C = $2029);
end;

function TMatcher<T>.Run(Position: LongInt; Registers: PLongInt): TRegExpResult;
label
  Fail;
var
  PC, Top, Instruction, Number, I, N, First, Next, C: LongInt;
  B: Boolean;
  Kind: TRegExpBytecode;
  S: PLongInt;

  { a script that needs much stack is seldom, so it begins small }
  procedure Grow;
  begin
    SetLength(Stack, 2 * System.Length(Stack));
    S := @Stack[0];
  end;

  procedure Push(A, B: LongInt); inline;
  { there is always room for two entries, as a retry writes two at once }
  begin
    if Top + 4 > System.Length(Stack) then
      Grow;
    S[Top] := A;
    S[Top + 1] := B;
    Inc(Top, 2);
  end;

begin
  Top := 0;
  S := @Stack[0];
  { the instructions begin behind the header }
  PC := kRegExpHeaderWords;
  repeat
    Instruction := Code[PC];
    Number := Instruction shr 8;
    case TRegExpBytecode(Instruction and 255) of
      { this and the next few are most of the work, so they do not call anything }
      TRegExpBytecode.kChar:
        begin
          if (Position >= Length) or (Text[Position] <> Number) then
            goto Fail;
          Inc(Position);
          Inc(PC);
        end;
      TRegExpBytecode.kChar2:
        begin
          if (Position >= Length) or (Text[Position] <> Number) and (Text[Position] <> Code[PC + 1]) then
            goto Fail;
          Inc(Position);
          Inc(PC, 2);
        end;
      TRegExpBytecode.kClass:
        begin
          if (Position >= Length) or not InClass(Number, Text[Position]) then
            goto Fail;
          Inc(Position);
          Inc(PC);
        end;
      TRegExpBytecode.kAny, TRegExpBytecode.kAnyU, TRegExpBytecode.kClassU, TRegExpBytecode.kCharBack,
        TRegExpBytecode.kAnyBack..TRegExpBytecode.kClassUBack:
        begin
          if not One(PC, Position) then
            goto Fail;
          Inc(PC);
        end;
      TRegExpBytecode.kChar2Back:
        begin
          if not One(PC, Position) then
            goto Fail;
          Inc(PC, 2);
        end;

      TRegExpBytecode.kFail:
        { go back to the last choice }
        goto Fail;
      TRegExpBytecode.kAccept:
        { the registers have the result }
        Exit(TRegExpResult.kSuccess);

      TRegExpBytecode.kStartOfInput:
        begin
          if Position <> 0 then
            goto Fail;
          Inc(PC);
        end;
      TRegExpBytecode.kStartOfLine:
        begin
          if (Position <> 0) and not IsNewline(Text[Position - 1]) then
            goto Fail;
          Inc(PC);
        end;
      TRegExpBytecode.kEndOfInput:
        begin
          if Position <> Length then
            goto Fail;
          Inc(PC);
        end;
      TRegExpBytecode.kEndOfLine:
        begin
          if (Position <> Length) and not IsNewline(Text[Position]) then
            goto Fail;
          Inc(PC);
        end;
      TRegExpBytecode.kBoundary, TRegExpBytecode.kNonBoundary:
        begin
          B := (Position > 0) and InClass(Number, Text[Position - 1]);
          { it is a boundary if only one side belongs to a word }
          if (Position < Length) and InClass(Number, Text[Position]) then
            B := not B;
          if B <> (TRegExpBytecode(Instruction and 255) = TRegExpBytecode.kBoundary) then
            goto Fail;
          Inc(PC);
        end;

      { the old value goes on the stack, so that going back restores it }
      TRegExpBytecode.kSave:
        begin
          Push(Registers[Number], -1 - Number);
          Registers[Number] := Position;
          Inc(PC);
        end;
      TRegExpBytecode.kSet:
        begin
          Push(Registers[Number], -1 - Number);
          Registers[Number] := Code[PC + 1];
          Inc(PC, 2);
        end;
      TRegExpBytecode.kIncrement:
        begin
          Push(Registers[Number], -1 - Number);
          Inc(Registers[Number]);
          Inc(PC);
        end;
      TRegExpBytecode.kClear:
        begin
          { only what is set needs an entry }
          for I := Number to Number + Code[PC + 1] - 1 do
            if Registers[I] <> -1 then
            begin
              Push(Registers[I], -1 - I);
              Registers[I] := -1;
            end;
          Inc(PC, 2);
        end;

      TRegExpBytecode.kJump:
        PC := Number;
      { the other way is tried if this one fails }
      TRegExpBytecode.kSplit:
        begin
          Push(Position, Number);
          if Top > kMaxStackWords then
            Exit(TRegExpResult.kStackOverflow);
          Inc(PC);
        end;
      TRegExpBytecode.kSplitBack:
        begin
          Push(Position, PC + 1);
          if Top > kMaxStackWords then
            Exit(TRegExpResult.kStackOverflow);
          PC := Number;
        end;
      TRegExpBytecode.kPeek:
        { a choice that cannot work is not even put on the stack }
        if InFilter(Code[PC + 1], Position) then
          Inc(PC, 2)
        else
          PC := Number;
      TRegExpBytecode.kJumpIfLess:
        if Registers[Number] < Code[PC + 1] then
          PC := Code[PC + 2]
        else
          Inc(PC, 3);
      TRegExpBytecode.kEmptyCheck:
        begin
          { a round that read nothing would go on for ever }
          if (Registers[Number] = Position) and ((Code[PC + 1] < 0) or (Registers[Code[PC + 1]] >= Code[PC + 2])) then
            goto Fail;
          Inc(PC, 3);
        end;

      TRegExpBytecode.kGreedy, TRegExpBytecode.kPossessive:
        begin
          { the instruction for one character is behind the five words }
          Kind := TRegExpBytecode(Code[PC + 5] and 255);
          C := Code[PC + 5] shr 8;
          First := Position;
          N := 0;
          { the common ones have loops of their own }
          if Kind in [TRegExpBytecode.kChar, TRegExpBytecode.kClass, TRegExpBytecode.kAny] then
          begin
            { one unit each }
            I := Length;
            { not more than the largest number }
            if Code[PC + 2] < I - Position then
              I := Position + Code[PC + 2];
            case Kind of
              TRegExpBytecode.kChar:
                while (Position < I) and (Text[Position] = C) do
                  Inc(Position);
              TRegExpBytecode.kClass:
                while (Position < I) and InClass(C, Text[Position]) do
                  Inc(Position);
            else
              Position := I;
            end;
            { too few }
            if Position - First < Code[PC + 1] then
              goto Fail;
            { the characters up to First cannot be given back }
            Inc(First, Code[PC + 1]);
          end
          else
          { the others go through One }
          begin
            while N < Code[PC + 2] do
            begin
              I := Position;
              if not One(PC + 5, I) then
                Break;
              Position := I;
              Inc(N);
              { the least number is reached here }
              if N = Code[PC + 1] then
                First := Position;
            end;
            if N < Code[PC + 1] then
              goto Fail;
          end;
          Next := Code[PC + 3];
          N := Code[PC + 4];
          { the next character is known not to fit in most places, so skip those }
          if N >= 0 then
          begin
            { back to where it can go on }
            while (Position <> First) and not InFilter(N, Position) do
              Position := Previous(PC + 5, Position);
            if (Position = First) and not InFilter(N, Position) then
              goto Fail;
          end;
          { one entry stands for all places that are left }
          if (Position <> First) and (TRegExpBytecode(Instruction and 255) = TRegExpBytecode.kGreedy) then
          begin
            Push(First, PC);
            Push(Position, -1 - MaxInt div 2);
          end;
          PC := Next;
        end;

      { as few as possible }
      TRegExpBytecode.kLazy:
        begin
          N := 0;
          { these have to be there }
          while N < Code[PC + 1] do
          begin
            if not One(PC + 5, Position) then
              goto Fail;
            Inc(N);
          end;
          Next := Code[PC + 4];
          if Next >= 0 then
            { take more until what follows can begin }
            while not InFilter(Next, Position) do
            begin
              if (N >= Code[PC + 2]) or not One(PC + 5, Position) then
                goto Fail;
              Inc(N);
            end;
          { more could be taken later }
          if N < Code[PC + 2] then
          begin
            Push(N, PC);
            Push(Position, -2 - MaxInt div 2);
          end;
          PC := Code[PC + 3];
        end;

      TRegExpBytecode.kLookaroundStart:
        begin
          { what is on the stack from here on belongs to the lookaround }
          Registers[Number] := Top;
          { it goes on from here afterwards }
          Registers[Number + 1] := Position;
          Inc(PC);
        end;
      TRegExpBytecode.kLookaroundSucceed:
        begin
          { nothing in it is tried again }
          Top := Registers[Number];
          Position := Registers[Number + 1];
          { if this fails later, its groups have no match again }
          for I := Code[PC + 1] to Code[PC + 1] + Code[PC + 2] - 1 do
            Push(-1, -1 - I);
          Inc(PC, 3);
        end;
      TRegExpBytecode.kLookaroundFail:
        begin
          { the body matched, so the whole thing fails }
          Top := Registers[Number];
          for I := Code[PC + 1] to Code[PC + 1] + Code[PC + 2] - 1 do
            Registers[I] := -1;
          goto Fail;
        end;

      TRegExpBytecode.kBackReference:
        begin
          if not Refer(PC, Registers, Position) then
            goto Fail;
          Inc(PC, 2 + Code[PC + 1]);
        end;
    { the next instruction }
    end;
    Continue;

  { take back what was done until there is another way }
  Fail:
    repeat
      { nothing is left to try }
      if Top = 0 then
        Exit(TRegExpResult.kFailure);
      Dec(Top, 2);
      PC := S[Top + 1];
      Position := S[Top];
      { 0 or more: a place to go on from }
      if PC >= 0 then
        Break;
      { these two values are no register, but mean a loop }
      if PC = -1 - MaxInt div 2 then
      begin
        { kGreedy: one character less }
        First := S[Top - 2];
        PC := S[Top - 1];
        Dec(Top, 2);
        Position := Previous(PC + 5, Position);
        N := Code[PC + 4];
        { again only where what follows can begin }
        if N >= 0 then
        begin
          while (Position <> First) and not InFilter(N, Position) do
            Position := Previous(PC + 5, Position);
          if (Position = First) and not InFilter(N, Position) then
            Continue;
        end;
        if Position <> First then
        begin
          { the entry stays, with the new position }
          S[Top + 2] := Position;
          Inc(Top, 4);
        end;
        PC := Code[PC + 3];
        Break;
      end;
      if PC = -2 - MaxInt div 2 then
      begin
        { kLazy: one more }
        N := S[Top - 2];
        PC := S[Top - 1];
        Dec(Top, 2);
        B := True;
        repeat
          if (N >= Code[PC + 2]) or not One(PC + 5, Position) then
          begin
            B := False;
            Break;
          end;
          Inc(N);
        until (Code[PC + 4] < 0) or InFilter(Code[PC + 4], Position);
        if not B then
          Continue;
        { the entry stays, with one more character }
        if N < Code[PC + 2] then
        begin
          S[Top] := N;
          S[Top + 2] := Position;
          Inc(Top, 4);
        end;
        PC := Code[PC + 3];
        Break;
      end;
      { a register gets back what it had }
      Registers[-1 - PC] := Position;
    until False;
  until False;
end;

function TMatcher<T>.Search(Start: LongInt; IsSticky: Boolean; Registers: PLongInt): TRegExpResult;
var
  H: PRegExpHeader;
  I, Last: LongInt;
  Filter: PLongInt;
begin
  H := PRegExpHeader(Code);
  { in the middle of a pair: begin at its first half }
  if (SizeOf(T) = 2) and (H.IsUnicode <> 0) and (Start > 0) and (Start < Length) and
    (LongInt(Text[Start]) and $FC00 = $DC00) and (LongInt(Text[Start - 1]) and $FC00 = $D800) then
    Dec(Start);
  { nothing has matched yet }
  for I := 0 to H.RegisterCount - 1 do
    Registers[I] := -1;
  Filter := nil;
  if H.FirstFilter >= 0 then
    Filter := Data + H.FirstFilter;
  { with ^ only the very start will do }
  if (H.IsAnchored <> 0) and (Start > 0) then
    Exit(TRegExpResult.kFailure);
  Last := Length;
  { behind this there are not enough characters left }
  if H.MinLength <= Length then
    Last := Length - H.MinLength;
  { only one try }
  if IsSticky or (H.IsAnchored <> 0) then
    Last := Start;
  Result := TRegExpResult.kFailure;
  while Start <= Last do
  begin
    { pass over all characters that cannot be the first }
    if Filter <> nil then
    begin
      while (Start < Length) and (Start <= Last) and not HasBit(Filter, Text[Start]) do
        Inc(Start);
      if (Start > Last) or (Start = Length) then
        Exit;
      { half of a pair is no beginning }
      if (SizeOf(T) = 2) and (H.IsUnicode <> 0) and (Start > 0) and (LongInt(Text[Start]) and $FC00 = $DC00) and
        (LongInt(Text[Start - 1]) and $FC00 = $D800) then
      begin
        Inc(Start);
        Continue;
      end;
    end;
    { a failed try leaves all registers as they were }
    Result := Run(Start, Registers);
    if Result <> TRegExpResult.kFailure then
      Exit;
    { go on behind a whole character }
    if (H.IsUnicode <> 0) and (Start < Length) then
      ReadPoint(Start)
    else
      Inc(Start);
  end;
end;

function MatchRegExp(Code: PLongInt; Text: Pointer; Length: LongInt; IsOneByte: Boolean; Start: LongInt;
  IsSticky: Boolean; Registers: PLongInt): TRegExpResult;
var
  One: TMatcher<Byte>;
  Two: TMatcher<Word>;
begin
  { it grows if it has to }
  if Stack = nil then
    SetLength(Stack, 1024);
  if IsOneByte then
  begin
    One.Code := Code;
    One.Data := Code + PRegExpHeader(Code).DataStart;
    One.Text := Text;
    One.Length := Length;
    Exit(One.Search(Start, IsSticky, Registers));
  end;
  Two.Code := Code;
  Two.Data := Code + PRegExpHeader(Code).DataStart;
  Two.Text := Text;
  Two.Length := Length;
  Result := Two.Search(Start, IsSticky, Registers);
end;

end.
