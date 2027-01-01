{ v8.js_locale - Intl.Locale, and the lists that Intl.supportedValuesOf gives. After Chromium 150's v8/src/objects/
  js-locale.h and .cc, and parts of intl-objects.cc. Copyright 2018 the V8 project authors. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: the object keeps only its tag, which is taken apart again for each question. }
unit v8.js_locale;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}

interface

uses
  v8.builtins, v8.objects;

type
  { what the methods and getters of a prototype ask for, in the order that V8 adds them to it }
  TLocaleQuestion = (kToString, kMaximize, kMinimize, kLanguage, kScript, kRegion, kBaseName, kCalendar, kCaseFirst,
    kCollation, kFirstDayOfWeek, kHourCycle, kNumeric, kNumberingSystem, kGetCalendars, kGetCollations,
    kGetHourCycles, kGetNumberingSystems, kGetTimeZones, kGetTextInfo, kGetWeekInfo, kVariants);

const
  { those that are called. The others are read }
  kLocaleMethods = [TLocaleQuestion.kToString..TLocaleQuestion.kMinimize,
    TLocaleQuestion.kGetCalendars..TLocaleQuestion.kGetWeekInfo];
  { as scripts call them }
  kLocaleNames: array[TLocaleQuestion] of PAnsiChar = ('toString', 'maximize', 'minimize', 'language', 'script',
    'region', 'baseName', 'calendar', 'caseFirst', 'collation', 'firstDayOfWeek', 'hourCycle', 'numeric',
    'numberingSystem', 'getCalendars', 'getCollations', 'getHourCycles', 'getNumberingSystems', 'getTimeZones',
    'getTextInfo', 'getWeekInfo', 'variants');

function LocaleConstructor(const A: TArguments): TTagged;
{ V is the receiver }
function AskLocale(V: TTagged; Question: TLocaleQuestion): TTagged;
{ Intl.supportedValuesOf(key) }
function SupportedValuesOf(const A: TArguments): TTagged;

implementation

uses
  icu.calendar, icu.number_format, icu.uloc, icu.uresbund, v8.contexts, v8.intl_objects, v8.isolate, v8.js_objects,
  v8.message_template, v8.object_, v8.option_utils, v8.roots, v8.string_;

{ --- the constructor --- }

type
  { a part of the tag that an option replaces }
  TPart = (kLanguage, kScript, kRegion, kVariants);

const
  kPartNames: array[TPart] of PAnsiChar = ('language', 'script', 'region', 'variants');

{ a new string with the tag in its canonical form. False if it is none }
function Canonical(V: TTagged; out Tag: TTagged): Boolean;
var
  L: TLocale;
  Text: RawByteString;
begin
  Text := ToUtf8(V);
  Result := ParseLocale(Text, L);
  if not Result then
    Exit;
  CanonicalizeLocale(L);
  Tag := StringFromUtf8(L.Tag);
end;

{ puts Value in the place of one part. False if it cannot stand there }
function ReplacePart(var Tag: TTagged; Part: TPart; Value: TTagged): Boolean;
var
  L: TLocale;
  Text, One: RawByteString;
  I, J: LongInt;
begin
  ParseLocale(ToUtf8(Tag), L);
  Text := ToUtf8(Value);
  case Part of
    TPart.kLanguage:
      begin
        Result := IsLanguageSubtag(Text);
        L.Language := LowerAscii(Text);
        if L.Language = 'und' then
          L.Language := '';
      end;
    TPart.kScript:
      begin
        Result := IsScriptSubtag(Text);
        if Result then
          L.Script := UpperAscii(Text[1]) + LowerAscii(System.Copy(Text, 2, 3));
      end;
    TPart.kRegion:
      begin
        Result := IsRegionSubtag(Text);
        L.Region := UpperAscii(Text);
      end;
  else
    L.Variants := SplitText(LowerAscii(Text), '-');
    Result := True;
    for One in L.Variants do
      if not IsVariantSubtag(One) then
        Result := False;
    for I := 0 to High(L.Variants) do
      for J := 0 to I - 1 do
        if L.Variants[I] = L.Variants[J] then
          Result := False;
  end;
  if Result then
    Tag := StringFromUtf8(L.Tag);
end;

