{ blink.idl - what scripts find in a page: interfaces with their attributes and functions, dictionaries, enumerations
  and
  the types of all that. tools/bindings.py makes the tables from the interface files of Blink, Chromium 150. In its
    place
  Blink has programs that write C++ for each interface. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.idl;

{$mode delphi}{$H+}{$scopedenums on}

interface

type
  { in the order of tools/bindings.py }
  TIdlKind = (kUndefined, kAny, kBoolean, kByte, kOctet, kShort, kUnsignedShort, kLong, kUnsignedLong, kLongLong,
    kUnsignedLongLong, kFloat, kUnrestrictedFloat, kDouble, kUnrestrictedDouble, kBigInt, kDOMString, kByteString,
    kUSVString, kObject, kSymbol, kInterface, kDictionary, kEnumeration, kCallbackFunction, kCallbackInterface,
    kSequence, kFrozenArray, kObservableArray, kRecord, kPromise, kUnion, kArrayBuffer, kSharedArrayBuffer,
    kArrayBufferView, kTypedArray);

const
  { of types }
  kIdlNullable = 1;
  kIdlClamp = 2;
  kIdlEnforceRange = 4;
  kIdlNullToEmpty = 8;
  kIdlAllowShared = 16;
  kIdlEventHandler = 32;

  { of arguments, and of fields the first }
  kIdlOptional = 1;
  kIdlRequired = 1;
  kIdlVariadic = 2;

  { of members }
  kIdlReadOnly = 1;
  kIdlStatic = 2;
  kIdlCEReactions = 4;
  kIdlUnforgeable = 8;
  kIdlUnscopable = 16;
  kIdlSecureContext = 32;
  kIdlLenientThis = 64;
  kIdlLenientSetter = 128;
  kIdlReplaceable = 256;
  kIdlPutForwards = 512;
  kIdlReflect = 1024;
  kIdlNotEnumerable = 2048;
  kIdlCrossOrigin = 4096;
  kIdlSameObject = 8192;
  kIdlNewObject = 16384;

  { of interfaces }
  kIdlNoObject = 1;
  kIdlInterfaceSecure = 2;
  kIdlGlobal = 4;
  kIdlIndexedGetter = 8;
  kIdlIndexedSetter = 16;
  kIdlNamedGetter = 32;
  kIdlNamedSetter = 64;
  kIdlNamedDeleter = 128;
  kIdlOverrideBuiltIns = 256;
  kIdlUnenumerableNames = 512;
  kIdlNamespace = 1024;
  kIdlMaplike = 2048;
  { its objects are elements, which only the parser and classes of scripts make }
  kIdlHtmlConstructor = 4096;
  kIdlSetlike = 8192;
  kIdlAsyncIterable = 16384;
  kIdlExotic = kIdlIndexedGetter or kIdlNamedGetter;

  { where something can be found: in a page, in a worker of one page, in one that several share }
  kIdlOfWindow = 1;
  kIdlOfDedicatedWorker = 2;
  kIdlOfSharedWorker = 4;

  { of reflections }
  kIdlReflectUrl = 1;
  kIdlReflectMissing = 2;
  kIdlReflectInvalid = 4;
  kIdlReflectEmpty = 8;

type
  TIdlMemberKind = (kConstant, kAttribute, kOperation, kStringifier, kFactory, kAlias);
  TIdlDefaultKind = (kNone, kNull, kBoolean, kNumber, kString, kSequence, kDictionary);

  PIdlType = ^TIdlType;
  TIdlType = record
    { TIdlKind }
    Kind, Flags: Byte;
    { which interface, dictionary, enumeration, callback or typed array; the type of what is in it; or the first of
      kIdlUnions }
    Ref: SmallInt;
    { of a union: how many. Of a record: the type of the keys }
    Count: SmallInt;
  end;

  PIdlDefault = ^TIdlDefault;
  TIdlDefault = record
    Kind: Byte;
    Number: Double;
    Text: PAnsiChar;
  end;

  PIdlArgument = ^TIdlArgument;
  TIdlArgument = record
    Name: PAnsiChar;
    IdlType, Flags, Default_: Word;
  end;

  PIdlFunction = ^TIdlFunction;
  TIdlFunction = record
    Result, First, Count, Required: Word;
  end;

  PIdlMember = ^TIdlMember;
  TIdlMember = record
    Name: PAnsiChar;
    { TIdlMemberKind }
    Kind: Byte;
    Flags: Word;
    { which of the names in blink.idl_names.inc }
    Code: Word;
    { the functions, of which only one can be meant; or the type of an attribute }
    First, Count: Word;
    { kIdlWords for PutForwards, or kIdlReflections }
    Extra: Word;
    { of a constant }
    Value: Double;
    { kIdlOfWindow and the like }
    Scopes: Byte;
  end;

  PIdlInterface = ^TIdlInterface;
  TIdlInterface = record
    Name: PAnsiChar;
    { always less than its own number. -1 if there is none }
    Parent: SmallInt;
    Flags, First, Count: Word;
    Constructor_, ConstructorCount: Word;
    { types, from 1. A list has only values }
    IteratedKey, IteratedValue: Word;
    { as that of a member, if there is a constructor }
    ConstructorCode: Word;
    { kIdlOfWindow and the like }
    Scopes: Byte;
  end;

  PIdlField = ^TIdlField;
  TIdlField = TIdlArgument;

  PIdlDictionary = ^TIdlDictionary;
  TIdlDictionary = record
    Name: PAnsiChar;
    Parent: SmallInt;
    { in alphabetical order }
    First, Count: Word;
  end;

  PIdlEnum = ^TIdlEnum;
  TIdlEnum = record
    Name: PAnsiChar;
    First, Count: Word;
  end;

  PIdlCallback = ^TIdlCallback;
  TIdlCallback = record
    { of the function that an object has. nil if it is a function itself }
    Name: PAnsiChar;
    Function_: Word;
    { 1 if what is no object is as good as null }
    Flags: Word;
  end;

  { an attribute of an interface that is one of the element }
  PIdlReflection = ^TIdlReflection;
  TIdlReflection = record
    Attribute: PAnsiChar;
    Flags: Word;
    { the words that it may be }
    First, Count: Word;
    Missing, Invalid, Empty: PAnsiChar;
  end;

{$I blink.idl_names.inc}

{ what is 0 is left out }
{$push}{$warn 3175 off}{$warn 3177 off}
{$I blink.idl_data.inc}
{$pop}

{ -1 if there is none }
function FindIdlInterface(Name: PAnsiChar): LongInt;
{ is it the other one, or does it come from it? }
function InheritsIdl(Interface_, Other: LongInt): Boolean;

implementation

uses
  SysUtils;

function FindIdlInterface(Name: PAnsiChar): LongInt;
begin
  Result := High(kIdlInterfaces);
  while (Result >= 0) and (StrComp(kIdlInterfaces[Result].Name, Name) <> 0) do
    Dec(Result);
end;

function InheritsIdl(Interface_, Other: LongInt): Boolean;
begin
  while Interface_ > Other do
    Interface_ := kIdlInterfaces[Interface_].Parent;
  Result := Interface_ = Other;
end;

end.
