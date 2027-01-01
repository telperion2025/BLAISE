{ v8.js_collator - Intl.Collator, which puts texts into the order of a language, and String.prototype.localeCompare.
  After Chromium 150's v8/src/objects/js-collator.cc and parts of intl-objects.cc. Copyright 2018 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.

  What is different here: V8 has a table for comparing short Latin texts without ICU, which gives the same results and
  is only faster. It is not there. }
unit v8.js_collator;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}

interface

uses
  v8.builtins, v8.objects;

function CollatorConstructor(const A: TArguments): TTagged;
function CollatorResolvedOptions(const A: TArguments): TTagged;
{ what the function does that the property compare gives. Collator is the object that it belongs to }
function CollatorCompare(Collator: TTagged; const A: TArguments): TTagged;
{ String.prototype.localeCompare: -1, 0 or 1 }
function CompareInLocale(Left, Right, Locales, Options: TTagged): LongInt;

implementation

uses
  icu.collation, icu.uloc, v8.contexts, v8.intl_objects, v8.isolate, v8.js_objects, v8.message_template, v8.object_,
  v8.option_utils, v8.roots, v8.string_;

const
  kName = 'Intl.Collator';
  kLocaleCompare = 'String.prototype.localeCompare';
  kCaseFirsts: array[0..2] of PAnsiChar = ('false', 'lower', 'upper');
  { an option is not given }
  kAbsent = -2;

type
  PCollatorData = ^TCollatorData;
  TCollatorData = record
    Header: TIntlHeader;
    { which order in ICU's data, as in phonebook, or '' for the usual one }
    Kind: TIntlWord;
    Options: TCollationOptions;
  end;

{ the name of an order in the data for its name in tags }
function KindInData(const Name: TIntlWord): TIntlWord;
begin
  Result := Name;
  if Name = 'phonebk' then
    Result := 'phonebook'
  else if Name = 'trad' then
    Result := 'traditional'
  else if Name = 'dict' then
    Result := 'dictionary'
  else if Name = 'gb2312' then
    Result := 'gb2312han';
end;

{ does not throw }
procedure UseCollator(var D: TCollatorData);
begin
  D.Options := CollatorFor(D.Header.DataName, D.Kind).DefaultOptions;
end;

{ JSCollator::New. Service is for messages }
procedure InitCollator(Locales, Input: TTagged; Service: PAnsiChar; out D: TCollatorData);
var
  Requested, Options: TTagged;
  R: TResolvedLocale;
  Collation: TIntlWord;
  IsSearch: Boolean;
  Numeric, CaseFirst, Sensitivity, Ignore: LongInt;
begin
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(Locales);
  Options := CoerceOptionsToObject(Input, Service);
  IsSearch := GetStringOption(Options, 'usage', Service, ['sort', 'search'], 0) = 1;
  ReadLocaleMatcher(Options, Service);
  GetWordOption(Options, 'collation', Collation);
  Numeric := GetBoolOption(Options, 'numeric');
  CaseFirst := GetStringOption(Options, 'caseFirst', Service, kCaseFirsts, kAbsent);
  ResolveLocale(Requested, TLocaleData.kOrder, [TIntlKey.kCollation, TIntlKey.kNumeric, TIntlKey.kCaseFirst], R);
  { which order }
  if not IsKnownCollation(R.DataName, Collation) then
    Collation := '';
  if Collation <> '' then
    if R.Values[TIntlKey.kCollation] = '' then
    begin
      { V8 puts it into the tag, but not for a search }
      if not IsSearch then
        SetKeyword(R, TIntlKey.kCollation, Collation);
    end
    else if R.Values[TIntlKey.kCollation] <> Collation then
      DropKeyword(R, TIntlKey.kCollation);
  if IsSearch then
    D.Kind := 'search'
  else if Collation <> '' then
    D.Kind := KindInData(Collation)
  else
    D.Kind := KindInData(R.Values[TIntlKey.kCollation]);
  D.Header.DataName := R.DataName;
  UseCollator(D);
  { numbers. An option is stronger than what is in the tag }
  if Numeric >= 0 then
  begin
    D.Options.IsNumeric := Numeric = 1;
    if (R.Values[TIntlKey.kNumeric] <> '') and ((R.Values[TIntlKey.kNumeric] = 'false') = (Numeric = 1)) then
      DropKeyword(R, TIntlKey.kNumeric);
  end
  else if R.Values[TIntlKey.kNumeric] <> '' then
    D.Options.IsNumeric := R.Values[TIntlKey.kNumeric] = 'true';
  { large or small letters first }
  if CaseFirst <> kAbsent then
  begin
    D.Options.CaseFirst := TCaseFirst(CaseFirst);
    if (R.Values[TIntlKey.kCaseFirst] <> '') and (R.Values[TIntlKey.kCaseFirst] <> kCaseFirsts[CaseFirst]) then
      DropKeyword(R, TIntlKey.kCaseFirst);
  end
  else if R.Values[TIntlKey.kCaseFirst] = 'upper' then
    D.Options.CaseFirst := TCaseFirst.kUpper
  else if R.Values[TIntlKey.kCaseFirst] = 'lower' then
    D.Options.CaseFirst := TCaseFirst.kLower
  else if R.Values[TIntlKey.kCaseFirst] = 'false' then
    D.Options.CaseFirst := TCaseFirst.kOff;
  { what counts as a difference. For a search, the language says it }
  Sensitivity := GetStringOption(Options, 'sensitivity', Service, ['base', 'accent', 'case', 'variant'], kAbsent);
  if (Sensitivity = kAbsent) and not IsSearch then
    Sensitivity := 3;
  case Sensitivity of
    0: D.Options.Strength := TCollationStrength.kPrimary;
    1: D.Options.Strength := TCollationStrength.kSecondary;
    2:
      begin
        D.Options.Strength := TCollationStrength.kPrimary;
        D.Options.HasCaseLevel := True;
      end;
    3: D.Options.Strength := TCollationStrength.kTertiary;
  end;
  Ignore := GetBoolOption(Options, 'ignorePunctuation');
  if Ignore >= 0 then
    D.Options.IsShifted := Ignore = 1;
  SetHeader(D.Header, TIntlKind.kCollator, R);
end;

function CollatorConstructor(const A: TArguments): TTagged;
var
  Map: TTagged;
  D: TCollatorData;
begin
  Map := MapForNew(A, kName, False);
  InitCollator(A[0], A[1], kName, D);
  Result := NewIntlObject(Map, D, SizeOf(D));
end;

{ the name of the order for a page }
procedure NameOrder(const D: TCollatorData; out Usage: PAnsiChar; out Name: TIntlWord);
var
  Kind: RawByteString;
begin
  Usage := 'sort';
  Name := 'default';
  Kind := CollatorFor(D.Header.DataName, D.Kind).FoundKind;
  if Kind = 'search' then
    Usage := 'search'
  else if Kind <> '' then
    Name := CanonicalWord('co', Kind)
  else
  begin
    Kind := DefaultCollation(D.Header.DataName);
    if Kind <> 'standard' then
      Name := Kind;
  end;
end;

function CollatorResolvedOptions(const A: TArguments): TTagged;
const
  { quaternary is only in the data }
  kSensitivities: array[TCollationStrength] of PAnsiChar = ('base', 'accent', 'variant', 'variant');
var
  D: PCollatorData;
  Usage, Sensitivity: PAnsiChar;
  Name: TIntlWord;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kCollator, 'Intl.Collator.prototype.resolvedOptions');
  NameOrder(D^, Usage, Name);
  Sensitivity := kSensitivities[D.Options.Strength];
  if (D.Options.Strength = TCollationStrength.kPrimary) and D.Options.HasCaseLevel then
    Sensitivity := 'case';
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Header.Locale);
  AddText(Result, 'usage', Usage);
  AddText(Result, 'sensitivity', Sensitivity);
  AddValue(Result, 'ignorePunctuation', ToBoolean_(D.Options.IsShifted));
  AddText(Result, 'collation', Name);
  AddValue(Result, 'numeric', ToBoolean_(D.Options.IsNumeric));
  AddText(Result, 'caseFirst', kCaseFirsts[Ord(D.Options.CaseFirst)]);
