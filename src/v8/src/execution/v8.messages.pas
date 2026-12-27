{ v8.messages - errors: their objects, their texts, and where they come from. After Chromium 150's
  v8/src/execution/messages.*, v8/src/objects/call-site-info.*, and parts of v8/src/objects/objects.cc and
  v8/src/objects/script.*. Copyright 2006-2008 the V8 project authors. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see licences/v8.txt. }
unit v8.messages;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}

interface

uses
  v8.objects, v8.isolate, v8.message_template;

const
  { the values of one function in the list that CaptureStack gives }
  kSiteFunction = 0;
  kSiteReceiver = 1;
  { a small number }
  kSiteOffset = 2;
  { bits }
  kSiteFlags = 3;
  kSiteSize = 4;
  kSiteIsConstruct = 1;
  kSiteIsAsync = 2;

var
  { of the interpreter: a FIXED_ARRAY of the functions that run, the innermost first. If SkipUntil is a function, they
    begin behind it }
  CaptureStack: function(SkipUntil: TTagged; Limit: LongInt): TTagged;
  AllowNativesSyntax: Boolean;

{ a text for people. It calls no functions }
function NoSideEffectsToString(V: TTagged): TTagged;
{ the value under a name, here or in a prototype, if nothing runs for it. Otherwise undefined }
function DataProperty(V, Name: TTagged): TTagged;
function FormatMessage(Template: TMessageTemplate; A, B, C: TTagged): TTagged;
function MessageText(Template: TMessageTemplate): PAnsiChar; inline;

function ErrorFunction(Kind: TErrorKind): TTagged;
function NewError(Kind: TErrorKind; Template: TMessageTemplate; A: TTagged = kNoArgument; B: TTagged = kNoArgument;
  C: TTagged = kNoArgument): TTagged;
{ like new Error(Message, Options) }
function ConstructError(Constructor_, NewTarget, Message, Options: TTagged): TTagged;
procedure CaptureErrorStack(Error, SkipUntil: TTagged);
function GetErrorStack(Error: TTagged): TTagged;
function ErrorToString(V: TTagged): TTagged;
function IsErrorObject(V: TTagged): Boolean; inline;
procedure ThrowSyntaxErrorAt(Script: TTagged; Start, Stop: LongInt; Template: TMessageTemplate; A, B, C: TTagged);

{ what stands in a message for a value that is not what it should be }
function DescribeValue(V: TTagged): TTagged;
{ of apply, for what is no function }
procedure ThrowTargetNonFunction(Method: PAnsiChar; V: TTagged);

{ --- places in scripts --- }

{ both from 0 }
procedure PositionInScript(Script: TTagged; Position: LongInt; out Line, Column: LongInt);
function SourceLine(Script: TTagged; Line: LongInt): TTagged;
{ -1 if it is not known }
function PositionOfOffset(Shared_: TTagged; Offset: LongInt): LongInt;
{ where an exception came from, and where that ends }
function ErrorLocation(Error: TTagged; out Script: TTagged; out Position, Stop: LongInt): Boolean;
function FunctionSource(Function_: TTagged): TTagged;
function DebugNameOf(Shared_: TTagged): TTagged;

procedure InitializeMessages;

implementation

uses
  v8.bytecode_array_writer, v8.compiler, v8.contexts, v8.dictionary, v8.execution, v8.globals, v8.js_objects, v8.map,
    v8.object_,
  v8.roots, v8.string_, v8.bigint;

{ --- texts --- }

{ without functions being called: undefined if it is not simply there }
function DataProperty(V, Name: TTagged): TTagged;
var
  P: TOwnProperty;
begin
  while (V <> NullValue) and IsReceiver(V) and (TypeOf(V) <> TInstanceType.JS_PROXY) do
  begin
    if GetOwn(V, KeyOfName(Name), P) then
    begin
      if P.Kind = TPropertyKind.kData then
        Exit(P.Value);
      if P.Kind = TPropertyKind.kNative then
        Exit(ValueOfProperty(V, P, KeyOfName(Name), V));
      Exit(UndefinedValue);
    end;
    V := MapOf(V).Prototype;
  end;
  Result := UndefinedValue;
end;

function TextBetween(First: PAnsiChar; Middle: TTagged; Last: PAnsiChar): TTagged;
var
  B: TStringBuilder;
