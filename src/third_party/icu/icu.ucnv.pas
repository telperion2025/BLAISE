{ icu.ucnv - between Unicode and the character set of a web page. Written for BLAISE,
  to do what ucnv.h of ICU 78.3 does with the character sets that Chromium
  gives it, which are those of the WHATWG's Encoding Standard. The tables are
  made from that by tools/encodings.sh. Copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE; for the tables licences/whatwg_encoding.txt.

  What is different from ICU:
  - To Unicode there are only the sets with one byte for each character. For
    all others Blink has decoders of its own.
  - The names are the standard's, so iso-8859-1 is windows-1252, for one.
  - UTF-16 and "replacement" give UTF-8, as nothing is ever sent in them.
  - Half of a surrogate pair becomes U+FFFD. ICU stops there, if only what to do
    with characters that a set has not was changed. }
unit icu.ucnv;

{$mode delphi}{$H+}

interface

uses base.containers.span, base.strings.string_view;

type
  { What to write for a character that is not in the set. It has to be ASCII. }
  TUnassignedCallback = function(CodePoint: LongWord): RawByteString;

  UConverter = class
  private
    FName: string;
  public
    { as the standard writes it }
    property Name: string read FName;
    { Adds to Output. Each call is a text of its own. }
    procedure FromUnicode(const Input: TStringView16; Unassigned: TUnassignedCallback; var Output: RawByteString);
      virtual; abstract;
    { Only for sets with one byte for each character. Adds to Output, with
      U+FFFD for bytes that stand for nothing. False if there are any; with
      StopOnError it ends before the first. }
    function ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString): Boolean; virtual;
  end;

{ nil if there is no such set. Whoever calls this frees it. }
function ucnv_open(const ConverterName: string): UConverter;

implementation

uses SysUtils, base.strings.utf_string_conversion_utils;

const
{$I icu.ucnv_data.inc}

type
  { from code to number: 1 more than the number, or 0. The second part is for
    U+20000 to U+2FFFF, and only there if a set has any of them }
  TReverse = array of Word;

  { One character after the other, with nothing to remember between them. }
  TSimpleConverter = class(UConverter)
    { False if the set has no such character, which is never ASCII }
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; virtual; abstract;
    procedure FromUnicode(const Input: TStringView16; Unassigned: TUnassignedCallback; var Output: RawByteString);
      override;
  end;

  TUtf8Converter = class(TSimpleConverter)
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TUserDefinedConverter = class(TSimpleConverter)
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TSingleByteConverter = class(TSimpleConverter)
  private
    FTable: Integer;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
    function ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString): Boolean; override;
  end;

  TGb18030Converter = class(TSimpleConverter)
  private
    { only has the characters of two bytes }
    FIsGbk: Boolean;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TBig5Converter = class(TSimpleConverter)
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TEucKrConverter = class(TSimpleConverter)
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TEucJpConverter = class(TSimpleConverter)
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TShiftJisConverter = class(TSimpleConverter)
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TIso2022JpConverter = class(UConverter)
    procedure FromUnicode(const Input: TStringView16; Unassigned: TUnassignedCallback; var Output: RawByteString);
      override;
  end;

const
  kReplacementCharacter = $FFFD;

  { kJis0208 has some characters twice. Shift_JIS writes the second of them,
    which come from IBM, and the others the first }
  kFirstNecDuplicate = 8272;
  kLastNecDuplicate = 8835;

  { Big5 only reads the numbers below this, from Hong Kong, and never writes them }
  kFirstBig5 = ($A1 - $81) * 157;

  { which gb18030 has been changed for, but still writes as before }
  kGb18030Kept: array[0..17, 0..1] of Word = (
    ($E78D, $A6D9), ($E78E, $A6DA), ($E78F, $A6DB), ($E790, $A6DC), ($E791, $A6DD), ($E792, $A6DE),
    ($E793, $A6DF), ($E794, $A6EC), ($E795, $A6ED), ($E796, $A6F3), ($E81E, $FE59), ($E826, $FE61),
    ($E82B, $FE66), ($E82C, $FE67), ($E832, $FE6D), ($E843, $FE7E), ($E854, $FE90), ($E864, $FEA0));

var
  ReverseJis0208, ReverseShiftJis, ReverseBig5, ReverseEucKr, ReverseGb18030: TReverse;

