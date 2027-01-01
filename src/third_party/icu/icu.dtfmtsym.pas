{ icu.dtfmtsym - names for dates: of months, days of the week, eras and parts of the day. After dtfmtsym.cpp and
  dayperiodrules.cpp of ICU 78.3. Copyright (c) 1997 and later Unicode, Inc. and others. Pascal version copyright (c)
  2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here: the original reads all names of a calendar at once and copies those that the data have from
  another width or calendar. Here a list of names is looked up when it is first needed, and the search follows what
  points elsewhere. }
unit icu.dtfmtsym;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.uresbund;

type
  { how long a name is. The last one is for days of the week only, and is mostly two letters }
  TNameWidth = (kAbbreviated, kWide, kNarrow, kShort);

  TNameList = record
    Path: RawByteString;
    Names: array of UnicodeString;
  end;

  TDateNames = class
  private
    FLocale, FCalendar: RawByteString;
    FLists: array of TNameList;
    { which part of the day an hour belongs to, as in morning1. nil if the language has no such rules }
    FDayPeriods: array of RawByteString;
    FHasMidnight, FHasNoon, FKnowsPeriods: Boolean;
    function Find(const Path: RawByteString): TResource;
    procedure LoadDayPeriods;
  public
    { Locale is a name in the data, and Calendar one of kCalendarTypes }
    constructor Create(const ALocale, ACalendar: RawByteString);
    { a name from a list, or '' if there is none. Index counts from 0 }
    function Name(const Path: RawByteString; Index: LongInt): UnicodeString;
    { IsStandalone is for names that are not part of a date }
    function Month(Index: LongInt; Width: TNameWidth; IsStandalone: Boolean): UnicodeString;
    { 1 is Sunday }
    function Weekday(Day: LongInt; Width: TNameWidth; IsStandalone: Boolean): UnicodeString;
    function Era(Index: LongInt; Width: TNameWidth): UnicodeString;
    function AmPm(IsPm: Boolean; Width: TNameWidth): UnicodeString;
    { 1 to 60, in Chinese calendars }
    function CyclicYear(Year: LongInt): UnicodeString;
    { with a place for the name of the month. '' if leap months have no pattern. Width is '' for numbers }
    function LeapMonthPattern(const Width: RawByteString; IsStandalone: Boolean): UnicodeString;
    { the name of a part of the day, as in noon or morning1 }
    function DayPeriod(const Key: RawByteString; Width: TNameWidth): UnicodeString;
    { which part of the day it is, or '' if the language does not say so }
    function DayPeriodAt(Hour: LongInt; IsExact: Boolean): RawByteString;
    { without midnight and noon }
    function DayPeriodOfHour(Hour: LongInt): RawByteString;
  end;

implementation

uses
  icu.uloc;

const
  kWidths: array[TNameWidth] of RawByteString = ('abbreviated', 'wide', 'narrow', 'short');
  kContexts: array[Boolean] of RawByteString = ('format/', 'stand-alone/');

constructor TDateNames.Create(const ALocale, ACalendar: RawByteString);
begin
  inherited Create;
  FLocale := ALocale;
  FCalendar := ACalendar;
end;

{ in this calendar, or else in the Gregorian one }
function TDateNames.Find(const Path: RawByteString): TResource;
begin
  Result := FindResource('', FLocale, 'calendar/' + FCalendar + '/' + Path);
  if not Result.Exists and (FCalendar <> 'gregorian') then
    Result := FindResource('', FLocale, 'calendar/gregorian/' + Path);
end;

function TDateNames.Name(const Path: RawByteString; Index: LongInt): UnicodeString;
var
  I, J: LongInt;
  List: TResource;
begin
  I := 0;
  while (I < Length(FLists)) and (FLists[I].Path <> Path) do
    Inc(I);
  if I = Length(FLists) then
  begin
    SetLength(FLists, I + 1);
    FLists[I].Path := Path;
    List := Find(Path);
    if List.Kind = TResourceKind.kArray then
    begin
      SetLength(FLists[I].Names, List.Count);
      for J := 0 to List.Count - 1 do
        FLists[I].Names[J] := List.Item(J).Text;
    end;
  end;
  if (Index < 0) or (Index > High(FLists[I].Names)) then
    Exit('');
  Result := FLists[I].Names[Index];
end;

function TDateNames.Month(Index: LongInt; Width: TNameWidth; IsStandalone: Boolean): UnicodeString;
begin
  Result := Name('monthNames/' + kContexts[IsStandalone] + kWidths[Width], Index);
end;

