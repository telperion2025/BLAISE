{ v8.js_objects - objects of scripts and all that can be done with their properties. After Chromium 150's
  v8/src/objects/js-objects.*, objects.*, lookup.*, elements.*, keys.*, js-proxy.h, js-array.*, js-function.*,
  property-descriptor.*, arguments.* and accessors.*. Copyright 2015 the V8 project authors. Pascal version copyright
  (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: a lookup says what the object itself has, and those who ask go from prototype to prototype. }
unit v8.js_objects;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.dictionary, v8.message_template;

type
  { a name, or a number below 4294967295 if Name is 0 }
  TPropertyKey = record
    Name: TTagged;
    Index: LongWord;
  end;

  { of properties whose value is somewhere else }
  TNativeProperty = (kArrayLength, kStringLength, kFunctionLength, kFunctionName, kFunctionPrototype,
    kFunctionArguments, kFunctionCaller, kBoundFunctionLength, kBoundFunctionName, kErrorStack,
    { becomes an ordinary one as soon as somebody wants it, with what ApiHooks.MakeValue says }
    kLazy);

  TPropertyKind = (kNone, kData, kAccessor, kNative);

  { what an object itself has under a key }
  TOwnProperty = record
    Kind: TPropertyKind;
    { of the elements of a typed array: these cannot be changed }
    IsTypedElement: Boolean;
    Attributes: LongInt;
    { ACCESSOR_PAIR or ACCESSOR_INFO if it is not data }
    Value: TTagged;
    { where the value is, or nil if it was made just now }
    Slot: PTagged;
    { the number of the descriptor, or the place in the dictionary }
    Entry: LongInt;
  end;

  { an argument of defineProperty. What is not there is 0, or -1 }
  TPropertyDescriptor = record
    { the hole if there is none, as 0 is a value }
    Value: TTagged;
    { 0 if there is none }
    Getter, Setter: TTagged;
    IsWritable, IsEnumerable, IsConfigurable: ShortInt;
    function IsAccessor: Boolean; inline;
    function IsData: Boolean; inline;
    procedure Clear;
    procedure SetData(AValue: TTagged; Attributes: LongInt);
    procedure SetAccessor(AGetter, ASetter: TTagged; Attributes: LongInt);
  end;

  { what the browser knows about objects of the type JS_SPECIAL_API_OBJECT, and Window about its numbers }
  TApiHooks = record
    { something that is no property of the object itself }
    GetOwn: function(V: TTagged; const Key: TPropertyKey; out Value: TTagged; out Attributes: LongInt): Boolean;
    { These do it, and say in Result_ whether it worked. False if nothing is special about this key }
    SetValue: function(V: TTagged; const Key: TPropertyKey; Value: TTagged): Boolean;
    Define: function(V: TTagged; const Key: TPropertyKey; const D: TPropertyDescriptor; out Result_: Boolean): Boolean;
    Delete: function(V: TTagged; const Key: TPropertyKey; out Result_: Boolean): Boolean;
    { a FIXED_ARRAY of strings, those that are enumerable or all }
    Keys: function(V: TTagged; OnlyEnumerable: Boolean): TTagged;
    { of a property kLazy with this name }
    MakeValue: function(Holder, Name: TTagged): TTagged;
    { of an object whose map has kIsAccessCheckNeeded: 0 if those who run now may use it. Otherwise an ordinary object
      with all the properties of it that they may know of }
    Foreign: function(V: TTagged): TTagged;
    { nobody can give it another one }
    HasFixedPrototype: function(V: TTagged): Boolean;
    { a frame in a foreign window. False if there is none }
    ForeignItem: function(V: TTagged; const Key: TPropertyKey; out Value: TTagged): Boolean;
    { they may not: throws }
    Deny: procedure(V: TTagged);
  end;

  TKeyFilter = (kStrings, kSymbols, kEnumerable);
  TKeyFilters = set of TKeyFilter;

  { whether something that does not work throws }
  TShouldThrow = (kDontThrow, kThrowOnError);

  TIntegrityLevel = (kNonextensible, kSealed, kFrozen);

var
  ApiHooks: TApiHooks;

{ --- keys --- }

function KeyOfName(Name: TTagged): TPropertyKey; inline;
function KeyOfIndex(Index: LongWord): TPropertyKey; inline;
{ above 4294967294 it becomes a name }
function KeyOfNumber(Index: Double): TPropertyKey;
{ any value. May call functions }
function ToPropertyKey(V: TTagged): TPropertyKey;
{ a string or a symbol }
function KeyToValue(const Key: TPropertyKey): TTagged;
function IsPrivateKey(const Key: TPropertyKey): Boolean; inline;

{ --- new objects --- }

function NewJSObjectFromMap(Map: TTagged): TTagged;
{ like Object() }
function NewPlainObject: TTagged;
function NewObjectWithPrototype(Prototype: TTagged): TTagged;
{ like a literal with Count properties }
function ObjectLiteralMap(Count: LongInt): TTagged;
{ of Elements the first Length are its own. It may be longer }
function NewArrayWithElements(Elements: TTagged; Length: LongWord): TTagged;
function NewArray(const Values: array of TTagged): TTagged;
function NewHoleyElements(Length: LongInt): TTagged;
function NewIteratorResult(Value: TTagged; IsDone: Boolean): TTagged;
{ of a constructor for new.target. DefaultPrototype is that of a function of the same page as new.target }
function DerivedMap(Constructor_, NewTarget: TTagged): TTagged;
function NewObjectFromConstructor(Constructor_, NewTarget: TTagged): TTagged;
function InitialMap(Function_: TTagged): TTagged;
function FunctionPrototype(Function_: TTagged): TTagged;
procedure SetFunctionPrototype(Function_, Value: TTagged);
{ NATIVE_CONTEXT of a function, or of what a proxy or bound function is for }
function FunctionRealm(V: TTagged): TTagged;
function FunctionName(Function_: TTagged): TTagged;

{ --- what the standard calls the internal methods. Any object --- }

function GetPrototypeOf(V: TTagged): TTagged;
function SetPrototypeOf(V, Prototype: TTagged; ShouldThrow: TShouldThrow): Boolean;
function IsExtensible(V: TTagged): Boolean;
function PreventExtensions(V: TTagged; ShouldThrow: TShouldThrow): Boolean;
function GetOwnPropertyDescriptor(V: TTagged; const Key: TPropertyKey; out Descriptor: TPropertyDescriptor): Boolean;
function DefineOwnProperty(V: TTagged; const Key: TPropertyKey; const Descriptor: TPropertyDescriptor;
  ShouldThrow: TShouldThrow): Boolean;
function HasProperty(V: TTagged; const Key: TPropertyKey): Boolean;
function GetProperty(V: TTagged; const Key: TPropertyKey; Receiver: TTagged): TTagged; overload;
function SetProperty(V: TTagged; const Key: TPropertyKey; Value, Receiver: TTagged;
  ShouldThrow: TShouldThrow): Boolean; overload;
{ The same of a value that is no object, such as a text or a number. The search begins at its prototype, but a text has
  properties of its own: its length and its characters, and nobody can write those. }
function SetOnPrimitive(V: TTagged; const Key: TPropertyKey; Value: TTagged; ShouldThrow: TShouldThrow): Boolean;
function DeleteProperty(V: TTagged; const Key: TPropertyKey; ShouldThrow: TShouldThrow): Boolean;
{ strings and symbols, in a FIXED_ARRAY }
function OwnPropertyKeys(V: TTagged; Filter: TKeyFilters): TTagged;

{ --- others --- }

{ of an object itself }
function GetProperty(V, Name: TTagged): TTagged; overload; inline;
function GetElement(V: TTagged; Index: LongWord): TTagged; inline;
{ like Set(O, P, V, true) }
procedure PutProperty(V, Name, Value: TTagged); overload; inline;
procedure PutProperty(V: TTagged; const Key: TPropertyKey; Value: TTagged); overload; inline;
function HasOwnProperty(V: TTagged; const Key: TPropertyKey): Boolean;
{ the attributes of an own one, or -1 }
function OwnAttributes(V: TTagged; const Key: TPropertyKey): LongInt;
{ like CreateDataProperty }
function CreateDataProperty(V: TTagged; const Key: TPropertyKey; Value: TTagged; ShouldThrow: TShouldThrow): Boolean;
{ undefined and null become undefined, and what cannot be called throws }
function GetMethod(V: TTagged; const Key: TPropertyKey): TTagged;
function SetIntegrityLevel(V: TTagged; Level: TIntegrityLevel; ShouldThrow: TShouldThrow): Boolean;
function TestIntegrityLevel(V: TTagged; Level: TIntegrityLevel): Boolean;
{ True if nothing but the object itself has keys for a loop with for ... in }
function ArePrototypesNotEnumerable(V: TTagged): Boolean;
{ goes through all prototypes, as for ... in does }
function EnumerableKeys(V: TTagged): TTagged;
{ undefined if for ... in should pass over it now }
function ForInFilter(V, Key: TTagged): TTagged;
{ calls the getter, if it has one }
function ValueOfProperty(Holder: TTagged; const P: TOwnProperty; const Key: TPropertyKey; Receiver: TTagged): TTagged;

{ These know that V is no proxy and has nothing special, or do what is right for what they are }
function GetOwn(V: TTagged; const Key: TPropertyKey; out P: TOwnProperty): Boolean;
{ without what ApiHooks know }
function GetOwnOrdinary(V: TTagged; const Key: TPropertyKey; out P: TOwnProperty): Boolean;
{ it is not there yet. Nobody is asked }
procedure AddProperty(V: TTagged; const Key: TPropertyKey; Value: TTagged; Attributes: LongInt;
  IsAccessor: Boolean = False; Info: TTagged = 0);
procedure DefineProperty(V, Name, Value: TTagged; Attributes: LongInt = kDontEnum); overload; inline;
{ whether it is there or not }
procedure SetOwnProperty(V: TTagged; const Key: TPropertyKey; Value: TTagged; Attributes: LongInt;
  IsAccessor: Boolean = False);
{ Getter and Setter may be 0 if they should stay what they are }
procedure DefineAccessor(V: TTagged; const Key: TPropertyKey; Getter, Setter: TTagged; Attributes: LongInt);
procedure DeleteOwn(V: TTagged; const Key: TPropertyKey; const P: TOwnProperty);
{ it gets a dictionary of its properties }
procedure NormalizeProperties(V: TTagged);
procedure NormalizeElements(V: TTagged);
procedure ReplaceMap(V, Map: TTagged); inline;

{ --- arrays --- }

{ a FIXED_ARRAY, without proxies, holes that prototypes fill, or anything else in the way }
function IsFastArray(V: TTagged): Boolean; inline;
{ True as long as no prototype of arrays has elements }
{ of an array }
function IsLengthWritable(V: TTagged): Boolean;
function ArePrototypesWithoutElements: Boolean;
function ArrayLength(V: TTagged): LongWord; inline;
{ False if some at the end cannot be deleted }
function SetArrayLength(V: TTagged; Length: LongWord): Boolean;
{ makes room for elements of a fast array up to this many }
procedure EnsureCapacity(V: TTagged; Capacity: LongInt);
procedure ArrayPush(V, Value: TTagged);
function NumberFromUInt32(Value: LongWord): TTagged; inline;
function IsArray(V: TTagged): Boolean;

{ --- proxies --- }

function NewProxy(Target, Handler: TTagged): TTagged;
{ from an object, as defineProperty has it, and back }
procedure ToPropertyDescriptor(V: TTagged; out Descriptor: TPropertyDescriptor);
function FromPropertyDescriptor(const Descriptor: TPropertyDescriptor): TTagged;

implementation

uses
  v8.roots, v8.heap, v8.isolate, v8.map, v8.string_, v8.contexts, v8.execution, v8.object_, v8.js_array_buffer,
  v8.messages, v8.js_modules, v8.compiler, v8.globals, v8.elements_kind;

const
  { one that is so far behind the end makes a dictionary of the elements }
  kMaximumGap = 1024;
  { Below that many elements nobody counts how many are in use: a sparse array costs little then. }
  kMaximumUncheckedLength = 500;
  { V8 calls itself for the target of a proxy, so its stack is full after about as many }
  kMaximumProxyDepth = 100000;

{ Most operations exist in two forms: strict code wants an exception when something is not allowed, and all other code
  just goes on. The answer is always False. }
function Fail(ShouldThrow: TShouldThrow; Template: TMessageTemplate; A: TTagged = kNoArgument;
  B: TTagged = kNoArgument; C: TTagged = kNoArgument): Boolean;
begin
  if ShouldThrow = TShouldThrow.kThrowOnError then
    ThrowTypeError(Template, A, B, C);
  Result := False;
end;

{ --- keys --- }

function KeyOfName(Name: TTagged): TPropertyKey;
begin
  Result.Name := Name;
  Result.Index := 0;
end;

function KeyOfIndex(Index: LongWord): TPropertyKey;
begin
  Result.Name := 0;
  Result.Index := Index;
end;

{ Numbers that are no index of an array are ordinary names, written as JavaScript writes numbers. }
function KeyOfNumber(Index: Double): TPropertyKey;
begin
  if (Index >= 0) and (Index < kMaxUInt32) then
    Result := KeyOfIndex(Trunc(Index))
  else
    Result := KeyOfName(Internalize(NumberToString(NewNumber(Index))));
end;

{ What stands in brackets behind an object becomes a key: an index if it looks like one, also as a string, and otherwise
  a symbol or a string of which there is only one. An object is asked for a primitive value first, which may call
  functions of the script. }
function ToPropertyKey(V: TTagged): TPropertyKey;
var
  Number: Double;
begin
  Result.Index := 0;
  if IsSmi(V) then
  begin
    if SmiValue(V) >= 0 then
      Exit(KeyOfIndex(SmiValue(V)));
    Exit(KeyOfName(Internalize(NumberToString(V))));
  end;
  case TypeOf(V) of
    TInstanceType.INTERNALIZED_ONE_BYTE_STRING..TInstanceType.THIN_TWO_BYTE_STRING:
      if AsArrayIndex(V, Result.Index) then
        Result.Name := 0
      else
        Result.Name := Internalize(V);
    TInstanceType.SYMBOL:
      Result.Name := V;
    TInstanceType.HEAP_NUMBER:
      begin
        Number := NumberValue(V);
        if (Number >= 0) and (Number < kMaxUInt32) and (Frac(Number) = 0) then
          Result := KeyOfIndex(Trunc(Number))
        else
          Result.Name := Internalize(NumberToString(V));
      end;
    TInstanceType.ODDBALL:
      Result.Name := POddball(At(V)).ToString;
  else
    if IsReceiver(V) then
      Result := ToPropertyKey(ToPrimitive(V, TPrimitiveHint.kString))
    else
      Result := ToPropertyKey(ToString(V));
  end;
end;

{ Scripts see all keys as strings or symbols, also the indices. }
function KeyToValue(const Key: TPropertyKey): TTagged;
begin
  if Key.Name <> 0 then
    Result := Key.Name
  else
    Result := NumberToString(NumberFromUInt32(Key.Index));
end;

{ Names with a hash in front, of classes. Proxies never hear of them. }
function IsPrivateKey(const Key: TPropertyKey): Boolean;
begin
  Result := (Key.Name <> 0) and (TypeOf(Key.Name) = TInstanceType.SYMBOL) and
    (PSymbol(At(Key.Name)).Flags and kSymbolIsPrivate <> 0);
end;

{ --- TPropertyDescriptor --- }

{ Getter or setter is there, if only as undefined; 0 means that the script has said nothing. }
function TPropertyDescriptor.IsAccessor: Boolean;
begin
  Result := (Getter <> 0) or (Setter <> 0);
end;

function TPropertyDescriptor.IsData: Boolean;
begin
  Result := (Value <> TheHoleValue) or (IsWritable >= 0);
end;

{ Nothing was said: the hole for the value, 0 for the functions and -1 for the flags. }
procedure TPropertyDescriptor.Clear;
begin
  Value := TheHoleValue;
  Getter := 0;
  Setter := 0;
  IsWritable := -1;
  IsEnumerable := -1;
  IsConfigurable := -1;
end;

procedure TPropertyDescriptor.SetData(AValue: TTagged; Attributes: LongInt);
begin
  Value := AValue;
  Getter := 0;
  Setter := 0;
  IsWritable := Ord(Attributes and kReadOnly = 0);
  IsEnumerable := Ord(Attributes and kDontEnum = 0);
  IsConfigurable := Ord(Attributes and kDontDelete = 0);
end;

procedure TPropertyDescriptor.SetAccessor(AGetter, ASetter: TTagged; Attributes: LongInt);
begin
  Value := TheHoleValue;
  Getter := AGetter;
  Setter := ASetter;
  IsWritable := -1;
  IsEnumerable := Ord(Attributes and kDontEnum = 0);
  IsConfigurable := Ord(Attributes and kDontDelete = 0);
end;

{ --- new objects --- }

{ All new objects come from here. The map says how large the object is; its fields are undefined at first, and there are
  no elements. }
function NewJSObjectFromMap(Map: TTagged): TTagged;
var
  P: PMap;
  O: PJSObject;
begin
  P := At(Map);
  Result := AllocateRaw(Map, P.InstanceSize);
  O := At(Result);
  O.Elements := EmptyFixedArray;
  if TMapFlag.kIsDictionaryMap in P.Flags then
    O.Properties := NewDictionary(TInstanceType.NAME_DICTIONARY, 2)
  else
    O.Properties := EmptyFixedArray;
end;

{ Maps for objects that are written with braces in a script. There is one for each number of properties, so that all
  objects that grow in the same way share their maps from the beginning. }
function ObjectLiteralMap(Count: LongInt): TTagged;
var
  Cache: PFixedArray;
begin
  if Count > kMaximumLiteralFields then
    Count := kMaximumLiteralFields;
  Cache := FixedArray(Native(TNativeSlot.sObjectLiteralMaps));
  Result := Cache.Items[Count];
  if Result = UndefinedValue then
  begin
    Result := NewMap(TInstanceType.JS_OBJECT, kJSObjectHeaderSize, Count, Native(TNativeSlot.sObjectPrototype));
    PMap(At(Result)).ConstructorOrBackPointer := Native(TNativeSlot.sObjectFunction);
    PMap(At(Result)).NativeContext := CurrentNativeContext;
    Cache.Items[Count] := Result;
  end;
end;

function NewPlainObject: TTagged;
begin
  Result := NewJSObjectFromMap(ObjectLiteralMap(4));
end;

{ As Object.create makes them. The map is kept with the prototype, as many objects of the same kind usually follow. }
function NewObjectWithPrototype(Prototype: TTagged): TTagged;
var
  Info: PPrototypeInfo;
  Map: PMap;
begin
  if Prototype = NullValue then
    Exit(NewJSObjectFromMap(Native(TNativeSlot.sObjectNullPrototypeMap)));
  if Prototype = Native(TNativeSlot.sObjectPrototype) then
    Exit(NewPlainObject);
  { An object that serves as a prototype has a map of its own, where notes about it can be kept. }
  MakePrototypeMap(Prototype);
  Map := MapOf(Prototype);
  if Map.PrototypeInfo = 0 then
    Map.PrototypeInfo := NewStruct(TInstanceType.PROTOTYPE_INFO);
  Info := At(Map.PrototypeInfo);
  if Info.ObjectCreateMap = 0 then
  begin
    Info.ObjectCreateMap := NewMap(TInstanceType.JS_OBJECT, kJSObjectHeaderSize, 4, Prototype);
    PMap(At(Info.ObjectCreateMap)).ConstructorOrBackPointer := Native(TNativeSlot.sObjectFunction);
  end;
  Result := NewJSObjectFromMap(Info.ObjectCreateMap);
end;

function NewArrayWithElements(Elements: TTagged; Length: LongWord): TTagged;
begin
  Result := NewJSObjectFromMap(InitialMap(Native(TNativeSlot.sArrayFunction)));
  JSObject(Result).Elements := Elements;
  PJSArray(At(Result)).Length := NumberFromUInt32(Length);
end;

function NewArray(const Values: array of TTagged): TTagged;
begin
  Result := NewArrayWithElements(NewArrayOf(Values), Length(Values));
end;

{ Places that are not in use have the hole, which no script ever sees. }
function NewHoleyElements(Length: LongInt): TTagged;
begin
  if Length = 0 then
    Result := EmptyFixedArray
  else
    Result := NewFixedArrayOf(Length, TheHoleValue);
end;

{ An object with the two properties value and done. Their places are always the same. }
function NewIteratorResult(Value: TTagged; IsDone: Boolean): TTagged;
begin
  Result := NewJSObjectFromMap(Native(TNativeSlot.sIteratorResultMap));
  JSObject(Result).Fields[0] := Value;
  JSObject(Result).Fields[1] := ToBoolean_(IsDone);
end;

function FunctionName(Function_: TTagged): TTagged;
begin
  if TSharedFlag.kNameShouldPrintAsAnonymous in Shared(JSFunction(Function_).Shared).Flags then
    Result := Str[sAnonymous]
  else
    Result := Shared(JSFunction(Function_).Shared).Name;
end;

{ The property prototype of a function is made when somebody asks for it, because most functions never need it. The slot
  has the hole until then, then the prototype, and as soon as an object was made with new, the map for such objects,
  which knows the prototype. }
function FunctionPrototype(Function_: TTagged): TTagged;
var
  F: PJSFunction;
  Kind: TFunctionKind;
begin
  F := JSFunction(Function_);
  Result := F.PrototypeOrInitialMap;
  if HasType(Result, TInstanceType.MAP) then
    Exit(PMap(At(Result)).Prototype);
  if Result <> TheHoleValue then
    Exit;
  { What it is depends on the function: generators have a common object behind theirs, and only ordinary functions get a
    way back to the function. }
  Kind := TFunctionKind(Shared(F.Shared).Kind);
  if IsAsyncGeneratorFunction(Kind) then
    Result := NewObjectWithPrototype(NativeOf(FunctionRealm(Function_), TNativeSlot.sAsyncGeneratorPrototype))
  else if IsGeneratorFunction(Kind) then
    Result := NewObjectWithPrototype(NativeOf(FunctionRealm(Function_), TNativeSlot.sGeneratorPrototype))
  else
  begin
    Result := NewObjectWithPrototype(NativeOf(FunctionRealm(Function_), TNativeSlot.sObjectPrototype));
    DefineProperty(Result, Str[sConstructor], Function_);
  end;
  F.PrototypeOrInitialMap := Result;
end;

{ A map that was made for the old one is of no use any more. The epoch tells the caches of the interpreter that
  prototypes have changed. }
procedure SetFunctionPrototype(Function_, Value: TTagged);
begin
  if IsReceiver(Value) then
    MakePrototypeMap(Value);
  JSFunction(Function_).PrototypeOrInitialMap := Value;
  Inc(PrototypeEpoch);
end;

{ The map for objects that new makes with this function. }
function InitialMap(Function_: TTagged): TTagged;
var
  F: PJSFunction;
  Prototype: TTagged;
  Count, Size: LongInt;
  Kind: TFunctionKind;
  InstanceType: TInstanceType;
  Default_: TNativeSlot;
begin
  F := JSFunction(Function_);
  Result := F.PrototypeOrInitialMap;
  if HasType(Result, TInstanceType.MAP) then
    Exit;
  InstanceType := TInstanceType.JS_OBJECT;
  Default_ := TNativeSlot.sObjectPrototype;
  Size := kJSObjectHeaderSize;
  Kind := TFunctionKind(Shared(F.Shared).Kind);
  { Room for as many properties as the parser has seen in the constructor, and two more. An object can have more, but
    those are kept apart from it. }
  Count := Shared(F.Shared).ExpectedPropertyCount + 2;
  if IsGeneratorFunction(Kind) then
  begin
    InstanceType := TInstanceType.JS_GENERATOR_OBJECT;
    Default_ := TNativeSlot.sGeneratorPrototype;
    if IsAsyncGeneratorFunction(Kind) then
    begin
      InstanceType := TInstanceType.JS_ASYNC_GENERATOR_OBJECT;
      Default_ := TNativeSlot.sAsyncGeneratorPrototype;
    end;
    Size := SizeOf(TJSGeneratorObject);
    Count := 0;
  end;
  Prototype := FunctionPrototype(Function_);
  if not IsReceiver(Prototype) then
    Prototype := NativeOf(FunctionRealm(Function_), Default_);
  MakePrototypeMap(Prototype);
  if Count > 64 then
    Count := 64;
  Result := NewMap(InstanceType, Size, Count, Prototype);
  PMap(At(Result)).ConstructorOrBackPointer := Function_;
  { if its property is no object, that has to stay }
  if IsReceiver(F.PrototypeOrInitialMap) then
    F.PrototypeOrInitialMap := Result;
end;

{ In which page a function was made. Functions that stand for others are followed to the end. }
function FunctionRealm(V: TTagged): TTagged;
var
  Context: TTagged;
begin
  while True do
    case TypeOf(V) of
      TInstanceType.JS_FUNCTION:
        begin
          Context := JSFunction(V).Context;
          Exit(NativeContextOf(Context));
        end;
      TInstanceType.JS_BOUND_FUNCTION:
        V := PJSBoundFunction(At(V)).Target;
      TInstanceType.JS_PROXY:
        begin
          if PJSProxy(At(V)).Handler = NullValue then
            ThrowTypeError(TMessageTemplate.kProxyRevoked);
          V := PJSProxy(At(V)).Target;
        end;
    else
      Exit(CurrentNativeContext);
    end;
end;

{ The map for an object of a built-in class when new was called with a class that comes from it, or with
  Reflect.construct. Such an object has everything of the built-in class, but another prototype. }
function DerivedMap(Constructor_, NewTarget: TTagged): TTagged;
var
  Prototype, Realm, Other: TTagged;
  I: LongInt;
begin
  if NewTarget = Constructor_ then
    Exit(InitialMap(Constructor_));
  Prototype := GetProperty(NewTarget, Str[sPrototype]);
  { The prototype of that class is no object. Then it is the usual one, but of the page where the class was made. }
  if not IsReceiver(Prototype) then
  begin
    Realm := FunctionRealm(NewTarget);
    Prototype := 0;
    { the same function of the other page }
    for I := Ord(TNativeSlot.sObjectFunction) to Ord(TNativeSlot.sIntlSegmenter) do
      if FixedArray(CurrentNativeContext).Items[I] = Constructor_ then
      begin
        Other := FixedArray(Realm).Items[I];
        Prototype := FunctionPrototype(Other);
        Break;
      end;
    if Prototype = 0 then
      if IsJSFunction(Constructor_) and (Shared(JSFunction(Constructor_).Shared).Script = 0) then
        Prototype := PMap(At(InitialMap(Constructor_))).Prototype
      else
        Prototype := NativeOf(Realm, TNativeSlot.sObjectPrototype);
  end;
  Result := MapWithPrototype(InitialMap(Constructor_), Prototype);
end;

function NewObjectFromConstructor(Constructor_, NewTarget: TTagged): TTagged;
begin
  Result := NewJSObjectFromMap(DerivedMap(Constructor_, NewTarget));
end;

procedure ReplaceMap(V, Map: TTagged);
begin
  JSObject(V).Map := Map;
end;

{ --- native properties --- }

procedure Reconfigure(V: TTagged; const Key: TPropertyKey; const P: TOwnProperty; Value: TTagged; Attributes: LongInt;
  IsAccessor: Boolean; Info: TTagged = 0); forward;

{ Some properties, as the classes of the page on the global object, are only made when a script asks for them. The value
  takes the place of the note that it is to be made. }
function MakeLazyValue(Holder, Info: TTagged): TTagged;
var
  P: TOwnProperty;
  Key: TPropertyKey;
begin
  Key := KeyOfName(PAccessorInfo(At(Info)).Name);
  Result := ApiHooks.MakeValue(Holder, Key.Name);
  { Making it may have put something there already. }
  if GetOwnOrdinary(Holder, Key, P) and (P.Value = Info) then
    Reconfigure(Holder, Key, P, Result, P.Attributes, False);
end;

{ Properties that look like ordinary values to a script, but are read from somewhere within the object. }
function GetNativeProperty(Holder, Info: TTagged): TTagged;
var
  S: PSharedFunctionInfo;
begin
  case TNativeProperty(SmiValue(PAccessorInfo(At(Info)).Id)) of
    TNativeProperty.kArrayLength:
      Result := PJSArray(At(Holder)).Length;
    TNativeProperty.kStringLength:
      Result := Smi(StringLength(PJSPrimitiveWrapper(At(Holder)).Value));
    TNativeProperty.kFunctionLength:
      begin
        S := Shared(JSFunction(Holder).Shared);
        { How many parameters it has is known only after it was compiled, which waits until it is needed. }
        if not (TSharedFlag.kHasBeenCompiled in S.Flags) then
          EnsureCompiled(Holder);
        Result := Smi(S.Length);
      end;
    TNativeProperty.kFunctionName:
      Result := FunctionName(Holder);
    TNativeProperty.kFunctionPrototype:
      Result := FunctionPrototype(Holder);
    TNativeProperty.kErrorStack:
      Result := GetErrorStack(Holder);
    TNativeProperty.kLazy:
      Result := MakeLazyValue(Holder, Info);
  else
    Result := NullValue;
  end;
end;

function NativeId(Info: TTagged): TNativeProperty; inline;
begin
  Result := TNativeProperty(SmiValue(PAccessorInfo(At(Info)).Id));
end;

{ --- elements --- }

{ Small ones fit into the value itself, larger ones need an object. }
function NumberFromUInt32(Value: LongWord): TTagged;
begin
  if Value <= 1073741823 then
    Result := Smi(LongInt(Value))
  else
    Result := NewHeapNumber(Value);
end;

function ArrayLength(V: TTagged): LongWord;
var
  Length: TTagged;
begin
  Length := PJSArray(At(V)).Length;
  if IsSmi(Length) then
    Result := SmiValue(Length)
  else
    Result := LongWord(Trunc(NumberValue(Length)));
end;

{ where the elements are that it has itself: FIXED_ARRAY or NUMBER_DICTIONARY }
function StoreOf(V: TTagged): PTagged; inline;
begin
  Result := @JSObject(V).Elements;
  if TypeOf(Result^) = TInstanceType.SLOPPY_ARGUMENTS_ELEMENTS then
    Result := @FixedArray(Result^).Items[1];
end;

function IsFastStore(Store: TTagged): Boolean; inline;
begin
  Result := PTagged(At(Store))^ = Maps[TInstanceType.FIXED_ARRAY];
end;

{ the variable that an argument is, or nil }
function MappedArgument(V: TTagged; Index: LongWord): PTagged; inline;
var
  E: PFixedArray;
begin
  Result := nil;
  E := FixedArray(JSObject(V).Elements);
  if (E.Map = Maps[TInstanceType.SLOPPY_ARGUMENTS_ELEMENTS]) and (Index < LongWord(E.Length - 2)) and
    (E.Items[Index + 2] <> TheHoleValue) then
    Result := ContextSlot(E.Items[0], SmiValue(E.Items[Index + 2]));
end;

{ From an array of values, one for each index, to a dictionary that has only those in use, each with its attributes.
  That is needed when an index is far away from the others, or when an element is no ordinary one. }
procedure NormalizeElements(V: TTagged);
var
  Slot: PTagged;
  Old: PFixedArray;
  I, Used: LongInt;
begin
  Slot := StoreOf(V);
  if not IsFastStore(Slot^) then
    Exit;
  Old := FixedArray(Slot^);
  Used := 0;
  for I := 0 to Old.Length - 1 do
    if Old.Items[I] <> TheHoleValue then
      Inc(Used);
  Slot^ := NewDictionary(TInstanceType.NUMBER_DICTIONARY, Used);
  for I := 0 to Old.Length - 1 do
    if Old.Items[I] <> TheHoleValue then
      Slot^ := AddIndex(Slot^, I, Old.Items[I], 0);
end;

{ Everything behind the old end is a hole. }
procedure GrowElements(Slot: PTagged; Capacity: LongInt);
var
  Old: PFixedArray;
  New: TTagged;
begin
  Old := FixedArray(Slot^);
  New := NewFixedArrayOf(Capacity, 0);
  Move(Old.Items[0], FixedArray(New).Items[0], Old.Length * kTaggedSize);
  FillDWord(FixedArray(New).Items[Old.Length], Capacity - Old.Length, TheHoleValue);
  Slot^ := New;
end;

{ many places would stay empty }
function ShouldBeDictionary(Store: PFixedArray; Index: LongWord; out Capacity: LongInt): Boolean;
var
  I, Used: LongInt;
begin
  Capacity := 0;
  if Index - LongWord(Store.Length) >= kMaximumGap then
    Exit(True);
  { Half as much again as is needed, so that adding one after the other does not copy each time. Beyond a certain size a
    dictionary is taken if it needs less room, at nine words for each one in use. }
  Capacity := Index + 1 + (Index + 1) shr 1 + 16;
  if Capacity <= kMaximumUncheckedLength then
    Exit(False);
  Used := 0;
  for I := 0 to Store.Length - 1 do
    if Store.Items[I] <> TheHoleValue then
      Inc(Used);
  Result := Int64(Used) * 9 <= Capacity;
end;

{ it has become so full that an array is smaller }
procedure MakeFastIfDense(V: TTagged; Slot: PTagged; Index: LongWord);
var
  D: PFixedArray;
  I, Needed: LongInt;
  Highest, Found: LongWord;
  New: TTagged;
begin
  D := FixedArray(Slot^);
  { asked only when it is about to grow }
  if (SmiValue(D.Items[0]) + SmiValue(D.Items[1]) + 1) * 4 <= (D.Length - kDictionaryHeader) div 3 * 3 then
    Exit;
  if not (TMapFlag.kIsExtensible in MapOf(V).Flags) then
    Exit;
  Highest := Index;
  I := kDictionaryHeader;
  while I < D.Length do
  begin
    if EntryIndex(D, I, Found) then
    begin
      if Found > Highest then
        Highest := Found;
      if SmiValue(D.Items[I + kEntryDetails]) and 15 <> 0 then
        Exit;
    end;
    Inc(I, kDictionaryEntrySize);
  end;
  if Highest >= 50 * 1024 * 1024 then
    Exit;
  Needed := Highest + 1;
  { Less than one of nine would be in use: the dictionary is still the smaller one. }
  if SmiValue(D.Items[0]) * 9 < Needed then
    Exit;
  New := NewFixedArrayOf(Needed, TheHoleValue);
  I := kDictionaryHeader;
  while I < D.Length do
  begin
    if EntryIndex(D, I, Found) then
      FixedArray(New).Items[Found] := D.Items[I + kEntryValue];
    Inc(I, kDictionaryEntrySize);
  end;
  Slot^ := New;
end;

{ Puts in an element that is not there yet, and makes room for it in the way that fits. }
procedure AddElement(V: TTagged; Index: LongWord; Value: TTagged; Attributes: LongInt; IsAccessor: Boolean);
var
  Slot: PTagged;
  Capacity: LongInt;
begin
  NotePrototypeChange(MapOf(V));
  Slot := StoreOf(V);
  if not IsFastStore(Slot^) and (Attributes = 0) and not IsAccessor then
    MakeFastIfDense(V, Slot, Index);
  if IsFastStore(Slot^) then
  begin
    if (Attributes <> 0) or IsAccessor then
      NormalizeElements(V)
    else if Index >= LongWord(FixedArray(Slot^).Length) then
      if ShouldBeDictionary(FixedArray(Slot^), Index, Capacity) then
        NormalizeElements(V)
      else
        GrowElements(Slot, Capacity);
  end;
  if IsFastStore(Slot^) then
    FixedArray(Slot^).Items[Index] := Value
  else
    Slot^ := AddIndex(Slot^, Index, Value, MakeDetails(IsAccessor, Attributes));
  { An array grows with it. }
  if (TypeOf(V) = TInstanceType.JS_ARRAY) and (Index >= ArrayLength(V)) then
    PJSArray(At(V)).Length := NumberFromUInt32(Index + 1);
end;

{ Looks for an element of the object itself. The answer says what it is, and where the value stands, so that writing it
  needs no second search. }
function GetOwnElement(V: TTagged; Index: LongWord; out P: TOwnProperty): Boolean;
var
  O: PJSObject;
  Store: TTagged;
  E: PFixedArray;
  Details: LongInt;
begin
  O := JSObject(V);
  P.Kind := TPropertyKind.kNone;
  P.IsTypedElement := False;
  P.Attributes := 0;
  P.Entry := -1;
  P.Slot := nil;
  Store := O.Elements;
  case TypeOf(V) of
    { Numbers in memory, which are no values yet. }
    TInstanceType.JS_TYPED_ARRAY:
      begin
        P.IsTypedElement := True;
        if Index >= TypedArrayLength(V) then
          Exit(False);
        P.Kind := TPropertyKind.kData;
        P.Value := TypedArrayGet(V, Index);
        Exit(True);
      end;
    { new String has the characters as elements. }
    TInstanceType.JS_PRIMITIVE_WRAPPER:
      if IsString(PJSPrimitiveWrapper(O).Value) and (Index < LongWord(StringLength(PJSPrimitiveWrapper(O).Value))) then
      begin
        P.Kind := TPropertyKind.kData;
        P.Attributes := kReadOnly or kDontDelete;
        P.Value := StringFromCharCode(CharCodeAt(PJSPrimitiveWrapper(O).Value, Index));
        Exit(True);
      end;
    { In old functions the elements of arguments are the same variables as the parameters. }
    TInstanceType.JS_ARGUMENTS_OBJECT:
      if TypeOf(Store) = TInstanceType.SLOPPY_ARGUMENTS_ELEMENTS then
      begin
        P.Slot := MappedArgument(V, Index);
        Store := FixedArray(Store).Items[1];
        if P.Slot <> nil then
        begin
          P.Kind := TPropertyKind.kData;
          P.Value := P.Slot^;
          if not IsFastStore(Store) then
          begin
            P.Entry := FindIndex(Store, Index);
            P.Attributes := DetailsAttributes(SmiValue(FixedArray(Store).Items[P.Entry + kEntryDetails]));
          end;
          Exit(True);
        end;
      end;
  end;
  { All others have an array or a dictionary. }
  E := FixedArray(Store);
  if IsFastStore(Store) then
  begin
    if (Index >= LongWord(E.Length)) or (E.Items[Index] = TheHoleValue) then
      Exit(False);
    P.Kind := TPropertyKind.kData;
    P.Slot := @E.Items[Index];
  end
  else
  begin
    P.Entry := FindIndex(Store, Index);
    if P.Entry < 0 then
      Exit(False);
    Details := SmiValue(E.Items[P.Entry + kEntryDetails]);
    if Details and kAccessorBit <> 0 then
      P.Kind := TPropertyKind.kAccessor
    else
      P.Kind := TPropertyKind.kData;
    P.Attributes := DetailsAttributes(Details);
    P.Slot := @E.Items[P.Entry + kEntryValue];
  end;
  P.Value := P.Slot^;
  Result := True;
end;

{ --- what an object has itself --- }

{ What the details in a map or dictionary say about a property. }
procedure SetKind(var P: TOwnProperty; Details: LongInt); inline;
begin
  P.Attributes := DetailsAttributes(Details);
  if Details and kAccessorBit = 0 then
    P.Kind := TPropertyKind.kData
  else if TypeOf(P.Value) = TInstanceType.ACCESSOR_INFO then
    P.Kind := TPropertyKind.kNative
  else
    P.Kind := TPropertyKind.kAccessor;
end;

{ Objects of the page where a property may be more than what V8 knows, as in a list of nodes or a window with its
  frames. }
function HasHooks(V: TTagged; const Key: TPropertyKey): Boolean; inline;
begin
  Result := (TypeOf(V) = TInstanceType.JS_SPECIAL_API_OBJECT) or ((Key.Name = 0) and
    (TypeOf(V) = TInstanceType.JS_GLOBAL_PROXY) and Assigned(ApiHooks.GetOwn));
end;

{ 0 if it is as any other object }
function ForeignOf(V: TTagged): TTagged; inline;
begin
  Result := 0;
  if (TMapFlag.kIsAccessCheckNeeded in MapOf(V).Flags) and Assigned(ApiHooks.Foreign) then
    Result := ApiHooks.Foreign(V);
end;

{ A window of another site: a script sees only what every site may see. All else does not look empty but throws, except
  for a few names that languages look for by themselves. }
function GetOwnForeign(V, Known: TTagged; const Key: TPropertyKey; out P: TOwnProperty): Boolean;
begin
  if not GetOwnOrdinary(Known, Key, P) then
  begin
    P.Kind := TPropertyKind.kData;
    P.IsTypedElement := False;
    P.Entry := -1;
    P.Attributes := kReadOnly;
    if Key.Name <> 0 then
      P.Attributes := kReadOnly or kDontEnum;
    if not ApiHooks.ForeignItem(V, Key, P.Value) then
      ApiHooks.Deny(V);
  end;
  P.Slot := nil;
  Result := True;
end;

{ Everything goes through here first: other sites, then what the page has as names and numbers, then the properties of
  the object itself. }
function GetOwn(V: TTagged; const Key: TPropertyKey; out P: TOwnProperty): Boolean;
var
  Known: TTagged;
begin
  Known := ForeignOf(V);
  if Known <> 0 then
    Exit(GetOwnForeign(V, Known, Key, P));
  if HasHooks(V, Key) and ApiHooks.GetOwn(V, Key, P.Value, P.Attributes) then
  begin
    P.Kind := TPropertyKind.kData;
    P.IsTypedElement := False;
    P.Slot := nil;
    P.Entry := -1;
    Exit(True);
  end;
  Result := GetOwnOrdinary(V, Key, P);
end;

{ Where the search takes place depends on the map: the global proxy hands on to its page, modules look for their
  exports, and all others have either a dictionary or a list of names in the map. }
function GetOwnOrdinary(V: TTagged; const Key: TPropertyKey; out P: TOwnProperty): Boolean;
var
  Map: PMap;
  Details: LongInt;
  D: PFixedArray;
begin
  Map := MapOf(V);
  if Map.InstanceType <= TInstanceType.JS_GLOBAL_PROXY then
  begin
    if Map.InstanceType = TInstanceType.JS_GLOBAL_PROXY then
    begin
      { The page of this proxy is gone. }
      if Map.Prototype = NullValue then
      begin
        P.Kind := TPropertyKind.kNone;
        P.IsTypedElement := False;
        Exit(False);
      end;
      Exit(GetOwn(Map.Prototype, Key, P));
    end;
    { All that a module exports, as import * gives it. The variables belong to the module, and may have no value yet. }
    if (Map.InstanceType = TInstanceType.JS_MODULE_NAMESPACE) and
      not ((Key.Name <> 0) and (TypeOf(Key.Name) = TInstanceType.SYMBOL)) then
    begin
      P.IsTypedElement := False;
      P.Entry := -1;
      P.Attributes := kDontDelete;
      P.Kind := TPropertyKind.kNone;
      P.Slot := NamespaceSlot(V, KeyToValue(Key));
      if P.Slot = nil then
        Exit(False);
      P.Kind := TPropertyKind.kData;
      P.Value := P.Slot^;
      { it can be written, but not from here }
      P.Slot := nil;
      if P.Value = TheHoleValue then
        ThrowError(TErrorKind.kReferenceError, TMessageTemplate.kAccessedUninitializedVariable, KeyToValue(Key));
      Exit(True);
    end;
  end;
  if Key.Name = 0 then
    Exit(GetOwnElement(V, Key.Index, P));
  P.Kind := TPropertyKind.kNone;
  P.IsTypedElement := False;
  P.Slot := nil;
  { Many properties, or some were deleted: the object has its names in a dictionary of its own. }
  if TMapFlag.kIsDictionaryMap in Map.Flags then
  begin
    P.Entry := FindName(JSObject(V).Properties, Key.Name);
    if P.Entry < 0 then
      Exit(False);
    D := FixedArray(JSObject(V).Properties);
    P.Slot := @D.Items[P.Entry + kEntryValue];
    Details := SmiValue(D.Items[P.Entry + kEntryDetails]);
    { Each global variable has a cell. Compiled code remembers the cell and does not search again. }
    if Map.InstanceType = TInstanceType.JS_GLOBAL_OBJECT then
      P.Slot := @PPropertyCell(At(P.Slot^)).Value;
    P.Value := P.Slot^;
    SetKind(P, Details);
    Exit(True);
  end;
  { The usual case: the map knows the names and says in which field of the object the value is. }
  P.Entry := FindDescriptor(Map, Key.Name);
  if P.Entry < 0 then
    Exit(False);
  D := FixedArray(Map.Descriptors);
  Details := DescriptorDetails(D, P.Entry);
  P.Value := DescriptorValue(D, P.Entry);
  { 0: the value is not the same for all objects with this map, but stands in the object. }
  if P.Value = 0 then
  begin
    P.Slot := FieldSlot(V, Map, Details shr kDetailsShift);
    P.Value := P.Slot^;
  end;
  SetKind(P, Details);
  Result := True;
end;

{ From a map with a list of names to a dictionary of its own. The object gives up what it shares with others. }
procedure NormalizeProperties(V: TTagged);
var
  Map: PMap;
  D: PFixedArray;
  Dictionary, Value: TTagged;
  I, Details: LongInt;
begin
  Map := MapOf(V);
  if TMapFlag.kIsDictionaryMap in Map.Flags then
    Exit;
  D := FixedArray(Map.Descriptors);
  Dictionary := NewDictionary(TInstanceType.NAME_DICTIONARY, Map.OwnDescriptorCount + 2);
  for I := 0 to Map.OwnDescriptorCount - 1 do
  begin
    Details := DescriptorDetails(D, I);
    Value := DescriptorValue(D, I);
    if Value = 0 then
      Value := FieldSlot(V, Map, Details shr kDetailsShift)^;
    Dictionary := AddName(Dictionary, DescriptorKey(D, I), Value, Details and 15);
  end;
  { The fields in the object are not used from now on, and must not keep anything alive. }
  for I := 0 to Map.InObjectCount - 1 do
    FieldSlot(V, Map, I)^ := 0;
  JSObject(V).Map := NormalizedMap(JSObject(V).Map);
  JSObject(V).Properties := Dictionary;
end;

{ Puts in one that is not there yet. Usually another map takes the place of the old one, always the same for the same
  name, so that objects that are made alike have the same maps. }
procedure AddProperty(V: TTagged; const Key: TPropertyKey; Value: TTagged; Attributes: LongInt; IsAccessor: Boolean;
  Info: TTagged);
var
  Map: PMap;
  New, Cell: TTagged;
  Field: LongInt;
begin
  Map := MapOf(V);
  if Map.InstanceType = TInstanceType.JS_GLOBAL_PROXY then
  begin
    AddProperty(Map.Prototype, Key, Value, Attributes, IsAccessor, Info);
    Exit;
  end;
  if Key.Name = 0 then
  begin
    AddElement(V, Key.Index, Value, Attributes, IsAccessor);
    Exit;
  end;
  if not (TMapFlag.kIsDictionaryMap in Map.Flags) then
  begin
    Field := Map.FieldCount;
    { 0 comes back if there are too many properties for a map. }
    New := MapWithProperty(JSObject(V).Map, Key.Name, IsAccessor, Attributes, Info);
    if New <> 0 then
    begin
      MigrateToMap(V, New);
      if Info = 0 then
        FieldSlot(V, At(New), Field)^ := Value;
      Exit;
    end;
    NormalizeProperties(V);
  end;
  { From here on there is a dictionary. }
  if Info <> 0 then
    Value := Info;
  if Map.InstanceType = TInstanceType.JS_GLOBAL_OBJECT then
  begin
    Cell := NewStruct(TInstanceType.PROPERTY_CELL);
    PPropertyCell(At(Cell)).Name := Key.Name;
    PPropertyCell(At(Cell)).Value := Value;
    PPropertyCell(At(Cell)).Details := Smi(MakeDetails(IsAccessor, Attributes));
    Value := Cell;
    Inc(PrototypeEpoch);
  end;
  NotePrototypeChange(MapOf(V));
  JSObject(V).Properties := AddName(JSObject(V).Properties, Key.Name, Value, MakeDetails(IsAccessor, Attributes));
end;

procedure DefineProperty(V, Name, Value: TTagged; Attributes: LongInt);
begin
  AddProperty(V, KeyOfName(Name), Value, Attributes);
end;

{  }
procedure Reconfigure(V: TTagged; const Key: TPropertyKey; const P: TOwnProperty; Value: TTagged; Attributes: LongInt;
  IsAccessor: Boolean; Info: TTagged);
var
  Map: PMap;
  New: TTagged;
  D: PFixedArray;
  Slot: PTagged;
  Details: LongInt;
begin
  Map := MapOf(V);
  if Map.InstanceType = TInstanceType.JS_GLOBAL_PROXY then
  begin
    Reconfigure(Map.Prototype, Key, P, Value, Attributes, IsAccessor, Info);
    Exit;
  end;
  if Key.Name = 0 then
  begin
    if P.IsTypedElement then
      Exit;
    NotePrototypeChange(Map);
    { An element of arguments that is a parameter at the same time: the variable gets the value, too. If it cannot be
      written any more, the two go separate ways. }
    Slot := MappedArgument(V, Key.Index);
    if Slot <> nil then
    begin
      if not IsAccessor then
        Slot^ := Value;
      if IsAccessor or (Attributes and kReadOnly <> 0) then
        FixedArray(JSObject(V).Elements).Items[Key.Index + 2] := TheHoleValue;
    end;
    { An array of values has no place for attributes. }
    if (Attributes <> 0) or IsAccessor then
      NormalizeElements(V);
    Slot := StoreOf(V);
    if IsFastStore(Slot^) then
      FixedArray(Slot^).Items[Key.Index] := Value
    else
    begin
      D := FixedArray(Slot^);
      Details := FindIndex(Slot^, Key.Index);
      D.Items[Details + kEntryValue] := Value;
      D.Items[Details + kEntryDetails] := Smi(SmiValue(D.Items[Details + kEntryDetails]) and not 15 or
        MakeDetails(IsAccessor, Attributes));
    end;
    Exit;
  end;
  if Info <> 0 then
    IsAccessor := True;
  { In a dictionary, the details stand beside the value. }
  if TMapFlag.kIsDictionaryMap in Map.Flags then
  begin
    NotePrototypeChange(Map);
    D := FixedArray(JSObject(V).Properties);
    if Info <> 0 then
      Value := Info;
    if Map.InstanceType = TInstanceType.JS_GLOBAL_OBJECT then
    begin
      Inc(PrototypeEpoch);
      PPropertyCell(At(D.Items[P.Entry + kEntryValue])).Value := Value;
      PPropertyCell(At(D.Items[P.Entry + kEntryValue])).Details := Smi(MakeDetails(IsAccessor, Attributes));
    end
    else
      D.Items[P.Entry + kEntryValue] := Value;
    D.Items[P.Entry + kEntryDetails] := Smi(SmiValue(D.Items[P.Entry + kEntryDetails]) and not 15 or
      MakeDetails(IsAccessor, Attributes));
    Exit;
  end;
  { Otherwise in the map: the object needs another one. }
  New := MapWithDetails(JSObject(V).Map, P.Entry, IsAccessor, Attributes, Info);
  MigrateToMap(V, New);
  if Info = 0 then
  begin
    { what is there still belongs to the old kind }
    Details := DescriptorDetails(FixedArray(PMap(At(New)).Descriptors), P.Entry);
    FieldSlot(V, At(New), Details shr kDetailsShift)^ := Value;
  end;
end;

procedure SetOwnProperty(V: TTagged; const Key: TPropertyKey; Value: TTagged; Attributes: LongInt;
  IsAccessor: Boolean);
var
  P: TOwnProperty;
begin
  if not GetOwn(V, Key, P) then
    AddProperty(V, Key, Value, Attributes, IsAccessor)
  else if P.IsTypedElement then
    TypedArraySet(V, Key.Index, Value)
  else if (P.Kind = TPropertyKind.kData) and not IsAccessor and (P.Attributes = Attributes) and (P.Slot <> nil) then
    P.Slot^ := Value
  else
    Reconfigure(V, Key, P, Value, Attributes, IsAccessor);
end;

{ A getter and a setter for the same name can be given one after the other: the first one stays when the second one
  comes. }
procedure DefineAccessor(V: TTagged; const Key: TPropertyKey; Getter, Setter: TTagged; Attributes: LongInt);
var
  P: TOwnProperty;
begin
  if GetOwn(V, Key, P) and (P.Kind = TPropertyKind.kAccessor) then
  begin
    if Getter = 0 then
      Getter := PAccessorPair(At(P.Value)).Getter;
    if Setter = 0 then
      Setter := PAccessorPair(At(P.Value)).Setter;
  end;
  if Getter = 0 then
    Getter := UndefinedValue;
  if Setter = 0 then
    Setter := UndefinedValue;
  SetOwnProperty(V, Key, NewAccessorPair(Getter, Setter), Attributes, True);
end;

{ P is what GetOwn has found. Whether it may be deleted has been asked before. }
procedure DeleteOwn(V: TTagged; const Key: TPropertyKey; const P: TOwnProperty);
var
  Map: PMap;
  E: PFixedArray;
  Slot: PTagged;
  I: LongInt;
begin
  Map := MapOf(V);
  if Map.InstanceType = TInstanceType.JS_GLOBAL_PROXY then
  begin
    DeleteOwn(Map.Prototype, Key, P);
    Exit;
  end;
  NotePrototypeChange(Map);
  if Key.Name = 0 then
  begin
    { The parameter stays, but arguments has nothing to do with it any more. }
    if MappedArgument(V, Key.Index) <> nil then
      FixedArray(JSObject(V).Elements).Items[Key.Index + 2] := TheHoleValue;
    Slot := StoreOf(V);
    E := FixedArray(Slot^);
    if not IsFastStore(Slot^) then
    begin
      I := FindIndex(Slot^, Key.Index);
      if I >= 0 then
        DeleteEntry(Slot^, I);
      Exit;
    end;
    E.Items[Key.Index] := TheHoleValue;
    { nothing behind it: the rest is not needed }
    if (LongInt(Key.Index) = E.Length - 1) and (Map.InstanceType <> TInstanceType.JS_ARRAY) then
    begin
      I := E.Length - 1;
      while (I > 0) and (E.Items[I - 1] = TheHoleValue) do
        Dec(I);
      if I = 0 then
        Slot^ := EmptyFixedArray;
    end;
    Exit;
  end;
  if not (TMapFlag.kIsDictionaryMap in Map.Flags) then
  begin
    { the one that was added last: back to how it was before }
    if (P.Entry = Map.OwnDescriptorCount - 1) and HasType(Map.ConstructorOrBackPointer, TInstanceType.MAP) and
      (PMap(At(Map.ConstructorOrBackPointer)).OwnDescriptorCount = P.Entry) and
      (PMap(At(Map.ConstructorOrBackPointer)).Prototype = Map.Prototype) and
      (PMap(At(Map.ConstructorOrBackPointer)).Flags = Map.Flags) and
      (PMap(At(Map.ConstructorOrBackPointer)).Descriptors = Map.Descriptors) then
    begin
      if P.Slot <> nil then
        P.Slot^ := 0;
      JSObject(V).Map := Map.ConstructorOrBackPointer;
      Exit;
    end;
    NormalizeProperties(V);
    DeleteEntry(JSObject(V).Properties, FindName(JSObject(V).Properties, Key.Name));
    Exit;
  end;
  if Map.InstanceType = TInstanceType.JS_GLOBAL_OBJECT then
  begin
    { who remembers the cell sees that it is gone }
    PPropertyCell(At(FixedArray(JSObject(V).Properties).Items[P.Entry + kEntryValue])).Value := TheHoleValue;
    Inc(PrototypeEpoch);
  end;
  DeleteEntry(JSObject(V).Properties, P.Entry);
end;

{ --- typed arrays --- }

{  }
function IsNumericName(Name: TTagged): Boolean;
var
  C: LongWord;
begin
  if (TypeOf(Name) = TInstanceType.SYMBOL) or (StringLength(Name) = 0) then
    Exit(False);
  C := CharCodeAt(Name, 0);
  { Quickly: a number begins with a digit, a minus, the I of Infinity or the N of NaN. }
  if not ((C >= 48) and (C <= 57)) and (C <> 45) and (C <> 73) and (C <> 78) then
    Exit(False);
  if StringEquals(Name, InternalizeAscii('-0')) then
    Exit(True);
  Result := StringEquals(NumberToString(NewNumber(StringToNumber(Name))), Name);
end;

{ V is a typed array and Key means an element }
function IsTypedKey(V: TTagged; const Key: TPropertyKey): Boolean; inline;
begin
  Result := (TypeOf(V) = TInstanceType.JS_TYPED_ARRAY) and ((Key.Name = 0) or IsNumericName(Key.Name));
end;

function IsValidTypedIndex(V: TTagged; const Key: TPropertyKey): Boolean; inline;
begin
  Result := (Key.Name = 0) and (Key.Index < TypedArrayLength(V));
end;

{ --- arrays --- }

{ Object.freeze and defineProperty can make it read only, and then nothing can be added. }
function IsLengthWritable(V: TTagged): Boolean;
var
  P: TOwnProperty;
  Map: PMap;
begin
  Map := MapOf(V);
  { This is asked before each element that is added. The length is the first property of every array, and while there is no
    dictionary its map says all about it. }
  if (Map.InstanceType = TInstanceType.JS_ARRAY) and not (TMapFlag.kIsDictionaryMap in Map.Flags) and
    (Map.OwnDescriptorCount > 0) and (DescriptorKey(FixedArray(Map.Descriptors), 0) = Str[sLength]) then
    Exit(DescriptorDetails(FixedArray(Map.Descriptors), 0) and (kReadOnly shl kAttributesShift) = 0);
  Result := GetOwn(V, KeyOfName(Str[sLength]), P) and (P.Attributes and kReadOnly = 0);
end;

{ The question before every shortcut: an ordinary array, whose elements stand one behind the other, and whose holes are
  filled by nobody. }
function IsFastArray(V: TTagged): Boolean;
begin
  Result := (V and 1 <> 0) and (MapOf(V).InstanceType = TInstanceType.JS_ARRAY) and
    IsFastStore(JSObject(V).Elements) and
    (MapOf(V).Prototype = Native(TNativeSlot.sArrayPrototype)) and ArePrototypesWithoutElements;
end;

{ Somebody could have written Array.prototype[3] = 1. Then each hole at 3 would be 1. }
function ArePrototypesWithoutElements: Boolean;
var
  A, O: TTagged;
begin
  A := Native(TNativeSlot.sArrayPrototype);
  O := Native(TNativeSlot.sObjectPrototype);
  Result := (JSObject(A).Elements = EmptyFixedArray) and (JSObject(O).Elements = EmptyFixedArray) and
    (MapOf(A).Prototype = O) and (MapOf(O).Prototype = NullValue);
end;

{ More than asked for, so that it is not needed again for the next one. }
procedure EnsureCapacity(V: TTagged; Capacity: LongInt);
var
  Slot: PTagged;
begin
  Slot := @JSObject(V).Elements;
  if FixedArray(Slot^).Length < Capacity then
    GrowElements(Slot, Capacity + Capacity shr 1 + 16);
end;

procedure ArrayPush(V, Value: TTagged);
var
  Length: LongWord;
  E: PFixedArray;
begin
  Length := ArrayLength(V);
  E := FixedArray(JSObject(V).Elements);
  if IsFastStore(JSObject(V).Elements) and (Length <= LongWord(E.Length)) then
  begin
    EnsureCapacity(V, Length + 1);
    FixedArray(JSObject(V).Elements).Items[Length] := Value;
    PJSArray(At(V)).Length := NumberFromUInt32(Length + 1);
  end
  else
    AddElement(V, Length, Value, 0, False);
end;

{ Cuts off elements or only changes the number. What cannot be deleted stops it, and the length then ends just behind
  that. }
function SetArrayLength(V: TTagged; Length: LongWord): Boolean;
var
  O: PJSArray;
  E: PFixedArray;
  Old, Index: LongWord;
  Entries: PLongInt;
  I, Count: LongInt;
begin
  O := At(V);
  Old := ArrayLength(V);
  Result := True;
  if Length < Old then
  begin
    E := FixedArray(O.Elements);
    if IsFastStore(O.Elements) then
    begin
      if Length = 0 then
        O.Elements := EmptyFixedArray
      else if Length < LongWord(E.Length) then
        { Less than half is left: a smaller array is worth copying. Otherwise only the values go, and the room stays. }
        if Length * 2 + 16 <= LongWord(E.Length) then
          O.Elements := CopyFixedArray(O.Elements, Length, Length)
        else
          FillDWord(E.Items[Length], E.Length - LongInt(Length), TheHoleValue);
    end
    else
    begin
      { In a dictionary, from the last index to the first. }
      Entries := SortedEntries(O.Elements, Count);
      for I := Count - 1 downto 0 do
      begin
        EntryIndex(E, Entries[I], Index);
        if Index < Length then
          Break;
        if DetailsAttributes(SmiValue(E.Items[Entries[I] + kEntryDetails])) and kDontDelete <> 0 then
        begin
          Length := Index + 1;
          Result := False;
          Break;
        end;
        DeleteEntry(O.Elements, Entries[I]);
      end;
      FreeMem(Entries);
      { Nothing is left, so it can be an ordinary array again. }
      if DictionaryCount(O.Elements) = 0 then
        if TMapFlag.kIsExtensible in MapOf(V).Flags then
          O.Elements := EmptyFixedArray;
    end;
  end;
  O.Length := NumberFromUInt32(Length);
end;

{  }
function ToArrayLength(V: TTagged): LongWord;
var
  Number: Double;
begin
  if IsSmi(V) and (SmiValue(V) >= 0) then
    Exit(SmiValue(V));
  { it is asked twice }
  { The standard makes a number of it twice, and scripts can see that through valueOf. }
  Result := ToUInt32(V);
  Number := ToNumberValue(V);
  if Result <> Number then
    ThrowRangeError(TMessageTemplate.kInvalidArrayLength);
end;

{ A proxy counts as an array if its target is one. }
function IsArray(V: TTagged): Boolean;
var
  Depth: LongInt;
begin
  Depth := 0;
  while HasType(V, TInstanceType.JS_PROXY) do
  begin
    Inc(Depth);
    if Depth > kMaximumProxyDepth then
      ThrowRangeError(TMessageTemplate.kStackOverflow);
    if PJSProxy(At(V)).Handler = NullValue then
      ThrowTypeError(TMessageTemplate.kProxyRevoked, Str[sIsArray]);
    V := PJSProxy(At(V)).Target;
  end;
  Result := IsJSArray(V);
end;

{ --- proxies --- }

{ Whether it can be called or used with new depends on its target, and never changes. }
function NewProxy(Target, Handler: TTagged): TTagged;
var
  Map: TTagged;
begin
  if not IsReceiver(Target) or not IsReceiver(Handler) then
    ThrowTypeError(TMessageTemplate.kProxyNonObject);
  if IsConstructor(Target) then
    Map := Native(TNativeSlot.sProxyConstructorMap)
  else if IsCallable(Target) then
    Map := Native(TNativeSlot.sProxyCallableMap)
  else
    Map := Native(TNativeSlot.sProxyMap);
  Result := NewJSObjectFromMap(Map);
  PJSProxy(At(Result)).Target := Target;
  PJSProxy(At(Result)).Handler := Handler;
end;

{ the function of the handler, or undefined }
function Trap(V: TTagged; Name: TRootString; out Handler, Target: TTagged): TTagged;
begin
  CheckStack;
  { looking for the function may revoke the proxy }
  Handler := PJSProxy(At(V)).Handler;
  Target := PJSProxy(At(V)).Target;
  if Handler = NullValue then
    ThrowTypeError(TMessageTemplate.kProxyRevoked, Str[Name]);
  Result := GetMethod(Handler, KeyOfName(Str[Name]));
end;

{ it has the property as it is, or it can still change }
function IsCompatible(IsTargetExtensible: Boolean; const D: TPropertyDescriptor; HasCurrent: Boolean;
  const Current: TPropertyDescriptor): Boolean;
begin
  if not HasCurrent then
    Exit(IsTargetExtensible);
  if Current.IsConfigurable = 0 then
  begin
    if D.IsConfigurable = 1 then
      Exit(False);
    if (D.IsEnumerable >= 0) and (D.IsEnumerable <> Current.IsEnumerable) then
      Exit(False);
    if (D.IsAccessor or D.IsData) and (D.IsAccessor <> Current.IsAccessor) then
      Exit(False);
    if Current.IsAccessor then
    begin
      if (D.Getter <> 0) and (D.Getter <> Current.Getter) then
        Exit(False);
      if (D.Setter <> 0) and (D.Setter <> Current.Setter) then
        Exit(False);
    end
    else if Current.IsWritable = 0 then
    begin
      if D.IsWritable = 1 then
        Exit(False);
      if (D.Value <> TheHoleValue) and not SameValue(D.Value, Current.Value) then
        Exit(False);
    end;
  end;
  Result := True;
end;

{ Fills in what was not said with the usual values. }
procedure CompleteDescriptor(var D: TPropertyDescriptor);
begin
  if D.IsAccessor then
  begin
    if D.Getter = 0 then
      D.Getter := UndefinedValue;
    if D.Setter = 0 then
      D.Setter := UndefinedValue;
  end
  else
  begin
    if D.Value = TheHoleValue then
      D.Value := UndefinedValue;
    if D.IsWritable < 0 then
      D.IsWritable := 0;
  end;
  if D.IsEnumerable < 0 then
    D.IsEnumerable := 0;
  if D.IsConfigurable < 0 then
    D.IsConfigurable := 0;
end;

{ All functions for proxies are built alike. Without a function in the handler the target is asked itself. Otherwise the
  function answers, and then its answer is held against the target: a proxy may tell anything about what can still
  change, but never the opposite of what is fixed for ever. }
function ProxyGetPrototypeOf(V: TTagged): TTagged;
var
  Handler, F, Target: TTagged;
begin
  F := Trap(V, sGetPrototypeOf, Handler, Target);
  if F = UndefinedValue then
    Exit(GetPrototypeOf(Target));
  Result := Call(F, Handler, Target);
  if not IsReceiver(Result) and (Result <> NullValue) then
    ThrowTypeError(TMessageTemplate.kProxyGetPrototypeOfInvalid);
  if IsExtensible(Target) then
    Exit;
  if GetPrototypeOf(Target) <> Result then
    ThrowTypeError(TMessageTemplate.kProxyGetPrototypeOfNonExtensible);
end;

{ False from the function is no error for Reflect.setPrototypeOf, but one for Object.setPrototypeOf. }
function ProxySetPrototypeOf(V, Prototype: TTagged; ShouldThrow: TShouldThrow): Boolean;
var
  Handler, F, Target: TTagged;
begin
  F := Trap(V, sSetPrototypeOf, Handler, Target);
  if F = UndefinedValue then
    Exit(SetPrototypeOf(Target, Prototype, ShouldThrow));
  if not ToBoolean(Call(F, Handler, Target, Prototype)) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kProxyTrapReturnedFalsish, Str[sSetPrototypeOf]));
  if IsExtensible(Target) then
    Exit(True);
  if GetPrototypeOf(Target) <> Prototype then
    ThrowTypeError(TMessageTemplate.kProxySetPrototypeOfNonExtensible);
  Result := True;