begin
  B.Init;
  B.AddAscii(First);
  B.AddString(Middle);
  B.AddAscii(Last);
  Result := B.Finish;
end;

function DescribeSymbol(V: TTagged): TTagged;
var
  D: TTagged;
  B: TStringBuilder;
begin
  D := PSymbol(At(V)).Description;
  if PSymbol(At(V)).Flags and kSymbolIsPrivateName <> 0 then
    Exit(D);
  if not IsString(D) then
    D := EmptyString;
  B.Init;
  B.AddAscii('Symbol(');
  if StringLength(D) > 128 then
  begin
    B.AddPart(D, 0, 56);
    B.AddAscii('...<omitted>...');
    B.AddPart(D, StringLength(D) - 56, StringLength(D));
  end
  else
    B.AddString(D);
  B.AddAscii(')');
  Result := B.Finish;
end;

function JoinErrorText(Name, Message: TTagged): TTagged;
var
  B: TStringBuilder;
begin
  if StringLength(Name) = 0 then
    Exit(Message);
  if StringLength(Message) = 0 then
    Exit(Name);
  B.Init;
  B.AddString(Name);
  B.AddAscii(': ');
  B.AddString(Message);
  Result := B.Finish;
end;

function NoSideEffectsToString(V: TTagged): TTagged;
var
  F, Tag: TTagged;
  B: TStringBuilder;
begin
  if IsSmi(V) or IsNumber(V) then
    Exit(NumberToString(V));
  if IsString(V) then
    Exit(V);
  case TypeOf(V) of
    TInstanceType.ODDBALL:
      Exit(POddball(At(V)).ToString);
    TInstanceType.BIGINT:
      Exit(BigIntToString(V));
    TInstanceType.SYMBOL:
      Exit(DescribeSymbol(V));
  end;
  if not IsReceiver(V) then
    Exit(AsciiString('[object Unknown]'));
  if TypeOf(V) = TInstanceType.JS_PROXY then
  begin
    while HasType(V, TInstanceType.JS_PROXY) do
      V := PJSProxy(At(V)).Target;
    if not IsReceiver(V) then
      Exit(AsciiString('[object Object]'));
    Exit(NoSideEffectsToString(V));
  end;
  if TypeOf(V) in [TInstanceType.JS_FUNCTION, TInstanceType.JS_BOUND_FUNCTION] then
  begin
    Result := FunctionSource(V);
    if StringLength(Result) > 128 then
    begin
      B.Init;
      B.AddPart(Result, 0, 111);
      B.AddAscii('...<omitted>...');
      B.AddPart(Result, StringLength(Result) - 2, StringLength(Result));
      Result := B.Finish;
    end;
    Exit;
  end;
  F := DataProperty(V, Str[sToString]);
  if IsErrorObject(V) or (F = Native(TNativeSlot.sErrorToString)) then
  begin
    F := DataProperty(V, Str[sName]);
    if F = UndefinedValue then
      F := Str[sError]
    else
      F := NoSideEffectsToString(F);
    Tag := DataProperty(V, Str[sMessage]);
    if Tag = UndefinedValue then
      Tag := EmptyString
    else
      Tag := NoSideEffectsToString(Tag);
    Exit(JoinErrorText(F, Tag));
  end;
  if F = Native(TNativeSlot.sObjectToString) then
  begin
    F := DataProperty(V, Str[sConstructor]);
    if IsReceiver(F) and (TypeOf(F) in [TInstanceType.JS_FUNCTION, TInstanceType.JS_BOUND_FUNCTION]) then
    begin
      F := FunctionName(F);
      if StringLength(F) > 0 then
        Exit(TextBetween('#<', F, '>'));
    end;
  end;
  Tag := DataProperty(V, Sym[yToStringTag]);
  if not IsString(Tag) then
    case TypeOf(V) of
      TInstanceType.JS_ARRAY: Tag := AsciiString('Array');
      TInstanceType.JS_ARGUMENTS_OBJECT: Tag := AsciiString('Arguments');
      TInstanceType.JS_DATE: Tag := AsciiString('Date');
      TInstanceType.JS_REG_EXP: Tag := AsciiString('RegExp');
      TInstanceType.JS_PRIMITIVE_WRAPPER:
        if IsNumber(PJSPrimitiveWrapper(At(V)).Value) then
          Tag := AsciiString('Number')
        else if IsBoolean(PJSPrimitiveWrapper(At(V)).Value) then
          Tag := AsciiString('Boolean')
        else
          Tag := AsciiString('String');
    else
      Tag := AsciiString('Object');
    end;
  Result := TextBetween('[object ', Tag, ']');