{ The tables are made when they are first needed. If two threads do so at once
  both make the same one. }

procedure AddReverse(var Table: TReverse; Code: LongWord; Number: Integer; Replace: Boolean);
begin
  if Code = 0 then
    Exit;
  if Code >= $20000 then
  begin
    Dec(Code, $10000);
    if Length(Table) = $10000 then
      SetLength(Table, $20000);
  end;
  if Replace or (Table[Code] = 0) then
    Table[Code] := Number + 1;
end;

function MakeReverse(const Codes: array of Word): TReverse;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, $10000);
  for i := 0 to High(Codes) do
    AddReverse(Result, Codes[i], i, False);
end;

function MakeReverseShiftJis: TReverse;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, $10000);
  for i := 0 to High(kJis0208) do
    if (i < kFirstNecDuplicate) or (i > kLastNecDuplicate) then
      AddReverse(Result, kJis0208[i], i, False);
end;

function MakeReverseBig5: TReverse;
var
  i: Integer;
begin
  Result := nil;
  SetLength(Result, $10000);
  for i := kFirstBig5 to High(kBig5) do
    case kBig5[i] of
      { of these the last counts }
      $2550, $255E, $2561, $256A, $5341, $5345: AddReverse(Result, kBig5[i], i, True);
    else
      AddReverse(Result, kBig5[i], i, False);
    end;
end;

function Find(const Table: TReverse; Code: LongWord; out Number: Integer): Boolean;
begin
  Number := 0;
  if Code >= $20000 then
    Dec(Code, $10000)
  else if Code >= $10000 then
    Exit(False);
  if Code >= LongWord(Length(Table)) then
    Exit(False);
  Number := Table[Code] - 1;
  Result := Number >= 0;
end;

{ The next character, or U+FFFD for half a one. }
function NextCode(const Input: TStringView16; var At: SizeInt): LongWord;
var
  Code: UChar32;
begin
  if not ReadUnicodeCharacter(Input, At, Code) then
    Code := kReplacementCharacter;
  Inc(At);
  Result := Code;
end;

{ UConverter }

function UConverter.ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString): Boolean;
begin
  CHECK(False);
  Result := False;
end;

{ TSimpleConverter }

procedure TSimpleConverter.FromUnicode(const Input: TStringView16; Unassigned: TUnassignedCallback;
  var Output: RawByteString);
var
  At: SizeInt;
  Code: LongWord;
begin
  At := 0;
  while At < Input.Len do
  begin
    Code := NextCode(Input, At);
    if Code < $80 then
      Output := Output + AnsiChar(Code)
    else if not Encode(Code, Output) then
      Output := Output + Unassigned(Code);
  end;
end;

procedure AddTwo(var Output: RawByteString; First, Second: Byte);
begin
  Output := Output + AnsiChar(First) + AnsiChar(Second);
end;

function TUtf8Converter.Encode(Code: LongWord; var Output: RawByteString): Boolean;
begin
  WriteUnicodeCharacter(Code, Output);
  Result := True;
end;

{ The bytes from $80 on are characters of private use. }
function TUserDefinedConverter.Encode(Code: LongWord; var Output: RawByteString): Boolean;
begin
  Result := (Code >= $F780) and (Code <= $F7FF);
  if Result then
    Output := Output + AnsiChar(Code - $F780 + $80);
end;

function TSingleByteConverter.Encode(Code: LongWord; var Output: RawByteString): Boolean;
var
  i: Integer;
begin
  for i := 0 to 127 do
    if kSingleByte[FTable, i] = Code then
    begin
      Output := Output + AnsiChar($80 + i);
      Exit(True);
    end;
  Result := False;
end;

function TSingleByteConverter.ToUnicode(const Input: TByteSpan; StopOnError: Boolean;
  var Output: UnicodeString): Boolean;
var
  i, N: SizeInt;
  Code: Word;
begin
  Result := True;
  N := Length(Output);
  SetLength(Output, N + Input.Len);
  for i := 0 to Input.Len - 1 do
  begin
    Code := Input[i];
    if Code >= $80 then
      Code := kSingleByte[FTable, Code - $80];
    { the table has 0 for them }
    if (Code = 0) and (Input[i] <> 0) then
    begin
      Result := False;
      if StopOnError then
        Break;
      Code := kReplacementCharacter;
    end;
    Inc(N);
    Output[N] := WideChar(Code);
  end;
  SetLength(Output, N);