end;

{ Here only the truth will do. }
function ProxyIsExtensible(V: TTagged): Boolean;
var
  Handler, F, Target: TTagged;
begin
  F := Trap(V, sIsExtensible, Handler, Target);
  if F = UndefinedValue then
    Exit(IsExtensible(Target));
  Result := ToBoolean(Call(F, Handler, Target));
  if IsExtensible(Target) <> Result then
    ThrowTypeError(TMessageTemplate.kProxyIsExtensibleInconsistent, ToBoolean_(not Result));
end;

function ProxyPreventExtensions(V: TTagged; ShouldThrow: TShouldThrow): Boolean;
var
  Handler, F, Target: TTagged;
begin
  F := Trap(V, sPreventExtensions, Handler, Target);
  if F = UndefinedValue then
    Exit(PreventExtensions(Target, ShouldThrow));
  if not ToBoolean(Call(F, Handler, Target)) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kProxyTrapReturnedFalsish, Str[sPreventExtensions]));
  if IsExtensible(Target) then
    ThrowTypeError(TMessageTemplate.kProxyPreventExtensionsExtensible);
  Result := True;
end;

{ What comes back is an object written by the script, so everything in it has to be looked at. }
function ProxyGetOwnProperty(V: TTagged; const Key: TPropertyKey; out D: TPropertyDescriptor): Boolean;
var
  Handler, F, Target, Returned: TTagged;
  Current: TPropertyDescriptor;
  HasCurrent, CanExtend: Boolean;