end;

function MessageText(Template: TMessageTemplate): PAnsiChar;
begin
  Result := kMessages[Template];
end;

function FormatMessage(Template: TMessageTemplate; A, B, C: TTagged): TTagged;
var
  P: PAnsiChar;
  Arguments: array[0..2] of TTagged;
  Index: LongInt;
  Text: TStringBuilder;
begin
  Arguments[0] := A;
  Arguments[1] := B;
  Arguments[2] := C;
  Index := 0;
  Text.Init(64);
  P := kMessages[Template];
  while P^ <> #0 do
  begin
    if P^ <> '%' then
      Text.AddChar(Ord(P^))
    else if P[1] = '%' then
    begin
      Text.AddChar(Ord('%'));
      Inc(P);
    end
    else
    begin
      if Index <= High(Arguments) then
        if Arguments[Index] = kNoArgument then
          Text.AddAscii('undefined')
        else
          Text.AddString(NoSideEffectsToString(Arguments[Index]));
      Inc(Index);
    end;
    Inc(P);
  end;
  Result := Text.Finish;
end;

function DescribeValue(V: TTagged): TTagged;
var
  B: TStringBuilder;
begin
  B.Init;
  B.AddString(ObjectTypeOf(V));
  if IsString(V) then
  begin
    B.AddAscii(' "');
    if StringLength(V) <= 100 then
      B.AddString(V)
    else
    begin
      B.AddPart(V, 0, 100);
      B.AddAscii('<...>');
    end;
    B.AddAscii('"');
  end
  else if (V = NullValue) or IsBoolean(V) or IsNumber(V) then
  begin
    B.AddAscii(' ');
    B.AddString(NoSideEffectsToString(V));
  end;
  Result := B.Finish;
end;

{ --- error objects --- }

procedure ThrowTargetNonFunction(Method: PAnsiChar; V: TTagged);
var
  Kind: TTagged;
begin
  if IsNullOrUndefined(V) then
    Kind := ToString(V)
  else
  begin
    Kind := ObjectTypeOf(V);
    if Kind = Str[sObject] then
      Kind := AsciiString('an object')
    else
      Kind := Concat(AsciiString('a '), Kind);
  end;
  ThrowTypeError(TMessageTemplate.kTargetNonFunction, AsciiString(Method), V, Kind);
end;

function IsErrorObject(V: TTagged): Boolean;
begin
  Result := HasType(V, TInstanceType.JS_ERROR);
end;

function ErrorFunction(Kind: TErrorKind): TTagged;
const
  kSlots: array[TErrorKind] of TNativeSlot = (TNativeSlot.sErrorFunction, TNativeSlot.sEvalErrorFunction,
    TNativeSlot.sRangeErrorFunction, TNativeSlot.sReferenceErrorFunction, TNativeSlot.sSyntaxErrorFunction,
    TNativeSlot.sTypeErrorFunction, TNativeSlot.sURIErrorFunction, TNativeSlot.sAggregateErrorFunction,
      TNativeSlot.sSuppressedErrorFunction);
begin
  Result := Native(kSlots[Kind]);
end;

procedure CaptureErrorStack(Error, SkipUntil: TTagged);
var
  Limit: TTagged;
  Count: Double;
begin
  Limit := DataProperty(Native(TNativeSlot.sErrorFunction), Str[sStackTraceLimit]);
  if not IsNumber(Limit) then
    Exit;
  Count := NumberValue(Limit);
  if not (Count >= 0) then
    Count := 0;
  if Count > 200 then
    Count := 200;
  SetOwnProperty(Error, KeyOfName(Sym[yErrorStack]), CaptureStack(SkipUntil, Trunc(Count)), kDontEnum);
end;

