{ v8.call_site_info - one function that ran when an error was made: its names, its place, and what the script can ask
  about it. After Chromium 150's v8/src/objects/call-site-info.*, and ErrorUtils in v8/src/execution/messages.cc.
  Copyright 2019 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt.
  What is different here: there is no code of other kinds than bytecode, so that every function that ran is a
  JS_FUNCTION. }
unit v8.call_site_info;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { the values of one function in the list that CaptureStack of v8.messages gives }
  kSiteFunction = 0;
  kSiteReceiver = 1;
  { a small number: of the bytecode. Of one that waits in Promise.all and the like: which one of them it is }
  kSiteOffset = 2;
  { bits }
  kSiteFlags = 3;
  kSiteSize = 4;

  kSiteIsConstruct = 1;
  kSiteIsAsync = 2;
  { this one or one that is further in }
  kSiteIsStrict = 4;
  { it is Promise.all or the like }
  kSiteIsCombinator = 8;

type
  { points into a list }
  TCallSiteInfo = record
    Function_, Receiver: TTagged;
    Offset, Flags: LongInt;

    procedure Init(Items: PTagged);
    { whether this function did not call the next one but waits for it }
    function IsAsync: Boolean; inline;
    function IsStrict: Boolean; inline;
    { whether it was called with new }
    function IsConstructor: Boolean; inline;
    function IsCombinator: Boolean; inline;
    { whether it was called without an object, or with the global one }
    function IsToplevel: Boolean;
    { whether it was called as a method of an object }
    function IsMethodCall: Boolean;
    { whether the code comes from an eval }
    function IsEval: Boolean;
    { null if there is none }
    function Script: TTagged;
    { the name of the file or address that the script was loaded with }
    function ScriptName: TTagged;
    { the same, but a sourceURL comment in the script comes first }
    function ScriptNameOrSourceUrl: TTagged;
    { the place in the text of the script, as a number of characters from its start }
    function SourcePosition: LongInt;
    { these begin with 1. 0 if there is none }
    procedure GetPlace(out Line, Column: LongInt);
    { where the function itself begins }
    procedure GetEnclosingPlace(out Line, Column: LongInt);
    { undefined if it is not from an eval }
    function EvalOrigin: TTagged;
    { these are null if there is none }
    function FunctionName: TTagged;
    { the property under which its object has it }
    function MethodName: TTagged;
    { what the object seems to be, such as the name of its class }
    function TypeName: TTagged;
    { the line as it appears in the stack }
    function AsText: TTagged;
  end;

{ what the name of a function says, or else what the parser thinks it is }
function DebugNameOf(Shared_: TTagged): TTagged;
{ the same, but a property name of the function comes first }
function FunctionDebugName(F: TTagged): TTagged;
{ of what an object seems to be made }
function ConstructorNameOf(V: TTagged): TTagged;
{ the text for the property stack, or what Error.prepareStackTrace makes of it. Sites is what CaptureStack gave }
function FormatStackTrace(Error, Sites: TTagged): TTagged;

implementation

uses
  v8.char_predicates, v8.compiler, v8.contexts, v8.dictionary, v8.elements_kind, v8.execution, v8.frames, v8.globals,
    v8.isolate,
  v8.js_objects, v8.map, v8.messages, v8.object_, v8.roots, v8.string_;

var
  { a function of the script that makes the text may ask for the stack of another error }
  IsFormatting: Boolean;

function DebugNameOf(Shared_: TTagged): TTagged;
var
  P: PSharedFunctionInfo;
begin
  P := At(Shared_);
  { these two are made by the parser and have no name of their own }
  if IsClassStaticInitializerFunction(TFunctionKind(P.Kind)) then
    Exit(AsciiString('<static_initializer>'));
  if IsClassInitializerFunction(TFunctionKind(P.Kind)) then
    Exit(AsciiString('<instance_members_initializer>'));
  Result := P.Name;
  if StringLength(Result) = 0 then
    Result := P.InferredName;
