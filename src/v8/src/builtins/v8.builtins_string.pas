{ v8.builtins_string - String, its prototype, and iterators of strings. After Chromium 150's
  v8/src/builtins/builtins-string.cc, builtins-string.tq, string-*.tq and builtins-intl.cc. Copyright 2016 the V8
  project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: localeCompare does without the tables of ICU. It knows letters, their marks and their case. }
unit v8.builtins_string;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.string_;

type
  { False if somebody has changed what the regular expression does. Then nothing has happened yet }
  TQuickReplacer = function(R, S, Replacement: TTagged; out Answer: TTagged): Boolean;

var
  { of v8.builtins_regexp }
  ReplaceQuickly: TQuickReplacer;

procedure InstallString;
{ what replace puts in the place of Text[Position .. Position + length of Matched]. Captures is a FIXED_ARRAY whose
  first one is not a group, and NamedCaptures an object or undefined }
procedure AddSubstitution(var B: TStringBuilder; Matched, Text: TTagged; Position: LongInt; Captures, NamedCaptures,
  Template: TTagged);
{ whether it says that it is one }
function IsRegExp(V: TTagged): Boolean;
{ the position behind the character, of which there may be two halves }
function AdvanceStringIndex(Text: TTagged; Index: Double; IsUnicode: Boolean): Double;
{ -1, 0 or 1, as people sort }
function CompareForPeople(A, B: TTagged): LongInt;

implementation

uses
  v8.builtins, v8.builtins_array, v8.builtins_number, v8.char_predicates, v8.contexts, v8.dictionary, v8.execution,
  v8.install, v8.isolate, v8.js_objects, v8.map, v8.message_template, v8.messages, v8.object_, v8.roots,
  icu.casemap, icu.normalizer2, base.strings.string_view;

{ --- String --- }

function StringConstructor(const A: TArguments): TTagged;
var
  Value: TTagged;
begin
  Value := EmptyString;
  if A.Count > 0 then
    { a symbol is only made text if somebody asks for it like this }
    if not A.IsConstructCall and IsSymbol(A[0]) then
      Exit(NoSideEffectsToString(A[0]))
    else
      Value := ToString(A[0]);
  if not A.IsConstructCall then
    Exit(Value);
  { with new it is an object around the text }
  Result := NewObjectFromConstructor(A.Callee, A.NewTarget);
  PJSPrimitiveWrapper(At(Result)).Value := Value;
end;

function StringFromCharCode_(const A: TArguments): TTagged;
var
  B: TStringBuilder;
  I: LongInt;
begin
  if A.Count = 1 then
    { the usual case. Only 16 bits count }
    Exit(StringFromCharCode(ToInt32(A[0]) and $FFFF));
  { one unit of 16 bits for each argument }
  B.Init(A.Count);
  for I := 0 to A.Count - 1 do
    B.AddChar(ToInt32(A[I]) and $FFFF);
  Result := B.Finish;
end;

{ String.fromCodePoint(...codes): a text of whole characters }
function StringFromCodePoint_(const A: TArguments): TTagged;
var
  B: TStringBuilder;
  I: LongInt;
  C: Double;
begin
  B.Init(A.Count);
  for I := 0 to A.Count - 1 do
  begin
    { a fraction, or what is no character, is an error }
    C := ToNumberValue(A[I]);
    if not IsFinite(C) or (C <> DoubleToInteger(C)) or (C < 0) or (C > $10FFFF) then
      ThrowRangeError(TMessageTemplate.kInvalidCodePoint, A[I]);
    { one or two units }
    B.AddCodePoint(Trunc(C));
  end;
  Result := B.Finish;
end;

{ the text as it is in the source, with values between the parts }
function StringRaw(const A: TArguments): TTagged;
var
  Raw: TTagged;
  B: TStringBuilder;
  Length: Double;
  I: LongInt;
begin
  Raw := ToObject(GetProperty(ToObject(A[0]), Str[sRaw]));
  Length := LengthOfArrayLike(Raw);
  { parts and values in turn. The last part has no value behind it }
  B.Init;
  I := 0;
  while I < Length do
  begin
    B.AddString(ToString(GetElement(Raw, I)));
    if (I + 1 < Length) and (I + 1 < A.Count) then
      B.AddString(ToString(A[I + 1]));
    Inc(I);
  end;
  Result := B.Finish;
end;

{ --- parts --- }

function StringAt(const A: TArguments): TTagged;
var
  S: TTagged;
  Index: Double;
begin
  S := ThisToString(A.Receiver, 'String.prototype.at');
  Index := ToInteger(A[0]);
  if Index < 0 then
    Index := Index + StringLength(S);
  { undefined and not an empty text }
  if (Index < 0) or (Index >= StringLength(S)) then
    Exit(UndefinedValue);
  Result := StringFromCharCode(CharCodeAt(S, Trunc(Index)));
end;

{ text.charAt(index): one unit as a text, or an empty text }
function StringCharAt(const A: TArguments): TTagged;
var
  S: TTagged;
  Index: Double;
begin
  S := ThisToString(A.Receiver, 'String.prototype.charAt');
  Index := ToInteger(A[0]);
  if (Index < 0) or (Index >= StringLength(S)) then
    Exit(EmptyString);
  Result := StringFromCharCode(CharCodeAt(S, Trunc(Index)));
end;

{ text.charCodeAt(index): one unit as a number }
function StringCharCodeAt(const A: TArguments): TTagged;
var
  S: TTagged;
  Index: Double;
begin
  S := ThisToString(A.Receiver, 'String.prototype.charCodeAt');
  Index := ToInteger(A[0]);
  if (Index < 0) or (Index >= StringLength(S)) then
    { here it is NaN }
    Exit(NaNValue);
  Result := Smi(CharCodeAt(S, Trunc(Index)));
end;

{ text.codePointAt(index): the character there, of one or two units }
function StringCodePointAt(const A: TArguments): TTagged;
var
  S: TTagged;
  Index: Double;
