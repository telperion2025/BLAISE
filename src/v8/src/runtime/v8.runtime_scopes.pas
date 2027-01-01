{ v8.runtime_scopes - variables whose place is only known when a script runs, the objects called arguments, and
  contexts. After Chromium 150's v8/src/runtime/runtime-scopes.cc and v8/src/objects/contexts.cc (Context::Lookup).
  Copyright 2014 the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  licences/v8.txt. }
unit v8.runtime_scopes;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

{ --- contexts --- }

{ its variables are undefined }
function NewContext(ContextType: TInstanceType; ScopeInfo, Previous: TTagged): TTagged;
{ the context this many further out, or 0 if an eval may have added a variable to one of those before it }
function ContextWithoutExtensions(Context: TTagged; Depth: LongInt): TTagged;
{ of a module. CellIndex is above 0 for exports and below for imports }
function ModuleCell(Context: TTagged; CellIndex, Depth: LongInt): PTagged;

{ --- looking for names --- }

{ Receiver is what a function found there is called with }
function LoadLookupSlot(Context, Name: TTagged; IsInsideTypeof: Boolean; out Receiver: TTagged): TTagged;
function StoreLookupSlot(Context, Name, Value: TTagged; IsStrict, IsHoisting: Boolean): TTagged;
function DeleteLookupSlot(Context, Name: TTagged): Boolean;
{ what a script declares. Closure is its function }
procedure DeclareGlobals(Declarations, Closure: TTagged);
{ Value is undefined for a variable }
procedure DeclareEval(Context, Name, Value: TTagged);
{ throws if a variable of the new script is there already }
function NewScriptContext(ScopeInfo: TTagged): TTagged;

{ --- arguments. Base is the frame --- }

function NewSloppyArguments(Base: PTagged): TTagged;
function NewStrictArguments(Base: PTagged): TTagged;
function NewRestParameter(Base: PTagged): TTagged;

implementation

uses
  v8.compiler, v8.contexts, v8.dictionary, v8.frames, v8.globals, v8.ic, v8.isolate, v8.js_objects,
  v8.message_template, v8.messages, v8.object_, v8.roots, v8.scope_info, v8.string_;

{ --- contexts --- }

function NewContext(ContextType: TInstanceType; ScopeInfo, Previous: TTagged): TTagged;
var
  P: PFixedArray;
  Length: LongInt;
begin
  { the scope knows how many variables there are }
  Length := ScopeInfoOf(ScopeInfo).ContextLength;
  { the header takes three places even if the scope has no variables }
  if Length < 3 then
    Length := 3;
  Result := NewFixedArrayOf(Length, UndefinedValue, ContextType);
  P := FixedArray(Result);
  P.Items[kContextScopeInfo] := ScopeInfo;
  P.Items[kContextPrevious] := Previous;
end;

{ the object with variables that an eval added, or 0 }
function ExtensionOf(Context: TTagged): TTagged; inline;
begin
  Result := 0;
  { the first question is quick, and nearly always answers it }
  if (ScopeInfoOf(FixedArray(Context).Items[kContextScopeInfo]).Flags and kScopeHasExtensionSlot <> 0) and
    (TypeOf(Context) in [TInstanceType.FUNCTION_CONTEXT, TInstanceType.BLOCK_CONTEXT]) then
  begin
    Result := FixedArray(Context).Items[kContextExtension];
    { there is room for it, but no eval has used it }
    if Result = UndefinedValue then
      Result := 0;
  end;
end;

{ the parser counted the scopes. That is right as long as no object with variables came between }
function ContextWithoutExtensions(Context: TTagged; Depth: LongInt): TTagged;
begin
  while Depth > 0 do
  begin
    { a with statement may have any name in it }
    if (TypeOf(Context) = TInstanceType.WITH_CONTEXT) or (ExtensionOf(Context) <> 0) then
      Exit(0);
    Context := FixedArray(Context).Items[kContextPrevious];
    Dec(Depth);
  end;
  Result := Context;
end;

{ the first field has what the module exports, and the second what it imports }
function CellOfModule(Module: TTagged; CellIndex: LongInt): PTagged;
var
  Cells: PFixedArray;
