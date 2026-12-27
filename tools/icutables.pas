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

{$mode objfpc}{$H+}

uses SysUtils, Classes, Math;

const
  LastCode = $10FFFF;

type
  TValues = array of LongWord;
  TWords = array of LongWord;

var
  Src, Dst: string;
  Output_, Header: TStringList;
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

{ of the type for these numbers }
function SizeFor(Largest: LongWord): LongInt;
begin
  if Largest > 65535 then Result := 4 else if Largest > 255 then Result := 2 else Result := 1;
end;

function TypeFor(Largest: LongWord): string;
begin
  case SizeFor(Largest) of
    1: Result := 'Byte';
    2: Result := 'Word';
  else
    Result := 'LongWord';
  end;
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
var Count, Shift, Best, BestSize, Size, I: LongInt; Largest: LongWord; Index, Blocks: TWords;
begin
  Count := LastCode + 1;
  while (Count > 1) and (V[Count - 2] = V[LastCode]) do Dec(Count);
  { the last one too, for all that are behind it }
  Count := (Count + 255) and not 255;
  Largest := 0;
  for I := 0 to LastCode do
    if V[I] > Largest then Largest := V[I];
  Best := 0;
  BestSize := MaxInt;
  for Shift := 4 to 8 do
  begin
    Split(V, Shift, Count, Index, Blocks);
    Size := Length(Index) * SizeFor(Length(Blocks) shr Shift - 1) + Length(Blocks) * SizeFor(Largest);
    if Size < BestSize then
    begin
      Best := Shift;
      BestSize := Size;
    end;
  end;
  Split(V, Best, Count, Index, Blocks);
  Output_.Add(Format('  k%sShift = %d;', [Name, Best]));
  Output_.Add(Format('  k%sCount = $%x;', [Name, Count]));
  WriteWords('k' + Name + 'Index', Index, TypeFor(Length(Blocks) shr Best - 1));
  WriteWords('k' + Name + 'Blocks', Blocks, TypeFor(Largest));
  WriteLn(Name, ': ', BestSize, ' bytes, in stretches of ', 1 shl Best);
end;

procedure Finish(const Name: string); forward;

procedure Start(const What, From: string);
begin
  Output_ := TStringList.Create;
  Output_.Add('{ ' + What);
  Output_.Add('  Made by tools/icu.sh from ' + From + '; do not change it here.');
  Output_.Add('  Unicode ' + Version + '. Copyright (c) 1991 and later Unicode, Inc. Unicode licence, see');
  Output_.Add('  THIRD-PARTY.md. }');
end;

{ constants for an interface, from Header }
procedure WriteHeader(const Name, What, From: string);
var Before: TStringList;
begin
  Before := Output_;
  Start(Name + ' - ' + What + '.', From);
  Output_.AddStrings(Header);
  Finish(Name + '.inc');
  Output_ := Before;
end;

procedure Finish(const Name: string);
begin
  Output_.SaveToFile(Dst + '/' + Name);
  Output_.Free;
end;

{ -------------------------------------------------------------- texts --- }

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
    if C < $10000 then W := Concat(W, [LongWord(C)])
    else W := Concat(W, [LongWord($D7C0 + C shr 10), LongWord($DC00 + C and $3FF)]);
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

{ ------------------------------------------------- what characters are --- }

