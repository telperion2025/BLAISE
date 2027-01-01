{ v8.regexp - regular expressions as objects of scripts, and what they match. After Chromium 150's
  v8/src/regexp/regexp.cc, regexp-utils.cc and v8/src/objects/js-regexp.cc. Copyright 2012 the V8 project authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.regexp;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.regexp_flags;

type
  { REG_EXP_DATA: the same for all objects with this source and these flags }
  PRegExpData = ^TRegExpData;
  TRegExpData = record
    Map: TTagged;
    { as it was given, and as the property source has it }
    Source, EscapedSource: TTagged;
    Flags: TTagged;
    { it is nothing but text to look for }
    IsAtom: TTagged;
    CaptureCount: TTagged;
    { FIXED_ARRAY with names and their numbers, in the order of the numbers; or 0 }
    Names: TTagged;
    { BYTE_ARRAY, or 0 as long as nothing was looked for }
    Code: TTagged;
  end;

var
  { of the last match: where it and each group begin and end. -1 for a group that matched nothing. The next match
    writes over them }
  Registers: PLongInt;

{ what is behind an object }
function RegExpData(R: TTagged): PRegExpData; inline;
function RegExpFlags(R: TTagged): TRegExpFlags; inline;
{ of what RegExpFlagsToInt gives }
function RegExpFlagsFromInt(Value: LongInt): TRegExpFlags;
{ the letters, in the order of the alphabet }
function RegExpFlagsToString(Flags: TRegExpFlags): TTagged;

{ R is a new object or one that becomes something else. It throws if they are not right }
procedure InitializeRegExp(R, Source, Flags: TTagged);
{ of the kind that a literal makes }
function NewRegExp(Source: TTagged; Flags: TRegExpFlags): TTagged;

{ --- matching. S is a string --- }

{ from Start on, or only there if it is sticky. Fills Registers }
function MatchOnce(R, S: TTagged; Start: LongInt): Boolean;
{ RegExp.$1 and the like will show the last match }
procedure RememberMatch(R, S: TTagged);
{ what exec gives }
function NewMatchResult(R, S: TTagged): TTagged;
{ exec, without the search for another function of this name }
function ExecuteRegExp(R, S: TTagged): TTagged;
{ like RegExpExec of the standard: calls exec }
function CallExec(R, S: TTagged): TTagged;
{ behind the character there, which may be a pair }
function AdvanceStringIndex(S: TTagged; Index: Double; IsUnicode: Boolean): Double;

{ --- whether nobody changed anything --- }

{ R is one as RegExp makes it, its lastIndex is a small number of 0 or more, and its prototype has what it had }
function IsUntouchedRegExp(R: TTagged): Boolean;
{ and what makes new ones from such a one is still RegExp }
function IsSpeciesUntouched: Boolean;
{ after its prototype is complete }
procedure RememberPrototype;

implementation

uses
  v8.contexts, v8.dictionary, v8.execution, v8.heap, v8.isolate, v8.js_objects, v8.map,
  v8.message_template, v8.object_, v8.regexp_ast, v8.regexp_bytecodes, v8.regexp_compiler, v8.regexp_error,
  v8.regexp_interpreter, v8.regexp_parser, v8.roots, v8.string_, v8.zone;

const
  { a page uses few expressions, but often makes the same ones again }
  kCacheSize = 256;

  { the properties of RegExp.prototype that matching would look up }
  kStringNames: array[0..11] of TRootString = (sConstructor, sExec, sFlags, sDotAll, sGlobal, sHasIndices, sIgnoreCase,
    sMultiline, sSource, sSticky, sUnicode, sUnicodeSets);
  kSymbolNames: array[0..4] of TRootSymbol = (yMatch, yMatchAll, yReplace, ySearch, ySplit);
  kNameCount = Length(kStringNames) + Length(kSymbolNames);

var
  { REG_EXP_DATA by source and flags }
  Cache: array[0..kCacheSize - 1] of TTagged;
  IsCacheRegistered: Boolean;
  RegisterCapacity: LongInt;

  { where the properties of the prototype are, as long as the epoch and the page are these }
  KnownSlots: array[0..kNameCount - 1] of PTagged;
  KnownEpoch: LongInt = -1;
  KnownContext: TTagged;

function RegExpData(R: TTagged): PRegExpData;
begin
  Result := At(PJSRegExp(At(R)).Data);
end;

function RegExpFlagsFromInt(Value: LongInt): TRegExpFlags;
var
  Flag: TRegExpFlag;
begin
  Result := [];
  { V8 has another order of the flags in its bytecode }
  for Flag := Low(TRegExpFlag) to High(TRegExpFlag) do
    if Value and RegExpFlagsToInt([Flag]) <> 0 then
      Include(Result, Flag);
end;

{ the numbers in the heap are of the set itself }
function RegExpFlags(R: TTagged): TRegExpFlags;
var
  Value: LongInt;
begin
  Value := SmiValue(PJSRegExp(At(R)).Flags);
  { a set of so few flags is one or two bytes }
  Move(Value, Result, SizeOf(Result));
end;

function FlagsToSmi(Flags: TRegExpFlags): TTagged;
var
  Value: LongInt;
begin
  Value := 0;
  Move(Flags, Value, SizeOf(Flags));
  Result := Smi(Value);
end;

function RegExpFlagsToString(Flags: TRegExpFlags): TTagged;
var
  B: TStringBuilder;
  Flag: TRegExpFlag;
begin
  { most expressions have no flags }
  if Flags = [] then
    Exit(EmptyString);
  B.Init(8);
  for Flag in Flags do
    B.AddChar(Ord(kRegExpFlagLetters[Flag]));
  Result := B.Finish;
end;

{ --- making them --- }

procedure ThrowMalformed(Source: TTagged; Flags: TRegExpFlags; Error: TRegExpError);
begin
  { this one is no fault of the expression }
  if Error = TRegExpError.kStackOverflow then
    ThrowRangeError(TMessageTemplate.kStackOverflow);
  ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kMalformedRegExp, Source, RegExpFlagsToString(Flags),
    AsciiString(kRegExpErrorStrings[Error]));