begin
  if CellIndex > 0 then
    Cells := FixedArray(PStruct(At(Module)).Fields[0])
  else
    Cells := FixedArray(PStruct(At(Module)).Fields[1]);
  { the numbers begin with 1 and -1 }
  Result := @PFeedbackCell(At(Cells.Items[Abs(CellIndex) - 1])).Value;
end;

function ModuleCell(Context: TTagged; CellIndex, Depth: LongInt): PTagged;
begin
  while Depth > 0 do
  begin
    { goes outwards to the context of the module }
    Context := FixedArray(Context).Items[kContextPrevious];
    Dec(Depth);
  end;
  { the module itself is in the place for extensions }
  Result := CellOfModule(FixedArray(Context).Items[kContextExtension], CellIndex);
end;

{ --- looking for names --- }

{ what Lookup found }
type
  TPlaceKind = (kNowhere,
    { Slot has it }
    kSlot,
    { a property of Holder }
    kProperty);
  TPlace = record
    Kind: TPlaceKind;
    Slot: PTagged;
    Holder: TTagged;
    IsReadOnly, IsSloppyFunctionName, IsWith, IsLexical, NeedsHoleCheck: Boolean;
  { which of those the variable is decides what an assignment does }
  end;

{ in the object of a with statement, unless Symbol.unscopables says no }
function IsVisibleIn(V: TTagged; const Key: TPropertyKey; IsWith: Boolean): Boolean;
var
  Hidden: TTagged;
begin
  { this may call a proxy }
  if not HasProperty(V, Key) then
    Exit(False);
  if not IsWith then
    Exit(True);
  { a property of the object, such as the one of arrays that hides values and keys }
  Hidden := GetProperty(V, Sym[yUnscopables]);
  Result := not IsReceiver(Hidden) or not ToBoolean(GetProperty(Hidden, Key, Hidden));
end;

{ names that the parser made up are never properties }
function NameIsSynthetic(Name: TTagged): Boolean;
begin
  Result := (StringLength(Name) = 0) or (CharCodeAt(Name, 0) = Ord('.')) or (Name = Str[sThis]);
end;

{ the search goes from the innermost scope outwards. With FollowsChains False it stays in Context }
procedure Lookup(Context, Name: TTagged; FollowsChains: Boolean; out Place: TPlace);
var
  ContextType: TInstanceType;
  Info: PScopeInfo;
  Index: LongInt;
  Mode: TVariableMode;
  Found, Extension: TTagged;
  Key: TPropertyKey;
