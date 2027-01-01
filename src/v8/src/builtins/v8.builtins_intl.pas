{ v8.builtins_intl - the object Intl. After Chromium 150's v8/src/builtins/builtins-intl.cc and v8/src/init/
  bootstrapper.cc. Copyright 2017 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence,
  see licences/v8.txt.
  What is different here: what the services do is in units of their own, one for each. This one only puts their
  functions where scripts find them. }
unit v8.builtins_intl;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}

interface

procedure InstallIntl;

implementation

uses
  icu.uloc, v8.builtins, v8.contexts, v8.dictionary, v8.install, v8.intl_objects, v8.js_date_time_format,
  v8.js_collator, v8.js_display_names, v8.js_duration_format, v8.js_list_format, v8.js_locale, v8.js_number_format,
  v8.js_objects,
    v8.js_relative_time_format,
  v8.js_segmenter, v8.map, v8.objects, v8.roots, v8.string_;

var
  { the numbers of these functions, or 0 if they have none yet }
  BoundFormatCode, BoundCompareCode, BoundDateFormatCode, BoundBreakCode, BreakGetterCode, LocaleCode: LongInt;

{ --- Intl itself --- }

{ Intl.getCanonicalLocales(locales) }
function GetCanonicalLocales(const A: TArguments): TTagged;
begin
  Result := CanonicalizeLocaleList(A[0]);
  Result := NewArrayWithElements(Result, FixedArray(Result).Length);
end;

{ --- functions that belong to one object --- }

{ what the property format gives: a function that needs nothing before a dot }
function BoundFormat(const A: TArguments): TTagged;
var
  B: TArguments;
begin
  B := A;
  B.Receiver := ClosureSlot(A.Callee, 0)^;
  Result := NumberFormatFormat(B);
end;

function BoundDateFormat(const A: TArguments): TTagged;
var
  B: TArguments;
begin
  B := A;
  B.Receiver := ClosureSlot(A.Callee, 0)^;
  Result := DateTimeFormatFormat(B);
end;

{ the same each time. V is the object, and Code the number of the function }
function BoundFunctionOf(V: TTagged; Code, Length: LongInt): TTagged;
begin
  Result := IntlExtra(V)^;
  if Result <> UndefinedValue then
    Exit;
  Result := NewBuiltinClosure(Code, EmptyString, Length, 1);
  ClosureSlot(Result, 0)^ := V;
  IntlExtra(V)^ := Result;
end;

{ get Intl.NumberFormat.prototype.format }
function NumberFormatGetFormat(const A: TArguments): TTagged;
begin
  Result := BoundFunctionOf(UnwrapIntl(A.Receiver, TIntlKind.kNumberFormat, 'get Intl.NumberFormat.prototype.format'),
    BoundFormatCode, 1);
end;

{ the function of the property compare }
function BoundCompare(const A: TArguments): TTagged;
begin
  Result := CollatorCompare(ClosureSlot(A.Callee, 0)^, A);
end;

{ get Intl.Collator.prototype.compare }
function CollatorGetCompare(const A: TArguments): TTagged;
begin
  CheckIntl(A.Receiver, TIntlKind.kCollator, 'get Intl.Collator.prototype.compare');
  Result := BoundFunctionOf(A.Receiver, BoundCompareCode, 2);
end;

{ get Intl.DateTimeFormat.prototype.format }
function DateTimeFormatGetFormat(const A: TArguments): TTagged;
begin
  Result := BoundFunctionOf(UnwrapIntl(A.Receiver, TIntlKind.kDateTimeFormat,
    'get Intl.DateTimeFormat.prototype.format'), BoundDateFormatCode, 1);
end;

{ a function that belongs to one v8BreakIterator }
function BoundBreak(const A: TArguments): TTagged;
begin
  Result := AskBreakIterator(ClosureSlot(A.Callee, 0)^, TBreakQuestion(SmiValue(ClosureSlot(A.Callee, 1)^)), A[0]);
end;

{ the getters of Intl.v8BreakIterator.prototype, which give such functions. The getter knows which one it is }
function BreakGetter(const A: TArguments): TTagged;
var
  Question: TTagged;
  Place: PTagged;
begin
  Question := ClosureSlot(A.Callee, 0)^;
  Place := BreakIteratorFunction(A.Receiver, TBreakQuestion(SmiValue(Question)));
  Result := Place^;
  if Result <> UndefinedValue then
    Exit;
  { only the first one, adoptText, takes something }
  Result := NewBuiltinClosure(BoundBreakCode, EmptyString, Ord(Question = Smi(Ord(TBreakQuestion.kAdoptText))), 2);
  ClosureSlot(Result, 0)^ := A.Receiver;
  ClosureSlot(Result, 1)^ := Question;
  Place^ := Result;
end;

{ --- supportedLocalesOf --- }

function DateTimeFormatSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kCalendar, 'Intl.DateTimeFormat.supportedLocalesOf');
end;

function NumberFormatSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kNumbers, 'Intl.NumberFormat.supportedLocalesOf');
end;

function PluralRulesSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kPlurals, 'Intl.PluralRules.supportedLocalesOf');
end;

function CollatorSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kOrder, 'Intl.Collator.supportedLocalesOf');
end;

function BreakIteratorSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kAny, 'Intl.v8BreakIterator.supportedLocalesOf');
end;

function RelativeTimeFormatSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kCalendar, 'Intl.RelativeTimeFormat.supportedLocalesOf');
end;

function ListFormatSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kLists, 'Intl.ListFormat.supportedLocalesOf');
end;

function DisplayNamesSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kCalendar, 'Intl.DisplayNames.supportedLocalesOf');
end;

function DurationFormatSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kNumbers, 'Intl.DurationFormat.supportedLocalesOf');
end;

function SegmenterSupportedLocalesOf(const A: TArguments): TTagged;
begin
  Result := SupportedLocalesOf(A, TLocaleData.kAny, 'Intl.Segmenter.supportedLocalesOf');
end;

{ --- Intl.Locale --- }

{ all methods and getters of its prototype. The function knows which one it is }
function LocaleMethod(const A: TArguments): TTagged;
begin
  Result := AskLocale(A.Receiver, TLocaleQuestion(SmiValue(ClosureSlot(A.Callee, 0)^)));
end;

{ under this name. A getter is called get and then its name }
function NewLocaleMethod(Question: TLocaleQuestion; Prefix: PAnsiChar): TTagged;
begin
  Result := NewBuiltinClosure(LocaleCode, Concat(AsciiString(Prefix), InternalizeAscii(kLocaleNames[Question])), 0, 1);
  ClosureSlot(Result, 0)^ := Smi(Ord(Question));
end;

{ --- where scripts find them --- }

{ gives the prototype }
function InstallService(Intl: TTagged; Kind: TIntlKind; Name, FullName: PAnsiChar; Code, Supported: TBuiltin;
  Length: LongInt): TTagged;
var
  F: TTagged;
begin
  Result := NewPlainObject;
  F := InstallConstructor(Intl, Name, Code, Length, Result, TInstanceType.JS_INTL_OBJECT, SizeOf(TJSPrimitiveWrapper),
    0);
  SetNative(TNativeSlot(Ord(TNativeSlot.sIntlCollator) + Ord(Kind)), F);
  if @Supported <> nil then
    InstallFunction(F, 'supportedLocalesOf', Supported, 1);
  InstallToStringTag(Result, FullName);
end;

{ Intl.v8BreakIterator }
procedure InstallBreakIterator(Intl: TTagged);
var
  P, Getter: TTagged;
  Question: TBreakQuestion;