end;

{ so that it can be between two / }
function EscapeSource(Source: TTagged): TTagged;
var
  C: TChars;
  I: LongInt;
  U: LongWord;
  IsInClass, HasSpecial: Boolean;
  B: TStringBuilder;

  function IsNewline(U: LongWord): Boolean;
  begin
    Result := (U = 10) or (U = 13) or (U = $2028) or (U = $2029);
  end;

begin
  C := Chars(Source);
  { an empty one would look like the start of a comment }
  if C.Length = 0 then
    Exit(AsciiString('(?:)'));
  { most sources have nothing that needs it, and stay the same string }
  HasSpecial := False;
  for I := 0 to C.Length - 1 do
  begin
    U := CharAt(C, I);
    if (U = Ord('/')) or IsNewline(U) then
    begin
      HasSpecial := True;
      Break;
    end;
  end;
  if not HasSpecial then
    Exit(Source);
  B.Init(C.Length + 8);
  { a / between [ and ] does not end the literal }
  IsInClass := False;
  I := 0;
  while I < C.Length do
  begin
    U := CharAt(C, I);
    Inc(I);
    case U of
      { this and the next character belong together, whatever that one is }
      Ord('\'):
        begin
          { before the end of a line it is left out }
          if (I < C.Length) and IsNewline(CharAt(C, I)) then
            Continue;
          B.AddChar(U);
          if I = C.Length then
            Break;
          U := CharAt(C, I);
          Inc(I);
        end;
      Ord('/'):
        if not IsInClass then
          B.AddChar(Ord('\'));
      Ord('['):
        IsInClass := True;
      Ord(']'):
        IsInClass := False;
      { the end of a line cannot be in a literal, so it is written as an escape }
      10:
        begin
          B.AddAscii('\n');
          Continue;
        end;
      13:
        begin
          B.AddAscii('\r');
          Continue;
        end;
      $2028:
        begin
          B.AddAscii('\u2028');
          Continue;
        end;
      $2029:
        begin
          B.AddAscii('\u2029');
          Continue;
        end;
    end;
    B.AddChar(U);
  end;
  Result := B.Finish;
end;

function NamesOf(const Data: TRegExpCompileData): TTagged;
var
  I, J, K: LongInt;
  P: PWideChar;
  Name: TTagged;
  A: PFixedArray;
begin
  if Data.NamedCaptures.Count = 0 then
    Exit(0);
  Result := NewFixedArray(2 * Data.NamedCaptures.Count);
  A := FixedArray(Result);
  for I := 0 to Data.NamedCaptures.Count - 1 do
  begin
    { by the number of the group }
    J := I;
    while (J > 0) and (SmiValue(A.Items[2 * J - 1]) > Data.NamedCaptures[I].Index) do
    begin
      A.Items[2 * J] := A.Items[2 * J - 2];
      A.Items[2 * J + 1] := A.Items[2 * J - 1];
      Dec(J);
    end;
    { write the characters into a string first }
    Name := AllocateTwoByte(Data.NamedCaptures[I].Name.Count, P);
    for K := 0 to Data.NamedCaptures[I].Name.Count - 1 do
      P[K] := WideChar(Data.NamedCaptures[I].Name[K]);
    Name := NewTwoByteString(P, Data.NamedCaptures[I].Name.Count);
    A.Items[2 * J] := Internalize(Name);
    A.Items[2 * J + 1] := Smi(Data.NamedCaptures[I].Index);
  end;
end;

{ with CompileToo V gets its code }
function ParseData(V, Source: TTagged; Flags: TRegExpFlags; CompileToo: Boolean): TRegExpError;
var
  Zone, Before: TZone;
  C: TChars;
  Data: TRegExpCompileData;
  P: PRegExpData;
  Code: TRegExpCode;
  Bytes: TTagged;
begin
  C := Chars(Source);
  { everything made here is freed at once with its zone }
  Before := ActiveZone;
  Zone := TZone.Create;
  ActiveZone := Zone;
  if not ParseRegExp(C.One, C.Length, C.IsOneByte, Flags, Data) then
    Result := Data.Error
  else
  begin
    Result := TRegExpError.kNone;
    { the address is only taken now, as nothing on the heap is made before }
    P := At(V);
    if CompileToo then
    begin
      Result := CompileRegExp(Data, Flags, Code);
      if Result = TRegExpError.kNone then
      begin
        { the code is kept on the heap, so that it goes together with its expression }
        Bytes := NewByteArray(Length(Code) * 4);
        Move(Code[0], PByteArray(At(Bytes)).Bytes, Length(Code) * 4);
        P.Code := Bytes;
      end;
    end
    else
    begin
      { simple text is found much faster without the interpreter. With these two flags that would be wrong }
      P.IsAtom := Smi(Ord(Data.IsSimple and not (TRegExpFlag.kIgnoreCase in Flags) and
        not (TRegExpFlag.kSticky in Flags)));
      P.CaptureCount := Smi(Data.CaptureCount);
      P.Names := NamesOf(Data);
    end;
  end;
  { whoever called this may be using a zone as well }
  ActiveZone := Before;
  Zone.Free;
end;

function DataFor(Source: TTagged; Flags: TRegExpFlags): TTagged;
var
  Slot: PTagged;
  P: PRegExpData;
  Error: TRegExpError;
begin
  { the collector must not take what is in the cache }
  if not IsCacheRegistered then
  begin
    IsCacheRegistered := True;
    RegisterRoots(@Cache[0], kCacheSize);
  end;
  { another expression with the same place simply takes it over }
  Slot := @Cache[(HashOf(Source) shr 4 xor LongWord(SmiValue(FlagsToSmi(Flags))) * 31) mod kCacheSize];
  Result := Slot^;
  if Result <> 0 then
  begin
    P := At(Result);
    { the same hash is not enough }
    if (P.Flags = FlagsToSmi(Flags)) and StringEquals(P.Source, Source) then
      Exit;
  end;
  Result := NewStruct(TInstanceType.REG_EXP_DATA);
  P := At(Result);
  P.Source := Source;
  P.Flags := FlagsToSmi(Flags);
  { an error stops it before anything gets into the cache }
  Error := ParseData(Result, Source, Flags, False);
  if Error <> TRegExpError.kNone then
    ThrowMalformed(Source, Flags, Error);
  { this is needed for the property source }
  P.EscapedSource := EscapeSource(Source);
  Slot^ := Result;
end;

procedure SetUp(R, Data: TTagged);
var
  P: PJSRegExp;
  D: PRegExpData;
begin
  P := At(R);
  D := At(Data);
  { the object has the source and flags itself as well, so that they are found quickly }
  P.Data := Data;
  P.Source := D.EscapedSource;
  P.Flags := D.Flags;
end;

procedure InitializeRegExp(R, Source, Flags: TTagged);
var
  C: TChars;
  I: LongInt;
  All: TRegExpFlags;
  Flag: TRegExpFlag;
begin
  C := Chars(Flags);
  All := [];
  for I := 0 to C.Length - 1 do
  begin
    { an unknown letter, or the same one twice }
    if not RegExpFlagFromChar(CharAt(C, I), Flag) or (Flag in All) then
      ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidRegExpFlags, Flags);
    Include(All, Flag);
  end;
  { u and v cannot both be there }
  if (TRegExpFlag.kUnicode in All) and (TRegExpFlag.kUnicodeSets in All) then
    ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidRegExpFlags, Flags);
  SetUp(R, DataFor(Source, All));
  { it can be written by scripts, and may be read-only, so it is not set directly }
  PutProperty(R, Str[sLastIndex], Smi(0));
end;

function NewRegExp(Source: TTagged; Flags: TRegExpFlags): TTagged;
begin
  Result := NewJSObjectFromMap(InitialMap(Native(TNativeSlot.sRegExpFunction)));
  SetUp(Result, DataFor(Source, Flags));
  PJSRegExp(At(Result)).LastIndex := Smi(0);
end;

{ --- matching --- }

procedure NeedRegisters(Count: LongInt);
begin
  if Count <= RegisterCapacity then
    Exit;
  { twice as many, so that this seldom happens }
  RegisterCapacity := 2 * Count;
  ReallocMem(Registers, RegisterCapacity * SizeOf(LongInt));
end;

function MatchOnce(R, S: TTagged; Start: LongInt): Boolean;
var
  D: PRegExpData;
  C, Pattern: TChars;
  H: PRegExpHeader;
  Error: TRegExpError;
  Found: TRegExpResult;
  Flags: TRegExpFlags;
begin
  D := RegExpData(R);
  C := Chars(S);
  { there is nothing to look at behind the end }
  if Start > C.Length then
    Exit(False);
  { nothing but text }
  if D.IsAtom <> Smi(0) then
  begin
    Pattern := Chars(D.Source);
    NeedRegisters(2);
    Registers[0] := FindString(C, Pattern, Start);
    { also when it was not found, but then nobody looks at it }
    Registers[1] := Registers[0] + Pattern.Length;
    Exit(Registers[0] >= 0);
  end;
  Flags := RegExpFlags(R);
  { it is used for the first time }
  if D.Code = 0 then
  begin
    Error := ParseData(PJSRegExp(At(R)).Data, D.Source, Flags, True);
    if Error <> TRegExpError.kNone then
      ThrowMalformed(D.Source, Flags, Error);
  end;
  H := @PByteArray(At(D.Code)).Bytes;
  NeedRegisters(H.RegisterCount);
  Found := MatchRegExp(PLongInt(H), C.One, C.Length, C.IsOneByte, Start, TRegExpFlag.kSticky in Flags, Registers);
  if Found = TRegExpResult.kStackOverflow then
    ThrowRangeError(TMessageTemplate.kStackOverflow);
  Result := Found = TRegExpResult.kSuccess;
end;

{ A FIXED_ARRAY: the string, the value of RegExp.input, how many registers there are, and these }
procedure RememberMatch(R, S: TTagged);
var
  V: TTagged;
  Count, I: LongInt;
  A: PFixedArray;
begin
  { a start and an end for each group, and for the whole match }
  Count := 2 * (SmiValue(RegExpData(R).CaptureCount) + 1);
  V := Native(TNativeSlot.sRegExpLastMatchInfo);
  { the list is used again as long as it is large enough }
  if (V = UndefinedValue) or (FixedArray(V).Length < 3 + Count) then
  begin
    V := NewFixedArrayOf(3 + Count, Smi(0));
    SetNative(TNativeSlot.sRegExpLastMatchInfo, V);
  end;
  A := FixedArray(V);
  A.Items[0] := S;
  { a script can change RegExp.input but not the string of the match }
  A.Items[1] := S;
  A.Items[2] := Smi(Count);
  for I := 0 to Count - 1 do
    A.Items[3 + I] := Smi(Registers[I]);
end;

function NewMatchResult(R, S: TTagged): TTagged;
var
  Count, I, First: LongInt;
  D: PRegExpData;
  Items, Groups, Indices, Map, V: TTagged;
  Names: PFixedArray;
  HasIndices: Boolean;

  { an object with the names and what Values has for them }
  function NamedValues(Values: TTagged): TTagged;
  var
    I: LongInt;
    Value: TTagged;
    P: TOwnProperty;
  begin
    Result := NewObjectWithPrototype(NullValue);
    I := 0;
    while I < Names.Length do
    begin
      Value := FixedArray(Values).Items[SmiValue(Names.Items[I + 1])];
      { of several with the same name one can have matched }
      if not GetOwn(Result, KeyOfName(Names.Items[I]), P) then
        AddProperty(Result, KeyOfName(Names.Items[I]), Value, kNoAttributes)
      else if Value <> UndefinedValue then
        SetOwnProperty(Result, KeyOfName(Names.Items[I]), Value, kNoAttributes);
      Inc(I, 2);
    end;
  end;

begin
  D := RegExpData(R);
  { the match itself counts as one more }
  Count := SmiValue(D.CaptureCount) + 1;
  Names := nil;
  if D.Names <> 0 then
    Names := FixedArray(D.Names);
  { the registers may be overwritten below, so keep where the match begins }
  First := Registers[0];
  HasIndices := TRegExpFlag.kHasIndices in RegExpFlags(R);
  Indices := 0;
  Groups := UndefinedValue;
  { the flag d asks for the places of all groups }
  if HasIndices then
  begin
    Indices := NewFixedArray(Count);
    for I := 0 to Count - 1 do
      { a group that took no part stays undefined }
      if Registers[2 * I] >= 0 then
        FixedArray(Indices).Items[I] := NewArray([Smi(Registers[2 * I]), Smi(Registers[2 * I + 1])]);
    if Names <> nil then
      Groups := NamedValues(Indices);
    V := NewArrayWithElements(Indices, Count);
    DefineProperty(V, Str[sGroups], Groups, kNoAttributes);
    Indices := V;
    Groups := UndefinedValue;
  end;
  Items := NewFixedArray(Count);
  for I := 0 to Count - 1 do
    if Registers[2 * I] >= 0 then
      { a long part only points into the string }
      FixedArray(Items).Items[I] := SubString(S, Registers[2 * I], Registers[2 * I + 1]);
  if Names <> nil then
    Groups := NamedValues(Items);
  { the map says which properties the result has, and in which places }
  if HasIndices then
    Map := Native(TNativeSlot.sRegExpResultIndicesMap)
  else
    Map := Native(TNativeSlot.sRegExpResultMap);
  Result := NewJSObjectFromMap(Map);
  JSObject(Result).Elements := Items;
  PJSArray(At(Result)).Length := Smi(Count);
  { index, input, groups, and maybe indices }
  FieldSlot(Result, At(Map), 0)^ := Smi(First);
  FieldSlot(Result, At(Map), 1)^ := S;
  FieldSlot(Result, At(Map), 2)^ := Groups;
  if HasIndices then
    FieldSlot(Result, At(Map), 3)^ := Indices;
end;

function ExecuteRegExp(R, S: TTagged): TTagged;
var
  LastIndex: Double;
  Flags: TRegExpFlags;
  IsUsed: Boolean;
begin
  { usually it is a small number. Everything else is converted, which may call a script }
  if IsSmi(PJSRegExp(At(R)).LastIndex) then
  begin
    LastIndex := SmiValue(PJSRegExp(At(R)).LastIndex);
    if LastIndex < 0 then
      LastIndex := 0;
  end
  else
    LastIndex := ToLength(PJSRegExp(At(R)).LastIndex);
  Flags := RegExpFlags(R);
  { without g or y the property is read but not used }
  IsUsed := (TRegExpFlag.kGlobal in Flags) or (TRegExpFlag.kSticky in Flags);
  if not IsUsed then
    LastIndex := 0;
  if (LastIndex > StringLength(S)) or not MatchOnce(R, S, Trunc(LastIndex)) then
  begin
    if IsUsed then
      { the next search begins at the start again }
      PutProperty(R, Str[sLastIndex], Smi(0));
    Exit(NullValue);
  end;
  RememberMatch(R, S);
  { the next search begins behind this match }
  if IsUsed then
    PutProperty(R, Str[sLastIndex], Smi(Registers[1]));
  Result := NewMatchResult(R, S);
end;

function CallExec(R, S: TTagged): TTagged;
var
  F: TTagged;
begin
  { a script may have replaced exec }
  F := GetProperty(R, Str[sExec]);
  if IsCallable(F) then
  begin
    Result := Call(F, R, S);
    if (Result <> NullValue) and not IsReceiver(Result) then
      ThrowTypeError(TMessageTemplate.kInvalidRegExpExecResult, EmptyString);
    Exit;
  end;
  { without exec it has to be a real one }
  if TypeOf(R) <> TInstanceType.JS_REG_EXP then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString('RegExp.prototype.exec'), R);
  Result := ExecuteRegExp(R, S);
