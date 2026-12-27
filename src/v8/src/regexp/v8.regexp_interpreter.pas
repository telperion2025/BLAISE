{ v8.regexp_interpreter - looks for a match. In place of Chromium 150's v8/src/regexp/regexp-interpreter.cc. Copyright
  2011 the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.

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
  Stack: array of LongInt;

type
  TMatcher<T> = record
  private type
    P = ^T;
  public
    Code, Data: PLongInt;
    Text: P;
    Length: LongInt;
    function InClass(Where, C: LongInt): Boolean; inline;
    function InFilter(Where, Position: LongInt): Boolean; inline;
    function ReadPoint(var Position: LongInt): LongInt;
    function ReadPointBack(var Position: LongInt): LongInt;
    { at an instruction for one character }
    function One(PC: LongInt; var Position: LongInt): Boolean;
    function Previous(PC, Position: LongInt): LongInt;
    function Refer(PC: LongInt; Registers: PLongInt; var Position: LongInt): Boolean;
    function Run(Position: LongInt; Registers: PLongInt): TRegExpResult;
    function Search(Start: LongInt; IsSticky: Boolean; Registers: PLongInt): TRegExpResult;
  end;

function HasBit(F: PLongInt; C: LongInt): Boolean; inline;
begin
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
  if C < 256 then
    Result := LongWord(Data[Where + C shr 5]) shr (C and 31) and 1 <> 0
  else
    Result := InRanges(Data + Where + kFilterWords, C);
end;

function TMatcher<T>.InFilter(Where, Position: LongInt): Boolean;
begin
  Result := (Position < Length) and HasBit(Data + Where, Text[Position]);
end;

function TMatcher<T>.ReadPoint(var Position: LongInt): LongInt;
begin
  Result := Text[Position];
  Inc(Position);
  if (SizeOf(T) = 2) and (Result and $FC00 = $D800) and (Position < Length) and
    (LongInt(Text[Position]) and $FC00 = $DC00) then
  begin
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
  if Kind >= TRegExpBytecode.kCharBack then
  begin
    if (Position = 0) or (Kind = TRegExpBytecode.kFail) then
      Exit(False);
    Kind := TRegExpBytecode(Ord(Kind) - Ord(TRegExpBytecode.kCharBack));
    if Kind >= TRegExpBytecode.kAnyU then
      C := ReadPointBack(Position)
    else
    begin
      Dec(Position);
      C := Text[Position];
    end;
  end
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
  for I := 0 to Code[PC + 1] - 1 do
  begin
    First := Registers[Code[PC + 2 + I]];
    Last := Registers[Code[PC + 2 + I] + 1];
    if (First >= 0) and (Last >= 0) then
      Break;
  end;
  if (First < 0) or (Last < 0) then
    Exit;
  Count := Last - First;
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

  procedure Grow;
  begin
    SetLength(Stack, 2 * System.Length(Stack));
    S := @Stack[0];
  end;

  procedure Push(A, B: LongInt); inline;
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
  PC := kRegExpHeaderWords;
  repeat
    Instruction := Code[PC];
    Number := Instruction shr 8;
    case TRegExpBytecode(Instruction and 255) of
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
        goto Fail;
      TRegExpBytecode.kAccept:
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
          if (Position < Length) and InClass(Number, Text[Position]) then
            B := not B;
          if B <> (TRegExpBytecode(Instruction and 255) = TRegExpBytecode.kBoundary) then
            goto Fail;
          Inc(PC);
        end;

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
          if (Registers[Number] = Position) and ((Code[PC + 1] < 0) or (Registers[Code[PC + 1]] >= Code[PC + 2])) then
            goto Fail;
          Inc(PC, 3);
        end;

      TRegExpBytecode.kGreedy, TRegExpBytecode.kPossessive:
        begin
          Kind := TRegExpBytecode(Code[PC + 5] and 255);
          C := Code[PC + 5] shr 8;
          First := Position;
          N := 0;
          if Kind in [TRegExpBytecode.kChar, TRegExpBytecode.kClass, TRegExpBytecode.kAny] then
          begin
            { one unit each }
            I := Length;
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
            if Position - First < Code[PC + 1] then
              goto Fail;
            Inc(First, Code[PC + 1]);
          end
          else
          begin
            while N < Code[PC + 2] do
            begin
              I := Position;
              if not One(PC + 5, I) then
                Break;
              Position := I;
              Inc(N);
              if N = Code[PC + 1] then
                First := Position;
            end;
            if N < Code[PC + 1] then
              goto Fail;
          end;
          Next := Code[PC + 3];
          N := Code[PC + 4];
          if N >= 0 then
          begin
            { back to where it can go on }
            while (Position <> First) and not InFilter(N, Position) do
              Position := Previous(PC + 5, Position);
            if (Position = First) and not InFilter(N, Position) then
              goto Fail;
          end;
          if (Position <> First) and (TRegExpBytecode(Instruction and 255) = TRegExpBytecode.kGreedy) then
          begin
            Push(First, PC);
            Push(Position, -1 - MaxInt div 2);
          end;
          PC := Next;
        end;

      TRegExpBytecode.kLazy:
        begin
          N := 0;
          while N < Code[PC + 1] do
          begin
            if not One(PC + 5, Position) then
              goto Fail;
            Inc(N);
          end;
          Next := Code[PC + 4];
          if Next >= 0 then
            while not InFilter(Next, Position) do
            begin
              if (N >= Code[PC + 2]) or not One(PC + 5, Position) then
                goto Fail;
              Inc(N);
            end;
          if N < Code[PC + 2] then
          begin
            Push(N, PC);
            Push(Position, -2 - MaxInt div 2);
          end;
          PC := Code[PC + 3];
        end;

      TRegExpBytecode.kLookaroundStart:
        begin
          Registers[Number] := Top;
          Registers[Number + 1] := Position;
          Inc(PC);
        end;
      TRegExpBytecode.kLookaroundSucceed:
        begin
          { nothing in it is tried again }
          Top := Registers[Number];
          Position := Registers[Number + 1];
          for I := Code[PC + 1] to Code[PC + 1] + Code[PC + 2] - 1 do
            Push(-1, -1 - I);
          Inc(PC, 3);
        end;
      TRegExpBytecode.kLookaroundFail:
        begin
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
    end;
    Continue;

  Fail:
    repeat
      if Top = 0 then
        Exit(TRegExpResult.kFailure);
      Dec(Top, 2);
      PC := S[Top + 1];
      Position := S[Top];
      if PC >= 0 then
        Break;
      if PC = -1 - MaxInt div 2 then
      begin
        { kGreedy: one character less }
        First := S[Top - 2];
        PC := S[Top - 1];
        Dec(Top, 2);
        Position := Previous(PC + 5, Position);
        N := Code[PC + 4];
        if N >= 0 then
        begin
          while (Position <> First) and not InFilter(N, Position) do
            Position := Previous(PC + 5, Position);
          if (Position = First) and not InFilter(N, Position) then
            Continue;
        end;
        if Position <> First then
        begin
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
        if N < Code[PC + 2] then
        begin
          S[Top] := N;
          S[Top + 2] := Position;
          Inc(Top, 4);
        end;
        PC := Code[PC + 3];
        Break;
      end;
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
  if (SizeOf(T) = 2) and (H.IsUnicode <> 0) and (Start > 0) and (Start < Length) and
    (LongInt(Text[Start]) and $FC00 = $DC00) and (LongInt(Text[Start - 1]) and $FC00 = $D800) then
    Dec(Start);
  for I := 0 to H.RegisterCount - 1 do
    Registers[I] := -1;
  Filter := nil;
  if H.FirstFilter >= 0 then
    Filter := Data + H.FirstFilter;
  if (H.IsAnchored <> 0) and (Start > 0) then
    Exit(TRegExpResult.kFailure);
  Last := Length;
  if H.MinLength <= Length then
    Last := Length - H.MinLength;
  if IsSticky or (H.IsAnchored <> 0) then
    Last := Start;
  Result := TRegExpResult.kFailure;
  while Start <= Last do
  begin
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
    Result := Run(Start, Registers);
    if Result <> TRegExpResult.kFailure then
      Exit;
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
