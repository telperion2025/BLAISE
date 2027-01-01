{ icu.locdspnm - names of languages, scripts, countries and calendars in all languages. After locdspnm.cpp and
  locresdata.cpp of ICU 78.3, and getFieldDisplayName of dtptngen.cpp. Copyright (c) 2010 and later Unicode, Inc. and
  others. Pascal version copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here: nothing is made ahead. Names are not changed for the beginning of a sentence, and a
  language comes without extensions, as Intl wants neither. }
unit icu.locdspnm;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.uloc;

type
  TNameWidth = (kLong, kShort, kNarrow);

  TLocaleNames = record
    { the name of the language in the data that the names are written in }
    Locale: RawByteString;
    IsShort: Boolean;
    { a name that is not known is its code, instead of '' }
    Substitutes: Boolean;
    { British English instead of English (United Kingdom) }
    KnowsDialects: Boolean;
  private
    function NameOf(const Folder, Table, Key: RawByteString): UnicodeString;
    function Name(const Folder, Table, Key: RawByteString): UnicodeString;
    function LanguageIdName(const Id: RawByteString; MaySubstitute: Boolean): UnicodeString;
  public
    { all of them give '' for what is not known, unless Substitutes }
    function LanguageName(const L: TLocale): UnicodeString;
    function RegionName(const Region: RawByteString): UnicodeString;
    function ScriptName(const Script: RawByteString): UnicodeString;
    { by its name in the data }
    function CalendarName(const Calendar: RawByteString): UnicodeString;
  end;

{ of year, month and the like. Field is how the data call it }
function DateFieldName(const Locale, Field: RawByteString; Width: TNameWidth): UnicodeString;

implementation

uses
  icu.number_format;

{ countries that have another code now, or that others have become }
function CurrentRegion(const Region: RawByteString): RawByteString;
const
  kOld: array[0..15] of RawByteString = ('AN', 'BU', 'CS', 'DD', 'DY', 'FX', 'HV', 'NH', 'RH', 'SU', 'TP', 'UK', 'VD',
    'YD', 'YU', 'ZR');
  kNew: array[0..15] of RawByteString = ('CW', 'MM', 'RS', 'DE', 'BJ', 'FR', 'BF', 'VU', 'ZW', 'RU', 'TL', 'GB', 'VN',
    'YE', 'RS', 'CD');
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to High(kOld) do
    if kOld[I] = Region then
      Exit(kNew[I]);
end;

{ uloc_getTableStringWithFallback }
function TLocaleNames.NameOf(const Folder, Table, Key: RawByteString): UnicodeString;
var
  Current: RawByteString;
begin
  Result := FindText(Folder, Locale, Table + '/' + Key);
  if (Result <> '') or (Table <> 'Countries') then
    Exit;
  Current := CurrentRegion(Key);
  if Current <> '' then
    Result := FindText(Folder, Locale, Table + '/' + Current);
end;

{ the short name if that is wanted and if there is one }
function TLocaleNames.Name(const Folder, Table, Key: RawByteString): UnicodeString;
var
  Place: LongInt;
begin
  Result := '';
  if Key = '' then
    Exit;
  if IsShort then
  begin
    { only the first part of a path has the addition }
    Place := Pos('/', Table);
    if Place = 0 then
      Result := NameOf(Folder, Table + '%short', Key)
    else
      Result := NameOf(Folder, System.Copy(Table, 1, Place - 1) + '%short' + System.Copy(Table, Place, 255), Key);
  end;
  if Result = '' then
    Result := NameOf(Folder, Table, Key);
  if (Result = '') and Substitutes then
    Result := UnicodeString(Key);
end;

function TLocaleNames.RegionName(const Region: RawByteString): UnicodeString;
begin
  Result := Name('region', 'Countries', Region);
end;

function TLocaleNames.ScriptName(const Script: RawByteString): UnicodeString;
begin
  Result := Name('lang', 'Scripts', Script);
end;

function TLocaleNames.CalendarName(const Calendar: RawByteString): UnicodeString;
begin
  Result := Name('lang', 'Types/calendar', Calendar);