function ConstructError(Constructor_, NewTarget, Message, Options: TTagged): TTagged;
begin
  if NewTarget = UndefinedValue then
    NewTarget := Constructor_;
  Result := NewObjectFromConstructor(Constructor_, NewTarget);
  SetOwnProperty(Result, KeyOfName(Str[sStack]), Native(TNativeSlot.sErrorStackAccessors), kDontEnum, True);
  if Message <> UndefinedValue then
  begin
    Message := ToString(Message);
    SetOwnProperty(Result, KeyOfName(Str[sMessage]), Message, kDontEnum);
    SetOwnProperty(Result, KeyOfName(Sym[yErrorMessage]), Message, kDontEnum);
  end;
  if IsReceiver(Options) and HasProperty(Options, KeyOfName(Str[sCause])) then
    SetOwnProperty(Result, KeyOfName(Str[sCause]), GetProperty(Options, Str[sCause]), kDontEnum);
end;

function NewError(Kind: TErrorKind; Template: TMessageTemplate; A, B, C: TTagged): TTagged;
var
  F: TTagged;
begin
  F := ErrorFunction(Kind);
  Result := ConstructError(F, F, FormatMessage(Template, A, B, C), UndefinedValue);
  CaptureErrorStack(Result, 0);
end;

procedure ThrowNewError(Kind: TErrorKind; Template: TMessageTemplate; A, B, C: TTagged);
begin
  Throw(NewError(Kind, Template, A, B, C));
end;

procedure ThrowSyntaxErrorAt(Script: TTagged; Start, Stop: LongInt; Template: TMessageTemplate; A, B, C: TTagged);
var
  Error: TTagged;
begin
  Error := NewError(TErrorKind.kSyntaxError, Template, A, B, C);
  SetOwnProperty(Error, KeyOfName(Sym[yErrorMessageObject]), NewArrayOf([Script, Smi(Start), Smi(Stop)]), kDontEnum);
  Throw(Error);
end;

function ErrorText(V: TTagged; PrefersOriginal: Boolean): TTagged;
var
  Name, Message: TTagged;
  P: TOwnProperty;
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString('Error.prototype.toString'), V);
  Name := GetProperty(V, Str[sName]);
  if Name = UndefinedValue then
    Name := Str[sError]
  else
    Name := ToString(Name);
  if PrefersOriginal and GetOwn(V, KeyOfName(Sym[yErrorMessage]), P) then
    Message := P.Value
  else
    Message := GetProperty(V, Str[sMessage]);
  if Message = UndefinedValue then
    Message := EmptyString
  else
    Message := ToString(Message);
  Result := JoinErrorText(Name, Message);
end;

function ErrorToString(V: TTagged): TTagged;
begin
  Result := ErrorText(V, False);
end;

{ --- the stack as a text --- }

procedure AddNumber(var B: TStringBuilder; Value: LongInt);
begin
  B.AddString(NumberToString(Smi(Value)));
end;

procedure AddLocation(var B: TStringBuilder; Shared_: TTagged; Offset: LongInt);
var
  Script, Name: TTagged;
  Position, Line, Column: LongInt;
  P: PScript;
begin
  Script := PSharedFunctionInfo(At(Shared_)).Script;
  if Script = 0 then
  begin
    B.AddAscii('<anonymous>');
    Exit;
  end;
  P := At(Script);
  Name := P.SourceUrl;
  if not IsString(Name) then
    Name := P.Name;
  if not IsString(Name) and (P.EvalFromShared <> 0) then
  begin
    B.AddAscii('eval at ');
    if StringLength(DebugNameOf(P.EvalFromShared)) > 0 then
      B.AddString(DebugNameOf(P.EvalFromShared))
    else
      B.AddAscii('<anonymous>');
    B.AddAscii(' (');
    AddLocation(B, P.EvalFromShared, -SmiValue(P.EvalFromPosition) - 1);
    B.AddAscii('), ');
  end;
  if IsString(Name) and (StringLength(Name) > 0) then
    B.AddString(Name)
  else
    B.AddAscii('<anonymous>');
  { below 0 it is a position }
  if Offset < 0 then
    Position := -Offset - 1
  else
    Position := PositionOfOffset(Shared_, Offset);
  if Position < 0 then
    Exit;
  PositionInScript(Script, Position, Line, Column);
  B.AddAscii(':');
  AddNumber(B, Line + 1);
  B.AddAscii(':');
  AddNumber(B, Column + 1);
