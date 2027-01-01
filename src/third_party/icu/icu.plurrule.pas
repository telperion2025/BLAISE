{ icu.plurrule - which form of a word goes with a number: 1 day, 2 days, and up to six forms in other languages. After
  plurrule.cpp and standardplural.cpp of ICU 78.3. Copyright (c) 2007 and later Unicode, Inc. and others. Pascal version
  copyright (c) 2026 Andrew Christison. Unicode licence, see THIRD-PARTY.md.
  What is different here: the rules stay the text that they are in CLDR, and are read each time. They are short. }
unit icu.plurrule;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  icu.decimal_quantity, icu.uresbund;

type
  TPluralForm = (kZero, kOne, kTwo, kFew, kMany, kOther);
  TPluralForms = set of TPluralForm;

const
  kPluralNames: array[TPluralForm] of RawByteString = ('zero', 'one', 'two', 'few', 'many', 'other');

type
  TPluralRules = record
  private
    Rules, Ranges: TResource;
  public
    { Locale is the name of the language in the data. For 1st and 2nd IsOrdinal has to be True }
    procedure Open(const Locale: RawByteString; IsOrdinal: Boolean);
    function Select(const Number: TDecimalQuantity): TPluralForm;
    { of what goes from one number to another }
    function SelectRange(First, Second: TPluralForm): TPluralForm;
    { which forms there are in this language }
    function Forms: TPluralForms;
  end;

{ False if there is no form of this name }
function PluralFormOf(const Name: RawByteString; out Form: TPluralForm): Boolean;

implementation

uses
  icu.uloc;

function PluralFormOf(const Name: RawByteString; out Form: TPluralForm): Boolean;
var
  F: TPluralForm;
begin
  Form := TPluralForm.kOther;
  for F := Low(TPluralForm) to High(TPluralForm) do
    if kPluralNames[F] = Name then
    begin
      Form := F;
      Exit(True);
    end;
  Result := False;
end;

{ the rules for a language, or for what it is a part of }
function RulesFor(const Bundle, List, Locale: RawByteString): TResource;
var
  Name: RawByteString;
  Found: TResource;
  I: SizeInt;
begin
  Name := Locale;
  while Name <> '' do
  begin
    Found := RootOf(OpenBundle('', Bundle)).Get(List).Get(Name);
    if Found.Exists then
      Exit(RootOf(OpenBundle('', Bundle)).Get('rules').Get(Found.Ascii));
    I := Length(Name);
    while (I > 0) and (Name[I] <> '_') do
      Dec(I);
    Name := System.Copy(Name, 1, I - 1);
  end;
  Result := RootOf(nil);
end;

procedure TPluralRules.Open(const Locale: RawByteString; IsOrdinal: Boolean);
begin
  if IsOrdinal then
    Rules := RulesFor('plurals', 'locales_ordinals', Locale)
  else
    Rules := RulesFor('plurals', 'locales', Locale);
  Ranges := RulesFor('pluralRanges', 'locales', Locale);
end;

{ Number mod M, for a number that is too large for a whole one. The original counts with floating point numbers, so what
  counts is the nearest one of these }
function LargeModulo(const Number: TDecimalQuantity; M: Int64): Int64;
var
  D: Double;
  Text: RawByteString;
  Code: Word;
  Bits: QWord;
  I: LongInt;
begin
  Str(Number.Scale, Text);
  Val(Number.Digits + 'e' + Text, D, Code);
  Bits := PQWord(@D)^;
  { a mantissa of 53 bits, and then doubled as often as the exponent says }
  Result := ((Bits and (QWord(1) shl 52 - 1)) or QWord(1) shl 52) mod QWord(M);
  for I := 1 to LongInt(Bits shr 52) and 2047 - 1075 do
    Result := Result * 2 mod M;
end;

