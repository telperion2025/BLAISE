{ icu.calendar - what is usual in a country: which calendars it uses, when its week begins, and whether its clocks
  count to 12 or to 24. After calendar.cpp, ucal.cpp, loclikely.cpp, dtptngen.cpp, timezone.cpp and zonemeta.cpp of
  ICU 78.3. Copyright (c) 1996 and later Unicode, Inc. and others. Pascal version copyright (c) 2026 Andrew Christison.
  Unicode licence, see THIRD-PARTY.md.
  What is different here: the arithmetic of the calendars is in icu_calendar, and the time zones are in icu.timezone. }
unit icu.calendar;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.uloc;

type
  TWeekInfo = record
    { 1 is Sunday, and so on }
    FirstDay: LongInt;
    { how many days of the year the first week has at least }
    MinimalDays: LongInt;
    WeekendStart, WeekendStop: LongInt;
  end;

  { how hours are counted: from 0 to 11, 1 to 12, 0 to 23 or 1 to 24 }
  THourCycle = (kNone, kH11, kH12, kH23, kH24);

const
  { by the names that files have }
  kCalendarTypes: array[0..17] of RawByteString = ('gregorian', 'japanese', 'buddhist', 'roc', 'persian',
    'islamic-civil', 'islamic', 'hebrew', 'chinese', 'indian', 'coptic', 'ethiopic', 'ethiopic-amete-alem', 'iso8601',
    'dangi', 'islamic-umalqura', 'islamic-tbla', 'islamic-rgsa');

{ ulocimp_getRegionForSupplementalData: the region whose habits count, which the keyword rg can say. '' if there is
  none, and with Infer the most likely one }
function RegionForHabits(const L: TLocale; Infer: Boolean): RawByteString;
{ those that are usual there, the most usual one first, by their names in tags }
function UsualCalendars(const L: TLocale): TTexts;
function WeekInfoOf(const L: TLocale): TWeekInfo;
{ what is usual, without looking at the keyword hc }
function UsualHourCycle(const L: TLocale): THourCycle;
{ the letters of patterns that are allowed there, as in h hb H hB, the preferred one first }
function HourFormats(const L: TLocale): TTexts;
{ the zones that have a name of their own, in order. Region is '' for all that belong to one }
function CanonicalTimeZones(const Region: RawByteString): TTexts;
{ ZoneMeta::getCanonicalCLDRID: by which name CLDR knows a zone. '' if it does not }
function CanonicalTimeZone(const Name: RawByteString): RawByteString;
{ the orders of words that a language has, by their names in tags. All for '' }
function CollationsOf(const DataName: RawByteString): TTexts;
function IsRightToLeft(const L: TLocale): Boolean;
{ puts them in order }
procedure SortTexts(var List: TTexts);

implementation

uses
  icu.timezone, icu.uresbund;

function SupplementalData: TResource; inline;
begin
  Result := RootOf(OpenBundle('', 'supplementalData'));
end;

{ the region that a keyword such as rg names, as in gbzzzz }
function RegionFromKey(const L: TLocale; const Key: RawByteString): RawByteString;
var
  Value: RawByteString;
begin
  Result := '';
  if not L.Keyword(Key, Value) or (Length(Value) < 3) or (Length(Value) > 7) then
    Exit;
  { digits for a region of the world, or else two letters }
  if Value[1] in ['0'..'9'] then
    Result := System.Copy(Value, 1, 3)
  else
    Result := UpperAscii(System.Copy(Value, 1, 2));
end;

function RegionForHabits(const L: TLocale; Infer: Boolean): RawByteString;
begin
  Result := RegionFromKey(L, 'rg');
  if Result = '' then
    Result := L.Region;
  if (Result <> '') or not Infer then
    Exit;
  Result := RegionFromKey(L, 'sd');
  if Result = '' then
    Result := RegionOf(L);
end;