end;

function AdvanceStringIndex(S: TTagged; Index: Double; IsUnicode: Boolean): Double;
begin
  { a pair is one character here, so it needs one step more }
  if IsUnicode and (Index < StringLength(S)) and (CodePointAt(Chars(S), Trunc(Index)) > $FFFF) then
    Index := Index + 1;
  Result := Index + 1;
end;

{ --- whether nobody changed anything --- }

function KeyOf(I: LongInt): TPropertyKey;
begin
  if I < Length(kStringNames) then
    Result := KeyOfName(Str[kStringNames[I]])
  else
    Result := KeyOfName(Sym[kSymbolNames[I - Length(kStringNames)]]);
end;

{ the values as they are before any script runs }
procedure RememberPrototype;
var
  V, Prototype: TTagged;
  I: LongInt;
  P: TOwnProperty;
begin
  V := NewFixedArray(kNameCount);
  Prototype := Native(TNativeSlot.sRegExpPrototype);
  for I := 0 to kNameCount - 1 do
  begin
    GetOwn(Prototype, KeyOf(I), P);
    FixedArray(V).Items[I] := P.Value;
  end;
  { keep them for this page }
  SetNative(TNativeSlot.sRegExpUntouched, V);
  GetOwn(Native(TNativeSlot.sRegExpFunction), KeyOfName(Sym[ySpecies]), P);
  SetNative(TNativeSlot.sRegExpSpecies, P.Value);
