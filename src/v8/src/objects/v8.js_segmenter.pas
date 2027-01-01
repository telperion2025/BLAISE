{ v8.js_segmenter - Intl.Segmenter, which cuts a text into characters as people see them, words or sentences, and
  Intl.v8BreakIterator, which is older and only in Chromium. After Chromium 150's v8/src/objects/js-segmenter.cc,
  js-segments.cc, js-segment-iterator.cc and js-break-iterator.cc. Copyright 2018 the V8 project authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  What is different here: a text is cut at once,
    and where its pieces end is kept in the heap. So an object needs nothing
  that has to be given back later. }
unit v8.js_segmenter;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}

interface

uses
  v8.builtins, v8.objects;

{ --- Intl.Segmenter --- }

function SegmenterConstructor(const A: TArguments): TTagged;
function SegmenterResolvedOptions(const A: TArguments): TTagged;
{ gives an object with all segments }
function SegmenterSegment(const A: TArguments): TTagged;
{ the methods of that object }
function SegmentsContaining(const A: TArguments): TTagged;
function SegmentsIterator(const A: TArguments): TTagged;
function SegmentIteratorNext(const A: TArguments): TTagged;

{ --- Intl.v8BreakIterator --- }

type
  TBreakQuestion = (kAdoptText, kFirst, kNext, kCurrent, kBreakType);

const
  kBreakQuestionNames: array[TBreakQuestion] of PAnsiChar = ('adoptText', 'first', 'next', 'current', 'breakType');

function BreakIteratorConstructor(const A: TArguments): TTagged;
function BreakIteratorResolvedOptions(const A: TArguments): TTagged;
{ Checks the receiver, and gives the place for the function that belongs to it }
function BreakIteratorFunction(V: TTagged; Question: TBreakQuestion): PTagged;
{ what that function does. V is the iterator }
function AskBreakIterator(V: TTagged; Question: TBreakQuestion; Text: TTagged): TTagged;

implementation

uses
  base.strings.string_view, icu.brkiter, icu.uloc, v8.contexts, v8.intl_objects, v8.isolate, v8.js_objects,
  v8.message_template, v8.object_, v8.option_utils, v8.roots, v8.string_;

const
  kName = 'Intl.Segmenter';
  kOldName = 'Intl.v8BreakIterator';

type
  TCut = (kCharacter, kWord, kSentence, kLine);

const
  kGranularities: array[0..2] of PAnsiChar = ('grapheme', 'word', 'sentence');
  kOldTypes: array[0..3] of PAnsiChar = ('word', 'character', 'sentence', 'line');
  kCutsOfOldTypes: array[0..3] of TCut = (TCut.kWord, TCut.kCharacter, TCut.kSentence, TCut.kLine);
  kOldNames: array[TCut] of PAnsiChar = ('character', 'word', 'sentence', 'line');

type
  { for all of the objects. The value that they have besides is what Contents says }
  PSegmenterData = ^TSegmenterData;
  TSegmenterData = record
    Header: TIntlHeader;
    Cut: TCut;
    { of an iterator: at which end it is }
    Index: LongInt;
  end;

  { the end of a piece, and what the rules say of it }
  PEnd = ^TEnd;
  TEnd = record
    Position, Status: LongInt;
  end;

const
  { the slots of the array that segments, their iterators and v8BreakIterators have }
  kText = 0;
  kEnds = 1;
  kFunctions = 2;

{ --- cutting --- }

var
  { one of each kind of rules, made when it is first needed }
  Iterators: array[TBreakRules] of TBreakIterator;

function RulesFor(const D: TSegmenterData): TBreakRules;
begin
  case D.Cut of
    TCut.kCharacter: Result := TBreakRules.Character;
    TCut.kWord: Result := TBreakRules.Word;
    TCut.kSentence: Result := SentenceBreakRules(D.Header.Locale);
  else
    Result := LineBreakRules(D.Header.Locale, TLineBreakStrictness.Default);
  end;
end;

{ A BYTE_ARRAY of TEnd: the beginning of the text and all ends. Text is a string }
function EndsOf(const D: TSegmenterData; Text: TTagged): TTagged;
var
  Rules: TBreakRules;
  S: UnicodeString;
  Ends: array of TEnd;
  Count: LongInt;
  Position: SizeInt;
  I: TBreakIterator;