begin
  S := ThisToString(A.Receiver, 'String.prototype.codePointAt');
  Index := ToInteger(A[0]);
  if (Index < 0) or (Index >= StringLength(S)) then
    Exit(UndefinedValue);
  Result := Smi(CodePointAt(Chars(S), Trunc(Index)));
end;

function StringSlice(const A: TArguments): TTagged;
{ numbers below 0 count from the end }
var
  S: TTagged;
  First, Last: Double;
begin
  S := ThisToString(A.Receiver, 'String.prototype.slice');
  First := RelativeIndex(A[0], StringLength(S), 0);
  Last := RelativeIndex(A[1], StringLength(S), StringLength(S));
  if First >= Last then
    Exit(EmptyString);
  Result := SubString(S, Trunc(First), Trunc(Last));
end;

{ the second one is a length here, and not an end }
function StringSubstr(const A: TArguments): TTagged;
var
  S: TTagged;
  First, Last: Double;
begin
  S := ThisToString(A.Receiver, 'String.prototype.substr');
  { a negative one counts from the end }
  First := RelativeIndex(A[0], StringLength(S), 0);
  Last := StringLength(S);
  if A[1] <> UndefinedValue then
    Last := First + ToInteger(A[1]);
  if Last > StringLength(S) then
    Last := StringLength(S);
  if First >= Last then
    Exit(EmptyString);
  Result := SubString(S, Trunc(First), Trunc(Last));
end;

{ 0 to Length }
function Clamp(V: TTagged; Length: LongInt; Default_: Double): LongInt;
var
  { undefined means the default }
  Index: Double;
begin
  Index := Default_;
  if V <> UndefinedValue then
    Index := ToInteger(V);
  if Index < 0 then
    Index := 0
  else if Index > Length then
    Index := Length;
  Result := Trunc(Index);
end;

{ text.substring(first, last) }
function StringSubstring(const A: TArguments): TTagged;
var
  S: TTagged;
  First, Last: LongInt;
begin
  S := ThisToString(A.Receiver, 'String.prototype.substring');
  First := Clamp(A[0], StringLength(S), 0);
  Last := Clamp(A[1], StringLength(S), StringLength(S));
  if First <= Last then
    Result := SubString(S, First, Last)
  else
    { turned round if they are the wrong way }
    Result := SubString(S, Last, First);
end;

{ both ends without white space. The text itself stays as it is }
function TrimText(S: TTagged; AtStart, AtEnd: Boolean): TTagged;
var
  C: TChars;
  First, Last: LongInt;
begin
  C := Chars(S);
  First := 0;
  Last := C.Length;
  { up to the first letter that is no space }
  if AtStart then
    while (First < Last) and IsWhiteSpaceOrLineTerminator(CharAt(C, First)) do
      Inc(First);
  { the same from behind }
  if AtEnd then
    while (First < Last) and IsWhiteSpaceOrLineTerminator(CharAt(C, Last - 1)) do
      Dec(Last);
  Result := SubString(S, First, Last);
end;

{ text.trim() }
function StringTrim(const A: TArguments): TTagged;
begin
  Result := TrimText(ThisToString(A.Receiver, 'String.prototype.trim'), True, True);
end;

{ text.trimStart(), which stack traces know by its old name }
function StringTrimStart(const A: TArguments): TTagged;
begin
  Result := TrimText(ThisToString(A.Receiver, 'String.prototype.trimLeft'), True, False);
end;

{ text.trimEnd() }
function StringTrimEnd(const A: TArguments): TTagged;
begin
  Result := TrimText(ThisToString(A.Receiver, 'String.prototype.trimRight'), False, True);
end;

{ --- looking for something --- }

function IsRegExp(V: TTagged): Boolean;
var
  M: TTagged;
begin
  if not IsReceiver(V) then
    Exit(False);
  { an object may say that it is one, or that it is not }
  M := GetProperty(V, Sym[yMatch]);
  if M <> UndefinedValue then
    Exit(ToBoolean(M));
  Result := TypeOf(V) = TInstanceType.JS_REG_EXP;
end;

{ of includes, startsWith and endsWith }
function SearchArgument(V: TTagged; Method: PAnsiChar): TTagged;
begin
  { it was most probably meant for another method }
  if IsRegExp(V) then
    ThrowTypeError(TMessageTemplate.kFirstArgumentNotRegExp, InternalizeAscii(Method));
  Result := ToString(V);
end;

{ text.includes(pattern, first) }
function StringIncludes(const A: TArguments): TTagged;
var
  S, Pattern: TTagged;
begin
  S := ThisToString(A.Receiver, 'String.prototype.includes');
  Pattern := SearchArgument(A[0], 'String.prototype.includes');
  Result := ToBoolean_(FindString(Chars(S), Chars(Pattern), Clamp(A[1], StringLength(S), 0)) >= 0);
end;

{ text.startsWith(pattern, first) }
function StringStartsWith(const A: TArguments): TTagged;
var
  S, Pattern: TTagged;
  First: LongInt;
begin
  S := ThisToString(A.Receiver, 'String.prototype.startsWith');
  Pattern := SearchArgument(A[0], 'String.prototype.startsWith');
  First := Clamp(A[1], StringLength(S), 0);
  Result := ToBoolean_((StringLength(Pattern) <= StringLength(S) - First) and CharsEqual(Chars(S), First,
    Chars(Pattern), 0, StringLength(Pattern)));
end;

{ text.endsWith(pattern, end) }
function StringEndsWith(const A: TArguments): TTagged;
var
  S, Pattern: TTagged;
  First: LongInt;
begin
  S := ThisToString(A.Receiver, 'String.prototype.endsWith');
  Pattern := SearchArgument(A[0], 'String.prototype.endsWith');
  { where it would have to begin }
  First := Clamp(A[1], StringLength(S), StringLength(S)) - StringLength(Pattern);
  Result := ToBoolean_((First >= 0) and CharsEqual(Chars(S), First, Chars(Pattern), 0, StringLength(Pattern)));
end;

