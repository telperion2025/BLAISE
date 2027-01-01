{ v8.messages - errors: their objects, their texts, and where they come from. After Chromium 150's
  v8/src/execution/messages.*, v8/src/objects/call-site-info.*, and parts of v8/src/objects/objects.cc and
  v8/src/objects/script.*. Copyright 2006-2008 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see licences/v8.txt. }
unit v8.messages;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.isolate, v8.message_template;

var
  { of the interpreter: a FIXED_ARRAY of the functions that run, the innermost first, with the values that
    v8.call_site_info describes. If SkipUntil is a function, they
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
{ PrefersOriginal: the message that it had when it was made }
function ErrorToString(V: TTagged; PrefersOriginal: Boolean = False): TTagged;
function IsErrorObject(V: TTagged): Boolean; inline;
procedure ThrowSyntaxErrorAt(Script: TTagged; Start, Stop: LongInt; Template: TMessageTemplate; A, B, C: TTagged);

{ what stands in a message for a value that is not what it should be }
function DescribeValue(V: TTagged): TTagged;
{ these name what was called or looked at as the script does, if a script did it }
procedure ThrowCalledNonCallable(V: TTagged);
procedure ThrowNotConstructor(V: TTagged);
procedure ThrowNotIterable(V: TTagged);
procedure ThrowSpreadArgError(Template: TMessageTemplate; V: TTagged);
{ a property of undefined or null. Name is 0 if all of them were wanted }
procedure ThrowLoadFromNullish(V, Name: TTagged);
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

procedure InitializeMessages;

implementation

uses
  v8.bigint, v8.bytecode_array_writer, v8.call_printer, v8.call_site_info, v8.compiler, v8.contexts, v8.dictionary,
    v8.elements_kind,
  v8.execution, v8.frames, v8.globals, v8.js_objects, v8.map, v8.object_, v8.roots, v8.string_;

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

{ Middle with something before and after it. }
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

{ Such as Symbol(name). A very long name loses its middle. }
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

{ "TypeError: something", or only one of the two if the other is empty. }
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

{ How a value is shown in an error. It never calls a function of the script, since that could throw in turn or change
  something. }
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
  { For a function its source, or the beginning and the end of it. }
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
      F := AsciiString('Error')
    else
      F := NoSideEffectsToString(F);
    Tag := DataProperty(V, Str[sMessage]);
    if Tag = UndefinedValue then
      Tag := EmptyString
    else
      Tag := NoSideEffectsToString(Tag);
    Exit(JoinErrorText(F, Tag));
  end;
  { If its toString is the usual one, #<Name> says more than [object Object]. }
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
      TInstanceType.JS_TYPED_ARRAY:
        Tag := FunctionName(Native(TNativeSlot(Ord(TNativeSlot.sUint8Array) + Ord(MapOf(V).ElementsKind) -
          Ord(TElementsKind.UINT8_ELEMENTS))));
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

{ Puts the arguments in the places of the % signs. The templates are those of V8. }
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

{ Such as: string "abc", number 5, object. }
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

{ For Reflect.apply and the like, when the first argument is no function. }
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

{ Notes in the error which functions are being called right now. It becomes text only when somebody reads error.stack. }
procedure CaptureErrorStack(Error, SkipUntil: TTagged);
var
  Limit: TTagged;
  Count: Double;
begin
  { A page can say with Error.stackTraceLimit how many it wants. }
  Limit := DataProperty(Native(TNativeSlot.sErrorFunction), Str[sStackTraceLimit]);
  if not IsNumber(Limit) then
  begin
    SetOwnProperty(Error, KeyOfName(Sym[yErrorStack]), UndefinedValue, kDontEnum);
    Exit;
  end;
  Count := NumberValue(Limit);
  if not (Count >= 0) then
    Count := 0;
  if Count > High(LongInt) then
    Count := High(LongInt);
  SetOwnProperty(Error, KeyOfName(Sym[yErrorStack]), CaptureStack(SkipUntil, Trunc(Count)), kDontEnum);
end;

{ What all constructors of errors have in common: the message and the "cause" of the options. }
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

{ An error at a certain place in a script, which is not one that was being executed. }
procedure ThrowSyntaxErrorAt(Script: TTagged; Start, Stop: LongInt; Template: TMessageTemplate; A, B, C: TTagged);
var
  Error: TTagged;
begin
  Error := NewError(TErrorKind.kSyntaxError, Template, A, B, C);
  SetOwnProperty(Error, KeyOfName(Sym[yErrorMessageObject]), NewArrayOf([Script, Smi(Start), Smi(Stop)]), kDontEnum);
  Throw(Error);
end;

{ --- errors about what a script calls --- }

{ where the script is that made the mistake. False if a function of Pascal did it }
function FindSite(IsAboutSpread: Boolean; out Shared_: TTagged; out Position: LongInt; out Site: TCallSite): Boolean;
var
  Frame: TFrameIterator;
begin
  Frame.Init;
  FillChar(Site, SizeOf(Site), 0);
  Site.ErrorPosition := -1;
  Position := -1;
  if Frame.IsDone or (Frame.Base = nil) then
    Exit(False);
  Shared_ := JSFunction(Frame.Function_).Shared;
  Position := PositionOfOffset(Shared_, Frame.Offset);
  Result := (Position >= 0) and FindCallSite(Shared_, Position, IsAboutSpread, Site);
end;

{ The source of what was called, such as "a.b", or if there is none the value. }
function SiteText(const Site: TCallSite; V: TTagged): TTagged;
begin
  if (Site.Text = 0) or (Site.Text = EmptyString) then
    Result := DescribeValue(V)
  else
    Result := Site.Text;
end;

{ "x is not a function". The bytecode does not know what x was called in the script, so the script is parsed once more
  to find that out. }
procedure ThrowCalledNonCallable(V: TTagged);
const
  kTemplates: array[TErrorHint] of TMessageTemplate = (TMessageTemplate.kCalledNonCallable,
    TMessageTemplate.kNotIterable, TMessageTemplate.kNotAsyncIterable, TMessageTemplate.kNotCallableOrIterable,
    TMessageTemplate.kNotCallableOrAsyncIterable);
var
  Site: TCallSite;
  Shared_: TTagged;
  Position: LongInt;
begin
  FindSite(False, Shared_, Position, Site);
  ThrowTypeError(kTemplates[Site.Hint], SiteText(Site, V));
end;

procedure ThrowNotConstructor(V: TTagged);
var
  Site: TCallSite;
  Shared_: TTagged;
  Position: LongInt;
begin
  FindSite(False, Shared_, Position, Site);
  ThrowTypeError(TMessageTemplate.kNotConstructor, SiteText(Site, V));
end;

{ "x is not iterable", for a loop or a spread. }
procedure ThrowNotIterable(V: TTagged);
const
  kTemplates: array[TErrorHint] of TMessageTemplate = (TMessageTemplate.kNotIterableNoSymbolLoad,
    TMessageTemplate.kNotIterable, TMessageTemplate.kNotAsyncIterable, TMessageTemplate.kNotCallableOrIterable,
    TMessageTemplate.kNotCallableOrAsyncIterable);
var
  Site: TCallSite;
  Shared_: TTagged;
  Position: LongInt;
begin
  FindSite(False, Shared_, Position, Site);
  ThrowTypeError(kTemplates[Site.Hint], SiteText(Site, V), Sym[yIterator]);
end;

{ Position is where the message points, or -1 if that is where the script is }
procedure ThrowTypeErrorAt(Shared_: TTagged; Position: LongInt; Template: TMessageTemplate; A, B, C: TTagged);
var
  Error: TTagged;
begin
  if Position < 0 then
    ThrowTypeError(Template, A, B, C);
  Error := NewError(TErrorKind.kTypeError, Template, A, B, C);
  SetOwnProperty(Error, KeyOfName(Sym[yErrorMessageObject]), NewArrayOf([PSharedFunctionInfo(At(Shared_)).Script,
    Smi(Position), Smi(Position + 1)]), kDontEnum);
  Throw(Error);
end;

{ For f(...x) when x cannot be spread out. }
procedure ThrowSpreadArgError(Template: TMessageTemplate; V: TTagged);
var
  Site: TCallSite;
  Shared_: TTagged;
  Position: LongInt;
begin
  FindSite(True, Shared_, Position, Site);
  ThrowTypeErrorAt(Shared_, Site.ErrorPosition, Template, SiteText(Site, V), V, kNoArgument);
end;

{ "Cannot read properties of undefined". Destructuring has messages of its own, which name the property. }
procedure ThrowLoadFromNullish(V, Name: TTagged);
var
  Site: TCallSite;
  Shared_, Property_: TTagged;
  Position: LongInt;
begin
  FindSite(False, Shared_, Position, Site);
  if Site.IsDestructuring then
  begin
    Property_ := Name;
    Position := -1;
    if (Name = 0) and (Site.PropertyName <> 0) then
    begin
      Property_ := Site.PropertyName;
      Position := Site.PropertyPosition;
    end;
    if Property_ = 0 then
      ThrowTypeErrorAt(Shared_, Site.ValuePosition, TMessageTemplate.kNonCoercible, SiteText(Site, V), V, kNoArgument);
    ThrowTypeErrorAt(Shared_, Position, TMessageTemplate.kNonCoercibleWithProperty, Property_, SiteText(Site, V), V);
  end;
  if Name = 0 then
    ThrowTypeError(TMessageTemplate.kNonObjectPropertyLoad, V);
  if Name = Sym[yIterator] then
    ThrowNotIterable(V);
  ThrowTypeError(TMessageTemplate.kNonObjectPropertyLoadWithProperty, V, Name);
end;

{ What Error.prototype.toString returns. With PrefersOriginal the message that the error was made with counts, even if
  the script changed it since. }
function ErrorToString(V: TTagged; PrefersOriginal: Boolean): TTagged;
var
  Name, Message: TTagged;
  P: TOwnProperty;
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, AsciiString('Error.prototype.toString'), V);
  Name := GetProperty(V, Str[sName]);
  if Name = UndefinedValue then
    Name := AsciiString('Error')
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

{ The text of error.stack. It is made with the first reading. }
function GetErrorStack(Error: TTagged): TTagged;
var
  P: TOwnProperty;
begin
  if not IsReceiver(Error) or not GetOwn(Error, KeyOfName(Sym[yErrorStack]), P) then
    Exit(UndefinedValue);
  Result := P.Value;
  if not HasType(Result, TInstanceType.FIXED_ARRAY) then
    Exit;
  Result := FormatStackTrace(Error, Result);
  SetOwnProperty(Error, KeyOfName(Sym[yErrorStack]), Result, kDontEnum);
end;

{ --- places in scripts --- }

{ Where each line of a script ends. This is found out once and kept. The first pass counts, the second one writes. }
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

{ The line and the column, both from 0. }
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

{ The text of a line, without its end. }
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

{ Which place in the source a bytecode belongs to, or -1. }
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

{ Where an error came from: the place that was noted in it, or else the first function of its stack. }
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
  if not IsReceiver(Error) or (TypeOf(Error) = TInstanceType.JS_PROXY) then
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

{ What toString() of a function returns: its source to the letter, or a line that says it is native. }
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