begin
  { nothing until it is found }
  Place.Kind := TPlaceKind.kNowhere;
  Place.Slot := nil;
  Place.Holder := 0;
  Place.IsReadOnly := False;
  Place.IsSloppyFunctionName := False;
  Place.IsWith := False;
  Place.IsLexical := False;
  Place.NeedsHoleCheck := False;
  { names are compared as addresses, so there may be only one string for each }
  Name := Internalize(Name);
  Key := KeyOfName(Name);
  repeat
    ContextType := TypeOf(Context);
    { objects }
    case ContextType of
      TInstanceType.NATIVE_CONTEXT:
        { the outermost one: let and const of all scripts, and then the global object }
        begin
          Found := FindScriptVariable(Name);
          { a script variable: which context, which place, and what kind it is }
          if Found <> 0 then
          begin
            Place.Kind := TPlaceKind.kSlot;
            Place.Slot := @FixedArray(FixedArray(Found).Items[0]).Items[SmiValue(FixedArray(Found).Items[1])];
            Mode := TVariableMode(SmiValue(FixedArray(Found).Items[2]));
            { const cannot be written }
            Place.IsReadOnly := IsImmutableLexicalVariableMode(Mode);
            Place.IsLexical := True;
            { it may be used before its line ran }
            Place.NeedsHoleCheck := True;
            Exit;
          end;
          Extension := FixedArray(Context).Items[Ord(TNativeSlot.sGlobalObject)];
          if not NameIsSynthetic(Name) and HasProperty(Extension, Key) then
          begin
            { var and functions at the top are properties }
            Place.Kind := TPlaceKind.kProperty;
            Place.Holder := Extension;
          end;
          { there is nothing further out }
          Exit;
        end;
      TInstanceType.WITH_CONTEXT:
        begin
          Extension := FixedArray(Context).Items[kContextExtension];
          if not NameIsSynthetic(Name) and IsVisibleIn(Extension, Key, True) then
          begin
            Place.Kind := TPlaceKind.kProperty;
            Place.Holder := Extension;
            Place.IsWith := True;
            { a function that is called by its name gets this object as this }
            Exit;
          end;
        end;
      TInstanceType.FUNCTION_CONTEXT, TInstanceType.BLOCK_CONTEXT:
        begin
          Extension := ExtensionOf(Context);
          { only its own ones: this object has no prototype that a script knows }
          if (Extension <> 0) and (OwnAttributes(Extension, Key) >= 0) then
          begin
            Place.Kind := TPlaceKind.kProperty;
            Place.Holder := Extension;
            Exit;
          end;
        end;
    end;
    { and what the context itself has }
    if ContextType <> TInstanceType.WITH_CONTEXT then
    begin
      Info := ScopeInfoOf(FixedArray(Context).Items[kContextScopeInfo]);
      Index := FindContextSlot(Info, Name, Mode, Place.NeedsHoleCheck);
      if Index >= 0 then
      begin
        Place.Kind := TPlaceKind.kSlot;
        Place.Slot := @FixedArray(Context).Items[Index];
        Place.IsReadOnly := IsImmutableLexicalVariableMode(Mode);
        Place.IsLexical := IsLexicalVariableMode(Mode);
        Exit;
      end;
      { a function expression can call itself by its name, if nothing else has that name }
      if FollowsChains and (ContextType = TInstanceType.FUNCTION_CONTEXT) and (Info.FunctionContextSlot >= 0) and
        (Info.FunctionName = Name) then
      begin
        Place.Kind := TPlaceKind.kSlot;
        Place.Slot := @FixedArray(Context).Items[Info.FunctionContextSlot];
        Place.IsReadOnly := True;
        { an assignment to it is ignored in sloppy mode, and throws in strict mode }
        Place.IsSloppyFunctionName := Info.Flags and kScopeIsStrict = 0;
        Place.NeedsHoleCheck := False;
        Exit;
      end;
      { what a module imports or exports is in cells }
      if ContextType = TInstanceType.MODULE_CONTEXT then
      begin
        Index := FindModuleVariable(Info, Name, Mode);
        if Index <> 0 then
        begin
          Place.Kind := TPlaceKind.kSlot;
          Place.Slot := CellOfModule(FixedArray(Context).Items[kContextExtension], Index);
          { imports are written only by the module they come from }
          Place.IsReadOnly := (Index < 0) or IsImmutableLexicalVariableMode(Mode);
          Place.IsLexical := True;
          Place.NeedsHoleCheck := True;
          Exit;
        end;
      end;
    end;
    { not here, so one further out }
    Context := FixedArray(Context).Items[kContextPrevious];
  until not FollowsChains;
end;

{ reads a variable by its name }
function LoadLookupSlot(Context, Name: TTagged; IsInsideTypeof: Boolean; out Receiver: TTagged): TTagged;
var
  Place: TPlace;
begin
  { a normal function gets undefined }
  Receiver := UndefinedValue;
  Lookup(Context, Name, True, Place);
  case Place.Kind of
    TPlaceKind.kSlot:
      begin
        Result := Place.Slot^;
        { let and const before their line }
        if Result = TheHoleValue then
          ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kNotDefined, Name);
      end;
    TPlaceKind.kProperty:
      begin
        Result := GetProperty(Place.Holder, KeyOfName(Internalize(Name)), Place.Holder);
        { f() inside of with (object) is object.f() }
        if Place.IsWith then
          Receiver := Place.Holder;
      end;
  else
    { typeof x is allowed for a name that nobody has }
    if not IsInsideTypeof then
      ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kNotDefined, Name);
    Result := UndefinedValue;
  end;
end;