{ text.indexOf(pattern, first): where it is first found, or -1 }
function StringIndexOf(const A: TArguments): TTagged;
var
  S, Pattern: TTagged;
  First: LongInt;
begin
  S := ThisToString(A.Receiver, 'String.prototype.indexOf');
  Pattern := ToString(A[0]);
  First := Clamp(A[1], StringLength(S), 0);
  Result := Smi(FindString(Chars(S), Chars(Pattern), First));
end;

{ text.lastIndexOf(pattern, last): the same from behind }
function StringLastIndexOf(const A: TArguments): TTagged;
var
  S, Pattern: TTagged;
  Position: Double;
  First: LongInt;
begin
  S := ThisToString(A.Receiver, 'String.prototype.lastIndexOf');
  Pattern := ToString(A[0]);
  Position := ToNumberValue(A[1]);
  { it cannot begin behind this }
  First := StringLength(S) - StringLength(Pattern);
  { NaN, or nothing given, means the whole text }
  if not IsNaN(Position) then
  begin
    Position := DoubleToInteger(Position);
    if Position < 0 then
      Position := 0;
    if Position < First then
      First := Trunc(Position);
  end;
  { the pattern is longer than the text }
  if First < 0 then
    Exit(Smi(-1));
  Result := Smi(FindLastString(Chars(S), Chars(Pattern), First));
end;

{ --- new strings --- }

{ text.concat(...others) }
function StringConcat(const A: TArguments): TTagged;
var
  I: LongInt;
begin
  Result := ThisToString(A.Receiver, 'String.prototype.concat');
  for I := 0 to A.Count - 1 do
    Result := Concat(Result, ToString(A[I]));
end;

{ S so many times }
function RepeatText(S: TTagged; Count: LongInt): TTagged;
begin
  Result := EmptyString;
  while Count > 0 do
  begin
    { by doubling, so that a long one takes few steps }
    if Odd(Count) then
      Result := Concat(Result, S);
    Count := Count shr 1;
    if Count > 0 then
      S := Concat(S, S);
  end;
end;

{ text.repeat(count) }
function StringRepeat(const A: TArguments): TTagged;
var
  S: TTagged;
  Count: Double;
begin
  S := ThisToString(A.Receiver, 'String.prototype.repeat');
  Count := ToInteger(A[0]);
  { a negative number or infinity is an error }
  if (Count < 0) or not IsFinite(Count) then
    ThrowRangeError(TMessageTemplate.kInvalidCountValue, A[0]);
  { checked before the length is, so this is allowed with any number }
  if (StringLength(S) = 0) or (Count = 0) then
    Exit(EmptyString);
  { it is not begun if it cannot be finished }
  if Count * StringLength(S) > kMaxStringLength then
    ThrowRangeError(TMessageTemplate.kInvalidStringLength);
  Result := RepeatText(S, Trunc(Count));
end;

{ fills it up to a length }
function Pad(const A: TArguments; AtStart: Boolean; Method: PAnsiChar): TTagged;
var
  S, Fill: TTagged;
  Length: Double;
  Count: LongInt;
begin
  S := ThisToString(A.Receiver, Method);
  Length := ToLength(A[0]);
  { it is long enough already }
  if Length <= StringLength(S) then
    Exit(S);
  Fill := StringFromCharCode(32);
  if A[1] <> UndefinedValue then
    Fill := ToString(A[1]);
  { there is nothing to fill it with }
  if StringLength(Fill) = 0 then
    Exit(S);
  if Length > kMaxStringLength then
    ThrowRangeError(TMessageTemplate.kInvalidStringLength);
  Count := Trunc(Length) - StringLength(S);
  { as often as it fits, and then a part of it }
  Fill := Concat(RepeatText(Fill, Count div StringLength(Fill)), SubString(Fill, 0, Count mod StringLength(Fill)));
  { on the left or on the right }
  if AtStart then
    Result := Concat(Fill, S)
  else
    Result := Concat(S, Fill);
end;

{ text.padStart(length, fill) }
function StringPadStart(const A: TArguments): TTagged;
begin
  Result := Pad(A, True, 'String.prototype.padStart');
end;

{ text.padEnd(length, fill) }
function StringPadEnd(const A: TArguments): TTagged;
begin
  Result := Pad(A, False, 'String.prototype.padEnd');
end;

{ the first half of a character without its other half, or -1 }
function FindLoneSurrogate(S: TTagged): LongInt;
var
  C: TChars;
begin
  C := Chars(S);
  { such a text has no halves }
  if C.IsOneByte then
    Exit(-1);
  Result := 0;
  while Result < C.Length do
  begin
    if Word(C.Two[Result]) and $F800 = $D800 then
    begin
      { no second half behind it }
      if CodePointAt(C, Result) <= $FFFF then
        Exit;
      Inc(Result);
    end;
    Inc(Result);
  end;
  Result := -1;
end;

