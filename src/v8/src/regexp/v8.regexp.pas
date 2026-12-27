{ v8.regexp - regular expressions as objects of scripts, and what they match. After Chromium 150's
  v8/src/regexp/regexp.cc, regexp-utils.cc and v8/src/objects/js-regexp.cc. Copyright 2012 the V8 project authors.
  Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt. }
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

function RegExpData(R: TTagged): PRegExpData; inline;
function RegExpFlags(R: TTagged): TRegExpFlags; inline;
{ of what RegExpFlagsToInt gives }
function RegExpFlagsFromInt(Value: LongInt): TRegExpFlags;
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
  kCacheSize = 256;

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
  if C.Length = 0 then
    Exit(AsciiString('(?:)'));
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
  IsInClass := False;
  I := 0;
  while I < C.Length do
  begin
    U := CharAt(C, I);
    Inc(I);
    case U of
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
  Before := ActiveZone;
  Zone := TZone.Create;
  ActiveZone := Zone;
  if not ParseRegExp(C.One, C.Length, C.IsOneByte, Flags, Data) then
    Result := Data.Error
  else
  begin
    Result := TRegExpError.kNone;
    P := At(V);
    if CompileToo then
    begin
      Result := CompileRegExp(Data, Flags, Code);
      if Result = TRegExpError.kNone then
      begin
        Bytes := NewByteArray(Length(Code) * 4);
        Move(Code[0], PByteArray(At(Bytes)).Bytes, Length(Code) * 4);
        P.Code := Bytes;
      end;
    end
    else
    begin
      P.IsAtom := Smi(Ord(Data.IsSimple and not (TRegExpFlag.kIgnoreCase in Flags) and
        not (TRegExpFlag.kSticky in Flags)));
      P.CaptureCount := Smi(Data.CaptureCount);
      P.Names := NamesOf(Data);
    end;
  end;
  ActiveZone := Before;
  Zone.Free;
end;

function DataFor(Source: TTagged; Flags: TRegExpFlags): TTagged;
var
  Slot: PTagged;
  P: PRegExpData;
  Error: TRegExpError;