{ the innermost one where var puts its variables }
function DeclarationContext(Context: TTagged): TTagged;
begin
  Result := Context;
  while not (TypeOf(Result) in [TInstanceType.NATIVE_CONTEXT, TInstanceType.SCRIPT_CONTEXT,
    TInstanceType.MODULE_CONTEXT, TInstanceType.FUNCTION_CONTEXT]) and
    not ((TypeOf(Result) = TInstanceType.EVAL_CONTEXT) and
    (ScopeInfoOf(FixedArray(Result).Items[kContextScopeInfo]).Flags and kScopeIsStrict <> 0)) and
    not ((TypeOf(Result) = TInstanceType.BLOCK_CONTEXT) and
    (ScopeInfoOf(FixedArray(Result).Items[kContextScopeInfo]).Flags and kScopeIsDeclaration <> 0)) do
    Result := FixedArray(Result).Items[kContextPrevious];
end;

{ writes a variable by its name }
function StoreLookupSlot(Context, Name, Value: TTagged; IsStrict, IsHoisting: Boolean): TTagged;
const
  kThrows: array[Boolean] of TShouldThrow = (TShouldThrow.kDontThrow, TShouldThrow.kThrowOnError);
var
  Place: TPlace;
begin
  if IsHoisting then
    { a function in a block: the variable is where eval declared it }
    Lookup(DeclarationContext(Context), Name, False, Place)
  else
    Lookup(Context, Name, True, Place);
  Result := Value;
  case Place.Kind of
    TPlaceKind.kSlot:
      begin
        { before its line, writing is an error as well }
        if Place.NeedsHoleCheck and (Place.Slot^ = TheHoleValue) then
          ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kNotDefined, Name);
        { a const, or the name of a function }
        if not Place.IsReadOnly then
          Place.Slot^ := Value
        else if not Place.IsSloppyFunctionName or IsStrict then
          ThrowTypeError(TMessageTemplate.kConstAssign, Name);
      end;
    TPlaceKind.kProperty:
      SetProperty(Place.Holder, KeyOfName(Internalize(Name)), Value, Place.Holder, kThrows[IsStrict]);
  else
    if IsStrict then
      { nobody has it: strict mode says so }
      ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kNotDefined, Name);
    { and sloppy mode makes a property of the global object }
    SetProperty(Native(TNativeSlot.sGlobalObject), KeyOfName(Internalize(Name)), Value,
      Native(TNativeSlot.sGlobalObject), TShouldThrow.kDontThrow);
  end;
end;

{ delete x: variables stay, and properties go }
function DeleteLookupSlot(Context, Name: TTagged): Boolean;
var
  Place: TPlace;
begin
  Lookup(Context, Name, True, Place);
  case Place.Kind of
    { a declared variable }
    TPlaceKind.kSlot: Result := False;
    TPlaceKind.kProperty:
      Result := DeleteProperty(Place.Holder, KeyOfName(Internalize(Name)), TShouldThrow.kDontThrow);
  else
    { there is no such name, which is fine }
    Result := True;
  end;
end;

{ let x twice, or let x and var x }
procedure ThrowRedeclaration(Name: TTagged; Kind: TErrorKind);
begin
  ThrowError(Kind, TMessageTemplate.kVarRedeclaration, Name);
end;

{ a property of the global object. A function replaces what is there, and a var leaves it }
procedure DeclareGlobal(Name, Value: TTagged; Attributes: LongInt; IsVar: Boolean; ErrorKind: TErrorKind);
var
  Global: TTagged;
  P: TOwnProperty;
  Key: TPropertyKey;
begin
  { a let of another script has the name }
  if FindScriptVariable(Name) <> 0 then
    ThrowRedeclaration(Name, TErrorKind.kSyntaxError);
  Global := Native(TNativeSlot.sGlobalObject);
  Key := ToPropertyKey(Name);
  { there is a property already }
  if GetOwn(Global, Key, P) then
  begin
    if IsVar then
      { var x does not touch the value }
      Exit;
    { one that cannot be deleted must be a normal one, or the function could not replace it }
    if P.Attributes and kDontDelete <> 0 then
    begin
      if (P.Attributes and (kReadOnly or kDontEnum) <> 0) or (P.Kind = TPropertyKind.kAccessor) then
        ThrowRedeclaration(Name, ErrorKind);
      { it stays as it was, but for its value }
      Attributes := P.Attributes;
    end;
    { a getter goes away, so that the function is a simple value }
    if P.Kind = TPropertyKind.kAccessor then
      DeleteOwn(Global, Key, P);
  end
  { an object that was sealed gets nothing new }
  else if not (TMapFlag.kIsExtensible in MapOf(Global).Flags) then
    ThrowTypeError(TMessageTemplate.kDefineDisallowed, Name);
  SetOwnProperty(Global, Key, Value, Attributes);