begin
  D.Clear;
  F := Trap(V, sGetOwnPropertyDescriptor, Handler, Target);
  if F = UndefinedValue then
    Exit(GetOwnPropertyDescriptor(Target, Key, D));
  Returned := Call(F, Handler, Target, KeyToValue(Key));
  if not IsReceiver(Returned) and (Returned <> UndefinedValue) then
    ThrowTypeError(TMessageTemplate.kProxyGetOwnPropertyDescriptorInvalid, KeyToValue(Key));
  HasCurrent := GetOwnPropertyDescriptor(Target, Key, Current);
  { It says that there is no such property. That is a lie if the target cannot lose it, or may not get new ones. }
  if Returned = UndefinedValue then
  begin
    if not HasCurrent then
      Exit(False);
    if Current.IsConfigurable = 0 then
      ThrowTypeError(TMessageTemplate.kProxyGetOwnPropertyDescriptorUndefined, KeyToValue(Key));
    if not IsExtensible(Target) then
      ThrowTypeError(TMessageTemplate.kProxyGetOwnPropertyDescriptorNonExtensible, KeyToValue(Key));
    Exit(False);
  end;
  CanExtend := IsExtensible(Target);
  ToPropertyDescriptor(Returned, D);
  CompleteDescriptor(D);
  if not IsCompatible(CanExtend, D, HasCurrent, Current) then
    ThrowTypeError(TMessageTemplate.kProxyGetOwnPropertyDescriptorIncompatible, KeyToValue(Key));
  { It says that this will never change. Then it must be so in the target. }
  if D.IsConfigurable = 0 then
  begin
    if not HasCurrent or (Current.IsConfigurable = 1) then
      ThrowTypeError(TMessageTemplate.kProxyGetOwnPropertyDescriptorNonConfigurable, KeyToValue(Key));
    if (D.IsWritable = 0) and (Current.IsWritable = 1) then
      ThrowTypeError(TMessageTemplate.kProxyGetOwnPropertyDescriptorNonConfigurableWritable, KeyToValue(Key));
  end;
  Result := True;