const
  { as in ICU's enumerations UCharCategory, UCharDirection and UJoiningType }
  Categories: array[0..29] of string = ('Cn', 'Lu', 'Ll', 'Lt', 'Lm', 'Lo', 'Mn', 'Me', 'Mc', 'Nd', 'Nl', 'No', 'Zs',
    'Zl', 'Zp', 'Cc', 'Cf', 'Co', 'Cs', 'Pd', 'Ps', 'Pe', 'Pc', 'Po', 'Sm', 'Sc', 'Sk', 'So', 'Pi', 'Pf');
  Directions: array[0..22] of string = ('L', 'R', 'EN', 'ES', 'ET', 'AN', 'CS', 'B', 'S', 'WS', 'ON', 'LRE', 'LRO',
    'AL',
    'RLE', 'RLO', 'PDF', 'NSM', 'BN', 'FSI', 'LRI', 'RLI', 'PDI');
  Joinings: array[0..5] of string = ('U', 'C', 'D', 'L', 'R', 'T');

function Find(const Names: array of string; const S: string): LongInt;
begin
  for Result := 0 to High(Names) do
    if Names[Result] = S then Exit;
  Fail('there is no ' + S);
end;

const
  { the same for ULineBreak, UDecompositionType, UEastAsianWidth, UBidiPairedBracketType and UVerticalOrientation }
  LineBreaks: array[0..48] of string = ('XX', 'AI', 'AL', 'B2', 'BA', 'BB', 'BK', 'CB', 'CL', 'CM', 'CR', 'EX', 'GL',
    'HY',
    'ID', 'IN', 'IS', 'LF', 'NS', 'NU', 'OP', 'PO', 'PR', 'QU', 'SA', 'SG', 'SP', 'SY', 'ZW', 'NL', 'WJ', 'H2', 'H3',
      'JL',
    'JT', 'JV', 'CP', 'CJ', 'HL', 'RI', 'EB', 'EM', 'ZWJ', 'AK', 'AP', 'AS', 'VF', 'VI', 'HH');
  DecompositionTypes: array[0..17] of string = ('None', 'Can', 'Com', 'Enc', 'Fin', 'Font', 'Fra', 'Init', 'Iso', 'Med',
    'Nar', 'Nb', 'Sml', 'Sqr', 'Sub', 'Sup', 'Vert', 'Wide');
  Widths: array[0..5] of string = ('N', 'A', 'H', 'F', 'Na', 'W');
  BracketTypes: array[0..2] of string = ('n', 'o', 'c');
  Orientations: array[0..3] of string = ('R', 'Tr', 'Tu', 'U');
  { in the order of TBinaryProperty in icu.uchar }
  Binaries: array[0..29] of string = ('Alpha', 'WSpace', 'Lower', 'Upper', 'Cased', 'CI', 'SD', 'CWU', 'Ideo', 'UIdeo',
    'DI', 'Gr_Base', 'Gr_Ext', 'ExtPict', 'Emoji', 'EPres', 'EMod', 'EBase', 'EComp', 'RI', 'Bidi_M', 'Bidi_C',
      'Join_C',
    'VS', 'Dash', 'QMark', 'Dia', 'NChar', 'IDS', 'IDC');

{ The numbers of the blocks are in the header, each with where it starts }
procedure MakeBlocks(Blocks: TStringList);
var F, Known: TStringList; Line, S, Name: string; P, I: SizeInt; W: TWords; N: LongInt;
begin
  F := TStringList.Create;
  F.LoadFromFile(Src + '/uchar.h');
  Known := TStringList.Create;
  for Line in F do
  begin
    S := Trim(Line);
    if not S.StartsWith('UBLOCK_') then Continue;
    P := Pos('=', S);
    I := Pos('/*[', S);
    if (P = 0) or (I = 0) or (Pos('[none]', S) > 0) then Continue;
    Name := Trim(Copy(S, 1, P - 1));
    N := StrToInt(Trim(S.Substring(P, Pos(',', S) - P - 1)));
    Known.Values[IntToHex(Hex(Copy(S, I + 3, Pos(']', S) - I - 3)), 6)] := IntToStr(N) + ' ' + Name;
  end;
  F.Free;
  W := nil;
  for S in Blocks do
  begin
    Name := Known.Values[Copy(S, 1, 6)];
    if Name = '' then Fail('there is no block at ' + S);
    W := Concat(W, [LongWord(Hex(Copy(S, 1, 6))), LongWord(Hex(Copy(S, 7, 6))),
      LongWord(StrToInt(Copy(Name, 1, Pos(' ', Name) - 1)))]);
  end;
  Output_.Add('  { of each block the first character, the last one and its UBlockCode; in order }');
  WriteWords('kUnicodeBlocks', W, 'LongWord');
  Header.Clear;
  Header.Add('  UBLOCK_NO_BLOCK = 0;');
  for S in Blocks do
  begin
    Name := Known.Values[Copy(S, 1, 6)];
    P := Pos(' ', Name);
    Header.Add(Format('  %s = %s;', [Copy(Name, P + 1, MaxInt), Copy(Name, 1, P - 1)]));
  end;
  Known.Free;
  WriteHeader('icu.ublock_codes', 'the numbers of Unicode''s blocks, UBlockCode', 'uchar.h');
end;

{ Extensions has the script and, if there are others, these, separated by
  spaces }
procedure MakeScripts(Extensions: TStringList; Script: TValues);
var F, Known, Names: TStringList; Line, S, T, Name: string; P, I: SizeInt; W, Where: TWords; C, N, Last: LongInt;
  L: TWords;
begin
  F := TStringList.Create;
  F.LoadFromFile(Src + '/uscript.h');
  Known := TStringList.Create;
  Names := TStringList.Create;
  Header.Clear;
  Last := 0;
  for Line in F do
  begin
    S := Trim(Line);
    if not S.StartsWith('USCRIPT_') then Continue;
    P := Pos('=', S);
    I := Pos('/*', S);
    if P = 0 then Continue;
    Name := Trim(Copy(S, 1, P - 1));
    if Name = 'USCRIPT_CODE_LIMIT' then Continue;
    T := Trim(S.Substring(P, Pos(',', S) - P - 1));
    { another name for the same }
    if T.StartsWith('USCRIPT_') then Continue;
    N := StrToInt(T);
    Header.Add(Format('  %s = %d;', [Name, N]));
    if I = 0 then Continue;
    T := Copy(Trim(Copy(S, I + 2, MaxInt)), 1, 4);
    if Known.IndexOfName(T) < 0 then Known.Values[T] := IntToStr(N);
    Last := Max(Last, N);
    while Names.Count <= N do Names.Add('');
    Names[N] := T;
  end;
  F.LoadFromFile(Src + '/ppucd.txt');
  WriteHeader('icu.uscript_codes', 'the numbers of the scripts, UScriptCode', 'uscript.h');
  Start('icu.uscript_data - in which scripts characters are used.', 'ppucd.txt and uscript.h');
  { the names that Unicode has; ICU knows more, from ISO 15924 }
  Output_.Add('  { each four letters, and the long name; by the UScriptCode }');
  Output_.Add(Format('  kScriptNames: array[0..%d, 0..1] of PAnsiChar = (', [Last]));
  for N := 0 to Last do
  begin
    T := Names[N];
    S := T;
    for Line in F do
      if Line.StartsWith('value;sc;' + T + ';') then
      begin
        S := Line.Split([';'])[3];
        Break;
      end;
    Output_.Add(Format('    (%s, %s)%s', [QuotedStr(T), QuotedStr(S), Copy(',', 1, Ord(N < Last))]));
  end;
  Output_.Add('  );');
  F.Free;
  W := nil;
  Where := nil;
  for S in Extensions do
  begin
    L := nil;
    for T in S.Split([' ']) do
    begin
      if Known.IndexOfName(T) < 0 then Fail('there is no script ' + T);
      L := Concat(L, [LongWord(StrToInt(Known.Values[T]))]);
      { the others in order }
      for I := High(L) downto 2 do
        if L[I] < L[I - 1] then
        begin
          N := L[I];
          L[I] := L[I - 1];
          L[I - 1] := N;
        end;
    end;
    Where := Concat(Where, [LongWord(Length(W))]);
    W := Concat(W, [L[0], LongWord(Length(L) - 1)], Copy(L, 1, MaxInt));
  end;
  for C := 0 to LastCode do Script[C] := Where[Script[C] - 1];
  Output_.Add('  { where in kScriptLists it is }');
  WriteTable('Script', Script);
  Output_.Add('  { the UScriptCode, how many others there are in Script_Extensions, and these }');
  WriteWords('kScriptLists', W, 'Byte');
  Finish('icu.uscript_data.inc');
  Known.Free;
  Names.Free;
end;

{ Each line has a range, and what is different there from the block that it is
  in; and a block, from what is at the top }
procedure MakeProperties;
type
  { what is written to one table }
  TProps = record
    Main, Shape, Flags, Script: LongWord;
  end;
var
  F, Extensions, Blocks, Mirrors, Brackets: TStringList; Line, Kind, Key, V: string; P: array of string;
  Props, Defaults, Block: TProps; A, B, BlockA, BlockB, I, J, C, N: LongInt; Scx: string; Main, Shape, Flags,
    Script: TValues;

  procedure Put(var Where: LongWord; Shift, Bits, Value: LongInt);
  begin
    Where := Where and not ((LongWord(1) shl Bits - 1) shl Shift) or LongWord(Value) shl Shift;
  end;

  procedure WritePairs(const Name: string; L: TStringList);
  var W: TWords; S: string;
  begin
    W := nil;
    for S in L do W := Concat(W, [LongWord(Hex(Copy(S, 1, 6))), LongWord(Hex(Copy(S, 7, 6)))]);
    WriteWords(Name, W, 'Word');
  end;

begin
  F := TStringList.Create;
  F.LoadFromFile(Src + '/ppucd.txt');
  Main := nil;
  Shape := nil;
  Flags := nil;
  Script := nil;
  SetLength(Main, LastCode + 1);
  SetLength(Shape, LastCode + 1);
  SetLength(Flags, LastCode + 1);
  SetLength(Script, LastCode + 1);
  Extensions := TStringList.Create;
  Blocks := TStringList.Create;
  Mirrors := TStringList.Create;
  Brackets := TStringList.Create;
  Defaults := Default(TProps);
  Block := Defaults;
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
    { the scripts that use it, if there are others than its own }
    Scx := '';
    if Props.Script <> 0 then Scx := Extensions[Props.Script - 1];
    for I := 2 to High(P) do
    begin
      N := Pos('=', P[I]);
      V := Copy(P[I], N + 1, MaxInt);
      Key := Copy(P[I], 1, N - 1);
      case Key of
        'gc': Put(Props.Main, 0, 5, Find(Categories, V));
        'bc': Put(Props.Main, 5, 5, Find(Directions, V));
        'jt': Put(Props.Main, 10, 3, Find(Joinings, V));
        'lb': Put(Props.Shape, 0, 6, Find(LineBreaks, V));
        'dt': Put(Props.Shape, 6, 5, Find(DecompositionTypes, V));
        'ea': Put(Props.Shape, 11, 3, Find(Widths, V));
        'bpt': Put(Props.Shape, 14, 2, Find(BracketTypes, V));
        'vo': Put(Props.Flags, 0, 2, Find(Orientations, V));
        'sc': Scx := V + Copy(Scx, 5, MaxInt);
        'scx': if V = '<script>' then SetLength(Scx, 4) else Scx := Copy(Scx, 1, 4) + ' ' + V;
        'bmg': if V <> '<code point>' then Mirrors.Add(IntToHex(A, 6) + IntToHex(Hex(V), 6));
        'bpb': if V <> '<none>' then Brackets.Add(IntToHex(A, 6) + IntToHex(Hex(V), 6));
        'blk':
          if Kind = 'block' then Blocks.Add(IntToHex(A, 6) + IntToHex(B, 6));
        '':
          for J := 0 to High(Binaries) do
            if P[I] = Binaries[J] then Put(Props.Flags, J + 2, 1, 1)
            else if P[I] = '-' + Binaries[J] then Put(Props.Flags, J + 2, 1, 0);
      end;
    end;
    Props.Script := Extensions.IndexOf(Scx) + 1;
    if Props.Script = 0 then Props.Script := Extensions.Add(Scx) + 1;
    if Kind = 'defaults' then Defaults := Props;
    if Kind = 'block' then
    begin
      Block := Props;
      BlockA := A;
      BlockB := B;
    end;
    for C := A to B do
    begin
      Main[C] := Props.Main;
      Shape[C] := Props.Shape;
      Flags[C] := Props.Flags;
      Script[C] := Props.Script;
    end;
  end;
  F.Free;

  Start('icu.uchar_data - what characters are.', 'ppucd.txt and uchar.h');
  Output_.Add('  { UCharCategory, UCharDirection shl 5 and UJoiningType shl 10 }');
  WriteTable('Props', Main);
  Output_.Add('  { ULineBreak, UDecompositionType shl 6, UEastAsianWidth shl 11 and UBidiPairedBracketType shl 14 }');
  WriteTable('Shape', Shape);
  Output_.Add('  { UVerticalOrientation, and TBinaryProperty from bit 2 on }');
  WriteTable('Flags', Flags);
  Output_.Add('  { the character and its mirror image, in order }');
  WritePairs('kMirrors', Mirrors);
  Output_.Add('  { the bracket and the one that belongs to it, in order }');
  WritePairs('kBrackets', Brackets);
  MakeBlocks(Blocks);
  Finish('icu.uchar_data.inc');
  MakeScripts(Extensions, Script);
  Extensions.Free;
  Blocks.Free;
  Mirrors.Free;
  Brackets.Free;
end;

{ --------------------------------------------- sets of characters --- }

{ The sets that a regular expression can name. Each has the number of its
  ranges and the number of its strings, then for each range how far it is
  behind the one before and how long, less one, and then the strings, each
  with its length. A number has 7 bits in a byte, the lowest first, and the
  highest bit set if there is more }
procedure MakeSets;
type
  TSet_ = record
    Names: string;
    Ranges: TWords;
    Strings: TWords;
    StringCount: LongInt;
  end;
const
  Groups: array[0..7] of string = ('C=Cc,Cf,Cn,Co,Cs', 'L=Ll,Lm,Lo,Lt,Lu', 'LC=Ll,Lt,Lu', 'M=Mc,Me,Mn', 'N=Nd,Nl,No',
    'P=Pc,Pd,Pe,Pf,Pi,Po,Ps', 'S=Sc,Sk,Sm,So', 'Z=Zl,Zp,Zs');
  { what V8 allows, by the short names }
  Wanted: array[0..49] of string = ('Alpha', 'AHex', 'Bidi_C', 'Bidi_M', 'CI', 'Cased', 'CWCF', 'CWCM', 'CWL', 'CWKCF',
    'CWT', 'CWU', 'Dash', 'DI', 'Dep', 'Dia', 'Emoji', 'EComp', 'EBase', 'EMod', 'EPres', 'ExtPict', 'Ext', 'Gr_Base',
    'Gr_Ext', 'Hex', 'IDC', 'IDS', 'Ideo', 'IDSB', 'IDST', 'Join_C', 'LOE', 'Lower', 'Math', 'NChar', 'Pat_Syn',
    'Pat_WS', 'QMark', 'Radical', 'RI', 'STerm', 'SD', 'Term', 'UIdeo', 'Upper', 'VS', 'WSpace', 'XIDC', 'XIDS');
var
  F: TStringList; Sets: array of TSet_; Index: TStringList; Bytes, Starts: TWords; Line, S, V, Key, Names: string;
  P: array of string; I, J, N, A, B: LongInt; T: TText;

  function SetFor(const Name: string): LongInt;
  begin
    Result := Index.IndexOf(Name);
    if Result >= 0 then Exit(PtrInt(Index.Objects[Result]));
    Result := Length(Sets);
    SetLength(Sets, Result + 1);
    Sets[Result] := Default(TSet_);
    Sets[Result].Names := Name;
    Index.AddObject(Name, TObject(PtrInt(Result)));
  end;

  { they come in order }
  procedure AddRange(const Name: string; A, B: LongInt);
  var H: LongInt;
  begin
    with Sets[SetFor(Name)] do
    begin
      H := High(Ranges);
      if (H > 0) and (Ranges[H] + 1 = LongWord(A)) then Ranges[H] := B
      else Ranges := Concat(Ranges, [LongWord(A), LongWord(B)]);
    end;
  end;

  procedure Number(N: LongWord);
  begin
    while N > 127 do
    begin
      Bytes := Concat(Bytes, [N and 127 or 128]);
      N := N shr 7;
    end;
    Bytes := Concat(Bytes, [N]);
  end;

type
  TState = record
    gc, sc, scx: string;
    Binary: array[0..49] of Boolean;
  end;
var
  Defaults, Block, Props: TState; States: array of TState; Owner: array of LongInt; BlockA, BlockB: LongInt; Kind:
    string;
  Last: LongWord;

  procedure Put(const Names: string);
  begin
    if SetFor(Names) >= 0 then AddRange(Names, A, B);
  end;

begin
  Index := TStringList.Create;
  Index.Sorted := True;
  Index.CaseSensitive := True;
  Sets := nil;
  States := nil;
  Owner := nil;
  SetLength(Owner, LastCode + 1);
  F := TStringList.Create;
  F.LoadFromFile(Src + '/ppucd.txt');
  Defaults := Default(TState);
  Defaults.scx := '<script>';
  Block := Defaults;
  BlockA := -1;
  BlockB := -1;
  for Line in F do
  begin
    P := Line.Split([';']);
    if Length(P) < 2 then Continue;
    Kind := P[0];
    if (Kind <> 'defaults') and (Kind <> 'block') and (Kind <> 'unassigned') and (Kind <> 'cp') then Continue;
    ParseRange(P[1], A, B);
    if (Kind = 'cp') and (A >= BlockA) and (B <= BlockB) then Props := Block else Props := Defaults;
    for I := 2 to High(P) do
    begin
      N := Pos('=', P[I]);
      V := Copy(P[I], N + 1, MaxInt);
      Key := Copy(P[I], 1, N - 1);
      if Key = 'gc' then Props.gc := V
      else if Key = 'sc' then Props.sc := V
      else if Key = 'scx' then Props.scx := V
      else if (Key = '') and (V <> '') then
        for J := 0 to High(Wanted) do
          if V = Wanted[J] then Props.Binary[J] := True
          else if (V[1] = '-') and (Copy(V, 2, MaxInt) = Wanted[J]) then Props.Binary[J] := False;
    end;
    if Kind = 'defaults' then Defaults := Props;
    if Kind = 'block' then
    begin
      Block := Props;
      BlockA := A;
      BlockB := B;
    end;
    SetLength(States, Length(States) + 1);
    States[High(States)] := Props;
    for I := A to B do Owner[I] := High(States);
  end;
  B := -1;
  while B < LastCode do
  begin
    A := B + 1;
    B := A;
    while (B < LastCode) and (Owner[B + 1] = Owner[A]) do Inc(B);
    Props := States[Owner[A]];
    Put('gc=' + Props.gc);
    for S in Groups do
      if Pos(Props.gc, Copy(S, Pos('=', S), MaxInt)) > 0 then Put('gc=' + Copy(S, 1, Pos('=', S) - 1));
    Put('sc=' + Props.sc);
    if Props.scx = '<script>' then Put('scx=' + Props.sc)
    else
      for S in Props.scx.Split([' ']) do Put('scx=' + S);
    for J := 0 to High(Wanted) do
      if Props.Binary[J] then Put(Wanted[J]);
  end;
  for S in ['emoji-sequences.txt', 'emoji-zwj-sequences.txt'] do
  begin
    F.LoadFromFile(Src + '/' + S);
    for Line in F do
    begin
      if (Line = '') or (Line[1] = '#') then Continue;
      P := Line.Split([';']);
      V := Trim(P[1]);
      T := nil;
      if (Pos('..', P[0]) = 0) then T := ParseText(P[0]);
      if Length(T) <= 1 then
      begin
        ParseRange(P[0], A, B);
        Put(V);
        Continue;
      end;
      N := SetFor(V);
      Inc(Sets[N].StringCount);
      Sets[N].Strings := Concat(Sets[N].Strings, [LongWord(Length(T))]);
      for A in T do Sets[N].Strings := Concat(Sets[N].Strings, [LongWord(A)]);
    end;
  end;
  { all the names of each }
  F.LoadFromFile(Src + '/ppucd.txt');
  for Line in F do
  begin
    P := Line.Split([';']);
    if Length(P) < 4 then Continue;
    Names := '';
    if P[0] = 'property' then
    begin
      I := 2;
      Key := '';
    end
    else if (P[0] = 'value') and ((P[1] = 'gc') or (P[1] = 'sc')) then
    begin
      I := 2;
      Key := P[1] + '=';
    end
    else Continue;
    for J := I to High(P) do
      if (P[J] <> '') and (Pos(',' + Key + P[J] + ',', Names + ',') = 0) then Names := Names + ',' + Key + P[J];
    if Index.IndexOf(Key + P[I]) >= 0 then Sets[SetFor(Key + P[I])].Names := Copy(Names, 2, MaxInt);
    if (Key = 'sc=') and (Index.IndexOf('scx=' + P[I]) >= 0) then
      Sets[SetFor('scx=' + P[I])].Names := StringReplace(Copy(Names, 2, MaxInt), 'sc=', 'scx=', [rfReplaceAll]);
  end;
  F.Free;
  Bytes := nil;
  Starts := nil;
  Names := '';
  for I := 0 to High(Sets) do
    with Sets[I] do
    begin
      Starts := Concat(Starts, [LongWord(Length(Bytes))]);
      Number(Length(Ranges) div 2);
      Number(StringCount);
      Last := 0;
      for J := 0 to Length(Ranges) div 2 - 1 do
      begin
        Number(Ranges[2 * J] - Last);
        Number(Ranges[2 * J + 1] - Ranges[2 * J]);
        Last := Ranges[2 * J + 1] + 1;
      end;
      for J := 0 to High(Strings) do Number(Strings[J]);
    end;
  Start('icu.uniset_data - the sets of characters that have names.',
    'ppucd.txt, emoji-sequences.txt and emoji-zwj-sequences.txt');
  Output_.Add('  { the names of each, separated by commas }');
  Output_.Add(Format('  kSetNames: array[0..%d] of PAnsiChar = (', [High(Sets)]));
  for I := 0 to High(Sets) do Output_.Add('    ' + QuotedStr(Sets[I].Names) + Copy(',', 1, Ord(I < High(Sets))));
  Output_.Add('  );');
  Output_.Add('  { where in kSetBytes each starts }');
  WriteWords('kSetStarts', Starts, 'LongWord');
  WriteWords('kSetBytes', Bytes, 'Byte');
  WriteLn('Sets: ', Length(Bytes), ' bytes');
  Finish('icu.uniset_data.inc');
  Index.Free;
end;

{ --------------------------------------------- upper and lower case --- }

{ What is different from the character itself, as there are few ways to be
  different. The mappings of one language only are in the code of icu.ucase }
procedure MakeCase;
const
  Simple: array[0..3] of string = ('slc', 'suc', 'stc', 'scf');
  Full: array[0..3] of string = ('lc', 'uc', 'tc', 'cf');
var
  F, Known: TStringList; Line, S, Name, V: string; P: array of string; Values: TValues; Pool: TPool; T: TText;
  C, I, J, N: LongInt; One, Many: array[0..3] of LongInt;
begin
  F := TStringList.Create;
  F.LoadFromFile(Src + '/ppucd.txt');
  Values := nil;
  SetLength(Values, LastCode + 1);
  Known := TStringList.Create;
  Known.Add('0, 0, 0, 0, 0, 0, 0, 0');
  Pool := TPool.Create;
  for Line in F do
  begin
    if not Line.StartsWith('cp;') then Continue;
    P := Line.Split([';']);
    if Pos('.', P[1]) > 0 then Continue;
    C := Hex(P[1]);
    for J := 0 to 3 do
    begin
      One[J] := C;
      Many[J] := 0;
    end;
    for I := 2 to High(P) do
    begin
      N := Pos('=', P[I]);
      if N = 0 then Continue;
      Name := Copy(P[I], 1, N - 1);
      V := Copy(P[I], N + 1, MaxInt);
      for J := 0 to 3 do
        if Name = Simple[J] then One[J] := Hex(V)
        else if Name = Full[J] then
        begin
          T := ParseText(V);
          if Length(T) > 1 then Many[J] := Pool.Add(T);
        end;
    end;
    S := '';
    for J := 0 to 3 do S := S + IntToStr(One[J] - C) + ', ';
    for J := 0 to 3 do S := S + IntToStr(Many[J]) + Copy(', ', 1, 2 * Ord(J < 3));
    N := Known.IndexOf(S);
    if N < 0 then N := Known.Add(S);
    Values[C] := N;
  end;
  F.Free;
  Start('icu.ucase_data - upper and lower case, and case folding.', 'ppucd.txt');
  Output_.Add('  { which of kCases it is }');
  WriteTable('Case', Values);
  Output_.Add('  { what is to be added for lower case, upper case, title case and folded case, one character ' +
    'for one; and where');
  Output_.Add('    in kCaseTexts the same are if they are several characters, or 0 }');
  Output_.Add(Format('  kCases: array[0..%d, 0..7] of LongInt = (', [Known.Count - 1]));
  for I := 0 to Known.Count - 1 do Output_.Add('    (' + Known[I] + ')' + Copy(',', 1, Ord(I < Known.Count - 1)));
  Output_.Add('  );');
  Output_.Add('  { each with its length before it, in UTF-16 }');
  WriteWords('kCaseTexts', Pool.Words, 'Word');
  Finish('icu.ucase_data.inc');
  Known.Free;
end;

{ ------------------------------------------------------ normalization --- }

procedure MakeNormalization;
type
  TTexts = array of TText;
var
  F: TStringList; Line, S: string; A, B, C, I, P: LongInt; Classes_, Decompositions, Mappings, Compatible: TValues;
    Pool: TPool;
  Direct, Loose, Swap_: TTexts; RoundTrip: array of Boolean; Pairs: TStringList; T: TText; Lines: SizeInt;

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
  F.LoadFromFile(Src + '/nfkc.txt');
  Compatible := nil;
  SetLength(Compatible, LastCode + 1);
  Loose := Copy(Direct);
  for Line in F do
  begin
    S := Line;
    P := Pos('#', S);
    if P > 0 then SetLength(S, P - 1);
    S := Trim(S);
    P := Pos('>', S);
    if (P = 0) or (S[1] = '*') then Continue;
    ParseRange(Copy(S, 1, P - 1), A, B);
    T := ParseText(Copy(S, P + 1, MaxInt));
    for C := A to B do Loose[C] := T;
  end;
  { also those that have a canonical decomposition into something that has another one }
  Swap_ := Direct;
  Direct := Loose;
  Loose := Swap_;
  for C := 0 to LastCode do
    if Direct[C] <> nil then
    begin
      I := Pool.Add(Decompose([C]));
      if I <> Decompositions[C] then Compatible[C] := I;
    end;
  Swap_ := Direct;
  Direct := Loose;
  Loose := Swap_;
  { What two characters are together must not be mapped, unless one of the two
    is: ICU would not put them together then, and we would }
  for S in Pairs do
    if (Mappings[Hex(Copy(S, 13, 6))] <> 0) and (Mappings[Hex(Copy(S, 1, 6))] = 0) and (Mappings[Hex(Copy(S, 7,
      6))] = 0) then
      Fail(S + ' would need an exception');
  F.Free;

  Start('icu.normalizer2_data - Unicode''s normalization forms, and the mapping of UTS #46.',
    'nfc.txt, nfkc.txt and uts46.txt');
  Output_.Add('  { the canonical combining class }');
  WriteTable('Ccc', Classes_);
  Output_.Add('  { where in kTexts the canonical decomposition is, to the end; 0 if there is none }');
  WriteTable('Decomposition', Decompositions);
  Output_.Add('  { the same for UTS #46. 1 is nothing at all, and 2 a character that may not be there }');
  WriteTable('Uts46', Mappings);
  Output_.Add('  { the compatibility decomposition, where it is not the canonical one }');
  WriteTable('Compatible', Compatible);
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
  Output_.Add('  { a character and what it is made of, one step only: two characters, or one and 0; in order }');
  I := 0;
  for C := 0 to LastCode do
    if Direct[C] <> nil then Inc(I);
  Output_.Add(Format('  kSteps: array[0..%d, 0..2] of LongInt = (', [I - 1]));
  Line := '   ';
  for C := 0 to LastCode do
  begin
    if Direct[C] = nil then Continue;
    if Length(Direct[C]) > 2 then Fail(IntToHex(C, 4) + ' becomes more than two');
    Dec(I);
    if Length(Direct[C]) = 2 then B := Direct[C][1] else B := 0;
    Line := Line + Format(' ($%x, $%x, $%x)', [C, Direct[C][0], B]);
    if I = 0 then Line := Line + ');' else Line := Line + ',';
    if (Length(Line) > 90) or (I = 0) then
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
  Header := TStringList.Create;
  MakeProperties;
  MakeSets;
  MakeCase;
  MakeNormalization;
end.