end;

{ called before the first line of a script }
procedure DeclareGlobals(Declarations, Closure: TTagged);
var
  I, Attributes: LongInt;
  Items: PTagged;
  Name, Value: TTagged;
  Flags: TSharedFlags;
begin
  Flags := Shared(JSFunction(Closure).Shared).Flags;
  { what var declares cannot be deleted, unlike what an eval declares }
  Attributes := kDontDelete;
  if TSharedFlag.kIsEval in Flags then
    Attributes := kNoAttributes;
  I := 0;
  { three items for each: the name, the function, and the place of its feedback }
  while I < FixedArray(Declarations).Length do
  begin
    Items := @FixedArray(Declarations).Items[I];
    Name := Items[0];
    Value := UndefinedValue;
    { a function has its value at once, while a var is undefined }
    if Items[1] <> TheHoleValue then
    begin
      Value := NewFunction(Items[1], CallerContext, FixedArray(EnsureFeedback(Closure).Items[0]).Items[
        SmiValue(Items[2])]);
    end;
    DeclareGlobal(Name, Value, Attributes, Items[1] = TheHoleValue, TErrorKind.kSyntaxError);
    Inc(I, kDeclarationSize);
  end;
end;

{ what a sloppy eval declares becomes a variable of the function around it }
procedure DeclareEval(Context, Name, Value: TTagged);
var
  Place: TPlace;
  IsVar: Boolean;
  Extension: TTagged;
begin
  Context := DeclarationContext(Context);
  IsVar := Value = UndefinedValue;
  { at the top it is the same as in a script, but it can be deleted }
  if TypeOf(Context) in [TInstanceType.NATIVE_CONTEXT, TInstanceType.SCRIPT_CONTEXT] then
  begin
    DeclareGlobal(Name, Value, kNoAttributes, IsVar, TErrorKind.kTypeError);
    Exit;
  end;
  { only in that one context, as names further out are other variables }
  Lookup(Context, Name, False, Place);
  if Place.Kind <> TPlaceKind.kNowhere then
  begin
    if IsVar then
      { the name is there and keeps its value }
      Exit;
    if Place.Kind = TPlaceKind.kSlot then
    begin
      { a function replaces what a variable had }
      Place.Slot^ := Value;
      Exit;
    end;
    { it was declared by another eval before }
    Extension := Place.Holder;
  end
  { the first new name: now the object for it is needed }
  else if ScopeInfoOf(FixedArray(Context).Items[kContextScopeInfo]).Flags and kScopeHasExtensionSlot <> 0 then
  begin
    Extension := FixedArray(Context).Items[kContextExtension];
    if Extension = UndefinedValue then
    begin
      { without a prototype, so that toString is no variable }
      Extension := NewJSObjectFromMap(Native(TNativeSlot.sObjectNullPrototypeMap));
      FixedArray(Context).Items[kContextExtension] := Extension;
    end;
  end
  else
    { the parameters of a function have a scope where none can be added }
    ThrowError(TErrorKind.kEvalError, TMessageTemplate.kVarNotAllowedInEvalScope, Name);
  SetOwnProperty(Extension, ToPropertyKey(Name), Value, kNoAttributes);
end;

{ let, const and class at the top of a script }
function NewScriptContext(ScopeInfo: TTagged): TTagged;
var
  Info: PScopeInfo;
  Names: PFixedArray;
  I, Attributes: LongInt;
  Name: TTagged;
