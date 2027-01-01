{ icu.ucnv - between Unicode and the character set of a web page. Written for BLAISE,
  to do what ucnv.h of ICU 78.3 does with the character sets that Chromium
  gives it, which are those of the WHATWG's Encoding Standard. The tables are
  made from that by tools/encodings.sh. Copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE; for the tables licences/whatwg_encoding.txt.

  What is different from ICU:
  - To Unicode the sets with several bytes for a character do what the standard
    says, as Blink's own decoders for them do (text_codec_cjk.*).
  - The names are the standard's, so iso-8859-1 is windows-1252, for one.
  - UTF-16 and "replacement" give UTF-8, as nothing is ever sent in them.
  - Half of a surrogate pair becomes U+FFFD. ICU stops there, if only what to do
    with characters that a set has not was changed. }
unit icu.ucnv;

{$mode delphi}{$H+}{$implicitexceptions off}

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
    { Adds to Output, with U+FFFD for bytes that stand for nothing. False if
      there are any; with StopOnError it ends before the first. }
    function ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString): Boolean; virtual;
      abstract;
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
  protected
    { The character at the byte At, which is above $7F, or kNoCharacter. At goes behind it, but not behind a byte
      that can be read as something of its own. }
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; virtual; abstract;
  public
    { False if the set has no such character, which is never ASCII }
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; virtual; abstract;
    procedure FromUnicode(const Input: TStringView16; Unassigned: TUnassignedCallback; var Output: RawByteString);
      override;
    function ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString): Boolean; override;
  end;

  TUtf8Converter = class(TSimpleConverter)
  protected
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; override;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TUserDefinedConverter = class(TSimpleConverter)
  protected
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; override;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TSingleByteConverter = class(TSimpleConverter)
  private
    FTable: Integer;
  protected
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; override;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
    function ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString): Boolean; override;
  end;

  TGb18030Converter = class(TSimpleConverter)
  private
    { only has the characters of two bytes }
    FIsGbk: Boolean;
  protected
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; override;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TBig5Converter = class(TSimpleConverter)
  protected
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; override;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TEucKrConverter = class(TSimpleConverter)
  protected
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; override;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TEucJpConverter = class(TSimpleConverter)
  private
    { is the next character of the second set of kanji? As in Chromium this stays if there is a mistake in it }
    FIsJis0212: Boolean;
  protected
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; override;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TShiftJisConverter = class(TSimpleConverter)
  protected
    function Decode(const Input: TByteSpan; var At: SizeInt): LongWord; override;
  public
    function Encode(Code: LongWord; var Output: RawByteString): Boolean; override;
  end;

  TIso2022JpConverter = class(UConverter)
  public
    procedure FromUnicode(const Input: TStringView16; Unassigned: TUnassignedCallback; var Output: RawByteString);
      override;
    function ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString): Boolean; override;
  end;

const
  kReplacementCharacter = $FFFD;
  kNoCharacter = LongWord(-1);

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
  { a number that stands for nothing }
  if Code = 0 then
    Exit;
  { the second part comes right behind the first }
  if Code >= $20000 then
  begin
    Dec(Code, $10000);
    if Length(Table) = $10000 then
      SetLength(Table, $20000);
  end;
  { of characters that are there twice the first counts }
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
  { the second part, or nothing between the two }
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
    { ASCII is the same in all of these sets }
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
  { any character can be written }
  WriteUnicodeCharacter(Code, Output);
  Result := True;
end;

function TSimpleConverter.ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString): Boolean;
var
  At, N, Start: SizeInt;
  Code: LongWord;

  procedure Add(C: WideChar);
  begin
    Inc(N);
    { room for more; it is cut at the end }
    if N > Length(Output) then
      SetLength(Output, N + N div 2 + 16);
    Output[N] := C;
  end;

begin
  Result := True;
  N := Length(Output);
  { mostly each byte is one character at most }
  SetLength(Output, N + Input.Len);
  At := 0;
  while At < Input.Len do
  begin
    Code := Input[At];
    if Code < $80 then
    begin
      Inc(At);
      Add(WideChar(Code));
      Continue;
    end;
    Start := At;
    Code := Decode(Input, At);
    { a mistake: the character for it, or the end }
    if Code = kNoCharacter then
    begin
      Result := False;
      if StopOnError then
        Break;
      Code := kReplacementCharacter;
    end;
    CHECK(At > Start);
    if Code > $10FFFF then
    begin
      { two in one }
      Add(WideChar(Code shr 16));
      Add(WideChar(Code));
    end
    else if Code >= $10000 then
    begin
      { two halves of a surrogate pair }
      Add(WideChar($D7C0 + Code shr 10));
      Add(WideChar($DC00 + Code and $3FF));
    end
    else
      Add(WideChar(Code));
  end;
  SetLength(Output, N);