begin
  Rules := RulesFor(D);
  if Iterators[Rules] = nil then
    Iterators[Rules] := TBreakIterator.Create(Rules);
  I := Iterators[Rules];
  S := ToUnicodeString(Text);
  I.SetText(SV(PWideChar(S), Length(S)));
  Ends := nil;
  SetLength(Ends, 16);
  Count := 0;
  Position := I.First;
  while Position <> UBRK_DONE do
  begin
    if Count = Length(Ends) then
      SetLength(Ends, 2 * Count);
    Ends[Count].Position := Position;
    Ends[Count].Status := I.GetRuleStatus;
    Inc(Count);
    Position := I.Next;
  end;
  { the text goes away now }
  I.SetText(SV(PWideChar(nil), 0));
  Result := NewByteArray(Count * SizeOf(TEnd));
  Move(Ends[0], PByteArray(At(Result)).Bytes, Count * SizeOf(TEnd));
end;

{ the array with text and ends }
function Contents(V: TTagged): PFixedArray; inline;
begin
  Result := FixedArray(IntlExtra(V)^);
end;

function EndCount(V: TTagged): LongInt; inline;
begin
  Result := PByteArray(At(Contents(V).Items[kEnds])).Length div SizeOf(TEnd);
end;

function EndAt(V: TTagged; Index: LongInt): PEnd; inline;
begin
  Result := PEnd(@PByteArray(At(Contents(V).Items[kEnds])).Bytes) + Index;
end;

{ --- the segmenter --- }

function SegmenterConstructor(const A: TArguments): TTagged;
var
  Map, Requested, Options: TTagged;
  D: TSegmenterData;
  R: TResolvedLocale;
begin
  Map := MapForNew(A, kName, True);
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(A[0]);
  Options := GetOptionsObject(A[1]);
  ReadLocaleMatcher(Options, kName);
  ResolveLocale(Requested, TLocaleData.kAny, [], R);
  SetHeader(D.Header, TIntlKind.kSegmenter, R);
  D.Cut := TCut(GetStringOption(Options, 'granularity', kName, kGranularities, 0));
  Result := NewIntlObject(Map, D, SizeOf(D));
end;

function SegmenterResolvedOptions(const A: TArguments): TTagged;
var
  D: PSegmenterData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kSegmenter, 'Intl.Segmenter.prototype.resolvedOptions');
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Header.Locale);
  AddText(Result, 'granularity', kGranularities[Ord(D.Cut)]);
end;

function SegmenterSegment(const A: TArguments): TTagged;
var
  D: TSegmenterData;
  Text, List: TTagged;
begin
  D := PSegmenterData(CheckIntl(A.Receiver, TIntlKind.kSegmenter, 'Intl.Segmenter.prototype.segment'))^;
  Text := ToString(A[0]);
  D.Header.Kind := TIntlKind.kSegments;
  List := NewArrayOf([Text, EndsOf(D, Text)]);
  Result := NewIntlObject(Native(TNativeSlot.sIntlSegmentsMap), D, SizeOf(D));
  IntlExtra(Result)^ := List;
end;

{ --- its segments --- }

{ CreateSegmentDataObject: the piece that ends at Index, which is above 0 }
function SegmentAt(V: TTagged; Index: LongInt): TTagged;
var
  First, Last: PEnd;
begin
  First := EndAt(V, Index - 1);
  Last := EndAt(V, Index);
  Result := NewPlainObject;
  AddValue(Result, 'segment', SubString(Contents(V).Items[kText], First.Position, Last.Position));
  AddValue(Result, 'index', EndAt(V, Index - 1).Position);
  AddValue(Result, 'input', Contents(V).Items[kText]);
  if PSegmenterData(IntlData(V)).Cut = TCut.kWord then
    { everything but white space and punctuation }
    AddValue(Result, 'isWordLike', ToBoolean_(EndAt(V, Index).Status >= UBRK_WORD_NONE_LIMIT));
end;

{ containing(index): the segment in which this character is }
function SegmentsContaining(const A: TArguments): TTagged;
var
  Position: Double;
  First, Last, Middle: LongInt;
begin
  CheckIntl(A.Receiver, TIntlKind.kSegments, '%Segments.prototype%.containing');
  Position := ToInteger(A[0]);
  Last := EndCount(A.Receiver) - 1;
  if (Position < 0) or (Position >= EndAt(A.Receiver, Last).Position) then
    Exit(UndefinedValue);
  { the first end behind it }
  First := 1;
  while First < Last do
  begin
    Middle := (First + Last) div 2;
    if EndAt(A.Receiver, Middle).Position > Position then
      Last := Middle
    else
      First := Middle + 1;
  end;
  Result := SegmentAt(A.Receiver, First);
end;

function SegmentsIterator(const A: TArguments): TTagged;
var
  D: TSegmenterData;