end;

{ localeIdName: Id is a language alone or with a script or a country, as in de_AT }
function TLocaleNames.LanguageIdName(const Id: RawByteString; MaySubstitute: Boolean): UnicodeString;
var
  Saved: Boolean;
begin
  Saved := Substitutes;
  Substitutes := MaySubstitute;
  Result := Name('lang', 'Languages', Id);
  Substitutes := Saved;
end;

{ localeDisplayName }
function TLocaleNames.LanguageName(const L: TLocale): UnicodeString;
var
  Language, Id, Variants: RawByteString;
  HasScript, HasRegion: Boolean;
  Rest, Separator, Pattern, VariantName: UnicodeString;
  IsWide: Boolean;
  I: LongInt;

  { False if the name is not known, and then there is none for the whole }
  function Add(const Part: UnicodeString): Boolean;
  begin
    Result := Part <> '';
    if not Result then
      Exit;
    if Rest = '' then
      Rest := Part
    else
      Rest := FillPattern(Separator, [Rest, Part]);
  end;

begin
  Language := L.Language;
  if Language = '' then
    Language := 'root';
  HasScript := L.Script <> '';
  HasRegion := L.Region <> '';
  Result := '';
  if KnowsDialects then
  begin
    { Only the whole of it is looked for. The original means to go on with the
      script alone, but a mistake keeps it from finding that, so Simplified
      Chinese (Singapore) is Chinese (Simplified, Singapore) }
    Id := Language;
    if HasScript then
      Id := Id + '_' + L.Script;
    if HasRegion then
      Id := Id + '_' + L.Region;
    if HasScript or HasRegion then
      Result := LanguageIdName(Id, False);
    if Result <> '' then
    begin
      HasScript := False;
      HasRegion := False;
    end;
  end;
  if Result = '' then
    Result := LanguageIdName(Language, Substitutes);
  if Result = '' then
    Exit;
  { all the rest stands in brackets }
  Rest := '';
  Separator := FindText('lang', Locale, 'localeDisplayPattern/separator');
  if Separator = '' then
    Separator := '{0}, {1}';
  if HasScript and not Add(ScriptName(L.Script)) then
    Exit('');
  if HasRegion and not Add(RegionName(L.Region)) then
    Exit('');
  if L.Variants <> nil then
  begin
    Variants := UpperAscii(L.Variants[0]);
    for I := 1 to High(L.Variants) do
      Variants := Variants + '_' + UpperAscii(L.Variants[I]);
    VariantName := FindText('lang', Locale, 'Variants/' + Variants);
    if (VariantName = '') and Substitutes then
      VariantName := UnicodeString(Variants);
    if not Add(VariantName) then
      Exit('');
  end;
  if Rest = '' then
    Exit;
  Pattern := FindText('lang', Locale, 'localeDisplayPattern/pattern');
  if Pattern = '' then
    Pattern := '{0} ({1})';
  { brackets within brackets are square. Chinese and Japanese have wide ones }
  IsWide := Pos(WideChar($FF08), Pattern) > 0;
  for I := 1 to Length(Rest) do
    if IsWide then
    begin
      if Rest[I] = WideChar($FF08) then
        Rest[I] := WideChar($FF3B)
      else if Rest[I] = WideChar($FF09) then
        Rest[I] := WideChar($FF3D);
    end
    else if Rest[I] = '(' then
      Rest[I] := '['
    else if Rest[I] = ')' then
      Rest[I] := ']';
  Result := FillPattern(Pattern, [Result, Rest]);
end;

function DateFieldName(const Locale, Field: RawByteString; Width: TNameWidth): UnicodeString;
const
  kWidthNames: array[TNameWidth] of RawByteString = ('', '-short', '-narrow');
begin
  { a name that is missing is the next longer one }
  repeat
    Result := FindText('', Locale, 'fields/' + Field + kWidthNames[Width] + '/dn');
    if (Result <> '') or (Width = TNameWidth.kLong) then
      Exit;
    Width := Pred(Width);
  until False;
end;

end.