{ whether a rule holds, as in: v = 0 and i % 10 = 2..4 and i % 100 != 12..14 or n = 1.5 }
function Holds(const Rule: RawByteString; const Number: TDecimalQuantity): Boolean;
var
  At: SizeInt;

  procedure SkipSpaces;
  begin
    while (At <= Length(Rule)) and (Rule[At] = ' ') do
      Inc(At);
  end;

  function IsWord(const Word_: RawByteString): Boolean;
  begin
    SkipSpaces;
    Result := System.Copy(Rule, At, Length(Word_)) = Word_;
    if Result then
      Inc(At, Length(Word_));
  end;

  function ReadNumber: Int64;
  begin
    SkipSpaces;
    Result := 0;
    while (At <= Length(Rule)) and (Rule[At] in ['0'..'9']) do
    begin
      Result := Result * 10 + Ord(Rule[At]) - 48;
      Inc(At);
    end;
  end;

  { one comparison }
  function Relation: Boolean;
  var
    Operand: AnsiChar;
    Value, Divisor, First, Last: Int64;
    IsWhole, IsNot, IsIn: Boolean;
  begin
    SkipSpaces;
    Operand := Rule[At];
    Inc(At);
    { n may have something behind the point, and is then none of the numbers in a rule }
    IsWhole := True;
    case Operand of
      'n':
        begin
          Value := Number.ToInt64;
          IsWhole := Number.IsInteger;
        end;
      'i': Value := Number.ToInt64;
      'f': Value := Number.Fraction(True);
      't': Value := Number.Fraction(False);
      'v': Value := Number.FractionLength(True);
      'w': Value := Number.FractionLength(False);
    else
      { c and e }
      Value := Number.Exponent;
    end;
    if IsWord('%') then
    begin
      Divisor := ReadNumber;
      if (Operand = 'n') and (Number.Digits <> '') and (Number.Magnitude > 17) then
        Value := LargeModulo(Number, Divisor)
      else
        Value := Value mod Divisor;
    end
    { digits that Value has no room for }
    else if (Operand = 'n') and (Number.Digits <> '') and (Number.Magnitude > 17) then
      Value := High(Int64);
    IsNot := IsWord('!=');
    if not IsNot then
      IsWord('=');
    IsIn := False;
    repeat
      First := ReadNumber;
      Last := First;
      if IsWord('..') then
        Last := ReadNumber;
      if IsWhole and (Value >= First) and (Value <= Last) then
        IsIn := True;
    until not IsWord(',');
    Result := IsIn <> IsNot;
  end;

var
  All: Boolean;
begin
  At := 1;
  repeat
    All := True;
    repeat
      { all of them are read, also when one has failed }
      if not Relation then
        All := False;
    until not IsWord('and');
    if All then
      Exit(True);
  until not IsWord('or');
  Result := False;
end;

function TPluralRules.Select(const Number: TDecimalQuantity): TPluralForm;
var
  I: LongInt;
  Rule: RawByteString;
  Form: TPluralForm;
  Whole: TDecimalQuantity;
begin
  if Number.Kind <> TQuantityKind.kFinite then
    Exit(TPluralForm.kOther);
  { 1.2 thousand is 1200 for the rules }
  Whole := Number;
  Whole.Adjust(Whole.Exponent);
  if Whole.MinFraction > Whole.Exponent then
    Dec(Whole.MinFraction, Whole.Exponent)
  else
    Whole.MinFraction := 0;
  { in the order of the data, which is that of the alphabet: few, many, one, two, zero. It matters,
    because two rules can
    hold for the same number }
  for I := 0 to Rules.Count - 1 do
  begin
    if not PluralFormOf(Rules.Key(I), Form) or (Form = TPluralForm.kOther) then
      Continue;
    Rule := AsciiText(Rules.Item(I).Text);
    { behind the sign @ there are only examples }
    if Pos('@', Rule) > 0 then
      Rule := System.Copy(Rule, 1, Pos('@', Rule) - 1);
    if (Rule <> '') and Holds(Rule, Whole) then
      Exit(Form);
  end;
  Result := TPluralForm.kOther;
end;

function TPluralRules.SelectRange(First, Second: TPluralForm): TPluralForm;
var
  I: LongInt;
  Row: TResource;
begin
  for I := 0 to Ranges.Count - 1 do
  begin
    Row := Ranges.Item(I);
    if (Row.Item(0).Ascii = kPluralNames[First]) and (Row.Item(1).Ascii = kPluralNames[Second]) then
    begin
      PluralFormOf(Row.Item(2).Ascii, Result);
      Exit;
    end;
  end;
  Result := TPluralForm.kOther;
end;

function TPluralRules.Forms: TPluralForms;
var
  I: LongInt;
  Form: TPluralForm;
begin
  Result := [TPluralForm.kOther];
  for I := 0 to Rules.Count - 1 do
    if PluralFormOf(Rules.Key(I), Form) then
      Include(Result, Form);
end;

end.