end;

function FunctionDebugName(F: TTagged): TTagged;
var
  P: TOwnProperty;
begin
  { a script may have given the function another name }
  if GetOwn(F, KeyOfName(Str[sName]), P) then
  begin
    { unless it is as it was at first }
    if (P.Kind = TPropertyKind.kData) and IsString(P.Value) then
      Exit(P.Value);
  end
  else
  begin
    { not its own: a static property of the class it extends }
    Result := DataProperty(F, Str[sName]);
    if IsString(Result) then
      Exit;
  end;
  Result := DebugNameOf(JSFunction(F).Shared);
end;

{ what V8 calls class_name }
function ClassNameOf(V: TTagged): TTagged;
var
  Value: TTagged;
begin
  case TypeOf(V) of
    TInstanceType.JS_FUNCTION, TInstanceType.JS_BOUND_FUNCTION: Result := AsciiString('Function');
    TInstanceType.JS_ARGUMENTS_OBJECT: Result := AsciiString('Arguments');
    TInstanceType.JS_ARRAY: Result := AsciiString('Array');
    TInstanceType.JS_ARRAY_BUFFER: Result := AsciiString('ArrayBuffer');
    TInstanceType.JS_DATE: Result := AsciiString('Date');
    TInstanceType.JS_ERROR: Result := AsciiString('Error');
    TInstanceType.JS_GENERATOR_OBJECT: Result := AsciiString('Generator');
    TInstanceType.JS_MAP: Result := AsciiString('Map');
    TInstanceType.JS_SET: Result := AsciiString('Set');
    TInstanceType.JS_REG_EXP: Result := AsciiString('RegExp');
    TInstanceType.JS_WEAK_MAP: Result := AsciiString('WeakMap');
    TInstanceType.JS_WEAK_SET: Result := AsciiString('WeakSet');
    TInstanceType.JS_TYPED_ARRAY:
      { the typed arrays come in the same order in both lists }
      Result := DebugNameOf(JSFunction(Native(TNativeSlot(Ord(TNativeSlot.sUint8Array) + Ord(MapOf(V).ElementsKind) -
        Ord(TElementsKind.UINT8_ELEMENTS)))).Shared);
    TInstanceType.JS_PRIMITIVE_WRAPPER:
      { a value in an object, like new Number(1) }
      begin
        Value := PJSPrimitiveWrapper(At(V)).Value;
        if IsNumber(Value) then
          Result := AsciiString('Number')
        else if IsBoolean(Value) then
          Result := AsciiString('Boolean')
        else if IsString(Value) then
          Result := AsciiString('String')
        else if TypeOf(Value) = TInstanceType.BIGINT then
          Result := AsciiString('BigInt')
        else
          Result := AsciiString('Symbol');
      end;
  else
    Result := AsciiString('Object');
  end;
end;

{ a name that says more than Object }
function IsGoodName(Name: TTagged): Boolean;
begin
  Result := (StringLength(Name) > 0) and not StringEquals(Name, AsciiString('Object'));
end;

function ConstructorNameOf(V: TTagged): TTagged;
var
  F, Holder: TTagged;
  P: TOwnProperty;
  Map: PMap;
