{ v8.builtins_regexp - RegExp and its prototype. After Chromium 150's v8/src/builtins/builtins-regexp.cc,
  builtins-regexp-gen.cc, regexp.tq, regexp-*.tq and v8/src/runtime/runtime-regexp.cc. Copyright 2017 the V8 project
  authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.builtins_regexp;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

procedure InstallRegExp;

implementation

uses
  v8.builtins, v8.builtins_string, v8.char_predicates, v8.contexts, v8.dictionary, v8.execution, v8.install,
  v8.isolate, v8.iterator, v8.js_objects, v8.map, v8.message_template, v8.object_, v8.objects, v8.regexp,
  v8.regexp_flags, v8.roots, v8.runtime_literals, v8.string_;

const
  kMaxUInt32 = 4294967295;
  { arguments of a function that replace calls }
  kMaxArguments = 65534;

{ a real one, not only something that looks like it }
function IsJSRegExp(V: TTagged): Boolean; inline;
begin
  Result := HasType(V, TInstanceType.JS_REG_EXP);
end;

{ most methods work with any object that has exec and flags }
procedure CheckObject(V: TTagged; Method: PAnsiChar);
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), V);
end;

{ some need a real one }
procedure CheckRegExp(V: TTagged; Method: PAnsiChar);
begin
  if not IsJSRegExp(V) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString(Method), V);
end;

{ is this flag among the letters? }
function HasLetter(Flags: TTagged; C: AnsiChar): Boolean;
begin
  Result := FindString(Chars(Flags), Chars(StringFromCharCode(Ord(C))), 0) >= 0;
end;

{ --- making them --- }

function RegExpConstructor(const A: TArguments): TTagged;
var
  Pattern, Flags, NewTarget: TTagged;
  IsRegExp_: Boolean;
begin
  Pattern := A[0];
  Flags := A[1];
  { RegExp(pattern, flags), with or without new }
  NewTarget := A.NewTarget;
  IsRegExp_ := IsRegExp(Pattern);
  if not A.IsConstructCall then
  begin
    NewTarget := A.Callee;
    { called without new it may give back what it got }
    if IsRegExp_ and (Flags = UndefinedValue) and (GetProperty(Pattern, Str[sConstructor]) = NewTarget) then
      Exit(Pattern);
  end;
  if IsJSRegExp(Pattern) then
  begin
    if Flags = UndefinedValue then
      Flags := RegExpFlagsToString(RegExpFlags(Pattern));
    { the source without the slashes, and not what a getter says }
    Pattern := RegExpData(Pattern).Source;
  end
  { something that only says that it is one }
  else if IsRegExp_ then
  begin
    { the flags of the old one, unless there are new ones }
    if Flags = UndefinedValue then
    begin
      Result := GetProperty(Pattern, Str[sSource]);
      Flags := GetProperty(Pattern, Str[sFlags]);
      Pattern := Result;
    end
    else
      { the pattern only }
      Pattern := GetProperty(Pattern, Str[sSource]);
  end;
  Result := NewObjectFromConstructor(A.Callee, NewTarget);
  { the place where the next search begins. It is set below }
  PJSRegExp(At(Result)).LastIndex := UndefinedValue;
  if Pattern = UndefinedValue then
    Pattern := EmptyString
  else
    Pattern := ToString(Pattern);
  if Flags = UndefinedValue then
    Flags := EmptyString
  else
    Flags := ToString(Flags);
  InitializeRegExp(Result, Pattern, Flags);
end;

{ an old way to give an expression another pattern }
function RegExpCompile(const A: TArguments): TTagged;
var
  Pattern, Flags: TTagged;
begin
  CheckRegExp(A.Receiver, 'RegExp.prototype.compile');
  Pattern := A[0];
  Flags := A[1];
  if IsJSRegExp(Pattern) then
  begin
    { it has some of its own already }
    if Flags <> UndefinedValue then
      ThrowTypeError(TMessageTemplate.kRegExpFlags);
    { RegExp(old) is a copy }
    Flags := RegExpFlagsToString(RegExpFlags(Pattern));
    Pattern := RegExpData(Pattern).Source;
  end;
  { without a pattern it finds the empty text everywhere }
  if Pattern = UndefinedValue then
    Pattern := EmptyString
  else
    Pattern := ToString(Pattern);
  if Flags = UndefinedValue then
    Flags := EmptyString
  else
    Flags := ToString(Flags);
  { only now is the pattern read, and can turn out to be wrong }
  InitializeRegExp(A.Receiver, Pattern, Flags);
  Result := A.Receiver;
end;

{ a pattern between slashes in the source }
function MakeLiteral(Pattern: TTagged; Flags: LongInt): TTagged;
begin
  Result := NewRegExp(Pattern, RegExpFlagsFromInt(Flags));
end;

{ RegExp.escape(text): the text as a pattern that finds just this text }
function RegExpEscape(const A: TArguments): TTagged;
var
  C: TChars;
  I: LongInt;
  U, P: LongWord;
  B: TStringBuilder;

  { two digits, or four }
  procedure AddHex(Value: LongWord);
  const
    kDigits: array[0..15] of AnsiChar = '0123456789abcdef';
  begin
    if Value > $FF then
    begin
      B.AddAscii('\u');
      B.AddChar(Ord(kDigits[Value shr 12 and 15]));
      B.AddChar(Ord(kDigits[Value shr 8 and 15]));
    end
    else
      B.AddAscii('\x');
    B.AddChar(Ord(kDigits[Value shr 4 and 15]));
    B.AddChar(Ord(kDigits[Value and 15]));
  end;

