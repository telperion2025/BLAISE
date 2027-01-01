{ temporal_rs.calendar - what Temporal asks of a calendar. After temporal_rs 0.2.3's builtins/core/calendar.rs,
  calendar/fields.rs and calendar/types.rs. Copyright (c) the temporal_rs developers. Pascal version copyright (c) 2026
  Andrew Christison. MIT licence, see licences/temporal_rs.txt.
  Calendars other than ISO 8601's are in icu_calendar. }
unit temporal_rs.calendar;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}

interface

uses
  temporal_rs.options, temporal_rs.duration, temporal_rs.iso, icu_calendar;

type
  TCalendarFields = record
    HasYear, HasMonth, HasMonthCode, HasDay, HasEra, HasEraYear: Boolean;
    Year, Month, Day, EraYear: LongInt;
    MonthCode: TMonthCode;
    Era: TEraName;
    procedure Clear;
    function IsEmpty: Boolean;
    procedure SetYear(X: LongInt);
    procedure SetMonth(X: LongInt);
    procedure SetMonthCode(X: TMonthCode);
    procedure SetDay(X: LongInt);
    { of a date that is changed: what these fields do not say and what does not depend on them is as it was }
    function WithFallback(Calendar: TCalendarKind; const Date: TIsoDate; HasDays: Boolean): TCalendarFields;
  end;

{ These fail if there is no such date }
function DateFromFields(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow): TIsoDate;
{ the day it is in some year }
function MonthDayFromFields(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow): TIsoDate;
{ the first of the month }
function YearMonthFromFields(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow): TIsoDate;
function DateAdd(Calendar: TCalendarKind; const Date: TIsoDate; const Duration: TDateDuration; Overflow: TOverflow):
  TIsoDate;
function DateUntil(Calendar: TCalendarKind; const One, Two: TIsoDate; LargestUnit: TUnit): TDateDuration;
{ what the date is in this calendar }
function DateInCalendar(Calendar: TCalendarKind; const Date: TIsoDate): TCalendarDate;
{ 1 is Monday }
function DayOfWeek(const Date: TIsoDate): LongInt;
{ Only the ISO calendar numbers weeks }
procedure WeekOfYear(const Date: TIsoDate; out Week, Year: LongInt);

{ fails unless there is one that is called so, in lower or upper case }
function CalendarFromName(const Name: ShortString): TCalendarKind;
{ of three or four characters, as in M05 or M05L }
function MonthCodeFromText(const Text: ShortString): TMonthCode;

implementation

{ --- TCalendarFields --- }

procedure TCalendarFields.Clear;
begin
  FillChar(Self, SizeOf(Self), 0);
end;

function TCalendarFields.IsEmpty: Boolean;
begin
  Result := not (HasYear or HasMonth or HasMonthCode or HasDay or HasEra or HasEraYear);
end;

procedure TCalendarFields.SetYear(X: LongInt);
begin
  HasYear := True;
  Year := X;
end;

procedure TCalendarFields.SetMonth(X: LongInt);
begin
  HasMonth := True;
  Month := X;
end;

procedure TCalendarFields.SetMonthCode(X: TMonthCode);
begin
  HasMonthCode := True;
  MonthCode := X;
end;

procedure TCalendarFields.SetDay(X: LongInt);
begin
  HasDay := True;
  Day := X;
end;

function TCalendarFields.WithFallback(Calendar: TCalendarKind; const Date: TIsoDate; HasDays: Boolean):
  TCalendarFields;
var
  IgnoresMonth, IgnoresEra, IgnoresYear: Boolean;
  Old: TCalendarDate;
begin
  { a new month replaces the old one, whether it is a number or a name }
  IgnoresMonth := HasMonth or HasMonthCode;
  IgnoresYear := CalendarHasEras(Calendar) and (HasYear or HasEra or HasEraYear);
  { eras of Japan do not begin with a year }
  IgnoresEra := IgnoresYear or (Calendar = TCalendarKind.kJapanese) and (IgnoresMonth or HasDays and HasDay);
  Old := DateInCalendar(Calendar, Date);
  Result := Self;
  { the era and its year belong together }
  if not IgnoresEra and Old.HasEra then
  begin
    if not HasEra then
      Result.Era := Old.Era;
    if not HasEraYear then
      Result.EraYear := Old.EraYear;
    Result.HasEra := True;
    Result.HasEraYear := True;
  end;
  if not IgnoresYear and not HasYear then
    Result.SetYear(Old.Year);
  if not IgnoresMonth then
    { by its name, which stays the same if the year changes }
    Result.SetMonthCode(Old.MonthCode);
  if HasDays and not HasDay then
    Result.SetDay(Old.Day);