begin
  Map := MapOf(V);
  { a prototype is not made by its constructor, so its map tells nothing }
  if (TypeOf(V) <> TInstanceType.JS_PROXY) and not (TMapFlag.kIsPrototypeMap in Map.Flags) then
  begin
    F := MapConstructor(JSObject(V).Map);
    { not if it was made with another new.target }
    if IsJSFunction(F) and HasType(JSFunction(F).PrototypeOrInitialMap, TInstanceType.MAP) and
      (PMap(At(JSFunction(F).PrototypeOrInitialMap)).Prototype = Map.Prototype) then
    begin
      Result := FunctionDebugName(F);
      if IsGoodName(Result) then
        Exit;
    end;
  end;
  { otherwise ask the object and its prototypes, from the nearest on }
  Holder := V;
  while (Holder <> NullValue) and (TypeOf(Holder) <> TInstanceType.JS_PROXY) do
  begin
    if GetOwn(Holder, KeyOfName(Sym[yToStringTag]), P) and (P.Kind = TPropertyKind.kData) and IsString(P.Value) then
      Exit(P.Value);
    { the one of the object itself says what it is the prototype of }
    if (Holder <> V) and GetOwn(Holder, KeyOfName(Str[sConstructor]), P) and (P.Kind = TPropertyKind.kData) and
      IsJSFunction(P.Value) then
    begin
      Result := DebugNameOf(JSFunction(P.Value).Shared);
      if IsGoodName(Result) then
        Exit;
    end;
    Holder := MapOf(Holder).Prototype;
  end;
  { if nothing else is known, the kind of the object }
  Result := ClassNameOf(V);
end;

function IsNonEmptyString(V: TTagged): Boolean; inline;
begin
  Result := IsString(V) and (StringLength(V) > 0);
end;

procedure AddNumber(var B: TStringBuilder; Value: LongInt);
begin
  B.AddString(NumberToString(NewNumberFromInt(Value)));
end;

{ for a function without a name something has to be shown }
procedure AddName(var B: TStringBuilder; Name: TTagged);
begin
  if IsNonEmptyString(Name) then
    B.AddString(Name)
  else
    B.AddAscii('<anonymous>');
end;

function NameOrSourceUrl(Script: TTagged): TTagged;
begin
  Result := PScript(At(Script)).SourceUrl;
  if not IsString(Result) then
    Result := PScript(At(Script)).Name;
end;

function IsEvalScript(Script: TTagged): Boolean;
begin
  Result := SmiValue(PScript(At(Script)).Flags) and kScriptIsEval <> 0;
end;

function FormatEvalOrigin(Script: TTagged): TTagged;
var
  P: PScript;
  From: TTagged;
  B: TStringBuilder;
  Line, Column: LongInt;
begin
  { with a sourceURL the text needs no more than that }
  Result := NameOrSourceUrl(Script);
  if IsString(Result) then
    Exit;
  P := At(Script);
  B.Init;
  B.AddAscii('eval at ');
  { it is not known which function called eval }
  if P.EvalFromShared = 0 then
    B.AddAscii('<anonymous>')
  else
  begin
    AddName(B, DebugNameOf(P.EvalFromShared));
    From := PSharedFunctionInfo(At(P.EvalFromShared)).Script;
    if From <> 0 then
    begin
      B.AddAscii(' (');
      { the eval may be within another eval }
      if IsEvalScript(From) then
        B.AddString(FormatEvalOrigin(From))
      { the place of the call in that script }
      else if IsString(PScript(At(From)).Name) then
      begin
        B.AddString(PScript(At(From)).Name);
        PositionInScript(From, SmiValue(P.EvalFromPosition), Line, Column);
        B.AddAscii(':');
        AddNumber(B, Line + 1);
        B.AddAscii(':');
        AddNumber(B, Column + 1);
      end
      else
        B.AddAscii('unknown source');
      B.AddAscii(')');
    end;
  end;
  Result := B.Finish;
end;

{ --- TCallSiteInfo --- }

procedure TCallSiteInfo.Init(Items: PTagged);
begin
  Function_ := Items[kSiteFunction];
  Receiver := Items[kSiteReceiver];
  Offset := SmiValue(Items[kSiteOffset]);
  Flags := SmiValue(Items[kSiteFlags]);
end;

function TCallSiteInfo.IsAsync: Boolean;
begin
  Result := Flags and kSiteIsAsync <> 0;
end;

function TCallSiteInfo.IsStrict: Boolean;
begin
  Result := Flags and kSiteIsStrict <> 0;
end;

