{ icu.tzfmt - names of time zones in all languages: Central European Time, heure de Paris, or how far a zone is ahead
  of UTC. After tzfmt.cpp, tzgnames.cpp, tznames.cpp, tznames_impl.cpp and zonemeta.cpp of ICU 78.3. Copyright (c) 2007
  and later Unicode, Inc. and others. Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see
  THIRD-PARTY.md.
  What is different here:
  - Names are only written, never read.
  - Chromium's data have no names of cities. What the original does without them is all there is here: the city is taken
    from the name of the zone. }
unit icu.tzfmt;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.calendar_fields, icu.uloc;

type
  { CET or Central European Standard Time, which depends on the time of the year, GMT+1 or GMT+01:00, and names for the
    whole year }
  TZoneNameStyle = (kSpecificShort, kSpecificLong, kOffsetShort, kOffsetLong, kGenericShort, kGenericLong);

  TZoneNames = class
  private
    FLocale: RawByteString;
    FRegion: RawByteString;
    { what stands before and behind the offset }
    FPrefix, FSuffix: UnicodeString;
    { with HH, mm and perhaps ss, for offsets ahead of UTC and behind it }
    FPatterns: array[Boolean] of UnicodeString;
    FRegionFormat, FFallbackFormat: UnicodeString;
    { ten digits, some of which have two units }
    FDigits: UnicodeString;
    function NameIn(const Table, Key: RawByteString): UnicodeString;
    function MetaZoneAt(const Zone: RawByteString; Time: Int64): RawByteString;
    function DisplayName(const Zone, Key: RawByteString; Time: Int64): UnicodeString;
    function LocationName(const Zone: RawByteString): UnicodeString;
    function PartialLocationName(const Zone, MetaZone: RawByteString; const MetaName: UnicodeString): UnicodeString;
    function HasOneTime(Zone: LongInt; Time: Int64): Boolean;
    function GenericName(const Zone: RawByteString; const Clock: TClockZone; Time: Int64; IsLong: Boolean):
      UnicodeString;
    function Digits(Value, Count: LongInt): UnicodeString;
  public
    constructor Create(const L: TLocale);
    { offset is in milliseconds }
    function OffsetName(Offset: LongInt; IsShort: Boolean): UnicodeString;
    function Name(const Clock: TClockZone; Time: Int64; Style: TZoneNameStyle): UnicodeString;
  end;

implementation

uses
  icu.calendar, icu.number_format, icu.timezone, icu.uresbund;

const
  { this stands where a language says that there is no name, although a wider one has one }
  kNoName: UnicodeString = #$2205#$2205#$2205;
  kGenericKeys: array[Boolean] of RawByteString = ('sg', 'lg');
  kStandardKeys: array[Boolean] of RawByteString = ('ss', 'ls');

{ without the quotes of a pattern }
function Unquoted(const S: UnicodeString): UnicodeString;
var
  I: LongInt;
