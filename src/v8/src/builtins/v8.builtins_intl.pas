{ v8.builtins_intl - the object Intl. After Chromium 150's v8/src/builtins/builtins-intl.cc and v8/src/init/
  bootstrapper.cc. Copyright 2017 the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence,
  see licences/v8.txt.
  What is different here: what the services do is in units of their own, one for each. This one only puts their
  functions where scripts find them. }
unit v8.builtins_intl;

{$mode delphi}{$H+}{$scopedenums on}{$implicitexceptions off}

interface

procedure InstallIntl;

implementation

uses
  icu.uloc, v8.builtins, v8.contexts, v8.dictionary, v8.install, v8.intl_objects, v8.js_date_time_format, v8.js_locale,
  v8.js_number_format, v8.js_objects, v8.objects, v8.roots, v8.string_;

var
  { the numbers of these functions, or 0 if they have none yet }
  BoundFormatCode, BoundDateFormatCode, LocaleCode: LongInt;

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

{ get Intl.DateTimeFormat.prototype.format }
function DateTimeFormatGetFormat(const A: TArguments): TTagged;
begin
  Result := BoundFunctionOf(UnwrapIntl(A.Receiver, TIntlKind.kDateTimeFormat,
    'get Intl.DateTimeFormat.prototype.format'), BoundDateFormatCode, 1);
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
  Result := SupportedLocalesOf(A, TLocaleData.kAny, 'Intl.PluralRules.supportedLocalesOf');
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

procedure InstallIntl;
var
  Intl, P: TTagged;
  Question: TLocaleQuestion;
begin
  if BoundFormatCode = 0 then
  begin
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

  { the forms of words }
  P := InstallService(Intl, TIntlKind.kPluralRules, 'PluralRules', 'Intl.PluralRules', PluralRulesConstructor,
    PluralRulesSupportedLocalesOf, 0);
  InstallFunction(P, 'resolvedOptions', PluralRulesResolvedOptions, 0);
  InstallFunction(P, 'select', PluralRulesSelect, 1);
  InstallFunction(P, 'selectRange', PluralRulesSelectRange, 2);

  { a language }
  P := InstallService(Intl, TIntlKind.kLocale, 'Locale', 'Intl.Locale', LocaleConstructor, nil, 1);
  for Question := Low(TLocaleQuestion) to High(TLocaleQuestion) do
    if Question in kLocaleMethods then
      DefineProperty(P, InternalizeAscii(kLocaleNames[Question]), NewLocaleMethod(Question, ''))
    else
      AddProperty(P, KeyOfName(InternalizeAscii(kLocaleNames[Question])), NewAccessorPair(NewLocaleMethod(Question,
        'get '), UndefinedValue), kDontEnum, True);
end;

end.