function TCallSiteInfo.IsConstructor: Boolean;
begin
  Result := Flags and kSiteIsConstruct <> 0;
end;

function TCallSiteInfo.IsCombinator: Boolean;
begin
  Result := Flags and kSiteIsCombinator <> 0;
end;

{ a call with undefined, null or the global object as this }
function TCallSiteInfo.IsToplevel: Boolean;
begin
  Result := IsNullOrUndefined(Receiver) or HasType(Receiver, TInstanceType.JS_GLOBAL_PROXY);
end;

function TCallSiteInfo.IsMethodCall: Boolean;
begin
  Result := not IsToplevel and not IsConstructor;
end;

function TCallSiteInfo.Script: TTagged;
begin
  Result := Shared(JSFunction(Function_).Shared).Script;
  { a function that is written in Pascal has no script }
  if Result = 0 then
    Result := NullValue;
end;

function TCallSiteInfo.IsEval: Boolean;
begin
  Result := (Script <> NullValue) and IsEvalScript(Script);
end;

function TCallSiteInfo.ScriptName: TTagged;
begin
  Result := Script;
  if Result <> NullValue then
    Result := PScript(At(Result)).Name;
end;

function TCallSiteInfo.ScriptNameOrSourceUrl: TTagged;
begin
  Result := Script;
  if Result <> NullValue then
    Result := NameOrSourceUrl(Result);
end;

function TCallSiteInfo.SourcePosition: LongInt;
begin
  { its offset is the index of the promise, not a place in bytecode }
  if IsCombinator then
    Exit(Offset);
  Result := PositionOfOffset(JSFunction(Function_).Shared, Offset);
  if (Result < 0) and (Script = NullValue) then
    Result := 0;
end;

{ lines and columns are counted from 0 inside, and from 1 for people }
procedure TCallSiteInfo.GetPlace(out Line, Column: LongInt);
var
  Position: LongInt;
begin
  Line := 0;
  Column := 0;
  if Script = NullValue then
    Exit;
  Position := SourcePosition;
  if Position < 0 then
    Exit;
  PositionInScript(Script, Position, Line, Column);
  Inc(Line);
  Inc(Column);
end;

procedure TCallSiteInfo.GetEnclosingPlace(out Line, Column: LongInt);
var
  Position: LongInt;
begin
  Line := 0;
  Column := 0;
  if Script = NullValue then
    Exit;
  { the word function if there is one, or else where its parameters begin }
  Position := Shared(JSFunction(Function_).Shared).FunctionTokenPosition;
  if Position < 0 then
    Position := Shared(JSFunction(Function_).Shared).StartPosition;
  PositionInScript(Script, Position, Line, Column);
  Inc(Line);
  Inc(Column);
end;

function TCallSiteInfo.EvalOrigin: TTagged;
begin
  if IsEval then
    Result := FormatEvalOrigin(Script)
  else
    Result := UndefinedValue;
end;

function TCallSiteInfo.FunctionName: TTagged;
var
  P: PSharedFunctionInfo;
begin
  P := At(JSFunction(Function_).Shared);
  { a few functions of Pascal have a longer name for this }
  if (P.Script = 0) and (StringLength(P.InferredName) > 0) then
    Exit(P.InferredName);
  { the usual name }
  Result := FunctionDebugName(Function_);
  if StringLength(Result) > 0 then
    Exit;
  { the code of an eval itself has no name }
  if IsEval then
    Result := Str[sEval]
  else
    Result := NullValue;
end;

{ one name under which the object or a prototype has the function. Null if there are none or several }
function InferMethodName(V, F: TTagged): TTagged;
var
  Holder, Keys, Key: TTagged;
  P: TOwnProperty;
  I: LongInt;
  IsIt: Boolean;