{ text.isWellFormed(): true if there is no half character }
function StringIsWellFormed(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(FindLoneSurrogate(ThisToString(A.Receiver, 'String.prototype.isWellFormed')) < 0);
end;

{ text.toWellFormed(): the text with a sign for each half character }
function StringToWellFormed(const A: TArguments): TTagged;
var
  C: TChars;
  B: TStringBuilder;
  I: LongInt;
  Code: LongWord;
begin
  Result := ThisToString(A.Receiver, 'String.prototype.toWellFormed');
  { mostly there is nothing to do, and it is the same text }
  if FindLoneSurrogate(Result) < 0 then
    Exit;
  C := Chars(Result);
  B.Init(C.Length);
  I := 0;
  while I < C.Length do
  begin
    Code := CodePointAt(C, I);
    { the sign for what cannot be shown }
    if Code and $FFFFF800 = $D800 then
      Code := $FFFD;
    B.AddCodePoint(Code);
    Inc(I, 1 + Ord(Code > $FFFF));
  end;
  Result := B.Finish;
end;

{ --- upper and lower case, and forms --- }

{ these have strings of Pascal, and throw nothing }
function MapCase(S: TTagged; const Locale: RawByteString; IsUpper: Boolean): TTagged;
begin
  if IsUpper then
    Result := StringFromUnicode(CaseMapToUpper(Locale, SV(ToUnicodeString(S))))
  else
    Result := StringFromUnicode(CaseMapToLower(Locale, SV(ToUnicodeString(S))));
end;

{ text with its marks in one of the four forms }
function NormalizeText(S: TTagged; Form: TNormalizer2): TTagged;
begin
  Result := StringFromUnicode(Normalize(Form, SV(ToUnicodeString(S))));
end;

{ the usual way for upper and lower case. Texts with only ASCII need no table }
function MapCaseAscii(S: TTagged; IsUpper: Boolean): TTagged;
var
  C: TChars;
  I: LongInt;
  P: PByte;
  { the letters that change }
  First, Last: Byte;
begin
  C := Chars(S);
  if IsUpper then
    First := Ord('a')
  else
    First := Ord('A');
  Last := First + 25;
  if not C.IsOneByte then
    Exit(MapCase(S, '', IsUpper));
  I := 0;
  { up to the first letter that changes }
  while (I < C.Length) and (C.One[I] < 128) and ((C.One[I] < First) or (C.One[I] > Last)) do
    Inc(I);
  { none, so it stays the same text }
  if I = C.Length then
    Exit(S);
  while (I < C.Length) and (C.One[I] < 128) do
    Inc(I);
  { it has others than ASCII, for which there are tables }
  if I < C.Length then
    Exit(MapCase(S, '', IsUpper));
  Result := AllocateOneByte(C.Length, P);
  C := Chars(S);
  for I := 0 to C.Length - 1 do
    if (C.One[I] >= First) and (C.One[I] <= Last) then
      { upper and lower case differ in one bit }
      P[I] := C.One[I] xor 32
    else
      P[I] := C.One[I];
end;

function MapCaseOfLanguage(S, Language: TTagged; IsUpper: Boolean): TTagged;
begin
  Result := MapCase(S, ToUtf8(Language), IsUpper);
end;

{ only a few languages have rules of their own }
function MapCaseOfLocale(S, Locales: TTagged; IsUpper: Boolean): TTagged;
var
  C: TChars;
  I: LongInt;
  Language: TTagged;
  IsRight: Boolean;
begin
  { of a list only the first language counts }
  if HasType(Locales, TInstanceType.JS_ARRAY) then
    Locales := GetElement(Locales, 0);
  if not IsString(Locales) then
  begin
    { null cannot be a list of languages }
    if Locales = NullValue then
      ThrowTypeError(TMessageTemplate.kUndefinedOrNullToObject);
    Exit(MapCaseAscii(S, IsUpper));
  end;
  C := Chars(Locales);
  { the first part has two or three letters, or five to eight. Nothing is empty }
  I := 0;
  while (I < C.Length) and (CharAt(C, I) <> Ord('-')) do
    Inc(I);
  IsRight := (I in [2, 3, 5..8]) and (CharAt(C, C.Length - 1) <> Ord('-'));
  Language := SubString(Locales, 0, I);
  { only letters, digits and single hyphens may be in a name }
  for I := 0 to C.Length - 1 do
    case CharAt(C, I) of
      Ord('0')..Ord('9'), Ord('a')..Ord('z'), Ord('A')..Ord('Z'): ;
      Ord('-'):
        if CharAt(C, I - 1) = Ord('-') then
          IsRight := False;
    else
      IsRight := False;
    end;
  { this is no name of a language }
  if not IsRight then
    ThrowRangeError(TMessageTemplate.kInvalidLanguageTag, Locales);
  Language := MapCaseAscii(Language, False);
  { the languages with rules of their own }
  if (StringLength(Language) = 2) and (FindString(Chars(AsciiString('tr az lt el hy')), Chars(Language), 0) >= 0) then
    Result := MapCaseOfLanguage(S, Language, IsUpper)
  else
    Result := MapCaseAscii(S, IsUpper);
end;

{ text.toLowerCase() }
function StringToLowerCase(const A: TArguments): TTagged;
begin
  Result := MapCaseAscii(ThisToString(A.Receiver, 'String.prototype.toLowerCase'), False);
end;

{ text.toUpperCase() }
function StringToUpperCase(const A: TArguments): TTagged;
begin
  Result := MapCaseAscii(ThisToString(A.Receiver, 'String.prototype.toUpperCase'), True);
end;

{ text.toLocaleLowerCase(locales) }
function StringToLocaleLowerCase(const A: TArguments): TTagged;
begin
  Result := MapCaseOfLocale(ThisToString(A.Receiver, 'String.prototype.toLocaleLowerCase'), A[0], False);
end;

{ text.toLocaleUpperCase(locales) }
function StringToLocaleUpperCase(const A: TArguments): TTagged;
begin
  Result := MapCaseOfLocale(ThisToString(A.Receiver, 'String.prototype.toLocaleUpperCase'), A[0], True);
end;

{ text.normalize(form) }
function StringNormalize(const A: TArguments): TTagged;
var
  S, Name: TTagged;
  Form: TNormalizer2;
begin
  S := ThisToString(A.Receiver, 'String.prototype.normalize');
  { the usual one, with letters and marks put together }
  Form := TNormalizer2.NFC;
  if A[0] <> UndefinedValue then
  begin
    { the name must be right to the letter }
    Name := Internalize(ToString(A[0]));
    if Name = InternalizeAscii('NFC') then
      Form := TNormalizer2.NFC
    else if Name = InternalizeAscii('NFD') then
      Form := TNormalizer2.NFD
    else if Name = InternalizeAscii('NFKC') then
      Form := TNormalizer2.NFKC
    else if Name = InternalizeAscii('NFKD') then
      Form := TNormalizer2.NFKD
    else
      ThrowRangeError(TMessageTemplate.kNormalizationForm, InternalizeAscii('NFC, NFD, NFKC, NFKD'));
  end;
  { the work is done by ICU }
  Result := NormalizeText(S, Form);
end;

function CompareForPeople(A, B: TTagged): LongInt;
var
  { 0 letters, 1 marks, 2 upper or lower case }
  Level: LongInt;

  { 0 if it does not matter at this level }
  function Weight(C: WideChar): LongInt;
  begin
    Result := Ord(C);
    { a mark only counts at its own level }
    if GetCombiningClass(Result) <> 0 then
    begin
      if Level <> 1 then
        Result := 0;
      Exit;
    end;
    { level 0 is the letter, and later ones the marks and the case }
    case Level of
      0:
        { digits stand before letters, and signs before both }
        case C of
          '0'..'9': Result := $100 + Ord(C);
          'a'..'z': Result := $200 + Ord(C);
          'A'..'Z': Result := $220 + Ord(C);
          '_': Result := 2;
          '-': Result := 3;
          ',': Result := 4;
          ';': Result := 5;
          { other signs in the order that people expect }
          ':': Result := 6;
          '!': Result := 7;
          '?': Result := 8;
          '.': Result := 9;
          #0..#8: Result := 0;
          #9..#13, ' ': Result := 1;
        { the rest of ASCII, and then everything else }
        else
          if Ord(C) < 128 then
            Result := $10 + Ord(C)
          else
            { behind all of ASCII }
            Result := $400 + Ord(CaseMapFold(SV(UnicodeString(C)))[1]);
        end;
      1: Result := 1;
      2: Result := 1 + Ord((C >= 'A') and (C <= 'Z') or (Ord(C) >= 128) and
        (CaseMapToLower('', SV(UnicodeString(C))) <> C));
    end;
  end;

var
  P, Q: UnicodeString;
  I, J, V, W: LongInt;
begin
  { marks stand on their own in this form }
  P := Normalize(TNormalizer2.NFD, SV(ToUnicodeString(A)));
  Q := Normalize(TNormalizer2.NFD, SV(ToUnicodeString(B)));
  { a later level only decides if all before it are the same }
  for Level := 0 to 2 do
  begin
    I := 1;
    J := 1;
    { from one that counts to the next on each side }
    repeat
      V := 0;
      while (V = 0) and (I <= Length(P)) do
      begin
        V := Weight(P[I]);
        Inc(I);
      end;
      { the same in the other text }
      W := 0;
      while (W = 0) and (J <= Length(Q)) do
      begin
        W := Weight(Q[J]);
        Inc(J);
      end;
      { smaller, so it stands in front }
      if V < W then
        Exit(-1);
      if V > W then
        Exit(1);
    { both are at the end, without a difference }
    until V = 0;
  end;
  Result := 0;
end;

function StringLocaleCompare(const A: TArguments): TTagged;
var
  S: TTagged;
begin
  S := ThisToString(A.Receiver, 'String.prototype.localeCompare');
  Result := Smi(CompareForPeople(S, ToString(A[0])));
end;

{ --- with regular expressions --- }

{ the function that V itself has for this, or undefined }
function MethodOf(V: TTagged; Symbol: TRootSymbol): TTagged; inline;
begin
  if IsReceiver(V) then
    Result := GetMethod(V, KeyOfName(Sym[Symbol]))
  else
    Result := UndefinedValue;
end;

{ text methods can be used on any object, but not on undefined or null }
procedure CheckReceiver(const A: TArguments; Method: PAnsiChar);
begin
  if IsNullOrUndefined(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kCalledOnNullOrUndefined, InternalizeAscii(Method));
end;

{ what is no regular expression becomes one }
function MatchWith(const A: TArguments; Symbol: TRootSymbol; Method: PAnsiChar; Flags: TTagged): TTagged;
var
  F, S, R, Pattern: TTagged;
begin
  CheckReceiver(A, Method);
  F := MethodOf(A[0], Symbol);
  { an expression does it itself }
  if F <> UndefinedValue then
    Exit(Call(F, A[0], A.Receiver));
  S := ToString(A.Receiver);
  Pattern := A[0];
  if Flags = 0 then
    R := Construct(Native(TNativeSlot.sRegExpFunction), [Pattern])
  else
    R := Construct(Native(TNativeSlot.sRegExpFunction), [Pattern, Flags]);
  { whatever exec was put there gets called }
  Result := Call(GetV(R, KeyOfName(Sym[Symbol])), R, S);
end;

function StringMatch(const A: TArguments): TTagged;
begin
  Result := MatchWith(A, yMatch, 'String.prototype.match', 0);
end;

function StringSearch(const A: TArguments): TTagged;
begin
  Result := MatchWith(A, ySearch, 'String.prototype.search', 0);
end;

{ of matchAll and replaceAll: a regular expression must find all }
{ Template: if it has no flags at all }
procedure CheckIsGlobal(V: TTagged; Method: PAnsiChar; Template: TMessageTemplate);
var
  Flags: TTagged;
begin
  { a text has no flags }
  if not IsRegExp(V) then
    Exit;
  Flags := GetProperty(V, Str[sFlags]);
  if IsNullOrUndefined(Flags) then
    ThrowTypeError(Template, InternalizeAscii(Method));
  Flags := ToString(Flags);
  if FindString(Chars(Flags), Chars(StringFromCharCode(Ord('g'))), 0) < 0 then
    ThrowTypeError(TMessageTemplate.kRegExpGlobalInvokedOnNonGlobal, InternalizeAscii(Method));
end;

{ text.matchAll(regexp): an iterator for all matches }
function StringMatchAll(const A: TArguments): TTagged;
begin
  CheckReceiver(A, 'String.prototype.matchAll');
  CheckIsGlobal(A[0], 'String.prototype.matchAll', TMessageTemplate.kStringMatchAllNullOrUndefinedFlags);
  Result := MatchWith(A, yMatchAll, 'String.prototype.matchAll', StringFromCharCode(Ord('g')));
end;

{ puts the replacement into B, with $1, $& and the like filled in }
procedure AddSubstitution(var B: TStringBuilder; Matched, Text: TTagged; Position: LongInt; Captures, NamedCaptures,
  Template: TTagged);
var
  C: TChars;
  I, Start, Count, Index, Stop: LongInt;
  Next, Value: TTagged;
  Code: LongWord;
begin
  { the groups that there are }
  Count := 0;
  if Captures <> 0 then
    Count := FixedArray(Captures).Length - 1;
  C := Chars(Template);
  I := 0;
  Start := 0;
  { a single $ at the end means itself }
  while I < C.Length - 1 do
  begin
    if CharAt(C, I) <> Ord('$') then
    begin
      Inc(I);
      Continue;
    end;
    { all up to the $ is copied }
    B.AddPart(Template, Start, I);
    Start := I;
    Code := CharAt(C, I + 1);
    Inc(I, 2);
    case Code of
      Ord('$'):
        { two of them give one }
        begin
          B.AddChar(Ord('$'));
          Start := I;
        end;
      Ord('&'):
        begin
          B.AddString(Matched);
          Start := I;
        end;
      { all before the match }
      Ord('`'):
        begin
          B.AddPart(Text, 0, Position);
          Start := I;
        end;
      { all behind it }
      Ord(''''):
        begin
          Stop := Position + StringLength(Matched);
          if Stop < StringLength(Text) then
            B.AddPart(Text, Stop, StringLength(Text));
          Start := I;
        end;
      Ord('0')..Ord('9'):
        begin
          Index := Code - Ord('0');
          { two digits, if there are so many groups }
          if (I < C.Length) and (CharAt(C, I) >= Ord('0')) and (CharAt(C, I) <= Ord('9')) and
            (Index * 10 + LongInt(CharAt(C, I)) - Ord('0') <= Count) and
            (Index * 10 + LongInt(CharAt(C, I)) - Ord('0') > 0) then
          begin
            Index := Index * 10 + LongInt(CharAt(C, I)) - Ord('0');
            Inc(I);
          end;
          { $1 to $99 }
          if (Index >= 1) and (Index <= Count) then
          begin
            { a group that took no part gives nothing }
            Value := FixedArray(Captures).Items[Index];
            if Value <> UndefinedValue then
              B.AddString(Value);
            Start := I;
          end
          else
            { there is no such group, so it stays as it is written }
            Dec(I);
        end;
      Ord('<'):
        if NamedCaptures <> UndefinedValue then
        begin
          Next := StringFromCharCode(Ord('>'));
          Stop := FindString(C, Chars(Next), I);
          if Stop >= 0 then
          begin
            { a name. A getter may be called for it }
            Value := GetProperty(NamedCaptures, ToPropertyKey(SubString(Template, I, Stop)), NamedCaptures);
            if Value <> UndefinedValue then
              B.AddString(ToString(Value));
            { calling something may have moved nothing, but the string may be another one }
            C := Chars(Template);
            I := Stop + 1;
            Start := I;
          end;
        end;
    else
      { it means nothing, so it is copied with the rest }
      Dec(I);
    end;
  end;
  { what is behind the last $ }
  B.AddPart(Template, Start, C.Length);
end;

{ replace and replaceAll }
function ReplaceText(const A: TArguments; IsAll: Boolean; Method: PAnsiChar): TTagged;
var
  F, S, Pattern, Replacement, Value: TTagged;
  B: TStringBuilder;
  Position, Stop, Step: LongInt;
  IsFunction, WasFound: Boolean;
begin
  CheckReceiver(A, Method);
  if IsAll then
    CheckIsGlobal(A[0], Method, TMessageTemplate.kCalledOnNullOrUndefined);
  { an expression, or whatever has this method, does it itself }
  F := MethodOf(A[0], yReplace);
  if F <> UndefinedValue then
  begin
    { the short way for a common expression }
    if not IsAll and (F = Native(TNativeSlot.sRegExpReplace)) and IsString(A.Receiver) and
      HasType(A[0], TInstanceType.JS_REG_EXP) and ReplaceQuickly(A[0], A.Receiver, A[1], Result) then
      Exit;
    Exit(Call(F, A[0], A.Receiver, A[1]));
  end;
  { otherwise it looks for a text }
  S := ToString(A.Receiver);
  Pattern := ToString(A[0]);
  Replacement := A[1];
  { a function is asked for each place }
  IsFunction := IsCallable(Replacement);
  if not IsFunction then
    Replacement := ToString(Replacement);
  Step := StringLength(Pattern);
  { an empty one is found at each place, also at the end }
  if Step = 0 then
    Step := 1;
  B.Init;
  Stop := 0;
  WasFound := False;
  Position := FindString(Chars(S), Chars(Pattern), 0);
  while Position >= 0 do
  begin
    WasFound := True;
    { the function gets the match, where it is, and the whole text }
    if IsFunction then
      Value := ToString(Call(Replacement, UndefinedValue, Pattern, Smi(Position), S))
    else
      Value := 0;
    B.AddPart(S, Stop, Position);
    if IsFunction then
      B.AddString(Value)
    { a text can have $ in it }
    else
      AddSubstitution(B, Pattern, S, Position, 0, UndefinedValue, Replacement);
    Stop := Position + StringLength(Pattern);
    { replace takes only the first }
    if not IsAll or (Position + Step > StringLength(S)) then
      Break;
    { behind the last one }
    Position := FindString(Chars(S), Chars(Pattern), Position + Step);
  end;
  { nothing found: the same text }
  if not WasFound then
    Exit(S);
  if Stop < StringLength(S) then
    B.AddPart(S, Stop, StringLength(S));
  Result := B.Finish;
end;

{ text.replace(pattern, replacement): only the first place for a text }
function StringReplace(const A: TArguments): TTagged;
begin
  Result := ReplaceText(A, False, 'String.prototype.replace');
end;

{ text.replaceAll(pattern, replacement) }
function StringReplaceAll(const A: TArguments): TTagged;
begin
  Result := ReplaceText(A, True, 'String.prototype.replaceAll');
end;

{ text.split(separator, limit) }
function StringSplit(const A: TArguments): TTagged;
var
  F, S, Separator: TTagged;
  Limit, Count: LongWord;
  Position, Start, I: LongInt;
begin
  CheckReceiver(A, 'String.prototype.split');
  { an expression does it itself }
  F := MethodOf(A[0], ySplit);
  if F <> UndefinedValue then
    Exit(Call(F, A[0], A.Receiver, A[1]));
  S := ToString(A.Receiver);
  Limit := kMaxUInt32;
  if A[1] <> UndefinedValue then
    Limit := ToUInt32(A[1]);
  Separator := ToString(A[0]);
  Result := NewArray([]);
  if Limit = 0 then
    Exit;
  { without a separator all is one part }
  if A[0] = UndefinedValue then
  begin
    ArrayPush(Result, S);
    Exit;
  end;
  { between all characters, and also between two halves of one }
  if StringLength(Separator) = 0 then
  begin
    for I := 0 to StringLength(S) - 1 do
    begin
      if LongWord(I) >= Limit then
        Break;
      ArrayPush(Result, StringFromCharCode(CharCodeAt(S, I)));
    end;
    Exit;
  end;
  { the parts between two separators }
  Start := 0;
  Count := 0;
  repeat
    { look for the next separator }
    Position := FindString(Chars(S), Chars(Separator), Start);
    if Position < 0 then
      Break;
    ArrayPush(Result, SubString(S, Start, Position));
    Inc(Count);
    { enough of them }
    if Count = Limit then
      Exit;
    Start := Position + StringLength(Separator);
  until False;
  { the part behind the last one, which may be empty }
  ArrayPush(Result, SubString(S, Start, StringLength(S)));
end;

{ the next place, where two halves count as one character if IsUnicode }
function AdvanceStringIndex(Text: TTagged; Index: Double; IsUnicode: Boolean): Double;
begin
  Result := Index + 1;
  if IsUnicode and (Index < StringLength(Text)) and (CodePointAt(Chars(Text), Trunc(Index)) > $FFFF) then
    Result := Index + 2;
end;

{ --- for old pages --- }

{ Attribute may be nil }
function Html(const A: TArguments; Method, Tag, Attribute: PAnsiChar): TTagged;
var
  S, Value: TTagged;
  B: TStringBuilder;
  C: TChars;
  I: LongInt;
begin
  S := ThisToString(A.Receiver, Method);
  B.Init;
  B.AddChar(Ord('<'));
  B.AddAscii(Tag);
  { with a value that comes as an argument }
  if Attribute <> nil then
  begin
    Value := ToString(A[0]);
    B.AddChar(32);
    B.AddAscii(Attribute);
    B.AddAscii('="');
    C := Chars(Value);
    for I := 0 to C.Length - 1 do
      { it would end the attribute }
      if CharAt(C, I) = Ord('"') then
        B.AddAscii('&quot;')
      else
        B.AddChar(CharAt(C, I));
    B.AddChar(Ord('"'));
  end;
  B.AddChar(Ord('>'));
  B.AddString(S);
  B.AddAscii('</');
  B.AddAscii(Tag);
  B.AddChar(Ord('>'));
  Result := B.Finish;
end;

{ text.anchor(name), and so on for all of these: <a name="..."> }
function StringAnchor(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.anchor', 'a', 'name');
end;

{ <big> }
function StringBig(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.big', 'big', nil);
end;

{ <blink> }
function StringBlink(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.blink', 'blink', nil);
end;

{ <b> }
function StringBold(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.bold', 'b', nil);
end;

{ <font color="..."> }
function StringFontcolor(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.fontcolor', 'font', 'color');
end;

{ <font size="..."> }
function StringFontsize(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.fontsize', 'font', 'size');
end;

{ <tt> }
function StringFixed(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.fixed', 'tt', nil);
end;

{ <i> }
function StringItalics(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.italics', 'i', nil);
end;

{ <a href="..."> }
function StringLink(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.link', 'a', 'href');
end;

{ <small> }
function StringSmall(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.small', 'small', nil);
end;

{ <strike> }
function StringStrike(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.strike', 'strike', nil);
end;

{ <sub> }
function StringSub(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.sub', 'sub', nil);
end;

{ <sup> }
function StringSup(const A: TArguments): TTagged;
begin
  Result := Html(A, 'String.prototype.sup', 'sup', nil);
end;

{ --- the value itself, and iterators --- }

{ the text itself, or out of its object }
function ThisString(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  Result := Unwrap(A.Receiver);
  if not IsString(Result) then
    ThrowTypeError(TMessageTemplate.kNotGeneric, InternalizeAscii(Method), InternalizeAscii('String'));
end;

{ text.toString() }
function StringToString(const A: TArguments): TTagged;
begin
  Result := ThisString(A, 'String.prototype.toString');
end;

{ text.valueOf() }
function StringValueOf(const A: TArguments): TTagged;
begin
  Result := ThisString(A, 'String.prototype.valueOf');
end;

{ its fields are the string and where it is }
function StringIterator(const A: TArguments): TTagged;
var
  S: TTagged;
begin
  S := ThisToString(A.Receiver, 'String.prototype[Symbol.iterator]');
  Result := NewJSObjectFromMap(Native(TNativeSlot.sStringIteratorMap));
  JSObject(Result).Fields[0] := S;
  JSObject(Result).Fields[1] := Smi(0);
end;

{ next() of that iterator }
function StringIteratorNext(const A: TArguments): TTagged;
var
  O: PJSObject;
  Index: LongInt;
  Code: LongWord;
begin
  if not HasType(A.Receiver, TInstanceType.JS_STRING_ITERATOR) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, InternalizeAscii('String Iterator.prototype.next'),
      A.Receiver);
  O := JSObject(A.Receiver);
  Index := SmiValue(O.Fields[1]);
  { at the end }
  if Index >= StringLength(O.Fields[0]) then
    Exit(NewIteratorResult(UndefinedValue, True));
  { both halves of a character come together }
  Code := CodePointAt(Chars(O.Fields[0]), Index);
  O.Fields[1] := Smi(Index + 1 + Ord(Code > $FFFF));
  Result := NewIteratorResult(StringFromCodePoint(Code), False);
end;

procedure InstallString;
var
  F, P: TTagged;

  { length is no field but is asked for each time }
  function WithLength(Map: TTagged): TTagged;
  begin
    Result := MapWithProperty(Map, Str[sLength], True, kDontEnum or kDontDelete or kReadOnly,
      NewNativeInfo(Str[sLength], Ord(TNativeProperty.kStringLength)));
  end;

begin
  { the prototype is an object with an empty text in it }
  P := NewJSObjectFromMap(WithLength(NewMap(TInstanceType.JS_PRIMITIVE_WRAPPER, SizeOf(TJSPrimitiveWrapper), 4,
    Native(TNativeSlot.sObjectPrototype))));
  PJSPrimitiveWrapper(At(P)).Value := EmptyString;
  SetNative(TNativeSlot.sStringPrototype, P);
  F := InstallConstructor(Global, 'String', StringConstructor, 1, P, TInstanceType.JS_PRIMITIVE_WRAPPER,
    SizeOf(TJSPrimitiveWrapper));
  { each object of a string gets the same length }
  JSFunction(F).PrototypeOrInitialMap := WithLength(InitialMap(F));
  SetNative(TNativeSlot.sStringFunction, F);
  { functions of String itself }
  InstallFunction(F, 'fromCharCode', StringFromCharCode_, 1);
  InstallFunction(F, 'fromCodePoint', StringFromCodePoint_, 1);
  InstallFunction(F, 'raw', StringRaw, 1);

  { methods of texts, in V8's order of the names }
  InstallFunction(P, 'anchor', StringAnchor, 1);
  InstallFunction(P, 'at', StringAt, 1);
  InstallFunction(P, 'big', StringBig, 0);
  InstallFunction(P, 'blink', StringBlink, 0);
  InstallFunction(P, 'bold', StringBold, 0);
  InstallFunction(P, 'charAt', StringCharAt, 1);
  InstallFunction(P, 'charCodeAt', StringCharCodeAt, 1);
  InstallFunction(P, 'codePointAt', StringCodePointAt, 1);
  InstallFunction(P, 'concat', StringConcat, 1);
  InstallFunction(P, 'endsWith', StringEndsWith, 1);
  InstallFunction(P, 'fontcolor', StringFontcolor, 1);
  InstallFunction(P, 'fontsize', StringFontsize, 1);
  InstallFunction(P, 'fixed', StringFixed, 0);
  InstallFunction(P, 'includes', StringIncludes, 1);
  { stack traces show the method with String in front }
  SetNameInStacks(InstallFunction(P, 'indexOf', StringIndexOf, 1), 'String.indexOf');
  InstallFunction(P, 'isWellFormed', StringIsWellFormed, 0);
  InstallFunction(P, 'italics', StringItalics, 0);
  InstallFunction(P, 'lastIndexOf', StringLastIndexOf, 1);
  InstallFunction(P, 'link', StringLink, 1);
  InstallFunction(P, 'localeCompare', StringLocaleCompare, 1);
  InstallFunction(P, 'match', StringMatch, 1);
  InstallFunction(P, 'matchAll', StringMatchAll, 1);
  InstallFunction(P, 'normalize', StringNormalize, 0);
  InstallFunction(P, 'padEnd', StringPadEnd, 1);
  InstallFunction(P, 'padStart', StringPadStart, 1);
  InstallFunction(P, 'repeat', StringRepeat, 1);
  InstallFunction(P, 'replace', StringReplace, 2);
  InstallFunction(P, 'replaceAll', StringReplaceAll, 2);
  InstallFunction(P, 'search', StringSearch, 1);
  InstallFunction(P, 'slice', StringSlice, 2);
  InstallFunction(P, 'small', StringSmall, 0);
  InstallFunction(P, 'split', StringSplit, 2);
  InstallFunction(P, 'strike', StringStrike, 0);
  InstallFunction(P, 'sub', StringSub, 0);
  InstallFunction(P, 'substr', StringSubstr, 2);
  InstallFunction(P, 'substring', StringSubstring, 2);
  InstallFunction(P, 'sup', StringSup, 0);
  InstallFunction(P, 'startsWith', StringStartsWith, 1);
  InstallFunction(P, 'toString', StringToString, 0);
  InstallFunction(P, 'toWellFormed', StringToWellFormed, 0);
  InstallFunction(P, 'trim', StringTrim, 0);
  F := InstallFunction(P, 'trimStart', StringTrimStart, 0);
  { the same function under its old name }
  InstallValue(P, 'trimLeft', F);
  F := InstallFunction(P, 'trimEnd', StringTrimEnd, 0);
  InstallValue(P, 'trimRight', F);
  SetNameInStacks(InstallFunction(P, 'toLocaleLowerCase', StringToLocaleLowerCase, 0), 'String.toLocaleLowerCase');
  InstallFunction(P, 'toLocaleUpperCase', StringToLocaleUpperCase, 0);
  SetNameInStacks(InstallFunction(P, 'toLowerCase', StringToLowerCase, 0), 'String.toLowerCase');
  InstallFunction(P, 'toUpperCase', StringToUpperCase, 0);
  InstallFunction(P, 'valueOf', StringValueOf, 0);
  { what for of uses }
  InstallFunction(P, Sym[yIterator], '[Symbol.iterator]', StringIterator, 0);

  { the iterator of a text }
  P := NewObjectWithPrototype(Native(TNativeSlot.sIteratorPrototype));
  MakePrototypeMap(P);
  SetNative(TNativeSlot.sStringIteratorPrototype, P);
  SetNative(TNativeSlot.sStringIteratorMap, NewMap(TInstanceType.JS_STRING_ITERATOR, kJSObjectHeaderSize +
    2 * kTaggedSize, 0, P));
  SetNative(TNativeSlot.sStringIteratorNext, InstallFunction(P, 'next', StringIteratorNext, 0));
  InstallToStringTag(P, 'String Iterator');
end;

end.
