{ ixdtf - dates, times, time zones and durations as RFC 9557 and ISO 8601 write them. After the Rust crate ixdtf 0.6.5's
  parsers and records. Copyright (c) the ICU4X authors. Pascal version copyright (c) 2026 Andrew Christison. Unicode
    licence,
  see THIRD-PARTY.md.
  What is different here: the text is Latin-1, in which characters that are not ASCII are never right, and annotations
  are as Temporal wants them: the first calendar is taken. }
unit ixdtf;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}

interface

type
  { of the text that was read }
  TSlice = record
    Text: PAnsiChar;
    Length: LongInt;
  end;

  { Digits is 0 if there is none }
  TFraction = record
    Digits: LongInt;
    Value: QWord;
    function HasNanoseconds: Boolean;
    { of what there is. Not if it has more than nine digits }
    function ToNanoseconds: LongInt;
  end;

  TOffsetKind = (kNone, kZ, kMinutes, kFull);

  TOffsetRecord = record
    Kind: TOffsetKind;
    { -1 or 1 }
    Sign: LongInt;
    Hour, Minute, Second: LongInt;
    Fraction: TFraction;
  end;

  TTimeZoneRecordKind = (kNone, kName, kOffset);

  TParseRecord = record
    HasDate, HasTime: Boolean;
    Year, Month, Day: LongInt;
    Hour, Minute, Second: LongInt;
    Fraction: TFraction;
    Offset: TOffsetRecord;
    ZoneKind: TTimeZoneRecordKind;
    ZoneName: TSlice;
    ZoneOffset: TOffsetRecord;
    HasCalendar: Boolean;
    Calendar: TSlice;
    { there were two calendars, and one of them was marked as critical }
    HasCriticalDuplicate: Boolean;
  end;

  TDurationRecord = record
    { -1 or 1 }
    Sign: LongInt;
    Years, Months, Weeks, Days, Hours, Minutes, Seconds: QWord;
    { of the last of them that was given: 0 is hours }
    Fraction: TFraction;
    FractionUnit: LongInt;
  end;

  { What reads gives False if there is an error }
  TIxdtfParser = record
  private
    FText: PAnsiChar;
    FLength, FPosition: LongInt;
    function Fail(Message: PAnsiChar): Boolean;
    { #0 at the end }
    function Peek(Ahead: LongInt): AnsiChar;
    function IsAtEnd: Boolean;
    function Next(out C: AnsiChar; Message: PAnsiChar): Boolean;
    function Skip(C: AnsiChar): Boolean;
    function Expect(C: AnsiChar; Message: PAnsiChar): Boolean;
    function Digits(Count: LongInt; Message: PAnsiChar; out Value: LongInt): Boolean;
    function IsDigit: Boolean;
    function ReadYear(out Year: LongInt): Boolean;
    function ReadMonth(out Month: LongInt): Boolean;
    function ReadDate(var R: TParseRecord): Boolean;
    function ReadYearMonth(var R: TParseRecord): Boolean;
    function ReadMonthDay(var R: TParseRecord): Boolean;
    function ReadHour(out Hour: LongInt): Boolean;
    function ReadMinuteSecond(Last: LongInt; out Value: LongInt): Boolean;
    function ReadFraction(out Fraction: TFraction): Boolean;
    function ReadTime(var R: TParseRecord): Boolean;
    function ReadOffsetMinutes(out Offset: TOffsetRecord; out IsSeparated: Boolean): Boolean;
    function ReadOffset(out Offset: TOffsetRecord): Boolean;
    function ReadOptionalOffset(var R: TParseRecord): Boolean;
    function ReadZone(out Kind: TTimeZoneRecordKind; out Name: TSlice; out Offset: TOffsetRecord): Boolean;
    function ReadZoneAnnotation(var R: TParseRecord): Boolean;
    function ReadAnnotation(var R: TParseRecord; var IsFirstCritical: Boolean): Boolean;
    function ReadAnnotations(var R: TParseRecord): Boolean;
    function Close: Boolean;
    function ReadNumber(out Value: QWord): Boolean;
  public
    { what is wrong }
    Error: PAnsiChar;
    class function Create(Text: PAnsiChar; Length: LongInt): TIxdtfParser; static;
    function ParseDateTime(out R: TParseRecord): Boolean;
    function ParseTime(out R: TParseRecord): Boolean;
    function ParseYearMonth(out R: TParseRecord): Boolean;
    function ParseMonthDay(out R: TParseRecord): Boolean;
    { a name, or an offset of whole minutes }
    function ParseTimeZone(out Kind: TTimeZoneRecordKind; out Name: TSlice; out Offset: TOffsetRecord): Boolean;
    function ParseOffset(out Offset: TOffsetRecord): Boolean;
    function ParseDuration(out R: TDurationRecord): Boolean;
  end;

{ Name is in lower case }
function SliceEquals(const Slice: TSlice; const Name: ShortString; IgnoreCase: Boolean): Boolean;

implementation

const
  kAbruptEnd = 'Parsing ended abruptly.';
  kInvalidEnd = 'Unexpected character found after parsing was completed.';
  kTimeHour = 'Invalid character while parsing hour value.';

function LowerCase(C: AnsiChar): AnsiChar; inline;
begin
  if C in ['A'..'Z'] then
    Inc(C, 32);
  Result := C;
end;

function SliceEquals(const Slice: TSlice; const Name: ShortString; IgnoreCase: Boolean): Boolean;
var
  I: LongInt;
  C: AnsiChar;
begin
  { texts of different lengths are never the same }
  if Slice.Length <> Length(Name) then
    Exit(False);
  for I := 1 to Slice.Length do
  begin
    C := Slice.Text[I - 1];
    if IgnoreCase then
      C := LowerCase(C);
    if C <> Name[I] then
      Exit(False);
  end;
  Result := True;
end;

{ --- TFraction --- }

function TFraction.HasNanoseconds: Boolean;
begin
  Result := Digits <= 9;
end;

function TFraction.ToNanoseconds: LongInt;
var
  I: LongInt;
begin
  Result := LongInt(Value);
  { as if there were nine digits }
  if Digits > 0 then
    for I := Digits to 8 do
      Result := Result * 10;
end;

{ --- TIxdtfParser --- }

class function TIxdtfParser.Create(Text: PAnsiChar; Length: LongInt): TIxdtfParser;
begin
  Result.FText := Text;
  Result.FLength := Length;
  Result.FPosition := 0;
  Result.Error := nil;
end;

function TIxdtfParser.Fail(Message: PAnsiChar): Boolean;
begin
  { the first mistake counts }
  if Error = nil then
    Error := Message;
  Result := False;
end;

function TIxdtfParser.Peek(Ahead: LongInt): AnsiChar;
begin
  if FPosition + Ahead < FLength then
    Result := FText[FPosition + Ahead]
  else
    Result := #0;
end;

function TIxdtfParser.IsAtEnd: Boolean;
begin
  Result := FPosition >= FLength;
end;

function TIxdtfParser.Next(out C: AnsiChar; Message: PAnsiChar): Boolean;
begin
  C := Peek(0);
  Result := not IsAtEnd or Fail(Message);
  Inc(FPosition);
end;

function TIxdtfParser.Skip(C: AnsiChar): Boolean;
begin
  Result := Peek(0) = C;
  if Result then
    Inc(FPosition);
end;

function TIxdtfParser.Expect(C: AnsiChar; Message: PAnsiChar): Boolean;
begin
  Result := Skip(C) or Fail(Message);
end;

function TIxdtfParser.IsDigit: Boolean;
begin
  Result := Peek(0) in ['0'..'9'];
end;

function TIxdtfParser.Digits(Count: LongInt; Message: PAnsiChar; out Value: LongInt): Boolean;
var
  C: AnsiChar;
begin
  Value := 0;
  { exactly so many digits }
  while Count > 0 do
  begin
    if not Next(C, kAbruptEnd) then
      Exit(False);
    if not (C in ['0'..'9']) then
      Exit(Fail(Message));
    Value := Value * 10 + Ord(C) - 48;
    Dec(Count);
  end;
  Result := True;
end;

function TIxdtfParser.Close: Boolean;
begin
  Result := IsAtEnd or Fail(kInvalidEnd);
end;

{ --- dates --- }

function DaysInMonth(Year, Month: LongInt): LongInt;
begin
  case Month of
    4, 6, 9, 11: Result := 30;
    2: Result := 28 + Ord((Year mod 4 = 0) and ((Year mod 100 <> 0) or (Year mod 400 = 0)));
  else
    Result := 31;
  end;
end;

function TIxdtfParser.ReadYear(out Year: LongInt): Boolean;
var
  Sign: AnsiChar;
begin
  Sign := Peek(0);
  { four digits, or a sign and six }
  if not (Sign in ['+', '-']) then
    Exit(Digits(4, 'Invalid character while parsing year value.', Year));
  Inc(FPosition);
  Result := Digits(6, 'Invalid character while parsing extended year value.', Year);
  if Result and (Sign = '-') then
  begin
    { there is no year -0 }
    if Year = 0 then
      Exit(Fail('Invalid character while parsing extended year value.'));
    Year := -Year;
  end;
end;

function TIxdtfParser.ReadMonth(out Month: LongInt): Boolean;
begin
  Result := Digits(2, 'Invalid character while parsing month value.', Month) and
    ((Month >= 1) and (Month <= 12) or Fail('Parsed month value not in a valid range.'));
end;

function TIxdtfParser.ReadDate(var R: TParseRecord): Boolean;
var
  HasHyphens: Boolean;
begin
  if not ReadYear(R.Year) then
    Exit(False);
  if IsAtEnd then
    Exit(Fail(kAbruptEnd));
  { either both hyphens or none }
  HasHyphens := Skip('-');
  if not ReadMonth(R.Month) then
    Exit(False);
  if Skip('-') <> HasHyphens then
    Exit(Fail('Invalid character while parsing date separator.'));
  R.HasDate := True;
  Result := Digits(2, 'Invalid character while parsing day value.', R.Day) and
    ((R.Day >= 1) and (R.Day <= DaysInMonth(R.Year, R.Month)) or Fail('Parsed day value not in a valid range.'));
end;

function TIxdtfParser.ReadYearMonth(var R: TParseRecord): Boolean;
begin
  if not ReadYear(R.Year) then
    Exit(False);
  { the hyphen may be left out }
  Skip('-');
  R.HasDate := True;
  R.Day := 1;
  Result := ReadMonth(R.Month);
end;

function TIxdtfParser.ReadMonthDay(var R: TParseRecord): Boolean;
begin
  if IsAtEnd then
    Exit(Fail(kAbruptEnd));
  { it may begin with two hyphens }
  if Skip('-') then
  begin
    if IsAtEnd then
      Exit(Fail(kAbruptEnd));
    if not Skip('-') then
      Exit(Fail('MonthDay must begin with a month or ''--'''));
  end;
  if not ReadMonth(R.Month) then
    Exit(False);
  Skip('-');
  if not Digits(2, 'Invalid character while parsing day value.', R.Day) then
    Exit(False);
  R.HasDate := True;
  R.Year := 0;
  { a day of 0 is found by who asked }
  Result := (R.Day <= DaysInMonth(2000, R.Month)) or Fail('MonthDay was not valid.');
end;

{ --- times --- }

function TIxdtfParser.ReadHour(out Hour: LongInt): Boolean;
begin
  Result := Digits(2, kTimeHour, Hour) and ((Hour <= 23) or Fail(kTimeHour));
end;

function TIxdtfParser.ReadMinuteSecond(Last: LongInt; out Value: LongInt): Boolean;
var
  Message: PAnsiChar;
begin
  { 60 is for a leap second }
  if Last = 60 then
    Message := 'Invalid character while parsing second value in (0, 60] range.'
  else
    Message := 'Invalid character while parsing minute/second value in (0, 59] range.';
  Result := Digits(2, Message, Value) and ((Value <= Last) or Fail(Message));
end;

function TIxdtfParser.ReadFraction(out Fraction: TFraction): Boolean;
begin
  Fraction.Digits := 0;
  Fraction.Value := 0;
  { a point or a comma }
  if not (Peek(0) in ['.', ',']) then
    Exit(True);
  Inc(FPosition);
  while IsDigit do
  begin
    { more than 18 digits do not fit, and are only counted }
    if Fraction.Digits < 18 then
      Fraction.Value := Fraction.Value * 10 + QWord(Ord(Peek(0)) - 48);
    if Fraction.Digits < 255 then
      Inc(Fraction.Digits);
    Inc(FPosition);
  end;
  Result := (Fraction.Digits > 0) or Fail('Invalid character while parsing fraction part value.');
end;

function TIxdtfParser.ReadTime(var R: TParseRecord): Boolean;
var
  IsSeparated: Boolean;
begin
  R.HasTime := True;
  if not ReadHour(R.Hour) then
    Exit(False);
  { an hour alone is enough }
  if not (IsDigit or (Peek(0) = ':')) then
    Exit(True);
  { either both colons or none }
  IsSeparated := Skip(':');
  if not ReadMinuteSecond(59, R.Minute) then
    Exit(False);
  { seconds may be left out }
  if not (IsDigit or (Peek(0) = ':')) then
    Exit(True);
  if Skip(':') <> IsSeparated then
    Exit(Fail('Invalid character while parsing time separator.'));
  Result := ReadMinuteSecond(60, R.Second) and ReadFraction(R.Fraction);
end;

{ --- offsets and time zones --- }

function TIxdtfParser.ReadOffsetMinutes(out Offset: TOffsetRecord; out IsSeparated: Boolean): Boolean;
var
  C: AnsiChar;
begin
  FillChar(Offset, SizeOf(Offset), 0);
  Offset.Kind := TOffsetKind.kMinutes;
  Offset.Sign := 1;
  IsSeparated := False;
  if not Next(C, kAbruptEnd) then
    Exit(False);
  if not (C in ['+', '-']) then
    Exit(Fail('UTC offset needs a sign'));
  if C = '-' then
    Offset.Sign := -1;
  if not ReadHour(Offset.Hour) then
    Exit(False);
  { an hour alone is enough }
  if not (IsDigit or (Peek(0) = ':')) then
    Exit(True);
  IsSeparated := Skip(':');
  Result := ReadMinuteSecond(59, Offset.Minute);
end;

function TIxdtfParser.ReadOffset(out Offset: TOffsetRecord): Boolean;
var
  IsSeparated: Boolean;
begin
  if not ReadOffsetMinutes(Offset, IsSeparated) then
    Exit(False);
  { seconds may be left out }
  if not (IsDigit or (Peek(0) = ':')) then
    Exit(True);
  if Skip(':') <> IsSeparated then
    Exit(Fail('Invalid time zone character after ''/''.'));
  Offset.Kind := TOffsetKind.kFull;
  Result := ReadMinuteSecond(59, Offset.Second) and ReadFraction(Offset.Fraction);
end;

function TIxdtfParser.ReadOptionalOffset(var R: TParseRecord): Boolean;
begin
  Result := True;
  { Z stands for UTC }
  if Peek(0) in ['Z', 'z'] then
  begin
    Inc(FPosition);
    R.Offset.Kind := TOffsetKind.kZ;
  end
  else if Peek(0) in ['+', '-'] then
    Result := ReadOffset(R.Offset);
end;

const
  kZoneLeadingChars = ['A'..'Z', 'a'..'z', '_', '.'];
  kZoneChars = ['A'..'Z', 'a'..'z', '_', '.', '0'..'9', '-', '+'];

function TIxdtfParser.ReadZone(out Kind: TTimeZoneRecordKind; out Name: TSlice; out Offset: TOffsetRecord): Boolean;
var
  Start: LongInt;
  C: AnsiChar;
  IsSeparated: Boolean;
begin
  Kind := TTimeZoneRecordKind.kNone;
  FillChar(Offset, SizeOf(Offset), 0);
  Name.Text := nil;
  Name.Length := 0;
  if IsAtEnd then
    Exit(Fail(kAbruptEnd));
  { an offset instead of a name }
  if Peek(0) in ['+', '-'] then
  begin
    Kind := TTimeZoneRecordKind.kOffset;
    Exit(ReadOffsetMinutes(Offset, IsSeparated) and
      (not (IsDigit or (Peek(0) = ':')) or Fail('Offset must be minute precision')));
  end;
  if not (Peek(0) in kZoneLeadingChars) then
    Exit(Fail('Invalid time zone leading character.'));
  Kind := TTimeZoneRecordKind.kName;
  Start := FPosition;
  { up to the bracket, one character after the other }
  repeat
    C := Peek(0);
    Inc(FPosition);
    if IsAtEnd or (Peek(0) = ']') then
      Break;
    if C = '/' then
    begin
      if not (Peek(0) in kZoneChars) then
        Exit(Fail('Expected time zone character after ''/''.'));
    end
    else if not (C in kZoneChars) then
      Exit(Fail('Invalid IANA time zone character after ''/''.'));
  until False;
  Name.Text := FText + Start;
  Name.Length := FPosition - Start;
  Result := True;
end;

const
  kAnnotationOpen = 'Invalid annotation open character.';
  kAnnotationClose = 'Invalid annotation close character.';
  kKeyLeadingChars = ['a'..'z', '_'];

{ [ is a time zone, unless there is a = in it }
function TIxdtfParser.ReadZoneAnnotation(var R: TParseRecord): Boolean;
var
  Ahead: LongInt;
begin
  { it only looks ahead, and reads nothing yet }
  Ahead := 1;
  if Peek(Ahead) = '!' then
    Inc(Ahead);
  if FPosition + Ahead >= FLength then
    Exit(Fail(kAbruptEnd));
  { a key with a = behind it is no time zone }
  if Peek(Ahead) in kKeyLeadingChars then
  begin
    repeat
      Inc(Ahead);
      if FPosition + Ahead >= FLength then
        Exit(Fail(kAbruptEnd));
      if Peek(Ahead) = '=' then
        Exit(True);
    until Peek(Ahead) = ']';
  end;
  Inc(FPosition);
  Skip('!');
  Result := ReadZone(R.ZoneKind, R.ZoneName, R.ZoneOffset) and Expect(']', kAnnotationClose);
end;

function TIxdtfParser.ReadAnnotation(var R: TParseRecord; var IsFirstCritical: Boolean): Boolean;
var
  IsCritical: Boolean;
  C: AnsiChar;
  Key, Value: TSlice;
begin
  Inc(FPosition);
  { with a ! it must be understood, or all is wrong }
  IsCritical := Skip('!');
  Key.Text := FText + FPosition;
  if not Next(C, 'Invalid annotation key leading character.') then
    Exit(False);
  if not (C in kKeyLeadingChars) then
    Exit(Fail('Invalid annotation key leading character.'));
  { the key, up to the = }
  repeat
    if IsAtEnd then
      Exit(Fail('Invalid annotation character.'));
    C := Peek(0);
    Inc(FPosition);
    if Peek(0) = '=' then
      Break;
    if not (C in kKeyLeadingChars + ['0'..'9', '-']) then
      Exit(Fail('Invalid annotation key character.'));
  until False;
  Key.Length := LongInt(FText + FPosition - Key.Text);
  Inc(FPosition);
  Value.Text := FText + FPosition;
  Inc(FPosition);
  { the value, up to the bracket }
  repeat
    if IsAtEnd then
      Exit(Fail('Invalid annotation value character.'));
    C := Peek(0);
    Inc(FPosition);
    if Peek(0) = ']' then
      Break;
    if C = '-' then
    begin
      if not (Peek(1) in ['0'..'9', 'A'..'Z', 'a'..'z']) then
        Exit(Fail('Expected annotation value character must exist after hyphen.'));
      Inc(FPosition);
    end
    else if not (C in ['0'..'9', 'A'..'Z', 'a'..'z']) then
      Exit(Fail('Invalid annotation value character.'));
  until False;
  Value.Length := LongInt(FText + FPosition - Value.Text);
  Inc(FPosition);
  { only the calendar is known here }
  if not SliceEquals(Key, 'u-ca', False) then
    Exit(not IsCritical or Fail('Unrecognized annoation is marked as critical.'));
  { the first calendar counts }
  if R.HasCalendar then
    R.HasCriticalDuplicate := R.HasCriticalDuplicate or IsCritical or IsFirstCritical
  else
  begin
    R.HasCalendar := True;
    R.Calendar := Value;
    IsFirstCritical := IsCritical;
  end;
  Result := True;
end;

function TIxdtfParser.ReadAnnotations(var R: TParseRecord): Boolean;
var
  IsFirstCritical: Boolean;
begin
  { nothing more behind the date }
  if Peek(0) <> '[' then
    Exit(Close);
  if not ReadZoneAnnotation(R) then
    Exit(False);
  IsFirstCritical := False;
  while Peek(0) = '[' do
    if not ReadAnnotation(R, IsFirstCritical) then
      Exit(False);
  Result := True;
end;

{ --- all of it --- }

function TIxdtfParser.ParseDateTime(out R: TParseRecord): Boolean;
begin
  FillChar(R, SizeOf(R), 0);
  if not ReadDate(R) then
    Exit(False);
  { a time may follow }
  if Peek(0) in ['T', 't', ' '] then
  begin
    Inc(FPosition);
    if not (ReadTime(R) and ReadOptionalOffset(R)) then
      Exit(False);
  end;
  Result := ReadAnnotations(R) and Close;
end;

function TIxdtfParser.ParseTime(out R: TParseRecord): Boolean;
var
  Start, Stop: LongInt;
  Other: TParseRecord;
  IsMonthDay, IsYearMonth: Boolean;
begin
  FillChar(R, SizeOf(R), 0);
  Start := FPosition;
  if Peek(0) in ['T', 't'] then
    Inc(FPosition);
  if not (ReadTime(R) and ReadOptionalOffset(R)) then
    Exit(False);
  if (Peek(0) <> '[') and not Close then
    Exit(False);
  { without a T it may also be something else }
  Stop := FPosition;
  FPosition := Start;
  IsMonthDay := ReadMonthDay(Other);
  FPosition := Start;
  IsYearMonth := ReadYearMonth(Other);
  FPosition := Stop;
  Error := nil;
  if IsMonthDay then
    Exit(Fail('Time is ambiguous with MonthDay'));
  if IsYearMonth then
    Exit(Fail('Time is ambiguous with YearMonth'));
  Result := ReadAnnotations(R) and Close;
end;

function TIxdtfParser.ParseYearMonth(out R: TParseRecord): Boolean;
begin
  FillChar(R, SizeOf(R), 0);
  Result := ReadYearMonth(R) and ReadAnnotations(R);
end;

function TIxdtfParser.ParseMonthDay(out R: TParseRecord): Boolean;
begin
  FillChar(R, SizeOf(R), 0);
  Result := ReadMonthDay(R) and ReadAnnotations(R);
end;

function TIxdtfParser.ParseTimeZone(out Kind: TTimeZoneRecordKind; out Name: TSlice; out Offset: TOffsetRecord):
  Boolean;
begin
  Result := ReadZone(Kind, Name, Offset) and Close;
end;

function TIxdtfParser.ParseOffset(out Offset: TOffsetRecord): Boolean;
begin
  Result := ReadOffset(Offset) and Close;
end;

{ --- durations --- }

function TIxdtfParser.ReadNumber(out Value: QWord): Boolean;
var
  Digit: LongInt;
begin
  Value := 0;
  while IsDigit do
  begin
    Digit := Ord(Peek(0)) - 48;
    { the number would get too large }
    if Value > (High(QWord) - QWord(Digit)) div 10 then
      Exit(Fail('Provided Duration field value exceeds supported range.'));
    Value := Value * 10 + QWord(Digit);
    Inc(FPosition);
  end;
  Result := True;
end;

function TIxdtfParser.ParseDuration(out R: TDurationRecord): Boolean;
var
  Value: QWord;
  C: AnsiChar;
  Unit_, Previous: LongInt;
  Fraction: TFraction;
begin
  FillChar(R, SizeOf(R), 0);
  R.Sign := 1;
  if IsAtEnd then
    Exit(Fail(kAbruptEnd));
  { the sign is for all of it }
  if Skip('-') then
    R.Sign := -1
  else
    Skip('+');
  if not Next(C, kAbruptEnd) then
    Exit(False);
  if not (C in ['P', 'p']) then
    Exit(Fail('Invalid duration designator.'));
  if IsAtEnd then
    Exit(Fail(kAbruptEnd));
  { the parts must be in order, from years to days }
  Previous := 0;
  while IsDigit do
  begin
    if not (ReadNumber(Value) and Next(C, kAbruptEnd)) then
      Exit(False);
    case C of
      'Y', 'y': Unit_ := 1;
      'M', 'm': Unit_ := 2;
      'W', 'w': Unit_ := 3;
      'D', 'd': Unit_ := 4;
    else
      Exit(Fail(kAbruptEnd));
    end;
    { a larger unit behind a smaller one, which is wrong }
    if Previous > Unit_ then
      Exit(Fail('Invalid date duration part order.'));
    if (Unit_ < 4) and (Value > High(LongWord)) then
      Exit(Fail('Provided Duration field value exceeds supported range.'));
    case Unit_ of
      1: R.Years := Value;
      2: R.Months := Value;
      3: R.Weeks := Value;
    else
      R.Days := Value;
    end;
    Previous := Unit_;
  end;
  { the time begins with a T }
  if not (Peek(0) in ['T', 't']) then
    Exit(Close);
  Inc(FPosition);
  { and at least one part must follow }
  if not IsDigit then
    Exit(Fail('Invalid time duration designator.'));
  { the same for hours, minutes and seconds }
  Previous := 0;
  while IsDigit do
  begin
    if not (ReadNumber(Value) and ReadFraction(Fraction) and Next(C, kAbruptEnd)) then
      Exit(False);
    case C of
      'H', 'h': Unit_ := 1;
      'M', 'm': Unit_ := 2;
      'S', 's': Unit_ := 3;
    else
      Exit(Fail(kAbruptEnd));
    end;
    if Previous > Unit_ then
      Exit(Fail('Invalid time duration part order.'));
    case Unit_ of
      1: R.Hours := Value;
      2: R.Minutes := Value;
    else
      R.Seconds := Value;
    end;
    Previous := Unit_;
    R.FractionUnit := Unit_ - 1;
    { only the last part can have a fraction }
    if Fraction.Digits > 0 then
    begin
      R.Fraction := Fraction;
      if IsDigit then
        Exit(Fail(kInvalidEnd));
      Break;
    end;
  end;
  Result := Close;
end;

end.