end;

{ --- the ISO calendar --- }

type
  TResolution = (kDate, kYearMonth, kMonthDay, kMonthDayWithYear);

function ResolveIsoFields(const Fields: TCalendarFields; Overflow: TOverflow; Resolution: TResolution): TIsoDate;
const
  { so far outside that nothing has to be calculated }
  kRoughYears = 300000;
begin
  if Resolution <> TResolution.kMonthDayWithYear then
    if Fields.HasYear and ((Fields.Year < -kRoughYears) or (Fields.Year >= kRoughYears)) or
      Fields.HasEraYear and ((Fields.EraYear < -kRoughYears) or (Fields.EraYear >= kRoughYears)) then
      FailRange(kDateOutOfRange);
  { a leap year, in which every day exists }
  Result.Year := 1972;
  { everything but a day of a month needs the year }
  if Resolution <> TResolution.kMonthDay then
  begin
    if not Fields.HasYear then
      Fail(TErrorKind.kType, 'Required year field is empty.');
    Result.Year := Fields.Year;
  end;
  { the first, where the day does not matter }
  Result.Day := 1;
  if Resolution <> TResolution.kYearMonth then
  begin
    if not Fields.HasDay then
      Fail(TErrorKind.kType, 'Required day field is empty.');
    Result.Day := Fields.Day;
  end;
  Result.Month := Fields.Month;
  { the name counts, and the number must agree with it }
  if Fields.HasMonthCode then
  begin
    if Fields.MonthCode.IsLeap or (Fields.MonthCode.Number < 1) or (Fields.MonthCode.Number > 12) then
      FailRange('MonthCode was not valid for the current calendar.');
    if Fields.HasMonth and (Fields.Month <> Fields.MonthCode.Number) then
      FailRange('Month does not match monthCode.');
    Result.Month := Fields.MonthCode.Number;
  end
  else if not Fields.HasMonth then
    Fail(TErrorKind.kType, 'Required month/monthCode field is empty.');
  { the nearest month there is, or an error }
  if (Result.Month < 1) or (Result.Month > 12) then
  begin
    if Overflow = TOverflow.kReject then
      FailRange('Month out of range.');
    if Result.Month > 12 then
      Result.Month := 12
    else
      Result.Month := 1;
  end;
  { the nearest day there is, or an error }
  if Overflow = TOverflow.kConstrain then
    Result.Day := ConstrainIsoDay(Result.Year, Result.Month, Result.Day)
  else if not Result.IsValid then
    FailRange('day value is not in a valid range.');
end;

{ --- other calendars --- }

procedure Check(Error: TCalendarError);
const
  kMessages: array[TCalendarError] of PAnsiChar = ('', 'Unknown era.', 'Day out of range', 'Month out of range',
    'Month code not in calendar.', 'Month code not in year.', 'Inconsistent year.', 'Inconsistent month/monthCode.',
    'Insufficient fields.', 'Overflow during addition.', 'Date error.');
begin
  { something is missing, which is an error of another kind }
  if Error = TCalendarError.kNotEnoughFields then
    Fail(TErrorKind.kType, kMessages[Error]);
  if Error <> TCalendarError.kNone then
    FailRange(kMessages[Error]);
end;

function ToDateFields(const Fields: TCalendarFields): TDateFields;
begin
  Result.HasEra := Fields.HasEra;
  Result.HasEraYear := Fields.HasEraYear;
  Result.HasYear := Fields.HasYear;
  Result.HasMonthCode := Fields.HasMonthCode;
  Result.HasMonth := Fields.HasMonth;
  Result.HasDay := Fields.HasDay;
  Result.Era := Fields.Era;
  Result.EraYear := Fields.EraYear;
  Result.Year := Fields.Year;
  Result.MonthCode := Fields.MonthCode;
  Result.Month := Fields.Month;
  Result.Day := Fields.Day;
end;

{ in days since 1970 }
function EpochDaysFromFields(Calendar: TCalendarKind; const Fields: TDateFields; Overflow: TOverflow;
  Missing: TMissingFields): Int64;
begin
  Check(CalendarDateFromFields(Calendar, Fields, Overflow = TOverflow.kReject, Missing, Result));
end;

function CheckedDate(Days: Int64): TIsoDate;
begin
  Result := TIsoDate.FromEpochDays(Days);
  Result.CheckWithinLimits;
end;