begin
  if not IsString(A[0]) then
    ThrowTypeError(TMessageTemplate.kArgumentIsNonString, Str[sInput]);
  C := Chars(A[0]);
  if C.Length = 0 then
    Exit(EmptyString);
  B.Init(C.Length + 8);
  { where in the text it is }
  I := 0;
  U := CharAt(C, 0);
  { it might belong to something that is before it }
  if (U < 128) and (AnsiChar(U) in ['0'..'9', 'a'..'z', 'A'..'Z']) then
  begin
    AddHex(U);
    I := 1;
  end;
  while I < C.Length do
  begin
    U := CharAt(C, I);
    P := CodePointAt(C, I);
    Inc(I);
    { two halves that make one character need nothing }
    if P > $FFFF then
    begin
      Inc(I);
      B.AddCodePoint(P);
      Continue;
    end;
    { signs that mean something in a pattern get a backslash }
    case U of
      Ord('^'), Ord('$'), Ord('\'), Ord('.'), Ord('*'), Ord('+'), Ord('?'), Ord('('), Ord(')'), Ord('['), Ord(']'),
        Ord('{'), Ord('}'), Ord('|'), Ord('/'):
        begin
          B.AddChar(Ord('\'));
          B.AddChar(U);
        end;
      { a few of the control characters have letters of their own }
      9:
        B.AddAscii('\t');
      10:
        B.AddAscii('\n');
      11:
        B.AddAscii('\v');
      12:
        B.AddAscii('\f');
      13:
        B.AddAscii('\r');
      { these mean nothing by themselves, but they might in new versions of the flag v }
      Ord(','), Ord('-'), Ord('='), Ord('<'), Ord('>'), Ord('#'), Ord('&'), Ord('!'), Ord('%'), Ord(':'), Ord(';'),
        Ord('@'), Ord('~'), Ord(''''), Ord('`'), Ord('"'), Ord(' '):
        AddHex(U);
    else
      { half a character, or a space }
      if (U and $F800 = $D800) or IsWhiteSpaceOrLineTerminator(U) then
        AddHex(U)
      else
        B.AddChar(U);
    end;
  end;
  Result := B.Finish;
end;

{ --- properties of the prototype --- }

function FlagGetter(const A: TArguments; Flag: TRegExpFlag; Method: PAnsiChar): TTagged;
begin
  if IsJSRegExp(A.Receiver) then
    Exit(ToBoolean_(Flag in RegExpFlags(A.Receiver)));
  { the prototype is asked too when somebody looks at it, and that is no error }
  if A.Receiver <> Native(TNativeSlot.sRegExpPrototype) then
    ThrowTypeError(TMessageTemplate.kRegExpNonRegExp, AsciiString(Method));
  Result := UndefinedValue;
end;

{ one getter for each flag. regexp.global: true if it was made with g }
function GetGlobal(const A: TArguments): TTagged;
begin
  Result := FlagGetter(A, TRegExpFlag.kGlobal, 'RegExp.prototype.global');
end;

{ regexp.ignoreCase: the flag i, for which A and a are the same }
function GetIgnoreCase(const A: TArguments): TTagged;
begin
  Result := FlagGetter(A, TRegExpFlag.kIgnoreCase, 'RegExp.prototype.ignoreCase');
end;

{ regexp.multiline: the flag m, for which ^ and $ also mean the ends of lines }
function GetMultiline(const A: TArguments): TTagged;
begin
  Result := FlagGetter(A, TRegExpFlag.kMultiline, 'RegExp.prototype.multiline');
end;

{ regexp.hasIndices: the flag d, for which a match also says where its groups are }
function GetHasIndices(const A: TArguments): TTagged;
begin
  Result := FlagGetter(A, TRegExpFlag.kHasIndices, 'RegExp.prototype.hasIndices');
end;

{ regexp.dotAll: the flag s, for which the point also stands for the end of a line }
function GetDotAll(const A: TArguments): TTagged;
begin
  Result := FlagGetter(A, TRegExpFlag.kDotAll, 'RegExp.prototype.dotAll');
end;

{ regexp.sticky: the flag y, for which a match must begin right at lastIndex }
function GetSticky(const A: TArguments): TTagged;
begin
  Result := FlagGetter(A, TRegExpFlag.kSticky, 'RegExp.prototype.sticky');
end;

{ regexp.unicode: the flag u, for which two halves are one character }
function GetUnicode(const A: TArguments): TTagged;
begin
  Result := FlagGetter(A, TRegExpFlag.kUnicode, 'RegExp.prototype.unicode');
end;

{ regexp.unicodeSets: the flag v, which is u with sets of characters }
function GetUnicodeSets(const A: TArguments): TTagged;
begin
  Result := FlagGetter(A, TRegExpFlag.kUnicodeSets, 'RegExp.prototype.unicodeSets');
end;

{ regexp.source: the pattern as it was written }
function GetSource(const A: TArguments): TTagged;
begin
  if IsJSRegExp(A.Receiver) then
    Exit(PJSRegExp(At(A.Receiver)).Source);
  if A.Receiver <> Native(TNativeSlot.sRegExpPrototype) then
    ThrowTypeError(TMessageTemplate.kRegExpNonRegExp, AsciiString('RegExp.prototype.source'));
  { an empty pattern, written so that it is not a comment }
  Result := AsciiString('(?:)');
end;

function GetFlags(const A: TArguments): TTagged;
const
  kNames: array[0..7] of TRootString = (sHasIndices, sGlobal, sIgnoreCase, sMultiline, sDotAll, sUnicode, sUnicodeSets,
    sSticky);
  { sticky is asked before unicodeSets }
  kOrder: array[0..7] of Byte = (0, 1, 2, 3, 4, 5, 7, 6);
  kLetters: array[0..7] of AnsiChar = 'dgimsuvy';
var
  I: LongInt;
  Found: array[0..7] of Boolean;
  B: TStringBuilder;
begin
  if not IsReceiver(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kRegExpNonObject, AsciiString('RegExp.prototype.flags'),
      A.Receiver);
  { nobody can see how it was found out }
  if IsJSRegExp(A.Receiver) and IsUntouchedRegExp(A.Receiver) then
    Exit(RegExpFlagsToString(RegExpFlags(A.Receiver)));
  for I in kOrder do
    Found[I] := ToBoolean(GetProperty(A.Receiver, Str[kNames[I]]));
  B.Init(8);
  for I := 0 to 7 do
    if Found[I] then
      B.AddChar(Ord(kLetters[I]));
  Result := B.Finish;
end;

{ --- methods --- }

{ regexp.toString(): the pattern between slashes, and then the flags }
function RegExpToString(const A: TArguments): TTagged;
var
  B: TStringBuilder;
  V: TTagged;
begin
  CheckObject(A.Receiver, 'RegExp.prototype.toString');
  B.Init;
  B.AddChar(Ord('/'));
  { both are read as properties, so a script may put others in their place }
  V := ToString(GetProperty(A.Receiver, Str[sSource]));
  B.AddString(V);
  B.AddChar(Ord('/'));
  V := ToString(GetProperty(A.Receiver, Str[sFlags]));
  B.AddString(V);
  Result := B.Finish;
end;

{ regexp.exec(text): the first match from lastIndex on, or null }
function RegExpExec(const A: TArguments): TTagged;
var
  S: TTagged;
begin
  CheckRegExp(A.Receiver, 'RegExp.prototype.exec');
  S := ToString(A[0]);
  Result := ExecuteRegExp(A.Receiver, S);
end;

{ exec without making an object. R is untouched }
function FastMatch(R, S: TTagged): Boolean;
var
  Start: LongInt;
  Flags: TRegExpFlags;
begin
  Flags := RegExpFlags(R);
  { these begin at 0 and leave lastIndex alone }
  if Flags * [TRegExpFlag.kGlobal, TRegExpFlag.kSticky] = [] then
  begin
    Result := MatchOnce(R, S, 0);
    if Result then
      RememberMatch(R, S);
    Exit;
  end;
  { with g or y it goes on where the last match ended }
  Start := SmiValue(PJSRegExp(At(R)).LastIndex);
  Result := MatchOnce(R, S, Start);
  if Result then
  begin
    RememberMatch(R, S);
    PJSRegExp(At(R)).LastIndex := Smi(Registers[1]);
  end
  else
    PJSRegExp(At(R)).LastIndex := Smi(0);
end;

{ regexp.test(text): true if it is found }
function RegExpTest(const A: TArguments): TTagged;
var
  S: TTagged;
begin
  CheckObject(A.Receiver, 'RegExp.prototype.test');
  S := ToString(A[0]);
  if IsJSRegExp(A.Receiver) and IsUntouchedRegExp(A.Receiver) then
    Exit(ToBoolean_(FastMatch(A.Receiver, S)));
  { the script has its own exec }
  Result := ToBoolean_(CallExec(A.Receiver, S) <> NullValue);
end;

{ after a match of nothing the next one must be elsewhere }
procedure AdvanceLastIndex(R, S: TTagged; IsUnicode: Boolean);
var
  Index: Double;
begin
  Index := ToLength(GetProperty(R, Str[sLastIndex]));
  PutProperty(R, Str[sLastIndex], NewNumber(AdvanceStringIndex(S, Index, IsUnicode)));
end;

{ true for u and v }
function IsUnicodeRegExp(R: TTagged): Boolean;
begin
  Result := RegExpFlags(R) * [TRegExpFlag.kUnicode, TRegExpFlag.kUnicodeSets] <> [];
end;

{ regexp[Symbol.match](text): all matches as a list with g, or else the same as exec }
function RegExpMatch(const A: TArguments): TTagged;
var
  R, S, Flags, Match, Found: TTagged;
  IsUnicode, HasAny: Boolean;
  { where the next search begins }
  Position: LongInt;
begin
  R := A.Receiver;
  CheckObject(R, 'RegExp.prototype.@@match');
  S := ToString(A[0]);
  { the short way, where no step can be seen from outside }
  if IsJSRegExp(R) and IsUntouchedRegExp(R) then
  begin
    if not (TRegExpFlag.kGlobal in RegExpFlags(R)) then
      Exit(ExecuteRegExp(R, S));
    { nothing in here calls a function }
    PJSRegExp(At(R)).LastIndex := Smi(0);
    IsUnicode := IsUnicodeRegExp(R);
    Position := 0;
    Result := NullValue;
    { the list is made only for the first match }
    HasAny := False;
    while (Position <= StringLength(S)) and MatchOnce(R, S, Position) do
    begin
      if not HasAny then
        Result := NewArray([]);
      HasAny := True;
      RememberMatch(R, S);
      Position := Registers[1];
      { a match of nothing would be found here again and again }
      if Registers[1] = Registers[0] then
        Position := Trunc(AdvanceStringIndex(S, Position, IsUnicode));
      ArrayPush(Result, SubString(S, Registers[0], Registers[1]));
    end;
    Exit;
  end;
  Flags := ToString(GetProperty(R, Str[sFlags]));
  if not HasLetter(Flags, 'g') then
    Exit(CallExec(R, S));
  { with these a step goes over both halves of a character }
  IsUnicode := HasLetter(Flags, 'u') or HasLetter(Flags, 'v');
  PutProperty(R, Str[sLastIndex], Smi(0));
  Result := NewArray([]);
  { as long as exec finds something }
  repeat
    Found := CallExec(R, S);
    if Found = NullValue then
      Break;
    Match := ToString(GetElement(Found, 0));
    ArrayPush(Result, Match);
    if StringLength(Match) = 0 then
      AdvanceLastIndex(R, S, IsUnicode);
  until False;
  { null and not an empty list }
  if ArrayLength(Result) = 0 then
    Result := NullValue;
end;

{ regexp[Symbol.search](text): where the first match begins, or -1 }
function RegExpSearch(const A: TArguments): TTagged;
var
  R, S, Before: TTagged;
begin
  R := A.Receiver;
  CheckObject(R, 'RegExp.prototype.@@search');
  S := ToString(A[0]);
  if IsJSRegExp(R) and IsUntouchedRegExp(R) then
  begin
    if not MatchOnce(R, S, 0) then
      Exit(Smi(-1));
    RememberMatch(R, S);
    Exit(Smi(Registers[0]));
  end;
  { search always begins at 0 and puts back what was there }
  Before := GetProperty(R, Str[sLastIndex]);
  if not SameValue(Before, Smi(0)) then
    PutProperty(R, Str[sLastIndex], Smi(0));
  Result := CallExec(R, S);
  if not SameValue(GetProperty(R, Str[sLastIndex]), Before) then
    PutProperty(R, Str[sLastIndex], Before);
  if Result = NullValue then
    Exit(Smi(-1));
  Result := GetProperty(Result, Str[sIndex]);
end;

{ regexp[Symbol.split](text, limit): the parts of the text between the matches }
function RegExpSplit(const A: TArguments): TTagged;
var
  R, S, Flags, Splitter, Constructor_, Found, List: TTagged;
  Limit: LongWord;
  Start, Position, Stop, Size, I: LongInt;
  Last, Count: Double;
  IsUnicode: Boolean;

  { True if there are enough }
  function Add(V: TTagged): Boolean;
  begin
    ArrayPush(List, V);
    Result := ArrayLength(List) >= Limit;
  end;

begin
  R := A.Receiver;
  CheckObject(R, 'RegExp.prototype.@@split');
  S := ToString(A[0]);
  Size := StringLength(S);
  Limit := kMaxUInt32;
  { split on a common regular expression }
  if IsJSRegExp(R) and IsUntouchedRegExp(R) and IsSpeciesUntouched and not (TRegExpFlag.kSticky in RegExpFlags(R))
    and ((A[1] = UndefinedValue) or IsSmi(A[1]) and (SmiValue(A[1]) >= 0)) then
  begin
    { a search is faster than trying each place, and finds the same }
    if A[1] <> UndefinedValue then
      Limit := SmiValue(A[1]);
    List := NewArray([]);
    { the list is the answer already now, as the limit can be reached at any time }
    Result := List;
    if Limit = 0 then
      Exit;
    { an empty text gives itself, or nothing at all if the expression matches it }
    if Size = 0 then
    begin
      if not MatchOnce(R, S, 0) then
        Add(S)
      else
        RememberMatch(R, S);
      Exit;
    end;
    IsUnicode := IsUnicodeRegExp(R);
    { Start is where the part begins, and Position where the next search does }
    Start := 0;
    Position := 0;
    while Position < Size do
    begin
      if not MatchOnce(R, S, Position) then
        Break;
      { nothing at the end counts }
      if Registers[0] >= Size then
        Break;
      RememberMatch(R, S);
      Stop := Registers[1];
      { nothing between two characters. Only then is it cut there }
      if (Stop = Registers[0]) and (Stop = Start) then
      begin
        Position := Trunc(AdvanceStringIndex(S, Position, IsUnicode));
        Continue;
      end;
      if Add(SubString(S, Start, Registers[0])) then
        Exit;
      { the groups come into the list as well }
      for I := 1 to SmiValue(RegExpData(R).CaptureCount) do
      begin
        Found := UndefinedValue;
        if Registers[2 * I] >= 0 then
          Found := SubString(S, Registers[2 * I], Registers[2 * I + 1]);
        if Add(Found) then
          Exit;
      end;
      Start := Stop;
      Position := Stop;
    end;
    { what is behind the last match }
    Add(SubString(S, Start, Size));
    Exit;
  end;

  { the long way: a copy that only matches exactly where it is asked to }
  Constructor_ := SpeciesConstructor(R, Native(TNativeSlot.sRegExpFunction));
  Flags := ToString(GetProperty(R, Str[sFlags]));
  IsUnicode := HasLetter(Flags, 'u') or HasLetter(Flags, 'v');
  { y is the flag for that }
  if not HasLetter(Flags, 'y') then
    Flags := Concat(Flags, StringFromCharCode(Ord('y')));
  Splitter := Construct(Constructor_, [R, Flags]);
  if A[1] <> UndefinedValue then
    Limit := ToUInt32(A[1]);
  List := NewArray([]);
  Result := List;
  if Limit = 0 then
    Exit;
  { an empty text gives one part or none }
  if Size = 0 then
  begin
    if CallExec(Splitter, S) = NullValue then
      Add(S);
    Exit;
  end;
  { the slow way: exec is asked at each place, as the script may have its own }
  Start := 0;
  Position := 0;
  while Position < Size do
  begin
    PutProperty(Splitter, Str[sLastIndex], Smi(Position));
    Found := CallExec(Splitter, S);
    { null: nothing begins here }
    if Found <> NullValue then
    begin
      Last := ToLength(GetProperty(Splitter, Str[sLastIndex]));
      Stop := Size;
      { lastIndex can be anything if the script made exec }
      if Last < Size then
        Stop := Trunc(Last);
      { a match of nothing right behind the last part does not count }
      if Stop <> Start then
      begin
        if Add(SubString(S, Start, Position)) then
          Exit;
        Start := Stop;
        Count := LengthOfArrayLike(Found);
        I := 1;
        { the groups, without the match itself }
        while I < Count do
        begin
          if Add(GetElement(Found, I)) then
            Exit;
          Inc(I);
        end;
        Position := Start;
        Continue;
      end;
    end;
    Position := Trunc(AdvanceStringIndex(S, Position, IsUnicode));
  end;
  { the rest }
  Add(SubString(S, Start, Size));
end;

{ --- replacing --- }

{ calls F with a match, its groups, where it is, the string, and the named groups if there are any }
function CallReplacer(F, Captures, S, Groups: TTagged; Position: LongInt): TTagged;
var
  All: TTagged;
  Count: LongInt;
begin
  { three more are given beside the captures, so it must not be too many }
  Count := FixedArray(Captures).Length;
  if Count + 3 > kMaxArguments then
    ThrowRangeError(TMessageTemplate.kTooManyArguments);
  All := CopyFixedArray(Captures, Count, Count + 3);
  FixedArray(All).Items[Count] := Smi(Position);
  FixedArray(All).Items[Count + 1] := S;
  FixedArray(All).Items[Count + 2] := Groups;
  { named groups are only given if there are any }
  Result := ToString(CallFunction(F, UndefinedValue, @FixedArray(All).Items[0],
    Count + 2 + Ord(Groups <> UndefinedValue)));
end;

{ all matches are found before the function is called for the first one }
function ReplaceAllWithFunction(R, S, F: TTagged): TTagged;
var
  Found, Captures, Groups: TTagged;
  B: TStringBuilder;
  Count, Total, Position, Stop, I: LongInt;
  IsUnicode: Boolean;
begin
  { step one: go through the text and keep each match }
  IsUnicode := IsUnicodeRegExp(R);
  { the whole match counts as one of the groups }
  Count := SmiValue(RegExpData(R).CaptureCount) + 1;
  Found := EmptyFixedArray;
  Total := 0;
  Position := 0;
  { so the function cannot change what is found }
  while (Position <= StringLength(S)) and MatchOnce(R, S, Position) do
  begin
    Groups := UndefinedValue;
    { the names are the properties of an object, which has to be made for that }
    if RegExpData(R).Names <> 0 then
      Groups := GetProperty(NewMatchResult(R, S), Str[sGroups]);
    Captures := NewFixedArray(Count);
    for I := 0 to Count - 1 do
      if Registers[2 * I] >= 0 then
        FixedArray(Captures).Items[I] := SubString(S, Registers[2 * I], Registers[2 * I + 1]);
    { three places for each: the captures, the named groups, and where it is }
    if Total + 3 > FixedArray(Found).Length then
      Found := CopyFixedArray(Found, Total, Total * 2 + 24);
    FixedArray(Found).Items[Total] := Captures;
    FixedArray(Found).Items[Total + 1] := Groups;
    FixedArray(Found).Items[Total + 2] := Smi(Registers[0]);
    Inc(Total, 3);
    RememberMatch(R, S);
    { the next search goes on behind this one }
    Position := Registers[1];
    if Registers[0] = Position then
      Position := Trunc(AdvanceStringIndex(S, Position, IsUnicode));
  end;
  { nothing found, so the text stays the same }
  if Total = 0 then
    Exit(S);
  B.Init(StringLength(S) + 16);
  Stop := 0;
  I := 0;
  while I < Total do
  begin
    Captures := FixedArray(Found).Items[I];
    Position := SmiValue(FixedArray(Found).Items[I + 2]);
    { what is between the last match and this one }
    B.AddPart(S, Stop, Position);
    Stop := Position + StringLength(FixedArray(Captures).Items[0]);
    B.AddString(CallReplacer(F, Captures, S, FixedArray(Found).Items[I + 1], Position));
    Inc(I, 3);
  end;
  B.AddPart(S, Stop, StringLength(S));
  Result := B.Finish;
end;

{ R is untouched. Replacement is a string or a function }
function FastReplace(R, S, Replacement: TTagged): TTagged;
var
  IsGlobal, IsFunction, IsUnicode, HasSpecial, NeedsObject: Boolean;
  B: TStringBuilder;
  Position, Stop, First, Last, I, Count: LongInt;
  Captures, Groups, Value: TTagged;
begin
  IsFunction := IsCallable(Replacement);
  IsGlobal := TRegExpFlag.kGlobal in RegExpFlags(R);
  IsUnicode := IsUnicodeRegExp(R);
  { without a $ in it the text goes in as it is }
  HasSpecial := not IsFunction and HasLetter(Replacement, '$');
  Count := SmiValue(RegExpData(R).CaptureCount) + 1;
  NeedsObject := RegExpData(R).Names <> 0;
  if IsGlobal then
    PJSRegExp(At(R)).LastIndex := Smi(0);
  if IsGlobal and IsFunction then
    Exit(ReplaceAllWithFunction(R, S, Replacement));
  { only a sticky one goes by lastIndex }
  Position := 0;
  Stop := 0;
  if not IsGlobal and (TRegExpFlag.kSticky in RegExpFlags(R)) then
    Position := SmiValue(PJSRegExp(At(R)).LastIndex);
  if not MatchOnce(R, S, Position) then
  begin
    { lastIndex goes back to 0 when nothing is found }
    if TRegExpFlag.kSticky in RegExpFlags(R) then
      PJSRegExp(At(R)).LastIndex := Smi(0);
    Exit(S);
  end;
  if not IsGlobal and (TRegExpFlag.kSticky in RegExpFlags(R)) then
    PJSRegExp(At(R)).LastIndex := Smi(Registers[1]);
  { the result is put together from left to right }
  B.Init(StringLength(S) + 16);
  repeat
    First := Registers[0];
    Last := Registers[1];
    { the text between the last match and this one }
    B.AddPart(S, Stop, First);
    RememberMatch(R, S);
    { the common case }
    if not IsFunction and not HasSpecial then
      B.AddString(Replacement)
    else
    begin
      Groups := UndefinedValue;
      if NeedsObject then
        Groups := GetProperty(NewMatchResult(R, S), Str[sGroups]);
      { a list of the match and all groups, as copies of their text }
      Captures := NewFixedArray(Count);
      for I := 0 to Count - 1 do
        if Registers[2 * I] >= 0 then
          FixedArray(Captures).Items[I] := SubString(S, Registers[2 * I], Registers[2 * I + 1]);
      if IsFunction then
      begin
        Value := CallReplacer(Replacement, Captures, S, Groups, First);
        B.AddString(Value);
      end
      else
        AddSubstitution(B, FixedArray(Captures).Items[0], S, First, Captures, Groups, Replacement);
    end;
    { the text goes on behind the match }
    Stop := Last;
    if not IsGlobal then
      Break;
    Position := Last;
    { a match of nothing: go on by one, or it would never end }
    if First = Last then
      Position := Trunc(AdvanceStringIndex(S, Position, IsUnicode));
  until (Position > StringLength(S)) or not MatchOnce(R, S, Position);
  if IsGlobal then
    PJSRegExp(At(R)).LastIndex := Smi(0);
  { the text behind the last match }
  B.AddPart(S, Stop, StringLength(S));
  Result := B.Finish;
end;

{ for String.prototype.replace: no other function is called for it then }
function ReplaceIfUntouched(R, S, Replacement: TTagged; out Answer: TTagged): Boolean;
begin
  { False: the caller has to go the long way }
  Result := IsUntouchedRegExp(R);
  if not Result then
    Exit;
  if not IsCallable(Replacement) then
    Replacement := ToString(Replacement);
  Answer := FastReplace(R, S, Replacement);
end;

{ regexp[Symbol.replace](text, replacement): the text with one match or all of them replaced }
function RegExpReplace(const A: TArguments): TTagged;
var
  R, S, Replacement, Flags, Results, Found, Match, Captures, Groups, Value: TTagged;
  IsFunction, IsGlobal, IsUnicode: Boolean;
  B: TStringBuilder;
  I, J, Count, Position, Stop: LongInt;
  Number: Double;
begin
  R := A.Receiver;
  CheckObject(R, 'RegExp.prototype.@@replace');
  S := ToString(A[0]);
  Replacement := A[1];
  IsFunction := IsCallable(Replacement);
  { the replacement becomes a text only once }
  if not IsFunction then
    Replacement := ToString(Replacement);
  { nobody changed exec or the flags, so nothing of the script can be seen }
  if IsJSRegExp(R) and IsUntouchedRegExp(R) then
    Exit(FastReplace(R, S, Replacement));
  Flags := ToString(GetProperty(R, Str[sFlags]));
  IsGlobal := HasLetter(Flags, 'g');
  IsUnicode := HasLetter(Flags, 'u') or HasLetter(Flags, 'v');
  if IsGlobal then
    PutProperty(R, Str[sLastIndex], Smi(0));
  Results := NewArray([]);
  { the long way. All are found first, and then replaced one by one }
  repeat
    { exec may be a function of the script }
    Found := CallExec(R, S);
    if Found = NullValue then
      Break;
    ArrayPush(Results, Found);
    if not IsGlobal then
      Break;
    { the match as a text, which a script can also change }
    Match := ToString(GetElement(Found, 0));
    if StringLength(Match) = 0 then
      AdvanceLastIndex(R, S, IsUnicode);
  until False;
  { step two: put the result together }
  B.Init(StringLength(S) + 16);
  Stop := 0;
  for I := 0 to LongInt(ArrayLength(Results)) - 1 do
  begin
    Found := FixedArray(JSObject(Results).Elements).Items[I];
    { the results come from exec, so each may have any length }
    Number := LengthOfArrayLike(Found);
    { so many cannot be given to a function }
    if Number > kMaxArguments then
      ThrowRangeError(TMessageTemplate.kTooManyArguments);
    Count := Trunc(Number);
    if Count < 1 then
      Count := 1;
    Captures := NewFixedArray(Count);
    Match := ToString(GetElement(Found, 0));
    FixedArray(Captures).Items[0] := Match;
    Number := ToInteger(GetProperty(Found, Str[sIndex]));
    { what a script gives may lie anywhere }
    Position := StringLength(S);
    if Number < 0 then
      Position := 0
    else if Number < Position then
      Position := Trunc(Number);
    { all groups become texts, but undefined stays }
    for J := 1 to Count - 1 do
    begin
      Value := GetElement(Found, J);
      if Value <> UndefinedValue then
        Value := ToString(Value);
      FixedArray(Captures).Items[J] := Value;
    end;
    Groups := GetProperty(Found, Str[sGroups]);
    if IsFunction then
    begin
      Value := CallReplacer(Replacement, Captures, S, Groups, Position);
      { what lies before the last one is left out }
      if Position >= Stop then
      begin
        B.AddPart(S, Stop, Position);
        B.AddString(Value);
        Stop := Position + StringLength(Match);
      end;
      Continue;
    end;
    { named groups may be a simple value, which gets an object around it }
    if Groups <> UndefinedValue then
      Groups := ToObject(Groups);
    { the same rule as above for a match that lies too far in front }
    if Position >= Stop then
    begin
      B.AddPart(S, Stop, Position);
      AddSubstitution(B, Match, S, Position, Captures, Groups, Replacement);
      Stop := Position + StringLength(Match);
    end
    else
    begin
      { it may still call functions }
      Value := B.Finish;
      AddSubstitution(B, Match, S, Position, Captures, Groups, Replacement);
      B.Init(StringLength(S) + 16);
      B.AddString(Value);
    end;
  end;
  if Stop < StringLength(S) then
    B.AddPart(S, Stop, StringLength(S));
  Result := B.Finish;
end;

{ --- matchAll --- }

{ bits of what the iterator has in Flags }
const
  kIteratorIsGlobal = 1;
  kIteratorIsUnicode = 2;
  kIteratorIsDone = 4;

{ the object that matchAll gives }
type
  PJSRegExpStringIterator = ^TJSRegExpStringIterator;
  TJSRegExpStringIterator = record
    Map, Properties, Elements: TTagged;
    RegExp, Text, Flags: TTagged;
  end;

{ regexp[Symbol.matchAll](text): an iterator for all matches }
function RegExpMatchAll(const A: TArguments): TTagged;
var
  R, S, Flags, Matcher: TTagged;
  I: PJSRegExpStringIterator;
begin
  R := A.Receiver;
  CheckObject(R, 'RegExp.prototype.@@matchAll');
  S := ToString(A[0]);
  { a copy, so that the iterator does not move lastIndex of the original }
  Matcher := SpeciesConstructor(R, Native(TNativeSlot.sRegExpFunction));
  Flags := ToString(GetProperty(R, Str[sFlags]));
  { a copy, so that the first one does not move }
  Matcher := Construct(Matcher, [R, Flags]);
  { but it begins where the first one would }
  PutProperty(Matcher, Str[sLastIndex], NewNumber(ToLength(GetProperty(R, Str[sLastIndex]))));
  { the iterator keeps the copy, the text and two of the flags }
  Result := NewJSObjectFromMap(Native(TNativeSlot.sRegExpStringIteratorMap));
  I := At(Result);
  I.RegExp := Matcher;
  I.Text := S;
  I.Flags := Smi(Ord(HasLetter(Flags, 'g')) * kIteratorIsGlobal or Ord(HasLetter(Flags, 'u') or
    HasLetter(Flags, 'v')) * kIteratorIsUnicode);
end;

{ next() of that iterator: the next match, as from exec }
function StringIteratorNext(const A: TArguments): TTagged;
var
  I: PJSRegExpStringIterator;
  Found: TTagged;
  Flags: LongInt;
begin
  { only for an iterator of this kind }
  if not HasType(A.Receiver, TInstanceType.JS_REG_EXP_STRING_ITERATOR) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver,
      AsciiString('%RegExpStringIterator%.prototype.next'), A.Receiver);
  I := At(A.Receiver);
  Flags := SmiValue(I.Flags);
  { it does not begin again after the end }
  if Flags and kIteratorIsDone <> 0 then
    Exit(NewIteratorResult(UndefinedValue, True));
  Found := CallExec(I.RegExp, I.Text);
  if Found = NullValue then
  begin
    I.Flags := Smi(Flags or kIteratorIsDone);
    Exit(NewIteratorResult(UndefinedValue, True));
  end;
  { without g there is one result }
  if Flags and kIteratorIsGlobal = 0 then
    I.Flags := Smi(Flags or kIteratorIsDone)
  else if StringLength(ToString(GetElement(Found, 0))) = 0 then
    AdvanceLastIndex(I.RegExp, I.Text, Flags and kIteratorIsUnicode <> 0);
  Result := NewIteratorResult(Found, False);
end;

{ --- the last match --- }

{ the numbers of the last match, two for each group }
function LastRegister(I: LongInt): LongInt;
begin
  Result := SmiValue(FixedArray(Native(TNativeSlot.sRegExpLastMatchInfo)).Items[3 + I]);
end;

function LastRegisterCount: LongInt;
begin
  Result := 0;
  if Native(TNativeSlot.sRegExpLastMatchInfo) <> UndefinedValue then
    Result := SmiValue(FixedArray(Native(TNativeSlot.sRegExpLastMatchInfo)).Items[2]);
end;

{ a part of the text in which it was found }
function LastPart(First, Last: LongInt): TTagged;
begin
  Result := SubString(FixedArray(Native(TNativeSlot.sRegExpLastMatchInfo)).Items[0], First, Last);
end;

{ what was in one pair of brackets }
function LastGroup(I: LongInt): TTagged;
begin
  if (2 * I >= LastRegisterCount) or (LastRegister(2 * I) < 0) then
    Exit(EmptyString);
  Result := LastPart(LastRegister(2 * I), LastRegister(2 * I + 1));
end;

{ RegExp.$1 to RegExp.$9: the groups of the last match, or an empty text }
function GetGroup1(const A: TArguments): TTagged;
begin
  Result := LastGroup(1);
end;

function GetGroup2(const A: TArguments): TTagged;
begin
  Result := LastGroup(2);
end;

function GetGroup3(const A: TArguments): TTagged;
begin
  Result := LastGroup(3);
end;

function GetGroup4(const A: TArguments): TTagged;
begin
  Result := LastGroup(4);
end;

function GetGroup5(const A: TArguments): TTagged;
begin
  Result := LastGroup(5);
end;

function GetGroup6(const A: TArguments): TTagged;
begin
  Result := LastGroup(6);
end;

function GetGroup7(const A: TArguments): TTagged;
begin
  Result := LastGroup(7);
end;

function GetGroup8(const A: TArguments): TTagged;
begin
  Result := LastGroup(8);
end;

function GetGroup9(const A: TArguments): TTagged;
begin
  Result := LastGroup(9);
end;

{ RegExp.lastMatch or RegExp['$&'] }
function GetLastMatch(const A: TArguments): TTagged;
begin
  Result := LastGroup(0);
end;

{ the last pair of brackets that there was }
function GetLastParen(const A: TArguments): TTagged;
begin
  if LastRegisterCount <= 2 then
    Exit(EmptyString);
  Result := LastGroup(LastRegisterCount div 2 - 1);
end;

{ all that is before the match }
function GetLeftContext(const A: TArguments): TTagged;
begin
  if LastRegisterCount = 0 then
    Exit(EmptyString);
  Result := LastPart(0, LastRegister(0));
end;

{ all that is behind it }
function GetRightContext(const A: TArguments): TTagged;
begin
  { nothing has matched yet }
  if LastRegisterCount = 0 then
    Exit(EmptyString);
  Result := LastPart(LastRegister(1), StringLength(FixedArray(Native(TNativeSlot.sRegExpLastMatchInfo)).Items[0]));
end;

{ RegExp.input or RegExp.$_: the text in which the last match was }
function GetInput(const A: TArguments): TTagged;
begin
  { empty before the first match }
  Result := EmptyString;
  if Native(TNativeSlot.sRegExpLastMatchInfo) <> UndefinedValue then
    Result := FixedArray(Native(TNativeSlot.sRegExpLastMatchInfo)).Items[1];
end;

{ this one can be written, the others not }
function SetInput(const A: TArguments): TTagged;
var
  S, V: TTagged;
begin
  S := ToString(A[0]);
  if Native(TNativeSlot.sRegExpLastMatchInfo) = UndefinedValue then
  begin
    { as if nothing had matched in an empty string }
    V := NewFixedArrayOf(5, Smi(0));
    FixedArray(V).Items[0] := EmptyString;
    FixedArray(V).Items[2] := Smi(2);
    SetNative(TNativeSlot.sRegExpLastMatchInfo, V);
  end;
  { the setter only changes the text }
  FixedArray(Native(TNativeSlot.sRegExpLastMatchInfo)).Items[1] := S;
  Result := UndefinedValue;
end;

{ the setter of the others does nothing, but without it strict code would throw }
function SetNothing(const A: TArguments): TTagged;
begin
  Result := UndefinedValue;
end;

{ --- installing --- }

{ what exec gives is a list with some more properties, whose form is made once }
procedure MakeResultMaps;
var
  Map: TTagged;
begin
  { like an array: length comes first }
  Map := NewMap(TInstanceType.JS_ARRAY, SizeOf(TJSArray), 4, Native(TNativeSlot.sArrayPrototype));
  Map := MapWithProperty(Map, Str[sLength], True, kDontEnum or kDontDelete, NewNativeInfo(Str[sLength],
    Ord(TNativeProperty.kArrayLength)));
  { index, input and groups follow as normal properties }
  Map := MapWithProperty(Map, Str[sIndex], False, kNoAttributes);
  Map := MapWithProperty(Map, Str[sInput], False, kNoAttributes);
  Map := MapWithProperty(Map, Str[sGroups], False, kNoAttributes);
  SetNative(TNativeSlot.sRegExpResultMap, Map);
  { with the flag d there is one more }
  SetNative(TNativeSlot.sRegExpResultIndicesMap, MapWithProperty(Map, Str[sIndices], False, kNoAttributes));
end;

procedure InstallRegExp;
var
  F, P: TTagged;
begin
  { an ordinary object, and not an expression, since ES6 }
  P := NewPlainObject;
  F := InstallConstructor(Global, 'RegExp', RegExpConstructor, 2, P, TInstanceType.JS_REG_EXP,
    SizeOf(TJSRegExp) - kTaggedSize, 1);
  { lastIndex is a field of each expression, and always the first }
  JSFunction(F).PrototypeOrInitialMap := MapWithProperty(InitialMap(F), Str[sLastIndex], False,
    kDontEnum or kDontDelete);
  { the engine asks for these three again when it looks for the short way }
  SetNative(TNativeSlot.sRegExpFunction, F);
  SetNative(TNativeSlot.sRegExpPrototype, P);
  SetNative(TNativeSlot.sRegExpExec, InstallFunction(P, 'exec', RegExpExec, 1));
  { the flags are getters of the prototype }
  InstallAccessor(P, 'dotAll', GetDotAll);
  InstallAccessor(P, 'flags', GetFlags);
  InstallAccessor(P, 'global', GetGlobal);
  InstallAccessor(P, 'hasIndices', GetHasIndices);
  InstallAccessor(P, 'ignoreCase', GetIgnoreCase);
  InstallAccessor(P, 'multiline', GetMultiline);
  InstallAccessor(P, 'source', GetSource);
  InstallAccessor(P, 'sticky', GetSticky);
  InstallAccessor(P, 'unicode', GetUnicode);
  InstallAccessor(P, 'unicodeSets', GetUnicodeSets);
  { the methods with a name }
  InstallFunction(P, 'compile', RegExpCompile, 2);
  InstallFunction(P, 'toString', RegExpToString, 0);
  InstallFunction(P, 'test', RegExpTest, 1);
  { these are what match, replace and others of String call }
  InstallFunction(P, Sym[yMatch], '[Symbol.match]', RegExpMatch, 1);
  InstallFunction(P, Sym[yMatchAll], '[Symbol.matchAll]', RegExpMatchAll, 1);
  SetNative(TNativeSlot.sRegExpReplace, InstallFunction(P, Sym[yReplace], '[Symbol.replace]', RegExpReplace, 2));
  { v8.builtins_string asks here first }
  ReplaceQuickly := ReplaceIfUntouched;
  InstallFunction(P, Sym[ySearch], '[Symbol.search]', RegExpSearch, 1);
  InstallFunction(P, Sym[ySplit], '[Symbol.split]', RegExpSplit, 2);

  { properties of RegExp for the last match, from old times. Most have two names }
  InstallSpecies(F);
  InstallAccessor(F, 'input', GetInput, SetInput);
  InstallAccessor(F, '$_', GetInput, SetInput);
  { the setters do nothing }
  InstallAccessor(F, 'lastMatch', GetLastMatch, SetNothing);
  InstallAccessor(F, '$&', GetLastMatch, SetNothing);
  InstallAccessor(F, 'lastParen', GetLastParen, SetNothing);
  InstallAccessor(F, '$+', GetLastParen, SetNothing);
  InstallAccessor(F, 'leftContext', GetLeftContext, SetNothing);
  InstallAccessor(F, '$`', GetLeftContext, SetNothing);
  InstallAccessor(F, 'rightContext', GetRightContext, SetNothing);
  InstallAccessor(F, '$''', GetRightContext, SetNothing);
  { the groups of the last match }
  InstallAccessor(F, '$1', GetGroup1, SetNothing);
  InstallAccessor(F, '$2', GetGroup2, SetNothing);
  InstallAccessor(F, '$3', GetGroup3, SetNothing);
  InstallAccessor(F, '$4', GetGroup4, SetNothing);
  InstallAccessor(F, '$5', GetGroup5, SetNothing);
  InstallAccessor(F, '$6', GetGroup6, SetNothing);
  InstallAccessor(F, '$7', GetGroup7, SetNothing);
  InstallAccessor(F, '$8', GetGroup8, SetNothing);
  InstallAccessor(F, '$9', GetGroup9, SetNothing);
  InstallFunction(F, 'escape', RegExpEscape, 1);
  MakeResultMaps;
  { the bytecode for a literal calls this }
  NewRegExpLiteral := MakeLiteral;
  { so that it can be seen later if somebody changes it }
  RememberPrototype;

  P := NewObjectWithPrototype(Native(TNativeSlot.sIteratorPrototype));
  SetNative(TNativeSlot.sRegExpStringIteratorPrototype, P);
  InstallToStringTag(P, 'RegExp String Iterator');
  InstallFunction(P, 'next', StringIteratorNext, 0);
  SetNative(TNativeSlot.sRegExpStringIteratorMap, NewMap(TInstanceType.JS_REG_EXP_STRING_ITERATOR,
    SizeOf(TJSRegExpStringIterator), 0, P));
end;

end.