begin
  D := PSegmenterData(CheckIntl(A.Receiver, TIntlKind.kSegments, '%SegmentIsPrototype%[@@iterator]'))^;
  D.Header.Kind := TIntlKind.kSegmentIterator;
  D.Index := 0;
  Result := NewIntlObject(Native(TNativeSlot.sIntlSegmentIteratorMap), D, SizeOf(D));
  { nobody changes the array, so both can have the same one }
  IntlExtra(Result)^ := IntlExtra(A.Receiver)^;
end;

function SegmentIteratorNext(const A: TArguments): TTagged;
var
  D: PSegmenterData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kSegmentIterator, '%SegmentIterator.prototype%.next');
  if D.Index >= EndCount(A.Receiver) - 1 then
    Exit(NewIteratorResult(UndefinedValue, True));
  Inc(D.Index);
  Result := NewIteratorResult(SegmentAt(A.Receiver, D.Index), False);
end;

{ --- Intl.v8BreakIterator --- }

{ it goes to the beginning of this text }
procedure AdoptText(V, Text: TTagged);
var
  D: PSegmenterData;
begin
  D := IntlData(V);
  D.Index := 0;
  Contents(V).Items[kEnds] := EndsOf(D^, Text);
  Contents(V).Items[kText] := Text;
end;

function BreakIteratorConstructor(const A: TArguments): TTagged;
var
  Map, Requested, Options, List: TTagged;
  D: TSegmenterData;
  R: TResolvedLocale;
begin
  Map := MapForNew(A, kOldName, False);
  FillChar(D, SizeOf(D), 0);
  Requested := CanonicalizeLocaleList(A[0]);
  Options := CoerceOptionsToObject(A[1], 'Intl.v8BreakIterator');
  ReadLocaleMatcher(Options, kOldName);
  ResolveLocale(Requested, TLocaleData.kAny, [], R);
  SetHeader(D.Header, TIntlKind.kBreakIterator, R);
  D.Cut := kCutsOfOldTypes[GetStringOption(Options, 'type', kOldName, kOldTypes, 0)];
  Result := NewIntlObject(Map, D, SizeOf(D));
  List := NewArrayOf([EmptyString, UndefinedValue, UndefinedValue, UndefinedValue, UndefinedValue, UndefinedValue,
    UndefinedValue]);
  IntlExtra(Result)^ := List;
  AdoptText(Result, EmptyString);
end;

function BreakIteratorResolvedOptions(const A: TArguments): TTagged;
var
  D: PSegmenterData;
begin
  D := CheckIntl(A.Receiver, TIntlKind.kBreakIterator, 'Intl.v8BreakIterator.prototype.resolvedOptions');
  Result := NewPlainObject;
  AddText(Result, 'locale', D.Header.Locale);
  AddText(Result, 'type', kOldNames[D.Cut]);
end;

function BreakIteratorFunction(V: TTagged; Question: TBreakQuestion): PTagged;
const
  kGetters: array[TBreakQuestion] of PAnsiChar = ('get Intl.v8BreakIterator.prototype.adoptText',
    'get Intl.v8BreakIterator.prototype.first', 'get Intl.v8BreakIterator.prototype.next',
    'get Intl.v8BreakIterator.prototype.current', 'get Intl.v8BreakIterator.prototype.breakType');
begin
  CheckIntl(V, TIntlKind.kBreakIterator, kGetters[Question]);
  Result := @Contents(V).Items[kFunctions + Ord(Question)];
end;

function AskBreakIterator(V: TTagged; Question: TBreakQuestion; Text: TTagged): TTagged;
const
  kTypes: array[0..4] of PAnsiChar = ('none', 'number', 'letter', 'kana', 'ideo');
var
  D: PSegmenterData;
  Status: LongInt;
begin
  D := IntlData(V);
  case Question of
    TBreakQuestion.kAdoptText:
      begin
        AdoptText(V, ToString(Text));
        Exit(UndefinedValue);
      end;
    TBreakQuestion.kFirst: D.Index := 0;
    TBreakQuestion.kNext:
      { it stays at the end }
      if D.Index >= EndCount(V) - 1 then
        Exit(Smi(UBRK_DONE))
      else
        Inc(D.Index);
    TBreakQuestion.kBreakType:
      begin
        Status := EndAt(V, D.Index).Status div 100;
        if Status <= High(kTypes) then
          Exit(InternalizeAscii(kTypes[Status]));
        Exit(InternalizeAscii('unknown'));
      end;
  end;
  Result := NewNumberFromInt(EndAt(V, D.Index).Position);
end;

end.
