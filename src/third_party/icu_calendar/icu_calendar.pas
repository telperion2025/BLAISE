{ icu_calendar - the calendars of the world: Buddhist, Chinese, Coptic, Ethiopian, Hebrew, Indian, Islamic, Japanese,
  Korean, Persian and Taiwanese. After icu_calendar 2.2.1's src/calendar_arithmetic.rs, any_calendar.rs and src/cal/, and
  calendrical_calculations 0.2.4's src/. Copyright (c) 2020-2024 Unicode, Inc. Pascal version copyright (c) 2026
  Andrew Christison. Unicode licence, see licences/icu4x.txt; what is from calendrical_calculations is under the Apache
  licence 2.0.
  What is different here: for every calendar a year is worked out to the same record, which has the day that each month
  begins on. So all that follows from that is written once. }
unit icu_calendar;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}{$Q-}{$R-}

interface

type
  TCalendarKind = (kIso, kBuddhist, kChinese, kCoptic, kDangi, kEthiopian, kEthiopianAmeteAlem, kGregorian, kHebrew,
    kIndian, kHijriTabularFriday, kHijriTabularThursday, kHijriUmmAlQura, kJapanese, kPersian, kRoc);
  TEraName = string[7];

  { The month's name: in a leap year another month may have the same number }
  TMonthCode = record
    Number: LongInt;
    IsLeap: Boolean;
    { as M05 or M05L }
    function Text: ShortString;
    class operator Equal(A, B: TMonthCode): Boolean;
  end;

  TCalendarDate = record
    EpochDays: Int64;            { since the first of January 1970 }
    Year, Month, Day: LongInt;   { Month counts from the first of the year }
    MonthCode: TMonthCode;
    DaysInMonth, DaysInYear, DayOfYear, MonthsInYear: LongInt;
    IsInLeapYear: Boolean;
    HasEra: Boolean;
    Era: TEraName;
    EraYear: LongInt;
  end;

  TDateFields = record
    HasEra, HasEraYear, HasYear, HasMonthCode, HasMonth, HasDay: Boolean;
    Era: TEraName;
    EraYear, Year, Month, Day: LongInt;
    MonthCode: TMonthCode;
  end;

  TCalendarError = (kNone, kUnknownEra, kInvalidDay, kInvalidMonth, kMonthNotInCalendar, kMonthNotInYear,
    kInconsistentYear, kInconsistentMonth, kNotEnoughFields, kOverflow, kDateError);

  { what if there is no year or no day: that is an error, or as ECMAScript says }
  TMissingFields = (kReject, kEcma);

  TDateUnit = (kDays, kWeeks, kMonths, kYears);

const
  kCalendarNames: array[TCalendarKind] of string[16] = ('iso8601', 'buddhist', 'chinese', 'coptic', 'dangi', 'ethiopic',
    'ethioaa', 'gregory', 'hebrew', 'indian', 'islamic-civil', 'islamic-tbla', 'islamic-umalqura', 'japanese',
    'persian', 'roc');

{ in lower or upper case, and by the names that there were before }
function FindCalendar(const Name: ShortString; out Calendar: TCalendarKind): Boolean;
function CalendarHasEras(Calendar: TCalendarKind): Boolean;
function CalendarDateFromEpochDays(Calendar: TCalendarKind; EpochDays: Int64): TCalendarDate;
function CalendarDateFromFields(Calendar: TCalendarKind; const Fields: TDateFields; Reject: Boolean;
  Missing: TMissingFields; out EpochDays: Int64): TCalendarError;
{ None of the four may be so large that it takes long. }
function CalendarDateAdd(Calendar: TCalendarKind; EpochDays, Years, Months, Weeks, Days: Int64; Reject: Boolean;
  out NewDays: Int64): TCalendarError;
procedure CalendarDateUntil(Calendar: TCalendarKind; One, Two: Int64; LargestUnit: TDateUnit; out Years, Months, Weeks,
  Days: Int64);

implementation

{$i icu_calendar_data.inc}

const
  { days are counted from the first of January of the year 1 while a year is worked out, and that is the first }
  kEpoch = 719163;

type
  TYear = record
    Year: LongInt;
    IsoYear: LongInt;                         { of calendars that differ from the Gregorian only by a number }
    Start: Int64;                             { from the year 1 }
    MonthCount: LongInt;
    LeapMonth: LongInt;                       { counted from the first of the year, or 0 }
    IsLeap: Boolean;
    Before: array[1..14] of SmallInt;         { how many days of the year are before the month }
    function DaysInMonth(Month: LongInt): LongInt;
    function CodeOf(Month: LongInt): TMonthCode;
  end;

{ --- TMonthCode --- }

function TMonthCode.Text: ShortString;
begin
  { always two digits }
  Result := 'M' + Chr(48 + Number div 10) + Chr(48 + Number mod 10);
  if IsLeap then
    Result := Result + 'L';
end;

class operator TMonthCode.Equal(A, B: TMonthCode): Boolean;
begin
  Result := (A.Number = B.Number) and (A.IsLeap = B.IsLeap);
end;

{ --- arithmetic --- }

function FloorDiv(A, B: Int64): Int64; inline;
begin
  { div rounds towards 0 }
  Result := A div B;
  if (A mod B < 0) then
    Dec(Result);
end;

function FloorMod(A, B: Int64): Int64; inline;
begin
  Result := A mod B;
  if Result < 0 then
    Inc(Result, B);
end;

function DayBeforeYear(Year: Int64): Int64;
begin
  { how many days all years before it have }
  Dec(Year);
  Result := 365 * Year + FloorDiv(Year, 4) - FloorDiv(Year, 100) + FloorDiv(Year, 400);
end;

function IsGregorianLeapYear(Year: Int64): Boolean;
begin
  Result := (Year mod 4 = 0) and ((Year mod 100 <> 0) or (Year mod 400 = 0));
end;

function GregorianYearOf(Day: Int64): LongInt;
begin
  { a guess, and then the right one }
  Result := LongInt(FloorDiv((Day - 1) * 400, 146097)) + 1;
  while Day <= DayBeforeYear(Result) do
    Dec(Result);
  while Day > DayBeforeYear(Int64(Result) + 1) do
    Inc(Result);
end;

function TYear.DaysInMonth(Month: LongInt): LongInt;
begin
  { from the beginning of this month to that of the next }
  Result := Before[Month + 1] - Before[Month];
end;

function TYear.CodeOf(Month: LongInt): TMonthCode;
begin
  { from the leap month on the numbers are one less }
  Result.Number := Month - Ord((LeapMonth <> 0) and (Month >= LeapMonth));
  Result.IsLeap := (LeapMonth <> 0) and (Month = LeapMonth);
end;

{ --- years --- }

{ The bits of Long say which months have 30 days }
procedure SetMonths(var Year: TYear; Count: LongInt; Long: LongWord);
var
  I: LongInt;
begin
  Year.MonthCount := Count;
  Year.Before[1] := 0;
  for I := 1 to Count do
    Year.Before[I + 1] := Year.Before[I] + 29 + LongInt((Long shr (I - 1)) and 1);
end;

procedure GregorianYear(var Year: TYear);
const
  kLengths: array[1..12] of Byte = (31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31);
var
  I: LongInt;
begin
  Year.Start := DayBeforeYear(Year.IsoYear) + 1;
  Year.IsLeap := IsGregorianLeapYear(Year.IsoYear);
  Year.Before[1] := 0;
  for I := 1 to 12 do
    { February has one more in a leap year }
    Year.Before[I + 1] := Year.Before[I] + kLengths[I] + Ord((I = 2) and Year.IsLeap);
end;

{ The numbers of years are the Coptic ones less the offset. }
procedure CopticYear(var Year: TYear; Offset: LongInt);
const
  kCopticEpoch = 103605;
var
  Coptic: Int64;
  I: LongInt;
begin
  Coptic := Int64(Year.Year) + Offset;
  { every fourth year is a leap year, without exceptions }
  Year.Start := kCopticEpoch + 365 * (Coptic - 1) + FloorDiv(Coptic, 4);
  Year.IsLeap := FloorMod(Coptic, 4) = 3;
  { twelve months of 30 days, and what is left }
  Year.MonthCount := 13;
  for I := 1 to 13 do
    Year.Before[I] := 30 * (I - 1);
  Year.Before[14] := 365 + Ord(Year.IsLeap);
end;

procedure IndianYear(var Year: TYear);
var
  I: LongInt;
begin
  Year.IsLeap := IsGregorianLeapYear(Int64(Year.Year) + 78);
  { it begins in March }
  Year.Start := DayBeforeYear(Int64(Year.Year) + 78) + 81;
  Year.Before[1] := 0;
  for I := 1 to 12 do
    { the first six months have 31 days, but the first only in a leap year }
    Year.Before[I + 1] := Year.Before[I] + 30 + Ord(I <= 6) - Ord((I = 1) and not Year.IsLeap);
end;

{ is not a leap year although there should be one in 33 years after every fourth, but the next is }
function IsPersianException(Year: LongInt): Boolean;
const
  kExceptions: array[0..77] of SmallInt = (
    1502, 1601, 1634, 1667, 1700, 1733, 1766, 1799, 1832, 1865, 1898, 1931, 1964, 1997, 2030, 2059, 2063, 2096, 2129,
    2158, 2162, 2191, 2195, 2224, 2228, 2257, 2261, 2290, 2294, 2323, 2327, 2356, 2360, 2389, 2393, 2422, 2426, 2455,
    2459, 2488, 2492, 2521, 2525, 2554, 2558, 2587, 2591, 2620, 2624, 2653, 2657, 2686, 2690, 2719, 2723, 2748, 2752,
    2756, 2781, 2785, 2789, 2818, 2822, 2847, 2851, 2855, 2880, 2884, 2888, 2913, 2917, 2921, 2946, 2950, 2954, 2979,
    2983, 2987);
var
  I: LongInt;
begin
  Result := False;
  { few years are exceptions, and none outside the list }
  if (Year >= kExceptions[0]) and (Year <= kExceptions[77]) then
    for I := 0 to 77 do
      if kExceptions[I] = Year then
        Exit(True);
end;

procedure PersianYear(var Year: TYear);
const
  kPersianEpoch = 226896;
var
  I: LongInt;
begin
  { 8 leap years in 33, but for the exceptions }
  Year.Start := kPersianEpoch - 1 + 365 * (Int64(Year.Year) - 1) + FloorDiv(8 * Int64(Year.Year) + 21, 33) -
    Ord(IsPersianException(Year.Year - 1));
  Year.IsLeap := not IsPersianException(Year.Year) and (IsPersianException(Year.Year - 1) or
    (FloorMod(25 * Int64(Year.Year) + 11, 33) < 8));
  Year.Before[1] := 0;
  for I := 1 to 12 do
    { six months of 31 days, five of 30, and the last has 29 or 30 }
    Year.Before[I + 1] := Year.Before[I] + 30 + Ord(I <= 6) - Ord((I = 12) and not Year.IsLeap);
end;

const
  kIslamicEpochFriday = 227015;

procedure HijriYear(var Year: TYear; Epoch: Int64);
begin
  { 11 leap years in 30 }
  Year.IsLeap := FloorMod(14 + 11 * Int64(Year.Year), 30) < 11;
  Year.Start := Epoch + (Int64(Year.Year) - 1) * 354 + FloorDiv(3 + Int64(Year.Year) * 11, 30);
  { 30 and 29 days by turns; the last has one more in a leap year }
  SetMonths(Year, 12, $555 or LongWord(Ord(Year.IsLeap)) shl 11);
end;

procedure UmmAlQuraYear(var Year: TYear);
var
  Data: LongWord;
begin
  { outside the table it is calculated }
  if (Year.Year < kFirstUmmAlQuraYear) or (Year.Year > kFirstUmmAlQuraYear + High(kUmmAlQuraYears)) then
  begin
    HijriYear(Year, kIslamicEpochFriday);
    Exit;
  end;
  { the lower twelve bits are the months, the others say by how much the beginning differs }
  Data := kUmmAlQuraYears[Year.Year - kFirstUmmAlQuraYear];
  Year.Start := kIslamicEpochFriday + (Int64(Year.Year) - 1) * 10631 div 30 + LongInt(Data shr 12) - 8;
  SetMonths(Year, 12, Data and $FFF);
  Year.IsLeap := Year.Before[13] = 355;
end;

{ After Rabbi Adjler's tables: the year's kind follows from its place in 19 years and from when in the week the new moon
  is that it begins with. }
procedure HebrewYear(var Year: TYear);
const
  kHebrewEpoch = -1373427;
  { parts of an hour }
  kPartsInHour = 1080;
  kPartsInDay = 24 * kPartsInHour;
  kPartsInWeek = 7 * kPartsInDay;
  kFirstNewMoon = kPartsInDay + 5 * kPartsInHour + 204;
  kLunation = 29 * kPartsInDay + 12 * kPartsInHour + 793;
  kSaturdayNoon = 6 * kPartsInDay + 18 * kPartsInHour;
  { After a leap year or before one other times count: a year before a leap year, one after, one between two, and a leap
    year }
  kGates: array[0..3, 1..6] of LongInt = (
    (9 * kPartsInHour + 204, kPartsInDay + 18 * kPartsInHour, 2 * kPartsInDay + 9 * kPartsInHour + 204,
      4 * kPartsInDay + 9 * kPartsInHour + 204, 4 * kPartsInDay + 18 * kPartsInHour,
      5 * kPartsInDay + 9 * kPartsInHour + 204),
    (9 * kPartsInHour + 204, kPartsInDay + 15 * kPartsInHour + 589, 2 * kPartsInDay + 9 * kPartsInHour + 204,
      4 * kPartsInDay + 9 * kPartsInHour + 204, 4 * kPartsInDay + 18 * kPartsInHour, 5 * kPartsInDay + 408),
    (9 * kPartsInHour + 204, kPartsInDay + 15 * kPartsInHour + 589, 2 * kPartsInDay + 9 * kPartsInHour + 204,
      4 * kPartsInDay + 9 * kPartsInHour + 204, 4 * kPartsInDay + 18 * kPartsInHour,
      5 * kPartsInDay + 9 * kPartsInHour + 204),
    (20 * kPartsInHour + 491, kPartsInDay + 18 * kPartsInHour, 2 * kPartsInDay + 18 * kPartsInHour,
      3 * kPartsInDay + 11 * kPartsInHour + 695, 4 * kPartsInDay + 18 * kPartsInHour,
      5 * kPartsInDay + 20 * kPartsInHour + 491));
  { Which place in 19 years is which }
  kPlaces: array[0..18] of Byte = (3, 1, 0, 3, 1, 0, 3, 2, 3, 1, 0, 3, 1, 0, 3, 1, 0, 3, 2);
  { of the seven kinds, and of those with a leap month: the first day, 2 is a Monday, and by how many days they are longer
    than usual }
  kStarts: array[0..6] of Byte = (2, 2, 3, 5, 5, 7, 7);
  kLonger: array[Boolean, 0..6] of ShortInt = ((-1, 1, 0, 0, 1, -1, 1), (-1, 1, 0, -1, 1, -1, 1));
var
  NewMoon, Weeks: Int64;
  InWeek, Place, Kind, Longer, I, Number, Days: LongInt;
begin
  { when the new moon is, in parts of an hour }
  NewMoon := kFirstNewMoon + FloorDiv(235 * (Int64(Year.Year) - 1) + 1, 19) * kLunation;
  Weeks := FloorDiv(NewMoon, kPartsInWeek);
  InWeek := LongInt(FloorMod(NewMoon, kPartsInWeek));
  Place := kPlaces[FloorMod(Year.Year, 19)];
  Kind := 0;
  { late on a Saturday: it belongs to the next week }
  if InWeek >= kSaturdayNoon then
    Inc(Weeks)
  else
    while (Kind < 6) and (InWeek >= kGates[Place, Kind + 1]) do
      Inc(Kind);
  { which places in 19 years have a thirteenth month }
  Year.IsLeap := Place = 3;
  Year.Start := kHebrewEpoch + Weeks * 7 + kStarts[Kind] - 2;
  Year.MonthCount := 12 + Ord(Year.IsLeap);
  if Year.IsLeap then
    Year.LeapMonth := 6;
  Longer := kLonger[Year.IsLeap, Kind];
  Year.Before[1] := 0;
  { 30 and 29 days by turns; the second and the third month make up the difference }
  for I := 1 to Year.MonthCount do
  begin
    Number := I - Ord(Year.IsLeap and (I >= 6));
    Days := 29 + Number and 1 + Ord((I = 2) and (Longer = 1)) - Ord((I = 3) and (Longer = -1));
    Year.Before[I + 1] := Year.Before[I] + Days;
  end;
end;

{ --- the Chinese and the Korean calendar --- }

procedure ReadPackedYear(var Year: TYear; Data: LongWord);
begin
  { which month is the leap month, when the year begins, and which months are long }
  Year.LeapMonth := (Data shr 13) and 15;
  Year.IsLeap := Year.LeapMonth <> 0;
  Year.Start := DayBeforeYear(Year.Year) + 19 + LongInt(Data shr 17);
  SetMonths(Year, 12 + Ord(Year.IsLeap), Data and $1FFF);
end;

{ Of years that there is no table of: as if the sun and the moon always moved as fast as they do on average. }
procedure SimpleChineseYear(var Year: TYear; Offset: Int64);
const
  kDay = Int64(86400000);
  kYear = kDay * 146097 div 400;
  kSolarTerm = kYear div 12;
  { of 29.5305888531 days }
  kMonth = Int64(2551442876);
  kSolstice = 730110 * kDay + (7 * 60 + 44) * 60000;
  kNewMoon = 730125 * kDay + (18 * 60 + 14) * 60000;

  { the last time by the end of the day }
  function OnOrBefore(Day, Base, Period: Int64): Int64;
  var
    Periods: Int64;
  begin
    Periods := FloorDiv(Day * kDay - Base + kDay - 1, Period);
    Result := Base + Periods * Period;
  end;

  { which day it is in. Before the year 1 midnight counts to the day that ends }
  function DayOf(Time: Int64): Int64;
  begin
    Result := FloorDiv(Time, kDay);
  end;

var
  Term, Moon, NextMoon: Int64;
  Number, Month: LongInt;
  HadLeap: Boolean;
  Long: LongWord;

  function IsLeapMonth: Boolean;
  begin
    Result := not HadLeap and (DayOf(NextMoon) <= DayOf(Term));
  end;

  procedure Next;
  begin
    { a leap month has the number of the one before }
    if IsLeapMonth then
      HadLeap := True
    else
    begin
      Inc(Number);
      Inc(Term, kSolarTerm);
    end;
    { on to the next new moon }
    Moon := NextMoon;
    Inc(NextMoon, kMonth);
  end;

begin
  { The winter solstice is in the eleventh month. If there are thirteen months until the next one then the first in which
    the sun does not enter a sign is a leap month. }
  Term := OnOrBefore(DayBeforeYear(Year.Year), kSolstice + Offset, kYear);
  Moon := OnOrBefore(DayOf(Term), kNewMoon + Offset, kMonth);
  NextMoon := Moon + kMonth;
  Number := -2;
  HadLeap := False;
  { to the first month of the year }
  while (Number < 0) or IsLeapMonth do
    Next;
  Year.Start := DayOf(Moon);
  Long := 0;
  Month := 0;
  { all months up to the next year }
  while (Number < 12) or IsLeapMonth do
  begin
    if DayOf(NextMoon) - DayOf(Moon) = 30 then
      Long := Long or LongWord(1) shl Month;
    Inc(Month);
    if IsLeapMonth then
      Year.LeapMonth := Number + 1;
    Next;
  end;
  Year.IsLeap := Year.LeapMonth <> 0;
  SetMonths(Year, 12 + Ord(Year.IsLeap), Long);
end;

procedure ChineseYear(var Year: TYear; IsKorean: Boolean);
const
  kUtcPlus8 = 28800000;
  kUtcPlus9 = 32400000;
  { Beijing's own time }
  kBeijing = 27940000;
begin
  { from a table, or if there is none for the year, calculated }
  if (Year.Year < kFirstQingYear) then
    SimpleChineseYear(Year, kBeijing)
  else if Year.Year < kFirstChineseYear then
    ReadPackedYear(Year, kQingYears[Year.Year - kFirstQingYear])
  else if IsKorean then
  begin
    if Year.Year <= kFirstKoreanYear + High(kKoreanYears) then
      ReadPackedYear(Year, kKoreanYears[Year.Year - kFirstKoreanYear])
    else
      SimpleChineseYear(Year, kUtcPlus9);
  end
  else if Year.Year <= kFirstChineseYear + High(kChineseYears) then
    ReadPackedYear(Year, kChineseYears[Year.Year - kFirstChineseYear])
  else
    SimpleChineseYear(Year, kUtcPlus8);
end;

{ --- any calendar's year --- }

{ to be added to a year's number for the Gregorian one }
function GregorianOffset(Calendar: TCalendarKind): LongInt;
begin
  case Calendar of
    TCalendarKind.kBuddhist: Result := -543;
    TCalendarKind.kRoc: Result := 1911;
  else
    Result := 0;
  end;
end;

procedure ComputeYear(Calendar: TCalendarKind; Number: LongInt; out Year: TYear);
begin
  { nothing is left from another year }
  FillChar(Year, SizeOf(Year), 0);
  Year.Year := Number;
  Year.IsoYear := Number + GregorianOffset(Calendar);
  Year.MonthCount := 12;
  case Calendar of
    TCalendarKind.kChinese: ChineseYear(Year, False);
    TCalendarKind.kDangi: ChineseYear(Year, True);
    TCalendarKind.kCoptic: CopticYear(Year, 0);
    TCalendarKind.kEthiopian: CopticYear(Year, -276);
    TCalendarKind.kEthiopianAmeteAlem: CopticYear(Year, -5776);
    TCalendarKind.kHebrew: HebrewYear(Year);
    TCalendarKind.kIndian: IndianYear(Year);
    TCalendarKind.kHijriTabularFriday: HijriYear(Year, kIslamicEpochFriday);
    TCalendarKind.kHijriTabularThursday: HijriYear(Year, kIslamicEpochFriday - 1);
    TCalendarKind.kHijriUmmAlQura: UmmAlQuraYear(Year);
    TCalendarKind.kPersian: PersianYear(Year);
  else
    GregorianYear(Year);
  end;
end;

const
  kCacheSize = 16;

var
  { Sums go through the same years again and again }
  Cache: array[0..kCacheSize - 1] of record
    IsUsed: Boolean;
    Calendar: TCalendarKind;
    Year: TYear;
  end;

procedure GetYear(Calendar: TCalendarKind; Number: LongInt; out Year: TYear);
var
  Slot: LongInt;
begin
  { years next to each other have different places }
  Slot := Number and (kCacheSize - 1);
  if not Cache[Slot].IsUsed or (Cache[Slot].Calendar <> Calendar) or (Cache[Slot].Year.Year <> Number) then
  begin
    ComputeYear(Calendar, Number, Cache[Slot].Year);
    Cache[Slot].Calendar := Calendar;
    Cache[Slot].IsUsed := True;
  end;
  Year := Cache[Slot].Year;
end;

type
  TDate = record
    Year: TYear;
    Month, Day: LongInt;
  end;

function DayOf(const Date: TDate): Int64;
begin
  Result := Date.Year.Start + Date.Year.Before[Date.Month] + Date.Day - 1;
end;

{ near enough: this may be one too many or too few }
function YearAround(Calendar: TCalendarKind; Day: Int64): Int64;
begin
  { from how long a year is on average }
  case Calendar of
    TCalendarKind.kCoptic: Result := FloorDiv(4 * (Day - 103605) + 1463, 1461);
    TCalendarKind.kEthiopian: Result := FloorDiv(4 * (Day - 103605) + 1463, 1461) + 276;
    TCalendarKind.kEthiopianAmeteAlem: Result := FloorDiv(4 * (Day - 103605) + 1463, 1461) + 5776;
    TCalendarKind.kHebrew: Result := FloorDiv((Day + 1373427) * 98496, 35975351) + 1;
    TCalendarKind.kIndian: Result := GregorianYearOf(Day) - 78;
    TCalendarKind.kHijriTabularFriday, TCalendarKind.kHijriTabularThursday, TCalendarKind.kHijriUmmAlQura:
      Result := FloorDiv((Day - kIslamicEpochFriday) * 30, 10631) + 1;
    TCalendarKind.kPersian: Result := FloorDiv(33 * (Day - 226895) + 3, 12053) + 1;
  else
    Result := GregorianYearOf(Day) - GregorianOffset(Calendar);
  end;
end;

procedure DateFromDay(Calendar: TCalendarKind; Day: Int64; out Date: TDate);
var
  Number, InYear: LongInt;
  Next: TYear;
begin
  { a guess, and then the right year }
  Number := LongInt(YearAround(Calendar, Day));
  GetYear(Calendar, Number, Date.Year);
  while Day < Date.Year.Start do
  begin
    Dec(Number);
    GetYear(Calendar, Number, Date.Year);
  end;
  while Day >= Date.Year.Start + Date.Year.Before[Date.Year.MonthCount + 1] do
  begin
    GetYear(Calendar, Number + 1, Next);
    { where a table ends a day may be in no year }
    if Day < Next.Start then
      Break;
    Inc(Number);
    Date.Year := Next;
  end;
  { the month, from the last one back }
  InYear := LongInt(Day - Date.Year.Start);
  Date.Month := Date.Year.MonthCount;
  while Date.Year.Before[Date.Month] > InYear do
    Dec(Date.Month);
  Date.Day := InYear - Date.Year.Before[Date.Month] + 1;
end;

{ --- eras --- }

const
  kJapaneseEras: array[0..4] of record
    Name: TEraName;
    Year, Month, Day: LongInt;
  end = (
    (Name: 'reiwa'; Year: 2019; Month: 5; Day: 1),
    (Name: 'heisei'; Year: 1989; Month: 1; Day: 8),
    (Name: 'showa'; Year: 1926; Month: 12; Day: 25),
    (Name: 'taisho'; Year: 1912; Month: 7; Day: 30),
    (Name: 'meiji'; Year: 1868; Month: 10; Day: 23));

procedure SetEra(var Date: TCalendarDate; const Name: TEraName; Year: LongInt);
begin
  Date.HasEra := True;
  Date.Era := Name;
  Date.EraYear := Year;
end;

procedure SetTwoEras(var Date: TCalendarDate; const After, Before: TEraName);
begin
  { the year 0 is the first one before the era }
  if Date.Year > 0 then
    SetEra(Date, After, Date.Year)
  else
    SetEra(Date, Before, 1 - Date.Year);
end;

procedure SetEraOf(Calendar: TCalendarKind; var Date: TCalendarDate);
var
  I: LongInt;
begin
  Date.HasEra := False;
  Date.Era := '';
  Date.EraYear := 0;
  case Calendar of
    TCalendarKind.kIso, TCalendarKind.kChinese, TCalendarKind.kDangi: ;
    TCalendarKind.kBuddhist: SetEra(Date, 'be', Date.Year);
    TCalendarKind.kCoptic, TCalendarKind.kHebrew: SetEra(Date, 'am', Date.Year);
    TCalendarKind.kEthiopian:
      if Date.Year > 0 then
        SetEra(Date, 'am', Date.Year)
      else
        SetEra(Date, 'aa', Date.Year + 5500);
    TCalendarKind.kEthiopianAmeteAlem: SetEra(Date, 'aa', Date.Year);
    TCalendarKind.kIndian: SetEra(Date, 'shaka', Date.Year);
    TCalendarKind.kPersian: SetEra(Date, 'ap', Date.Year);
    TCalendarKind.kRoc: SetTwoEras(Date, 'roc', 'broc');
    TCalendarKind.kHijriTabularFriday, TCalendarKind.kHijriTabularThursday, TCalendarKind.kHijriUmmAlQura:
      SetTwoEras(Date, 'ah', 'bh');
  else
    SetTwoEras(Date, 'ce', 'bce');
    { Japan took the Gregorian calendar over in the sixth year of Meiji. }
    if (Calendar = TCalendarKind.kJapanese) and (Date.Year >= 1873) then
      for I := 0 to High(kJapaneseEras) do
        with kJapaneseEras[I] do
          if (Date.Year > Year) or (Date.Year = Year) and ((Date.Month > Month) or
            (Date.Month = Month) and (Date.Day >= Day)) then
          begin
            SetEra(Date, Name, Date.Year - Year + 1);
            Break;
          end;
  end;
end;

function YearOfEra(Calendar: TCalendarKind; const Era: TEraName; EraYear: LongInt; out Year: LongInt): Boolean;
var
  I: LongInt;

  function OneOf(const After, Before: TEraName): Boolean;
  begin
    { years before an era are counted backwards }
    if Era = Before then
      Year := 1 - EraYear;
    Result := (Era = After) or (Era = Before);
  end;

begin
  { most eras count as the years do }
  Year := EraYear;
  case Calendar of
    TCalendarKind.kIso: Result := Era = 'default';
    TCalendarKind.kChinese, TCalendarKind.kDangi: Result := False;
    TCalendarKind.kBuddhist: Result := Era = 'be';
    TCalendarKind.kCoptic, TCalendarKind.kHebrew: Result := Era = 'am';
    TCalendarKind.kEthiopian:
      begin
        Result := (Era = 'am') or (Era = 'aa');
        if Era = 'aa' then
          Year := EraYear - 5500;
      end;
    TCalendarKind.kEthiopianAmeteAlem: Result := Era = 'aa';
    TCalendarKind.kIndian: Result := Era = 'shaka';
    TCalendarKind.kPersian: Result := Era = 'ap';
    TCalendarKind.kRoc: Result := OneOf('roc', 'broc');
    TCalendarKind.kHijriTabularFriday, TCalendarKind.kHijriTabularThursday, TCalendarKind.kHijriUmmAlQura:
      Result := OneOf('ah', 'bh');
  else
    { both names of the Gregorian eras are allowed }
    Result := OneOf('ce', 'bce') or OneOf('ad', 'bc');
    if not Result and (Calendar = TCalendarKind.kJapanese) then
      for I := 0 to High(kJapaneseEras) do
        if kJapaneseEras[I].Name = Era then
        begin
          Year := EraYear - 1 + kJapaneseEras[I].Year;
          Exit(True);
        end;
  end;
end;

{ --- which year ECMAScript takes for a day without one: the last by 1972 that has it --- }

type
  TReference = (kFound, kUseRegularMonth, kNoSuchMonth);

function ChineseReferenceYear(Code: TMonthCode; Day: LongInt; IsKorean: Boolean; out Year: LongInt): TReference;
const
  { months, and those with 30 days }
  kYears: array[1..12, Boolean] of SmallInt = ((1972, 1970), (1972, 1972), (1972, 1966), (1972, 1970), (1972, 1972),
    (1972, 1971), (1972, 1972), (1972, 1971), (1972, 1972), (1972, 1972), (1972, 1969), (1971, 1971));
  kLeapYears: array[1..12, Boolean] of SmallInt = ((0, 0), (1947, 0), (1966, 1955), (1963, 1944), (1971, 1952),
    (1960, 1941), (1968, 1938), (1957, 0), (2014, 0), (1984, 0), (2033, 0), (0, 0));
begin
  if (Code.Number < 1) or (Code.Number > 12) then
    Exit(TReference.kNoSuchMonth);
  Result := TReference.kFound;
  { in which year this month had so many days }
  if Code.IsLeap then
    Year := kLeapYears[Code.Number, Day > 29]
  else
  begin
    Year := kYears[Code.Number, Day > 29];
    if (Code.Number = 3) and (Day > 29) and IsKorean then
      Year := 1968;
    if (Code.Number = 11) and (Day > 26) and (Day <= 29) then
      Year := 1971;
  end;
  if Year = 0 then
    Result := TReference.kUseRegularMonth;
end;

function ReferenceYear(Calendar: TCalendarKind; Code: TMonthCode; Day: LongInt; out Year: LongInt): TReference;
var
  Month: LongInt;
begin
  Month := Code.Number;
  Result := TReference.kFound;
  if Code.IsLeap and not (Calendar in [TCalendarKind.kChinese, TCalendarKind.kDangi, TCalendarKind.kHebrew]) then
    if GregorianOffset(Calendar) = 0 then
      if not (Calendar in [TCalendarKind.kIso, TCalendarKind.kGregorian, TCalendarKind.kJapanese]) then
        Exit(TReference.kNoSuchMonth);
  case Calendar of
    TCalendarKind.kChinese, TCalendarKind.kDangi:
      Result := ChineseReferenceYear(Code, Day, Calendar = TCalendarKind.kDangi, Year);
    TCalendarKind.kCoptic, TCalendarKind.kEthiopian, TCalendarKind.kEthiopianAmeteAlem:
      begin
        { the year changes in the middle of the Gregorian one, so late days are in the one before }
        if (Month < 4) or (Month = 4) and (Day <= 22) then
          Year := 1689
        else if (Month = 13) and (Day >= 6) then
          Year := 1687
        else
          Year := 1688;
        if Calendar = TCalendarKind.kEthiopian then
          Inc(Year, 276)
        else if Calendar = TCalendarKind.kEthiopianAmeteAlem then
          Inc(Year, 5776);
      end;
    TCalendarKind.kHebrew:
      begin
        if Code.IsLeap and (Month <> 5) or (Month < 1) or (Month > 12) then
          Exit(TReference.kNoSuchMonth);
        if Code.IsLeap then
          Year := 5730
        else if (Month = 1) or (Month <= 3) and (Day <= 29) or (Month = 4) and (Day <= 26) then
          Year := 5733
        else
          Year := 5732;
      end;
    TCalendarKind.kIndian, TCalendarKind.kPersian:
      begin
        Year := 1350;
        if Calendar = TCalendarKind.kIndian then
          Year := 1893;
        if (Month < 10) or (Month = 10) and (Day <= 10) then
          Inc(Year);
      end;
    TCalendarKind.kHijriTabularFriday, TCalendarKind.kHijriTabularThursday, TCalendarKind.kHijriUmmAlQura:
      begin
        if (Month < 1) or (Month > 12) then
          Exit(TReference.kNoSuchMonth);
        Year := 1392;
        if Month = 12 then
          Year := 1391 - Ord(Day >= 30)
        else if Month = 11 then
          Dec(Year, Ord(Day >= 26 + Ord(Calendar = TCalendarKind.kHijriTabularThursday)))
        else if (Calendar = TCalendarKind.kHijriUmmAlQura) and (Day >= 30) then
          case Month of
            2, 10: Year := 1390;
            3, 5: Year := 1391;
            7: Year := 1389;
          end;
      end;
  else
    Year := 1972 - GregorianOffset(Calendar);
  end;
end;

{ --- dates --- }

const
  { Beyond these years nothing is worked out. }
  kMaxYear = 1040000;

function IsWithinRange(Day: Int64): Boolean;
begin
  { as far as the original goes }
  Result := (Day > DayBeforeYear(-999999)) and (Day <= DayBeforeYear(1000000));
end;

{ which month of the year the month is, 0 if the calendar has none that is called so }
function MonthOf(Calendar: TCalendarKind; const Year: TYear; Code: TMonthCode; Reject: Boolean;
  out Month: LongInt): TCalendarError;
begin
  Result := TCalendarError.kNone;
  Month := 1;
  { from the leap month on the place is one more than the number }
  case Calendar of
    TCalendarKind.kChinese, TCalendarKind.kDangi:
      begin
        if (Code.Number < 1) or (Code.Number > 12) then
          Exit(TCalendarError.kMonthNotInCalendar);
        if Code.IsLeap and (Code.Number = Year.LeapMonth - 1) then
        begin
          Month := Year.LeapMonth;
          Exit;
        end;
        if Code.IsLeap and Reject then
          Exit(TCalendarError.kMonthNotInYear);
        Month := Code.Number + Ord((Year.LeapMonth <> 0) and (Code.Number >= Year.LeapMonth));
      end;
    TCalendarKind.kHebrew:
      if Code.IsLeap then
      begin
        if Code.Number <> 5 then
          Exit(TCalendarError.kMonthNotInCalendar);
        if not Year.IsLeap and Reject then
          Exit(TCalendarError.kMonthNotInYear);
        Month := 6;
      end
      else
      begin
        if (Code.Number < 1) or (Code.Number > 12) then
          Exit(TCalendarError.kMonthNotInCalendar);
        Month := Code.Number + Ord((Code.Number >= 6) and Year.IsLeap);
      end;
  else
    if Code.IsLeap or (Code.Number < 1) or (Code.Number > Year.MonthCount) then
      Exit(TCalendarError.kMonthNotInCalendar);
    Month := Code.Number;
  end;
end;

function CalendarDateFromEpochDays(Calendar: TCalendarKind; EpochDays: Int64): TCalendarDate;
var
  Date: TDate;
begin
  { from days since 1970 to days since the year 1 }
  DateFromDay(Calendar, EpochDays + kEpoch, Date);
  Result.EpochDays := EpochDays;
  Result.Year := Date.Year.Year;
  Result.Month := Date.Month;
  Result.Day := Date.Day;
  Result.MonthCode := Date.Year.CodeOf(Date.Month);
  Result.DaysInMonth := Date.Year.DaysInMonth(Date.Month);
  Result.DaysInYear := Date.Year.Before[Date.Year.MonthCount + 1];
  Result.DayOfYear := Date.Year.Before[Date.Month] + Date.Day;
  Result.MonthsInYear := Date.Year.MonthCount;
  Result.IsInLeapYear := Date.Year.IsLeap;
  SetEraOf(Calendar, Result);
end;

function CalendarDateFromFields(Calendar: TCalendarKind; const Fields: TDateFields; Reject: Boolean;
  Missing: TMissingFields; out EpochDays: Int64): TCalendarError;
var
  Date: TDate;
  Code: TMonthCode;
  Number, Longest: LongInt;
begin
  EpochDays := 0;
  Date.Day := 1;
  if Fields.HasDay then
    Date.Day := Fields.Day
  else if (Missing = TMissingFields.kReject) or not (Fields.HasYear or Fields.HasEraYear) then
    Exit(TCalendarError.kNotEnoughFields);
  if not Fields.HasMonthCode and not Fields.HasMonth then
    Exit(TCalendarError.kNotEnoughFields);
  Code := Fields.MonthCode;
  { an era needs its year, and the year its era }
  if Fields.HasEra <> Fields.HasEraYear then
    Exit(TCalendarError.kNotEnoughFields);
  { the year of an era must agree with the year itself }
  if Fields.HasEra then
  begin
    if Abs(Int64(Fields.EraYear)) > kMaxYear then
      Exit(TCalendarError.kOverflow);
    if not YearOfEra(Calendar, Fields.Era, Fields.EraYear, Number) then
      Exit(TCalendarError.kUnknownEra);
    if Fields.HasYear and (Fields.Year <> Number) then
      Exit(TCalendarError.kInconsistentYear);
  end
  else if Fields.HasYear then
  begin
    if Abs(Int64(Fields.Year)) > kMaxYear then
      Exit(TCalendarError.kOverflow);
    Number := Fields.Year;
  end
  else
  begin
    { no year: one is taken in which there is such a day }
    if (Missing = TMissingFields.kReject) or not Fields.HasMonthCode or Fields.HasMonth then
      Exit(TCalendarError.kNotEnoughFields);
    case ReferenceYear(Calendar, Code, Date.Day, Number) of
      TReference.kNoSuchMonth: Exit(TCalendarError.kMonthNotInCalendar);
      TReference.kUseRegularMonth:
        begin
          { no year has this leap month with so many days: the usual month }
          Code.IsLeap := False;
          if Reject or (ReferenceYear(Calendar, Code, Date.Day, Number) <> TReference.kFound) then
            Exit(TCalendarError.kMonthNotInYear);
        end;
    end;
  end;
  GetYear(Calendar, Number, Date.Year);
  { the name of the month must agree with its number }
  if Fields.HasMonthCode then
  begin
    Result := MonthOf(Calendar, Date.Year, Code, Reject, Date.Month);
    if Result <> TCalendarError.kNone then
      Exit;
    if Fields.HasMonth and (Fields.Month <> Date.Month) then
      Exit(TCalendarError.kInconsistentMonth);
  end
  else
    Date.Month := Fields.Month;
  { the nearest month there is, or an error }
  if (Date.Month < 1) or (Date.Month > Date.Year.MonthCount) then
  begin
    if Reject then
      Exit(TCalendarError.kInvalidMonth);
    if Date.Month < 1 then
      Date.Month := 1
    else
      Date.Month := Date.Year.MonthCount;
  end;
  Longest := Date.Year.DaysInMonth(Date.Month);
  { the nearest day there is, or an error }
  if (Date.Day < 1) or (Date.Day > Longest) then
  begin
    if Reject then
      Exit(TCalendarError.kInvalidDay);
    if Date.Day < 1 then
      Date.Day := 1
    else
      Date.Day := Longest;
  end;
  if not IsWithinRange(DayOf(Date)) then
    Exit(TCalendarError.kOverflow);
  EpochDays := DayOf(Date) - kEpoch;
  Result := TCalendarError.kNone;
end;

{ Of a year, a month that may be before the first or after the last, and a day that may be so. }
procedure Balance(Calendar: TCalendarKind; Year: LongInt; Month, Day: Int64; out Date: TDate);
var
  Days: LongInt;
begin
  GetYear(Calendar, Year, Date.Year);
  { years back, until the month is in one }
  while Month <= 0 do
  begin
    Dec(Year);
    GetYear(Calendar, Year, Date.Year);
    Inc(Month, Date.Year.MonthCount);
  end;
  { years on }
  while Month > Date.Year.MonthCount do
  begin
    Dec(Month, Date.Year.MonthCount);
    Inc(Year);
    GetYear(Calendar, Year, Date.Year);
  end;
  Date.Month := LongInt(Month);
  { months back, until the day is in one }
  while Day <= 0 do
  begin
    Dec(Date.Month);
    if Date.Month = 0 then
    begin
      Dec(Year);
      GetYear(Calendar, Year, Date.Year);
      Date.Month := Date.Year.MonthCount;
    end;
    Inc(Day, Date.Year.DaysInMonth(Date.Month));
  end;
  Days := Date.Year.DaysInMonth(Date.Month);
  { months on }
  while Day > Days do
  begin
    Dec(Day, Days);
    Inc(Date.Month);
    if Date.Month > Date.Year.MonthCount then
    begin
      Inc(Year);
      GetYear(Calendar, Year, Date.Year);
      Date.Month := 1;
    end;
    Days := Date.Year.DaysInMonth(Date.Month);
  end;
  Date.Day := LongInt(Day);
end;

function CalendarDateAdd(Calendar: TCalendarKind; EpochDays, Years, Months, Weeks, Days: Int64; Reject: Boolean;
  out NewDays: Int64): TCalendarError;
var
  Date, Last: TDate;
  Year: TYear;
  Number: Int64;
  Month, Day: LongInt;
begin
  NewDays := 0;
  DateFromDay(Calendar, EpochDays + kEpoch, Date);
  { the years first, with the month of the same name }
  Number := Date.Year.Year + Years;
  if Abs(Number) > kMaxYear then
    Exit(TCalendarError.kOverflow);
  GetYear(Calendar, LongInt(Number), Year);
  if MonthOf(Calendar, Year, Date.Year.CodeOf(Date.Month), Reject, Month) <> TCalendarError.kNone then
    Exit(TCalendarError.kMonthNotInYear);
  { then the months: the last day of the one that comes out }
  Balance(Calendar, LongInt(Number), Month + Months + 1, 0, Last);
  Day := Date.Day;
  { the month is too short for the day }
  if Day > Last.Day then
  begin
    if Reject then
      Exit(TCalendarError.kInvalidDay);
    Day := Last.Day;
  end;
  { then weeks and days }
  Balance(Calendar, Last.Year.Year, Last.Month, Day + 7 * Weeks + Days, Date);
  if not IsWithinRange(DayOf(Date)) then
    Exit(TCalendarError.kOverflow);
  NewDays := DayOf(Date) - kEpoch;
  Result := TCalendarError.kNone;
end;

procedure CalendarDateUntil(Calendar: TCalendarKind; One, Two: Int64; LargestUnit: TDateUnit; out Years, Months, Weeks,
  Days: Int64);
var
  A, B, Last: TDate;
  Sign, MinYears, Candidate, Month, Regulated: LongInt;
  Year: LongInt;

  { how the first date compares with the second when the sign counts }
  function IsBeyond(YearNumber, AMonth, ADay: LongInt): Boolean;
  begin
    if YearNumber <> B.Year.Year then
      Exit(Sign * (Int64(YearNumber) - B.Year.Year) > 0);
    if AMonth <> B.Month then
      Exit(Sign * (AMonth - B.Month) > 0);
    Result := Sign * (ADay - B.Day) > 0;
  end;

  function MonthsSurpass(Count: LongInt): Boolean;
  var
    Added: TDate;
  begin
    { the months are added, and the day stays as it is }
    Balance(Calendar, Year, Int64(Month) + Count, 1, Added);
    Result := IsBeyond(Added.Year.Year, Added.Month, A.Day);
  end;

  function YearsSurpass(Count: LongInt): Boolean;
  var
    Info: TYear;
    Code, Other: TMonthCode;
  begin
    Year := A.Year.Year + Count;
    GetYear(Calendar, Year, Info);
    Code := A.Year.CodeOf(A.Month);
    MonthOf(Calendar, Info, Code, False, Month);
    if Year <> B.Year.Year then
      Result := Sign * (Int64(Year) - B.Year.Year) > 0
    else
    begin
      Other := B.Year.CodeOf(B.Month);
      if not (Code = Other) then
        { by their names, where a leap month is after the one with the same number }
        Result := (Code.Number * 2 + Ord(Code.IsLeap) > Other.Number * 2 + Ord(Other.IsLeap)) = (Sign > 0)
      else
        Result := Sign * (A.Day - B.Day) > 0;
    end;
    if not Result then
      Result := MonthsSurpass(0);
  end;

begin
  Years := 0;
  Months := 0;
  Weeks := 0;
  { days and weeks are the same in all calendars }
  Days := Two - One;
  if LargestUnit = TDateUnit.kWeeks then
  begin
    Weeks := Days div 7;
    Days := Days mod 7;
  end;
  if (LargestUnit in [TDateUnit.kDays, TDateUnit.kWeeks]) or (Days = 0) then
    Exit;
  Sign := 1;
  if Days < 0 then
    Sign := -1;
  Days := 0;
  DateFromDay(Calendar, One + kEpoch, A);
  DateFromDay(Calendar, Two + kEpoch, B);
  { so many years at least }
  MinYears := B.Year.Year - A.Year.Year;
  if MinYears <> 0 then
    Dec(MinYears, Sign);
  { as many years as fit }
  if LargestUnit = TDateUnit.kYears then
  begin
    Candidate := Sign;
    if MinYears <> 0 then
      Candidate := MinYears;
    while not YearsSurpass(Candidate) do
    begin
      Years := Candidate;
      Inc(Candidate, Sign);
    end;
  end;
  YearsSurpass(LongInt(Years));
  { so many months at least }
  Candidate := Sign;
  if (LargestUnit = TDateUnit.kMonths) and (MinYears <> 0) then
    case Calendar of
      TCalendarKind.kChinese, TCalendarKind.kDangi: Candidate := 12 * MinYears + MinYears div 3;
      TCalendarKind.kHebrew: Candidate := 235 * MinYears div 19;
      TCalendarKind.kCoptic, TCalendarKind.kEthiopian, TCalendarKind.kEthiopianAmeteAlem: Candidate := 13 * MinYears;
    else
      Candidate := 12 * MinYears;
    end;
  { as many months as fit }
  while not MonthsSurpass(Candidate) do
  begin
    Months := Candidate;
    Inc(Candidate, Sign);
  end;
  { the rest are days }
  Balance(Calendar, Year, Month + Months + 1, 0, Last);
  Regulated := A.Day;
  if Regulated > Last.Day then
    Regulated := Last.Day;
  Last.Day := Regulated;
  Days := Two + kEpoch - DayOf(Last);
end;

{ --- which there are --- }

function FindCalendar(const Name: ShortString; out Calendar: TCalendarKind): Boolean;
var
  Lower: ShortString;
  I: LongInt;
  Kind: TCalendarKind;
begin
  Lower := Name;
  { capitals do not matter }
  for I := 1 to Length(Lower) do
    if Lower[I] in ['A'..'Z'] then
      Lower[I] := Chr(Ord(Lower[I]) + 32);
  { names from before }
  if Lower = 'ethiopic-amete-alem' then
    Lower := 'ethioaa'
  else if Lower = 'islamicc' then
    Lower := 'islamic-civil';
  for Kind := Low(Kind) to High(Kind) do
    if kCalendarNames[Kind] = Lower then
    begin
      Calendar := Kind;
      Exit(True);
    end;
  Calendar := TCalendarKind.kIso;
  Result := False;
end;

function CalendarHasEras(Calendar: TCalendarKind): Boolean;
begin
  Result := not (Calendar in [TCalendarKind.kIso, TCalendarKind.kChinese, TCalendarKind.kDangi]);
end;

end.