{ sets a keyword. False if Value cannot be one. A Name that is not nil is used instead of it }
function ReplaceKeyword(var Tag: TTagged; const Key: RawByteString; Value: TTagged; Name: PAnsiChar): Boolean;
const
  kDays: array[0..7] of RawByteString = ('sun', 'mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun');
var
  L: TLocale;
  Text: RawByteString;
begin
  ParseLocale(ToUtf8(Tag), L);
  if Name <> nil then
    Text := Name
  else
    Text := ToUtf8(Value);
  if (Key = 'fw') and (Length(Text) = 1) and (Text[1] in ['0'..'7']) then
    Text := kDays[Ord(Text[1]) - 48];
  Result := IsTypeSequence(Text);
  if not Result then
    Exit;
  Text := LowerAscii(Text);
  L.SetKeyword(Key, Text);
  Tag := StringFromUtf8(L.Tag);
end;

procedure ThrowBad;
begin
  ThrowRangeError(TMessageTemplate.kLocaleBadParameters);
end;

function NewLocale(Map, Tag: TTagged): TTagged;
var
  H: TIntlHeader;
begin
  FillChar(H, SizeOf(H), 0);
  H.Kind := TIntlKind.kLocale;
  Result := NewIntlObject(Map, H, SizeOf(H));
  IntlExtra(Result)^ := Tag;
end;

function LocaleConstructor(const A: TArguments): TTagged;
const
  kCycles: array[0..3] of PAnsiChar = ('h11', 'h12', 'h23', 'h24');
  kFirsts: array[0..2] of PAnsiChar = ('upper', 'lower', 'false');
var
  Map, Tag, Options, V: TTagged;
  Part: TPart;
  I: LongInt;

  { an option with any value of letters and digits }
  procedure ReadWord(Name: PAnsiChar; const Key: ShortString);
  begin
    V := GetStringOption(Options, Name);
    if (V <> UndefinedValue) and not ReplaceKeyword(Tag, Key, V, nil) then
      ThrowBad;
  end;

begin
  Map := MapForNew(A, 'Intl.Locale', True);
  Tag := A[0];
  if not IsString(Tag) and not IsReceiver(Tag) then
    ThrowTypeError(TMessageTemplate.kLocaleNotEmpty);
  if IsIntl(Tag, TIntlKind.kLocale) then
    Tag := IntlExtra(Tag)^
  else
    Tag := v8.object_.ToString(Tag);
  Options := CoerceOptionsToObject(A[1], 'Intl.Locale');
  if Chars(Tag).Length = 0 then
    ThrowRangeError(TMessageTemplate.kLocaleNotEmpty);
  if not Canonical(Tag, Tag) then
    ThrowBad;
  for Part := Low(TPart) to High(TPart) do
  begin
    V := GetStringOption(Options, kPartNames[Part]);
    if (V <> UndefinedValue) and not ReplacePart(Tag, Part, V) then
      ThrowBad;
  end;
  ReadWord('calendar', 'ca');
  ReadWord('collation', 'co');
  ReadWord('firstDayOfWeek', 'fw');
  I := GetStringOption(Options, 'hourCycle', 'locale', kCycles, -2);
  if I >= 0 then
    ReplaceKeyword(Tag, 'hc', 0, kCycles[I]);
  I := GetStringOption(Options, 'caseFirst', 'locale', kFirsts, -2);
  if I >= 0 then
    ReplaceKeyword(Tag, 'kf', 0, kFirsts[I]);
  I := GetBoolOption(Options, 'numeric');
  if I = 0 then
    ReplaceKeyword(Tag, 'kn', 0, 'false')
  else if I = 1 then
    ReplaceKeyword(Tag, 'kn', 0, 'true');
  ReadWord('numberingSystem', 'nu');
  { the options may have been old names }
  if not Canonical(Tag, Tag) then
    ThrowBad;
  Result := NewLocale(Map, Tag);
end;

{ --- the methods --- }

function StringOrUndefined(const S: RawByteString): TTagged;
begin
  if S = '' then
    Result := UndefinedValue
  else
    Result := StringFromUtf8(S);
end;

function ArrayOfTexts(const List: TTexts): TTagged;
var
  I: LongInt;
begin
  Result := NewParts(Length(List));
  for I := 0 to High(List) do
    SetPart(Result, I, StringFromUtf8(List[I]));
end;

