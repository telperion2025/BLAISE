{ v8.js_display_names - Intl.DisplayNames: names of languages, countries, scripts, currencies, calendars and
  the parts of
  a date. After Chromium 150's v8/src/objects/js-display-names.cc. Copyright 2019 the V8 project authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.js_display_names;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}

interface

uses
  v8.builtins, v8.objects;

function DisplayNamesConstructor(const A: TArguments): TTagged;
function DisplayNamesResolvedOptions(const A: TArguments): TTagged;
function DisplayNamesOf(const A: TArguments): TTagged;

implementation

uses
  icu.locdspnm, icu.number_format, icu.uloc, v8.contexts, v8.intl_objects, v8.isolate, v8.js_objects,
  v8.message_template, v8.object_, v8.option_utils, v8.roots, v8.string_;

const
  kName = 'Intl.DisplayNames';
  kWidths: array[TNameWidth] of PAnsiChar = ('long', 'short', 'narrow');
  kFallbacks: array[Boolean] of PAnsiChar = ('code', 'none');
  kLanguageDisplays: array[Boolean] of PAnsiChar = ('dialect', 'standard');
  { an option that is not there. -1 would mean that it has to be }
  kAbsent = -2;

type
  TNameType = (kLanguage, kRegion, kScript, kCurrency, kCalendar, kDateTimeField);

  PDisplayNamesData = ^TDisplayNamesData;
  TDisplayNamesData = record
    Header: TIntlHeader;
    Width: TNameWidth;
    NameType: TNameType;
    { undefined for what is not known, instead of its code }
    HasNoFallback: Boolean;
    { English (United Kingdom) instead of British English }
    IsStandard: Boolean;
  end;

const
  kTypes: array[TNameType] of PAnsiChar = ('language', 'region', 'script', 'currency', 'calendar', 'dateTimeField');

function DisplayNamesConstructor(const A: TArguments): TTagged;
var
  Map, Requested, Options: TTagged;
  D: TDisplayNamesData;
  R: TResolvedLocale;
  I: LongInt;
begin
  Map := MapForNew(A, kName, True);
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(A[0]);
  Options := GetOptionsObject(A[1]);
  ReadLocaleMatcher(Options, kName);
  ResolveLocale(Requested, TLocaleData.kCalendar, [], R);
  SetHeader(D.Header, TIntlKind.kDisplayNames, R);
  D.Width := TNameWidth(GetStringOption(Options, 'style', kName, kWidths, 0));
  I := GetStringOption(Options, 'type', kName, kTypes, kAbsent);
  if I < 0 then
    ThrowTypeError(TMessageTemplate.kInvalidArgument);
  D.NameType := TNameType(I);
  D.HasNoFallback := GetStringOption(Options, 'fallback', kName, kFallbacks, 0) = 1;
  D.IsStandard := (GetStringOption(Options, 'languageDisplay', kName, kLanguageDisplays, 0) = 1) and
    (D.NameType = TNameType.kLanguage);
  Result := NewIntlObject(Map, D, SizeOf(D));
end;

function DisplayNamesResolvedOptions(const A: TArguments): TTagged;
var
  D: PDisplayNamesData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kDisplayNames, 'Intl.DisplayNames.prototype.resolvedOptions');
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Header.Locale);
  AddText(Result, 'style', kWidths[D.Width]);
  AddText(Result, 'type', kTypes[D.NameType]);
  AddText(Result, 'fallback', kFallbacks[D.HasNoFallback]);
  if D.NameType = TNameType.kLanguage then
    AddText(Result, 'languageDisplay', kLanguageDisplays[D.IsStandard]);
end;

{ --- the names --- }

{ the names that the data have for the codes of a page. '' if there is none }
function FieldNameInData(const Code: RawByteString): RawByteString;
const
  kCodes: array[0..11] of RawByteString = ('day', 'dayPeriod', 'era', 'hour', 'minute', 'month', 'quarter', 'second',
    'timeZoneName', 'weekOfYear', 'weekday', 'year');
  kNames: array[0..11] of RawByteString = ('day', 'dayperiod', 'era', 'hour', 'minute', 'month', 'quarter', 'second',
    'zone', 'week', 'weekday', 'year');
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to High(kCodes) do
    if kCodes[I] = Code then
      Result := kNames[I];
end;

{ three letters }
function IsCurrency(const Code: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := Length(Code) = 3;
  for I := 1 to Length(Code) do
    if not (Code[I] in ['A'..'Z', 'a'..'z']) then
      Result := False;
end;

{ False if Code is not what this type of names wants. Name is '' if there is none }
function FindName(const D: TDisplayNamesData; const Code: RawByteString; out Name: UnicodeString): Boolean;
var
  N: TLocaleNames;
  L: TLocale;
  Key: RawByteString;
begin
  Name := '';
  N.Locale := D.Header.DataName;
  N.IsShort := D.Width <> TNameWidth.kLong;
  N.Substitutes := not D.HasNoFallback;
  N.KnowsDialects := not D.IsStandard;
  case D.NameType of
    TNameType.kLanguage:
      begin
        if not ParseLocale(Code, L) or L.HasExtensions then
          Exit(False);
        CanonicalizeLocale(L);
        Name := N.LanguageName(L);
      end;
    TNameType.kRegion:
      begin
        if not IsRegionSubtag(Code) then
          Exit(False);
        Name := N.RegionName(Code);
      end;
    TNameType.kScript:
      begin
        if (Code <> '') and not IsScriptSubtag(Code) then
          Exit(False);
        Name := N.ScriptName(Code);
      end;
    TNameType.kCurrency:
      begin
        if not IsCurrency(Code) then
          Exit(False);
        Name := CurrencyName(N.Locale, UpperAscii(Code), TWidth.kLong);
        if (Name = '') and not D.HasNoFallback then
          Name := UnicodeString(Code);
      end;
    TNameType.kCalendar:
      begin
        if not IsTypeSequence(Code) then
          Exit(False);
        Key := Code;
        if Code = 'gregory' then
          Key := 'gregorian'
        else if Code = 'ethioaa' then
          Key := 'ethiopic-amete-alem';
        Name := N.CalendarName(Key);
      end;
  else
    Key := FieldNameInData(Code);
    if Key = '' then
      Exit(False);
    Name := DateFieldName(N.Locale, Key, D.Width);
  end;
  Result := True;
end;

{ the hole if Code is not good, and undefined if there is no name }
function NameFor(const D: TDisplayNamesData; Code: TTagged): TTagged;
var
  Name: UnicodeString;
begin
  if not FindName(D, ToUtf8(Code), Name) then
    Result := TheHoleValue
  else if (Name = '') and D.HasNoFallback then
    Result := UndefinedValue
  else
    Result := StringFromUnicode(Name);
end;

function DisplayNamesOf(const A: TArguments): TTagged;
var
  D: PDisplayNamesData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kDisplayNames, 'Intl.DisplayNames.prototype.of');
  Result := NameFor(D^, ToString(A[0]));
  if Result = TheHoleValue then
    ThrowRangeError(TMessageTemplate.kInvalidArgument);
end;

end.