{ what a table has for the region, or for the world }
function ForRegion(const Table: TResource; const Region: RawByteString): TResource;
begin
  Result := Table.Get(Region);
  if (Region = '') or not Result.Exists then
    Result := Table.Get('001');
end;

function UsualCalendars(const L: TLocale): TTexts;
var
  Row: TResource;
  I: LongInt;
begin
  Row := ForRegion(SupplementalData.Get('calendarPreferenceData'), RegionForHabits(L, True));
  Result := nil;
  SetLength(Result, Row.Count);
  for I := 0 to Row.Count - 1 do
    Result[I] := CanonicalType('ca', Row.Item(I).Ascii);
end;

function WeekInfoOf(const L: TLocale): TWeekInfo;
const
  kDays: array[1..7] of RawByteString = ('sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat');
var
  Row: TResource;
  Day: RawByteString;
  I: LongInt;
begin
  Row := ForRegion(SupplementalData.Get('weekData'), RegionForHabits(L, True));
  Result.FirstDay := Row.IntAt(0);
  Result.MinimalDays := Row.IntAt(1);
  Result.WeekendStart := Row.IntAt(2);
  Result.WeekendStop := Row.IntAt(4);
  { the tag can say so itself }
  if L.Keyword('fw', Day) then
    for I := 1 to 7 do
      if kDays[I] = Day then
        Result.FirstDay := I;
end;

function HourFormats(const L: TLocale): TTexts;
var
  Table, Row, Allowed: TResource;
  Language, Region: RawByteString;
  Full: TLocale;
  I: LongInt;
begin
  Language := L.Language;
  Region := RegionForHabits(L, False);
  if (Language = '') or (Region = '') then
  begin
    Full := L;
    AddLikelySubtags(Full);
    Language := Full.Language;
    Region := Full.Region;
  end;
  if Region = '' then
    Region := '001';
  Table := SupplementalData.Get('timeData');
  { some languages have habits of their own in a country }
  Row := Table.Get(Language + '_' + Region);
  if not Row.Exists then
    Row := Table.Get(Region);
  Result := nil;
  if not Row.Exists then
  begin
    SetLength(Result, 2);
    Result[0] := 'H';
    Result[1] := 'H';
    Exit;
  end;
  Allowed := Row.Get('allowed');
  if Allowed.Count = 0 then
  begin
    { only one }
    SetLength(Result, 2);
    Result[1] := Allowed.Ascii;
  end
  else
  begin
    SetLength(Result, Allowed.Count + 1);
    for I := 0 to Allowed.Count - 1 do
      Result[I + 1] := Allowed.Item(I).Ascii;
  end;
  Result[0] := Row.Get('preferred').Ascii;
  if Result[0] = '' then
    Result[0] := Result[1];
end;

function UsualHourCycle(const L: TLocale): THourCycle;
begin
  case HourFormats(L)[0][1] of
    'h': Result := THourCycle.kH12;
    'K': Result := THourCycle.kH11;
    'k': Result := THourCycle.kH24;
  else
    Result := THourCycle.kH23;
  end;
end;

{ --- time zones --- }

{ a table of the time zones. In names a colon stands for a slash }
function ZoneTable(const Name: RawByteString): TResource; inline;
begin
  Result := RootOf(OpenBundle('', 'timezoneTypes')).Get(Name).Get('timezone');
end;

function Replaced(const S: RawByteString; Old, New_: AnsiChar): RawByteString;
var
  I: SizeInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if Result[I] = Old then
      Result[I] := New_;
end;

function CanonicalTimeZone(const Name: RawByteString): RawByteString;
var
  Key: RawByteString;
  Zone: LongInt;

  { False if it is not in the tables }
  function Look: Boolean;
  var
    Alias: TResource;
  begin
    Result := True;
    if ZoneTable('typeMap').Get(Key).Exists then
    begin
      CanonicalTimeZone := Replaced(Key, ':', '/');
      Exit;
    end;
    Alias := ZoneTable('typeAlias').Get(Key);
    if not Alias.Exists then
      Exit(False);
    CanonicalTimeZone := Alias.Ascii;
  end;