function KeywordOrUndefined(const L: TLocale; const Key: RawByteString): TTagged;
var
  Value: RawByteString;
begin
  if not L.Keyword(Key, Value) then
    Exit(UndefinedValue);
  { a key alone means yes }
  if Value <> '' then
    Result := StringFromUtf8(Value)
  else if Key = 'kf' then
    Result := EmptyString
  else
    Result := AsciiString('true');
end;

function TextInfo(const L: TLocale): TTagged;
begin
  Result := NewPlainObject;
  if IsRightToLeft(L) then
    AddText(Result, 'direction', PAnsiChar('rtl'))
  else
    AddText(Result, 'direction', PAnsiChar('ltr'));
end;

function WeekInfo(const L: TLocale): TTagged;
var
  Info: TWeekInfo;
  Day, Count: LongInt;
  Weekend: TTagged;

  { ICU counts from Sunday as 1, and scripts from Monday as 1 }
  function ToMonday(D: LongInt): LongInt;
  begin
    Result := (D + 5) mod 7 + 1;
  end;

  function IsWeekend(D: LongInt): Boolean;
  begin
    if Info.WeekendStart <= Info.WeekendStop then
      Result := (D >= Info.WeekendStart) and (D <= Info.WeekendStop)
    else
      Result := (D >= Info.WeekendStart) or (D <= Info.WeekendStop);
  end;

begin
  Info := WeekInfoOf(L);
  Result := NewPlainObject;
  AddValue(Result, 'firstDay', ToMonday(Info.FirstDay));
  Count := 0;
  for Day := 1 to 7 do
    if IsWeekend(Day) then
      Inc(Count);
  Weekend := NewParts(Count);
  Count := 0;
  { from Monday on }
  for Day := 1 to 7 do
    if IsWeekend(Day mod 7 + 1) then
    begin
      SetPart(Weekend, Count, Smi(Day));
      Inc(Count);
    end;
  AddValue(Result, 'weekend', Weekend);
end;

{ one that was made by another one has all of its keywords }
function LikelyLocale(L: TLocale; IsMore: Boolean): TTagged;
begin
  if IsMore then
    AddLikelySubtags(L)
  else
    MinimizeSubtags(L);
  Result := NewLocale(InitialMap(Native(TNativeSlot.sIntlLocale)), StringFromUtf8(L.Tag));
end;

{ what the tag says, or otherwise what is usual there }
function ListFor(const L: TLocale; const Key: RawByteString; Question: TLocaleQuestion): TTagged;
const
  kCycles: array[THourCycle] of RawByteString = ('', 'h11', 'h12', 'h23', 'h24');
var
  List: TTexts;
  Value: RawByteString;
begin
  List := nil;
  if L.Keyword(Key, Value) and (Value <> '') then
  begin
    SetLength(List, 1);
    List[0] := Value;
  end
  else
    case Question of
      TLocaleQuestion.kGetCalendars: List := UsualCalendars(L);
      TLocaleQuestion.kGetCollations: List := CollationsOf(L.DataName);
      TLocaleQuestion.kGetHourCycles:
        begin
          SetLength(List, 1);
          List[0] := kCycles[UsualHourCycle(L)];
        end;
    else
      SetLength(List, 1);
      List[0] := NumberingSystemOf(L.DataName, 'default');
    end;
  Result := ArrayOfTexts(List);
end;

function Answer(Tag: TTagged; Question: TLocaleQuestion): TTagged;
var
  L: TLocale;
  Text, One: RawByteString;
