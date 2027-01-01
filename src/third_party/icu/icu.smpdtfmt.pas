{ icu.smpdtfmt - writes dates and times by a pattern such as EEEE, d. MMMM y, in the words and with the digits of a
  language. After smpdtfmt.cpp and datefmt.cpp of ICU 78.3. Copyright (c) 1997 and later Unicode, Inc. and others.
  Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here:
  - Dates are only written, never read.
  - Hebrew numerals, which the long Hebrew dates should have, do not work in Chromium: a Hebrew date turns into eight
    digits there. Here it has the usual digits. }
unit icu.smpdtfmt;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.calendar_fields, icu.dtfmtsym, icu.dtptngen, icu.number_format, icu.tzfmt, icu.uloc;

type
  { how some numbers in Chinese and Japanese dates are written: the first year of an era has a name of its own, digits
    are Chinese ones, or days are counted from the beginning of the month in words }
  TNumberOverride = (kNone, kJapaneseYear, kChineseDigits, kChineseDays);

  { what stands where in a date }
  TDateSpan = record
    Letter: AnsiChar;
    { counts from 0. Limit is behind the last character }
    Start, Limit: LongInt;
  end;

  { a date that is written, or two of them }
  TWrittenDate = record
    Text: UnicodeString;
    { in the order of the text. What is between them belongs to no field }
    Spans: array of TDateSpan;
    { what belongs to the first and to the second date only, by the order of time. IsRange is False if the text is
      about one date }
    IsRange: Boolean;
    Ranges: array[0..1] of TDateSpan;
    procedure Clear;
    procedure Append(const S: UnicodeString; Letter: AnsiChar);
    function Parts: TParts;
  end;

  TDateFormatter = class
  private
    FLocale: TLocale;
    FSystem: TCalendarSystem;
    FNames: TDateNames;
    { made when it is first needed }
    FZoneNames: TZoneNames;
    FPattern: UnicodeString;
    FItems: TPatternItems;
    { these change what noon is, and how years are written }
    FHasMinute, FHasSecond, FHasHanYear: Boolean;
    FOverride: TNumberOverride;
    FDigits: UnicodeString;
    procedure SetPattern(const Pattern: UnicodeString);
    function Number(Letter: AnsiChar; Value, MinDigits: LongInt; MaxDigits: LongInt = 10): UnicodeString;
    function MonthText(const F: TCalendarFields; Letter: AnsiChar; Count: LongInt): UnicodeString;
    function DayPeriodText(const F: TCalendarFields; Letter: AnsiChar; Count: LongInt): UnicodeString;
    function ZoneText(const F: TCalendarFields; Letter: AnsiChar; Count: LongInt): UnicodeString;
    function FieldText(const F: TCalendarFields; Letter: AnsiChar; Count: LongInt): UnicodeString;
  public
    Zone: TClockZone;
    { with the calendar that L asks for or that is usual there. The names of months are from the same calendar, or if
      IsPlain, from the one that L asks for: that is how ICU's formatters begin }
    constructor Create(const L: TLocale; const APattern: UnicodeString; IsPlain: Boolean = False);
    { with one of the usual patterns. They count from 0 for the full one, and -1 is for none }
    constructor CreateStyled(const L: TLocale; DateStyle, TimeStyle: LongInt);
    destructor Destroy; override;
    { Time is in milliseconds since 1970 began }
    function FieldsAt(Time: Int64): TCalendarFields;
    procedure Append(const F: TCalendarFields; var T: TWrittenDate);
    function Format(Time: Int64): TWrittenDate;
    property Pattern: UnicodeString read FPattern write SetPattern;
    property Calendar: TCalendarSystem read FSystem;
  end;

{ what a letter of a pattern shows }
function FieldOfLetter(Letter: AnsiChar): TField;
{ the four usual patterns for times are numbers 0 to 3, and those for dates 4 to 7. How they are put together comes
  after them }
function UsualPattern(const Name, Calendar: RawByteString; Index: LongInt; out Override_: UnicodeString):
  UnicodeString;

implementation

uses
  icu.calendar, icu.uresbund;

function FieldOfLetter(Letter: AnsiChar): TField;
begin
  case Letter of
    'G':
      Result := TField.kEra;
    'y', 'u', 'Y':
      Result := TField.kYear;
    'U':
      Result := TField.kYearName;
    'r':
      Result := TField.kRelatedYear;
    'M', 'L':
      Result := TField.kMonth;
    'd':
      Result := TField.kDay;
    'E', 'e', 'c':
      Result := TField.kWeekday;
    'a', 'b', 'B':
      Result := TField.kDayPeriod;
    'h', 'H', 'k', 'K':
      Result := TField.kHour;
    'm':
      Result := TField.kMinute;
    's':
      Result := TField.kSecond;
    'S':
      Result := TField.kFractionalSecond;
    'z', 'Z', 'v', 'V', 'O', 'x', 'X':
      Result := TField.kTimeZoneName;
  else
    Result := TField.kLiteral;
  end;
end;

{ --- text with fields --- }

procedure TWrittenDate.Clear;
begin
  Text := '';
  Spans := nil;
  IsRange := False;
end;

{ Letter is #0 for what belongs to no field }
procedure TWrittenDate.Append(const S: UnicodeString; Letter: AnsiChar);
var
  Span: TDateSpan;
begin
  if (Letter <> #0) and (S <> '') then
  begin
    Span.Letter := Letter;
    Span.Start := System.Length(Text);
    Span.Limit := Span.Start + System.Length(S);
    SetLength(Spans, System.Length(Spans) + 1);
    Spans[High(Spans)] := Span;
  end;
  Text := Text + S;
end;

function TWrittenDate.Parts: TParts;
var
  I, At: LongInt;
  Count: LongInt;
  List: TParts;

  procedure Add(Start, Limit: LongInt; Field: TField);
  const
    kSources: array[0..1] of TSource = (TSource.kStart, TSource.kEnd);
  var
    J: LongInt;
  begin
    if Start >= Limit then
      Exit;
    List[Count].Field := Field;
    List[Count].Source := TSource.kShared;
    List[Count].Text := System.Copy(Text, Start + 1, Limit - Start);
    if IsRange then
      for J := 1 downto 0 do
        if (Ranges[J].Start <= Start) and (Limit <= Ranges[J].Limit) then
          List[Count].Source := kSources[J];
    Inc(Count);
  end;

begin
  List := nil;
  SetLength(List, 2 * System.Length(Spans) + 1);
  Count := 0;
  At := 0;
  for I := 0 to High(Spans) do
  begin
    Add(At, Spans[I].Start, TField.kLiteral);
    Add(Spans[I].Start, Spans[I].Limit, FieldOfLetter(Spans[I].Letter));
    At := Spans[I].Limit;
  end;
  Add(At, System.Length(Text), TField.kLiteral);
  SetLength(List, Count);
  Result := List;
end;

{ --- the usual patterns --- }

function PatternList(const Name, Calendar, List: RawByteString): TResource;
begin
  Result := FindResource('', Name, 'calendar/' + Calendar + '/' + List);
  if not Result.Exists then
    Result := FindResource('', Name, 'calendar/gregorian/' + List);
end;

function UsualPattern(const Name, Calendar: RawByteString; Index: LongInt; out Override_: UnicodeString):
  UnicodeString;
var
  Item: TResource;
begin
  Item := PatternList(Name, Calendar, 'DateTimePatterns').Item(Index);
  Override_ := '';
  if Item.Kind = TResourceKind.kArray then
    Override_ := Item.Item(1).Text;
  Result := Item.Text;
end;

{ how a date and a time become one: place 0 is for the time and 1 for the date }
function GluePattern(const Name, Calendar: RawByteString; DateStyle: LongInt): UnicodeString;
var
  List: TResource;
begin
  List := PatternList(Name, Calendar, 'DateTimePatterns%atTime');
  if List.Count >= 4 then
    Exit(List.Item(DateStyle).Text);
  List := PatternList(Name, Calendar, 'DateTimePatterns');
  if List.Count >= 13 then
    Result := List.Item(9 + DateStyle).Text
  else
    Result := List.Item(8).Text;
end;

{ whether the hours of L can be other ones than those in the data, because it is for another region }
function NeedsOwnTimes(const L: TLocale): Boolean;
var
  Value: RawByteString;
  Parts: TTexts;
  Bundles: TBundles;
  Region: RawByteString;
begin
  if L.Keyword('rg', Value) or L.Keyword('hc', Value) then
    Exit(True);
  Result := False;
  Bundles := BundlesFor('', L.DataName);
  if (L.Language = '') or (Bundles = nil) then
    Exit;
  Parts := SplitText(Bundles[0].Name, '_');
  Region := '';
  if (System.Length(Parts) > 1) and (System.Length(Parts[High(Parts)]) <= 3) then
    Region := Parts[High(Parts)];
  Result := (Parts[0] <> L.Language) or (L.Region <> '') and (L.Region <> Region);
end;

{ --- making one --- }

constructor TDateFormatter.Create(const L: TLocale; const APattern: UnicodeString; IsPlain: Boolean);
var
  Calendar: RawByteString;
begin
  inherited Create;
  FLocale := L;
  Calendar := CalendarOf(L);
  FSystem := CalendarSystemOf(Calendar);
  if IsPlain then
    Calendar := PatternCalendar(L);
  FNames := TDateNames.Create(L.DataName, Calendar);
  FDigits := DigitsOf(NumbersOf(L));
  Zone.Zone := -1;
  SetPattern(APattern);
end;

{ SimpleDateFormat::construct }
constructor TDateFormatter.CreateStyled(const L: TLocale; DateStyle, TimeStyle: LongInt);
const
  kTimeSkeletons: array[0..3] of UnicodeString = ('jmmsszzzz', 'jmmssz', 'jmmss', 'jmm');
var
  Name, Calendar: RawByteString;
  TimeText, DateText, Overrides, Ignored: UnicodeString;
  Generator: TDateTimePatternGenerator;
begin
  Name := L.DataName;
  Calendar := CalendarOf(L);
  TimeText := '';
  Overrides := '';
  if TimeStyle >= 0 then
    if NeedsOwnTimes(L) then
    begin
      Generator := TDateTimePatternGenerator.Create(L, False);
      TimeText := Generator.BestPattern(kTimeSkeletons[TimeStyle]);
      Generator.Free;
    end
    else
      TimeText := UsualPattern(Name, Calendar, TimeStyle, Ignored);
  if DateStyle >= 0 then
  begin
    DateText := UsualPattern(Name, Calendar, 4 + DateStyle, Overrides);
    if TimeStyle >= 0 then
      DateText := FillPattern(GluePattern(Name, Calendar, DateStyle), [TimeText, DateText]);
  end
  else
    DateText := TimeText;
  if Overrides = 'hanidec' then
    FOverride := TNumberOverride.kChineseDigits
  else if Overrides = 'd=hanidays' then
    FOverride := TNumberOverride.kChineseDays;
  Create(L, DateText);
end;

destructor TDateFormatter.Destroy;
begin
  FNames.Free;
  FZoneNames.Free;
  inherited Destroy;
end;

procedure TDateFormatter.SetPattern(const Pattern: UnicodeString);
var
  I: LongInt;
begin
  FPattern := Pattern;
  FItems := ParsePattern(Pattern);
  FHasMinute := False;
  FHasSecond := False;
  FHasHanYear := Pos(#$5E74, Pattern) > 0;
  for I := 0 to High(FItems) do
  begin
    FHasMinute := FHasMinute or (FItems[I].Letter = 'm');
    FHasSecond := FHasSecond or (FItems[I].Letter = 's');
  end;
  { only where the sign for year follows, the first year of an era has its name }
  if (FSystem = TCalendarSystem.kJapanese) and (FLocale.Language = 'ja') and
    (FOverride in [TNumberOverride.kNone, TNumberOverride.kJapaneseYear]) then
    if FHasHanYear then
      FOverride := TNumberOverride.kJapaneseYear
    else
      FOverride := TNumberOverride.kNone;
end;

{ --- numbers --- }

{ hanidays: from 1 to 31 }
function ChineseDay(Day: LongInt): UnicodeString;
const
  kDigits: UnicodeString = #$4E00#$4E8C#$4E09#$56DB#$4E94#$516D#$4E03#$516B#$4E5D#$5341;
begin
  case Day of
    1..10:
      Result := #$521D + UnicodeString(kDigits[Day]);
    11..19:
      Result := #$5341 + UnicodeString(kDigits[Day - 10]);
    20:
      Result := #$4E8C#$5341;
    21..29:
      Result := #$5EFF + UnicodeString(kDigits[Day - 20]);
    30:
      Result := #$4E09#$5341;
  else
    Result := #$4E09#$5341 + UnicodeString(kDigits[Day - 30]);
  end;
end;

{ zeroPaddingNumber. Digits that are too many are left out in front }
function TDateFormatter.Number(Letter: AnsiChar; Value, MinDigits, MaxDigits: LongInt): UnicodeString;
const
  kChineseDigits: UnicodeString = #$3007#$4E00#$4E8C#$4E09#$56DB#$4E94#$516D#$4E03#$516B#$4E5D;
var
  Digits: UnicodeString;
  Size, Count: LongInt;
  Rest: LongInt;
begin
  Digits := FDigits;
  case FOverride of
    TNumberOverride.kJapaneseYear:
      if Letter = 'y' then
      begin
        if Value = 1 then
          Exit(#$5143);
        Digits := '0123456789';
        MinDigits := 1;
      end;
    TNumberOverride.kChineseDays:
      if Letter = 'd' then
        Exit(ChineseDay(Value));
    TNumberOverride.kChineseDigits:
      if FieldOfLetter(Letter) in [TField.kYear, TField.kYearName, TField.kRelatedYear, TField.kMonth, TField.kDay] then
        Digits := kChineseDigits;
  end;
  Size := System.Length(Digits) div 10;
  Result := '';
  Rest := Abs(Value);
  Count := 0;
  while ((Rest <> 0) or (Count < MinDigits)) and (Count < MaxDigits) do
  begin
    Result := System.Copy(Digits, Rest mod 10 * Size + 1, Size) + Result;
    Rest := Rest div 10;
    Inc(Count);
  end;
  if Value < 0 then
    Result := FindText('', FLocale.DataName, 'NumberElements/latn/symbols/minusSign') + Result;
end;

{ --- the letters of a pattern --- }

function WidthOf(Count: LongInt): TNameWidth;
begin
  case Count of
    4:
      Result := TNameWidth.kWide;
    5:
      Result := TNameWidth.kNarrow;
    6:
      Result := TNameWidth.kShort;
  else
    Result := TNameWidth.kAbbreviated;
  end;
end;

function TDateFormatter.MonthText(const F: TCalendarFields; Letter: AnsiChar; Count: LongInt): UnicodeString;
const
  kWidths: array[3..5] of RawByteString = ('abbreviated', 'wide', 'narrow');
var
  Month: LongInt;
  Width: RawByteString;
  Leap: UnicodeString;
begin
  Month := F.Month;
  { the names count the leap month always, but numbers do not. In a leap year the seventh one has a name of its own }
  if FSystem = TCalendarSystem.kHebrew then
    if F.IsLeapYear then
    begin
      if (Month = 6) and (Count >= 3) then
        Month := 13;
    end
    else if (Month >= 6) and (Count < 3) then
      Dec(Month);
  if (Count >= 3) and (Count <= 5) then
  begin
    Result := FNames.Month(Month, WidthOf(Count), Letter = 'L');
    Width := kWidths[Count];
  end
  else
  begin
    Result := Number(Letter, Month + 1, Count);
    Width := '';
  end;
  if F.IsLeapMonth then
  begin
    Leap := FNames.LeapMonthPattern(Width, Letter = 'L');
    if Leap <> '' then
      Result := FillPattern(Leap, [Result]);
  end;
end;

function TDateFormatter.DayPeriodText(const F: TCalendarFields; Letter: AnsiChar; Count: LongInt): UnicodeString;
var
  Width: TNameWidth;
  IsExact: Boolean;
  Period: RawByteString;
begin
  if Count = 5 then
    Width := TNameWidth.kNarrow
  else if Count >= 4 then
    Width := TNameWidth.kWide
  else
    Width := TNameWidth.kAbbreviated;
  { it is noon if nothing in the pattern says that it is later }
  IsExact := (not FHasMinute or (F.Minute = 0)) and (not FHasSecond or (F.Second = 0));
  Result := '';
  if Letter = 'b' then
  begin
    if (F.Hour = 12) and IsExact then
      Result := FNames.DayPeriod('noon', Width);
  end
  else if Letter = 'B' then
  begin
    Period := FNames.DayPeriodAt(F.Hour, IsExact);
    { nobody can tell which midnight it would be }
    if (Period <> '') and (Period <> 'midnight') then
      Result := FNames.DayPeriod(Period, Width);
    if (Result = '') and ((Period = 'midnight') or (Period = 'noon')) then
      Result := FNames.DayPeriod(FNames.DayPeriodOfHour(F.Hour), Width);
  end;
  if Result <> '' then
    Exit;
  if Count > 5 then
    Width := TNameWidth.kAbbreviated;
  Result := FNames.AmPm(F.Hour >= 12, Width);
end;

function TDateFormatter.ZoneText(const F: TCalendarFields; Letter: AnsiChar; Count: LongInt): UnicodeString;
var
  Style: TZoneNameStyle;
begin
  case Letter of
    'v':
      Style := TZoneNameStyle.kGenericShort;
    'O':
      Style := TZoneNameStyle.kOffsetShort;
    'Z':
      Style := TZoneNameStyle.kOffsetLong;
  else
    Style := TZoneNameStyle.kSpecificShort;
  end;
  { the long ones come after the short ones }
  if (Count >= 4) and (Letter <> 'Z') then
    Inc(Style);
  if FZoneNames = nil then
    FZoneNames := TZoneNames.Create(FLocale);
  Result := FZoneNames.Name(F.Zone, F.Time, Style);
end;

{ subFormat }
function TDateFormatter.FieldText(const F: TCalendarFields; Letter: AnsiChar; Count: LongInt): UnicodeString;
var
  Value: LongInt;
begin
  case Letter of
    'G':
      if FSystem in [TCalendarSystem.kChinese, TCalendarSystem.kDangi] then
        Result := Number(Letter, F.Era, 1)
      else if Count >= 4 then
        Result := FNames.Era(F.Era, WidthOf(Count))
      else
        Result := FNames.Era(F.Era, TNameWidth.kAbbreviated);
    'y', 'Y', 'u', 'U', 'r':
      begin
        Value := F.Year;
        if Letter = 'u' then
          Value := F.ExtendedYear
        else if Letter = 'r' then
          Value := F.RelatedYear;
        Result := '';
        if Letter = 'U' then
          Result := FNames.CyclicYear(Value);
        if Result = '' then
          if (Count = 2) and (Letter in ['y', 'Y', 'U']) then
            Result := Number(Letter, Value, 2, 2)
          else
            Result := Number(Letter, Value, Count);
      end;
    'M', 'L':
      Result := MonthText(F, Letter, Count);
    'd':
      Result := Number(Letter, F.Day, Count);
    'E':
      Result := FNames.Weekday(F.Weekday, WidthOf(Count), False);
    'e', 'c':
      if Count >= 3 then
        Result := FNames.Weekday(F.Weekday, WidthOf(Count), Letter = 'c')
      else
      begin
        if Letter = 'c' then
          Count := 1;
        Result := Number(Letter, (F.Weekday - WeekInfoOf(FLocale).FirstDay + 7) mod 7 + 1, Count);
      end;
    'a', 'b', 'B':
      Result := DayPeriodText(F, Letter, Count);
    'H':
      Result := Number(Letter, F.Hour, Count);
    'k':
      Result := Number(Letter, (F.Hour + 23) mod 24 + 1, Count);
    'K':
      Result := Number(Letter, F.Hour mod 12, Count);
    'h':
      Result := Number(Letter, (F.Hour + 11) mod 12 + 1, Count);
    'm':
      Result := Number(Letter, F.Minute, Count);
    's':
      Result := Number(Letter, F.Second, Count);
    'S':
      begin
        Value := F.Millisecond;
        if Count = 1 then
          Value := Value div 100
        else if Count = 2 then
          Value := Value div 10;
        if Count > 3 then
          Result := Number(Letter, Value, 3) + Number(Letter, 0, Count - 3)
        else
          Result := Number(Letter, Value, Count);
      end;
    'z', 'Z', 'v', 'O':
      Result := ZoneText(F, Letter, Count);
  else
    Result := '';
  end;
end;

function TDateFormatter.FieldsAt(Time: Int64): TCalendarFields;
begin
  Result := CalendarFieldsAt(FSystem, Time, Zone);
end;

{ without the quotes }
function LiteralOf(const Text: UnicodeString): UnicodeString;
var
  I: LongInt;
begin
  if (Text = '') or (Text[1] <> '''') then
    Exit(Text);
  if Text = '''''' then
    Exit('''');
  Result := '';
  I := 2;
  while I <= System.Length(Text) do
  begin
    if Text[I] = '''' then
    begin
      Inc(I);
      if (I > System.Length(Text)) or (Text[I] <> '''') then
        Break;
    end;
    Result := Result + Text[I];
    Inc(I);
  end;
end;

procedure TDateFormatter.Append(const F: TCalendarFields; var T: TWrittenDate);
var
  I: LongInt;
begin
  for I := 0 to High(FItems) do
    if FItems[I].Letter = #0 then
      T.Append(LiteralOf(FItems[I].Text), #0)
    else
      T.Append(FieldText(F, FItems[I].Letter, FItems[I].Count), FItems[I].Letter);
end;

function TDateFormatter.Format(Time: Int64): TWrittenDate;
begin
  Result.Clear;
  Append(FieldsAt(Time), Result);
end;

end.