begin
  { undefined means that nothing was found so far }
  Result := UndefinedValue;
  Holder := V;
  while (Holder <> NullValue) and (TypeOf(Holder) <> TInstanceType.JS_PROXY) do
  begin
    Keys := OwnPropertyKeys(Holder, [TKeyFilter.kStrings]);
    for I := 0 to FixedArray(Keys).Length - 1 do
    begin
      Key := FixedArray(Keys).Items[I];
      { skip properties that are numbers, and those that are hidden }
      if not GetOwn(Holder, ToPropertyKey(Key), P) or (ToPropertyKey(Key).Name = 0) or (P.Attributes and kDontEnum <>
        0) then
        Continue;
      { a getter or a setter counts as well }
      if P.Kind = TPropertyKind.kAccessor then
        IsIt := (PAccessorPair(At(P.Value)).Getter = F) or (PAccessorPair(At(P.Value)).Setter = F)
      else
        IsIt := (P.Kind = TPropertyKind.kData) and (P.Value = F);
      { found under a second name, so that no name is the right one }
      if IsIt and (Result <> Key) then
        if Result = UndefinedValue then
          Result := Key
        else
          Result := NullValue;
    end;
    Holder := MapOf(Holder).Prototype;
  end;
  { to the outside there is no difference between none and several }
  if Result = UndefinedValue then
    Result := NullValue;
end;

function TCallSiteInfo.MethodName: TTagged;
var
  S: PSharedFunctionInfo;
  V, Name, Holder: TTagged;
  C: TChars;
  I: LongInt;
  P: TOwnProperty;
begin
  if IsNullOrUndefined(Receiver) then
    Exit(NullValue);
  S := At(JSFunction(Function_).Shared);
  { the code that sets up the fields of a class is no method }
  if IsClassInitializerFunction(TFunctionKind(S.Kind)) then
    Exit(NullValue);
  V := ToObject(Receiver);
  Name := S.Name;
  { the name of a getter or setter begins with get or set and a space }
  if (StringLength(Name) >= 4) and (CharCodeAt(Name, 3) = 32) and ((CharCodeAt(Name, 0) = Ord('g')) or
    (CharCodeAt(Name, 0) = Ord('s'))) and (CharCodeAt(Name, 1) = Ord('e')) and (CharCodeAt(Name, 2) = Ord('t')) then
    Name := SubString(Name, 4, StringLength(Name))
  else if StringLength(Name) = 0 then
  begin
    { it is o.name for o.name = function () ... }
    Name := S.InferredName;
    C := Chars(Name);
    for I := C.Length - 1 downto 0 do
      if CharAt(C, I) = Ord('.') then
      begin
        Name := SubString(Name, I + 1, C.Length);
        Break;
      end;
  end;
  { try this name first, because it is nearly always the right one }
  if StringLength(Name) > 0 then
  begin
    Name := Internalize(Name);
    Holder := V;
    while (Holder <> NullValue) and (TypeOf(Holder) <> TInstanceType.JS_PROXY) do
    begin
      if GetOwn(Holder, ToPropertyKey(Name), P) then
      begin
        if (P.Kind = TPropertyKind.kData) and (P.Value = Function_) then
          Exit(Name);
        if (P.Kind = TPropertyKind.kAccessor) and ((PAccessorPair(At(P.Value)).Getter = Function_) or
          (PAccessorPair(At(P.Value)).Setter = Function_)) then
          Exit(Name);
        { the nearest property of that name hides all others }
        Break;
      end;
      Holder := MapOf(Holder).Prototype;
    end;
  end;
  { the name does not lead there, so look through all properties }
  Result := InferMethodName(V, Function_);
end;

function TCallSiteInfo.TypeName: TTagged;
var
  V: TTagged;
begin
  { only a method call has an object that is worth a name }
  if not IsMethodCall then
    Exit(NullValue);
  V := ToObject(Receiver);
  if TypeOf(V) = TInstanceType.JS_PROXY then
    Exit(AsciiString('Proxy'));
  { a static method: the name of the class itself }
  if IsJSFunction(V) then
  begin
    Result := FunctionDebugName(V);
    if StringLength(Result) > 0 then
      Exit;
  end;
  Result := ConstructorNameOf(V);
