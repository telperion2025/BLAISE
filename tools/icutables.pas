{ icutables - makes the tables of src/third_party/icu from ICU's data:
  icutables folder-with-the-data folder-for-the-tables. tools/icu.sh fetches
  the data and starts it.

  What a character is is in tables of two steps: Index has the number of a
  block for each stretch of the code, and Blocks has the blocks, of which
  there are few, as many stretches are alike. How long a stretch is decides
  the size, so the best is tried out. Behind the last stretch that is in
  Index all characters are like the last.

  Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
program icutables;

{$mode delphi}{$H+}

uses SysUtils, Classes, Math;

const
  LastCode = $10FFFF;

type
  TValues = array of Word;
  TWords = array of Word;

var
  Src, Dst: string;
  Output_: TStringList;
  Version: string;

procedure Fail(const What: string);
begin
  WriteLn(ErrOutput, 'icutables: ', What);
  Halt(1);
end;

function Hex(const S: string): LongInt;
begin
  Result := StrToInt('$' + Trim(S));
end;

{ 0041 or 0041..005A }
procedure ParseRange(const S: string; out A, B: LongInt);
var P: SizeInt;
begin
  P := Pos('..', S);
  if P = 0 then
  begin
    A := Hex(S);
    B := A;
  end
  else
  begin
    A := Hex(Copy(S, 1, P - 1));
    B := Hex(Copy(S, P + 2, MaxInt));
  end;
end;

{ ---------------------------------------------------------- writing --- }

procedure WriteWords(const Name: string; const W: TWords; const TypeName: string);
var I: SizeInt; Line, S: string;
begin
  Output_.Add(Format('  %s: array[0..%d] of %s = (', [Name, High(W), TypeName]));
  Line := '   ';
  for I := 0 to High(W) do
  begin
    S := ' ' + IntToStr(W[I]);
    if I < High(W) then S := S + ',';
    if Length(Line) + Length(S) > 118 then
    begin
      Output_.Add(Line);
      Line := '   ';
    end;
    Line := Line + S;
  end;
  Output_.Add(Line + ');');
end;

procedure Split(const V: TValues; Shift, Count: LongInt; out Index, Blocks: TWords);
var Size, I, J, K, N, Found: LongInt; Same: Boolean;
begin
  Size := 1 shl Shift;
  N := (Count + Size - 1) shr Shift;
  Index := nil;
  Blocks := nil;
  SetLength(Index, N);
  for I := 0 to N - 1 do
  begin
    Found := -1;
    for J := 0 to Length(Blocks) shr Shift - 1 do
    begin
      Same := True;
      for K := 0 to Size - 1 do
        if Blocks[J shl Shift + K] <> V[I shl Shift + K] then
        begin
          Same := False;
          Break;
        end;
      if Same then
      begin
        Found := J;
        Break;
      end;
    end;
    if Found < 0 then
    begin
      Found := Length(Blocks) shr Shift;
      SetLength(Blocks, Length(Blocks) + Size);
      for K := 0 to Size - 1 do Blocks[Found shl Shift + K] := V[I shl Shift + K];
    end;
    Index[I] := Found;
  end;
end;

procedure WriteTable(const Name: string; const V: TValues);
var Count, Shift, Best, BestSize, Size, Largest, I: LongInt; Index, Blocks: TWords; T: string;
begin
  Count := LastCode + 1;
  while (Count > 1) and (V[Count - 2] = V[LastCode]) do Dec(Count);
  { the last one too, for all that are behind it }
  Count := (Count + 255) and not 255;
  Largest := 0;
  for I := 0 to LastCode do Largest := Max(Largest, V[I]);
  Best := 0;
  BestSize := MaxInt;
  for Shift := 4 to 8 do
  begin
    Split(V, Shift, Count, Index, Blocks);
    Size := Length(Index) * (1 + Ord(Length(Blocks) shr Shift > 256)) + Length(Blocks) * (1 + Ord(Largest > 255));
    if Size < BestSize then
    begin
      Best := Shift;
      BestSize := Size;
    end;
  end;
  Split(V, Best, Count, Index, Blocks);
  Output_.Add(Format('  k%sShift = %d;', [Name, Best]));
  Output_.Add(Format('  k%sCount = $%x;', [Name, Count]));
  if Length(Blocks) shr Best > 256 then T := 'Word' else T := 'Byte';
  WriteWords('k' + Name + 'Index', Index, T);
  if Largest > 255 then T := 'Word' else T := 'Byte';
  WriteWords('k' + Name + 'Blocks', Blocks, T);
  WriteLn(Name, ': ', BestSize, ' bytes, in stretches of ', 1 shl Best);
end;

procedure Start(const What, From: string);
begin
  Output_ := TStringList.Create;
  Output_.Add('{ ' + What);
  Output_.Add('  Made by tools/icu.sh from ' + From + '; do not change it here.');
  Output_.Add('  Unicode ' + Version + '. Copyright (c) 1991 and later Unicode, Inc. Unicode licence, see');
  Output_.Add('  THIRD-PARTY.md. }');
end;

procedure Finish(const Name: string);
begin
  Output_.SaveToFile(Dst + '/' + Name);
  Output_.Free;
end;

{ ------------------------------------------------- what characters are --- }

const
  { as in ICU's enumerations UCharCategory, UCharDirection and UJoiningType }
  Categories: array[0..29] of string = ('Cn', 'Lu', 'Ll', 'Lt', 'Lm', 'Lo', 'Mn', 'Me', 'Mc', 'Nd', 'Nl', 'No', 'Zs',
    'Zl', 'Zp', 'Cc', 'Cf', 'Co', 'Cs', 'Pd', 'Ps', 'Pe', 'Pc', 'Po', 'Sm', 'Sc', 'Sk', 'So', 'Pi', 'Pf');
  Directions: array[0..22] of string = ('L', 'R', 'EN', 'ES', 'ET', 'AN', 'CS', 'B', 'S', 'WS', 'ON', 'LRE', 'LRO', 'AL',
    'RLE', 'RLO', 'PDF', 'NSM', 'BN', 'FSI', 'LRI', 'RLI', 'PDI');
  Joinings: array[0..5] of string = ('U', 'C', 'D', 'L', 'R', 'T');

function Find(const Names: array of string; const S: string): LongInt;
begin
  for Result := 0 to High(Names) do
    if Names[Result] = S then Exit;
  Fail('there is no ' + S);
end;

{ Each line has a range, and what is different there from the block that it is
  in; and a block, from what is at the top }
procedure MakeProperties;
var
  F: TStringList; Line, Kind, V: string; P: array of string; Props, Defaults, Block: LongInt; A, B, BlockA, BlockB, I, C: LongInt;
  Values: TValues;
begin
  F := TStringList.Create;
  F.LoadFromFile(Src + '/ppucd.txt');
  Values := nil;
  SetLength(Values, LastCode + 1);
  Defaults := 0;
  Block := 0;
  BlockA := -1;
  BlockB := -1;
  for Line in F do
  begin
    P := Line.Split([';']);
    if Length(P) < 2 then Continue;
    Kind := P[0];
    if Kind = 'ucd' then Version := P[1];
    if (Kind <> 'defaults') and (Kind <> 'block') and (Kind <> 'unassigned') and (Kind <> 'cp') then Continue;
    ParseRange(P[1], A, B);
    if (Kind = 'cp') and (A >= BlockA) and (B <= BlockB) then Props := Block else Props := Defaults;
    for I := 2 to High(P) do
    begin
      V := Copy(P[I], Pos('=', P[I]) + 1, MaxInt);
      if P[I].StartsWith('gc=') then Props := Props and not 31 or Find(Categories, V)
      else if P[I].StartsWith('bc=') then Props := Props and not (31 shl 5) or Find(Directions, V) shl 5
      else if P[I].StartsWith('jt=') then Props := Props and not (7 shl 10) or Find(Joinings, V) shl 10;
    end;
    if Kind = 'defaults' then Defaults := Props;
    if Kind = 'block' then
    begin
      Block := Props;
      BlockA := A;
      BlockB := B;
    end;
    for C := A to B do Values[C] := Props;
  end;
  F.Free;
  Start('icu.uchar_data - what characters are: UCharCategory, UCharDirection shl 5 and UJoiningType shl 10.', 'ppucd.txt');
  WriteTable('Props', Values);
  Finish('icu.uchar_data.inc');
end;

{ ------------------------------------------------------ normalization --- }

type
  TText = array of LongInt;

  { texts one behind the other in UTF-16, each with its length before it }
  TPool = class
    Known: TStringList;
    Words: TWords;
    constructor Create;
    function Add(const T: TText): LongInt;
  end;

constructor TPool.Create;
begin
  Known := TStringList.Create;
  Known.Sorted := True;
  Known.CaseSensitive := True;
  { 0 to 2 are not texts }
  SetLength(Words, 3);
end;

function TPool.Add(const T: TText): LongInt;
var S: string; C: LongInt; W: TWords; I, N: SizeInt;
begin
  S := '';
  W := nil;
  for C in T do
  begin
    S := S + IntToHex(C, 6);
    if C < $10000 then W := Concat(W, [Word(C)])
    else W := Concat(W, [Word($D7C0 + C shr 10), Word($DC00 + C and $3FF)]);
  end;
  I := Known.IndexOf(S);
  if I >= 0 then Exit(PtrInt(Known.Objects[I]));
  Result := Length(Words);
  if Result + Length(W) >= 65535 then Fail('too many texts');
  Known.AddObject(S, TObject(PtrInt(Result)));
  N := Length(Words);
  SetLength(Words, N + 1 + Length(W));
  Words[N] := Length(W);
  for I := 0 to High(W) do Words[N + 1 + I] := W[I];
end;

function ParseText(const S: string): TText;
var P: string;
begin
  Result := nil;
  for P in Trim(S).Split([' ']) do
    if P <> '' then Result := Concat(Result, [Hex(P)]);
end;

procedure MakeNormalization;
var
  F: TStringList; Line, S: string; A, B, C, I, P: LongInt; Classes_, Decompositions, Mappings: TValues; Pool: TPool;
  Direct: array of TText; RoundTrip: array of Boolean; Pairs: TStringList; T: TText; Lines: SizeInt;

  { all the way down }
  function Decompose(const T: TText): TText;
  var C: LongInt;
  begin
    Result := nil;
    for C in T do
      if Direct[C] = nil then Result := Concat(Result, [C]) else Result := Concat(Result, Decompose(Direct[C]));
  end;

begin
  F := TStringList.Create;
  F.LoadFromFile(Src + '/nfc.txt');
  Classes_ := nil;
  Decompositions := nil;
  Mappings := nil;
  Direct := nil;
  RoundTrip := nil;
  SetLength(Classes_, LastCode + 1);
  SetLength(Decompositions, LastCode + 1);
  SetLength(Mappings, LastCode + 1);
  SetLength(Direct, LastCode + 1);
  SetLength(RoundTrip, LastCode + 1);
  Pool := TPool.Create;
  Pairs := TStringList.Create;
  for Line in F do
  begin
    S := Line;
    P := Pos('#', S);
    if P > 0 then SetLength(S, P - 1);
    S := Trim(S);
    if (S = '') or (S[1] = '*') then Continue;
    P := Pos(':', S);
    if P > 0 then
    begin
      ParseRange(Copy(S, 1, P - 1), A, B);
      for C := A to B do Classes_[C] := StrToInt(Copy(S, P + 1, MaxInt));
      Continue;
    end;
    P := Pos('=', S);
    if P = 0 then P := Pos('>', S);
    ParseRange(Copy(S, 1, P - 1), A, B);
    if A <> B then Fail(S);
    Direct[A] := ParseText(Copy(S, P + 1, MaxInt));
    if S[P] = '=' then
    begin
      RoundTrip[A] := True;
      if Length(Direct[A]) <> 2 then Fail(S);
      Pairs.Add(IntToHex(Direct[A][0], 6) + IntToHex(Direct[A][1], 6) + IntToHex(A, 6));
    end;
  end;
  for C := 0 to LastCode do
    if Direct[C] <> nil then Decompositions[C] := Pool.Add(Decompose(Direct[C]));
  Pairs.Sort;

  F.LoadFromFile(Src + '/uts46.txt');
  for Line in F do
  begin
    S := Line;
    P := Pos('#', S);
    if P > 0 then SetLength(S, P - 1);
    P := Pos('>', S);
    if P = 0 then Continue;
    ParseRange(Copy(S, 1, P - 1), A, B);
    T := ParseText(Copy(S, P + 1, MaxInt));
    if T = nil then I := 1
    else if (Length(T) = 1) and (T[0] = $FFFD) then I := 2
    else I := Pool.Add(Decompose(T));
    for C := A to B do Mappings[C] := I;
  end;
  { What two characters are together must not be mapped, unless one of the two
    is: ICU would not put them together then, and we would }
  for S in Pairs do
    if (Mappings[Hex(Copy(S, 13, 6))] <> 0) and (Mappings[Hex(Copy(S, 1, 6))] = 0) and (Mappings[Hex(Copy(S, 7, 6))] = 0) then
      Fail(S + ' would need an exception');
  F.Free;

  Start('icu.normalizer2_data - Unicode''s normalization form C, and the mapping of UTS #46.', 'nfc.txt and uts46.txt');
  Output_.Add('  { the canonical combining class }');
  WriteTable('Ccc', Classes_);
  Output_.Add('  { where in kTexts the canonical decomposition is, to the end; 0 if there is none }');
  WriteTable('Decomposition', Decompositions);
  Output_.Add('  { the same for UTS #46. 1 is nothing at all, and 2 a character that may not be there }');
  WriteTable('Uts46', Mappings);
  Output_.Add('  { each with its length before it, in UTF-16 }');
  WriteWords('kTexts', Pool.Words, 'Word');
  Output_.Add('  { the first, the second, and what they are together; in order }');
  Output_.Add(Format('  kPairs: array[0..%d, 0..2] of LongInt = (', [Pairs.Count - 1]));
  Lines := 0;
  Line := '   ';
  for S in Pairs do
  begin
    Inc(Lines);
    Line := Line + Format(' ($%x, $%x, $%x)', [Hex(Copy(S, 1, 6)), Hex(Copy(S, 7, 6)), Hex(Copy(S, 13, 6))]);
    if Lines = Pairs.Count then Line := Line + ');' else Line := Line + ',';
    if (Length(Line) > 90) or (Lines = Pairs.Count) then
    begin
      Output_.Add(Line);
      Line := '   ';
    end;
  end;
  WriteLn('texts: ', Length(Pool.Words) * 2, ' bytes, pairs: ', Pairs.Count * 12);
  Finish('icu.normalizer2_data.inc');
end;

begin
  if ParamCount <> 2 then Fail('usage: icutables from to');
  Src := ParamStr(1);
  Dst := ParamStr(2);
  MakeProperties;
  MakeNormalization;
end.
