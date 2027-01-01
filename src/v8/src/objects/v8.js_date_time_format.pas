{ v8.js_date_time_format - Intl.DateTimeFormat, and the texts of dates in the language of the reader. After Chromium
  150's v8/src/objects/js-date-time-format.h and .cc. Copyright 2018 the V8 project authors. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here:
  - See v8.intl_objects: the object keeps what it was made with, and formatters are made from that when they are needed.
  - This unit knows nothing about the objects of Temporal. v8.builtins_temporal says what they are, through
    TemporalReader. }
unit v8.js_date_time_format;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}

interface

uses
  v8.builtins, v8.intl_objects, v8.objects;

type
  { what somebody asked for: in the order in which the options are read }
  TDateComponent = (kWeekday, kEra, kYear, kMonth, kDay, kDayPeriod, kHour, kMinute, kSecond, kFractionalSecond,
    kTimeZoneName);
  TDateComponents = set of TDateComponent;

  { what is written: a date of JavaScript or an object of Temporal, which may lack something }
  TPatternKind = (kDate, kPlainDate, kPlainDateTime, kPlainTime, kPlainYearMonth, kPlainMonthDay, kInstant);

  { what a method needs at least, or writes if nothing was asked for }
  TDateParts = (kAny, kDate, kTime);

  { the names say how hours are counted, as in h23 }
  TCycle = (kNone, kH11, kH12, kH23, kH24);

  PDateTimeFormatData = ^TDateTimeFormatData;
  TDateTimeFormatData = record
    Header: TIntlHeader;
    { with the keywords for the calendar, the digits and the hours, as the formatter needs them }
    FormatLocale: TIntlTag;
    { of icu.timezone, or kNoZone and how far it is ahead of UTC in milliseconds }
    Zone, Offset: LongInt;
    { 0 is full and 3 is short. Below 0 if there is none }
    DateStyle, TimeStyle: ShortInt;
    { without styles: the letters for all that is shown }
    Skeleton: string[63];
    Cycle: TCycle;
    Components: TDateComponents;
    { it was made for one ZonedDateTime }
    HasOwnZone: Boolean;
  end;

  { a point in time, and what of it can be written }
  TDateRecord = record
    Kind: TPatternKind;
    Time: Double;
    { it has no zone, so its time is written as if it were UTC }
    IsPlain: Boolean;
  end;

  { False if V is no object of Temporal. Kind is meant for objects that can be written. Calendar is as in kCalendarTypes
    of icu.calendar, or '' if any is good. Checks nothing }
  TTemporalReader = function(V: TTagged; out R: TDateRecord; out Calendar: ShortString; out CanBeWritten: Boolean):
    Boolean;

var
  TemporalReader: TTemporalReader;

{ Zone is a string with the zone of the object that is to be written, or undefined }
procedure InitDateTimeFormat(Locales, Options: TTagged; Required, Defaults: TDateParts; OwnZone: TTagged;
  Service: PAnsiChar; out D: TDateTimeFormatData);

function DateTimeFormatConstructor(const A: TArguments): TTagged;
function DateTimeFormatResolvedOptions(const A: TArguments): TTagged;
{ the function that the property format gives: its receiver is the format }
function DateTimeFormatFormat(const A: TArguments): TTagged;
function DateTimeFormatFormatToParts(const A: TArguments): TTagged;
function DateTimeFormatFormatRange(const A: TArguments): TTagged;
function DateTimeFormatFormatRangeToParts(const A: TArguments): TTagged;

{ --- for Date and Temporal --- }

{ Time is of a Date. Required and Defaults are what the method is for }
function DateToLocaleText(Time: Double; Locales, Options: TTagged; Required, Defaults: TDateParts; Service: PAnsiChar):
  TTagged;
{ V is an object of Temporal }
function TemporalToLocaleText(V, Locales, Options: TTagged; Required, Defaults: TDateParts; Service: PAnsiChar):
  TTagged;
{ for a ZonedDateTime: Zone is the string with its zone, and Calendar as TTemporalReader gives it }
function ZonedToLocaleText(Time: Double; Zone: TTagged; const Calendar: ShortString; Locales, Options: TTagged;
  Service: PAnsiChar): TTagged;

implementation

uses
  icu.calendar, icu.calendar_fields, icu.dtitvfmt, icu.dtptngen, icu.number_format, icu.smpdtfmt, icu.timezone,
  icu.uloc, icu.uresbund, v8.contexts, v8.conversions, v8.date, v8.isolate, v8.js_number_format, v8.js_objects,
  v8.message_template, v8.object_, v8.option_utils, v8.roots, v8.string_;

type
  TLetterText = string[5];

const
  kService = 'Intl.DateTimeFormat';
  kCycleNames: array[TCycle] of PAnsiChar = ('', 'h11', 'h12', 'h23', 'h24');
  kStyleNames: array[0..3] of PAnsiChar = ('full', 'long', 'medium', 'short');
  kComponentNames: array[TDateComponent] of PAnsiChar = ('weekday', 'era', 'year', 'month', 'day', 'dayPeriod', 'hour',
    'minute', 'second', 'fractionalSecondDigits', 'timeZoneName');

  { the values of the options }
  kTextWidths: array[0..2] of PAnsiChar = ('narrow', 'long', 'short');
  kDigitWidths: array[0..1] of PAnsiChar = ('2-digit', 'numeric');
  kMonthWidths: array[0..4] of PAnsiChar = ('narrow', 'long', 'short', '2-digit', 'numeric');
  kZoneWidths: array[0..5] of PAnsiChar = ('long', 'short', 'longOffset', 'shortOffset', 'longGeneric',
    'shortGeneric');
  { and the letters for them }
  kWeekdayLetters: array[0..2] of TLetterText = ('EEEEE', 'EEEE', 'EEE');
  kEraLetters: array[0..2] of TLetterText = ('GGGGG', 'GGGG', 'GGG');
  kMonthLetters: array[0..4] of TLetterText = ('MMMMM', 'MMMM', 'MMM', 'MM', 'M');
  kPeriodLetters: array[0..2] of TLetterText = ('BBBBB', 'BBBB', 'B');
  kZoneLetters: array[0..5] of TLetterText = ('zzzz', 'z', 'OOOO', 'O', 'vvvv', 'v');

  { what the options give that are not there. -1 would be for those that have to be there }
  kAbsent = -2;

  kCycleLetters: array[TCycle] of AnsiChar = ('j', 'K', 'h', 'H', 'k');