end;

{  }
function ProxyDefineOwnProperty(V: TTagged; const Key: TPropertyKey; const D: TPropertyDescriptor;
  ShouldThrow: TShouldThrow): Boolean;
var
  Handler, F, Target: TTagged;
  Current: TPropertyDescriptor;
  HasCurrent, CanExtend: Boolean;
begin
  F := Trap(V, sDefineProperty, Handler, Target);
  if F = UndefinedValue then
    Exit(DefineOwnProperty(Target, Key, D, ShouldThrow));
  if not ToBoolean(Call(F, Handler, Target, KeyToValue(Key), FromPropertyDescriptor(D))) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kProxyTrapReturnedFalsishFor, Str[sDefineProperty], KeyToValue(Key)));
  { The function has said that it is done. It must be possible, at least. }
  HasCurrent := GetOwnPropertyDescriptor(Target, Key, Current);
  CanExtend := IsExtensible(Target);
  if not HasCurrent then
  begin
    if not CanExtend then
      ThrowTypeError(TMessageTemplate.kProxyDefinePropertyNonExtensible, KeyToValue(Key));
    if D.IsConfigurable = 0 then
      ThrowTypeError(TMessageTemplate.kProxyDefinePropertyNonConfigurable, KeyToValue(Key));
  end
  else
  begin
    if not IsCompatible(CanExtend, D, True, Current) then
      ThrowTypeError(TMessageTemplate.kProxyDefinePropertyIncompatible, KeyToValue(Key));
    if (D.IsConfigurable = 0) and (Current.IsConfigurable = 1) then
      ThrowTypeError(TMessageTemplate.kProxyDefinePropertyNonConfigurable, KeyToValue(Key));
    if (Current.IsWritable = 1) and (Current.IsConfigurable = 0) and (D.IsWritable = 0) then
      ThrowTypeError(TMessageTemplate.kProxyDefinePropertyNonConfigurableWritable, KeyToValue(Key));
  end;
  Result := True;