begin
  Result := '';
  for I := 1 to System.Length(S) do
    if (S[I] <> '''') or (I > 1) and (S[I - 1] = '''') then
      Result := Result + S[I];
end;

constructor TZoneNames.Create(const L: TLocale);
var
  Pattern: UnicodeString;
  At: SizeInt;

  function Setting(const Key: RawByteString; const Default_: UnicodeString): UnicodeString;
  begin
    Result := FindText('zone', FLocale, 'zoneStrings/' + Key);
    if Result = '' then
      Result := Default_;
  end;

begin
  inherited Create;
  FLocale := L.DataName;
  FRegion := RegionOf(L);
  Pattern := Setting('gmtFormat', 'GMT{0}');
  At := Pos('{0}', Pattern);
  FPrefix := Unquoted(System.Copy(Pattern, 1, At - 1));
  FSuffix := Unquoted(System.Copy(Pattern, At + 3, System.Length(Pattern)));
  Pattern := Setting('hourFormat', '+HH:mm;-HH:mm');
  At := Pos(';', Pattern);
  FPatterns[False] := System.Copy(Pattern, 1, At - 1);
  FPatterns[True] := System.Copy(Pattern, At + 1, System.Length(Pattern));
  FRegionFormat := Setting('regionFormat', '{0}');
  FFallbackFormat := Setting('fallbackFormat', '{1} ({0})');
  FDigits := DigitsOf(NumbersOf(L));
end;

{ --- offsets --- }

function TZoneNames.Digits(Value, Count: LongInt): UnicodeString;
var
  Size: LongInt;
begin
  Size := System.Length(FDigits) div 10;
  Result := '';
  repeat
    Result := System.Copy(FDigits, Value mod 10 * Size + 1, Size) + Result;
    Value := Value div 10;
    Dec(Count);
  until (Value = 0) and (Count <= 0);
end;

function TZoneNames.OffsetName(Offset: LongInt; IsShort: Boolean): UnicodeString;
var
  Pattern, Separator, Text: UnicodeString;
  I, LastHour, MinuteAt: LongInt;
  Minutes, Seconds: LongInt;
begin
  Pattern := FPatterns[Offset < 0];
  Offset := Abs(Offset);
  Minutes := Offset div 60000 mod 60;
  Seconds := Offset div 1000 mod 60;
  MinuteAt := Pos('mm', Pattern);
  LastHour := MinuteAt - 1;
  while (LastHour > 1) and (Pattern[LastHour] <> 'H') do
    Dec(LastHour);
  if Seconds <> 0 then
  begin
    { expandOffsetPattern: seconds follow like minutes }
    Separator := System.Copy(Pattern, LastHour + 1, MinuteAt - LastHour - 1);
    System.Insert(Separator + 'ss', Pattern, MinuteAt + 2);
  end
  else if IsShort and (Minutes = 0) then
    { truncateOffsetPattern }
    SetLength(Pattern, LastHour);
  Text := '';
  I := 1;
  while I <= System.Length(Pattern) do
  begin
    case Pattern[I] of
      'H':
        Text := Text + Digits(Offset div 3600000, 2 - Ord(IsShort));
      'm':
        Text := Text + Digits(Minutes, 2);
      's':
        Text := Text + Digits(Seconds, 2);
      '''':
        { nothing }
    else
      Text := Text + Pattern[I];
    end;
    if (Pattern[I] = 'H') or (Pattern[I] = 'm') or (Pattern[I] = 's') then
      while (I < System.Length(Pattern)) and (Pattern[I + 1] = Pattern[I]) do
        Inc(I);
    Inc(I);
  end;
  Result := FPrefix + Text + FSuffix;
end;

{ --- what the data say --- }

{ Table is the name of a zone with : for /, or meta: and the name of a group of zones. Key is of two letters: l or s for
  a long or a short name, and g, s or d for the whole year, for standard and for daylight time }
function TZoneNames.NameIn(const Table, Key: RawByteString): UnicodeString;
begin
  Result := FindText('zone', FLocale, 'zoneStrings/' + Table + '/' + Key);
  if Result = kNoName then
    Result := '';
end;

function WithColons(const S: RawByteString): RawByteString;
var
  I: LongInt;
begin
  Result := S;
  for I := 1 to System.Length(Result) do
    if Result[I] = '/' then
      Result[I] := ':';
end;

{ as in 1983-10-30 09:00, in milliseconds since 1970 began }
function ParseTime(const S: RawByteString): Int64;

  function Number(At, Count: LongInt): LongInt;
  begin
    Result := 0;
    while (Count > 0) and (At <= System.Length(S)) do
    begin
      Result := Result * 10 + Ord(S[At]) - 48;
      Inc(At);
      Dec(Count);
    end;
  end;

begin
  Result := DayOfDate(Number(1, 4), Number(6, 2) - 1, Number(9, 2)) * kMsPerDay +
    (Number(12, 2) * 60 + Number(15, 2)) * 60000;
end;

function MetaZones(const Key: RawByteString): TResource;
begin
  Result := RootOf(OpenBundle('', 'metaZones')).Get(Key);
end;

{ getMetazoneID: to which group a zone belongs at a time. '' if there is none }
function TZoneNames.MetaZoneAt(const Zone: RawByteString; Time: Int64): RawByteString;
var
  List, Entry: TResource;
  I: LongInt;
  Start, Stop: Int64;
begin
  List := MetaZones('metazoneInfo').Get(WithColons(Zone));
  for I := 0 to List.Count - 1 do
  begin
    Entry := List.Item(I);
    { some groups are for all times, which begin with 1970 and end a minute before the year 10000 }
    Start := 0;
    Stop := ParseTime('9999-12-31 23:59');
    if Entry.Count = 3 then
    begin
      Start := ParseTime(Entry.Item(1).Ascii);
      Stop := ParseTime(Entry.Item(2).Ascii);
    end;
    if (Start <= Time) and (Time < Stop) then
      Exit(Entry.Item(0).Ascii);
  end;
  Result := '';
end;

function TZoneNames.DisplayName(const Zone, Key: RawByteString; Time: Int64): UnicodeString;
var
  MetaZone: RawByteString;
begin
  Result := NameIn(WithColons(Zone), Key);
  if Result <> '' then
    Exit;
  MetaZone := MetaZoneAt(Zone, Time);
  if MetaZone <> '' then
    Result := NameIn('meta:' + MetaZone, Key);
end;

{ --- places --- }

function RegionName(const Locale, Region: RawByteString): UnicodeString;
begin
  Result := FindText('region', Locale, 'Countries/' + Region);
  if Result = '' then
    Result := WideText(Region);
end;

{ getDefaultExemplarLocationName: Sao Paulo for America/Sao_Paulo }
function CityOf(const Zone: RawByteString): UnicodeString;
var
  At, I: LongInt;
begin
  Result := '';
  if System.Copy(Zone, 1, 4) = 'Etc/' then
    Exit;
  At := System.Length(Zone);
  while (At > 0) and (Zone[At] <> '/') do
    Dec(At);
  if At <= 1 then
    Exit;
  Result := WideText(System.Copy(Zone, At + 1, System.Length(Zone)));
  for I := 1 to System.Length(Result) do
    if Result[I] = '_' then
      Result[I] := ' ';
end;

{ the country of a zone, or '' }
function CountryOf(const Zone: RawByteString): RawByteString;
var
  Number: LongInt;
begin
  Result := '';
  Number := FindTimeZone(PAnsiChar(Zone), False);
  if Number = kNoZone then
    Exit;
  Result := System.Copy(RawByteString(TimeZoneRegion(Number)), 1, 2);
  if Result = '  ' then
    Result := '';
end;

{ getGenericLocationName: the country if it has only this zone or this is its main one, or else the city }
function TZoneNames.LocationName(const Zone: RawByteString): UnicodeString;
var
  Country, Primary: RawByteString;
begin
  Country := CountryOf(Zone);
  if Country = '' then
    Exit('');
  Primary := MetaZones('primaryZones').Get(Country).Ascii;
  if (Primary = Zone) or (Primary <> '') and (CanonicalTimeZone(Zone) = Primary) or
    (System.Length(CanonicalTimeZones(Country)) = 1) then
    Result := RegionName(FLocale, Country)
  else
    Result := CityOf(Zone);
  Result := FillPattern(FRegionFormat, [Result]);
end;

{ getReferenceZoneID: the zone that stands for a group in a country }
function ReferenceZone(const MetaZone, Region: RawByteString): RawByteString;
var
  Row: TResource;
begin
  Row := MetaZones('mapTimezones').Get(MetaZone);
  Result := '';
  if Region <> '' then
    Result := Row.Get(Region).Ascii;
  if Result = '' then
    Result := Row.Get('001').Ascii;
end;

{ for a zone that belongs to a group but has another time at the moment: Mountain Time (Phoenix) }
function TZoneNames.PartialLocationName(const Zone, MetaZone: RawByteString; const MetaName: UnicodeString):
  UnicodeString;
var
  Country: RawByteString;
begin
  Country := CountryOf(Zone);
  if (Country <> '') and (ReferenceZone(MetaZone, Country) = Zone) then
    Result := RegionName(FLocale, Country)
  else
    Result := CityOf(Zone);
  if (Result = '') and (Country = '') then
    Result := WideText(Zone);
  Result := FillPattern(FFallbackFormat, [Result, MetaName]);
end;

{ whether the clocks are not set for half a year before and after Time, so that the name for standard time does }
function TZoneNames.HasOneTime(Zone: LongInt; Time: Int64): Boolean;
const
  kRange = Int64(184) * kMsPerDay;
var
  Transition: Int64;
  Raw, Daylight: LongInt;
begin
  if Zone = kNoZone then
    Exit(True);
  if PreviousTransition(Zone, Time + 1, Transition) and (Time - Transition < kRange) then
  begin
    GetOffset(Zone, Transition - 1, Raw, Daylight);
    if Daylight <> 0 then
      Exit(False);
  end;
  if NextTransition(Zone, Time, Transition) and (Transition - Time < kRange) then
  begin
    GetOffset(Zone, Transition, Raw, Daylight);
    if Daylight <> 0 then
      Exit(False);
  end;
  Result := True;
end;

{ formatGenericNonLocationName }
function TZoneNames.GenericName(const Zone: RawByteString; const Clock: TClockZone; Time: Int64; IsLong: Boolean):
  UnicodeString;
var
  MetaZone, Golden: RawByteString;
  Raw, Daylight, Raw2, Daylight2: LongInt;
begin
  Result := NameIn(WithColons(Zone), kGenericKeys[IsLong]);
  if Result <> '' then
    Exit;
  MetaZone := MetaZoneAt(Zone, Time);
  if MetaZone = '' then
    Exit;
  Clock.Offsets(Time, Raw, Daylight);
  if (Daylight = 0) and HasOneTime(Clock.Zone, Time) then
  begin
    Result := DisplayName(Zone, kStandardKeys[IsLong], Time);
    { some languages have one name for both, which could mean either }
    if (Result <> '') and (Result <> NameIn('meta:' + MetaZone, kGenericKeys[IsLong])) then
      Exit;
  end;
  Result := NameIn('meta:' + MetaZone, kGenericKeys[IsLong]);
  if Result = '' then
    Exit;
  Golden := ReferenceZone(MetaZone, FRegion);
  if (Golden = '') or (Golden = Zone) then
    Exit;
  GetOffsetFromLocal(FindTimeZone(PAnsiChar(Golden), False), Time + Raw + Daylight, TLocalOption.kFormer,
    TLocalOption.kLatter, Raw2, Daylight2);
  if (Raw <> Raw2) or (Daylight <> Daylight2) then
    Result := PartialLocationName(Zone, MetaZone, Result);
end;

function TZoneNames.Name(const Clock: TClockZone; Time: Int64; Style: TZoneNameStyle): UnicodeString;
const
  kDaylightKeys: array[Boolean] of RawByteString = ('sd', 'ld');
var
  Zone: RawByteString;
  Raw, Daylight: LongInt;
  IsLong: Boolean;
begin
  Result := '';
  Clock.Offsets(Time, Raw, Daylight);
  IsLong := Style in [TZoneNameStyle.kSpecificLong, TZoneNameStyle.kOffsetLong, TZoneNameStyle.kGenericLong];
  if (Clock.Zone <> kNoZone) and not (Style in [TZoneNameStyle.kOffsetShort, TZoneNameStyle.kOffsetLong]) then
  begin
    Zone := CanonicalTimeZone(TimeZoneName(Clock.Zone));
    if Zone <> '' then
      if Style in [TZoneNameStyle.kGenericShort, TZoneNameStyle.kGenericLong] then
      begin
        Result := GenericName(Zone, Clock, Time, IsLong);
        if Result = '' then
          Result := LocationName(Zone);
      end
      else if Daylight <> 0 then
        Result := DisplayName(Zone, kDaylightKeys[IsLong], Time)
      else
        Result := DisplayName(Zone, kStandardKeys[IsLong], Time);
  end;
  if Result = '' then
    Result := OffsetName(Raw + Daylight, not IsLong);
end;

end.