end;

{ The second byte of a character. False if there is none that can be one; At is then behind the first, or behind
  the second too if that is not ASCII. }
function NextTrail(const Input: TByteSpan; var At: SizeInt; const Allowed: TSysCharSet; out Trail: LongInt): Boolean;
begin
  Inc(At);
  if At >= Input.Len then
    Exit(False);
  Trail := Input[At];
  Result := AnsiChar(Trail) in Allowed;
  if Result or (Trail >= $80) then
    Inc(At);
end;

{ The character of a number, or none. At is at the byte behind it: if that before is ASCII it counts by itself. }
function CodeOf(const Codes: array of Word; Number: LongInt; const Input: TByteSpan; var At: SizeInt): LongWord;
begin
  if (Number >= 0) and (Number < Length(Codes)) and (Codes[Number] <> 0) then
    Exit(Codes[Number]);
  { it is read once more, by itself }
  if Input[At - 1] < $80 then
    Dec(At);
  Result := kNoCharacter;
end;

function TUtf8Converter.Decode(const Input: TByteSpan; var At: SizeInt): LongWord;
var
  Code: UChar32;
begin
  if ReadUnicodeCharacter(AsStringView(Input), At, Code) then
    Result := Code
  else
    Result := kNoCharacter;
  Inc(At);
end;

{ The bytes from $80 on are characters of private use. }
function TUserDefinedConverter.Decode(const Input: TByteSpan; var At: SizeInt): LongWord;
begin
  Result := $F780 + Input[At] - $80;
  Inc(At);
end;

function TSingleByteConverter.Decode(const Input: TByteSpan; var At: SizeInt): LongWord;
begin
  Result := kSingleByte[FTable, Input[At] - $80];
  { the table has 0 for a byte that stands for nothing }
  if Result = 0 then
    Result := kNoCharacter;
  Inc(At);
end;

function TGb18030Converter.Decode(const Input: TByteSpan; var At: SizeInt): LongWord;
var
  Lead, Trail, Number, i: LongInt;