end;

{ Only a denial can be wrong: a property that exists must not be hidden if it cannot go away. }
function ProxyHas(V: TTagged; const Key: TPropertyKey): Boolean;
var
  Handler, F, Target: TTagged;
  Current: TPropertyDescriptor;
begin
  F := Trap(V, sHas, Handler, Target);
  if F = UndefinedValue then
    Exit(HasProperty(Target, Key));
  Result := ToBoolean(Call(F, Handler, Target, KeyToValue(Key)));
  if not Result and GetOwnPropertyDescriptor(Target, Key, Current) then
  begin
    if Current.IsConfigurable = 0 then
      ThrowTypeError(TMessageTemplate.kProxyHasNonConfigurable, KeyToValue(Key));
    if not IsExtensible(Target) then
      ThrowTypeError(TMessageTemplate.kProxyHasNonExtensible, KeyToValue(Key));
  end;
end;

{ A value that can never change must be given as it is. All others may be anything. }
function ProxyGet(V: TTagged; const Key: TPropertyKey; Receiver: TTagged): TTagged;
var
  Handler, F, Target: TTagged;
  Current: TPropertyDescriptor;
begin
  if IsPrivateKey(Key) then
    Exit(UndefinedValue);
  F := Trap(V, sGet, Handler, Target);
  if F = UndefinedValue then
    Exit(GetProperty(Target, Key, Receiver));
  Result := Call(F, Handler, Target, KeyToValue(Key), Receiver);
  if GetOwnPropertyDescriptor(Target, Key, Current) and (Current.IsConfigurable = 0) then
  begin
    if Current.IsData and (Current.IsWritable = 0) and not SameValue(Result, Current.Value) then
      ThrowTypeError(TMessageTemplate.kProxyGetNonConfigurableData, KeyToValue(Key), Current.Value, Result);
    if Current.IsAccessor and (Current.Getter = UndefinedValue) and (Result <> UndefinedValue) then
      ThrowTypeError(TMessageTemplate.kProxyGetNonConfigurableAccessor, KeyToValue(Key), Result);
  end;
end;

{ The same for writing: the function may not claim that it has changed something that cannot be changed. }
function ProxySet(V: TTagged; const Key: TPropertyKey; Value, Receiver: TTagged; ShouldThrow: TShouldThrow): Boolean;
var
  Handler, F, Target: TTagged;
  Current: TPropertyDescriptor;
begin
  F := Trap(V, sSet, Handler, Target);
  if F = UndefinedValue then
    Exit(SetProperty(Target, Key, Value, Receiver, ShouldThrow));
  if not ToBoolean(Call(F, Handler, Target, KeyToValue(Key), Value, Receiver)) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kProxyTrapReturnedFalsishFor, Str[sSet], KeyToValue(Key)));
  if GetOwnPropertyDescriptor(Target, Key, Current) and (Current.IsConfigurable = 0) then
  begin
    if Current.IsData and (Current.IsWritable = 0) and not SameValue(Value, Current.Value) then
      ThrowTypeError(TMessageTemplate.kProxySetFrozenData, KeyToValue(Key));
    if Current.IsAccessor and (Current.Setter = UndefinedValue) then
      ThrowTypeError(TMessageTemplate.kProxySetFrozenAccessor, KeyToValue(Key));
  end;
  Result := True;
end;

function ProxyDelete(V: TTagged; const Key: TPropertyKey; ShouldThrow: TShouldThrow): Boolean;
var
  Handler, F, Target: TTagged;
  Current: TPropertyDescriptor;
begin
  F := Trap(V, sDeleteProperty, Handler, Target);
  if F = UndefinedValue then
    Exit(DeleteProperty(Target, Key, ShouldThrow));
  if not ToBoolean(Call(F, Handler, Target, KeyToValue(Key))) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kProxyTrapReturnedFalsishFor, Str[sDeleteProperty], KeyToValue(Key)));
  if GetOwnPropertyDescriptor(Target, Key, Current) then
  begin
    if Current.IsConfigurable = 0 then
      ThrowTypeError(TMessageTemplate.kProxyDeletePropertyNonConfigurable, KeyToValue(Key));
    if not IsExtensible(Target) then
      ThrowTypeError(TMessageTemplate.kProxyDeletePropertyNonExtensible, KeyToValue(Key));
  end;
  Result := True;
end;

{ a dictionary with all names of a list as keys. Throws if one is there twice }
function NameSet(List: TTagged; ThrowsIfTwice: Boolean): TTagged;
var
  I: LongInt;
  Name: TTagged;
begin
  Result := NewDictionary(TInstanceType.NAME_DICTIONARY, FixedArray(List).Length);
  for I := 0 to FixedArray(List).Length - 1 do
  begin
    Name := FixedArray(List).Items[I];
    if IsString(Name) then
      Name := Internalize(Name);
    if FindName(Result, Name) >= 0 then
    begin
      if ThrowsIfTwice then
        ThrowTypeError(TMessageTemplate.kProxyOwnKeysDuplicateEntries);
    end
    else
      Result := AddName(Result, Name, TrueValue, 0);
  end;
end;

{ The list of the script must have no name twice, and all that the target cannot lose. If the target gets no new ones,
  it has to be exactly its names. }
function ProxyOwnKeys(V: TTagged): TTagged;
var
  Handler, F, Target, Returned, Found, Own, Name: TTagged;
  I, E, Count: LongInt;
  Length: Double;
  CanExtend: Boolean;
begin
  F := Trap(V, sOwnKeys, Handler, Target);
  if F = UndefinedValue then
    Exit(OwnPropertyKeys(Target, [TKeyFilter.kStrings, TKeyFilter.kSymbols]));
  Returned := Call(F, Handler, Target);
  if not IsReceiver(Returned) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, AsciiString('CreateListFromArrayLike'));
  Length := LengthOfArrayLike(Returned);
  if Length > 50000000 then
    ThrowRangeError(TMessageTemplate.kInvalidArrayLength);
  Result := NewFixedArray(Trunc(Length));
  for I := 0 to FixedArray(Result).Length - 1 do
  begin
    Name := GetElement(Returned, I);
    if not IsName(Name) then
      ThrowTypeError(TMessageTemplate.kNotPropertyName, Name);
    FixedArray(Result).Items[I] := Name;
  end;
  Found := NameSet(Result, True);
  CanExtend := IsExtensible(Target);
  Own := OwnPropertyKeys(Target, [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  Count := 0;
  for I := 0 to FixedArray(Own).Length - 1 do
  begin
    Name := FixedArray(Own).Items[I];
    { This one could be deleted at any time, so the list may leave it out. }
    if CanExtend and (OwnAttributes(Target, ToPropertyKey(Name)) and kDontDelete = 0) then
      Continue;
    if IsString(Name) then
      Name := Internalize(Name);
    E := FindName(Found, Name);
    if E < 0 then
      ThrowTypeError(TMessageTemplate.kProxyOwnKeysMissing, Name);
    Inc(Count);
  end;
  if not CanExtend and (Count <> FixedArray(Result).Length) then
    ThrowTypeError(TMessageTemplate.kProxyOwnKeysNonExtensible);
end;

{ --- the internal methods --- }

{ The object behind the global proxy is not to be seen, so its prototype counts. }
function GetPrototypeOf(V: TTagged): TTagged;
var
  Map: PMap;
begin
  Map := MapOf(V);
  if Map.InstanceType = TInstanceType.JS_PROXY then
    Exit(ProxyGetPrototypeOf(V));
  if ForeignOf(V) <> 0 then
    Exit(NullValue);
  Result := Map.Prototype;
  if (Map.InstanceType = TInstanceType.JS_GLOBAL_PROXY) and (Result <> NullValue) then
    Result := MapOf(Result).Prototype;
end;

{  }
function SetPrototypeOf(V, Prototype: TTagged; ShouldThrow: TShouldThrow): Boolean;
var
  Map: PMap;
  P: TTagged;
begin
  Map := MapOf(V);
  if Map.InstanceType = TInstanceType.JS_PROXY then
    Exit(ProxySetPrototypeOf(V, Prototype, ShouldThrow));
  if ForeignOf(V) <> 0 then
    Exit((Prototype = NullValue) or Fail(ShouldThrow, TMessageTemplate.kImmutablePrototypeSet, V));
  if Map.InstanceType = TInstanceType.JS_GLOBAL_PROXY then
  begin
    V := Map.Prototype;
    Map := MapOf(V);
  end;
  if Map.Prototype = Prototype then
    Exit(True);
  { Object.prototype never gets another one }
  if (V = NativeOf(CurrentNativeContext, TNativeSlot.sObjectPrototype)) or
    Assigned(ApiHooks.HasFixedPrototype) and ApiHooks.HasFixedPrototype(V) or
    (Map.InstanceType = TInstanceType.JS_MODULE_NAMESPACE) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kImmutablePrototypeSet, V));
  if not (TMapFlag.kIsExtensible in Map.Flags) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kNonExtensibleProto, V));
  P := Prototype;
  { It must not come back to itself on the way up, or a search would never end. Behind a proxy nobody can know. }
  while P <> NullValue do
  begin
    if (P = V) or ((TypeOf(P) = TInstanceType.JS_GLOBAL_PROXY) and (MapOf(P).Prototype = V)) then
      Exit(Fail(ShouldThrow, TMessageTemplate.kCyclicProto));
    if TypeOf(P) = TInstanceType.JS_PROXY then
      Break;
    P := MapOf(P).Prototype;
  end;
  JSObject(V).Map := MapWithPrototype(JSObject(V).Map, Prototype);
  Result := True;