end;

function IsPrototypeUntouched: Boolean;
var
  Known: PFixedArray;
  I: LongInt;
  P: TOwnProperty;
begin
  Known := FixedArray(Native(TNativeSlot.sRegExpUntouched));
  { no prototype changed its shape since the last time, so only the values are compared }
  if (KnownEpoch = PrototypeEpoch) and (KnownContext = CurrentNativeContext) then
  begin
    for I := 0 to kNameCount - 1 do
      if KnownSlots[I]^ <> Known.Items[I] then
        Exit(False);
    Exit(True);
  end;
  for I := 0 to kNameCount - 1 do
  begin
    { a property is gone, is another one, or has no place of its own }
    if not GetOwn(Native(TNativeSlot.sRegExpPrototype), KeyOf(I), P) or (P.Value <> Known.Items[I]) or
      (P.Slot = nil) then
      Exit(False);
    KnownSlots[I] := P.Slot;
  end;
  { from now on the short way can be used }
  KnownEpoch := PrototypeEpoch;
  KnownContext := CurrentNativeContext;
  Result := True;
end;

function IsSpeciesUntouched: Boolean;
var
  P: TOwnProperty;
begin
  Result := GetOwn(Native(TNativeSlot.sRegExpFunction), KeyOfName(Sym[ySpecies]), P) and
    (P.Value = Native(TNativeSlot.sRegExpSpecies));
end;

function IsUntouchedRegExp(R: TTagged): Boolean;
begin
  { the map tells that the object has no properties of its own but lastIndex }
  Result := (JSObject(R).Map = JSFunction(Native(TNativeSlot.sRegExpFunction)).PrototypeOrInitialMap) and
    IsSmi(PJSRegExp(At(R)).LastIndex) and (SmiValue(PJSRegExp(At(R)).LastIndex) >= 0) and IsPrototypeUntouched;
end;

end.
