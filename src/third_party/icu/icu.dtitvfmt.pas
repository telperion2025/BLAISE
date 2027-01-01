{ icu.dtitvfmt - from one date to another, without saying twice what is the same for both: 3 to 5 March 2024. After
  dtitvfmt.cpp, dtitvinf.cpp and formattedval_iterimpl.cpp of ICU 78.3. Copyright (c) 2008 and later Unicode, Inc. and
  others. Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here: the original keeps the skeletons of a language in a hash table. If two of them are equally
  good, the first one in that table is taken, so their order there is worked out as well. }
unit icu.dtitvfmt;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.calendar_fields, icu.smpdtfmt, icu.uloc;

type
  { the largest thing in which two dates differ }
  TDateDifference = (kEra, kYear, kMonth, kDay, kAmPm, kHour, kMinute, kSecond, kMillisecond, kNone);

  { for one skeleton: a pattern for each difference }
  TIntervalPatterns = record
    Skeleton: RawByteString;
    { its place in the original's table }
    Slot: LongInt;
    Patterns: array[TDateDifference] of UnicodeString;
  end;

  TDateIntervalFormatter = class
  private type
    { the first half is for one date and the second one for the other. Without a first half, the second one is a pattern
      for both dates }
    TPatternPair = record
      First, Second: UnicodeString;
    end;
  private
    FLocale: TLocale;
    FSkeleton: UnicodeString;
    FFormatter: TDateFormatter;
    { of the language, in the order of their slots }
    FKnown: array of TIntervalPatterns;
    { how two whole dates are put together }
    FFallback: UnicodeString;
    { for a day and two times in it. FGlue says how they are put together }
    FDatePattern, FTimePattern, FGlue: UnicodeString;
    FPairs: array[TDateDifference] of TPatternPair;
    procedure Load;
    function Known(const Skeleton: RawByteString; Difference: TDateDifference): UnicodeString;
    function BestSkeleton(const Wanted: RawByteString; out Info: LongInt): RawByteString;
    function BestPattern(const Skeleton: UnicodeString): UnicodeString;
    procedure SplitPattern(Difference: TDateDifference; const Pattern: UnicodeString);
    function FindPattern(Difference: TDateDifference; const Wanted, Best: RawByteString; Info: LongInt;
      Extends: Boolean; out IsExtended: Boolean): Boolean;
    function FindPatterns(const DateSkeleton, TimeSkeleton: RawByteString): Boolean;
    procedure Prepare;
    procedure AppendRange(const F1, F2: TCalendarFields; var T: TWrittenDate);
    procedure AppendFallback(const F1, F2: TCalendarFields; IsSameDay: Boolean; var T: TWrittenDate);
  public
    { L can have a keyword hc. A skeleton is as in yMMMd }
    constructor Create(const L: TLocale; const Skeleton: UnicodeString; const Zone: TClockZone);
    destructor Destroy; override;
    { both are milliseconds since 1970 began. If they look the same, only one is written, and IsRange is False }
    function Format(Time1, Time2: Int64; const Zone: TClockZone): TWrittenDate;
  end;

implementation

uses
  icu.dtptngen, icu.number_format, icu.uresbund;

type
  { how many of each letter there are }
  TLetterCounts = array['A'..'z'] of LongInt;

function CountLetters(const Skeleton: RawByteString): TLetterCounts;
var
  I: LongInt;
begin
  FillChar(Result, SizeOf(Result), 0);
  for I := 1 to System.Length(Skeleton) do
    if Skeleton[I] in ['A'..'z'] then
      Inc(Result[Skeleton[I]]);
end;

function Has(const S: RawByteString; Letter: AnsiChar): Boolean;
begin
  Result := Pos(Letter, S) > 0;
end;

function IsLetter(C: UnicodeChar): Boolean;
begin
  Result := (C >= 'A') and (C <= 'Z') or (C >= 'a') and (C <= 'z');
end;

{ --- what a language has --- }

procedure TDateIntervalFormatter.Load;
const
  kSlots = 127;
var
  Used: array[0..kSlots - 1] of LongInt;
  Tables: TResources;
  Patterns: TResource;
  I, J, K, N, Slot: LongInt;
  Key, Letter: RawByteString;
  Difference: TDateDifference;
  Entry: TIntervalPatterns;

  { where uhash.cpp would put it }
  function SlotFor(const S: RawByteString): LongInt;
  var
    Hash: LongWord;
    I: LongInt;
  begin
    Hash := 0;
    for I := 1 to System.Length(S) do
      Hash := LongWord((QWord(Hash) * 37 + Ord(S[I])) and $FFFFFFFF);
    Hash := Hash and $7FFFFFFF;
    Result := (Hash xor $4000000) mod kSlots;
    while (Used[Result] >= 0) and (FKnown[Used[Result]].Skeleton <> S) do
      Result := (Result + LongInt(Hash mod (kSlots - 1)) + 1) mod kSlots;
  end;

begin
  FillChar(Used, SizeOf(Used), $FF);
  Tables := FindTables('', FLocale.DataName, 'calendar/' + PatternCalendar(FLocale) + '/intervalFormats');
  FFallback := '';
  N := 0;
  for I := 0 to High(Tables) do
    for J := 0 to Tables[I].Count - 1 do
    begin
      Key := Tables[I].Key(J);
      Patterns := Tables[I].Item(J);
      if Key = 'fallback' then
      begin
        if FFallback = '' then
          FFallback := Patterns.Text;
        Continue;
      end;
      if Patterns.Kind <> TResourceKind.kTable then
        Continue;
      for K := 0 to Patterns.Count - 1 do
      begin
        Letter := Patterns.Key(K);
        if System.Length(Letter) <> 1 then
          Continue;
        case Letter[1] of
          'G':
            Difference := TDateDifference.kEra;
          'y':
            Difference := TDateDifference.kYear;
          'M':
            Difference := TDateDifference.kMonth;
          'd':
            Difference := TDateDifference.kDay;
          'a', 'B':
            Difference := TDateDifference.kAmPm;
          'h', 'H':
            Difference := TDateDifference.kHour;
          'm':
            Difference := TDateDifference.kMinute;
        else
          Continue;
        end;
        Slot := SlotFor(Key);
        if Used[Slot] < 0 then
        begin
          { the original makes its table larger when it is half full. No language has so many }
          Used[Slot] := N;
          Inc(N);
          SetLength(FKnown, N);
          FKnown[N - 1].Skeleton := Key;
          FKnown[N - 1].Slot := Slot;
        end;
        if FKnown[Used[Slot]].Patterns[Difference] = '' then
          FKnown[Used[Slot]].Patterns[Difference] := Patterns.Item(K).Text;
      end;
    end;
  if FFallback = '' then
    FFallback := '{0} '#$2013' {1}';
  for I := 1 to N - 1 do
  begin
    Entry := FKnown[I];
    J := I - 1;
    while (J >= 0) and (FKnown[J].Slot > Entry.Slot) do
    begin
      FKnown[J + 1] := FKnown[J];
      Dec(J);
    end;
    FKnown[J + 1] := Entry;
  end;
end;

function TDateIntervalFormatter.Known(const Skeleton: RawByteString; Difference: TDateDifference): UnicodeString;
var
  I: LongInt;
begin
  for I := 0 to High(FKnown) do
    if FKnown[I].Skeleton = Skeleton then
      Exit(FKnown[I].Patterns[Difference]);
  Result := '';
end;

{ Info is 0 for exactly the one that is wanted, 1 if fields only have other widths, -1 if there are other fields, and 2
  if letters were replaced by others that mean nearly the same }
function TDateIntervalFormatter.BestSkeleton(const Wanted: RawByteString; out Info: LongInt): RawByteString;
const
  kDifferentField = $1000;
  kTextAndNumber = $100;
var
  I, Best, Distance, Difference: LongInt;
  Input: RawByteString;
  C: AnsiChar;
  IsReplaced: Boolean;
  Counts, Other: TLetterCounts;
begin
  Input := '';
  IsReplaced := False;
  for I := 1 to System.Length(Wanted) do
  begin
    IsReplaced := IsReplaced or (Wanted[I] in ['z', 'k', 'K', 'a', 'b']);
    case Wanted[I] of
      'z':
        Input := Input + 'v';
      'k':
        Input := Input + 'H';
      'K':
        Input := Input + 'h';
      'a', 'b':
        ; { left out }
    else
      Input := Input + Wanted[I];
    end;
  end;
  Counts := CountLetters(Input);
  Best := High(LongInt);
  Info := 0;
  Result := '';
  for I := 0 to High(FKnown) do
  begin
    Other := CountLetters(FKnown[I].Skeleton);
    Distance := 0;
    Difference := 1;
    for C := 'A' to 'z' do
      if Counts[C] <> Other[C] then
        if (Counts[C] = 0) or (Other[C] = 0) then
        begin
          Difference := -1;
          Inc(Distance, kDifferentField);
        end
        else if (C = 'M') and ((Counts[C] <= 2) <> (Other[C] <= 2)) then
          Inc(Distance, kTextAndNumber)
        else
          Inc(Distance, Abs(Counts[C] - Other[C]));
    if Distance < Best then
    begin
      Result := FKnown[I].Skeleton;
      Best := Distance;
      Info := Difference;
    end;
    if Distance = 0 then
    begin
      Info := 0;
      Break;
    end;
  end;
  if IsReplaced and (Info <> -1) then
    Info := 2;
end;

{ --- changing patterns --- }

{ whether Pattern shows nothing that is as small as this, so that nobody sees the difference }
function IsIgnored(const Pattern: UnicodeString; Difference: TDateDifference): Boolean;
const
  kLevels: array[TDateDifference] of LongInt = (0, 10, 20, 30, 40, 50, 60, 70, 80, 0);
var
  Items: TPatternItems;
  I, Level: LongInt;
begin
  Items := ParsePattern(Pattern);
  for I := 0 to High(Items) do
  begin
    case Items[I].Letter of
      #0:
        Continue;
      'G', 'O', 'V', 'X', 'Z', 'g', 'l', 'v', 'x', 'z':
        Level := 0;
      'U', 'Y', 'r', 'u', 'y':
        Level := 10;
      'D', 'L', 'M', 'Q', 'q', 'w':
        Level := 20;
      'E', 'F', 'W', 'c', 'd', 'e':
        Level := 30;
      'A', 'a':
        Level := 40;
      'H', 'K', 'h', 'k':
        Level := 50;
      'm':
        Level := 60;
      's':
        Level := 70;
      'S':
        Level := 80;
    else
      Level := -1;
    end;
    if kLevels[Difference] <= Level then
      Exit(False);
  end;
  Result := True;
end;

{ findReplaceInPattern: not in quotes }
procedure ReplaceInPattern(var Pattern: UnicodeString; const Old, New_: UnicodeString);
var
  Result: UnicodeString;
  I: LongInt;
  InQuotes: Boolean;
begin
  Result := '';
  InQuotes := False;
  I := 1;
  while I <= System.Length(Pattern) do
    if not InQuotes and (System.Copy(Pattern, I, System.Length(Old)) = Old) then
    begin
      Result := Result + New_;
      Inc(I, System.Length(Old));
    end
    else
    begin
      if Pattern[I] = '''' then
        InQuotes := not InQuotes;
      Result := Result + Pattern[I];
      Inc(I);
    end;
  Pattern := Result;
end;

{ adjustFieldWidth: makes the fields of a pattern as wide as they are in Wanted }
function AdjustWidths(const Wanted, Best: RawByteString; const Pattern: UnicodeString; Info: LongInt): UnicodeString;
var
  Counts, Other: TLetterCounts;
  Items: TPatternItems;
  I, Count: LongInt;
  C: AnsiChar;
begin
  Counts := CountLetters(Wanted);
  Other := CountLetters(Best);
  Result := Pattern;
  if Info = 2 then
  begin
    if Has(Wanted, 'z') then
      ReplaceInPattern(Result, 'v', 'z');
    if Has(Wanted, 'K') then
      ReplaceInPattern(Result, 'h', 'K');
    if Has(Wanted, 'k') then
      ReplaceInPattern(Result, 'H', 'k');
    if Has(Wanted, 'b') then
      ReplaceInPattern(Result, 'a', 'b');
  end;
  if (Pos('a', Result) > 0) and (Other['a'] = 0) then
    Other['a'] := 1;
  if (Pos('b', Result) > 0) and (Other['b'] = 0) then
    Other['b'] := 1;
  Items := ParsePattern(Result);
  Result := '';
  for I := 0 to High(Items) do
  begin
    C := Items[I].Letter;
    if C = #0 then
    begin
      Result := Result + Items[I].Text;
      Continue;
    end;
    Count := Items[I].Count;
    if C = 'L' then
      C := 'M';
    if (Other[C] = Count) and (Counts[C] > Count) then
      Count := Counts[C];
    Result := Result + StringOfChar(UnicodeChar(Items[I].Letter), Count);
  end;
end;

{ splitPatternInto2Part: the second half begins where a letter comes again }
procedure TDateIntervalFormatter.SplitPattern(Difference: TDateDifference; const Pattern: UnicodeString);
var
  Items: TPatternItems;
  Seen: set of AnsiChar;
  I, J: LongInt;
begin
  Items := ParsePattern(Pattern);
  Seen := [];
  I := 0;
  while (I <= High(Items)) and ((Items[I].Letter = #0) or not (Items[I].Letter in Seen)) do
  begin
    Include(Seen, Items[I].Letter);
    Inc(I);
  end;
  FPairs[Difference].First := '';
  FPairs[Difference].Second := '';
  for J := 0 to High(Items) do
    if J < I then
      FPairs[Difference].First := FPairs[Difference].First + Items[J].Text +
        StringOfChar(UnicodeChar(Items[J].Letter), Items[J].Count)
    else
      FPairs[Difference].Second := FPairs[Difference].Second + Items[J].Text +
        StringOfChar(UnicodeChar(Items[J].Letter), Items[J].Count);
end;

{ --- finding a pattern for each difference --- }

function TDateIntervalFormatter.BestPattern(const Skeleton: UnicodeString): UnicodeString;
var
  Generator: TDateTimePatternGenerator;
begin
  Generator := TDateTimePatternGenerator.Create(FLocale);
  Result := Generator.BestPattern(Skeleton);
  Generator.Free;
end;

{ setIntervalPattern. With Extends a skeleton may get the field in which the dates differ: MMMd becomes yMMMd if they
  are in different years }
function TDateIntervalFormatter.FindPattern(Difference: TDateDifference; const Wanted, Best: RawByteString;
  Info: LongInt; Extends: Boolean; out IsExtended: Boolean): Boolean;
const
  kLetters: array[TDateDifference] of AnsiChar = ('G', 'y', 'M', 'd', 'a', 'h', 'm', 's', 'S', ' ');
var
  Pattern: UnicodeString;
  Found, Skeleton, Longer: RawByteString;
begin
  Result := False;
  IsExtended := False;
  Found := Best;
  Skeleton := Wanted;
  Pattern := Known(Best, Difference);
  if Pattern = '' then
  begin
    if IsIgnored(UnicodeString(Best), Difference) then
      Exit;
    if Difference = TDateDifference.kAmPm then
    begin
      { a difference in hours is as good }
      Pattern := Known(Best, TDateDifference.kHour);
      if Pattern <> '' then
        SplitPattern(Difference, AdjustWidths(Wanted, Best, Pattern, Info));
      Exit;
    end;
    if Extends then
    begin
      IsExtended := True;
      Longer := kLetters[Difference] + Best;
      Pattern := Known(Longer, Difference);
      if (Pattern = '') and (Info = 0) then
      begin
        Longer := BestSkeleton(Longer, Info);
        if (Longer <> '') and (Info <> -1) then
        begin
          Pattern := Known(Longer, Difference);
          Found := Longer;
        end;
      end;
    end;
  end;
  if Pattern = '' then
    Exit;
  if Info <> 0 then
    Pattern := AdjustWidths(Skeleton, Found, Pattern, Info);
  SplitPattern(Difference, Pattern);
  Result := IsExtended;
end;

{ setSeparateDateTimePtn. False if nothing in the language comes near enough }
function TDateIntervalFormatter.FindPatterns(const DateSkeleton, TimeSkeleton: RawByteString): Boolean;
var
  Wanted, Best: RawByteString;
  Info: LongInt;
  IsExtended: Boolean;
begin
  Wanted := TimeSkeleton;
  if Wanted = '' then
    Wanted := DateSkeleton;
  Best := BestSkeleton(Wanted, Info);
  if Best = '' then
    Exit(False);
  if DateSkeleton <> '' then
    FDatePattern := BestPattern(UnicodeString(DateSkeleton));
  if TimeSkeleton <> '' then
    FTimePattern := BestPattern(UnicodeString(TimeSkeleton));
  if Info = -1 then
    Exit(False);
  if TimeSkeleton = '' then
  begin
    FindPattern(TDateDifference.kDay, Wanted, Best, Info, True, IsExtended);
    if FindPattern(TDateDifference.kMonth, Wanted, Best, Info, True, IsExtended) then
    begin
      Wanted := 'M' + Wanted;
      Best := 'M' + Best;
    end;
    FindPattern(TDateDifference.kYear, Wanted, Best, Info, True, IsExtended);
    FindPattern(TDateDifference.kEra, Wanted, Best, Info, True, IsExtended);
  end
  else
  begin
    FindPattern(TDateDifference.kMinute, Wanted, Best, Info, False, IsExtended);
    FindPattern(TDateDifference.kHour, Wanted, Best, Info, False, IsExtended);
    FindPattern(TDateDifference.kAmPm, Wanted, Best, Info, False, IsExtended);
  end;
  Result := True;
end;

{ getDateTimeSkeleton: which letters are for the date and which for the time, and the same with fewer widths, as the
  data have them }
procedure SplitSkeleton(const Skeleton: RawByteString; out Date, PlainDate, Time, PlainTime: RawByteString);
var
  I: LongInt;
  Counts: TLetterCounts;
  Hour: AnsiChar;

  function Some(Letter: AnsiChar; Count: LongInt): RawByteString;
  begin
    Result := StringOfChar(Letter, Count);
  end;

  function Least(A, B: LongInt): LongInt;
  begin
    if A < B then
      Result := A
    else
      Result := B;
  end;

begin
  Date := '';
  PlainDate := '';
  Time := '';
  PlainTime := '';
  Hour := #0;
  for I := 1 to System.Length(Skeleton) do
    case Skeleton[I] of
      'E', 'd', 'M', 'y':
        Date := Date + Skeleton[I];
      'G', 'Y', 'u', 'Q', 'q', 'L', 'l', 'W', 'w', 'D', 'F', 'g', 'e', 'c', 'U', 'r':
        begin
          Date := Date + Skeleton[I];
          PlainDate := PlainDate + Skeleton[I];
        end;
      'h', 'H', 'k', 'K':
        begin
          Time := Time + Skeleton[I];
          if Hour = #0 then
            Hour := Skeleton[I];
        end;
      'm', 'z', 'v':
        Time := Time + Skeleton[I];
      'a', 'V', 'Z', 'j', 's', 'S', 'A', 'b', 'B':
        begin
          Time := Time + Skeleton[I];
          PlainTime := PlainTime + Skeleton[I];
        end;
    end;
  Counts := CountLetters(Skeleton);
  PlainDate := PlainDate + Some('y', Counts['y']);
  { two letters ask for two digits, which the plain wish does not keep }
  if Counts['M'] in [1, 2] then
    PlainDate := PlainDate + 'M'
  else
    PlainDate := PlainDate + Some('M', Least(Counts['M'], 5));
  if Counts['E'] > 3 then
    PlainDate := PlainDate + Some('E', Least(Counts['E'], 5))
  else if Counts['E'] > 0 then
    PlainDate := PlainDate + 'E';
  if Counts['d'] > 0 then
    PlainDate := PlainDate + 'd';
  if Hour <> #0 then
    PlainTime := PlainTime + Hour;
  if Counts['m'] > 0 then
    PlainTime := PlainTime + 'm';
  if Counts['z'] > 0 then
    PlainTime := PlainTime + 'z';
  if Counts['v'] > 0 then
    PlainTime := PlainTime + 'v';
end;

{ initializePattern }
procedure TDateIntervalFormatter.Prepare;
var
  Skeleton: RawByteString;
  Date, PlainDate, Time, PlainTime: RawByteString;
  Pattern: UnicodeString;
  Longer: UnicodeString;
  I: LongInt;
  IsFound: Boolean;

  { normalizeHourMetacharacters: one letter for the hour as this language has it, and one for the part of the day }
  function NormalizeHours(const S: RawByteString): RawByteString;
  var
    I, HourAt, HourCount, PeriodCount: LongInt;
    Hour, Period, C: AnsiChar;
    Items: TPatternItems;
    HasSmallB, HasBigB: Boolean;
    Text: RawByteString;
  begin
    Result := S;
    HourAt := 0;
    HourCount := 0;
    PeriodCount := 0;
    Period := #0;
    for I := 1 to System.Length(S) do
      if S[I] in ['j', 'J', 'C', 'h', 'H', 'k', 'K'] then
      begin
        if HourAt = 0 then
          HourAt := I;
        Inc(HourCount);
      end
      else if S[I] in ['a', 'b', 'B'] then
      begin
        if Period = #0 then
          Period := S[I];
        Inc(PeriodCount);
      end
      else if (HourAt > 0) and (Period <> #0) then
        Break;
    if HourAt = 0 then
      Exit;
    Items := ParsePattern(BestPattern(UnicodeString(S[HourAt])));
    Hour := 'H';
    HasSmallB := False;
    HasBigB := False;
    for I := 0 to High(Items) do
      case Items[I].Letter of
        'h', 'K', 'k':
          Hour := Items[I].Letter;
        'b':
          HasSmallB := True;
        'B':
          HasBigB := True;
      end;
    if HasSmallB then
      Period := 'b'
    else if HasBigB then
      Period := 'B'
    else if Period = #0 then
      Period := 'a';
    Text := Hour;
    if Hour in ['h', 'K'] then
      if (PeriodCount >= 5) or (HourCount >= 5) then
        Text := Text + StringOfChar(Period, 5)
      else if (PeriodCount >= 3) or (HourCount >= 3) then
        Text := Text + StringOfChar(Period, 3)
      else
        Text := Text + Period;
    { the first hours are replaced, and the first parts of the day go }
    Result := '';
    I := 1;
    while I <= System.Length(S) do
    begin
      C := S[I];
      if I = HourAt then
        Result := Result + Text
      else if (I > HourAt) and (I < HourAt + HourCount) then
        { gone }
      else if (C in ['a', 'b', 'B']) and (PeriodCount > 0) then
        Dec(PeriodCount)
      else
        Result := Result + C;
      Inc(I);
    end;
  end;

  { a pattern for two dates that differ in something that nobody asked for }
  procedure SetWhole(Difference: TDateDifference; const Skeleton: UnicodeString);
  begin
    FPairs[Difference].First := '';
    FPairs[Difference].Second := BestPattern(Skeleton);
  end;

  { the date once, and then two times }
  procedure AddDate(Difference: TDateDifference);
  begin
    if FPairs[Difference].First <> '' then
      SplitPattern(Difference, FillPattern(FGlue, [FPairs[Difference].First + FPairs[Difference].Second, Pattern]));
  end;

begin
  Skeleton := '';
  for I := 1 to System.Length(FSkeleton) do
    Skeleton := Skeleton + AnsiChar(Ord(FSkeleton[I]));
  SplitSkeleton(NormalizeHours(Skeleton), Date, PlainDate, Time, PlainTime);
  if (Date <> '') and (Time <> '') then
    FGlue := FindResource('', FLocale.DataName, 'calendar/gregorian/DateTimePatterns').Item(8).Text;
  IsFound := FindPatterns(PlainDate, PlainTime);
  if Time = '' then
    Exit;
  if Date = '' then
  begin
    { only a time was asked for, but it is of different days }
    Longer := 'yMd' + UnicodeString(Time);
    SetWhole(TDateDifference.kDay, Longer);
    FPairs[TDateDifference.kMonth] := FPairs[TDateDifference.kDay];
    FPairs[TDateDifference.kYear] := FPairs[TDateDifference.kDay];
    SetWhole(TDateDifference.kEra, 'G' + Longer);
    Exit;
  end;
  if not IsFound then
    Exit;
  Longer := FSkeleton;
  if not Has(Date, 'd') then
  begin
    Longer := 'd' + Longer;
    SetWhole(TDateDifference.kDay, Longer);
  end;
  if not Has(Date, 'M') then
  begin
    Longer := 'M' + Longer;
    SetWhole(TDateDifference.kMonth, Longer);
  end;
  if not Has(Date, 'y') then
  begin
    Longer := 'y' + Longer;
    SetWhole(TDateDifference.kYear, Longer);
  end;
  if not Has(Date, 'G') then
  begin
    Longer := 'G' + Longer;
    SetWhole(TDateDifference.kEra, Longer);
  end;
  if FGlue = '' then
    Exit;
  Pattern := BestPattern(UnicodeString(Date));
  AddDate(TDateDifference.kAmPm);
  AddDate(TDateDifference.kHour);
  AddDate(TDateDifference.kMinute);
end;

constructor TDateIntervalFormatter.Create(const L: TLocale; const Skeleton: UnicodeString; const Zone: TClockZone);
begin
  inherited Create;
  FLocale := L;
  FSkeleton := Skeleton;
  FFormatter := TDateFormatter.Create(L, BestPattern(Skeleton), True);
  FFormatter.Zone := Zone;
  Load;
  Prepare;
end;

destructor TDateIntervalFormatter.Destroy;
begin
  FFormatter.Free;
  inherited Destroy;
end;

{ --- writing --- }

{ the text before, between and behind the places 0 and 1 of a pattern. IsSwapped if place 1 comes first }
procedure SplitGlue(const Glue: UnicodeString; out Before, Between, Behind: UnicodeString; out IsSwapped: Boolean);
var
  At0, At1, First, Second: LongInt;
begin
  At0 := Pos('{0}', Glue);
  At1 := Pos('{1}', Glue);
  IsSwapped := At1 < At0;
  First := At0;
  Second := At1;
  if IsSwapped then
  begin
    First := At1;
    Second := At0;
  end;
  { FillPattern takes away the quotes }
  Before := FillPattern(System.Copy(Glue, 1, First - 1), []);
  Between := FillPattern(System.Copy(Glue, First + 3, Second - First - 3), []);
  Behind := FillPattern(System.Copy(Glue, Second + 3, System.Length(Glue)), []);
end;

{ fallbackFormatRange: two whole dates }
procedure TDateIntervalFormatter.AppendRange(const F1, F2: TCalendarFields; var T: TWrittenDate);
var
  Before, Between, Behind: UnicodeString;
  IsSwapped: Boolean;
begin
  SplitGlue(FFallback, Before, Between, Behind, IsSwapped);
  T.Append(Before, #0);
  if IsSwapped then
    FFormatter.Append(F2, T)
  else
    FFormatter.Append(F1, T);
  T.Append(Between, #0);
  if IsSwapped then
    FFormatter.Append(F1, T)
  else
    FFormatter.Append(F2, T);
  T.Append(Behind, #0);
  T.IsRange := True;
end;

{ fallbackFormat }
procedure TDateIntervalFormatter.AppendFallback(const F1, F2: TCalendarFields; IsSameDay: Boolean; var T: TWrittenDate);
var
  Before, Between, Behind, Whole: UnicodeString;
  IsSwapped: Boolean;
begin
  if not IsSameDay or (FDatePattern = '') or (FTimePattern = '') then
  begin
    AppendRange(F1, F2, T);
    Exit;
  end;
  Whole := FFormatter.Pattern;
  SplitGlue(FGlue, Before, Between, Behind, IsSwapped);
  T.Append(Before, #0);
  if IsSwapped then
  begin
    FFormatter.Pattern := FDatePattern;
    FFormatter.Append(F1, T);
  end
  else
  begin
    FFormatter.Pattern := FTimePattern;
    AppendRange(F1, F2, T);
  end;
  T.Append(Between, #0);
  if IsSwapped then
  begin
    FFormatter.Pattern := FTimePattern;
    AppendRange(F1, F2, T);
  end
  else
  begin
    FFormatter.Pattern := FDatePattern;
    FFormatter.Append(F1, T);
  end;
  T.Append(Behind, #0);
  FFormatter.Pattern := Whole;
end;

function LargestDifference(const F1, F2: TCalendarFields): TDateDifference;
begin
  if F1.Era <> F2.Era then
    Result := TDateDifference.kEra
  else if F1.Year <> F2.Year then
    Result := TDateDifference.kYear
  else if F1.Month <> F2.Month then
    Result := TDateDifference.kMonth
  else if F1.Day <> F2.Day then
    Result := TDateDifference.kDay
  else if (F1.Hour >= 12) <> (F2.Hour >= 12) then
    Result := TDateDifference.kAmPm
  else if F1.Hour <> F2.Hour then
    Result := TDateDifference.kHour
  else if F1.Minute <> F2.Minute then
    Result := TDateDifference.kMinute
  else if F1.Second <> F2.Second then
    Result := TDateDifference.kSecond
  else if F1.Millisecond <> F2.Millisecond then
    Result := TDateDifference.kMillisecond
  else
    Result := TDateDifference.kNone;
end;

{ addOverlapSpans: what is there twice belongs to the first date and then to the second one. All between the first and
  the last of such fields does, too }
procedure FindRanges(var T: TWrittenDate);
var
  I, J: LongInt;

  procedure Widen(var R: TDateSpan; const S: TDateSpan);
  begin
    if S.Start < R.Start then
      R.Start := S.Start;
    if S.Limit > R.Limit then
      R.Limit := S.Limit;
  end;

begin
  for I := 0 to 1 do
  begin
    T.Ranges[I].Letter := #0;
    T.Ranges[I].Start := High(LongInt);
    T.Ranges[I].Limit := 0;
  end;
  for I := 0 to High(T.Spans) do
    for J := I + 1 to High(T.Spans) do
      if T.Spans[I].Letter = T.Spans[J].Letter then
      begin
        Widen(T.Ranges[0], T.Spans[I]);
        Widen(T.Ranges[1], T.Spans[J]);
        Break;
      end;
  T.IsRange := T.Ranges[0].Start < High(LongInt);
end;

{ formatImpl and formatToValue }
function TDateIntervalFormatter.Format(Time1, Time2: Int64; const Zone: TClockZone): TWrittenDate;
var
  F1, F2: TCalendarFields;
  Difference: TDateDifference;
  Whole: UnicodeString;
  IsSameDay: Boolean;
  Swapped: TDateSpan;
begin
  Result.Clear;
  FFormatter.Zone := Zone;
  F1 := FFormatter.FieldsAt(Time1);
  F2 := FFormatter.FieldsAt(Time2);
  Difference := LargestDifference(F1, F2);
  IsSameDay := Difference >= TDateDifference.kAmPm;
  Whole := FFormatter.Pattern;
  if Difference = TDateDifference.kNone then
    FFormatter.Append(F1, Result)
  else if (FPairs[Difference].First = '') and (FPairs[Difference].Second = '') then
  begin
    if IsIgnored(Whole, Difference) then
      FFormatter.Append(F1, Result)
    else
      AppendFallback(F1, F2, IsSameDay, Result);
  end
  else if FPairs[Difference].First = '' then
  begin
    FFormatter.Pattern := FPairs[Difference].Second;
    AppendFallback(F1, F2, IsSameDay, Result);
  end
  else
  begin
    FFormatter.Pattern := FPairs[Difference].First;
    FFormatter.Append(F1, Result);
    if FPairs[Difference].Second <> '' then
    begin
      FFormatter.Pattern := FPairs[Difference].Second;
      FFormatter.Append(F2, Result);
    end;
    Result.IsRange := True;
  end;
  FFormatter.Pattern := Whole;
  if not Result.IsRange then
    Exit;
  FindRanges(Result);
  { some languages could write the second date first }
  if (FPairs[Difference].First = '') and (Pos('{1}', FFallback) < Pos('{0}', FFallback)) then
  begin
    Swapped := Result.Ranges[0];
    Result.Ranges[0] := Result.Ranges[1];
    Result.Ranges[1] := Swapped;
  end;
end;

end.