{ --- hours --- }

{ how the first hour in a pattern is counted }
function CycleOfPattern(const Pattern: UnicodeString): TCycle;
var
  Items: TPatternItems;
  I: LongInt;
begin
  Items := ParsePattern(Pattern);
  for I := 0 to High(Items) do
    case Items[I].Letter of
      'K':
        Exit(TCycle.kH11);
      'h':
        Exit(TCycle.kH12);
      'H':
        Exit(TCycle.kH23);
      'k':
        Exit(TCycle.kH24);
    end;
  Result := TCycle.kNone;
end;

{ ReplaceHourCycleInPattern }
function WithCycle(const Pattern: UnicodeString; Cycle: TCycle): UnicodeString;
var
  I: LongInt;
  InQuotes: Boolean;
  Last: UnicodeChar;
begin
  if Cycle = TCycle.kNone then
    Exit(Pattern);
  Result := '';
  InQuotes := False;
  Last := #0;
  for I := 1 to Length(Pattern) do
  begin
    if Pattern[I] = '''' then
      InQuotes := not InQuotes;
    if not InQuotes and ((Pattern[I] = 'H') or (Pattern[I] = 'h') or (Pattern[I] = 'K') or (Pattern[I] = 'k')) then
    begin
      { the day may stand right before the hour in some patterns }
      if Last = 'd' then
        Result := Result + ' ';
      Result := Result + UnicodeChar(kCycleLetters[Cycle]);
    end
    else
      Result := Result + Pattern[I];
    Last := Pattern[I];
  end;
end;

{ ReplaceSkeleton: other hours, and nothing for the part of the day }
function SkeletonWithCycle(const Skeleton: UnicodeString; Cycle: TCycle): UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  for I := 1 to Length(Skeleton) do
    case AnsiChar(Ord(Skeleton[I])) of
      'a', 'b', 'B':
        ; { left out }
      'h', 'H', 'K', 'k':
        Result := Result + UnicodeChar(kCycleLetters[Cycle]);
    else
      Result := Result + Skeleton[I];
    end;
end;

{ --- what is shown of the objects of Temporal --- }

type
  TLetters = set of AnsiChar;

const
  kDateLetters = ['E', 'c', 'G', 'y', 'M', 'L', 'd'];
  kTimeLetters = ['h', 'H', 'k', 'K', 'j', 'm', 's', 'B', 'b', 'a', 'S'];

{ the letter that may stand for it as well }
function SimilarLetter(C: AnsiChar): AnsiChar;
begin
  case C of
    'L':
      Result := 'M';
    'h', 'H', 'k', 'K':
      Result := 'j';
    'O', 'v':
      Result := 'z';
  else
    Result := #0;
  end;
end;

function OnlyLetters(const Skeleton: RawByteString; Allowed: TLetters): RawByteString;
var
  I: LongInt;
begin
  Result := '';
  for I := 1 to Length(Skeleton) do
    if Skeleton[I] in Allowed then
      Result := Result + Skeleton[I];
end;

{ GetDateTimeFormat of the standard: of what was asked for, that which the object has. If it has nothing of it, there is
  no text at all, and if nothing was asked for, it has its usual parts }
function SkeletonOfParts(const Asked: RawByteString; Components: TDateComponents; Required, Defaults: TLetters;
  InheritsAll, KeepsEra, KeepsHours, AddsZone: Boolean): RawByteString;
var
  I, At: LongInt;
  C, Last: AnsiChar;
  NeedsDefaults: Boolean;
begin
  Result := '';
  if InheritsAll then
    Result := Asked
  else
  begin
    if KeepsEra then
      Result := OnlyLetters(Asked, ['G']);
    if KeepsHours then
      Result := Result + OnlyLetters(Asked, ['h', 'H', 'k', 'K']);
  end;
  NeedsDefaults := True;
  Last := #0;
  for I := 1 to Length(Asked) do
  begin
    C := Asked[I];
    if C in Required then
    begin
      Exclude(Defaults, C);
      Exclude(Defaults, SimilarLetter(C));
      if C <> Last then
        repeat
          At := Pos(C, Result);
          if At > 0 then
            System.Delete(Result, At, 1);
        until At = 0;
      Result := Result + C;
      NeedsDefaults := False;
    end;
    Last := C;
  end;
  if not NeedsDefaults then
    Exit;
  if not InheritsAll and (Components - [TDateComponent.kEra, TDateComponent.kTimeZoneName] <> []) then
    Exit('');
  for C := 'A' to 'z' do
    if C in Defaults then
      Result := Result + C;
  if AddsZone and (OnlyLetters(Result, ['z', 'O', 'v']) = '') then
    Result := Result + 'z';
end;

{ GetSkeletonForPatternKind. Whole is the skeleton for a Date }
function SkeletonForKind(const Whole: RawByteString; const D: TDateTimeFormatData; Kind: TPatternKind): RawByteString;
const
  kLetters: array[TDateComponent] of TLetters = (['E', 'c'], ['G'], ['y'], ['M', 'L'], ['d'], ['B', 'b'],
    ['H', 'h', 'K', 'k'], ['m'], ['s'], ['S'], ['z', 'O', 'v']);
var
  Asked: RawByteString;
  Allowed: TLetters;
  Component: TDateComponent;
begin
  if Kind = TPatternKind.kDate then
    Exit(Whole);
  if (D.DateStyle >= 0) or (D.TimeStyle >= 0) then
  begin
    case Kind of
      TPatternKind.kPlainDate:
        Allowed := kDateLetters;
      TPatternKind.kPlainYearMonth:
        Allowed := ['G', 'y', 'M', 'L'];
      TPatternKind.kPlainMonthDay:
        Allowed := ['M', 'L', 'd'];
      TPatternKind.kPlainTime:
        Allowed := kTimeLetters;
      TPatternKind.kPlainDateTime:
        Allowed := kDateLetters + kTimeLetters;
    else
      Exit(Whole);
    end;
    Exit(OnlyLetters(Whole, Allowed));
  end;
  Allowed := [];
  for Component in D.Components do
    Allowed := Allowed + kLetters[Component];
  Asked := OnlyLetters(Whole, Allowed);
  case Kind of
    TPatternKind.kPlainDate:
      Result := SkeletonOfParts(Asked, D.Components, kDateLetters, ['y', 'M', 'd'], False, True, False, False);
    TPatternKind.kPlainYearMonth:
      Result := SkeletonOfParts(Asked, D.Components, ['G', 'y', 'M', 'L'], ['y', 'M'], False, True, False, False);
    TPatternKind.kPlainMonthDay:
      Result := SkeletonOfParts(Asked, D.Components, ['M', 'L', 'd'], ['M', 'd'], False, False, False, False);
    TPatternKind.kPlainTime:
      Result := SkeletonOfParts(Asked, D.Components, kTimeLetters, ['j', 'm', 's'], False, False, True, False);
    TPatternKind.kPlainDateTime:
      Result := SkeletonOfParts(Asked, D.Components, kDateLetters + kTimeLetters, ['y', 'M', 'd', 'j', 'm', 's'], False,
        True, True, False);
  else
    Result := SkeletonOfParts(Asked, D.Components, kDateLetters + kTimeLetters, ['y', 'M', 'd', 'j', 'm', 's'], True,
      True, True, D.HasOwnZone);
  end;
end;

{ --- formatters. They are made when they are needed, and the last ones stay --- }

type
  TFormatterEntry = record
    Data: TDateTimeFormatData;
    Kind: TPatternKind;
    { nil if an object of this kind has nothing that was asked for }
    Formatter: TDateFormatter;
    { for two dates. Made even later }
    Interval: TDateIntervalFormatter;
    { when it was last needed, or 0 if there is none here }
    Used: QWord;
  end;
  PFormatterEntry = ^TFormatterEntry;

var
  Formatters: array[0..23] of TFormatterEntry;
  Clock: QWord;

function ZoneOf(const D: TDateTimeFormatData): TClockZone;
begin
  Result.Zone := D.Zone;
  Result.Offset := D.Offset;
end;

{ for skeletons and the usual patterns that have to be changed }
function BestPattern(const L: TLocale; const Skeleton: UnicodeString; KeepsHours: Boolean): UnicodeString;
var
  Generator: TDateTimePatternGenerator;
begin
  Generator := TDateTimePatternGenerator.Create(L);
  Result := Generator.BestPattern(Skeleton, KeepsHours);
  Generator.Free;
end;

{ DateTimeStylePattern and CreateICUDateFormat }
function NewFormatter(const D: TDateTimeFormatData; const L: TLocale): TDateFormatter;
var
  Pattern: UnicodeString;
begin
  if (D.DateStyle < 0) and (D.TimeStyle < 0) then
    Exit(TDateFormatter.Create(L, WithCycle(BestPattern(L, UnicodeString(D.Skeleton), True), D.Cycle)));
  Result := TDateFormatter.CreateStyled(L, D.DateStyle, D.TimeStyle);
  if (D.TimeStyle < 0) or (CycleOfPattern(Result.Pattern) = D.Cycle) then
    Exit;
  { somebody wants other hours than those that are usual }
  Pattern := BestPattern(L, SkeletonWithCycle(SkeletonOf(Result.Pattern), D.Cycle), True);
  Result.Free;
  Result := TDateFormatter.Create(L, WithCycle(Pattern, D.Cycle));
end;

function EntryFor(const D: TDateTimeFormatData; Kind: TPatternKind): PFormatterEntry;
var
  I, Oldest: LongInt;
  L: TLocale;
  Skeleton: RawByteString;
  Formatter: TDateFormatter;
begin
  Inc(Clock);
  Oldest := 0;
  for I := 0 to High(Formatters) do
  begin
    Result := @Formatters[I];
    { all bytes that are not used are 0, so they can be compared like this }
    if (Result.Used > 0) and (Result.Kind = Kind) and (CompareByte(Result.Data, D, SizeOf(D)) = 0) then
    begin
      Result.Used := Clock;
      Exit;
    end;
    if Result.Used < Formatters[Oldest].Used then
      Oldest := I;
  end;
  ParseLocale(D.FormatLocale, L);
  Formatter := NewFormatter(D, L);
  if Kind <> TPatternKind.kDate then
  begin
    Skeleton := SkeletonForKind(AsciiText(SkeletonOf(Formatter.Pattern)), D, Kind);
    Formatter.Free;
    Formatter := nil;
    if Skeleton <> '' then
      Formatter := TDateFormatter.Create(L, BestPattern(L, UnicodeString(Skeleton), False), True);
  end;
  Result := @Formatters[Oldest];
  Result.Formatter.Free;
  Result.Interval.Free;
  Result.Interval := nil;
  Result.Formatter := Formatter;
  Result.Data := D;
  Result.Kind := Kind;
  Result.Used := Clock;
  if Formatter <> nil then
    Formatter.Zone := ZoneOf(D);
end;

{ LazyCreateDateIntervalFormat }
procedure NeedInterval(E: PFormatterEntry);
var
  L: TLocale;
  Whole: PFormatterEntry;
  Skeleton: RawByteString;
begin
  if E.Interval <> nil then
    Exit;
  ParseLocale(E.Data.FormatLocale, L);
  if E.Data.Cycle <> TCycle.kNone then
    L.SetKeyword('hc', kCycleNames[E.Data.Cycle]);
  Whole := E;
  if E.Kind <> TPatternKind.kDate then
    { of all these there are many more than two, so E stays where it is }
    Whole := EntryFor(E.Data, TPatternKind.kDate);
  Skeleton := SkeletonForKind(AsciiText(SkeletonOf(Whole.Formatter.Pattern)), E.Data, E.Kind);
  E.Interval := TDateIntervalFormatter.Create(L, UnicodeString(Skeleton), ZoneOf(E.Data));
end;

{ narrow spaces, which many pages do not expect, become usual ones }
procedure ReplaceSpaces(var Text: UnicodeString);
var
  I: LongInt;
begin
  for I := 1 to Length(Text) do
    if (Text[I] = #$202F) or (Text[I] = #$2009) then
      Text[I] := ' ';
end;

{ a time that is plain is written as if its zone were UTC }
function ZoneFor(const D: TDateTimeFormatData; IsPlain: Boolean): TClockZone;
begin
  Result := ZoneOf(D);
  if IsPlain then
  begin
    Result.Zone := kNoZone;
    Result.Offset := 0;
  end;
end;

{ False if there is nothing to write }
function WriteDate(const D: TDateTimeFormatData; const R: TDateRecord; out Text: TWrittenDate): Boolean;
var
  E: PFormatterEntry;
begin
  E := EntryFor(D, R.Kind);
  Result := E.Formatter <> nil;
  if not Result then
    Exit;
  E.Formatter.Zone := ZoneFor(D, R.IsPlain);
  Text := E.Formatter.Format(Trunc(R.Time));
  ReplaceSpaces(Text.Text);
end;

{ of two dates. If they look the same, it is one date }
function WriteDates(const D: TDateTimeFormatData; const R1, R2: TDateRecord; out Text: TWrittenDate): Boolean;
var
  E: PFormatterEntry;
begin
  E := EntryFor(D, R1.Kind);
  if E.Formatter = nil then
    Exit(False);
  NeedInterval(E);
  Text := E.Interval.Format(Trunc(R1.Time), Trunc(R2.Time), ZoneFor(D, R1.IsPlain));
  ReplaceSpaces(Text.Text);
  if Text.IsRange then
    Exit(True);
  Result := WriteDate(D, R1, Text);
end;

{ what scripts get. undefined if there is nothing to write }
function DateString(const D: TDateTimeFormatData; const R: TDateRecord): TTagged;
var
  Text: TWrittenDate;
begin
  if not WriteDate(D, R, Text) then
    Exit(UndefinedValue);
  Result := StringFromUnicode(Text.Text);
end;

function PartsArray(const Text: TWrittenDate; HasSource: Boolean): TTagged;
const
  kSources: array[TSource] of PAnsiChar = ('shared', 'startRange', 'endRange');
var
  Parts: TParts;
  I: LongInt;
  Part: TTagged;
begin
  Parts := Text.Parts;
  Result := NewParts(Length(Parts));
  for I := 0 to High(Parts) do
  begin
    Part := NewPart(NameOfField(Parts[I].Field), Parts[I].Text);
    if HasSource then
      AddText(Part, 'source', kSources[Parts[I].Source]);
    SetPart(Result, I, Part);
  end;
end;

function DateArray(const D: TDateTimeFormatData; const R: TDateRecord): TTagged;
var
  Text: TWrittenDate;
begin
  if not WriteDate(D, R, Text) then
    Exit(UndefinedValue);
  Result := PartsArray(Text, False);
end;

function RangeOf(const D: TDateTimeFormatData; const R1, R2: TDateRecord; NeedsParts: Boolean): TTagged;
var
  Text: TWrittenDate;
begin
  if not WriteDates(D, R1, R2, Text) then
    Exit(UndefinedValue);
  if NeedsParts then
    Result := PartsArray(Text, True)
  else
    Result := StringFromUnicode(Text.Text);
end;

{ --- time zones --- }

{ GetOffsetTimeZone: +01, +0100 or +01:00. False if it is something else }
function ReadOffset(V: TTagged; out Offset: LongInt): Boolean;
var
  C: TChars;
  Sign, At: LongInt;
  Digits: array[0..3] of LongInt;
  I, Count: LongInt;
begin
  Result := False;
  Offset := 0;
  C := Chars(V);
  if (C.Length < 3) or (C.Length > 6) then
    Exit;
  case CharAt(C, 0) of
    Ord('+'):
      Sign := 1;
    Ord('-'), $2212:
      Sign := -1;
  else
    Exit;
  end;
  Count := 0;
  At := 1;
  while At < C.Length do
  begin
    if (At = 3) and (CharAt(C, At) = Ord(':')) and (C.Length = 6) then
    begin
      Inc(At);
      Continue;
    end;
    if (Count = 4) or (CharAt(C, At) < Ord('0')) or (CharAt(C, At) > Ord('9')) then
      Exit;
    Digits[Count] := CharAt(C, At) - Ord('0');
    Inc(Count);
    Inc(At);
  end;
  if Count = 2 then
  begin
    Digits[2] := 0;
    Digits[3] := 0;
  end
  else if Count <> 4 then
    Exit;
  I := Digits[0] * 10 + Digits[1];
  if (I > 23) or (Digits[2] > 5) then
    Exit;
  Offset := Sign * (I * 60 + Digits[2] * 10 + Digits[3]) * 60000;
  Result := True;
end;

{ CanonicalizeTimeZoneID, which says which names are allowed, in small or in capital letters }
function ReadZoneName(V: TTagged; out Zone: LongInt): Boolean;
var
  Name, Upper: RawByteString;
begin
  Name := ToUtf8(V);
  Upper := UpperAscii(Name);
  { Greenwich has the same clocks as UTC }
  if (Upper = 'GMT') or (Upper = 'ETC/UTC') or (Upper = 'ETC/GMT') or (Upper = 'ETC/UCT') or (Upper = 'GMT0') or
    (Upper = 'GMT+0') or (Upper = 'GMT-0') then
    Name := 'UTC'
  else if Upper = 'ETC/UNKNOWN' then
    Exit(False);
  Zone := FindTimeZone(PAnsiChar(Name), True);
  Result := (Zone <> kNoZone) and (Pos(#0, Name) = 0);
end;

{ CreateTimeZone. Throws. Shown is what the message says }
procedure ReadZone(V, Shown: TTagged; var D: TDateTimeFormatData);
begin
  D.Zone := kNoZone;
  if ReadOffset(V, D.Offset) then
  begin
    { this one has names }
    if D.Offset = 0 then
      D.Zone := FindTimeZone('GMT', False);
    Exit;
  end;
  if not ReadZoneName(V, D.Zone) then
    ThrowRangeError(TMessageTemplate.kInvalidTimeZone, Shown);
end;

{ TimeZoneId: what resolvedOptions says }
function ZoneIdOf(const D: TDateTimeFormatData): ShortString;
var
  Minutes: LongInt;
begin
  if D.Zone = kNoZone then
  begin
    Minutes := Abs(D.Offset) div 60000;
    Result := '+00:00';
    if D.Offset < 0 then
      Result[1] := '-';
    Result[2] := AnsiChar(48 + Minutes div 600);
    Result[3] := AnsiChar(48 + Minutes div 60 mod 10);
    Result[5] := AnsiChar(48 + Minutes mod 60 div 10);
    Result[6] := AnsiChar(48 + Minutes mod 10);
    Exit;
  end;
  Result := TimeZoneName(D.Zone);
  if Result = 'GMT' then
    Exit('+00:00');
  Result := CanonicalTimeZone(Result);
  if (Result = 'Etc/UTC') or (Result = 'Etc/GMT') then
    Result := 'UTC';
end;

{ --- the constructor --- }

{ sets the languages of D, once the calendar and the digits are known. Usual is how hours are counted there }
procedure ChooseLocale(var R: TResolvedLocale; const Calendar, Numbers: TIntlWord; var D: TDateTimeFormatData;
  out Usual: TCycle);
var
  L: TLocale;
  Generator: TDateTimePatternGenerator;
begin
  ParseLocale(R.Locale, L);
  { a keyword that says something else than an option is not shown }
  if (Calendar <> '') and (R.Values[TIntlKey.kCalendar] <> '') and (R.Values[TIntlKey.kCalendar] <> Calendar) then
    DropKeyword(R, TIntlKey.kCalendar);
  if (Numbers <> '') and (R.Values[TIntlKey.kNumbers] <> '') and (R.Values[TIntlKey.kNumbers] <> Numbers) then
    DropKeyword(R, TIntlKey.kNumbers);
  if Calendar <> '' then
    L.SetKeyword('ca', Calendar);
  if Numbers <> '' then
    L.SetKeyword('nu', Numbers);
  D.FormatLocale := L.Tag;
  Generator := TDateTimePatternGenerator.Create(L);
  case Generator.UsualHour of
    'K':
      Usual := TCycle.kH11;
    'h':
      Usual := TCycle.kH12;
    'k':
      Usual := TCycle.kH24;
  else
    Usual := TCycle.kH23;
  end;
  Generator.Free;
end;

function CycleOfWord(const Word_: TIntlWord): TCycle;
var
  Cycle: TCycle;
begin
  Result := TCycle.kNone;
  for Cycle := TCycle.kH11 to TCycle.kH24 do
    if Word_ = kCycleNames[Cycle] then
      Result := Cycle;
end;

{ hour12: true or false }
function CycleFor(Is12Hours: Boolean; Usual: TCycle; const R: TResolvedLocale): TCycle;
begin
  if Is12Hours then
  begin
    if Usual in [TCycle.kH11, TCycle.kH12] then
      Result := Usual
    else if (Length(R.DataName) > 2) and (System.Copy(R.DataName, Length(R.DataName) - 2, 3) = '_JP') then
      Result := TCycle.kH11
    else
      Result := TCycle.kH12;
  end
  else if Usual in [TCycle.kH23, TCycle.kH24] then
    Result := Usual
  else
    Result := TCycle.kH23;
end;

{ CreateDateTimeFormat }
procedure InitDateTimeFormat(Locales, Options: TTagged; Required, Defaults: TDateParts; OwnZone: TTagged;
  Service: PAnsiChar; out D: TDateTimeFormatData);
var
  Requested, V: TTagged;
  Calendar, Numbers: TIntlWord;
  Is12Hours, I: LongInt;
  Asked, Cycle, Usual: TCycle;
  R: TResolvedLocale;

  { which of these values the option has. Adds its letters to the skeleton }
  procedure ReadComponent(Component: TDateComponent; const Values: array of PAnsiChar; const Letters: array of
    TLetterText);
  var
    I: LongInt;
  begin
    I := GetStringOption(Options, kComponentNames[Component], Service, Values, kAbsent);
    if I < 0 then
      Exit;
    D.Skeleton := D.Skeleton + Letters[I];
    Include(D.Components, Component);
  end;

  { the same if it is a number with one or two digits }
  procedure ReadDigits(Component: TDateComponent; Letter: AnsiChar);
  var
    I: LongInt;
  begin
    I := GetStringOption(Options, kComponentNames[Component], Service, kDigitWidths, kAbsent);
    if I < 0 then
      Exit;
    if I = 0 then
      D.Skeleton := D.Skeleton + Letter;
    D.Skeleton := D.Skeleton + Letter;
    Include(D.Components, Component);
  end;

  procedure ReadFraction;
  var
    I: LongInt;
  begin
    for I := 1 to GetNumberOption(Options, kComponentNames[TDateComponent.kFractionalSecond], 1, 3, 0) do
    begin
      D.Skeleton := D.Skeleton + 'S';
      Include(D.Components, TDateComponent.kFractionalSecond);
    end;
  end;

  procedure AddDefaults;
  var
    Wanted: TDateComponents;
  begin
    Wanted := [];
    if Required <> TDateParts.kTime then
      Wanted := [TDateComponent.kWeekday, TDateComponent.kYear, TDateComponent.kMonth, TDateComponent.kDay];
    if Required <> TDateParts.kDate then
      Wanted := Wanted + [TDateComponent.kDayPeriod, TDateComponent.kHour, TDateComponent.kMinute,
        TDateComponent.kSecond, TDateComponent.kFractionalSecond];
    if Wanted * D.Components <> [] then
      Exit;
    if Defaults <> TDateParts.kTime then
      D.Skeleton := D.Skeleton + 'yMd';
    if Defaults <> TDateParts.kDate then
      D.Skeleton := D.Skeleton + kCycleLetters[Cycle] + 'ms';
  end;

  procedure FailStyle(const Name: PAnsiChar);
  begin
    ThrowTypeError(TMessageTemplate.kInvalid, AsciiString('option'), AsciiString(Name));
  end;

begin
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(Locales);
  Options := CoerceOptionsToObject(Options, Service);
  ReadLocaleMatcher(Options, Service);
  GetWordOption(Options, 'calendar', Calendar);
  GetWordOption(Options, 'numberingSystem', Numbers);
  Is12Hours := GetBoolOption(Options, 'hour12');
  I := GetStringOption(Options, 'hourCycle', Service, ['h11', 'h12', 'h23', 'h24'], kAbsent);
  Asked := TCycle.kNone;
  if I >= 0 then
    Asked := TCycle(I + 1);
  ResolveLocale(Requested, TLocaleData.kCalendar, [TIntlKey.kNumbers, TIntlKey.kCalendar, TIntlKey.kHourCycle], R);
  { a name of before, such as islamicc, counts as the one of today }
  Calendar := CanonicalWord('ca', Calendar);
  Numbers := CanonicalWord('nu', Numbers);
  if not IsKnownCalendar(Calendar) then
    Calendar := '';
  if not IsKnownNumbers(Numbers) then
    Numbers := '';
  ChooseLocale(R, Calendar, Numbers, D, Usual);
  if Is12Hours >= 0 then
    Cycle := CycleFor(Is12Hours = 1, Usual, R)
  else if Asked <> TCycle.kNone then
    Cycle := Asked
  else if R.Values[TIntlKey.kHourCycle] <> '' then
    Cycle := CycleOfWord(R.Values[TIntlKey.kHourCycle])
  else
    Cycle := Usual;

  V := GetOption(Options, 'timeZone');
  if V <> UndefinedValue then
  begin
    { an object that has a zone keeps it }
    if OwnZone <> UndefinedValue then
      ThrowTypeError(TMessageTemplate.kInvalidTimeZone, OwnZone);
    ReadZone(v8.object_.ToString(V), V, D);
  end
  else if OwnZone <> UndefinedValue then
    ReadZone(OwnZone, OwnZone, D)
  else
  begin
    D.Zone := LocalZone;
    if D.Zone = kNoZone then
      D.Zone := FindTimeZone('UTC', False);
  end;
  D.HasOwnZone := OwnZone <> UndefinedValue;

  ReadComponent(TDateComponent.kWeekday, kTextWidths, kWeekdayLetters);
  ReadComponent(TDateComponent.kEra, kTextWidths, kEraLetters);
  ReadDigits(TDateComponent.kYear, 'y');
  ReadComponent(TDateComponent.kMonth, kMonthWidths, kMonthLetters);
  ReadDigits(TDateComponent.kDay, 'd');
  ReadComponent(TDateComponent.kDayPeriod, kTextWidths, kPeriodLetters);
  ReadDigits(TDateComponent.kHour, kCycleLetters[Cycle]);
  ReadDigits(TDateComponent.kMinute, 'm');
  ReadDigits(TDateComponent.kSecond, 's');
  ReadFraction;
  ReadComponent(TDateComponent.kTimeZoneName, kZoneWidths, kZoneLetters);
  { about which nothing is done }
  GetStringOption(Options, 'formatMatcher', Service, ['best fit', 'basic'], 0);
  D.DateStyle := GetStringOption(Options, 'dateStyle', Service, kStyleNames, kAbsent);
  D.TimeStyle := GetStringOption(Options, 'timeStyle', Service, kStyleNames, kAbsent);
  if (D.DateStyle >= 0) or (D.TimeStyle >= 0) then
  begin
    if D.Components <> [] then
      FailStyle('option');
    if (Required = TDateParts.kDate) and (D.TimeStyle >= 0) then
      FailStyle('timeStyle');
    if (Required = TDateParts.kTime) and (D.DateStyle >= 0) then
      FailStyle('dateStyle');
    if D.TimeStyle >= 0 then
      D.Cycle := Cycle;
  end
  else
  begin
    AddDefaults;
    if TDateComponent.kHour in D.Components then
      D.Cycle := Cycle;
  end;
  if ((Is12Hours >= 0) or (Asked <> TCycle.kNone)) and (R.Values[TIntlKey.kHourCycle] <> '') and
    (CycleOfWord(R.Values[TIntlKey.kHourCycle]) <> D.Cycle) then
    DropKeyword(R, TIntlKey.kHourCycle);
  SetHeader(D.Header, TIntlKind.kDateTimeFormat, R);
end;

function DateTimeFormatConstructor(const A: TArguments): TTagged;
var
  Map: TTagged;
  D: TDateTimeFormatData;
begin
  Map := MapForNew(A, kService, False);
  InitDateTimeFormat(A[0], A[1], TDateParts.kAny, TDateParts.kDate, UndefinedValue, kService, D);
  Result := WrapIntl(A, TIntlKind.kDateTimeFormat, kService, NewIntlObject(Map, D, SizeOf(D)));
end;

{ --- resolvedOptions --- }

{ the calendar as tags name it, and the numbering system }
procedure DescribeLocale(const D: TDateTimeFormatData; out Calendar, Numbers: ShortString);
var
  L: TLocale;
begin
  ParseLocale(D.FormatLocale, L);
  Calendar := CalendarOf(L);
  if Calendar = 'gregorian' then
    Calendar := 'gregory'
  else if Calendar = 'ethiopic-amete-alem' then
    Calendar := 'ethioaa';
  Numbers := NumbersOf(L);
end;

{ what is shown in the end can be something else than was asked for, so it is read back from the pattern }
procedure AddComponents(V: TTagged; const D: TDateTimeFormatData);
var
  Pattern: UnicodeString;
  Component: TDateComponent;

  function Has(const Letters: ShortString): Boolean;
  begin
    Result := Pos(UnicodeString(Letters), Pattern) > 0;
  end;

  { adds the first of these that is there. Letters can be of two kinds }
  procedure Find(const Values: array of PAnsiChar; const Letters: array of TLetterText; Other, Usual: AnsiChar);
  var
    I, J: LongInt;
    Text: ShortString;
    IsOther: Boolean;
  begin
    for IsOther := False to Other <> #0 do
      for I := 0 to High(Letters) do
      begin
        Text := Letters[I];
        if IsOther then
          for J := 1 to Length(Text) do
            if Text[J] = Usual then
              Text[J] := Other;
        if Has(Text) then
        begin
          AddText(V, kComponentNames[Component], Values[I]);
          Exit;
        end;
      end;
  end;

  procedure FindDigits(const Letters: ShortString);
  var
    I: LongInt;
  begin
    for I := 1 to Length(Letters) do
      if Has(Letters[I]) then
      begin
        AddText(V, kComponentNames[Component], kDigitWidths[Ord(not Has(Letters[I] + Letters[I]))]);
        Exit;
      end;
  end;

  procedure FindPeriod;
  const
    kLetters: array[0..5] of TLetterText = ('BBBBB', 'bbbbb', 'BBBB', 'bbbb', 'B', 'b');
  var
    I: LongInt;
  begin
    for I := 0 to 5 do
      if Has(kLetters[I]) then
      begin
        AddText(V, kComponentNames[Component], kTextWidths[I div 2]);
        Exit;
      end;
  end;

  procedure FindFraction;
  var
    I, Count: LongInt;
  begin
    Count := 0;
    for I := 1 to Length(Pattern) do
      if (Pattern[I] = 'S') and (Count < 3) then
        Inc(Count);
    if Count > 0 then
      AddValue(V, kComponentNames[Component], Count);
  end;

begin
  Pattern := EntryFor(D, TPatternKind.kDate).Formatter.Pattern;
  for Component := Low(TDateComponent) to High(TDateComponent) do
    case Component of
      TDateComponent.kWeekday:
        Find(kTextWidths, kWeekdayLetters, 'c', 'E');
      TDateComponent.kEra:
        Find(kTextWidths, kEraLetters, #0, #0);
      TDateComponent.kYear:
        FindDigits('y');
      TDateComponent.kMonth:
        Find(kMonthWidths, kMonthLetters, 'L', 'M');
      TDateComponent.kDay:
        FindDigits('d');
      TDateComponent.kDayPeriod:
        FindPeriod;
      TDateComponent.kHour:
        FindDigits('HhkK');
      TDateComponent.kMinute:
        FindDigits('m');
      TDateComponent.kSecond:
        FindDigits('s');
      TDateComponent.kFractionalSecond:
        FindFraction;
      TDateComponent.kTimeZoneName:
        Find(kZoneWidths, kZoneLetters, #0, #0);
    end;
end;

function DateTimeFormatResolvedOptions(const A: TArguments): TTagged;
var
  D: PDateTimeFormatData;
  Calendar, Numbers: ShortString;
begin
  D := IntlData(UnwrapIntl(A.Receiver, TIntlKind.kDateTimeFormat, 'Intl.DateTimeFormat.prototype.resolvedOptions'));
  Result := NewPlainObject;
  DescribeLocale(D^, Calendar, Numbers);
  AddText(Result, 'locale', D.Header.Locale);
  AddText(Result, 'calendar', Calendar);
  AddText(Result, 'numberingSystem', Numbers);
  AddText(Result, 'timeZone', ZoneIdOf(D^));
  if D.Cycle <> TCycle.kNone then
  begin
    AddText(Result, 'hourCycle', kCycleNames[D.Cycle]);
    if D.Cycle in [TCycle.kH11, TCycle.kH12] then
      AddValue(Result, 'hour12', TrueValue)
    else
      AddValue(Result, 'hour12', FalseValue);
  end;
  if (D.DateStyle < 0) and (D.TimeStyle < 0) then
    AddComponents(Result, D^);
  if D.DateStyle >= 0 then
    AddText(Result, 'dateStyle', kStyleNames[D.DateStyle]);
  if D.TimeStyle >= 0 then
    AddText(Result, 'timeStyle', kStyleNames[D.TimeStyle]);
end;

{ --- writing --- }

function IsTemporal(V: TTagged): Boolean;
var
  R: TDateRecord;
  Calendar: ShortString;
  CanBeWritten: Boolean;
begin
  Result := IsReceiver(V) and (@TemporalReader <> nil) and TemporalReader(V, R, Calendar, CanBeWritten);
end;

{ CalendarEquals. islamic stands for all that are Islamic }
function HasCalendar(const D: TDateTimeFormatData; const Calendar: ShortString): Boolean;
var
  L: TLocale;
  Mine: RawByteString;
begin
  ParseLocale(D.FormatLocale, L);
  Mine := CalendarOf(L);
  Result := (Mine = Calendar) or (Mine = 'islamic') and (System.Copy(Calendar, 1, 8) = 'islamic-');
end;

procedure FailTemporal(V: TTagged);
begin
  ThrowTypeError(TMessageTemplate.kInvalidArgumentForTemporal, V);
end;

{ HandleDateTimeValue: the time of a number, or of an object of Temporal. Throws }
procedure ReadDate(const D: TDateTimeFormatData; V: TTagged; out R: TDateRecord);
var
  Calendar: ShortString;
  CanBeWritten, HasDateStyle, HasTimeStyle: Boolean;
begin
  if not IsReceiver(V) or (@TemporalReader = nil) or not TemporalReader(V, R, Calendar, CanBeWritten) then
  begin
    R.Kind := TPatternKind.kDate;
    R.IsPlain := False;
    if V = UndefinedValue then
      R.Time := CurrentTime
    else
      R.Time := TimeClip(ToNumberValue(V));
    if IsNaN(R.Time) then
      ThrowRangeError(TMessageTemplate.kInvalidTimeValue);
    Exit;
  end;
  if not CanBeWritten then
    FailTemporal(V);
  if (Calendar <> '') and not HasCalendar(D, Calendar) then
    { the calendar of the standard is good for all dates, but a month of it is not one of another calendar }
    if (Calendar <> 'iso8601') or (R.Kind in [TPatternKind.kPlainYearMonth, TPatternKind.kPlainMonthDay]) then
      ThrowRangeError(TMessageTemplate.kMismatchedCalendars);
  HasDateStyle := D.DateStyle >= 0;
  HasTimeStyle := D.TimeStyle >= 0;
  case R.Kind of
    TPatternKind.kPlainDate, TPatternKind.kPlainYearMonth, TPatternKind.kPlainMonthDay:
      if HasTimeStyle and not HasDateStyle then
        FailTemporal(V);
    TPatternKind.kPlainTime:
      if HasDateStyle and not HasTimeStyle then
        FailTemporal(V);
  end;
end;

function FormatValue(const D: TDateTimeFormatData; V: TTagged): TTagged;
var
  R: TDateRecord;
begin
  ReadDate(D, V, R);
  Result := DateString(D, R);
  if Result = UndefinedValue then
    FailTemporal(V);
end;

function DateTimeFormatFormat(const A: TArguments): TTagged;
begin
  Result := FormatValue(PDateTimeFormatData(IntlData(A.Receiver))^, A[0]);
end;

function DateTimeFormatFormatToParts(const A: TArguments): TTagged;
var
  D: PDateTimeFormatData;
  R: TDateRecord;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kDateTimeFormat, 'Intl.DateTimeFormat.prototype.formatToParts');
  ReadDate(D^, A[0], R);
  Result := DateArray(D^, R);
  if Result = UndefinedValue then
    FailTemporal(A[0]);
end;

{ FormatRangeCommonWithTemporalSupport }
function FormatRange(const A: TArguments; Method: PAnsiChar; NeedsParts: Boolean): TTagged;
var
  D: PDateTimeFormatData;
  V1, V2: TTagged;
  R1, R2: TDateRecord;
  Is1, Is2: Boolean;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kDateTimeFormat, Method);
  V1 := A[0];
  V2 := A[1];
  if (V1 = UndefinedValue) or (V2 = UndefinedValue) then
    ThrowTypeError(TMessageTemplate.kInvalidTimeValue);
  Is1 := IsTemporal(V1);
  Is2 := IsTemporal(V2);
  if not Is1 then
    V1 := ToNumber(V1);
  if not Is2 then
    V2 := ToNumber(V2);
  { both have to be of the same type }
  if (Is1 or Is2) and not (Is1 and Is2 and (TypeOf(V1) = TypeOf(V2))) then
    FailTemporal(V2);
  ReadDate(D^, V1, R1);
  ReadDate(D^, V2, R2);
  Result := RangeOf(D^, R1, R2, NeedsParts);
  if Result = UndefinedValue then
    FailTemporal(V1);
end;

function DateTimeFormatFormatRange(const A: TArguments): TTagged;
begin
  Result := FormatRange(A, 'Intl.DateTimeFormat.prototype.formatRange', False);
end;

function DateTimeFormatFormatRangeToParts(const A: TArguments): TTagged;
begin
  Result := FormatRange(A, 'Intl.DateTimeFormat.prototype.formatRangeToParts', True);
end;

{ --- for Date and Temporal --- }

function DateToLocaleText(Time: Double; Locales, Options: TTagged; Required, Defaults: TDateParts; Service: PAnsiChar):
  TTagged;
var
  D: TDateTimeFormatData;
  R: TDateRecord;
begin
  if IsNaN(Time) then
    Exit(AsciiString('Invalid Date'));
  InitDateTimeFormat(Locales, Options, Required, Defaults, UndefinedValue, Service, D);
  R.Kind := TPatternKind.kDate;
  R.Time := Time;
  R.IsPlain := False;
  Result := DateString(D, R);
end;

function TemporalToLocaleText(V, Locales, Options: TTagged; Required, Defaults: TDateParts; Service: PAnsiChar):
  TTagged;
var
  D: TDateTimeFormatData;
begin
  InitDateTimeFormat(Locales, Options, Required, Defaults, UndefinedValue, Service, D);
  Result := FormatValue(D, V);
end;

function ZonedToLocaleText(Time: Double; Zone: TTagged; const Calendar: ShortString; Locales, Options: TTagged;
  Service: PAnsiChar): TTagged;
var
  D: TDateTimeFormatData;
  R: TDateRecord;
begin
  InitDateTimeFormat(Locales, Options, TDateParts.kAny, TDateParts.kAny, Zone, Service, D);
  if (Calendar <> 'iso8601') and not HasCalendar(D, Calendar) then
    ThrowRangeError(TMessageTemplate.kMismatchedCalendars);
  R.Kind := TPatternKind.kInstant;
  R.Time := Time;
  R.IsPlain := False;
  Result := DateString(D, R);
end;

end.