end;

function IsExtensible(V: TTagged): Boolean;
var
  Map: PMap;
begin
  if ForeignOf(V) <> 0 then
    Exit(True);
  Map := MapOf(V);
  case Map.InstanceType of
    TInstanceType.JS_PROXY:
      Result := ProxyIsExtensible(V);
    TInstanceType.JS_GLOBAL_PROXY:
      Result := (Map.Prototype = NullValue) or IsExtensible(Map.Prototype);
  else
    Result := TMapFlag.kIsExtensible in Map.Flags;
  end;
end;

{ For Object.freeze, seal and preventExtensions. Attributes are those that all properties get besides what they have.
  Setters go on working in a frozen object, so accessors do not become read only. }
procedure AddIntegrity(V: TTagged; Attributes: LongInt);
var
  Map: PMap;
  D: PFixedArray;
  I, Details, Mine: LongInt;
begin
  Map := MapOf(V);
  if TMapFlag.kIsDictionaryMap in Map.Flags then
  begin
    D := FixedArray(JSObject(V).Properties);
    I := kDictionaryHeader;
    if Attributes <> 0 then
      while I < D.Length do
      begin
        if (D.Items[I] and 1 <> 0) and not IsPrivateKey(KeyOfName(D.Items[I])) then
        begin
          Details := SmiValue(D.Items[I + kEntryDetails]);
          Mine := Attributes;
          if (Details and kAccessorBit <> 0) and (TypeOf(D.Items[I + kEntryValue]) = TInstanceType.ACCESSOR_PAIR) then
            Mine := Mine and not kReadOnly;
          Details := Details or Mine shl kAttributesShift;
          D.Items[I + kEntryDetails] := Smi(Details);
          if Map.InstanceType = TInstanceType.JS_GLOBAL_OBJECT then
            PPropertyCell(At(D.Items[I + kEntryValue])).Details := Smi(Details and 15);
        end;
        Inc(I, kDictionaryEntrySize);
      end;
    Inc(PrototypeEpoch);
  end;
  { With a list of names in the map, another map says it all at once. }
  JSObject(V).Map := MapWithIntegrity(JSObject(V).Map, Attributes);
  { Now the elements. Attributes need a dictionary. }
  if (Attributes = 0) or (Map.InstanceType = TInstanceType.JS_TYPED_ARRAY) then
    Exit;
  if (JSObject(V).Elements = EmptyFixedArray) then
    Exit;
  NormalizeElements(V);
  D := FixedArray(StoreOf(V)^);
  I := kDictionaryHeader;
  while I < D.Length do
  begin
    Details := SmiValue(D.Items[I + kEntryDetails]);
    if Details and kIndexIsUsed <> 0 then
    begin
      Mine := Attributes;
      if Details and kAccessorBit <> 0 then
        Mine := Mine and not kReadOnly;
      D.Items[I + kEntryDetails] := Smi(Details or Mine shl kAttributesShift);
    end;
    Inc(I, kDictionaryEntrySize);
  end;
  if (Attributes and kReadOnly <> 0) and (TypeOf(JSObject(V).Elements) = TInstanceType.SLOPPY_ARGUMENTS_ELEMENTS) then
  begin
    { what the variables are now is what they stay }
    D := FixedArray(JSObject(V).Elements);
    for I := 0 to D.Length - 3 do
      if D.Items[I + 2] <> TheHoleValue then
      begin
        FixedArray(D.Items[1]).Items[FindIndex(D.Items[1], I) + kEntryValue] := MappedArgument(V, I)^;
        D.Items[I + 2] := TheHoleValue;
      end;
  end;
end;

function PreventExtensions(V: TTagged; ShouldThrow: TShouldThrow): Boolean;
var
  Map: PMap;
begin
  if ForeignOf(V) <> 0 then
    Exit(Fail(ShouldThrow, TMessageTemplate.kCannotPreventExt));
  Map := MapOf(V);
  case Map.InstanceType of
    TInstanceType.JS_PROXY:
      Exit(ProxyPreventExtensions(V, ShouldThrow));
    TInstanceType.JS_GLOBAL_PROXY:
    begin
      { a window may always get more }
      if Assigned(ApiHooks.HasFixedPrototype) then
        Exit(Fail(ShouldThrow, TMessageTemplate.kCannotPreventExt));
      Exit(PreventExtensions(Map.Prototype, ShouldThrow));
    end;
    TInstanceType.JS_TYPED_ARRAY:
      { its elements may come and go }
      if not IsFixedLength(V) then
        Exit(Fail(ShouldThrow, TMessageTemplate.kCannotPreventExt));
    TInstanceType.JS_SPECIAL_API_OBJECT:
      { they too }
      Exit(Fail(ShouldThrow, TMessageTemplate.kCannotPreventExt));
  end;
  if TMapFlag.kIsExtensible in Map.Flags then
    AddIntegrity(V, 0);
  Result := True;
end;

{ What was found, in the form in which scripts and the standard speak of it. }
procedure DescriptorOf(const P: TOwnProperty; Holder: TTagged; out D: TPropertyDescriptor);
begin
  case P.Kind of
    TPropertyKind.kAccessor:
      D.SetAccessor(PAccessorPair(At(P.Value)).Getter, PAccessorPair(At(P.Value)).Setter, P.Attributes);
    TPropertyKind.kNative:
      begin
        if TypeOf(Holder) = TInstanceType.JS_GLOBAL_PROXY then
          Holder := MapOf(Holder).Prototype;
        D.SetData(GetNativeProperty(Holder, P.Value), P.Attributes);
      end;
  else
    D.SetData(P.Value, P.Attributes);
  end;
end;

function GetOwnPropertyDescriptor(V: TTagged; const Key: TPropertyKey; out Descriptor: TPropertyDescriptor): Boolean;
var
  P: TOwnProperty;
begin
  if TypeOf(V) = TInstanceType.JS_PROXY then
    Exit(ProxyGetOwnProperty(V, Key, Descriptor));
  Descriptor.Clear;
  Result := GetOwn(V, Key, P);
  if Result then
    DescriptorOf(P, V, Descriptor);
end;

{ Default_ counts for all that D says nothing about. }
function AttributesOf(const D: TPropertyDescriptor; Default_: LongInt): LongInt;
begin
  Result := Default_;
  if D.IsWritable = 0 then
    Result := Result or kReadOnly
  else if D.IsWritable = 1 then
    Result := Result and not kReadOnly;
  if D.IsEnumerable = 0 then
    Result := Result or kDontEnum
  else if D.IsEnumerable = 1 then
    Result := Result and not kDontEnum;
  if D.IsConfigurable = 0 then
    Result := Result or kDontDelete
  else if D.IsConfigurable = 1 then
    Result := Result and not kDontDelete;
end;

{ Object.defineProperty for ordinary objects. Everything that D does not say stays as it is, and is off for a new
  property. }
function OrdinaryDefineOwnProperty(V: TTagged; const Key: TPropertyKey; const D: TPropertyDescriptor;
  ShouldThrow: TShouldThrow): Boolean;
var
  P: TOwnProperty;
  Current: TPropertyDescriptor;
  Attributes: LongInt;
  Value, Getter, Setter, Info, Holder: TTagged;
begin
  { A new one. }
  if not GetOwn(V, Key, P) then
  begin
    if not IsExtensible(V) then
      Exit(Fail(ShouldThrow, TMessageTemplate.kDefineDisallowed, KeyToValue(Key)));
    if D.IsAccessor then
    begin
      Getter := D.Getter;
      if Getter = 0 then
        Getter := UndefinedValue;
      Setter := D.Setter;
      if Setter = 0 then
        Setter := UndefinedValue;
      AddProperty(V, Key, NewAccessorPair(Getter, Setter), AttributesOf(D, kDontEnum or kDontDelete), True);
    end
    else
    begin
      Value := D.Value;
      if Value = TheHoleValue then
        Value := UndefinedValue;
      AddProperty(V, Key, Value, AttributesOf(D, kReadOnly or kDontEnum or kDontDelete));
    end;
    Exit(True);
  end;
  { One that is there already. What is fixed may only be said again. }
  DescriptorOf(P, V, Current);
  if not IsCompatible(True, D, True, Current) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kRedefineDisallowed, KeyToValue(Key)));
  Attributes := P.Attributes and (kDontEnum or kDontDelete);
  { It gets a getter or a setter. }
  if D.IsAccessor then
  begin
    Getter := D.Getter;
    Setter := D.Setter;
    { It was one with a getter, and becomes a value. }
    if P.Kind = TPropertyKind.kAccessor then
    begin
      if Getter = 0 then
        Getter := Current.Getter;
      if Setter = 0 then
        Setter := Current.Setter;
    end;
    if Getter = 0 then
      Getter := UndefinedValue;
    if Setter = 0 then
      Setter := UndefinedValue;
    Attributes := AttributesOf(D, Attributes);
    if (P.Kind <> TPropertyKind.kAccessor) or (Attributes <> P.Attributes) or (Getter <> Current.Getter) or
      (Setter <> Current.Setter) then
      Reconfigure(V, Key, P, NewAccessorPair(Getter, Setter), Attributes, True);
    Exit(True);
  end;
  if P.Kind = TPropertyKind.kAccessor then
  begin
    if not D.IsData then
    begin
      { only attributes }
      Attributes := AttributesOf(D, Attributes);
      if Attributes <> P.Attributes then
        Reconfigure(V, Key, P, P.Value, Attributes, True);
      Exit(True);
    end;
    Attributes := AttributesOf(D, Attributes or kReadOnly);
    Value := D.Value;
    if Value = TheHoleValue then
      Value := UndefinedValue;
    Reconfigure(V, Key, P, Value, Attributes, False);
    Exit(True);
  end;
  { A value that stays one. }
  Attributes := AttributesOf(D, P.Attributes);
  Value := D.Value;
  if Value = TheHoleValue then
    Value := Current.Value;
  if P.Kind = TPropertyKind.kNative then
  begin
    { some stay what they are, but with another value }
    Info := 0;
    Holder := V;
    if TypeOf(Holder) = TInstanceType.JS_GLOBAL_PROXY then
      Holder := MapOf(Holder).Prototype;
    if NativeId(P.Value) = TNativeProperty.kFunctionPrototype then
    begin
      Info := P.Value;
      if D.Value <> TheHoleValue then
        SetFunctionPrototype(Holder, D.Value);
    end
    else if (NativeId(P.Value) = TNativeProperty.kArrayLength) or
      (NativeId(P.Value) = TNativeProperty.kStringLength) then
      Info := P.Value
    else if (D.Value = TheHoleValue) then
      Info := P.Value;
    if (Info = 0) or (Attributes <> P.Attributes) then
      Reconfigure(V, Key, P, Value, Attributes, Info <> 0, Info);
    Exit(True);
  end;
  if (Attributes = P.Attributes) and (P.Slot <> nil) then
    P.Slot^ := Value
  else if (P.Slot <> nil) then
    Reconfigure(V, Key, P, Value, Attributes, False);
  Result := True;
end;

{ Two things are special in arrays: an element behind the end makes them longer, and a smaller length deletes elements.
  }
function ArrayDefineOwnProperty(V: TTagged; const Key: TPropertyKey; const D: TPropertyDescriptor;
  ShouldThrow: TShouldThrow): Boolean;
var
  P: TOwnProperty;
  Length: LongWord;
  Other: TPropertyDescriptor;
begin
  if Key.Name = 0 then
  begin
    if Key.Index >= ArrayLength(V) then
    begin
      GetOwn(V, KeyOfName(Str[sLength]), P);
      if P.Attributes and kReadOnly <> 0 then
        Exit(Fail(ShouldThrow, TMessageTemplate.kDefineDisallowed, KeyToValue(Key)));
    end;
    Exit(OrdinaryDefineOwnProperty(V, Key, D, ShouldThrow));
  end;
  { Everything but the length is as in any object. }
  if Key.Name <> Str[sLength] then
    Exit(OrdinaryDefineOwnProperty(V, Key, D, ShouldThrow));
  if D.Value = TheHoleValue then
    Exit(OrdinaryDefineOwnProperty(V, Key, D, ShouldThrow));
  { It may call functions of the script, so the length is looked at only after it. }
  Length := ToArrayLength(D.Value);
  Other := D;
  Other.Value := NumberFromUInt32(Length);
  GetOwn(V, Key, P);
  if (Length >= ArrayLength(V)) or (P.Attributes and kReadOnly <> 0) then
  begin
    if not OrdinaryDefineOwnProperty(V, Key, Other, ShouldThrow) then
      Exit(False);
    if Length > ArrayLength(V) then
      SetArrayLength(V, Length);
    Exit(True);
  end;
  { all else must be possible before any element goes }
  Other.Value := 0;
  if not IsCompatible(True, Other, True, Other) or (Other.IsConfigurable = 1) or (Other.IsEnumerable = 1) or
    Other.IsAccessor then
    Exit(Fail(ShouldThrow, TMessageTemplate.kRedefineDisallowed, Key.Name));
  { Even if one of them could not be deleted, the length is made read only when that was asked for. }
  Result := SetArrayLength(V, Length);
  if D.IsWritable = 0 then
    OrdinaryDefineOwnProperty(V, Key, Other, ShouldThrow);
  if not Result then
    Fail(ShouldThrow, TMessageTemplate.kStrictCannotDeleteProperty, NumberFromUInt32(ArrayLength(V) - 1), V);
end;

{  }
function DefineOwnProperty(V: TTagged; const Key: TPropertyKey; const Descriptor: TPropertyDescriptor;
  ShouldThrow: TShouldThrow): Boolean;
var
  Current: TPropertyDescriptor;
begin
  case TypeOf(V) of
    TInstanceType.JS_PROXY:
      Exit(ProxyDefineOwnProperty(V, Key, Descriptor, ShouldThrow));
    TInstanceType.JS_ARRAY:
      Exit(ArrayDefineOwnProperty(V, Key, Descriptor, ShouldThrow));
    { Nothing can be changed here. Saying what is so anyway is allowed. }
    TInstanceType.JS_MODULE_NAMESPACE:
      if not ((Key.Name <> 0) and (TypeOf(Key.Name) = TInstanceType.SYMBOL)) then
      begin
        if not GetOwnPropertyDescriptor(V, Key, Current) or (Descriptor.IsConfigurable = 1) or
          (Descriptor.IsEnumerable = 0) or Descriptor.IsAccessor or (Descriptor.IsWritable = 0) or
          ((Descriptor.Value <> TheHoleValue) and not SameValue(Descriptor.Value, Current.Value)) then
          Exit(Fail(ShouldThrow, TMessageTemplate.kRedefineDisallowed, KeyToValue(Key)));
        Exit(True);
      end;
    { Elements are plain numbers in memory: they can always be written, seen, and never deleted. }
    TInstanceType.JS_TYPED_ARRAY:
      if IsTypedKey(V, Key) then
      begin
        if not IsValidTypedIndex(V, Key) then
          Exit(Fail(ShouldThrow, TMessageTemplate.kInvalidTypedArrayIndex));
        if IsImmutable(V) then
        begin
          GetOwnPropertyDescriptor(V, Key, Current);
          if not IsCompatible(False, Descriptor, True, Current) then
            Exit(Fail(ShouldThrow, TMessageTemplate.kRedefineDisallowed, KeyToValue(Key)));
          Exit(True);
        end;
        if Descriptor.IsAccessor or (Descriptor.IsConfigurable = 0) or (Descriptor.IsEnumerable = 0) or
          (Descriptor.IsWritable = 0) then
          Exit(Fail(ShouldThrow, TMessageTemplate.kRedefineDisallowed, KeyToValue(Key)));
        if Descriptor.Value <> TheHoleValue then
          TypedArraySet(V, Key.Index, Descriptor.Value);
        Exit(True);
      end;
  end;
  if ForeignOf(V) <> 0 then
    ApiHooks.Deny(V);
  if HasHooks(V, Key) and ApiHooks.Define(V, Key, Descriptor, Result) then
  begin
    if not Result then
      Fail(ShouldThrow, TMessageTemplate.kRedefineDisallowed, KeyToValue(Key));
    Exit;
  end;
  Result := OrdinaryDefineOwnProperty(V, Key, Descriptor, ShouldThrow);
end;

{ The operator in: the object itself, and then all prototypes. }
function HasProperty(V: TTagged; const Key: TPropertyKey): Boolean;
var
  P: TOwnProperty;