end;

function TGb18030Converter.Encode(Code: LongWord; var Output: RawByteString): Boolean;
var
  Number, Trail, i: Integer;
begin
  if Code = $E5E5 then
    Exit(False);
  if FIsGbk and (Code = $20AC) then
  begin
    Output := Output + #$80;
    Exit(True);
  end;
  for i := 0 to High(kGb18030Kept) do
    if kGb18030Kept[i, 0] = Code then
    begin
      AddTwo(Output, Hi(kGb18030Kept[i, 1]), Lo(kGb18030Kept[i, 1]));
      Exit(True);
    end;
  if ReverseGb18030 = nil then
    ReverseGb18030 := MakeReverse(kGb18030);
  if Find(ReverseGb18030, Code, Number) then
  begin
    Trail := Number mod 190 + $40;
    { $7F is left out }
    if Trail >= $7F then
      Inc(Trail);
    AddTwo(Output, Number div 190 + $81, Trail);
    Exit(True);
  end;
  if FIsGbk then
    Exit(False);
  { all others have four bytes }
  if Code = $E7C7 then
    Number := 7457
  else
  begin
    i := High(kGb18030Ranges);
    while kGb18030Ranges[i, 1] > Code do
      Dec(i);
    Number := kGb18030Ranges[i, 0] + Code - kGb18030Ranges[i, 1];
  end;
  AddTwo(Output, Number div 12600 + $81, Number div 1260 mod 10 + $30);
  AddTwo(Output, Number div 10 mod 126 + $81, Number mod 10 + $30);
  Result := True;
end;

function TBig5Converter.Encode(Code: LongWord; var Output: RawByteString): Boolean;
var
  Number, Trail: Integer;
begin
  if ReverseBig5 = nil then
    ReverseBig5 := MakeReverseBig5;
  Result := Find(ReverseBig5, Code, Number);
  if not Result then
    Exit;
  { $40 to $7E, and then $A1 to $FE }
  Trail := Number mod 157 + $40;
  if Trail >= $7F then
    Inc(Trail, $A1 - $7F);
  AddTwo(Output, Number div 157 + $81, Trail);
end;

function TEucKrConverter.Encode(Code: LongWord; var Output: RawByteString): Boolean;
var
  Number: Integer;
begin
  if ReverseEucKr = nil then
    ReverseEucKr := MakeReverse(kEucKr);
  Result := Find(ReverseEucKr, Code, Number);
  if Result then
    AddTwo(Output, Number div 190 + $81, Number mod 190 + $41);
end;

{ A character of jis0208. The minus has another code there. }
function FindJis0208(Code: LongWord; out Number: Integer): Boolean;
begin
  if Code = $2212 then
    Code := $FF0D;
  if ReverseJis0208 = nil then
    ReverseJis0208 := MakeReverse(kJis0208);
  Result := Find(ReverseJis0208, Code, Number);
end;

function TEucJpConverter.Encode(Code: LongWord; var Output: RawByteString): Boolean;
var
  Number: Integer;
begin
  Result := True;
  case Code of
    $A5: Output := Output + '\';
    $203E: Output := Output + '~';
    $FF61..$FF9F: AddTwo(Output, $8E, Code - $FF61 + $A1);
  else
    Result := FindJis0208(Code, Number);
    if Result then
      AddTwo(Output, Number div 94 + $A1, Number mod 94 + $A1);
  end;
end;

function TShiftJisConverter.Encode(Code: LongWord; var Output: RawByteString): Boolean;
var
  Number, Lead, Trail: Integer;
begin
  Result := True;
  case Code of
    $80: Output := Output + #$80;
    $A5: Output := Output + '\';
    $203E: Output := Output + '~';
    $FF61..$FF9F: Output := Output + AnsiChar(Code - $FF61 + $A1);
  else
    if Code = $2212 then
      Code := $FF0D;
    if ReverseShiftJis = nil then
      ReverseShiftJis := MakeReverseShiftJis;
    Result := Find(ReverseShiftJis, Code, Number);
    if not Result then
      Exit;
    Lead := Number div 188 + $81;
    if Lead >= $A0 then
      Inc(Lead, $40);
    Trail := Number mod 188 + $40;
    if Trail >= $7F then
      Inc(Trail);
    AddTwo(Output, Lead, Trail);
  end;