begin
  Info := ScopeInfoOf(ScopeInfo);
  Names := FixedArray(Info.LocalNames);
  { all are checked first, so that either all are declared or none }
  for I := 0 to Names.Length - 1 do
  begin
    Name := Names.Items[I];
    if FindScriptVariable(Name) <> 0 then
      ThrowRedeclaration(Name, TErrorKind.kSyntaxError);
    { properties that can be deleted may be hidden by let, but others may not }
    if IsLexicalVariableMode(LocalMode(Info, I)) then
    begin
      Attributes := OwnAttributes(Native(TNativeSlot.sGlobalObject), KeyOfName(Name));
      if (Attributes >= 0) and (Attributes and kDontDelete <> 0) then
        ThrowRedeclaration(Name, TErrorKind.kSyntaxError);
    end;
  end;
  Result := NewContext(TInstanceType.SCRIPT_CONTEXT, ScopeInfo, CurrentNativeContext);
  { the hole says that their line has not run yet }
  for I := 0 to Names.Length - 1 do
    if IsLexicalVariableMode(LocalMode(Info, I)) then
      FixedArray(Result).Items[ContextHeaderLength(Info) + I] := TheHoleValue;
  { from now on all scripts see them }
  AddScriptContext(Result);
end;

{ --- arguments --- }

{ in sloppy mode an element of arguments is the same as the parameter, as long as nobody separates them }
function NewSloppyArguments(Base: PTagged): TTagged;
var
  F: PSharedFunctionInfo;
  Count, Mapped, I, Parameter: LongInt;
  Info: PScopeInfo;
  Items, Store: TTagged;
begin
  Result := NewJSObjectFromMap(Native(TNativeSlot.sSloppyArgumentsMap));
  { the fields are length, callee and Symbol.iterator, in the order of the map }
  JSObject(Result).Fields[0] := Smi(FrameArgumentCount(Base));
  JSObject(Result).Fields[1] := Base[kFrameClosure];
  JSObject(Result).Fields[2] := Native(TNativeSlot.sArrayProtoValues);
  Count := FrameArgumentCount(Base);
  { the map gives it no elements }
  if Count = 0 then
    Exit;
  Items := FrameArguments(Base, 0);
  F := Shared(JSFunction(Base[kFrameClosure]).Shared);
  { only those that have a parameter are connected }
  Mapped := F.FormalParameterCount;
  if Mapped > Count then
    Mapped := Count;
  { no parameters, so nothing needs to be connected }
  if Mapped = 0 then
  begin
    JSObject(Result).Elements := Items;
    Exit;
  end;
  { the context, the values, and then where in the context each parameter is }
  Store := NewFixedArrayOf(2 + Mapped, TheHoleValue, TInstanceType.SLOPPY_ARGUMENTS_ELEMENTS);
  FixedArray(Store).Items[0] := Base[kFrameContext];
  FixedArray(Store).Items[1] := Items;
  Info := ScopeInfoOf(F.ScopeInfo);
  { a parameter that no function further in uses is not in a context, and stays the hole }
  for I := 0 to FixedArray(Info.LocalNames).Length - 1 do
  begin
    { which parameter this variable is, or below 0 }
    Parameter := ContextLocalParameter(Info, I);
    if (Parameter < 0) or (Parameter >= Mapped) then
      Continue;
    FixedArray(Store).Items[2 + Parameter] := Smi(ContextHeaderLength(Info) + I);
  end;
  JSObject(Result).Elements := Store;
end;

{ a strict one is only a copy of the arguments }
function NewStrictArguments(Base: PTagged): TTagged;
begin
  Result := NewJSObjectFromMap(Native(TNativeSlot.sStrictArgumentsMap));
  JSObject(Result).Fields[0] := Smi(FrameArgumentCount(Base));
  { reading callee throws }
  JSObject(Result).Fields[1] := Native(TNativeSlot.sStrictArgumentsCallee);
  JSObject(Result).Fields[2] := Native(TNativeSlot.sArrayProtoValues);
  JSObject(Result).Elements := FrameArguments(Base, 0);
end;

{ ...rest: all behind the parameters with names. It is a real array }
function NewRestParameter(Base: PTagged): TTagged;
var
  Items: TTagged;
begin
  Items := FrameArguments(Base, Shared(JSFunction(Base[kFrameClosure]).Shared).FormalParameterCount);
  Result := NewArrayWithElements(Items, FixedArray(Items).Length);
end;

end.
