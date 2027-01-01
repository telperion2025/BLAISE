{ icu.reldatefmt - how long ago something was, or when it will be: 3 days ago, in 1 hour, tomorrow. After reldatefmt.cpp
  of ICU 78.3. Copyright (c) 2014 and later Unicode, Inc. and others. Pascal version copyright (c) 2026 Andrew Christison.
  Unicode licence, see THIRD-PARTY.md.
  What is different here: the texts are looked up when they are needed and not all of them before. Days of the week,
  which Intl does not have, were left out. }
unit icu.reldatefmt;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.decimal_quantity, icu.number_format;

type
  TTimeUnit = (kSecond, kMinute, kHour, kDay, kWeek, kMonth, kQuarter, kYear);
  TRelativeStyle = (kLong, kShort, kNarrow);

const
  kTimeUnitNames: array[TTimeUnit] of RawByteString = ('second', 'minute', 'hour', 'day', 'week', 'month', 'quarter',
    'year');

{ formatNumeric: Offset many units before now if it is below 0 or -0, and otherwise after now. Quantity is the same
  without the sign. Locale is the name of the language in the data, and Numbers writes the number }
function RelativeTimeInDigits(const Locale: RawByteString; Style: TRelativeStyle; Unit_: TTimeUnit; IsPast: Boolean;
  const Quantity: TDecimalQuantity; Numbers: TNumberFormatter): TFieldText;
{ format: a word such as yesterday, or '' if there is none for this }
function RelativeTimeInWords(const Locale: RawByteString; Style: TRelativeStyle; Unit_: TTimeUnit; Offset: Double):
  UnicodeString;

implementation

uses
  icu.plurrule, icu.uloc;

const
  kStyleNames: array[TRelativeStyle] of RawByteString = ('', '-short', '-narrow');
  kDirections: array[Boolean] of RawByteString = ('future', 'past');

function RelativeTimeInDigits(const Locale: RawByteString; Style: TRelativeStyle; Unit_: TTimeUnit; IsPast: Boolean;
  const Quantity: TDecimalQuantity; Numbers: TNumberFormatter): TFieldText;
var
  Rules: TPluralRules;
  Path: RawByteString;
  Pattern: UnicodeString;
  Place: SizeInt;
  Around: TFieldText;
begin
  Rules.Open(Locale, False);
  Path := 'fields/' + kTimeUnitNames[Unit_] + kStyleNames[Style] + '/relativeTime/' + kDirections[IsPast] + '/';
  Pattern := FindText('', Locale, Path + kPluralNames[Rules.Select(Numbers.Rounded(Quantity))]);
  if Pattern = '' then
    Pattern := FindText('', Locale, Path + 'other');
  { some patterns have a word instead of the number }
  Place := Pos(UnicodeString('{0}'), Pattern);
  if Place = 0 then
    Exit(PlainText(Pattern, TField.kLiteral));
  Result := Numbers.Format(Quantity);
  Around := PlainText(FillPattern(System.Copy(Pattern, 1, Place - 1), []), TField.kLiteral);
  Result.InsertText(0, Around);
  Result.Append(FillPattern(System.Copy(Pattern, Place + 3, Length(Pattern)), []), TField.kLiteral);
end;

function RelativeTimeInWords(const Locale: RawByteString; Style: TRelativeStyle; Unit_: TTimeUnit; Offset: Double):
  UnicodeString;
var
  Hundredths: LongInt;
  Key: RawByteString;
begin
  Result := '';
  if (Offset <= -2.1) or (Offset >= 2.1) then
    Exit;
  { as the original rounds, away from zero }
  if Offset < 0 then
    Hundredths := Trunc(Offset * 100 - 0.5)
  else
    Hundredths := Trunc(Offset * 100 + 0.5);
  { now is the only word for seconds }
  if (Hundredths mod 100 <> 0) or (Unit_ = TTimeUnit.kSecond) and (Hundredths <> 0) then
    Exit;
  Str(Hundredths div 100, Key);
  Result := FindText('', Locale, 'fields/' + kTimeUnitNames[Unit_] + kStyleNames[Style] + '/relative/' + Key);
end;

end.