function DateFromFields(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow): TIsoDate;
begin
  { other calendars first find the day, whatever they call it }
  if Calendar <> TCalendarKind.kIso then
    Exit(CheckedDate(EpochDaysFromFields(Calendar, ToDateFields(Fields), Overflow, TMissingFields.kReject)));
  Result := ResolveIsoFields(Fields, Overflow, TResolution.kDate);
  Result.CheckWithinLimits;
end;

function MonthDayFromFields(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow): TIsoDate;
var
  Found: TDateFields;
  First, Last: TIsoDate;
  Date: TCalendarDate;
  HasYear: Boolean;
begin
  { an era with its year is as good as a year }
  HasYear := Fields.HasYear or Fields.HasEra and Fields.HasEraYear;
  if Calendar = TCalendarKind.kIso then
  begin
    if HasYear then
      Result := ResolveIsoFields(Fields, Overflow, TResolution.kMonthDayWithYear)
    else
      Result := ResolveIsoFields(Fields, Overflow, TResolution.kMonthDay);
    { whatever the year was: only the day and the month stay }
    Result.Year := 1972;
    Exit;
  end;
  { other calendars }
  Found := ToDateFields(Fields);
  if HasYear then
  begin
    { a year which is beyond the limits as a whole fails, one that is not may give a day beyond them }
    Found.HasMonthCode := False;
    Found.HasMonth := True;
    Found.HasDay := True;
    { the first day of the year }
    Found.Month := 1;
    Found.Day := 1;
    First := TIsoDate.FromEpochDays(EpochDaysFromFields(Calendar, Found, TOverflow.kConstrain,
      TMissingFields.kReject));
    { more than any year has, so it becomes the last day }
    Found.Month := 15;
    Found.Day := 40;
    Last := TIsoDate.FromEpochDays(EpochDaysFromFields(Calendar, Found, TOverflow.kConstrain, TMissingFields.kReject));
    if not First.IsWithinLimits and not Last.IsWithinLimits then
      FailRange(kDateOutOfRange);
    { the day in this year, of which only the name of the month and the day are kept }
    Date := CalendarDateFromEpochDays(Calendar, EpochDaysFromFields(Calendar, ToDateFields(Fields), Overflow,
      TMissingFields.kReject));
    FillChar(Found, SizeOf(Found), 0);
    Found.HasMonthCode := True;
    Found.MonthCode := Date.MonthCode;
    Found.HasDay := True;
    Found.Day := Date.Day;
  end;
  if not Found.HasDay then
    Fail(TErrorKind.kType, 'Must specify day for MonthDay');
  { in a year in which there is such a day }
  Date := CalendarDateFromEpochDays(Calendar, EpochDaysFromFields(Calendar, Found, Overflow, TMissingFields.kEcma));
  { the year was only needed to find the day }
  if Found.HasEraYear or Found.HasYear then
  begin
    FillChar(Found, SizeOf(Found), 0);
    Found.HasMonthCode := True;
    Found.MonthCode := Date.MonthCode;
    Found.HasDay := True;
    Found.Day := Date.Day;
    Date.EpochDays := EpochDaysFromFields(Calendar, Found, Overflow, TMissingFields.kEcma);
  end;
  Result := CheckedDate(Date.EpochDays);
end;

function YearMonthFromFields(Calendar: TCalendarKind; const Fields: TCalendarFields; Overflow: TOverflow): TIsoDate;
var
  Found: TDateFields;
begin
  if Calendar = TCalendarKind.kIso then
    Result := ResolveIsoFields(Fields, Overflow, TResolution.kYearMonth)
  else
  begin
    if not Fields.HasYear and not Fields.HasEraYear then
      Fail(TErrorKind.kType, 'Must specify year for YearMonth');
    Found := ToDateFields(Fields);
    { the first of the month, whatever the day was }
    Found.HasDay := False;
    Result := TIsoDate.FromEpochDays(EpochDaysFromFields(Calendar, Found, Overflow, TMissingFields.kEcma));
  end;
  if not IsYearMonthWithinLimits(Result.Year, Result.Month) then
    FailRange('Exceeded valid range.');
end;

function DateAdd(Calendar: TCalendarKind; const Date: TIsoDate; const Duration: TDateDuration; Overflow: TOverflow):
  TIsoDate;
const
  { beyond what can be between two dates. Much more would take long }
  kMaxYears = 2 * (275760 + 271821);
var
  Days: Int64;