end;

{ --- comparing --- }

{ both are strings. Does not throw }
function CompareStrings(const D: TCollatorData; Left, Right: TTagged): LongInt;
begin
  if Left = Right then
    Exit(0);
  Result := CollatorFor(D.Header.DataName, D.Kind).Compare(ToUnicodeString(Left), ToUnicodeString(Right), D.Options);
end;

function CollatorCompare(Collator: TTagged; const A: TArguments): TTagged;
var
  Left, Right: TTagged;
begin
  Left := ToString(A[0]);
  Right := ToString(A[1]);
  Result := Smi(CompareStrings(PCollatorData(IntlData(Collator))^, Left, Right));
end;

var
  { the last collator of localeCompare without options, because a sort asks for the same one again and again }
  LastData: TCollatorData;
  LastTag: ShortString;
  HasLast: Boolean;

{ the string as it is if it is short and in ASCII. Does not throw }
function ShortTag(V: TTagged; out Tag: ShortString): Boolean;
var
  C: TChars;
  I: LongInt;
begin
  Tag := '';
  if V = UndefinedValue then
    Exit(True);
  if not IsString(V) then
    Exit(False);
  C := Chars(V);
  if (C.Length = 0) or (C.Length > 100) then
    Exit(False);
  for I := 0 to C.Length - 1 do
  begin
    if CharAt(C, I) > 126 then
      Exit(False);
    Tag := Tag + AnsiChar(CharAt(C, I));
  end;
  Result := True;
end;

function CompareInLocale(Left, Right, Locales, Options: TTagged): LongInt;
var
  D: TCollatorData;
  Tag: ShortString;
  CanKeep: Boolean;
begin
  CanKeep := (Options = UndefinedValue) and ShortTag(Locales, Tag);
  if CanKeep and HasLast and (Tag = LastTag) then
    Exit(CompareStrings(LastData, Left, Right));
  InitCollator(Locales, Options, kLocaleCompare, D);
  if CanKeep then
  begin
    LastData := D;
    LastTag := Tag;
    HasLast := True;
  end;
  Result := CompareStrings(D, Left, Right);
end;

end.