begin
  ParseLocale(ToUtf8(Tag), L);
  case Question of
    TLocaleQuestion.kLanguage:
      begin
        Text := L.Language;
        if Text = '' then
          Text := 'und';
        Result := StringFromUtf8(Text);
      end;
    TLocaleQuestion.kScript: Result := StringOrUndefined(L.Script);
    TLocaleQuestion.kRegion: Result := StringOrUndefined(L.Region);
    TLocaleQuestion.kVariants:
      begin
        Text := '';
        for One in L.Variants do
        begin
          if Text <> '' then
            Text := Text + '-';
          Text := Text + One;
        end;
        Result := StringOrUndefined(Text);
      end;
    TLocaleQuestion.kBaseName: Result := StringFromUtf8(L.BaseName);
    TLocaleQuestion.kCalendar: Result := KeywordOrUndefined(L, 'ca');
    TLocaleQuestion.kCaseFirst: Result := KeywordOrUndefined(L, 'kf');
    TLocaleQuestion.kCollation: Result := KeywordOrUndefined(L, 'co');
    TLocaleQuestion.kFirstDayOfWeek: Result := KeywordOrUndefined(L, 'fw');
    TLocaleQuestion.kHourCycle: Result := KeywordOrUndefined(L, 'hc');
    TLocaleQuestion.kNumeric:
      if L.Keyword('kn', Text) and (Text = '') then
        Result := TrueValue
      else
        Result := FalseValue;
    TLocaleQuestion.kNumberingSystem: Result := KeywordOrUndefined(L, 'nu');
    TLocaleQuestion.kMaximize, TLocaleQuestion.kMinimize:
      Result := LikelyLocale(L, Question = TLocaleQuestion.kMaximize);
    TLocaleQuestion.kGetCalendars: Result := ListFor(L, 'ca', Question);
    TLocaleQuestion.kGetCollations: Result := ListFor(L, 'co', Question);
    TLocaleQuestion.kGetHourCycles: Result := ListFor(L, 'hc', Question);
    TLocaleQuestion.kGetNumberingSystems: Result := ListFor(L, 'nu', Question);
    TLocaleQuestion.kGetTimeZones:
      if L.Region = '' then
        Result := UndefinedValue
      else
        Result := ArrayOfTexts(CanonicalTimeZones(L.Region));
    TLocaleQuestion.kGetTextInfo: Result := TextInfo(L);
    TLocaleQuestion.kGetWeekInfo: Result := WeekInfo(L);
  else
    Result := Tag;
  end;
end;

function AskLocale(V: TTagged; Question: TLocaleQuestion): TTagged;
begin
  if not IsIntl(V, TIntlKind.kLocale) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, Concat(AsciiString('Intl.Locale.prototype.'),
      InternalizeAscii(kLocaleNames[Question])), V);
  Result := Answer(IntlExtra(V)^, Question);
end;

{ --- Intl.supportedValuesOf --- }

function AllCalendars: TTagged;
var
  List: TTexts;
  I: LongInt;
begin
  List := nil;
  SetLength(List, Length(kCalendarTypes));
  for I := 0 to High(List) do
    List[I] := CanonicalType('ca', kCalendarTypes[I]);
  SortTexts(List);
  Result := ArrayOfTexts(List);
end;

{ the keys of a table for which there is something }
function AllKeys(const Table: TResource; OnlyNumbers: Boolean): TTagged;
var
  List: TTexts;
  I, Count: LongInt;
begin
  List := nil;
  SetLength(List, Table.Count);
  Count := 0;
  for I := 0 to Table.Count - 1 do
  begin
    if OnlyNumbers and not IsNumberingSystem(Table.Key(I)) then
      Continue;
    List[Count] := Table.Key(I);
    Inc(Count);
  end;
  SetLength(List, Count);
  SortTexts(List);
  Result := ArrayOfTexts(List);
end;

function AllUnits: TTagged;
var
  List: TTexts;
  I: LongInt;
begin
  List := nil;
  SetLength(List, SimpleUnitCount);
  for I := 0 to High(List) do
    List[I] := SimpleUnitName(I);
  Result := ArrayOfTexts(List);
end;

function SupportedValuesOf(const A: TArguments): TTagged;
var
  Key: TTagged;
begin
  Key := v8.object_.ToString(A[0]);
  if StringIs(Key, 'calendar') then
    Result := AllCalendars
  else if StringIs(Key, 'collation') then
    Result := ArrayOfTexts(CollationsOf(''))
  else if StringIs(Key, 'currency') then
    Result := AllKeys(RootOf(OpenBundle('curr', 'en')).Get('Currencies'), False)
  else if StringIs(Key, 'numberingSystem') then
    Result := AllKeys(RootOf(OpenBundle('', 'numberingSystems')).Get('numberingSystems'), True)
  else if StringIs(Key, 'timeZone') then
    Result := ArrayOfTexts(CanonicalTimeZones(''))
  else if StringIs(Key, 'unit') then
    Result := AllUnits
  else
    ThrowRangeError(TMessageTemplate.kInvalid, AsciiString('key'), Key);
end;

end.