begin
  Lead := Input[At];
  { the sign for the euro, which only this set has here }
  if Lead = $80 then
  begin
    Inc(At);
    Exit($20AC);
  end;
  if Lead = $FF then
  begin
    Inc(At);
    Exit(kNoCharacter);
  end;
  if (At + 1 < Input.Len) and (Input[At + 1] in [$30..$39]) then
  begin
    { four bytes }
    if (At + 3 >= Input.Len) or not (Input[At + 2] in [$81..$FE]) or not (Input[At + 3] in [$30..$39]) then
    begin
      Inc(At);
      { what is not complete at the end is one mistake }
      if (At + 1 >= Input.Len) or (At + 2 >= Input.Len) and (Input[At + 1] in [$81..$FE]) then
        At := Input.Len;
      Exit(kNoCharacter);
    end;
    { all four bytes together are one number }
    Number := ((Lead - $81) * 10 + Input[At + 1] - $30) * 1260 + (Input[At + 2] - $81) * 10 + Input[At + 3] - $30;
    Inc(At, 4);
    { no characters there }
    if (Number > 39419) and (Number < 189000) or (Number > 1237575) then
      Exit(kNoCharacter);
    if Number = 7457 then
      Exit($E7C7);
    { the stretch of the table that it is in }
    i := High(kGb18030Ranges);
    while kGb18030Ranges[i, 0] > LongWord(Number) do
      Dec(i);
    Exit(kGb18030Ranges[i, 1] + LongWord(Number) - kGb18030Ranges[i, 0]);
  end;
  if not NextTrail(Input, At, [#$40..#$7E, #$80..#$FE], Trail) then
    Exit(kNoCharacter);
  { both bytes together are one number }
  Number := (Lead - $81) * 190 + Trail - $40;
  { $7F is left out }
  if Trail >= $7F then
    Dec(Number);
  Result := CodeOf(kGb18030, Number, Input, At);
end;

function TBig5Converter.Decode(const Input: TByteSpan; var At: SizeInt): LongWord;
var
  Lead, Trail, Number: LongInt;
begin
  Lead := Input[At];
  { the first byte of two }
  if not (Lead in [$81..$FE]) then
  begin
    Inc(At);
    Exit(kNoCharacter);
  end;
  if not NextTrail(Input, At, [#$40..#$7E, #$A1..#$FE], Trail) then
    Exit(kNoCharacter);
  { 157 for each first byte, as there is a gap in the second ones }
  Number := (Lead - $81) * 157 + Trail - $40;
  if Trail >= $7F then
    Dec(Number, $A1 - $7F);
  Result := 0;
  if Number < Length(kBig5) then
    Result := kBig5[Number];
  { a letter with an accent of its own }
  case Number of
    1133: Result := $CA0304;
    1135: Result := $CA030C;
    1164: Result := $EA0304;
    1166: Result := $EA030C;
  end;
  if Result <> 0 then
    Exit;
  if Trail < $80 then
    Dec(At);
  Result := kNoCharacter;
end;

function TEucKrConverter.Decode(const Input: TByteSpan; var At: SizeInt): LongWord;
var
  Lead, Trail: LongInt;
begin
  Lead := Input[At];
  if not (Lead in [$81..$FE]) then
  begin
    Inc(At);
    Exit(kNoCharacter);
  end;
  if not NextTrail(Input, At, [#$41..#$FE], Trail) then
    Exit(kNoCharacter);
  Result := CodeOf(kEucKr, (Lead - $81) * 190 + Trail - $41, Input, At);
end;

function TEucJpConverter.Decode(const Input: TByteSpan; var At: SizeInt): LongWord;
var
  Lead, Trail: LongInt;
begin
  Lead := Input[At];
  { one byte above ASCII says how many follow }
  if not (Lead in [$8E, $8F, $A1..$FE]) then
  begin
    Inc(At);
    Exit(kNoCharacter);
  end;
  { three bytes: the second set of kanji }
  if (Lead = $8F) and (At + 1 < Input.Len) and (Input[At + 1] in [$A1..$FE]) then
  begin
    Inc(At);
    Lead := Input[At];
    FIsJis0212 := True;
  end;
  if not NextTrail(Input, At, [#$A1..#$FE], Trail) then
    Exit(kNoCharacter);
  { the half-width katakana }
  if Lead = $8E then
    if Trail <= $DF then
      Exit($FF61 + Trail - $A1)
    else
      Exit(kNoCharacter);
  Trail := (Lead - $A1) * 94 + Trail - $A1;
  if FIsJis0212 then
    Result := CodeOf(kJis0212, Trail, Input, At)
  else
    Result := CodeOf(kJis0208, Trail, Input, At);
  FIsJis0212 := False;
end;

function TShiftJisConverter.Decode(const Input: TByteSpan; var At: SizeInt): LongWord;
var
  Lead, Trail, Number: LongInt;
begin
  Lead := Input[At];
  { one byte only: katakana, or nothing }
  if Lead in [$80, $A0..$DF, $FD..$FF] then
  begin
    Inc(At);
    if Lead = $80 then
      Exit($80);
    if Lead in [$A1..$DF] then
      Exit($FF61 + Lead - $A1);
    Exit(kNoCharacter);
  end;
  if not NextTrail(Input, At, [#$40..#$7E, #$80..#$FC], Trail) then
    Exit(kNoCharacter);
  { the first bytes are in two groups, with the katakana between them }
  if Lead < $A0 then
    Number := (Lead - $81) * 188
  else
    Number := (Lead - $C1) * 188;
  Inc(Number, Trail - $40);
  if Trail >= $7F then
    Dec(Number);
  { for private use }
  if (Number >= 8836) and (Number <= 10715) then
    Exit($E000 + Number - 8836);
  Result := CodeOf(kJis0208, Number, Input, At);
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
  { the table the other way round; it is short }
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
  { the longest it can get, which it nearly always does }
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
  { the standard leaves this one out }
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
  { the table the other way round, made once }
  if ReverseGb18030 = nil then
    ReverseGb18030 := MakeReverse(kGb18030);
  { two bytes }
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
    { the stretch of the table that it is in }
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
  { these are written as something that looks like them }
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
    { the katakana are between the two groups of first bytes }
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
    { the escape only if the set is another one }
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
    { these two are only in the Roman set }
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
      { ASCII but for the two that are different in the Roman set }
      if (State <> Roman) or (Code = Ord('\')) or (Code = Ord('~')) then
        SwitchTo(Ascii);
      if Code in [$0E, $0F, $1B] then
        Output := Output + Unassigned(kReplacementCharacter)
      else
        Output := Output + AnsiChar(Code);
    end
    else
    begin
      { the half-width katakana are written as the wide ones }
      if (Code >= $FF61) and (Code <= $FF9F) then
        Code := kKatakana[Code - $FF61];
      if FindJis0208(Code, Number) then
      begin
        SwitchTo(Jis0208);
        AddTwo(Output, Number div 94 + $21, Number mod 94 + $21);
      end
      else
      begin
        { what stands for it is ASCII }
        if State = Jis0208 then
          SwitchTo(Ascii);
        Output := Output + Unassigned(Code);
      end;
    end;
  end;
  SwitchTo(Ascii);
end;

function TIso2022JpConverter.ToUnicode(const Input: TByteSpan; StopOnError: Boolean; var Output: UnicodeString):
  Boolean;
type
  TState = (Ascii, Roman, Katakana, Jis0208);
var
  State: TState;
  { SilentAt: a mistake at this byte is not shown, as Chromium does not }
  At, SilentAt: SizeInt;
  C, Number: LongInt;
  { was there an escape, and nothing since? }
  JustEscaped: Boolean;

  { goes behind the escape that is at At }
  function ReadEscape: Boolean;
  var A, B: LongInt;
  begin
    Result := False;
    { an escape has three bytes }
    if At + 2 >= Input.Len then
      Exit;
    A := Input[At + 1];
    B := Input[At + 2];
    { a letter for each set }
    if (A = Ord('(')) and (B in [Ord('B'), Ord('J'), Ord('I')]) then
      case B of
        Ord('B'): State := Ascii;
        Ord('J'): State := Roman;
      else
        State := Katakana;
      end
    else if (A = Ord('$')) and (B in [Ord('@'), Ord('B')]) then
      State := Jis0208
    else
      Exit;
    Inc(At, 3);
    Result := True;
  end;

  { True if this is the end }
  function Mistake(Where: SizeInt): Boolean;
  begin
    ToUnicode := False;
    if not StopOnError and (Where <> SilentAt) then
      Output := Output + WideChar(kReplacementCharacter);
    Result := StopOnError;
  end;

  { of an escape that is none. True if this is the end }
  function EndEscape: Boolean;
  var IsPair: Boolean;
  begin
    { the byte behind it is not read again as a mistake }
    IsPair := (At + 1 < Input.Len) and (Input[At + 1] in [Ord('('), Ord('$')]);
    Inc(At);
    if Mistake(-1) then
      Exit(True);
    if IsPair then
      if At + 1 < Input.Len then
        SilentAt := At + 1
      else
      begin
        Output := Output + WideChar(Input[At]);
        Exit(True);
      end;
    Result := False;
  end;

begin
  Result := True;
  State := Ascii;
  JustEscaped := False;
  At := 0;
  SilentAt := -2;
  while At < Input.Len do
  begin
    { an escape, or a character in the present set }
    C := Input[At];
    if C = $1B then
    begin
      if ReadEscape then
      begin
        { there has to be something between two }
        if JustEscaped and Mistake(-1) then
          Exit;
        JustEscaped := True;
      end
      else
      begin
        JustEscaped := False;
        if EndEscape then
          Exit;
      end;
      Continue;
    end;
    JustEscaped := False;
    Inc(At);
    case State of
      { one byte each, and two of them are different in the Roman set }
      Ascii, Roman:
        if (C >= $80) or (C = $0E) or (C = $0F) then
        begin
          if Mistake(At - 1) then
            Exit;
        end
        else if (State = Roman) and (C = Ord('\')) then
          Output := Output + WideChar($A5)
        else if (State = Roman) and (C = Ord('~')) then
          Output := Output + WideChar($203E)
        else
          Output := Output + WideChar(C);
      Katakana:
        if C in [$21..$5F] then
          Output := Output + WideChar($FF61 + C - $21)
        else if Mistake(At - 1) then
          Exit;
      Jis0208:
      begin
        { two bytes for each character }
        Number := -1;
        if C in [$21..$7E] then
        begin
          { both must be there }
          if (At < Input.Len) and (Input[At] in [$21..$7E]) then
            Number := (C - $21) * 94 + Input[At] - $21;
          if (At >= Input.Len) or (Input[At] <> $1B) then
            Inc(At)
          else if SilentAt = At then
          begin
            { the mistake is at the escape }
            ToUnicode := False;
            Continue;
          end;
        end;
        if (Number >= 0) and (Number < Length(kJis0208)) and (kJis0208[Number] <> 0) then
          Output := Output + WideChar(kJis0208[Number])
        else if Mistake(At - 1) then
          Exit;
      end;
    end;
  end;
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
  { any name a page may use, for the one name of the standard }
  Label_ := LowerCase(Trim(ConverterName));
  Name := '';
  for i := 0 to High(kLabels) do
    if Label_ = kLabels[i, 0] then
      Name := kLabels[i, 1];
  { no such set }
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
    { all that have one byte for each character differ only in the table }
    for i := 0 to High(kSingleByteNames) do
      if (Name = kSingleByteNames[i]) or (Name = kSingleByteNames[i] + '-I') then
      begin
        Result := TSingleByteConverter.Create;
        TSingleByteConverter(Result).FTable := i;
        Break;
      end;
    { UTF-8, and what is written as that }
    if Result = nil then
      Result := TUtf8Converter.Create;
  end;
  Result.FName := Name;
end;

end.