begin
  P := InstallService(Intl, TIntlKind.kBreakIterator, 'v8BreakIterator', 'Object', BreakIteratorConstructor,
    BreakIteratorSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', BreakIteratorResolvedOptions, 0);
  for Question := Low(TBreakQuestion) to High(TBreakQuestion) do
  begin
    Getter := NewBuiltinClosure(BreakGetterCode, Concat(AsciiString('get '), InternalizeAscii(
      kBreakQuestionNames[Question])), 0, 1);
    ClosureSlot(Getter, 0)^ := Smi(Ord(Question));
    AddProperty(P, KeyOfName(InternalizeAscii(kBreakQuestionNames[Question])), NewAccessorPair(Getter, UndefinedValue),
      kDontEnum, True);
  end;
end;

{ Intl.Segmenter, and what its segments and their iterators inherit }
procedure InstallSegmenter(Intl: TTagged);
var
  P: TTagged;

  function MapWith(Prototype: TTagged): TTagged;
  begin
    MakePrototypeMap(Prototype);
    Result := NewMap(TInstanceType.JS_INTL_OBJECT, SizeOf(TJSPrimitiveWrapper), 0, Prototype);
  end;

begin
  P := InstallService(Intl, TIntlKind.kSegmenter, 'Segmenter', 'Intl.Segmenter', SegmenterConstructor,
    SegmenterSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', SegmenterResolvedOptions, 0);
  InstallFunction(P, 'segment', SegmenterSegment, 1);

  P := NewPlainObject;
  SetNative(TNativeSlot.sIntlSegmentsMap, MapWith(P));
  InstallFunction(P, 'containing', SegmentsContaining, 1);
  InstallFunction(P, Sym[yIterator], '[Symbol.iterator]', SegmentsIterator, 0);

  P := NewObjectWithPrototype(Native(TNativeSlot.sIteratorPrototype));
  SetNative(TNativeSlot.sIntlSegmentIteratorMap, MapWith(P));
  InstallToStringTag(P, 'Segmenter String Iterator');
  InstallFunction(P, 'next', SegmentIteratorNext, 0);
end;

procedure InstallIntl;
var
  Intl, P: TTagged;
  Question: TLocaleQuestion;
begin
  if BoundFormatCode = 0 then
  begin
    BoundBreakCode := RegisterBuiltin(BoundBreak);
    BreakGetterCode := RegisterBuiltin(BreakGetter);
    BoundCompareCode := RegisterBuiltin(BoundCompare);
    BoundFormatCode := RegisterBuiltin(BoundFormat);
    BoundDateFormatCode := RegisterBuiltin(BoundDateFormat);
    LocaleCode := RegisterBuiltin(LocaleMethod);
  end;
  Intl := NewPlainObject;
  SetNative(TNativeSlot.sIntlObject, Intl);
  InstallValue(Global, 'Intl', Intl);
  InstallToStringTag(Intl, 'Intl');
  InstallFunction(Intl, 'getCanonicalLocales', GetCanonicalLocales, 1);
  InstallFunction(Intl, 'supportedValuesOf', SupportedValuesOf, 1);

  { dates and times }
  P := InstallService(Intl, TIntlKind.kDateTimeFormat, 'DateTimeFormat', 'Intl.DateTimeFormat',
    DateTimeFormatConstructor, DateTimeFormatSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', DateTimeFormatResolvedOptions, 0);
  InstallFunction(P, 'formatToParts', DateTimeFormatFormatToParts, 1);
  InstallAccessor(P, 'format', DateTimeFormatGetFormat);
  InstallFunction(P, 'formatRange', DateTimeFormatFormatRange, 2);
  InstallFunction(P, 'formatRangeToParts', DateTimeFormatFormatRangeToParts, 2);

  { numbers }
  P := InstallService(Intl, TIntlKind.kNumberFormat, 'NumberFormat', 'Intl.NumberFormat', NumberFormatConstructor,
    NumberFormatSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', NumberFormatResolvedOptions, 0);
  InstallFunction(P, 'formatToParts', NumberFormatFormatToParts, 1);
  InstallAccessor(P, 'format', NumberFormatGetFormat);
  InstallFunction(P, 'formatRange', NumberFormatFormatRange, 2);
  InstallFunction(P, 'formatRangeToParts', NumberFormatFormatRangeToParts, 2);

  { the order of words }
  P := InstallService(Intl, TIntlKind.kCollator, 'Collator', 'Intl.Collator', CollatorConstructor,
    CollatorSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', CollatorResolvedOptions, 0);
  InstallAccessor(P, 'compare', CollatorGetCompare);

  InstallBreakIterator(Intl);

  { the forms of words }
  P := InstallService(Intl, TIntlKind.kPluralRules, 'PluralRules', 'Intl.PluralRules', PluralRulesConstructor,
    PluralRulesSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', PluralRulesResolvedOptions, 0);
  InstallFunction(P, 'select', PluralRulesSelect, 1);
  InstallFunction(P, 'selectRange', PluralRulesSelectRange, 2);

  { how long ago }
  P := InstallService(Intl, TIntlKind.kRelativeTimeFormat, 'RelativeTimeFormat', 'Intl.RelativeTimeFormat',
    RelativeTimeFormatConstructor, RelativeTimeFormatSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', RelativeTimeFormatResolvedOptions, 0);
  InstallFunction(P, 'format', RelativeTimeFormatFormat, 2);
  InstallFunction(P, 'formatToParts', RelativeTimeFormatFormatToParts, 2);

  { several things in a row }
  P := InstallService(Intl, TIntlKind.kListFormat, 'ListFormat', 'Intl.ListFormat', ListFormatConstructor,
    ListFormatSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', ListFormatResolvedOptions, 0);
  InstallFunction(P, 'format', ListFormatFormat, 1);
  InstallFunction(P, 'formatToParts', ListFormatFormatToParts, 1);

  { a language }
  P := InstallService(Intl, TIntlKind.kLocale, 'Locale', 'Intl.Locale', LocaleConstructor, nil, 1);
  for Question := Low(TLocaleQuestion) to High(TLocaleQuestion) do
    if Question in kLocaleMethods then
      DefineProperty(P, InternalizeAscii(kLocaleNames[Question]), NewLocaleMethod(Question, ''))
    else
      AddProperty(P, KeyOfName(InternalizeAscii(kLocaleNames[Question])), NewAccessorPair(NewLocaleMethod(Question,
        'get '), UndefinedValue), kDontEnum, True);

  { names of languages and countries }
  P := InstallService(Intl, TIntlKind.kDisplayNames, 'DisplayNames', 'Intl.DisplayNames', DisplayNamesConstructor,
    DisplayNamesSupportedLocalesOf, 2);
  InstallFunction(P, 'resolvedOptions', DisplayNamesResolvedOptions, 0);
  InstallFunction(P, 'of', DisplayNamesOf, 1);

  InstallSegmenter(Intl);

  { how long something takes }
  P := InstallService(Intl, TIntlKind.kDurationFormat, 'DurationFormat', 'Intl.DurationFormat',
    DurationFormatConstructor, DurationFormatSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', DurationFormatResolvedOptions, 0);
  InstallFunction(P, 'format', DurationFormatFormat, 1);
  InstallFunction(P, 'formatToParts', DurationFormatFormatToParts, 1);
end;

end.