end;

{ --- as a text --- }

procedure AddFileLocation(var B: TStringBuilder; const Site: TCallSiteInfo);
var
  Name: TTagged;
  Line, Column: LongInt;
begin
  Name := Site.ScriptNameOrSourceUrl;
  { where the eval was called comes first }
  if not IsString(Name) and Site.IsEval then
  begin
    B.AddString(Site.EvalOrigin);
    B.AddAscii(', ');
  end;
  AddName(B, Name);
  Site.GetPlace(Line, Column);
  { 0 means that the place is not known }
  if Line > 0 then
  begin
    B.AddAscii(':');
    AddNumber(B, Line);
    B.AddAscii(':');
    AddNumber(B, Column);
  end;
end;

{ whether the name of the function is that of the method, perhaps with something before it }
function EndsWithMethodName(Name, Method: TTagged): Boolean;
var
  A, B: TChars;
  Start: LongInt;
begin
  A := Chars(Name);
  B := Chars(Method);
  { the name has to end with the method, and what comes before must be a dot or a space }
  Start := A.Length - B.Length;
  Result := (Start >= 0) and CharsEqual(A, Start, B, 0, B.Length) and ((Start = 0) or
    (CharAt(A, Start - 1) = Ord('.')) or (CharAt(A, Start - 1) = Ord(' ')));
end;

function IsIdentifier(Name: TTagged): Boolean;
var
  C: TChars;
  I: LongInt;
begin
  C := Chars(Name);
  if (C.Length = 0) or not IsIdentifierStart(CharAt(C, 0)) then
    Exit(False);
  for I := 1 to C.Length - 1 do
    if not IsIdentifierPart(CharAt(C, I)) then
      Exit(False);
  Result := True;
end;

procedure AddMethodCall(var B: TStringBuilder; const Site: TCallSiteInfo);
var
  Type_, Method, Name: TTagged;
begin
  Type_ := Site.TypeName;
  Method := Site.MethodName;
  Name := Site.FunctionName;
  { for example Type.name [as method] }
  if IsNonEmptyString(Name) then
  begin
    { the type is only put before a plain name, and not before one like a.b }
    if IsNonEmptyString(Type_) and IsIdentifier(Name) and not StringEquals(Name, Type_) then
    begin
      B.AddString(Type_);
      B.AddAscii('.');
    end;
    B.AddString(Name);
    { the object has it under another name than its own }
    if IsNonEmptyString(Method) and not EndsWithMethodName(Name, Method) then
    begin
      B.AddAscii(' [as ');
      B.AddString(Method);
      B.AddAscii(']');
    end;
    Exit;
  end;
  { a function without a name: only the type and the method }
  if IsNonEmptyString(Type_) then
  begin
    B.AddString(Type_);
    B.AddAscii('.');
  end;
  AddName(B, Method);
end;

function TCallSiteInfo.AsText: TTagged;
var
  Name: TTagged;
  B: TStringBuilder;
begin
  B.Init;
  Name := FunctionName;
  if IsAsync then
  begin
    { a function that waits in the stack of an async one }
    B.AddAscii('async ');
    { like: async Promise.all (index 0) }
    if IsCombinator then
    begin
      if IsNonEmptyString(Name) then
        B.AddAscii('Promise.');
      AddName(B, Name);
      B.AddAscii(' (index ');
      AddNumber(B, Offset);
      B.AddAscii(')');
      Exit(B.Finish);
    end;
  end;
  { the forms are: Type.method (place), new Name (place), name (place), or only the place }
  if IsMethodCall then
    AddMethodCall(B, Self)
  else if IsConstructor then
  begin
    B.AddAscii('new ');
    AddName(B, Name);
  end
  else if IsNonEmptyString(Name) then
    B.AddString(Name)
  else
  begin
    AddFileLocation(B, Self);
    Exit(B.Finish);
  end;
  B.AddAscii(' (');
  AddFileLocation(B, Self);
  B.AddAscii(')');
  Result := B.Finish;
