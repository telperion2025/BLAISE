{ encodingtables - makes the tables of src/third_party/icu/icu.ucnv from the
  WHATWG's: encodingtables folder-with-the-data folder-for-the-tables.
  tools/encodings.sh fetches the data and starts it.

  Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
program encodingtables;

{$mode delphi}{$H+}

uses SysUtils, Classes;

{ a character for each number }
type
  TCodes = array of LongInt;

const
  { those of one byte a character, in the order of the standard, with the name
    of the index: ISO-8859-8-I has that of ISO-8859-8 }
  kSingleByte: array[0..26] of string = ('ibm866', 'iso-8859-2', 'iso-8859-3', 'iso-8859-4', 'iso-8859-5',
    'iso-8859-6', 'iso-8859-7', 'iso-8859-8', 'iso-8859-10', 'iso-8859-13', 'iso-8859-14', 'iso-8859-15',
    'iso-8859-16', 'koi8-r', 'koi8-u', 'macintosh', 'windows-874', 'windows-1250', 'windows-1251', 'windows-1252',
    'windows-1253', 'windows-1254', 'windows-1255', 'windows-1256', 'windows-1257', 'windows-1258',
    'x-mac-cyrillic');

var
  Src: string;
  Output_: TStringList;

procedure Fail(const What: string);
begin
  WriteLn(ErrOutput, 'encodingtables: ', What);
  Halt(1);
end;

{ The code point for each number, or 0. Size is 0 if it is only known at the
  end. }
function ReadIndex(const Name: string; Size: Integer): TCodes;
var
  Lines: TStringList;
  Line: string;
  i, Tab, Number: Integer;
begin
  Result := nil;
  SetLength(Result, Size);
  Lines := TStringList.Create;
  Lines.LoadFromFile(Src + '/index-' + Name + '.txt');
  for i := 0 to Lines.Count - 1 do
  begin
    Line := Lines[i];
    Tab := Pos(#9, Line);
    { empty lines and those with a sign say nothing }
    if (Line = '') or (Line[1] = '#') then
      Continue;
    if Tab = 0 then
      Fail(Name + ': what is ' + Line);
    Number := StrToInt(Trim(Copy(Line, 1, Tab - 1)));
    if Number >= Length(Result) then
    begin
      if Size <> 0 then
        Fail(Name + ' is too long');
      SetLength(Result, Number + 1);
    end;
    { 0x0041, and then its name }
    Line := Copy(Line, Tab + 1, MaxInt) + #9;
    Result[Number] := StrToInt('$' + Copy(Line, 3, Pos(#9, Line) - 3));
  end;
  Lines.Free;
end;

{ as many numbers on a line as fit }
procedure WriteCodes(const Name: string; const Codes: TCodes);
var
  i: Integer;
  Line, S, TypeName: string;
begin
  { the smallest type that they all fit into }
  TypeName := 'Word';
  for i := 0 to High(Codes) do
    if Codes[i] > $FFFF then
      TypeName := 'LongWord';
  Output_.Add(Format('  %s: array[0..%d] of %s = (', [Name, High(Codes), TypeName]));
  Line := '   ';
  for i := 0 to High(Codes) do
  begin
    S := ' ' + IntToStr(Codes[i]);
    if i < High(Codes) then
      S := S + ',';
    if Length(Line) + Length(S) > 118 then
    begin
      Output_.Add(Line);
      Line := '   ';
    end;
    Line := Line + S;
  end;
  Output_.Add(Line + ');');
end;

{ one row of 128 for each, as below $80 all are like ASCII }
procedure WriteSingleByte;
var
  Codes: TCodes;
  Name, Line: string;
  i, j: Integer;
begin
  Output_.Add('  { bytes $80 to $FF; 0 is for none }');
  Output_.Add(Format('  kSingleByte: array[0..%d, 0..127] of Word = (', [High(kSingleByte)]));
  for i := 0 to High(kSingleByte) do
  begin
    Name := kSingleByte[i];
    Codes := ReadIndex(Name, 128);
    Output_.Add('    { ' + Name + ' }');
    Line := '    (';
    for j := 0 to 127 do
    begin
      Line := Line + IntToStr(Codes[j]);
      { the end of the row, or of all of it }
      if j < 127 then
        Line := Line + ', '
      else if i < High(kSingleByte) then
        Line := Line + '),'
      else
        Line := Line + '));';
      { sixteen on a line }
      if j and 15 = 15 then
      begin
        Output_.Add(TrimRight(Line));
        Line := '    ';
      end;
    end;
  end;
end;

{ The numbers in index-gb18030-ranges, which are not all there: each code goes
  for a row that lasts until the next. }
procedure WriteRanges;
var
  Codes: TCodes;
  i, Count: Integer;
  Line, S: string;
begin
  Codes := ReadIndex('gb18030-ranges', 0);
  { the first row begins with number 0, which stands for $80 }
  Codes[0] := $80;
  Count := 0;
  for i := 0 to High(Codes) do
    if Codes[i] <> 0 then
      Inc(Count);
  Output_.Add('  { from which number and which code each row is }');
  Output_.Add(Format('  kGb18030Ranges: array[0..%d, 0..1] of LongWord = (', [Count - 1]));
  Line := '   ';
  for i := 0 to High(Codes) do
    if Codes[i] <> 0 then
    begin
      Dec(Count);
      S := Format(' (%d, %d)', [i, Codes[i]]);
      { the last one has no comma behind it }
      if Count > 0 then
        S := S + ',';
      if Length(Line) + Length(S) > 118 then
      begin
        Output_.Add(Line);
        Line := '   ';
      end;
      Line := Line + S;
    end;
  Output_.Add(Line + ');');
end;

{ encodings.json: for each encoding a list "labels", and then its "name". }
procedure WriteLabels;
var
  Lines, Labels, All: TStringList;
  Line: string;
  i, j: Integer;
  InLabels: Boolean;
begin
  Lines := TStringList.Create;
  Labels := TStringList.Create;
  All := TStringList.Create;
  Lines.LoadFromFile(Src + '/encodings.json');
  InLabels := False;
  for j := 0 to Lines.Count - 1 do
  begin
    Line := Lines[j];
    if Pos('"labels":', Line) > 0 then
      InLabels := True
    else if InLabels and (Pos(']', Line) > 0) then
      InLabels := False
    else if InLabels then
      { without quotation marks and comma }
      Labels.Add(Trim(StringReplace(StringReplace(Line, '"', '', [rfReplaceAll]), ',', '', [])))
    else if Pos('"name":', Line) > 0 then
    begin
      Line := Trim(Copy(Line, Pos(':', Line) + 1, MaxInt));
      { what is between the quotation marks }
      Line := Copy(Line, 2, LastDelimiter('"', Line) - 2);
      { the name comes last, and holds for all that were found before }
      for i := 0 to Labels.Count - 1 do
        All.Add(Format('(''%s'', ''%s'')', [Labels[i], Line]));
      Labels.Clear;
    end;
  end;
  { a small number would mean that the file looks different now }
  if All.Count < 200 then
    Fail('encodings.json is not as it was');
  Output_.Add('  { what an encoding can be called, and its name }');
  Output_.Add(Format('  kLabels: array[0..%d, 0..1] of PAnsiChar = (', [All.Count - 1]));
  Line := '   ';
  for i := 0 to All.Count - 1 do
  begin
    if Length(Line) + Length(All[i]) > 115 then
    begin
      Output_.Add(Line);
      Line := '   ';
    end;
    Line := Line + ' ' + All[i];
    if i < All.Count - 1 then
      Line := Line + ',';
  end;
  Output_.Add(Line + ');');
end;

begin
  if ParamCount <> 2 then
    Fail('usage: encodingtables from to');
  Src := ParamStr(1);
  Output_ := TStringList.Create;
  Output_.LineBreak := #10;
  Output_.Add('{ icu.ucnv_data - the character sets of web pages: what each number stands for.');
  Output_.Add('  Made by tools/encodings.sh from the indexes of the WHATWG''s Encoding Standard;');
  Output_.Add('  do not change it here. Copyright (c) WHATWG (Apple, Google, Mozilla, Microsoft).');
  Output_.Add('  BSD licence, see licences/whatwg_encoding.txt. }');
  WriteLabels;
  WriteSingleByte;
  Output_.Add('  { the others have two bytes a character, and one number for both; 0 is for none }');
  WriteCodes('kJis0208', ReadIndex('jis0208', 0));
  WriteCodes('kJis0212', ReadIndex('jis0212', 0));
  WriteCodes('kBig5', ReadIndex('big5', 0));
  WriteCodes('kEucKr', ReadIndex('euc-kr', 0));
  WriteCodes('kGb18030', ReadIndex('gb18030', 0));
  WriteRanges;
  Output_.Add('  { the half as wide katakana from U+FF61 on, as they are otherwise }');
  WriteCodes('kKatakana', ReadIndex('iso-2022-jp-katakana', 0));
  Output_.SaveToFile(ParamStr(2) + '/icu.ucnv_data.inc');
end.