begin
  Result := '';
  Key := Replaced(Name, '/', ':');
  if Look then
    Exit;
  { perhaps the zone that it is another name for }
  Zone := FindTimeZone(PAnsiChar(Name), False);
  if Zone = kNoZone then
    Exit;
  Key := Replaced(TimeZoneName(LinkedTimeZone(Zone)), '/', ':');
  Look;
end;

function CanonicalTimeZones(const Region: RawByteString): TTexts;
var
  I, Count: LongInt;
  Name, Its: RawByteString;
begin
  Result := nil;
  SetLength(Result, TimeZoneCount);
  Count := 0;
  for I := 0 to TimeZoneCount - 1 do
  begin
    Its := System.Copy(RawByteString(TimeZoneRegion(I)), 1, 2);
    if Its = '  ' then
      Its := '001';
    if (Region = '') and (Its = '001') or (Region <> '') and (Its <> Region) then
      Continue;
    Name := TimeZoneName(I);
    if (Name = 'Etc/Unknown') or (CanonicalTimeZone(Name) <> Name) then
      Continue;
    Result[Count] := Name;
    Inc(Count);
  end;
  SetLength(Result, Count);
end;

{ --- others --- }

procedure SortTexts(var List: TTexts);
var
  I, J: SizeInt;
  Item: RawByteString;
begin
  { they are few, and almost in order already }
  for I := 1 to High(List) do
  begin
    Item := List[I];
    J := I;
    while (J > 0) and (List[J - 1] > Item) do
    begin
      List[J] := List[J - 1];
      Dec(J);
    end;
    List[J] := Item;
  end;
end;

function CollationsOf(const DataName: RawByteString): TTexts;
var
  Table, Names: TResource;
  I, J: LongInt;
  Name: RawByteString;

  procedure Add;
  var
    K: LongInt;
  begin
    { those are for all languages, or for parts of others }
    if (Name = 'default') or (Name = 'standard') or (Name = 'search') or (System.Copy(Name, 1, 8) = 'private-') then
      Exit;
    Name := CanonicalType('co', Name);
    for K := 0 to High(Result) do
      if Result[K] = Name then
        Exit;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := Name;
  end;

begin
  Result := nil;
  if DataName <> '' then
  begin
    for Table in FindTables('coll', DataName, 'collations') do
      for I := 0 to Table.Count - 1 do
      begin
        Name := Table.Key(I);
        Add;
      end;
  end
  else
  begin
    Names := RootOf(OpenBundle('coll', 'res_index')).Get('InstalledLocales');
    for J := 0 to Names.Count - 1 do
    begin
      Table := RootOf(OpenBundle('coll', Names.Key(J))).Get('collations');
      for I := 0 to Table.Count - 1 do
      begin
        Name := Table.Key(I);
        Add;
      end;
    end;
    Table := RootOf(OpenBundle('coll', 'root')).Get('collations');
    for I := 0 to Table.Count - 1 do
    begin
      Name := Table.Key(I);
      Add;
    end;
  end;
  SortTexts(Result);
end;

function IsRightToLeft(const L: TLocale): Boolean;
const
  { those of uscript_isRightToLeft }
  kScripts = 'Adlm Arab Armi Avst Chrs Cprt Elym Gara Hatr Hebr Hung Khar Lydi Mand Mani Mend Merc Mero Narb Nbat ' +
    'Nkoo Orkh Ougr Palm Phli Phlp Phnx Prti Rohg Samr Sarb Sidt Sogd Sogo Syrc Thaa Yezi ';
var
  Full: TLocale;
begin
  Full := L;
  if Full.Script = '' then
    AddLikelySubtags(Full);
  Result := (Full.Script <> '') and (Pos(Full.Script + ' ', kScripts) > 0);
end;

end.