end;

function ConstructorNameOf(V: TTagged): TTagged;
begin
  if IsJSFunction(V) then
  begin
    Result := FunctionName(V);
    if StringLength(Result) > 0 then
      Exit;
  end;
  Result := DataProperty(V, Str[sConstructor]);
  if IsReceiver(Result) and IsJSFunction(Result) then
    Result := FunctionName(Result)
  else
    Result := EmptyString;
  if StringLength(Result) = 0 then
    Result := AsciiString('Object');
end;

{ the name under which the function is found in the object, or undefined }
function MethodNameOf(V, F, Name: TTagged): TTagged;
var
  Holder, Keys: TTagged;
  P: TOwnProperty;
  I: LongInt;
begin
  if (StringLength(Name) > 0) and (DataProperty(V, Internalize(Name)) = F) then
    Exit(Name);
  Result := UndefinedValue;
  Holder := V;
  while (Holder <> NullValue) and (TypeOf(Holder) <> TInstanceType.JS_PROXY) do
  begin
    Keys := OwnPropertyKeys(Holder, [TKeyFilter.kStrings]);
    for I := 0 to FixedArray(Keys).Length - 1 do
      if GetOwn(Holder, ToPropertyKey(FixedArray(Keys).Items[I]), P) and (P.Kind = TPropertyKind.kData) and
        (P.Value = F) then
      begin
        { with two names it is not known which one it was }
        if Result <> UndefinedValue then
          Exit(UndefinedValue);
        Result := FixedArray(Keys).Items[I];
      end;
    Holder := MapOf(Holder).Prototype;
  end;
end;

function EndsWithMethodName(Name, Method: TTagged): Boolean;
var
  A, B: TChars;
  Start: LongInt;
begin
  A := Chars(Name);
  B := Chars(Method);
  Start := A.Length - B.Length;
  Result := (Start >= 0) and CharsEqual(A, Start, B, 0, B.Length) and ((Start = 0) or
    (CharAt(A, Start - 1) = Ord('.')) or (CharAt(A, Start - 1) = Ord(' ')));
end;

procedure AddSite(var B: TStringBuilder; Items: PTagged);
var
  F, Shared_, Receiver, Name, Holder, Method: TTagged;
  Flags: LongInt;
  HasName, IsMethod: Boolean;
begin
  F := Items[kSiteFunction];
  Shared_ := JSFunction(F).Shared;
  Receiver := Items[kSiteReceiver];
  Flags := SmiValue(Items[kSiteFlags]);
  if TSharedFlag.kIsEval in PSharedFunctionInfo(At(Shared_)).Flags then
    Name := Str[sEval]
  else
    Name := DebugNameOf(Shared_);
  HasName := StringLength(Name) > 0;
  if Flags and kSiteIsAsync <> 0 then
    B.AddAscii('async ');
  IsMethod := (Flags and (kSiteIsConstruct or kSiteIsAsync) = 0) and (Receiver <> TheHoleValue) and
    not IsNullOrUndefined(Receiver) and not HasType(Receiver, TInstanceType.JS_GLOBAL_PROXY);
  if Flags and kSiteIsConstruct <> 0 then
  begin
    B.AddAscii('new ');
    if not HasName then
      B.AddAscii('<anonymous>')
    else
      B.AddString(Name);
  end
  else if IsMethod then
  begin
    if not IsReceiver(Receiver) then
      Receiver := ToObject(Receiver);
    if HasType(Receiver, TInstanceType.JS_PROXY) then
      Holder := AsciiString('Proxy')
    else
    begin
      Holder := EmptyString;
      if HasType(Receiver, TInstanceType.JS_FUNCTION) then
        Holder := FunctionName(Receiver);
      if StringLength(Holder) = 0 then
        Holder := ConstructorNameOf(Receiver);
    end;
    Method := MethodNameOf(Receiver, F, Name);
    if HasName then
    begin
      if not StringEquals(Holder, Name) and (FindString(Chars(Name), Chars(Str[sDot]), 0) < 0) and
        (FindString(Chars(Name), Chars(SingleCharacters[32]), 0) < 0) then
      begin
        B.AddString(Holder);
        B.AddAscii('.');
      end;
      B.AddString(Name);
      if IsString(Method) and not EndsWithMethodName(Name, Method) then
      begin
        B.AddAscii(' [as ');
        B.AddString(Method);
        B.AddAscii(']');
      end;
    end
    else
    begin
      B.AddString(Holder);
      B.AddAscii('.');
      if IsString(Method) then
        B.AddString(Method)
      else
        B.AddAscii('<anonymous>');
    end;
  end
  else if HasName then
    B.AddString(Name)
  else
  begin
    AddLocation(B, Shared_, SmiValue(Items[kSiteOffset]));
    Exit;
  end;
  B.AddAscii(' (');
  AddLocation(B, Shared_, SmiValue(Items[kSiteOffset]));
  B.AddAscii(')');
