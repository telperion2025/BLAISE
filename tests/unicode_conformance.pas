{ unicode_conformance - runs the test files that Unicode itself has for text from
  right to left, and for where characters, words, lines and sentences end:
  unicode_conformance folder. tests/unicode.sh fetches the files and starts it.
  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
program unicode_conformance;

{$mode delphi}{$H+}{$scopedenums on}

uses SysUtils, Classes, base.strings.string_view, base.strings.utf_string_conversion_utils, icu.brkiter, icu.ubidi,
  icu.uchar;

const
  { between two characters: something ends there, or it does not }
  Ends = #$C3#$B7;
  GoesOn = #$C3#$97;

var
  Failures: LongInt = 0;

{ only the first ones are shown }
procedure Failed(const FileName, Line: string);
begin
  Inc(Failures);
  if Failures <= 20 then WriteLn(FileName, ' failed: ', Line);
end;

{ a character above 16 bits needs two }
procedure Append(var S: UnicodeString; C: UChar32);
var Buffer: array[0..1] of WideChar; I: SizeInt;
begin
  for I := 0 to Utf16Write(C, @Buffer[0]) - 1 do S := S + Buffer[I];
end;

{ Whether the levels and the order are these. x is a character that has no
  level, and is not in the order. As in the original, a text that runs in one
  direction only gets the level of the paragraph; it looks the same }
function IsLaidOut(X: TUBiDi; const S: UnicodeString; const Level: UBiDiLevel; const Levels,
  Order: TStringArray): Boolean;
var I, K, N, Expected: SizeInt;
begin
  { what a program would do that shows the text }
  X.SetPara(SV(S), Level);
  if Length(Levels) <> Length(S) then Exit(False);
  for I := 0 to High(Levels) do
    if Levels[I] <> 'x' then
    begin
      Expected := StrToInt(Levels[I]);
      if (X.Direction <> TBiDiDirection.Mixed) and (Expected and 1 = X.ParaLevel and 1) then Expected := X.ParaLevel;
      if Expected <> X.GetLevelAt(I) then Exit(False);
    end;
  N := 0;
  { from the left to the right, as it is seen }
  for K in X.GetVisualMap do
    if Levels[K] <> 'x' then
    begin
      if (N > High(Order)) or (StrToInt(Order[N]) <> K) then Exit(False);
      Inc(N);
    end;
  Result := N = Length(Order);
end;

{ BidiTest.txt: classes of characters, and for which directions what comes out }
procedure TestBidi(const FileName: string);
const
  { for each class one character that has it }
  Names: array[0..22] of string = ('L', 'R', 'EN', 'ES', 'ET', 'AN', 'CS', 'B', 'S', 'WS', 'ON', 'LRE', 'LRO', 'AL',
    'RLE', 'RLO', 'PDF', 'NSM', 'BN', 'FSI', 'LRI', 'RLI', 'PDI');
  Samples: array[0..22] of UnicodeChar = ('a', #$05D0, '0', '-', '#', #$0660, ',', #$2029, #9, ' ', '!', #$202A, #$202D,
    #$0627, #$202B, #$202E, #$202C, #$0308, #$00AD, #$2068, #$2066, #$2067, #$2069);
  Directions: array[0..2] of UBiDiLevel = (UBIDI_DEFAULT_LTR, 0, 1);
var
  F: TStringList; Line, C: string; Levels, Order: TStringArray; S: UnicodeString; I, N, Sets: SizeInt; X: TUBiDi;
begin
  F := TStringList.Create;
  F.LoadFromFile(FileName);
  X := TUBiDi.Create;
  Levels := nil;
  Order := nil;
  N := 0;
  for Line in F do
  begin
    { without the remarks }
    if (Line = '') or (Line[1] = '#') then Continue;
    if Line.StartsWith('@Levels:') then
      Levels := Copy(Line, 9).Trim.Split([' '], TStringSplitOptions.ExcludeEmpty)
    else if Line.StartsWith('@Reorder:') then
      Order := Copy(Line, 10).Trim.Split([' '], TStringSplitOptions.ExcludeEmpty)
    else if Line[1] <> '@' then
    begin
      S := '';
      for C in Line.Split([';'])[0].Split([' '], TStringSplitOptions.ExcludeEmpty) do
        for I := 0 to High(Names) do
          if Names[I] = C then S := S + Samples[I];
      { a bit for each direction that is to be tried }
      Sets := StrToInt(Line.Split([';'])[1].Trim);
      for I := 0 to 2 do
        if Sets shr I and 1 <> 0 then
        begin
          Inc(N);
          if not IsLaidOut(X, S, Directions[I], Levels, Order) then Failed('BidiTest.txt', Line);
        end;
    end;
  end;
  WriteLn('BidiTest.txt: ', N, ' tests');
  X.Free;
  F.Free;
end;

{ BidiCharacterTest.txt: text; direction; level of the paragraph; levels; order }
procedure TestBidiCharacters(const FileName: string);
const
  Directions: array[0..2] of UBiDiLevel = (0, 1, UBIDI_DEFAULT_LTR);
var
  F: TStringList; Line, C: string; Fields, Levels: TStringArray; S: UnicodeString; N: SizeInt; X: TUBiDi;
begin
  F := TStringList.Create;
  F.LoadFromFile(FileName);
  X := TUBiDi.Create;
  N := 0;
  for Line in F do
  begin
    if (Line = '') or (Line[1] = '#') then Continue;
    Fields := Line.Split([';']);
    S := '';
    { the characters are written as numbers with 16 digits }
    for C in Fields[0].Split([' ']) do Append(S, StrToInt('$' + C));
    Levels := Fields[3].Split([' ']);
    Inc(N);
    if not IsLaidOut(X, S, Directions[StrToInt(Fields[1])], Levels, Fields[4].Split([' '],
      TStringSplitOptions.ExcludeEmpty)) or
      (X.ParaLevel <> StrToInt(Fields[2])) then Failed('BidiCharacterTest.txt', Line);
  end;
  WriteLn('BidiCharacterTest.txt: ', N, ' tests');
  X.Free;
  F.Free;
end;

{ Chromium has changed one of Unicode's rules: a colon is not part of a word, not
  even between two letters. So both ends are put in there; Parts are the
  characters and the signs between them }
procedure SplitAtColons(var Parts: TStringArray);
var I, J: SizeInt;
begin
  for I := 1 to High(Parts) - 2 do
    if (Parts[I] = '003A') and (Parts[I - 1] = GoesOn) then
    begin
      Parts[I - 1] := Ends;
      J := I + 1;
      { marks stay with the colon }
      while (Parts[J] = GoesOn) and (Parts[J + 1] = '0308') do Inc(J, 2);
      Parts[J] := Ends;
    end;
end;

{ the others: characters with a sign between them, whether one ends there }
procedure TestBreaks(const Folder, Name: string; Rules: TBreakRules);
var
  F: TStringList; Line, Part: string; Parts: TStringArray; S: UnicodeString; Expected: array of SizeInt; N,
    I: SizeInt; B: TBreakIterator;
  OK: Boolean;
begin
  F := TStringList.Create;
  F.LoadFromFile(Folder + '/' + Name);
  B := TBreakIterator.Create(Rules);
  N := 0;
  for Line in F do
  begin
    if (Line = '') or (Line[1] = '#') then Continue;
    S := '';
    Expected := nil;
    Parts := Line.Split(['#'])[0].Trim.Split([' ']);
    if Rules = TBreakRules.Word then SplitAtColons(Parts);
    { puts the text together, and notes where something ends }
    for Part in Parts do
      if Part = Ends then Insert(Length(S), Expected, Length(Expected))
      else if Part <> GoesOn then Append(S, StrToInt('$' + Part));
    { a line does not end before the text }
    if Expected[0] <> 0 then Insert(0, Expected, 0);
    B.SetText(SV(S));
    { from one end to the next, and there may be no more of them }
    OK := True;
    for I := 0 to High(Expected) do
    begin
      OK := OK and (B.Current = Expected[I]);
      if I < High(Expected) then B.Next;
    end;
    OK := OK and (B.Next = UBRK_DONE);
    Inc(N);
    if not OK then Failed(Name, Line);
  end;
  WriteLn(Name, ': ', N, ' tests');
  B.Free;
  F.Free;
end;

begin
  { it needs to be told where the files are }
  if ParamCount <> 1 then
  begin
    WriteLn(ErrOutput, 'usage: unicode_conformance folder');
    Halt(2);
  end;
  TestBidi(ParamStr(1) + '/BidiTest.txt');
  TestBidiCharacters(ParamStr(1) + '/BidiCharacterTest.txt');
  TestBreaks(ParamStr(1), 'GraphemeBreakTest.txt', TBreakRules.Character);
  TestBreaks(ParamStr(1), 'WordBreakTest.txt', TBreakRules.Word);
  TestBreaks(ParamStr(1), 'LineBreakTest.txt', TBreakRules.Line);
  TestBreaks(ParamStr(1), 'SentenceBreakTest.txt', TBreakRules.Sentence);
  WriteLn(Failures, ' failed');
  if Failures <> 0 then Halt(1);
end.
