{ icu.dtptngen - finds the pattern for a date or a time, such as d. MMMM y, for those parts that somebody wants to see.
  After dtptngen.cpp and dtptngen_impl.h of ICU 78.3. Copyright (c) 2007 and later Unicode, Inc. and others. Pascal
  version copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here:
  - A generator is only made for a language and then asked. Nobody adds patterns of their own.
  - What the original keeps in 52 lists by the first letter is one list here, which is in the same order. }
unit icu.dtptngen;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.uloc;

const
  { the parts that a pattern can have. Each has a bit in masks }
  kEraField = 0;
  kYearField = 1;
  kQuarterField = 2;
  kMonthField = 3;
  kWeekOfYearField = 4;
  kWeekOfMonthField = 5;
  kWeekdayField = 6;
  kDayOfYearField = 7;
  kDayOfWeekInMonthField = 8;
  kDayField = 9;
  kDayPeriodField = 10;
  kHourField = 11;
  kMinuteField = 12;
  kSecondField = 13;
  kFractionalSecondField = 14;
  kZoneField = 15;

type
  { which letter stands for a part, and how often }
  TSkeletonFields = record
    Chars: array[0..15] of AnsiChar;
    Lengths: array[0..15] of Byte;
    procedure Populate(Field: LongInt; Letter: AnsiChar; Count: LongInt);
    function AsText: RawByteString;
    function Equals(const Other: TSkeletonFields): Boolean;
  end;

  { PtnSkeleton: a wish, such as yMMMd, taken apart }
  TSkeleton = record
    { how a part is written: numbers above 0 are for digits, those below for words. 0 if the part is not there }
    Kinds: array[0..15] of SmallInt;
    { as it was asked for, and the shortest that means the same }
    Original, Base: TSkeletonFields;
    { nobody asked for the a, but the hours need it }
    AddedDayPeriod: Boolean;
    procedure Parse(const Pattern: UnicodeString);
    function Mask: LongWord;
    function AsText: RawByteString;
  end;

  TPatternEntry = record
    BasePattern: RawByteString;
    Skeleton: TSkeleton;
    Pattern: UnicodeString;
    { the data say for which skeleton it is. For others that is seen from the pattern itself }
    IsSpecified: Boolean;
    { of 52 lists: A to Z, and a to z }
    Bucket: LongInt;
  end;

  { full, long, medium and short }
  TDateStyle = (kFull, kLong, kMedium, kShort);

  TDateTimePatternGenerator = class
  private
    { in the order of their buckets }
    FEntries: array of TPatternEntry;
    FCount: LongInt;
    FAppendFormats, FFieldNames: array[0..15] of UnicodeString;
    { how a date and a time are put together }
    FGlue: array[TDateStyle] of UnicodeString;
    FDecimal: UnicodeString;
    { the letter for hours that is usual }
    FHour: AnsiChar;
    { what is asked for at the moment, and which parts of it the last pattern did not have }
    FWanted: TSkeleton;
    FMissing, FExtra: LongWord;
    procedure Add(const BasePattern: RawByteString; const Skeleton: TSkeleton; const Pattern: UnicodeString;
      IsSpecified: Boolean);
    procedure AddPattern(const Pattern: UnicodeString; const Skeleton: RawByteString; Overrides: Boolean);
    function BestRaw(Mask: LongWord): LongInt;
    function AdjustFieldTypes(const Pattern: UnicodeString; Specified: LongInt; UsesCapJ, FixesFraction, KeepsHours:
      Boolean): UnicodeString;
    function BestAppending(Fields: LongWord; UsesCapJ, KeepsHours: Boolean): UnicodeString;
  public
    { L with its keywords: ca says from which calendar the patterns are. The four usual patterns for dates and for times
      are left out without HasUsualPatterns }
    constructor Create(const L: TLocale; HasUsualPatterns: Boolean = True);
    { the best pattern for a skeleton. With KeepsHours the hours have as many digits as in the skeleton }
    function BestPattern(const Skeleton: UnicodeString; KeepsHours: Boolean = False): UnicodeString;
    property UsualHour: AnsiChar read FHour;
    property Decimal: UnicodeString read FDecimal;
  end;

  { a pattern in pieces: letters in a row that are the same, text in quotes, or any other character }
  TPatternItem = record
    { the letter, or #0 for text }
    Letter: AnsiChar;
    { of the letters }
    Count: LongInt;
    { of text: as it is in the pattern, with its quotes }
    Text: UnicodeString;
  end;
  TPatternItems = array of TPatternItem;

function ParsePattern(const Pattern: UnicodeString): TPatternItems;
{ getSkeleton: what a pattern shows }
function SkeletonOf(const Pattern: UnicodeString): UnicodeString;
{ the name of its folder for the calendar that L asks for with the keyword ca. Without one it is gregorian }
function PatternCalendar(const L: TLocale): RawByteString;
{ the name of the calendar that is used for L, by its folder }
function CalendarOf(const L: TLocale): RawByteString;

implementation

uses
  icu.calendar, icu.number_format, icu.uresbund;

type
  TLetterKind = record
    Letter: AnsiChar;
    Field: Byte;
    Kind: SmallInt;
    MinLength: Byte;
  end;

const
  kNarrow = -$101;
  kShorter = -$102;
  kShort = -$103;
  kLong = -$104;
  kNumeric = $100;
  kDelta = $10;
  kExtraField = $10000;
  kMissingField = $1000;

  { dtTypes: what the letters mean, by how many there are }
  kLetterKinds: array[0..82] of TLetterKind = (
    (Letter: 'G'; Field: kEraField; Kind: kShort; MinLength: 1),
    (Letter: 'G'; Field: kEraField; Kind: kLong; MinLength: 4),
    (Letter: 'G'; Field: kEraField; Kind: kNarrow; MinLength: 5),
    (Letter: 'y'; Field: kYearField; Kind: kNumeric; MinLength: 1),
    (Letter: 'Y'; Field: kYearField; Kind: kNumeric + kDelta; MinLength: 1),
    (Letter: 'u'; Field: kYearField; Kind: kNumeric + 2 * kDelta; MinLength: 1),
    (Letter: 'r'; Field: kYearField; Kind: kNumeric + 3 * kDelta; MinLength: 1),
    (Letter: 'U'; Field: kYearField; Kind: kShort; MinLength: 1),
    (Letter: 'U'; Field: kYearField; Kind: kLong; MinLength: 4),
    (Letter: 'U'; Field: kYearField; Kind: kNarrow; MinLength: 5),
    (Letter: 'Q'; Field: kQuarterField; Kind: kNumeric; MinLength: 1),
    (Letter: 'Q'; Field: kQuarterField; Kind: kShort; MinLength: 3),
    (Letter: 'Q'; Field: kQuarterField; Kind: kLong; MinLength: 4),
    (Letter: 'Q'; Field: kQuarterField; Kind: kNarrow; MinLength: 5),
    (Letter: 'q'; Field: kQuarterField; Kind: kNumeric + kDelta; MinLength: 1),
    (Letter: 'q'; Field: kQuarterField; Kind: kShort - kDelta; MinLength: 3),
    (Letter: 'q'; Field: kQuarterField; Kind: kLong - kDelta; MinLength: 4),
    (Letter: 'q'; Field: kQuarterField; Kind: kNarrow - kDelta; MinLength: 5),
    (Letter: 'M'; Field: kMonthField; Kind: kNumeric; MinLength: 1),
    (Letter: 'M'; Field: kMonthField; Kind: kShort; MinLength: 3),
    (Letter: 'M'; Field: kMonthField; Kind: kLong; MinLength: 4),
    (Letter: 'M'; Field: kMonthField; Kind: kNarrow; MinLength: 5),
    (Letter: 'L'; Field: kMonthField; Kind: kNumeric + kDelta; MinLength: 1),
    (Letter: 'L'; Field: kMonthField; Kind: kShort - kDelta; MinLength: 3),
    (Letter: 'L'; Field: kMonthField; Kind: kLong - kDelta; MinLength: 4),
    (Letter: 'L'; Field: kMonthField; Kind: kNarrow - kDelta; MinLength: 5),
    (Letter: 'l'; Field: kMonthField; Kind: kNumeric + kDelta; MinLength: 1),
    (Letter: 'w'; Field: kWeekOfYearField; Kind: kNumeric; MinLength: 1),
    (Letter: 'W'; Field: kWeekOfMonthField; Kind: kNumeric; MinLength: 1),
    (Letter: 'E'; Field: kWeekdayField; Kind: kShort; MinLength: 1),
    (Letter: 'E'; Field: kWeekdayField; Kind: kLong; MinLength: 4),
    (Letter: 'E'; Field: kWeekdayField; Kind: kNarrow; MinLength: 5),
    (Letter: 'E'; Field: kWeekdayField; Kind: kShorter; MinLength: 6),
    (Letter: 'c'; Field: kWeekdayField; Kind: kNumeric + 2 * kDelta; MinLength: 1),
    (Letter: 'c'; Field: kWeekdayField; Kind: kShort - 2 * kDelta; MinLength: 3),
    (Letter: 'c'; Field: kWeekdayField; Kind: kLong - 2 * kDelta; MinLength: 4),
    (Letter: 'c'; Field: kWeekdayField; Kind: kNarrow - 2 * kDelta; MinLength: 5),
    (Letter: 'c'; Field: kWeekdayField; Kind: kShorter - 2 * kDelta; MinLength: 6),
    (Letter: 'e'; Field: kWeekdayField; Kind: kNumeric + kDelta; MinLength: 1),
    (Letter: 'e'; Field: kWeekdayField; Kind: kShort - kDelta; MinLength: 3),
    (Letter: 'e'; Field: kWeekdayField; Kind: kLong - kDelta; MinLength: 4),
    (Letter: 'e'; Field: kWeekdayField; Kind: kNarrow - kDelta; MinLength: 5),
    (Letter: 'e'; Field: kWeekdayField; Kind: kShorter - kDelta; MinLength: 6),
    (Letter: 'd'; Field: kDayField; Kind: kNumeric; MinLength: 1),
    (Letter: 'g'; Field: kDayField; Kind: kNumeric + kDelta; MinLength: 1),
    (Letter: 'D'; Field: kDayOfYearField; Kind: kNumeric; MinLength: 1),
    (Letter: 'F'; Field: kDayOfWeekInMonthField; Kind: kNumeric; MinLength: 1),
    (Letter: 'a'; Field: kDayPeriodField; Kind: kShort; MinLength: 1),
    (Letter: 'a'; Field: kDayPeriodField; Kind: kLong; MinLength: 4),
    (Letter: 'a'; Field: kDayPeriodField; Kind: kNarrow; MinLength: 5),
    (Letter: 'b'; Field: kDayPeriodField; Kind: kShort - kDelta; MinLength: 1),
    (Letter: 'b'; Field: kDayPeriodField; Kind: kLong - kDelta; MinLength: 4),
    (Letter: 'b'; Field: kDayPeriodField; Kind: kNarrow - kDelta; MinLength: 5),
    (Letter: 'B'; Field: kDayPeriodField; Kind: kShort - 3 * kDelta; MinLength: 1),
    (Letter: 'B'; Field: kDayPeriodField; Kind: kLong - 3 * kDelta; MinLength: 4),
    (Letter: 'B'; Field: kDayPeriodField; Kind: kNarrow - 3 * kDelta; MinLength: 5),
    (Letter: 'H'; Field: kHourField; Kind: kNumeric + 10 * kDelta; MinLength: 1),
    (Letter: 'k'; Field: kHourField; Kind: kNumeric + 11 * kDelta; MinLength: 1),
    (Letter: 'h'; Field: kHourField; Kind: kNumeric; MinLength: 1),
    (Letter: 'K'; Field: kHourField; Kind: kNumeric + kDelta; MinLength: 1),
    (Letter: 'm'; Field: kMinuteField; Kind: kNumeric; MinLength: 1),
    (Letter: 's'; Field: kSecondField; Kind: kNumeric; MinLength: 1),
    (Letter: 'A'; Field: kSecondField; Kind: kNumeric + kDelta; MinLength: 1),
    (Letter: 'S'; Field: kFractionalSecondField; Kind: kNumeric; MinLength: 1),
    (Letter: 'v'; Field: kZoneField; Kind: kShort - 2 * kDelta; MinLength: 1),
    (Letter: 'v'; Field: kZoneField; Kind: kLong - 2 * kDelta; MinLength: 4),
    (Letter: 'z'; Field: kZoneField; Kind: kShort; MinLength: 1),
    (Letter: 'z'; Field: kZoneField; Kind: kLong; MinLength: 4),
    (Letter: 'Z'; Field: kZoneField; Kind: kNarrow - kDelta; MinLength: 1),
    (Letter: 'Z'; Field: kZoneField; Kind: kLong - kDelta; MinLength: 4),
    (Letter: 'Z'; Field: kZoneField; Kind: kShort - kDelta; MinLength: 5),
    (Letter: 'O'; Field: kZoneField; Kind: kShort - kDelta; MinLength: 1),
    (Letter: 'O'; Field: kZoneField; Kind: kLong - kDelta; MinLength: 4),
    (Letter: 'V'; Field: kZoneField; Kind: kShort - kDelta; MinLength: 1),
    (Letter: 'V'; Field: kZoneField; Kind: kLong - kDelta; MinLength: 2),
    (Letter: 'V'; Field: kZoneField; Kind: kLong - 1 - kDelta; MinLength: 3),
    (Letter: 'V'; Field: kZoneField; Kind: kLong - 2 - kDelta; MinLength: 4),
    (Letter: 'X'; Field: kZoneField; Kind: kNarrow - kDelta; MinLength: 1),
    (Letter: 'X'; Field: kZoneField; Kind: kShort - kDelta; MinLength: 2),
    (Letter: 'X'; Field: kZoneField; Kind: kLong - kDelta; MinLength: 4),
    (Letter: 'x'; Field: kZoneField; Kind: kNarrow - kDelta; MinLength: 1),
    (Letter: 'x'; Field: kZoneField; Kind: kShort - kDelta; MinLength: 2),
    (Letter: 'x'; Field: kZoneField; Kind: kLong - kDelta; MinLength: 4));

  { by these names the data have the parts }
  kAppendKeys: array[0..15] of RawByteString = ('Era', 'Year', 'Quarter', 'Month', 'Week', '*', 'Day-Of-Week', '*',
    '*', 'Day', '*', 'Hour', 'Minute', 'Second', '*', 'Timezone');
  kFieldKeys: array[0..15] of RawByteString = ('era', 'year', 'quarter', 'month', 'week', 'weekOfMonth', 'weekday',
    'dayOfYear', 'weekdayOfMonth', 'day', 'dayperiod', 'hour', 'minute', 'second', '*', 'zone');
  kFractionBit = 1 shl kFractionalSecondField;
  kSecondBit = 1 shl kSecondField;

{ --- patterns in pieces --- }

function ParsePattern(const Pattern: UnicodeString): TPatternItems;
var
  I, Start, N: LongInt;
  Item: TPatternItem;
begin
  Result := nil;
  SetLength(Result, System.Length(Pattern));
  N := 0;
  I := 1;
  while I <= System.Length(Pattern) do
  begin
    Start := I;
    Item.Letter := #0;
    Item.Count := 0;
    Item.Text := '';
    if (Pattern[I] < #128) and (AnsiChar(Ord(Pattern[I])) in ['A'..'Z', 'a'..'z']) then
    begin
      Item.Letter := AnsiChar(Ord(Pattern[I]));
      while (I <= System.Length(Pattern)) and (Pattern[I] = Pattern[Start]) do
        Inc(I);
      Item.Count := I - Start;
    end
    else if Pattern[I] = '''' then
    begin
      Inc(I);
      { two quotes in a row are one that is meant, in quotes and outside of them }
      while I <= System.Length(Pattern) do
      begin
        if Pattern[I] = '''' then
        begin
          if (I < System.Length(Pattern)) and (Pattern[I + 1] = '''') then
            Inc(I)
          else
            Break;
        end;
        Inc(I);
      end;
      if I <= System.Length(Pattern) then
        Inc(I);
      Item.Text := System.Copy(Pattern, Start, I - Start);
    end
    else
    begin
      Item.Text := Pattern[I];
      Inc(I);
    end;
    Result[N] := Item;
    Inc(N);
  end;
  SetLength(Result, N);
end;

{ getCanonicalIndex }
function KindOfLetters(Letter: AnsiChar; Count: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  for I := 0 to High(kLetterKinds) do
    if (kLetterKinds[I].Letter = Letter) and ((Result < 0) or (kLetterKinds[I].MinLength <= Count)) then
      Result := I;
end;

{ --- skeletons --- }

procedure TSkeletonFields.Populate(Field: LongInt; Letter: AnsiChar; Count: LongInt);
begin
  Chars[Field] := Letter;
  if Count > 127 then
    Count := 127;
  Lengths[Field] := Count;
end;

function TSkeletonFields.AsText: RawByteString;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to 15 do
    Result := Result + StringOfChar(Chars[I], Lengths[I]);
end;

function TSkeletonFields.Equals(const Other: TSkeletonFields): Boolean;
begin
  Result := CompareByte(Self, Other, SizeOf(Self)) = 0;
end;

{ DateTimeMatcher::set }
procedure TSkeleton.Parse(const Pattern: UnicodeString);
var
  Items: TPatternItems;
  I, K, Field: LongInt;
begin
  FillChar(Self, SizeOf(Self), 0);
  Items := ParsePattern(Pattern);
  for I := 0 to High(Items) do
  begin
    if Items[I].Letter = #0 then
      Continue;
    K := KindOfLetters(Items[I].Letter, Items[I].Count);
    if K < 0 then
      Continue;
    Field := kLetterKinds[K].Field;
    Original.Populate(Field, Items[I].Letter, Items[I].Count);
    Base.Populate(Field, Items[I].Letter, kLetterKinds[K].MinLength);
    Kinds[Field] := kLetterKinds[K].Kind;
    if Kinds[Field] > 0 then
      Inc(Kinds[Field], Items[I].Count);
  end;
  { minutes with a part of a second need the seconds between }
  if (Original.Lengths[kMinuteField] <> 0) and (Original.Lengths[kFractionalSecondField] <> 0) and
    (Original.Lengths[kSecondField] = 0) then
  begin
    Original.Populate(kSecondField, 's', 1);
    Base.Populate(kSecondField, 's', 1);
    Kinds[kSecondField] := kNumeric + 1;
  end;
  if Original.Lengths[kHourField] = 0 then
    Exit;
  if Original.Chars[kHourField] in ['h', 'K'] then
  begin
    { hours up to 12 need morning or afternoon }
    if Original.Lengths[kDayPeriodField] = 0 then
    begin
      Original.Populate(kDayPeriodField, 'a', 1);
      Base.Populate(kDayPeriodField, 'a', 1);
      Kinds[kDayPeriodField] := kShort;
      AddedDayPeriod := True;
    end;
  end
  else
  begin
    { and hours up to 24 have none }
    Original.Populate(kDayPeriodField, #0, 0);
    Base.Populate(kDayPeriodField, #0, 0);
    Kinds[kDayPeriodField] := 0;
  end;
end;

function TSkeleton.Mask: LongWord;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to 15 do
    if Kinds[I] <> 0 then
      Result := Result or LongWord(1 shl I);
end;

function TSkeleton.AsText: RawByteString;
var
  At: SizeInt;
begin
  Result := Original.AsText;
  if AddedDayPeriod then
  begin
    At := Pos('a', Result);
    if At > 0 then
      System.Delete(Result, At, 1);
  end;
end;

function SkeletonOf(const Pattern: UnicodeString): UnicodeString;
var
  S: TSkeleton;
begin
  S.Parse(Pattern);
  Result := WideText(S.AsText);
end;

{ --- calendars --- }

{ gregory in a tag is gregorian in the data, and so on }
function DataNameOfCalendar(const L: TLocale; out Name: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if not L.Keyword('ca', Name) then
    Exit;
  if Name = 'gregory' then
    Name := 'gregorian'
  else if Name = 'ethioaa' then
    Name := 'ethiopic-amete-alem';
  for I := 0 to High(kCalendarTypes) do
    if kCalendarTypes[I] = Name then
      Exit(True);
end;

function CalendarOf(const L: TLocale): RawByteString;
var
  Usual: TTexts;
  Plain: TLocale;
begin
  if DataNameOfCalendar(L, Result) then
    Exit;
  Usual := UsualCalendars(L);
  Result := 'gregorian';
  if Usual = nil then
    Exit;
  Plain.Clear;
  Plain.SetKeyword('ca', Usual[0]);
  if not DataNameOfCalendar(Plain, Result) then
    Result := 'gregorian';
end;

{ The calendar that L names, if its data have it, and otherwise the one that
  the data call the usual one, which is the Persian one for Persian. }
function PatternCalendar(const L: TLocale): RawByteString;
begin
  if DataNameOfCalendar(L, Result) and FindResource('', L.DataName, 'calendar/' + Result).Exists then
    Exit;
  Result := RawByteString(FindText('', L.DataName, 'calendar/default'));
  if Result = '' then
    Result := 'gregorian';
end;

{ --- the list of patterns --- }

{ PatternMap::add }
procedure TDateTimePatternGenerator.Add(const BasePattern: RawByteString; const Skeleton: TSkeleton;
  const Pattern: UnicodeString; IsSpecified: Boolean);
var
  I, At, Bucket: LongInt;
begin
  if BasePattern = '' then
    Exit;
  if BasePattern[1] in ['A'..'Z'] then
    Bucket := Ord(BasePattern[1]) - 65
  else
    Bucket := Ord(BasePattern[1]) - 97 + 26;
  At := FCount;
  for I := 0 to FCount - 1 do
  begin
    if (FEntries[I].Bucket > Bucket) and (At = FCount) then
      At := I;
    if (FEntries[I].BasePattern = BasePattern) and
      (CompareByte(FEntries[I].Skeleton.Kinds, Skeleton.Kinds, SizeOf(Skeleton.Kinds)) = 0) then
    begin
      FEntries[I].Pattern := Pattern;
      FEntries[I].IsSpecified := IsSpecified;
      Exit;
    end;
  end;
  if FCount = System.Length(FEntries) then
    SetLength(FEntries, FCount * 2 + 64);
  for I := FCount downto At + 1 do
    FEntries[I] := FEntries[I - 1];
  Inc(FCount);
  FEntries[At].BasePattern := BasePattern;
  FEntries[At].Skeleton := Skeleton;
  FEntries[At].Pattern := Pattern;
  FEntries[At].IsSpecified := IsSpecified;
  FEntries[At].Bucket := Bucket;
end;

{ addPatternWithOptionalSkeleton. Skeleton is '' if the pattern has to show it }
procedure TDateTimePatternGenerator.AddPattern(const Pattern: UnicodeString; const Skeleton: RawByteString;
  Overrides: Boolean);
var
  S: TSkeleton;
  BasePattern: RawByteString;
  I: LongInt;
begin
  if Skeleton = '' then
    S.Parse(Pattern)
  else
    S.Parse(WideText(Skeleton));
  BasePattern := S.Base.AsText;
  for I := 0 to FCount - 1 do
    if FEntries[I].BasePattern = BasePattern then
    begin
      if (not FEntries[I].IsSpecified or ((Skeleton <> '') and not Overrides)) and not Overrides then
        Exit;
      Break;
    end;
  for I := 0 to FCount - 1 do
    if FEntries[I].Skeleton.Original.Equals(S.Original) then
    begin
      if not Overrides or ((Skeleton <> '') and FEntries[I].IsSpecified) then
        Exit;
      Break;
    end;
  Add(BasePattern, S, Pattern, Skeleton <> '');
end;

constructor TDateTimePatternGenerator.Create(const L: TLocale; HasUsualPatterns: Boolean);
const
  kCanonicalItems = 'GyQMwWEDFdaHmsSv';
  { so that something is there if the data say nothing: the pattern, and what is added in a box }
  kUsualAppendFormat: UnicodeString = '{0} '#$251C'{2}: {1}'#$2524;
var
  Name, Calendar, Path: RawByteString;
  Patterns, Item: TResource;
  Tables: TResources;
  Seen: TTexts;
  Key: RawByteString;
  I, J, K: LongInt;
  Style: TDateStyle;
  Formats: TTexts;
  Cycle: RawByteString;

  function IsNew(const Key: RawByteString): Boolean;
  var
    N: LongInt;
  begin
    for N := 0 to High(Seen) do
      if Seen[N] = Key then
        Exit(False);
    SetLength(Seen, System.Length(Seen) + 1);
    Seen[High(Seen)] := Key;
    Result := True;
  end;

begin
  inherited Create;
  Name := L.DataName;
  Calendar := PatternCalendar(L);
  Path := 'calendar/' + Calendar + '/';
  for I := 1 to System.Length(kCanonicalItems) do
    AddPattern(UnicodeString(kCanonicalItems[I]), '', False);
  { the four usual times and the four usual dates }
  Patterns := FindResource('', Name, Path + 'DateTimePatterns');
  if HasUsualPatterns then
    for I := 0 to 7 do
      AddPattern(Patterns.Item(I).Text, '', False);
  { how a part is added that no pattern has together with the others }
  Tables := FindTables('', Name, Path + 'appendItems');
  for I := 0 to High(Tables) do
    for J := 0 to 15 do
      if FAppendFormats[J] = '' then
        FAppendFormats[J] := Tables[I].Get(kAppendKeys[J]).Text;
  for J := 0 to 15 do
  begin
    if FAppendFormats[J] = '' then
      FAppendFormats[J] := kUsualAppendFormat;
    if kFieldKeys[J] <> '*' then
      FFieldNames[J] := FindText('', Name, 'fields/' + kFieldKeys[J] + '/dn');
    if FFieldNames[J] = '' then
      if J < 10 then
        FFieldNames[J] := 'F' + UnicodeChar(48 + J)
      else
        FFieldNames[J] := 'F1' + UnicodeChar(38 + J);
  end;
  { and the many patterns for all kinds of skeletons }
  Seen := nil;
  Tables := FindTables('', Name, Path + 'availableFormats');
  for I := 0 to High(Tables) do
    for J := 0 to Tables[I].Count - 1 do
    begin
      Key := Tables[I].Key(J);
      if not IsNew(Key) then
        Continue;
      Item := Tables[I].Item(J);
      AddPattern(Item.Text, Key, True);
    end;
  { setDateTimeFromCalendar }
  Calendar := CalendarOf(L);
  K := 0;
  Patterns := RootOf(nil);
  if Calendar <> 'gregorian' then
    Patterns := FindResource('', Name, 'calendar/' + Calendar + '/DateTimePatterns%atTime');
  if not Patterns.Exists then
    Patterns := FindResource('', Name, 'calendar/gregorian/DateTimePatterns%atTime');
  if not Patterns.Exists then
  begin
    K := 9;
    Patterns := FindResource('', Name, 'calendar/' + Calendar + '/DateTimePatterns');
    if not Patterns.Exists then
      Patterns := FindResource('', Name, 'calendar/gregorian/DateTimePatterns');
  end;
  for Style := Low(TDateStyle) to High(TDateStyle) do
    FGlue[Style] := Patterns.Item(K + Ord(Style)).Text;
  FDecimal := DecimalSeparatorOf(L);
  { getAllowedHourFormats }
  Formats := HourFormats(L);
  FHour := 'H';
  if (Formats <> nil) and (Formats[0] <> '') and (Formats[0][1] in ['h', 'H', 'K', 'k']) then
    FHour := Formats[0][1];
  if L.Keyword('hc', Cycle) then
    if Cycle = 'h11' then
      FHour := 'K'
    else if Cycle = 'h12' then
      FHour := 'h'
    else if Cycle = 'h23' then
      FHour := 'H'
    else if Cycle = 'h24' then
      FHour := 'k';
end;

{ --- the search --- }

{ getBestRaw: the number of the pattern that is nearest to FWanted. Only the parts in Mask count }
function TDateTimePatternGenerator.BestRaw(Mask: LongWord): LongInt;
var
  I, J, Distance, Best, Mine, Other: LongInt;
  Missing, Extra: LongWord;
  BestMissing: LongInt;
begin
  Result := -1;
  Best := High(LongInt);
  BestMissing := -1;
  for I := 0 to FCount - 1 do
  begin
    Distance := 0;
    Missing := 0;
    Extra := 0;
    for J := 0 to 15 do
    begin
      Mine := 0;
      if Mask and (1 shl J) <> 0 then
        Mine := FWanted.Kinds[J];
      Other := FEntries[I].Skeleton.Kinds[J];
      if Mine = Other then
        Continue;
      if Mine = 0 then
      begin
        Inc(Distance, kExtraField);
        Extra := Extra or LongWord(1 shl J);
      end
      else if Other = 0 then
      begin
        Inc(Distance, kMissingField);
        Missing := Missing or LongWord(1 shl J);
      end
      else
        Inc(Distance, Abs(Mine - Other));
    end;
    if (Distance < Best) or ((Distance = Best) and (BestMissing < LongInt(Missing))) then
    begin
      Best := Distance;
      BestMissing := Missing;
      FMissing := Missing;
      FExtra := Extra;
      Result := I;
      if Distance = 0 then
        Exit;
    end;
  end;
end;

{ makes the parts of a pattern as long as they are wanted. Specified is the number of the pattern if the data say for
  which skeleton it is, or -1 }
function TDateTimePatternGenerator.AdjustFieldTypes(const Pattern: UnicodeString; Specified: LongInt; UsesCapJ,
  FixesFraction, KeepsHours: Boolean): UnicodeString;
var
  Items: TPatternItems;
  I, K, Field, WantedLength, Length_: LongInt;
  Wanted, Letter: AnsiChar;
  PatternIsNumeric, WantedIsNumeric: Boolean;
begin
  Result := '';
  if (Specified >= 0) and not FEntries[Specified].IsSpecified then
    Specified := -1;
  Items := ParsePattern(Pattern);
  for I := 0 to High(Items) do
  begin
    if Items[I].Letter = #0 then
    begin
      Result := Result + Items[I].Text;
      Continue;
    end;
    Letter := Items[I].Letter;
    Length_ := Items[I].Count;
    K := KindOfLetters(Letter, Length_);
    if K < 0 then
    begin
      Result := Result + WideText(StringOfChar(Letter, Length_));
      Continue;
    end;
    Field := kLetterKinds[K].Field;
    if FixesFraction and (Field = kSecondField) then
    begin
      Result := Result + WideText(StringOfChar(Letter, Length_)) + FDecimal +
        WideText(StringOfChar(FWanted.Original.Chars[kFractionalSecondField],
        FWanted.Original.Lengths[kFractionalSecondField]));
      Continue;
    end;
    if FWanted.Kinds[Field] <> 0 then
    begin
      Wanted := FWanted.Original.Chars[Field];
      WantedLength := FWanted.Original.Lengths[Field];
      if (Wanted = 'E') and (WantedLength < 3) then
        WantedLength := 3;
      if ((Field = kHourField) and not KeepsHours) or (Field = kMinuteField) or (Field = kSecondField) then
        { as in the pattern }
      else if (Specified >= 0) and not (Wanted in ['c', 'e']) then
      begin
        PatternIsNumeric := kLetterKinds[K].Kind > 0;
        WantedIsNumeric := FWanted.Kinds[Field] > 0;
        if (FEntries[Specified].Skeleton.Original.Lengths[Field] <> WantedLength) and
          (PatternIsNumeric = WantedIsNumeric) then
          Length_ := WantedLength;
      end
      else
        Length_ := WantedLength;
      if not (Field in [kHourField, kMonthField, kWeekdayField]) and ((Field <> kYearField) or (Wanted = 'Y')) then
        Letter := Wanted;
      if (Letter = 'E') and (Length_ < 3) then
        Letter := 'e';
      if Field = kHourField then
        if UsesCapJ or (Wanted = FHour) then
          Letter := FHour
        else if (Wanted = 'h') and (FHour = 'K') then
          Letter := 'K'
        else if (Wanted = 'H') and (FHour = 'k') then
          Letter := 'k'
        else if (Wanted = 'k') and (FHour = 'H') then
          Letter := 'H'
        else if (Wanted = 'K') and (FHour = 'h') then
          Letter := 'h';
    end;
    Result := Result + WideText(StringOfChar(Letter, Length_));
  end;
end;

{ getBestAppending: puts a pattern together from several ones until it has all of these parts }
function TDateTimePatternGenerator.BestAppending(Fields: LongWord; UsesCapJ, KeepsHours: Boolean): UnicodeString;
var
  Best, Top: LongInt;
  Last, Starting, Found: LongWord;
  Added: UnicodeString;
begin
  Result := '';
  if Fields = 0 then
    Exit;
  Best := BestRaw(Fields);
  Result := AdjustFieldTypes(FEntries[Best].Pattern, Best, UsesCapJ, False, KeepsHours);
  Last := 0;
  while (FMissing <> 0) and (FMissing <> Last) do
  begin
    { parts of a second come right behind the seconds }
    if (FMissing and (kSecondBit or kFractionBit) = kFractionBit) and
      (Fields and (kSecondBit or kFractionBit) = kSecondBit or kFractionBit) then
    begin
      Result := AdjustFieldTypes(Result, Best, UsesCapJ, True, KeepsHours);
      FMissing := FMissing and not kFractionBit;
      Continue;
    end;
    Starting := FMissing;
    Best := BestRaw(FMissing);
    Added := AdjustFieldTypes(FEntries[Best].Pattern, Best, UsesCapJ, False, KeepsHours);
    Found := Starting and not FMissing;
    Top := 0;
    while Found > 1 do
    begin
      Found := Found shr 1;
      Inc(Top);
    end;
    Result := FillPattern(FAppendFormats[Top], [Result, Added, '''' + FFieldNames[Top] + '''']);
    Last := FMissing;
  end;
end;

function TDateTimePatternGenerator.BestPattern(const Skeleton: UnicodeString; KeepsHours: Boolean): UnicodeString;
const
  kDateMask = (1 shl kDayPeriodField) - 1;
  kTimeMask = $FFFF - kDateMask;
var
  Mapped, DatePart, TimePart: UnicodeString;
  I, Count, Best: LongInt;
  UsesCapJ: Boolean;
  Wanted: LongWord;
  Style: TDateStyle;
begin
  { mapSkeletonMetacharacters: j is the letter for hours that is usual }
  UsesCapJ := False;
  Mapped := '';
  I := 1;
  while I <= System.Length(Skeleton) do
  begin
    case Skeleton[I] of
      'J':
      begin
        Mapped := Mapped + 'H';
        UsesCapJ := True;
      end;
      'j':
      begin
        Count := 0;
        while (I < System.Length(Skeleton)) and (Skeleton[I + 1] = 'j') do
        begin
          Inc(Count);
          Inc(I);
        end;
        if FHour in ['h', 'K'] then
          if Count < 2 then
            Mapped := Mapped + 'a'
          else
            Mapped := Mapped + WideText(StringOfChar('a', 3 + Count shr 1));
        Mapped := Mapped + WideText(StringOfChar(FHour, 1 + Count and 1));
      end;
    else
      Mapped := Mapped + Skeleton[I];
    end;
    Inc(I);
  end;
  FWanted.Parse(Mapped);
  Best := BestRaw($FFFF);
  if (FMissing = 0) and (FExtra = 0) then
    Exit(AdjustFieldTypes(FEntries[Best].Pattern, Best, UsesCapJ, False, KeepsHours));
  Wanted := FWanted.Mask;
  DatePart := BestAppending(Wanted and kDateMask, UsesCapJ, KeepsHours);
  TimePart := BestAppending(Wanted and kTimeMask, UsesCapJ, KeepsHours);
  if DatePart = '' then
    Exit(TimePart);
  if TimePart = '' then
    Exit(DatePart);
  Style := TDateStyle.kShort;
  if FWanted.Base.Lengths[kMonthField] = 4 then
  begin
    Style := TDateStyle.kLong;
    if FWanted.Base.Lengths[kWeekdayField] > 0 then
      Style := TDateStyle.kFull;
  end
  else if FWanted.Base.Lengths[kMonthField] = 3 then
    Style := TDateStyle.kMedium;
  Result := FillPattern(FGlue[Style], [TimePart, DatePart]);
end;

end.