end;

{ Has only bytes below $80, and says before them in which of three sets they are. }
procedure TIso2022JpConverter.FromUnicode(const Input: TStringView16; Unassigned: TUnassignedCallback;
  var Output: RawByteString);
type
  TState = (Ascii, Roman, Jis0208);
var
  State: TState;

  procedure SwitchTo(NewState: TState);
  const
    kEscape: array[TState] of RawByteString = (#27'(B', #27'(J', #27'$B');
  begin
    if State <> NewState then
      Output := Output + kEscape[NewState];
    State := NewState;
  end;

var
  At: SizeInt;
  Code: LongWord;
  Number: Integer;
begin
  State := Ascii;
  At := 0;
  while At < Input.Len do
  begin
    Code := NextCode(Input, At);
    if (Code in [$0E, $0F, $1B]) and (State <> Jis0208) then
      { so that no text can have an escape of its own }
      Output := Output + Unassigned(kReplacementCharacter)
    else if (Code = $A5) or (Code = $203E) then
    begin
      SwitchTo(Roman);
      if Code = $A5 then
        Output := Output + '\'
      else
        Output := Output + '~';
    end
    else if Code < $80 then
    begin
      if (State <> Roman) or (Code = Ord('\')) or (Code = Ord('~')) then
        SwitchTo(Ascii);
      if Code in [$0E, $0F, $1B] then
        Output := Output + Unassigned(kReplacementCharacter)
      else
        Output := Output + AnsiChar(Code);
    end
    else
    begin
      if (Code >= $FF61) and (Code <= $FF9F) then
        Code := kKatakana[Code - $FF61];
      if FindJis0208(Code, Number) then
      begin
        SwitchTo(Jis0208);
        AddTwo(Output, Number div 94 + $21, Number mod 94 + $21);
      end
      else
      begin
        if State = Jis0208 then
          SwitchTo(Ascii);
        Output := Output + Unassigned(Code);
      end;
    end;
  end;
  SwitchTo(Ascii);
end;

const
  { in the order of kSingleByte }
  kSingleByteNames: array[0..26] of string = ('IBM866', 'ISO-8859-2', 'ISO-8859-3', 'ISO-8859-4', 'ISO-8859-5',
    'ISO-8859-6', 'ISO-8859-7', 'ISO-8859-8', 'ISO-8859-10', 'ISO-8859-13', 'ISO-8859-14', 'ISO-8859-15',
    'ISO-8859-16', 'KOI8-R', 'KOI8-U', 'macintosh', 'windows-874', 'windows-1250', 'windows-1251', 'windows-1252',
    'windows-1253', 'windows-1254', 'windows-1255', 'windows-1256', 'windows-1257', 'windows-1258',
    'x-mac-cyrillic');

function ucnv_open(const ConverterName: string): UConverter;
var
  Name, Label_: string;
  i: Integer;
begin
  Label_ := LowerCase(Trim(ConverterName));
  Name := '';
  for i := 0 to High(kLabels) do
    if Label_ = kLabels[i, 0] then
      Name := kLabels[i, 1];
  if Name = '' then
    Exit(nil);
  if (Name = 'GBK') or (Name = 'gb18030') then
  begin
    Result := TGb18030Converter.Create;
    TGb18030Converter(Result).FIsGbk := Name = 'GBK';
  end
  else if Name = 'Big5' then
    Result := TBig5Converter.Create
  else if Name = 'EUC-KR' then
    Result := TEucKrConverter.Create
  else if Name = 'EUC-JP' then
    Result := TEucJpConverter.Create
  else if Name = 'Shift_JIS' then
    Result := TShiftJisConverter.Create
  else if Name = 'ISO-2022-JP' then
    Result := TIso2022JpConverter.Create
  else if Name = 'x-user-defined' then
    Result := TUserDefinedConverter.Create
  else
  begin
    Result := nil;
    for i := 0 to High(kSingleByteNames) do
      if (Name = kSingleByteNames[i]) or (Name = kSingleByteNames[i] + '-I') then
      begin
        Result := TSingleByteConverter.Create;
        TSingleByteConverter(Result).FTable := i;
        Break;
      end;
    if Result = nil then
      Result := TUtf8Converter.Create;
  end;
  Result.FName := Name;
end;

end.