begin
  if Calendar = TCalendarKind.kIso then
  begin
    Result := Date.Add(Duration, Overflow);
    Result.CheckWithinLimits;
    Exit;
  end;
  { more than the original can hold }
  if (Abs(Duration.Years) > High(LongWord)) or (Abs(Duration.Months) > High(LongWord)) or
    (Abs(Duration.Weeks) > High(LongWord)) or (Abs(Duration.Days) > High(LongWord)) then
    FailRange(kDurationNotValid);
  if (Abs(Duration.Years) > kMaxYears) or (Abs(Duration.Months) > kMaxYears * 13) or
    (Abs(Duration.Weeks) > kMaxYears * 390 div 7) or (Abs(Duration.Days) > kMaxYears * 390) then
    FailRange(kIntermediateDateTimeOutOfRange);
  { all others are counted in icu_calendar }
  Check(CalendarDateAdd(Calendar, Date.ToEpochDays, Duration.Years, Duration.Months, Duration.Weeks, Duration.Days,
    Overflow = TOverflow.kReject, Days));
  Result := CheckedDate(Days);
end;

function DateUntil(Calendar: TCalendarKind; const One, Two: TIsoDate; LargestUnit: TUnit): TDateDuration;
var
  Years, Months, Weeks, Days: Int64;
begin
  if Calendar = TCalendarKind.kIso then
    Exit(One.DifferenceTo(Two, LargestUnit));
  { a date has no hours }
  if LargestUnit < TUnit.kDay then
    Fail(TErrorKind.kType, 'Found time unit when computing CalendarDateUntil.');
  CalendarDateUntil(Calendar, One.ToEpochDays, Two.ToEpochDays, TDateUnit(Ord(LargestUnit) - Ord(TUnit.kDay)), Years,
    Months, Weeks, Days);
  Result := TDateDuration.Create(Years, Months, Weeks, Days);
end;

function DateInCalendar(Calendar: TCalendarKind; const Date: TIsoDate): TCalendarDate;
begin
  if Calendar <> TCalendarKind.kIso then
    { other calendars are in icu_calendar }
    Exit(CalendarDateFromEpochDays(Calendar, Date.ToEpochDays));
  Result.EpochDays := Date.ToEpochDays;
  Result.Year := Date.Year;
  Result.Month := Date.Month;
  Result.Day := Date.Day;
  { the name has the same number, as there are no leap months }
  Result.MonthCode.Number := Date.Month;
  Result.MonthCode.IsLeap := False;
  Result.DaysInMonth := IsoDaysInMonth(Date.Year, Date.Month);
  Result.DaysInYear := 365 + Ord(IsIsoLeapYear(Date.Year));
  Result.DayOfYear := LongInt(Result.EpochDays - EpochDaysOf(Date.Year, 1, 1)) + 1;
  Result.MonthsInYear := 12;
  Result.IsInLeapYear := IsIsoLeapYear(Date.Year);
  Result.HasEra := False;
  Result.Era := '';
  Result.EraYear := 0;
end;

function DayOfWeek(const Date: TIsoDate): LongInt;
begin
  { 1970 began on a Thursday }
  Result := LongInt(FloorMod(Date.ToEpochDays + 3, 7)) + 1;
end;

procedure WeekOfYear(const Date: TIsoDate; out Week, Year: LongInt);
var
  Thursday: Int64;
begin
  { A week belongs to the year that its Thursday is in. }
  Thursday := Date.ToEpochDays + 4 - DayOfWeek(Date);
  Year := TIsoDate.FromEpochDays(Thursday).Year;
  Week := LongInt((Thursday - EpochDaysOf(Year, 1, 1)) div 7) + 1;
end;

function CalendarFromName(const Name: ShortString): TCalendarKind;
begin
  if not FindCalendar(Name, Result) then
    FailRange('unknown calendar');
end;

function MonthCodeFromText(const Text: ShortString): TMonthCode;
begin
  { M, two digits, and an L for a leap month }
  if (Length(Text) < 3) or (Length(Text) > 4) then
    FailRange('Month codes must have 3 or 4 characters.');
  if Text[1] <> 'M' then
    FailRange('First month code character must be ''M''.');
  if not (Text[2] in ['0'..'9']) or not (Text[3] in ['0'..'9']) then
    FailRange('Invalid month code digit.');
  if (Length(Text) = 4) and (Text[4] <> 'L') then
    FailRange('Leap month code must end with ''L''.');
  Result.Number := (Ord(Text[2]) - 48) * 10 + Ord(Text[3]) - 48;
  Result.IsLeap := Length(Text) = 4;
end;

end.