begin
  if not IsCacheRegistered then
  begin
    IsCacheRegistered := True;
    RegisterRoots(@Cache[0], kCacheSize);
  end;
  Slot := @Cache[(HashOf(Source) shr 4 xor LongWord(SmiValue(FlagsToSmi(Flags))) * 31) mod kCacheSize];
  Result := Slot^;
  if Result <> 0 then
  begin
    P := At(Result);
    if (P.Flags = FlagsToSmi(Flags)) and StringEquals(P.Source, Source) then
      Exit;
  end;
  Result := NewStruct(TInstanceType.REG_EXP_DATA);
  P := At(Result);
  P.Source := Source;
  P.Flags := FlagsToSmi(Flags);
  Error := ParseData(Result, Source, Flags, False);
  if Error <> TRegExpError.kNone then
    ThrowMalformed(Source, Flags, Error);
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
    if not RegExpFlagFromChar(CharAt(C, I), Flag) or (Flag in All) then
      ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidRegExpFlags, Flags);
    Include(All, Flag);
  end;
  if (TRegExpFlag.kUnicode in All) and (TRegExpFlag.kUnicodeSets in All) then
    ThrowError(TErrorKind.kSyntaxError, TMessageTemplate.kInvalidRegExpFlags, Flags);
  SetUp(R, DataFor(Source, All));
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
  if Start > C.Length then
    Exit(False);
  if D.IsAtom <> Smi(0) then
  begin
    Pattern := Chars(D.Source);
    NeedRegisters(2);
    Registers[0] := FindString(C, Pattern, Start);
    Registers[1] := Registers[0] + Pattern.Length;
    Exit(Registers[0] >= 0);
  end;
  Flags := RegExpFlags(R);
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
  Count := 2 * (SmiValue(RegExpData(R).CaptureCount) + 1);
  V := Native(TNativeSlot.sRegExpLastMatchInfo);
  if (V = UndefinedValue) or (FixedArray(V).Length < 3 + Count) then
  begin
    V := NewFixedArrayOf(3 + Count, Smi(0));
    SetNative(TNativeSlot.sRegExpLastMatchInfo, V);
  end;
  A := FixedArray(V);
  A.Items[0] := S;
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
  Count := SmiValue(D.CaptureCount) + 1;
  Names := nil;
  if D.Names <> 0 then
    Names := FixedArray(D.Names);
  First := Registers[0];
  HasIndices := TRegExpFlag.kHasIndices in RegExpFlags(R);
  Indices := 0;
  Groups := UndefinedValue;
  if HasIndices then
  begin
    Indices := NewFixedArray(Count);
    for I := 0 to Count - 1 do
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
      FixedArray(Items).Items[I] := SubString(S, Registers[2 * I], Registers[2 * I + 1]);
  if Names <> nil then
    Groups := NamedValues(Items);
  if HasIndices then
    Map := Native(TNativeSlot.sRegExpResultIndicesMap)
  else
    Map := Native(TNativeSlot.sRegExpResultMap);
  Result := NewJSObjectFromMap(Map);
  JSObject(Result).Elements := Items;
  PJSArray(At(Result)).Length := Smi(Count);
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
  if IsSmi(PJSRegExp(At(R)).LastIndex) then
  begin
    LastIndex := SmiValue(PJSRegExp(At(R)).LastIndex);
    if LastIndex < 0 then
      LastIndex := 0;
  end
  else
    LastIndex := ToLength(PJSRegExp(At(R)).LastIndex);
  Flags := RegExpFlags(R);
  IsUsed := (TRegExpFlag.kGlobal in Flags) or (TRegExpFlag.kSticky in Flags);
  if not IsUsed then
    LastIndex := 0;
  if (LastIndex > StringLength(S)) or not MatchOnce(R, S, Trunc(LastIndex)) then
  begin
    if IsUsed then
      PutProperty(R, Str[sLastIndex], Smi(0));
    Exit(NullValue);
  end;
  RememberMatch(R, S);
  if IsUsed then
    PutProperty(R, Str[sLastIndex], Smi(Registers[1]));
  Result := NewMatchResult(R, S);
end;

function CallExec(R, S: TTagged): TTagged;
var
  F: TTagged;
begin
  F := GetProperty(R, Str[sExec]);
  if IsCallable(F) then
  begin
    Result := Call(F, R, S);
    if (Result <> NullValue) and not IsReceiver(Result) then
      ThrowTypeError(TMessageTemplate.kInvalidRegExpExecResult, EmptyString);
    Exit;
  end;
  if TypeOf(R) <> TInstanceType.JS_REG_EXP then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString('RegExp.prototype.exec'), R);
  Result := ExecuteRegExp(R, S);
end;

function AdvanceStringIndex(S: TTagged; Index: Double; IsUnicode: Boolean): Double;
begin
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
  if (KnownEpoch = PrototypeEpoch) and (KnownContext = CurrentNativeContext) then
  begin
    for I := 0 to kNameCount - 1 do
      if KnownSlots[I]^ <> Known.Items[I] then
        Exit(False);
    Exit(True);
  end;
  for I := 0 to kNameCount - 1 do
  begin
    if not GetOwn(Native(TNativeSlot.sRegExpPrototype), KeyOf(I), P) or (P.Value <> Known.Items[I]) or
      (P.Slot = nil) then
      Exit(False);
    KnownSlots[I] := P.Slot;
  end;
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
  Result := (JSObject(R).Map = JSFunction(Native(TNativeSlot.sRegExpFunction)).PrototypeOrInitialMap) and
    IsSmi(PJSRegExp(At(R)).LastIndex) and (SmiValue(PJSRegExp(At(R)).LastIndex) >= 0) and IsPrototypeUntouched;
end;

end.