function TDateNames.Weekday(Day: LongInt; Width: TNameWidth; IsStandalone: Boolean): UnicodeString;
begin
  Result := Name('dayNames/' + kContexts[IsStandalone] + kWidths[Width], Day - 1);
end;

{ The table of the Gregorian calendar is taken only when this one has no eras
  at all: a single era that is missing, such as the Coptic one before the
  martyrs, has an empty name. }
function TDateNames.Era(Index: LongInt; Width: TNameWidth): UnicodeString;
var
  Key, Table: RawByteString;
begin
  Str(Index, Key);
  Table := 'eras/' + kWidths[Width];
  if FindResource('', FLocale, 'calendar/' + FCalendar + '/' + Table).Exists then
    Result := FindText('', FLocale, 'calendar/' + FCalendar + '/' + Table + '/' + Key)
  else
    Result := Find(Table + '/' + Key).Text;
end;

function TDateNames.AmPm(IsPm: Boolean; Width: TNameWidth): UnicodeString;
const
  kPaths: array[TNameWidth] of RawByteString = ('AmPmMarkersAbbr', 'AmPmMarkers', 'AmPmMarkersNarrow',
    'AmPmMarkersAbbr');
begin
  Result := Name(kPaths[Width], Ord(IsPm));
end;

function TDateNames.CyclicYear(Year: LongInt): UnicodeString;
begin
  Result := Name('cyclicNameSets/years/format/abbreviated', Year - 1);
end;

function TDateNames.LeapMonthPattern(const Width: RawByteString; IsStandalone: Boolean): UnicodeString;
var
  Path: RawByteString;
begin
  if (FCalendar <> 'chinese') and (FCalendar <> 'dangi') then
    Exit('');
  if Width = '' then
    Path := 'numeric/all'
  else
    Path := kContexts[IsStandalone] + Width;
  Result := Find('monthPatterns/' + Path + '/leap').Text;
end;

function TDateNames.DayPeriod(const Key: RawByteString; Width: TNameWidth): UnicodeString;
var
  Table: TResource;
begin
  { only the nearest table counts, even if it lacks some of them }
  Table := Find('dayPeriod/format/' + kWidths[Width]);
  Result := Table.Get(Key).Text;
  if (Result = '') and (Width <> TNameWidth.kAbbreviated) then
    Result := DayPeriod(Key, TNameWidth.kAbbreviated);
end;

{ DayPeriodRules::getInstance }
procedure TDateNames.LoadDayPeriods;
var
  Root, Rules, Rule: TResource;
  Name, Key: RawByteString;
  I, Hour, Last, At: LongInt;

  { as in 06:00 }
  function HourOf(const Text: RawByteString): LongInt;
  begin
    Result := 0;
    if Length(Text) >= 2 then
      Result := (Ord(Text[1]) - 48) * 10 + Ord(Text[2]) - 48;
  end;

begin
  FKnowsPeriods := True;
  Root := RootOf(OpenBundle('', 'dayPeriods'));
  Name := FLocale;
  while not Root.Get('locales').Get(Name).Exists do
  begin
    At := Length(Name);
    while (At > 0) and (Name[At] <> '_') do
      Dec(At);
    if At = 0 then
      Exit;
    SetLength(Name, At - 1);
  end;
  Rules := Root.Get('rules').Get(Root.Get('locales').Get(Name).Ascii);
  SetLength(FDayPeriods, 24);
  for I := 0 to Rules.Count - 1 do
  begin
    Key := Rules.Key(I);
    Rule := Rules.Item(I);
    if Key = 'midnight' then
      FHasMidnight := True
    else if Key = 'noon' then
      FHasNoon := True
    else
    begin
      Hour := HourOf(Rule.Get('from').Ascii);
      Last := HourOf(Rule.Get('before').Ascii) mod 24;
      { it can go on after midnight }
      repeat
        FDayPeriods[Hour mod 24] := Key;
        Hour := (Hour + 1) mod 24;
      until Hour = Last;
    end;
  end;
end;

function TDateNames.DayPeriodOfHour(Hour: LongInt): RawByteString;
begin
  if not FKnowsPeriods then
    LoadDayPeriods;
  Result := '';
  if FDayPeriods <> nil then
    Result := FDayPeriods[Hour];
end;

function TDateNames.DayPeriodAt(Hour: LongInt; IsExact: Boolean): RawByteString;
begin
  Result := DayPeriodOfHour(Hour);
  if (Result = '') or not IsExact then
    Exit;
  if (Hour = 0) and FHasMidnight then
    Result := 'midnight'
  else if (Hour = 12) and FHasNoon then
    Result := 'noon';
end;

end.