begin
  while V <> NullValue do
  begin
    case TypeOf(V) of
      TInstanceType.JS_PROXY:
        Exit(ProxyHas(V, Key));
      { A number that is no element ends the search. The prototypes are not asked. }
      TInstanceType.JS_TYPED_ARRAY:
        if IsTypedKey(V, Key) then
          Exit(IsValidTypedIndex(V, Key));
      TInstanceType.JS_MODULE_NAMESPACE:
        if not ((Key.Name <> 0) and (TypeOf(Key.Name) = TInstanceType.SYMBOL)) then
          Exit(NamespaceSlot(V, KeyToValue(Key)) <> nil);
    end;
    if GetOwn(V, Key, P) then
      Exit(True);
    V := MapOf(V).Prototype;
  end;
  Result := False;
end;

{  }
function ValueOfProperty(Holder: TTagged; const P: TOwnProperty; const Key: TPropertyKey; Receiver: TTagged): TTagged;
var
  Getter: TTagged;
begin
  case P.Kind of
    TPropertyKind.kAccessor:
      begin
        Getter := PAccessorPair(At(P.Value)).Getter;
        if Getter = UndefinedValue then
        begin
          { what others may set, but not see }
          if ForeignOf(Holder) <> 0 then
            ApiHooks.Deny(Holder);
          Exit(UndefinedValue);
        end;
        { The getter may stand in a prototype, but this is the object that was asked first. }
        Result := Call(Getter, Receiver);
      end;
    TPropertyKind.kNative:
      Result := GetNativeProperty(Holder, P.Value);
  else
    Result := P.Value;
  end;
end;

{ Reading a property: from the object upwards until one has it. Undefined if none does. }
function GetProperty(V: TTagged; const Key: TPropertyKey; Receiver: TTagged): TTagged;
var
  P: TOwnProperty;
begin
  while V <> NullValue do
  begin
    case TypeOf(V) of
      TInstanceType.JS_PROXY:
        Exit(ProxyGet(V, Key, Receiver));
      TInstanceType.JS_TYPED_ARRAY:
        if IsTypedKey(V, Key) then
        begin
          if IsValidTypedIndex(V, Key) then
            Exit(TypedArrayGet(V, Key.Index));
          Exit(UndefinedValue);
        end;
    end;
    if GetOwn(V, Key, P) then
      Exit(ValueOfProperty(V, P, Key, Receiver));
    V := MapOf(V).Prototype;
  end;
  Result := UndefinedValue;
end;

function GetProperty(V, Name: TTagged): TTagged;
begin
  Result := GetProperty(V, KeyOfName(Name), V);
end;

function GetElement(V: TTagged; Index: LongWord): TTagged;
begin
  Result := GetProperty(V, KeyOfIndex(Index), V);
end;

{  }
function SetOnReceiver(const Key: TPropertyKey; Value, Receiver: TTagged; IsKnownToBeMissing: Boolean;
  ShouldThrow: TShouldThrow): Boolean;
var
  P: TOwnProperty;
  D: TPropertyDescriptor;
begin
  if not IsReceiver(Receiver) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kStrictCannotCreateProperty, KeyToValue(Key), ObjectTypeOf(Receiver),
      Receiver));
  case TypeOf(Receiver) of
    { They define their properties in their own way, so they are asked with descriptors, as the standard has it for all.
      }
    TInstanceType.JS_PROXY, TInstanceType.JS_MODULE_NAMESPACE, TInstanceType.JS_TYPED_ARRAY,
    TInstanceType.JS_SPECIAL_API_OBJECT:
      begin
        if GetOwnPropertyDescriptor(Receiver, Key, D) then
        begin
          if D.IsAccessor then
            Exit(Fail(ShouldThrow, TMessageTemplate.kRedefineDisallowed, KeyToValue(Key)));
          if D.IsWritable = 0 then
            Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), ObjectTypeOf(Receiver),
              Receiver));
          D.Clear;
          D.Value := Value;
          Exit(DefineOwnProperty(Receiver, Key, D, ShouldThrow));
        end;
        D.SetData(Value, 0);
        Exit(DefineOwnProperty(Receiver, Key, D, ShouldThrow));
      end;
  end;
  if not IsKnownToBeMissing and GetOwn(Receiver, Key, P) then
  begin
    if P.Kind = TPropertyKind.kAccessor then
      Exit(Fail(ShouldThrow, TMessageTemplate.kRedefineDisallowed, KeyToValue(Key)));
    if P.Attributes and kReadOnly <> 0 then
      Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), ObjectTypeOf(Receiver),
        Receiver));
    if (P.Kind = TPropertyKind.kData) and (P.Slot <> nil) then
      P.Slot^ := Value
    else
    begin
      D.Clear;
      D.Value := Value;
      Exit(DefineOwnProperty(Receiver, Key, D, ShouldThrow));
    end;
    Exit(True);
  end;
  { It is not there yet: a new one, if that is allowed. }
  if not IsExtensible(Receiver) then
    Exit(Fail(ShouldThrow, TMessageTemplate.kObjectNotExtensible, KeyToValue(Key)));
  if (Key.Name = 0) and (TypeOf(Receiver) = TInstanceType.JS_ARRAY) and (Key.Index >= ArrayLength(Receiver)) then
  begin
    if not IsLengthWritable(Receiver) then
      Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, Str[sLength], ObjectTypeOf(Receiver), Receiver));
  end;
  AddProperty(Receiver, Key, Value, 0);
  Result := True;
end;

{ Writing a property. A setter may be anywhere above, and one above that is read only forbids it as well. If nothing
  like that is there, the object itself gets the value. }
function SetProperty(V: TTagged; const Key: TPropertyKey; Value, Receiver: TTagged;
  ShouldThrow: TShouldThrow): Boolean;
var
  P: TOwnProperty;
  Holder, Setter: TTagged;
  Length: LongWord;
begin
  Holder := V;
  while Holder <> NullValue do
  begin
    { Of a window of another site little can be written: its address, for example. }
    if ForeignOf(Holder) <> 0 then
    begin
      GetOwn(Holder, Key, P);
      if P.Kind <> TPropertyKind.kAccessor then
        ApiHooks.Deny(Holder);
      Setter := PAccessorPair(At(P.Value)).Setter;
      if Setter = UndefinedValue then
        ApiHooks.Deny(Holder);
      Call(Setter, Receiver, Value);
      Exit(True);
    end;
    case TypeOf(Holder) of
      TInstanceType.JS_PROXY:
        Exit(ProxySet(Holder, Key, Value, Receiver, ShouldThrow));
      TInstanceType.JS_TYPED_ARRAY:
        if IsTypedKey(Holder, Key) then
        begin
          if Holder = Receiver then
          begin
            if IsImmutable(Holder) then
              Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), ObjectTypeOf(V), V));
            if Key.Name = 0 then
              TypedArraySet(Holder, Key.Index, Value)
            else
              TypedArraySet(Holder, kMaxUInt32, Value);
            Exit(True);
          end;
          { There is no such element. That is no error, but nothing happens. }
          if not IsValidTypedIndex(Holder, Key) then
            Exit(True);
          if IsImmutable(Holder) then
            Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), ObjectTypeOf(V), V));
          Exit(SetOnReceiver(Key, Value, Receiver, False, ShouldThrow));
        end;
      TInstanceType.JS_MODULE_NAMESPACE:
        Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), ObjectTypeOf(V), V));
      TInstanceType.JS_SPECIAL_API_OBJECT:
        if (Holder = Receiver) and ApiHooks.SetValue(Holder, Key, Value) then
          Exit(True);
    end;
    if GetOwn(Holder, Key, P) then
    begin
      if P.Kind = TPropertyKind.kAccessor then
      begin
        Setter := PAccessorPair(At(P.Value)).Setter;
        if Setter = UndefinedValue then
          Exit(Fail(ShouldThrow, TMessageTemplate.kNoSetterInCallback, KeyToValue(Key), Holder));
        Call(Setter, Receiver, Value);
        Exit(True);
      end;
      if P.Attributes and kReadOnly <> 0 then
        Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), ObjectTypeOf(V), V));
      { A prototype has it, as an ordinary value: that is only what the object starts with, and it gets one of its own
        now. }
      if Holder <> Receiver then
        Exit(SetOnReceiver(Key, Value, Receiver, V = Receiver, ShouldThrow));
      if P.Kind = TPropertyKind.kNative then
      begin
        if TypeOf(Holder) = TInstanceType.JS_GLOBAL_PROXY then
          Holder := MapOf(Holder).Prototype;
        case NativeId(P.Value) of
          TNativeProperty.kArrayLength:
            begin
              Length := ToArrayLength(Value);
              { asking for the number may have changed it }
              GetOwn(Holder, Key, P);
              if (P.Attributes and kReadOnly <> 0) and (Length <> ArrayLength(Holder)) then
                Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), ObjectTypeOf(V), V));
              if not SetArrayLength(Holder, Length) then
                Exit(Fail(ShouldThrow, TMessageTemplate.kStrictCannotDeleteProperty,
                  NumberFromUInt32(ArrayLength(Holder) - 1), Holder));
            end;
          TNativeProperty.kFunctionPrototype:
            SetFunctionPrototype(Holder, Value);
        else
          Reconfigure(Holder, Key, P, Value, P.Attributes, False);
        end;
        Exit(True);
      end;
      { The page has it and not the object. }
      if P.Slot = nil then
        Exit(SetOnReceiver(Key, Value, Receiver, False, ShouldThrow));
      { The usual case. }
      P.Slot^ := Value;
      Exit(True);
    end;
    Holder := MapOf(Holder).Prototype;
  end;
  Result := SetOnReceiver(Key, Value, Receiver, V = Receiver, ShouldThrow);
end;

function SetOnPrimitive(V: TTagged; const Key: TPropertyKey; Value: TTagged; ShouldThrow: TShouldThrow): Boolean;
begin
  if IsString(V) then
    if (Key.Name = Str[sLength]) or (Key.Name = 0) and (Key.Index < LongWord(StringLength(V))) then
      Exit(Fail(ShouldThrow, TMessageTemplate.kStrictReadOnlyProperty, KeyToValue(Key), ObjectTypeOf(V), V));
  Result := SetProperty(PrototypeForLookup(V), Key, Value, V, ShouldThrow);
end;

procedure PutProperty(V, Name, Value: TTagged);
begin
  SetProperty(V, KeyOfName(Name), Value, V, TShouldThrow.kThrowOnError);
end;

procedure PutProperty(V: TTagged; const Key: TPropertyKey; Value: TTagged);
begin
  SetProperty(V, Key, Value, V, TShouldThrow.kThrowOnError);
end;

{ The operator delete. True also if there was nothing to delete. }
function DeleteProperty(V: TTagged; const Key: TPropertyKey; ShouldThrow: TShouldThrow): Boolean;
var
  P: TOwnProperty;
begin
  case TypeOf(V) of
    TInstanceType.JS_PROXY:
      Exit(ProxyDelete(V, Key, ShouldThrow));
    TInstanceType.JS_TYPED_ARRAY:
      if IsTypedKey(V, Key) then
      begin
        if IsValidTypedIndex(V, Key) then
          Exit(Fail(ShouldThrow, TMessageTemplate.kStrictCannotDeleteProperty, KeyToValue(Key), V));
        Exit(True);
      end;
    TInstanceType.JS_MODULE_NAMESPACE:
      if not ((Key.Name <> 0) and (TypeOf(Key.Name) = TInstanceType.SYMBOL)) then
      begin
        if NamespaceSlot(V, KeyToValue(Key)) <> nil then
          Exit(Fail(ShouldThrow, TMessageTemplate.kStrictCannotDeleteProperty, KeyToValue(Key), V));
        Exit(True);
      end;
  end;
  if ForeignOf(V) <> 0 then
    ApiHooks.Deny(V);
  if HasHooks(V, Key) and ApiHooks.Delete(V, Key, Result) then
  begin
    if not Result then
      Fail(ShouldThrow, TMessageTemplate.kStrictCannotDeleteProperty, KeyToValue(Key), V);
    Exit;
  end;
  if not GetOwnOrdinary(V, Key, P) then
    Exit(True);
  if P.Attributes and kDontDelete <> 0 then
    Exit(Fail(ShouldThrow, TMessageTemplate.kStrictCannotDeleteProperty, KeyToValue(Key), V));
  DeleteOwn(V, Key, P);
  Result := True;
end;

{ --- keys of an object --- }

{ The order is fixed by the standard: first the indices from small to large, then the names, then the symbols, both in
  the order in which they were added. }
function OwnPropertyKeys(V: TTagged; Filter: TKeyFilters): TTagged;
var
  Map: PMap;
  Count, Capacity, I: LongInt;
  List, Added: TTagged;

  procedure Add(Key: TTagged);
  begin
    if Count = Capacity then
    begin
      Capacity := Capacity * 2 + 8;
      List := CopyFixedArray(List, Count, Capacity);
    end;
    FixedArray(List).Items[Count] := Key;
    Inc(Count);
  end;

  procedure AddIndexKey(Index: LongWord);
  begin
    Add(NumberToString(NumberFromUInt32(Index)));
  end;

  { All indices below Length. }
  procedure AddRange(Length: LongWord);
  var
    I: LongInt;
  begin
    for I := 0 to Int64(Length) - 1 do
      AddIndexKey(I);
  end;

  { The indices that are in use. }
  procedure AddElements;
  var
    E: PFixedArray;
    Store: TTagged;
    I, N: LongInt;
    Index: LongWord;
    Entries: PLongInt;
  begin
    if Map.InstanceType = TInstanceType.JS_TYPED_ARRAY then
      AddRange(TypedArrayLength(V))
    else if (Map.InstanceType = TInstanceType.JS_PRIMITIVE_WRAPPER) and
      IsString(PJSPrimitiveWrapper(At(V)).Value) then
      AddRange(StringLength(PJSPrimitiveWrapper(At(V)).Value));
    Store := StoreOf(V)^;
    E := FixedArray(Store);
    if IsFastStore(Store) then
    begin
      for I := 0 to E.Length - 1 do
        if E.Items[I] <> TheHoleValue then
          AddIndexKey(I);
      Exit;
    end;
    Entries := SortedEntries(Store, N);
    for I := 0 to N - 1 do
    begin
      if (TKeyFilter.kEnumerable in Filter) and
        (DetailsAttributes(SmiValue(E.Items[Entries[I] + kEntryDetails])) and kDontEnum <> 0) then
        Continue;
      EntryIndex(E, Entries[I], Index);
      AddIndexKey(Index);
    end;
    FreeMem(Entries);
  end;

  { Names or symbols of the object. Those that belong to private members of classes are never told. }
  procedure AddNames(WantsSymbols: Boolean);
  var
    D: PFixedArray;
    I, N: LongInt;
    Entries: PLongInt;
    Key: TTagged;

    procedure Consider(Key: TTagged; Attributes: LongInt);
    begin
      if ((TypeOf(Key) = TInstanceType.SYMBOL) = WantsSymbols) and
        (not (TKeyFilter.kEnumerable in Filter) or (Attributes and kDontEnum = 0)) and
        not (WantsSymbols and (PSymbol(At(Key)).Flags and kSymbolIsPrivate <> 0)) then
        Add(Key);
    end;

  begin
    if TMapFlag.kIsDictionaryMap in Map.Flags then
    begin
      D := FixedArray(JSObject(V).Properties);
      Entries := SortedEntries(JSObject(V).Properties, N);
      for I := 0 to N - 1 do
      begin
        Key := D.Items[Entries[I]];
        Consider(Key, DetailsAttributes(SmiValue(D.Items[Entries[I] + kEntryDetails])));
      end;
      FreeMem(Entries);
      Exit;
    end;
    D := FixedArray(Map.Descriptors);
    for I := 0 to Map.OwnDescriptorCount - 1 do
      Consider(DescriptorKey(D, I), DetailsAttributes(DescriptorDetails(D, I)));
  end;

  { A proxy gives all its keys. Which of them are wanted is found out here. }
  procedure FilterProxyKeys;
  var
    Keys, Key: TTagged;
    I: LongInt;
    D: TPropertyDescriptor;
  begin
    Keys := ProxyOwnKeys(V);
    for I := 0 to FixedArray(Keys).Length - 1 do
    begin
      Key := FixedArray(Keys).Items[I];
      if TypeOf(Key) = TInstanceType.SYMBOL then
      begin
        if not (TKeyFilter.kSymbols in Filter) then
          Continue;
      end
      else if not (TKeyFilter.kStrings in Filter) then
        Continue;
      if (TKeyFilter.kEnumerable in Filter) and
        not (GetOwnPropertyDescriptor(V, ToPropertyKey(Key), D) and (D.IsEnumerable = 1)) then
        Continue;
      Add(Key);
    end;
  end;

  { What a module exports, by the alphabet. }
  procedure AddNamespace;
  var
    Names: PFixedArray;
    I: LongInt;
    P: TOwnProperty;
  begin
    Names := FixedArray(PJSModuleNamespace(At(V)).Names);
    for I := 0 to Names.Length - 1 do
    begin
      { this looks at the value }
      if TKeyFilter.kEnumerable in Filter then
        GetOwn(V, ToPropertyKey(Names.Items[I]), P);
      Add(Names.Items[I]);
    end;
  end;

  { what only the browser knows of }
  procedure AddAdded;
  var
    I: LongInt;
  begin
    Added := ApiHooks.Keys(V, TKeyFilter.kEnumerable in Filter);
    for I := 0 to FixedArray(Added).Length - 1 do
      Add(FixedArray(Added).Items[I]);
  end;