end;

function GetErrorStack(Error: TTagged): TTagged;
var
  P: TOwnProperty;
  Sites, Header: TTagged;

  procedure MakeHeader;
  begin
    Header := ErrorText(Error, True);
  end;

  procedure MakeOther;
  begin
    Header := TextBetween('<error: ', ErrorText(CaughtException, True), '>');
  end;

var
  B: TStringBuilder;
  I: LongInt;
begin
  if not GetOwn(Error, KeyOfName(Sym[yErrorStack]), P) then
    Exit(UndefinedValue);
  Sites := P.Value;
  if not HasType(Sites, TInstanceType.FIXED_ARRAY) then
    Exit(Sites);
  { its functions may ask for the stack too }
  P.Slot^ := UndefinedValue;
  if not TryRun(MakeHeader) then
    if not TryRun(MakeOther) then
      Header := AsciiString('<error>');
  B.Init(256);
  B.AddString(Header);
  I := 0;
  while I < FixedArray(Sites).Length do
  begin
    B.AddAscii(#10'    at ');
    AddSite(B, @FixedArray(Sites).Items[I]);
    Inc(I, kSiteSize);
  end;
  Result := B.Finish;
  SetOwnProperty(Error, KeyOfName(Sym[yErrorStack]), Result, kDontEnum);
end;

{ --- places in scripts --- }

function LineEndsOf(Script: TTagged): PFixedArray;
var
  P: PScript;
  C: TChars;
  I, Count: LongInt;
  List: TTagged;
  Pass: Boolean;
begin
  P := At(Script);
  if P.LineEnds <> 0 then
    Exit(FixedArray(P.LineEnds));
  C := Chars(P.Source);
  Result := nil;
  for Pass := False to True do
  begin
    Count := 0;
    for I := 0 to C.Length - 1 do
      case CharAt(C, I) of
        10, 13, $2028, $2029:
          if not ((CharAt(C, I) = 13) and (I + 1 < C.Length) and (CharAt(C, I + 1) = 10)) then
          begin
            if Pass then
              Result.Items[Count] := Smi(I);
            Inc(Count);
          end;
      end;
    if Pass then
      Result.Items[Count] := Smi(C.Length)
    else
    begin
      List := NewFixedArrayOf(Count + 1, Smi(0));
      Result := FixedArray(List);
      P.LineEnds := List;
    end;
  end;
end;

procedure PositionInScript(Script: TTagged; Position: LongInt; out Line, Column: LongInt);
var
  Ends: PFixedArray;
  Low_, High_, Middle: LongInt;
begin
  Ends := LineEndsOf(Script);
  Low_ := 0;
  High_ := Ends.Length - 1;
  while Low_ < High_ do
  begin
    Middle := (Low_ + High_) shr 1;
    if SmiValue(Ends.Items[Middle]) < Position then
      Low_ := Middle + 1
    else
      High_ := Middle;
  end;
  Line := Low_;
  Column := Position;
  if Line > 0 then
    Dec(Column, SmiValue(Ends.Items[Line - 1]) + 1);
end;

function SourceLine(Script: TTagged; Line: LongInt): TTagged;
var
  Ends: PFixedArray;
  First, Last: LongInt;
  Source: TTagged;
begin
  Ends := LineEndsOf(Script);
  if (Line < 0) or (Line >= Ends.Length) then
    Exit(EmptyString);
  First := 0;
  if Line > 0 then
    First := SmiValue(Ends.Items[Line - 1]) + 1;
  Last := SmiValue(Ends.Items[Line]);
  Source := PScript(At(Script)).Source;
  if (Last > First) and (CharCodeAt(Source, Last - 1) = 13) then
    Dec(Last);
  Result := SubString(Source, First, Last);
end;

function PositionOfOffset(Shared_: TTagged; Offset: LongInt): LongInt;
var
  Data: TTagged;
  Positions: PByteArray;
  I: TSourcePositionIterator;
begin
  Result := -1;
  Data := PSharedFunctionInfo(At(Shared_)).FunctionData;
  if (Data = 0) or not HasType(Data, TInstanceType.BYTECODE_ARRAY) then
    Exit;
  Positions := At(PBytecodeArray(At(Data)).Positions);
  I.Init(@Positions.Bytes[0], Positions.Length);
  while not I.IsDone and (I.CodeOffset <= Offset) do
  begin
    Result := I.Position;
    I.Advance;
  end;
end;

function ErrorLocation(Error: TTagged; out Script: TTagged; out Position, Stop: LongInt): Boolean;
var
  P: TOwnProperty;
  F: TTagged;
  I: LongInt;
begin
  Result := False;
  if IsErrorObject(Error) and GetOwn(Error, KeyOfName(Sym[yErrorMessageObject]), P) then
  begin
    Script := FixedArray(P.Value).Items[0];
    Position := SmiValue(FixedArray(P.Value).Items[1]);
    Stop := SmiValue(FixedArray(P.Value).Items[2]);
    Exit(True);
  end;
  if (Error = ThrownValue) and (ThrownFrom <> 0) then
  begin
    Script := PSharedFunctionInfo(At(ThrownFrom)).Script;
    Position := PositionOfOffset(ThrownFrom, ThrownOffset);
    Stop := Position + 1;
    Exit((Script <> 0) and (Position >= 0));
  end;
  if not IsErrorObject(Error) then
    Exit;
  if not GetOwn(Error, KeyOfName(Sym[yErrorStack]), P) or not HasType(P.Value, TInstanceType.FIXED_ARRAY) or
    (FixedArray(P.Value).Length = 0) then
    Exit;
  { the first that is of a script }
  I := 0;
  while I < FixedArray(P.Value).Length do
  begin
    F := JSFunction(FixedArray(P.Value).Items[I + kSiteFunction]).Shared;
    Script := PSharedFunctionInfo(At(F)).Script;
    if Script <> 0 then
    begin
      Position := PositionOfOffset(F, SmiValue(FixedArray(P.Value).Items[I + kSiteOffset]));
      Stop := Position + 1;
      Exit(Position >= 0);
    end;
    Inc(I, kSiteSize);
  end;
end;

function DebugNameOf(Shared_: TTagged): TTagged;
begin
  Result := PSharedFunctionInfo(At(Shared_)).Name;
  if StringLength(Result) = 0 then
    Result := PSharedFunctionInfo(At(Shared_)).InferredName;
end;

function FunctionSource(Function_: TTagged): TTagged;
var
  P: PSharedFunctionInfo;
  Place: TOwnProperty;
  B: TStringBuilder;
  Start: LongInt;
begin
  if HasType(Function_, TInstanceType.JS_FUNCTION) then
  begin
    P := At(JSFunction(Function_).Shared);
    if P.Script <> 0 then
    begin
      { a class is all of it, and not only its constructor }
      if IsClassConstructor(TFunctionKind(P.Kind)) and GetOwn(Function_, KeyOfName(Sym[yClassPositions]), Place) then
        Exit(SubString(PScript(At(P.Script)).Source, SmiValue(FixedArray(Place.Value).Items[0]),
          SmiValue(FixedArray(Place.Value).Items[1])));
      Start := P.FunctionTokenPosition;
      if Start < 0 then
        Start := P.StartPosition;
      Exit(SubString(PScript(At(P.Script)).Source, Start, P.EndPosition));
    end;
  end;
  B.Init;
  B.AddAscii('function ');
  if HasType(Function_, TInstanceType.JS_FUNCTION) then
    B.AddString(PSharedFunctionInfo(At(JSFunction(Function_).Shared)).Name);
  B.AddAscii('() { [native code] }');
  Result := B.Finish;
end;

procedure InitializeMessages;
begin
  ThrowErrorObject := ThrowNewError;
end;

end.