end;

{ --- the whole stack --- }

{ an array of objects that scripts can ask }
function NewCallSites(Sites: TTagged): TTagged;
var
  List, Site, Values, F: TTagged;
  I, J, Count: LongInt;
begin
  Count := FixedArray(Sites).Length div kSiteSize;
  List := NewFixedArray(Count);
  F := Native(TNativeSlot.sCallSiteFunction);
  for I := 0 to Count - 1 do
  begin
    { a copy of the four values of each function }
    Values := NewFixedArray(kSiteSize);
    for J := 0 to kSiteSize - 1 do
      FixedArray(Values).Items[J] := FixedArray(Sites).Items[I * kSiteSize + J];
    { an object with the methods getFileName, getLineNumber and so on }
    Site := NewJSObjectFromMap(InitialMap(F));
    SetOwnProperty(Site, KeyOfName(Sym[yCallSiteInfo]), Values, kDontEnum);
    FixedArray(List).Items[I] := Site;
  end;
  Result := NewArrayWithElements(List, Count);
end;

function FormatStackTrace(Error, Sites: TTagged): TTagged;
var
  { the calls that may throw are small procedures, so that TryRun can catch it }
  Text, Prepare, Function_: TTagged;
  B: TStringBuilder;
  I: LongInt;

  procedure CallPrepare;
  begin
    Text := Call(Prepare, Function_, Error, NewCallSites(Sites));
  end;

  procedure MakeHeader;
  begin
    Text := ErrorToString(Error, True);
  end;

  procedure MakeSite;
  var
    Site: TCallSiteInfo;
  begin
    Site.Init(@FixedArray(Sites).Items[I]);
    Text := Site.AsText;
  end;

  procedure MakeOther;
  begin
    Text := ErrorToString(CaughtException, True);
  end;

  { of what was thrown }
  procedure AddOther(Last: PAnsiChar);
  begin
    { a script that is to be stopped must not go on here }
    if IsTerminating then
      Rethrow;
    if TryRun(MakeOther) then
    begin
      B.AddAscii('<error: ');
      B.AddString(Text);
      B.AddAscii(Last);
      Exit;
    end;
    if IsTerminating then
      Rethrow;
    B.AddAscii('<error>');
  end;

var
  IsDone: Boolean;
begin
  { not again within itself, and not if there is little stack left }
  if not IsFormatting and not IsStackLow then
  begin
    Function_ := 0;
    { the page that the error comes from may be another one than this }
    if MapOf(Error).NativeContext <> 0 then
      Function_ := NativeOf(MapOf(Error).NativeContext, TNativeSlot.sErrorFunction);
    if not IsReceiver(Function_) then
      Function_ := Native(TNativeSlot.sErrorFunction);
    { Error.prepareStackTrace is something of V8 that many programs use }
    Prepare := GetProperty(Function_, InternalizeAscii('prepareStackTrace'));
    if IsJSFunction(Prepare) then
    begin
      IsFormatting := True;
      IsDone := TryRun(CallPrepare);
      IsFormatting := False;
      { what that function throws goes on to the script }
      if not IsDone then
        Rethrow;
      Exit(Text);
    end;
  end;
  { first the error itself, and then a line for each function }
  B.Init(256);
  if TryRun(MakeHeader) then
    B.AddString(Text)
  else
    AddOther('>');
  I := 0;
  while I < FixedArray(Sites).Length do
  begin
    B.AddAscii(#10'    at ');
    if TryRun(MakeSite) then
      B.AddString(Text)
    else
      AddOther('<error>');
    Inc(I, kSiteSize);
  end;
  Result := B.Finish;
end;

end.