begin
  Map := MapOf(V);
  if ForeignOf(V) <> 0 then
  begin
    { all but the numbers of its frames are not enumerable }
    Result := EmptyFixedArray;
    if TKeyFilter.kStrings in Filter then
      Result := ApiHooks.Keys(V, TKeyFilter.kEnumerable in Filter);
    if TKeyFilter.kEnumerable in Filter then
      Exit;
    Added := OwnPropertyKeys(ForeignOf(V), Filter);
    Count := FixedArray(Result).Length;
    if Count = 0 then
      Exit(Added);
    Result := CopyFixedArray(Result, Count, Count + FixedArray(Added).Length);
    for I := 0 to FixedArray(Added).Length - 1 do
      FixedArray(Result).Items[Count + I] := FixedArray(Added).Items[I];
    Exit;
  end;
  { A window: first the numbers of its frames, which only the page knows, then its global variables. }
  if Map.InstanceType = TInstanceType.JS_GLOBAL_PROXY then
  begin
    if Map.Prototype = NullValue then
      Exit(EmptyFixedArray);
    Result := OwnPropertyKeys(Map.Prototype, Filter);
    if not Assigned(ApiHooks.Keys) or not (TKeyFilter.kStrings in Filter) then
      Exit;
    Added := ApiHooks.Keys(V, TKeyFilter.kEnumerable in Filter);
    Count := FixedArray(Added).Length;
    if Count = 0 then
      Exit;
    Added := CopyFixedArray(Added, Count, Count + FixedArray(Result).Length);
    Move(FixedArray(Result).Items[0], FixedArray(Added).Items[Count], FixedArray(Result).Length * kTaggedSize);
    Exit(Added);
  end;
  Capacity := 0;
  Count := 0;
  List := EmptyFixedArray;
  if Map.InstanceType = TInstanceType.JS_PROXY then
    FilterProxyKeys
  else
  begin
    if TKeyFilter.kStrings in Filter then
    begin
      if Map.InstanceType = TInstanceType.JS_MODULE_NAMESPACE then
        AddNamespace
      else
      begin
        if Map.InstanceType = TInstanceType.JS_SPECIAL_API_OBJECT then
          AddAdded;
        AddElements;
      end;
      AddNames(False);
    end;
    if TKeyFilter.kSymbols in Filter then
      AddNames(True);
  end;
  { The list had room for more: it is cut to what is in use. }
  if Count = Capacity then
    Result := List
  else
    Result := CopyFixedArray(List, Count, Count);
end;

{ -1 if it has none with this key. }
function OwnAttributes(V: TTagged; const Key: TPropertyKey): LongInt;
var
  P: TOwnProperty;
  D: TPropertyDescriptor;
begin
  if TypeOf(V) = TInstanceType.JS_PROXY then
  begin
    if not ProxyGetOwnProperty(V, Key, D) then
      Exit(-1);
    Exit(AttributesOf(D, 0));
  end;
  if not GetOwn(V, Key, P) then
    Exit(-1);
  Result := P.Attributes;
end;

function HasOwnProperty(V: TTagged; const Key: TPropertyKey): Boolean;
begin
  Result := OwnAttributes(V, Key) >= 0;
end;

{ An ordinary property, whatever the prototypes have. For literals, class fields, and the results of many built-in
  functions. }
function CreateDataProperty(V: TTagged; const Key: TPropertyKey; Value: TTagged; ShouldThrow: TShouldThrow): Boolean;
var
  D: TPropertyDescriptor;
  P: TOwnProperty;
begin
  { most are new }
  if (TypeOf(V) > LAST_SPECIAL_RECEIVER) and (TMapFlag.kIsExtensible in MapOf(V).Flags) and not GetOwn(V, Key, P) then
  begin
    AddProperty(V, Key, Value, 0);
    Exit(True);
  end;
  D.SetData(Value, 0);
  Result := DefineOwnProperty(V, Key, D, ShouldThrow);
end;

{ Undefined and null both mean that there is none. Anything else that is no function is an error. }
function GetMethod(V: TTagged; const Key: TPropertyKey): TTagged;
begin
  Result := GetV(V, Key);
  if IsNullOrUndefined(Result) then
    Exit(UndefinedValue);
  if not IsCallable(Result) then
    ThrowTypeError(TMessageTemplate.kPropertyNotFunction, Result, KeyToValue(Key), V);
end;

{ Object.seal and Object.freeze. }
function SetIntegrityLevel(V: TTagged; Level: TIntegrityLevel; ShouldThrow: TShouldThrow): Boolean;
var
  Keys: TTagged;
  I, Attributes: LongInt;
  Key: TPropertyKey;
  D, Current: TPropertyDescriptor;
begin
  if ForeignOf(V) <> 0 then
    Exit(PreventExtensions(V, ShouldThrow));
  if TypeOf(V) = TInstanceType.JS_GLOBAL_PROXY then
    V := MapOf(V).Prototype;
  if TypeOf(V) = TInstanceType.JS_SPECIAL_API_OBJECT then
    Exit(PreventExtensions(V, ShouldThrow));
  { Memory can be written through other views at any time, so its elements cannot be frozen. }
  if (Level = TIntegrityLevel.kFrozen) and (TypeOf(V) = TInstanceType.JS_TYPED_ARRAY) then
  begin
    if not IsFixedLength(V) then
      Exit(Fail(ShouldThrow, TMessageTemplate.kCannotFreeze));
    if (TypedArrayLength(V) > 0) and not IsImmutable(V) then
      Exit(Fail(ShouldThrow, TMessageTemplate.kCannotFreezeArrayBufferView));
  end;
  { All in one go. }
  if (TypeOf(V) <> TInstanceType.JS_PROXY) and (TypeOf(V) <> TInstanceType.JS_MODULE_NAMESPACE) then
  begin
    if (TypeOf(V) = TInstanceType.JS_TYPED_ARRAY) and not IsFixedLength(V) then
      Exit(Fail(ShouldThrow, TMessageTemplate.kCannotSeal));
    if (TypeOf(V) = TInstanceType.JS_TYPED_ARRAY) and (Level = TIntegrityLevel.kSealed) and
      (TypedArrayLength(V) > 0) and not IsImmutable(V) then
      Exit(Fail(ShouldThrow, TMessageTemplate.kCannotSealArrayBufferView));
    if Level = TIntegrityLevel.kFrozen then
      Attributes := kReadOnly or kDontDelete
    else
      Attributes := kDontDelete;
    AddIntegrity(V, Attributes);
    Exit(True);
  end;
  { A proxy is asked for each property by itself, as the standard says. }
  if not PreventExtensions(V, ShouldThrow) then
    Exit(False);
  Keys := OwnPropertyKeys(V, [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    Key := ToPropertyKey(FixedArray(Keys).Items[I]);
    D.Clear;
    D.IsConfigurable := 0;
    if Level = TIntegrityLevel.kFrozen then
    begin
      if not GetOwnPropertyDescriptor(V, Key, Current) then
        Continue;
      if not Current.IsAccessor then
        D.IsWritable := 0;
    end;
    { even if it does not throw otherwise }
    DefineOwnProperty(V, Key, D, TShouldThrow.kThrowOnError);
  end;
  Result := True;
end;

{ Object.isSealed and isFrozen. }
function TestIntegrityLevel(V: TTagged; Level: TIntegrityLevel): Boolean;
var
  Keys: TTagged;
  I: LongInt;
  D: TPropertyDescriptor;
begin
  if IsExtensible(V) then
    Exit(False);
  Keys := OwnPropertyKeys(V, [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  for I := 0 to FixedArray(Keys).Length - 1 do
    if GetOwnPropertyDescriptor(V, ToPropertyKey(FixedArray(Keys).Items[I]), D) then
    begin
      if D.IsConfigurable = 1 then
        Exit(False);
      if (Level = TIntegrityLevel.kFrozen) and D.IsData and (D.IsWritable = 1) then
        Exit(False);
    end;
  Result := True;
end;

{ --- for ... in --- }

{ A loop with for ... in also wants what the prototypes have, but nearly always nothing in them is meant to be seen.
  Whether that is so can be found out without making any list. Whatever is not quite ordinary counts as a no. }
function ArePrototypesNotEnumerable(V: TTagged): Boolean;
var
  Holder: TTagged;
  Map: PMap;
  I: LongInt;
  IsSimple: Boolean;
  D: PFixedArray;
begin
  IsSimple := TypeOf(V) <> TInstanceType.JS_PROXY;
  Holder := V;
  if IsSimple then
    Holder := MapOf(V).Prototype;
  while IsSimple and (Holder <> NullValue) do
  begin
    Map := MapOf(Holder);
    if (Map.InstanceType <= TInstanceType.JS_GLOBAL_OBJECT) or (Map.InstanceType = TInstanceType.JS_TYPED_ARRAY) or
      (Map.InstanceType = TInstanceType.JS_SPECIAL_API_OBJECT) or
      (Map.InstanceType = TInstanceType.JS_PRIMITIVE_WRAPPER) or (JSObject(Holder).Elements <> EmptyFixedArray) then
      IsSimple := (Map.InstanceType = TInstanceType.JS_PRIMITIVE_WRAPPER) and
        (JSObject(Holder).Elements = EmptyFixedArray) and (PJSPrimitiveWrapper(At(Holder)).Value = EmptyString);
    if not IsSimple then
      Break;
    if TMapFlag.kIsDictionaryMap in Map.Flags then
    begin
      D := FixedArray(JSObject(Holder).Properties);
      I := kDictionaryHeader;
      while I < D.Length do
      begin
        if (D.Items[I] and 1 <> 0) and (TypeOf(D.Items[I]) <> TInstanceType.SYMBOL) and
          (DetailsAttributes(SmiValue(D.Items[I + kEntryDetails])) and kDontEnum = 0) then
          IsSimple := False;
        Inc(I, kDictionaryEntrySize);
      end;
    end
    else
    begin
      D := FixedArray(Map.Descriptors);
      for I := 0 to Map.OwnDescriptorCount - 1 do
        if (TypeOf(DescriptorKey(D, I)) <> TInstanceType.SYMBOL) and
          (DetailsAttributes(DescriptorDetails(D, I)) and kDontEnum = 0) then
          IsSimple := False;
    end;
    Holder := Map.Prototype;
  end;
  Result := IsSimple;
end;

{  }
function EnumerableKeys(V: TTagged): TTagged;
var
  Holder, Keys, Seen, Key: TTagged;
  I, Count, Total: LongInt;
begin
  { mostly nothing but the object itself has any }
  if ArePrototypesNotEnumerable(V) then
    Exit(OwnPropertyKeys(V, [TKeyFilter.kStrings, TKeyFilter.kEnumerable]));
  { all are seen, also those that are not enumerable, since they hide others }
  Seen := NewDictionary(TInstanceType.NAME_DICTIONARY, 16);
  Result := EmptyFixedArray;
  Total := 0;
  Holder := V;
  while Holder <> NullValue do
  begin
    if TypeOf(Holder) = TInstanceType.JS_PROXY then
    begin
      { whether they are enumerable is asked when it is their turn }
      Keys := OwnPropertyKeys(Holder, [TKeyFilter.kStrings]);
    end
    else
      Keys := OwnPropertyKeys(Holder, [TKeyFilter.kStrings]);
    Count := FixedArray(Keys).Length;
    if Total + Count > FixedArray(Result).Length then
      Result := CopyFixedArray(Result, Total, (Total + Count) * 2);
    for I := 0 to Count - 1 do
    begin
      Key := Internalize(FixedArray(Keys).Items[I]);
      if FindName(Seen, Key) >= 0 then
        Continue;
      Seen := AddName(Seen, Key, TrueValue, 0);
      if (TypeOf(Holder) <> TInstanceType.JS_PROXY) and
        (OwnAttributes(Holder, ToPropertyKey(Key)) and kDontEnum <> 0) then
        Continue;
      FixedArray(Result).Items[Total] := Key;
      Inc(Total);
    end;
    { Each name comes only once, from the object that is nearest. }
    Holder := GetPrototypeOf(Holder);
  end;
  Result := CopyFixedArray(Result, Total, Total);
end;

{ Within the loop properties can be deleted or change. The key counts only if it is still there and still enumerable. }
function ForInFilter(V, Key: TTagged): TTagged;
var
  K: TPropertyKey;
  Holder: TTagged;
  Attributes: LongInt;
begin
  K := ToPropertyKey(Key);
  Holder := V;
  while Holder <> NullValue do
  begin
    Attributes := OwnAttributes(Holder, K);
    if Attributes >= 0 then
    begin
      if Attributes and kDontEnum <> 0 then
        Exit(UndefinedValue);
      Exit(Key);
    end;
    if (TypeOf(Holder) = TInstanceType.JS_PROXY) and (Holder <> V) then
      Exit(UndefinedValue);
    Holder := GetPrototypeOf(Holder);
  end;
  Result := UndefinedValue;
end;

{ --- descriptors as objects --- }

{  }
procedure ToPropertyDescriptor(V: TTagged; out Descriptor: TPropertyDescriptor);

  { The hole if the object says nothing about it. That is not the same as undefined. }
  function Get(Name: TRootString): TTagged;
  begin
    if HasProperty(V, KeyOfName(Str[Name])) then
      Result := GetProperty(V, Str[Name])
    else
      Result := TheHoleValue;
  end;

  { -1: nothing was said. }
  function Flag(Name: TRootString): ShortInt;
  var
    F: TTagged;
  begin
    F := Get(Name);
    if F = TheHoleValue then
      Result := -1
    else
      Result := Ord(ToBoolean(F));
  end;

var
  F: TTagged;
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kPropertyDescObject, V);
  Descriptor.Clear;
  Descriptor.IsEnumerable := Flag(sEnumerable);
  Descriptor.IsConfigurable := Flag(sConfigurable);
  Descriptor.Value := Get(sValue);
  Descriptor.IsWritable := Flag(sWritable);
  F := Get(sGet);
  if F <> TheHoleValue then
  begin
    if (F <> UndefinedValue) and not IsCallable(F) then
      ThrowTypeError(TMessageTemplate.kObjectGetterCallable, F);
    Descriptor.Getter := F;
  end;
  F := Get(sSet);
  if F <> TheHoleValue then
  begin
    if (F <> UndefinedValue) and not IsCallable(F) then
      ThrowTypeError(TMessageTemplate.kObjectSetterCallable, F);
    Descriptor.Setter := F;
  end;
  { Either a value, or functions, but never both. }
  if Descriptor.IsAccessor and Descriptor.IsData then
    ThrowTypeError(TMessageTemplate.kValueAndAccessor, V);
end;

{ What Object.getOwnPropertyDescriptor gives. }
function FromPropertyDescriptor(const Descriptor: TPropertyDescriptor): TTagged;

  procedure Add(Name: TRootString; Value: TTagged);
  begin
    if (Value <> 0) or (Name = sValue) then
      AddProperty(Result, KeyOfName(Str[Name]), Value, 0);
  end;

  procedure AddFlag(Name: TRootString; Value: ShortInt);
  begin
    if Value >= 0 then
      Add(Name, ToBoolean_(Value = 1));
  end;

begin
  Result := NewPlainObject;
  if Descriptor.Value <> TheHoleValue then
    Add(sValue, Descriptor.Value);
  AddFlag(sWritable, Descriptor.IsWritable);
  Add(sGet, Descriptor.Getter);
  Add(sSet, Descriptor.Setter);
  AddFlag(sEnumerable, Descriptor.IsEnumerable);
  AddFlag(sConfigurable, Descriptor.IsConfigurable);
end;

end.
