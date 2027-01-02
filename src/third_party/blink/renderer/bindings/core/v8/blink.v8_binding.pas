{ blink.v8_binding - what stands between scripts and the objects of a page: the interfaces that a script finds, with
  their prototypes, and the way that a call takes from there into Pascal and back. After bindings/core/v8/ of Blink,
  Chromium 150.0.7871.323: v8_binding_for_core.*, idl_types.h, native_value_traits_impl.h, v8_interface_*,
    script_state.*
  and what bind_gen writes. Copyright 2009-2025 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see LICENSE.

  What is different here:

  - Blink has a program that writes C++ for each function of each interface. Here one piece of code reads the tables of
    blink.idl, and makes of the arguments what they say, as Web IDL wants it.
  - Whoever implements a function registers it under its name in blink.idl_names.inc. What nobody has registered scripts
    do not find at all, and neither an interface of which there is nothing.
  - A handler gets a TCall and must not throw: it tells the call, which throws when the handler is done. Whatever it
    calls that may run scripts goes through CallScript. }
unit blink.v8_binding;

{$mode delphi}{$H+}{$scopedenums on}{$pointermath on}{$implicitexceptions off}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  blink.heap, blink.script_wrappable, blink.idl, v8.objects, v8.isolate;

type
  TRealm = class;

  { What one argument of a call has become. Which fields mean something depends on Kind: a handler that has an argument
    of type DOMString reads Text, one with long reads Int, and so on. }
  PIdlValue = ^TIdlValue;
  TIdlValue = record
    { a TIdlKind: of a union the one that it is }
    Kind: TIdlKind;
    { of kIdlTypes }
    IdlType: Word;
    { False if it was left out and there is nothing for that case }
    IsThere: Boolean;
    { of what may be }
    IsNull: Boolean;
    { as it came, or a promise }
    Value: TTagged;
    Number: Double;
    { also of a boolean, and which word of an enumeration }
    Int: Int64;
    Text: UnicodeString;
    Obj: TScriptWrappable;
    { of a list; the fields of a dictionary; or the keys of a record, each with what belongs to it }
    Items: array of TIdlValue;
    { what somebody puts into a dictionary that does not know the name }
    ExtraNames: array of PAnsiChar;
    Extras: array of TIdlValue;
    { nil if a dictionary does not have it }
    function Field(Name: PAnsiChar): PIdlValue;
    function FieldFlag(Name: PAnsiChar): Boolean;
    function FieldText(Name: PAnsiChar): UnicodeString;
    function FieldNumber(Name: PAnsiChar): Double;
    function FieldInt(Name: PAnsiChar): Int64;
    function FieldObj(Name: PAnsiChar): TScriptWrappable;
    function FieldValue(Name: PAnsiChar): TTagged;
    { whether it is there or not }
    function Place(Name: PAnsiChar): PIdlValue;
    { these fill one }
    procedure PutText(Name: PAnsiChar; const S: UnicodeString);
    procedure PutNumber(Name: PAnsiChar; D: Double);
    procedure PutFlag(Name: PAnsiChar; Value_: Boolean);
    procedure PutObj(Name: PAnsiChar; Obj_: TScriptWrappable);
    procedure PutValue(Name: PAnsiChar; V: TTagged);
  end;

  TDOMExceptionCode = (kIndexSizeError, kHierarchyRequestError, kWrongDocumentError, kInvalidCharacterError,
    kNoModificationAllowedError, kNotFoundError, kNotSupportedError, kInUseAttributeError, kInvalidStateError,
    kSyntaxError, kInvalidModificationError, kNamespaceError, kInvalidAccessError, kTypeMismatchError, kSecurityError,
    kNetworkError, kAbortError, kURLMismatchError, kQuotaExceededError, kTimeoutError, kInvalidNodeTypeError,
    kDataCloneError, kEncodingError, kNotReadableError, kUnknownError, kConstraintError, kDataError,
    kTransactionInactiveError, kReadOnlyError, kVersionError, kOperationError, kNotAllowedError, kOptOutError);

  { The exceptions of the page, as opposed to those of JavaScript itself: they have a name that says which kind of
    trouble it was. Code is a number from old times, 0 for the newer names. }
  TDOMException = class(TScriptWrappable)
  public
    Name, Message: UnicodeString;
    Code: LongInt;
    constructor Create(ACode: TDOMExceptionCode; const AMessage: UnicodeString);
    constructor CopyOf(Other: TDOMException);
    function IdlInterface: LongInt; override;
  end;

  { One call from a script into Pascal, whether it is a method, the reading or setting of an attribute, or new. The
    handler finds its arguments here, already converted, and leaves its answer here. The objects are used again and
    again (see NewCall), so nobody may keep one. }
  TCall = class
  private
    FStack: PtrUInt;
    FMember: PIdlMember;
    FInterface: LongInt;
    FIsSetter: Boolean;
    { what is to be thrown, or TheHoleValue. Any other value can be thrown, also the number 0 }
    FError: TTagged;
    function GetArg(Index: LongInt): PIdlValue; inline;
  public
    { nil for what belongs to no object }
    This: TScriptWrappable;
    ThisValue: TTagged;
    Realm: TRealm;
    { undefined if it is not called with new }
    NewTarget: TTagged;
    { which of the functions with this name, from 0 }
    Overload: LongInt;
    Values: array of TIdlValue;
    { how many there are, with those that have a default }
    Count: LongInt;
    { what the script gets }
    Result: TTagged;
    { of a getter for names: there is nothing of that name }
    IsMissing: Boolean;

    { --- arguments, from 0. Of a setter 0 is the value --- }
    function Has(Index: LongInt): Boolean;
    function IsNull(Index: LongInt): Boolean;
    function Text(Index: LongInt): UnicodeString;
    function Int(Index: LongInt): Int64;
    function Number(Index: LongInt): Double;
    function Flag(Index: LongInt): Boolean;
    function Obj(Index: LongInt): TScriptWrappable;
    function Value(Index: LongInt): TTagged;
    property Args[Index: LongInt]: PIdlValue read GetArg;

    { --- what comes back --- }
    procedure Return(Obj: TScriptWrappable);
    procedure ReturnText(const S: UnicodeString);
    procedure ReturnTextOrNull(const S: UnicodeString; IsNull: Boolean);
    procedure ReturnInt(I: Int64);
    procedure ReturnNumber(D: Double);
    procedure ReturnFlag(B: Boolean);
    procedure ReturnNull;
    procedure ReturnValue(V: TTagged);
    { a new array }
    procedure ReturnTexts(const Texts: array of UnicodeString);
    { an array of them }
    procedure ReturnObjects(const Objects: array of TScriptWrappable);

    { --- errors --- }
    procedure Throw(Code: TDOMExceptionCode; const Message: UnicodeString);
    procedure ThrowType(const Message: UnicodeString);
    procedure ThrowRange(const Message: UnicodeString);
    { any value }
    procedure ThrowValue(V: TTagged);
    function HasThrown: Boolean; inline;
    property Interface_: LongInt read FInterface;
    property Member: PIdlMember read FMember;
  end;

  { What stands behind one member of an interface. }
  THandler = procedure(C: TCall);
  TNameArray = array of UnicodeString;

  { keeps a value that there is once }
  TValueHolder = class(TScriptWrappable)
  public
    Value: TTagged;
    constructor Create(AValue: TTagged);
    procedure Trace(Visitor: TVisitor); override;
  end;

  { of an interface whose objects have more than their properties }
  TSpecialHandlers = record
    Length: function(Obj: TScriptWrappable): LongWord;
    { argument 0 is the index or the name, and 1 the value }
    Item, SetItem, Named, SetNamed, DeleteNamed: THandler;
    Names: function(Obj: TScriptWrappable): TNameArray;
    { of those that are iterated as pairs. False behind the last }
    Pair: function(Obj: TScriptWrappable; Index: LongInt; out Key, Value: TTagged): Boolean;
    { of those for "for await": adds what is needed for that when the prototype of the interface has all its methods }
    Complete: procedure(Realm: TRealm; Prototype: TTagged);
  end;
  PSpecialHandlers = ^TSpecialHandlers;

  { A window or a Location of another origin, and the object that scripts of this one get to see in its place. The HTML
    standard describes that object under CrossOriginProperties. }
  TForeignObject = record
    Obj: TScriptWrappable;
    Facade: TTagged;
  end;

  { The two functions behind an attribute that sits on each object itself and not on the prototype. All objects of a
    realm have the same two. }
  TAccessor = record
    Member: LongInt;
    Get, Set_: TTagged;
  end;

  { what belongs to one window: V8 calls it a context, and Blink a script state }
  TRealm = class(TScriptWrappable)
  private
    FContext: TTagged;
    { FIXED_ARRAYs with a place for each interface: its constructor, and the map of its objects }
    FConstructors, FMaps: TTagged;
    { windows and the like of other origins, and what scripts of this one see of them }
    FForeign: array of TForeignObject;
    { of those that each object has for itself: they are made once }
    FAccessors: array of TAccessor;
    function AccessorOf(M, Index: LongInt; HasSetter: Boolean): TAccessor;
    function MakeInterface(Index: LongInt): TTagged;
    procedure AddMembers(Index: LongInt; Target, Constructor_: TTagged; OnlyUnforgeable: Boolean);
    procedure AddIteration(Index: LongInt; Prototype: TTagged);
  public
    { the global object: whatever scripts get when they ask for the window }
    Window: TScriptWrappable;
    { what window.event is, or nil }
    CurrentEvent: TScriptWrappable;
    { iWindow, or that of a worker }
    GlobalInterface: LongInt;
    { kIdlOfWindow and the like: what is found here }
    Scope: LongInt;
    { window.customElements, or nil if nobody has asked }
    CustomElements: TScriptWrappable;
    { of the iterators of streams, or 0 while no script has used any }
    AsyncIteratorPrototype: TTagged;
    { size of ByteLengthQueuingStrategy and, for True, of CountQueuingStrategy; 0 while no script has asked }
    SizeFunctions: array[Boolean] of TTagged;
    IsSecure: Boolean;
    { Proxy is the global object that scripts have of the window's last page, or 0. AInterface: -1 is that of a window }
    constructor Create(AWindow: TScriptWrappable; Proxy: TTagged; ASecure: Boolean; AInterface: LongInt = -1);
    procedure Trace(Visitor: TVisitor); override;
    function ConstructorOf(Index: LongInt): TTagged;
    function PrototypeOf(Index: LongInt): TTagged;
    { never 0. nil becomes null }
    function Wrap(Obj: TScriptWrappable): TTagged;
    { the global object as scripts see it }
    function GlobalProxy: TTagged;
    { NATIVE_CONTEXT }
    property Context: TTagged read FContext;
  end;

type
  TErrorName = record
    Name: PAnsiChar;
    Code: Byte;
  end;

const
  kErrorNames: array[TDOMExceptionCode] of TErrorName = ((Name: 'IndexSizeError'; Code: 1),
    (Name: 'HierarchyRequestError'; Code: 3), (Name: 'WrongDocumentError'; Code: 4),
    (Name: 'InvalidCharacterError'; Code: 5), (Name: 'NoModificationAllowedError'; Code: 7),
    (Name: 'NotFoundError'; Code: 8), (Name: 'NotSupportedError'; Code: 9), (Name: 'InUseAttributeError'; Code: 10),
    (Name: 'InvalidStateError'; Code: 11), (Name: 'SyntaxError'; Code: 12), (Name: 'InvalidModificationError';
    Code: 13), (Name: 'NamespaceError'; Code: 14), (Name: 'InvalidAccessError'; Code: 15),
    (Name: 'TypeMismatchError'; Code: 17), (Name: 'SecurityError'; Code: 18), (Name: 'NetworkError'; Code: 19),
    (Name: 'AbortError'; Code: 20), (Name: 'URLMismatchError'; Code: 21), (Name: 'QuotaExceededError'; Code: 22),
    (Name: 'TimeoutError'; Code: 23), (Name: 'InvalidNodeTypeError'; Code: 24), (Name: 'DataCloneError'; Code: 25),
    (Name: 'EncodingError'; Code: 0), (Name: 'NotReadableError'; Code: 0), (Name: 'UnknownError'; Code: 0),
    (Name: 'ConstraintError'; Code: 0), (Name: 'DataError'; Code: 0), (Name: 'TransactionInactiveError'; Code: 0),
    (Name: 'ReadOnlyError'; Code: 0), (Name: 'VersionError'; Code: 0), (Name: 'OperationError'; Code: 0),
    (Name: 'NotAllowedError'; Code: 0), (Name: 'OptOutError'; Code: 0));

  { of the object with the names of what is in a window }
  kWindowProperties = High(kIdlInterfaces) + 1;

var
  { which realm the wrapper of an object belongs to, if not to the one where it is made. May be nil }
  RealmOfObject: function(Obj: TScriptWrappable): TRealm;
  { adds what is in no interface to the global object of a new page }
  CompleteGlobal: procedure(Realm: TRealm; Global: TTagged);
  { attributes of interfaces that are attributes of elements }
  ReflectGet, ReflectSet: procedure(C: TCall; const R: TIdlReflection; const T: TIdlType);
  { onclick and all the others }
  EventHandlerGet, EventHandlerSet: THandler;
  { before and after what may change elements of a class that a script made }
  PushReactions, PopReactions: procedure;
  { of the interfaces that say HTMLConstructor }
  ConstructElement: THandler;
  { a script threw CaughtException and nobody caught it }
  ReportException: procedure(Realm: TRealm);
  { the numbers of a window: its frames }
  WindowLength: function(Realm: TRealm): LongWord;
  WindowItem: function(Realm: TRealm; Index: LongWord): TTagged;
  { a frame in the window with this name. False if there is none }
  WindowNamed: function(Realm: TRealm; const Name: UnicodeString; out Value: TTagged): Boolean;
  { Obj is a window or a Location. Is it of another origin than the scripts of Viewer? }
  IsForeign: function(Viewer: TRealm; Obj: TScriptWrappable): Boolean;
  { a page of another origin asks for something that it may not know. Throws }
  DenyAccess: procedure(Viewer: TRealm);
  { when no script runs and all microtasks are done }
  AfterMicrotasks: procedure;

{ --- who does what --- }

{ A method, or a constructor. Code is one of the constants of blink.idl_names.inc, such as Node_appendChild. }
procedure Method(Code: LongInt; Handler: THandler);
{ An attribute that is only read, or whose setting the tables describe. }
procedure Getter(Code: LongInt; Handler: THandler);
{ An attribute that can be read and set. }
procedure Attribute(Code: LongInt; Get, Set_: THandler);
{ Has somebody registered this one? }
function HasHandler(Code: LongInt): Boolean;
{ scripts find it, whether there is something of it or not }
procedure ShowInterface(Index: LongInt);
{ The handlers of an interface for list[0], form.name and the like. A new record begins with those of the interface that
  it comes from, so register the parents first. }
function SpecialHandlers(Index: LongInt): PSpecialHandlers;

{ --- realms --- }

{ The realm of the function that runs now. For a handler that is the one where the method was made. }
function CurrentRealm: TRealm;
{ of the script that called what runs now, or the current one }
function CallerRealm: TRealm;
{ nil for a context of V8 that no window stands behind. }
function RealmOfContext(Context: TTagged): TRealm;
{ the realm where a function was made, or a wrapper }
function RealmOfValue(V: TTagged): TRealm;

{ --- values --- }

{ nil if it is none, or none of that interface }
function Unwrap(V: TTagged; Interface_: LongInt = -1): TScriptWrappable;
{ Wrap of the current realm. }
function WrapObject(Obj: TScriptWrappable): TTagged;
{ for new, whose target may be a class that comes from Constructor_ }
function WrapNew(C: TCall; Obj: TScriptWrappable; Constructor_: TTagged): TTagged;
{ An array of JavaScript whose prototype is that of Realm. }
function ArrayOfObjects(Realm: TRealm; const Objects: array of TScriptWrappable): TTagged;
function ArrayOfValues(Realm: TRealm; const Values: array of TTagged): TTagged;
{ what a script sees of an argument when it gets it back. Not for dictionaries }
function ValueOf(const V: TIdlValue; Realm: TRealm): TTagged;
{ whoever keeps an argument calls this in its Trace }
procedure TraceIdlValue(const V: TIdlValue; Visitor: TVisitor);
{ of a dictionary of kIdlDictionaries, with all that has a default }
function DefaultDictionary(Dictionary: LongInt): TIdlValue;
{ A text for scripts. }
function NewText(const S: UnicodeString): TTagged;
{ a half of a pair that stands alone becomes U+FFFD }
procedure MakeWellFormed(var S: UnicodeString);
{ an array that nobody can change }
function FrozenArray(Realm: TRealm; const Values: array of TTagged): TTagged;
function FrozenTexts(Realm: TRealm; const Texts: array of UnicodeString): TTagged;
{ of a type of the tables. False if it threw: see CaughtException }
function TryConvert(IdlType: LongInt; V: TTagged; out R: TIdlValue): Boolean;
{ what is in an ArrayBuffer or a view of one }
function BytesOf(V: TTagged): RawByteString;
{ A new ArrayBuffer with these bytes. }
function NewBuffer(const Bytes: RawByteString): TTagged;
{ a Uint8Array }
function NewBytes(const Bytes: RawByteString): TTagged;
{ An empty object, as from two curly brackets in a script. }
function NewObject: TTagged;
{ Gives it an ordinary property. }
procedure SetField(Obj: TTagged; Name: PAnsiChar; Value: TTagged);
{ As a value to be thrown, with the stack of calls in it. }
function NewDOMException(Code: TDOMExceptionCode; const Message: UnicodeString): TTagged;
{ of the current realm }
function NewTypeError(const Message: UnicodeString): TTagged;
function NewRangeError(const Message: UnicodeString): TTagged;
function NewSyntaxError(const Message: UnicodeString): TTagged;

{ --- from Pascal into scripts --- }

{ False if it threw: then CaughtException has what. All microtasks run when no script runs any more }
function CallScript(Realm: TRealm; Function_, This: TTagged; const Args: array of TTagged; out Value: TTagged): Boolean;
{ the same, and tells the page if it threw }
function CallAndReport(Realm: TRealm; Function_, This: TTagged; const Args: array of TTagged): TTagged;
{ P may throw }
function RunInRealm(Realm: TRealm; P: TNestedProcedure): Boolean;
procedure CheckpointIfIdle;
{ of the script that was called first. Addresses count from its page }
function EnteredRealm: TRealm;
{ says that this is the one. The answer is what LeaveRealm needs }
function EnterRealm(Realm: TRealm): TRealm;
procedure LeaveRealm(Before: TRealm);
{ from the first one to the second one a script counts as running }
procedure HoldMicrotasks;
procedure ReleaseMicrotasks;
{ handleEvent of an object, or the function itself }
function CallbackFunction(Realm: TRealm; Callback: TTagged; Name: PAnsiChar; out Function_, This: TTagged): Boolean;

implementation

uses
  SysUtils, blink.unified_heap, v8.bootstrapper, v8.builtins, v8.builtins_typed_array, v8.contexts, v8.dictionary,
    v8.elements_kind,
    v8.execution, v8.frames,
  v8.heap,  v8.install, v8.iterator, v8.js_array_buffer, v8.js_objects, v8.map, v8.message_template, v8.messages,
    v8.object_,
  v8.promise, v8.roots, v8.string_;

const
  { slots of the functions made here }
  kMemberSlot = 0;
  kInterfaceSlot = 1;

  { how many properties a wrapper has room for before it needs more }
  kWrapperFields = 2;

var
  Handlers, Setters: array[0..kIdlCodeCount] of THandler;
  Shown: array[0..High(kIdlInterfaces)] of Boolean;
  Special: array[0..kWindowProperties] of PSpecialHandlers;
  { those that are at work, the innermost last }
  Calls: array of TCall;
  CallCount: LongInt;
  IsReady: Boolean;
  GetterId, SetterId, OperationId, InterfaceId, FactoryId, IteratorId: LongInt;
  { which of kIdlTypes is an ordinary string }
  TextType: LongInt;
  { of dictionaries that the browser fills }
  IgnoresRequired: Boolean;

procedure SetApiHooks; forward;

{ Objects whose prototype no script may change: windows, locations and what they come from. V is the object itself,
  never the proxy of a window. }
function HasFixedPrototype(V: TTagged): Boolean;
var
  Obj: TScriptWrappable;
  Realm: TRealm;
begin
  if TypeOf(V) = TInstanceType.JS_GLOBAL_OBJECT then
    Exit(True);
  Obj := Unwrap(V);
  if Obj <> nil then
    Exit(Obj.IdlInterface = iLocation);
  Realm := CurrentRealm;
  Result := (Realm <> nil) and (Realm.GlobalInterface = iWindow) and (V = Realm.PrototypeOf(iWindow));
end;

{ --- who does what --- }

{ The tables are plain arrays with one place for each member, filled once when the program starts. }
procedure Method(Code: LongInt; Handler: THandler);
begin
  Handlers[Code] := Handler;
end;

procedure Getter(Code: LongInt; Handler: THandler);
begin
  Handlers[Code] := Handler;
end;

procedure Attribute(Code: LongInt; Get, Set_: THandler);
begin
  Handlers[Code] := Get;
  Setters[Code] := Set_;
end;

function HasHandler(Code: LongInt): Boolean;
begin
  Result := Assigned(Handlers[Code]);
end;

procedure ShowInterface(Index: LongInt);
begin
  Shown[Index] := True;
end;

{ Makes the record when it is asked for the first time, as a copy of the one of the nearest parent. }
function SpecialHandlers(Index: LongInt): PSpecialHandlers;
var
  Parent: LongInt;
begin
  if Special[Index] = nil then
  begin
    New(Special[Index]);
    Special[Index]^ := Default(TSpecialHandlers);
    Parent := -1;
    if Index < kWindowProperties then
      Parent := kIdlInterfaces[Index].Parent;
    if Parent >= 0 then
      while Parent >= 0 do
      begin
        if Special[Parent] <> nil then
        begin
          Special[Index]^ := Special[Parent]^;
          Break;
        end;
        Parent := kIdlInterfaces[Parent].Parent;
      end;
  end;
  Result := Special[Index];
end;

{ The handlers for an object: those of its own interface or of the nearest one above. }
function SpecialOf(Obj: TScriptWrappable): PSpecialHandlers;
var
  I: LongInt;
begin
  I := Obj.IdlInterface;
  while (I >= 0) and (Special[I] = nil) do
    if I = kWindowProperties then
      Exit(nil)
    else
      I := kIdlInterfaces[I].Parent;
  if I < 0 then
    Exit(nil);
  Result := Special[I];
end;

{ Can this member do something? Either somebody has registered a handler, or the table alone says enough: an attribute
  that only mirrors an attribute of the element, or one like onclick. }
function IsWritten(const M: TIdlMember): Boolean;
begin
  case TIdlMemberKind(M.Kind) of
    TIdlMemberKind.kAttribute:
      Result := Assigned(Handlers[M.Code]) or ((M.Flags and kIdlReflect <> 0) and Assigned(ReflectGet)) or
        ((kIdlTypes[M.First].Flags and kIdlEventHandler <> 0) and Assigned(EventHandlerGet));
    TIdlMemberKind.kConstant, TIdlMemberKind.kAlias:
      Result := False;
  else
    Result := Assigned(Handlers[M.Code]);
  end;
end;

{ Finds out once, from the handlers, which interfaces scripts find. An interface is there if it can be constructed, if
  any of its members is written, or if one that comes from it is there. The loop runs downwards because the tables list
  parents before their children. }
procedure FindShown;
var
  I, J: LongInt;
  P: PIdlInterface;
begin
  for I := High(kIdlInterfaces) downto 0 do
  begin
    P := @kIdlInterfaces[I];
    if (P.ConstructorCode <> 0) and Assigned(Handlers[P.ConstructorCode]) then
      Shown[I] := True;
    J := 0;
    while not Shown[I] and (J < P.Count) do
    begin
      if IsWritten(kIdlMembers[P.First + J]) then
        Shown[I] := True;
      Inc(J);
    end;
    if Shown[I] and (P.Parent >= 0) then
      Shown[P.Parent] := True;
  end;
end;

{ --- values --- }

{ The empty text is one object in V8, and by far the most frequent answer. }
function NewText(const S: UnicodeString): TTagged;
begin
  if S = '' then
    Exit(EmptyString);
  Result := StringFromUnicode(S);
end;

{ The bytes of an ArrayBuffer or of the part of it that a view shows. Nothing, if the buffer has been transferred away
  or the view reaches beyond its end. }
function BytesOf(V: TTagged): RawByteString;
var
  P: PByte;
  Count, Offset: LongInt;
  Buffer: TTagged;
begin
  Result := '';
  Offset := 0;
  if TypeOf(V) = TInstanceType.JS_ARRAY_BUFFER then
  begin
    Buffer := V;
    if IsDetached(Buffer) then
      Exit;
    Count := BufferLength(Buffer);
  end
  else
  begin
    if IsOutOfBounds(V) then
      Exit;
    Buffer := PJSTypedArray(At(V)).Buffer;
    Offset := ViewByteOffset(V);
    Count := ViewByteLength(V);
  end;
  P := BufferData(Buffer);
  SetString(Result, PAnsiChar(P + Offset), Count);
end;

{ The bytes are copied, so that the script owns them. }
function NewBuffer(const Bytes: RawByteString): TTagged;
begin
  Result := NewPlainArrayBuffer(Length(Bytes));
  if Bytes <> '' then
    Move(Bytes[1], BufferData(Result)^, Length(Bytes));
end;

function NewBytes(const Bytes: RawByteString): TTagged;
begin
  Result := NewUint8Array(Length(Bytes));
  if Bytes <> '' then
    Move(Bytes[1], TypedArrayData(Result)^, Length(Bytes));
end;

function NewObject: TTagged;
begin
  Result := NewPlainObject;
end;

{ Defines the property on the object itself; a setter on some prototype is not asked. }
procedure SetField(Obj: TTagged; Name: PAnsiChar; Value: TTagged);
begin
  CreateDataProperty(Obj, ToPropertyKey(InternalizeAscii(Name)), Value, TShouldThrow.kDontThrow);
end;

{ From a value of JavaScript to the object of the page behind it. The wrapper holds only the number of that object in
  the table of all wrappables. For a window there are two kinds of values: the proxy that scripts hold, and the global
  object behind it; both lead to the window. }
function Unwrap(V: TTagged; Interface_: LongInt): TScriptWrappable;
var
  Realm: TRealm;
begin
  Result := nil;
  { The lowest bit is 0 for small whole numbers, which are kept in the value itself. }
  if V and 1 = 0 then
    Exit;
  case TypeOf(V) of
    TInstanceType.JS_API_OBJECT, TInstanceType.JS_SPECIAL_API_OBJECT:
      if PJSApiObject(At(V)).Embedded <> 0 then
        Result := WrappableAt(SmiValue(PJSApiObject(At(V)).Embedded));
    TInstanceType.JS_GLOBAL_PROXY:
      begin
        Realm := RealmOfContext(JSObject(V).Fields[0]);
        if Realm <> nil then
          Result := Realm.Window;
      end;
    TInstanceType.JS_GLOBAL_OBJECT:
      begin
        Realm := RealmOfContext(PJSGlobalObject(At(V)).NativeContext);
        if Realm <> nil then
          Result := Realm.Window;
      end;
  end;
  if (Result <> nil) and (Interface_ >= 0) and not InheritsIdl(Result.IdlInterface, Interface_) then
    Result := nil;
end;

function WrapObject(Obj: TScriptWrappable): TTagged;
begin
  Result := CurrentRealm.Wrap(Obj);
end;

{ Errors of JavaScript are made in the current realm, so that instanceof TypeError holds in the page that made the call.
  }
function NewTypeError(const Message: UnicodeString): TTagged;
begin
  Result := ConstructError(ErrorFunction(TErrorKind.kTypeError), ErrorFunction(TErrorKind.kTypeError),
    NewText(Message), UndefinedValue);
end;

function NewSyntaxError(const Message: UnicodeString): TTagged;
begin
  Result := ConstructError(ErrorFunction(TErrorKind.kSyntaxError), ErrorFunction(TErrorKind.kSyntaxError),
    NewText(Message), UndefinedValue);
end;

function NewRangeError(const Message: UnicodeString): TTagged;
begin
  Result := ConstructError(ErrorFunction(TErrorKind.kRangeError), ErrorFunction(TErrorKind.kRangeError),
    NewText(Message), UndefinedValue);
end;

constructor TDOMException.Create(ACode: TDOMExceptionCode; const AMessage: UnicodeString);
begin
  Name := UnicodeString(kErrorNames[ACode].Name);
  Code := kErrorNames[ACode].Code;
  Message := AMessage;
end;

constructor TDOMException.CopyOf(Other: TDOMException);
begin
  Name := Other.Name;
  Message := Other.Message;
  Code := Other.Code;
end;

function TDOMException.IdlInterface: LongInt;
begin
  Result := iDOMException;
end;

function NewDOMException(Code: TDOMExceptionCode; const Message: UnicodeString): TTagged;
begin
  Result := WrapObject(TDOMException.Create(Code, Message));
  CaptureErrorStack(Result, UndefinedValue);
end;

{ --- TIdlValue --- }

{ Where the value for a name is in a dictionary; nil if there is no such place. A dictionary can come from another one,
  and Items has the fields of the outermost parent first, in the order in which Web IDL wants them read. So the chain of
  parents is walked up once and then down again, counting fields. }
function FindPlace(var Value: TIdlValue; Name: PAnsiChar): PIdlValue;
var
  Chain: array[0..15] of LongInt;
  Depth, D, I, Count: LongInt;
begin
  Result := nil;
  { First the names that the browser itself has put in. }
  for I := 0 to High(Value.ExtraNames) do
    if StrComp(Value.ExtraNames[I], Name) = 0 then
      Exit(@Value.Extras[I]);
  if (Value.Kind <> TIdlKind.kDictionary) or (Value.Items = nil) then
    Exit;
  D := kIdlTypes[Value.IdlType].Ref;
  Depth := 0;
  while D >= 0 do
  begin
    Chain[Depth] := D;
    Inc(Depth);
    D := kIdlDictionaries[D].Parent;
  end;
  Count := 0;
  while Depth > 0 do
  begin
    Dec(Depth);
    D := Chain[Depth];
    for I := 0 to kIdlDictionaries[D].Count - 1 do
    begin
      if StrComp(kIdlFields[kIdlDictionaries[D].First + I].Name, Name) = 0 then
      begin
        Result := @Value.Items[Count];
        if not Result.IsThere then
        begin
          Result.IdlType := kIdlFields[kIdlDictionaries[D].First + I].IdlType;
          Result.Kind := TIdlKind(kIdlTypes[Result.IdlType].Kind);
        end;
        Exit;
      end;
      Inc(Count);
    end;
  end;
end;

{ Like Field, but makes room for a name that is not there. Events are made in this way: their fields come from the
  browser as well as from new MouseEvent(type, fields). }
function TIdlValue.Place(Name: PAnsiChar): PIdlValue;
begin
  Result := FindPlace(Self, Name);
  if Result <> nil then
    Exit;
  SetLength(ExtraNames, Length(ExtraNames) + 1);
  SetLength(Extras, Length(ExtraNames));
  ExtraNames[High(ExtraNames)] := Name;
  Result := @Extras[High(Extras)];
end;

{ Only what the script has given, or what has a default. }
function TIdlValue.Field(Name: PAnsiChar): PIdlValue;
begin
  Result := FindPlace(Self, Name);
  if (Result <> nil) and not Result.IsThere then
    Result := nil;
end;

{ Fields without a type of their own get one that fits the value. }
procedure TIdlValue.PutText(Name: PAnsiChar; const S: UnicodeString);
var
  P: PIdlValue;
begin
  P := Place(Name);
  if P.Kind = TIdlKind.kUndefined then
    P.Kind := TIdlKind.kDOMString;
  P.IsThere := True;
  P.IsNull := False;
  P.Text := S;
end;

procedure TIdlValue.PutFlag(Name: PAnsiChar; Value_: Boolean);
begin
  if Place(Name).Kind = TIdlKind.kUndefined then
    Place(Name).Kind := TIdlKind.kBoolean;
  PutNumber(Name, Ord(Value_));
end;

procedure TIdlValue.PutNumber(Name: PAnsiChar; D: Double);
var
  P: PIdlValue;
begin
  P := Place(Name);
  { of several kinds that a field may have, this one is a number }
  if P.Kind in [TIdlKind.kUndefined, TIdlKind.kUnion] then
    P.Kind := TIdlKind.kDouble;
  P.IsThere := True;
  P.IsNull := False;
  P.Number := D;
  P.Int := Trunc(D);
end;

procedure TIdlValue.PutObj(Name: PAnsiChar; Obj_: TScriptWrappable);
var
  P: PIdlValue;
begin
  P := Place(Name);
  if P.Kind = TIdlKind.kUndefined then
    P.Kind := TIdlKind.kInterface;
  P.IsThere := True;
  P.IsNull := Obj_ = nil;
  P.Obj := Obj_;
end;

procedure TIdlValue.PutValue(Name: PAnsiChar; V: TTagged);
var
  P: PIdlValue;
begin
  P := Place(Name);
  P.IsThere := True;
  P.IsNull := False;
  P.Value := V;
end;

{ These give what a handler nearly always wants for a field that is missing: False, an empty text, 0, nil or undefined.
  }
function TIdlValue.FieldFlag(Name: PAnsiChar): Boolean;
var
  P: PIdlValue;
begin
  P := Field(Name);
  Result := (P <> nil) and (P.Int <> 0);
end;

function TIdlValue.FieldText(Name: PAnsiChar): UnicodeString;
var
  P: PIdlValue;
begin
  P := Field(Name);
  if P = nil then
    Exit('');
  Result := P.Text;
end;

function TIdlValue.FieldNumber(Name: PAnsiChar): Double;
var
  P: PIdlValue;
begin
  P := Field(Name);
  if P = nil then
    Exit(0);
  Result := P.Number;
end;

function TIdlValue.FieldInt(Name: PAnsiChar): Int64;
var
  P: PIdlValue;
begin
  P := Field(Name);
  if P = nil then
    Exit(0);
  Result := P.Int;
end;

function TIdlValue.FieldObj(Name: PAnsiChar): TScriptWrappable;
var
  P: PIdlValue;
begin
  P := Field(Name);
  if P = nil then
    Exit(nil);
  Result := P.Obj;
end;

function TIdlValue.FieldValue(Name: PAnsiChar): TTagged;
var
  P: PIdlValue;
begin
  P := Field(Name);
  if P = nil then
    Exit(UndefinedValue);
  Result := P.Value;
end;

{ --- conversions. All of these may throw --- }

procedure ConvertTo(IdlType: LongInt; V: TTagged; R: PIdlValue; C: TCall; Index: LongInt); forward;
procedure ConvertDefault(Default_, IdlType: LongInt; R: PIdlValue); forward;
function Floor_(D: Double): Double; forward;
function IsTypedArrayOf(V: TTagged; Which: LongInt): Boolean; forward;

{ Throws a TypeError that begins with what was being done ("Failed to execute 'x' on 'Y': ...") if the call is known. }
procedure ThrowIn(C: TCall; const Text: UnicodeString);
var
  Error: TTagged;
begin
  if C <> nil then
  begin
    C.ThrowType(Text);
    Error := C.FError;
    C.FError := TheHoleValue;
  end
  else
    Error := NewTypeError(Text);
  Throw(Error);
end;

{ How an argument is named in the messages of Chromium. Tests and people read these, so they are the same word for word.
  }
function ParameterText(C: TCall; Index: LongInt): UnicodeString;
begin
  if (C <> nil) and C.FIsSetter then
    Result := 'Failed to convert value'
  else if Index < 0 then
    Result := 'The provided value'
  else
    Result := UnicodeString(Format('parameter %d', [Index + 1]));
end;

{ Web IDL knows eight types of whole numbers and three ways to treat what does not fit: [EnforceRange] throws, [Clamp]
  takes the nearest one, and otherwise the number wraps around as in C. }
procedure ConvertInteger(const T: TIdlType; V: TTagged; R: PIdlValue; C: TCall);
const
  { bits, and whether it has a sign }
  kBits: array[TIdlKind.kByte..TIdlKind.kUnsignedLongLong] of Byte = (8, 8, 16, 16, 32, 32, 64, 64);
  kIsSigned: array[TIdlKind.kByte..TIdlKind.kUnsignedLongLong] of Boolean = (True, False, True, False, True, False,
    True, False);
var
  D, Low_, High_, Range: Double;
  Kind: TIdlKind;
begin
  Kind := TIdlKind(T.Kind);
  { Small whole numbers need no conversion that could run a script, and most arguments are such. }
  if IsSmi(V) then
    D := SmiValue(V)
  else
    D := ToNumberValue(V);
  { Of 64 bits only those numbers count that a double holds exactly. }
  if kBits[Kind] = 64 then
  begin
    High_ := 9007199254740991.0;
    if kIsSigned[Kind] then
      Low_ := -High_
    else
      Low_ := 0;
  end
  else
  begin
    Range := Int64(1) shl kBits[Kind];
    if kIsSigned[Kind] then
      Low_ := -Range / 2
    else
      Low_ := 0;
    High_ := Low_ + Range - 1;
  end;
  if T.Flags and kIdlEnforceRange <> 0 then
  begin
    if not IsFinite(D) then
      ThrowIn(C, 'Value is not a finite number.');
    D := Int(D);
    if (D < Low_) or (D > High_) then
      ThrowIn(C, 'Value is outside the range of the type.');
  end
  else if T.Flags and kIdlClamp <> 0 then
  begin
    if IsNaN(D) then
      D := 0
    else if D < Low_ then
      D := Low_
    else if D > High_ then
      D := High_
    else
    begin
      { halves go to the even one }
      Range := Floor_(D);
      if (D - Range > 0.5) or ((D - Range = 0.5) and (Frac(Range / 2) <> 0)) then
        Range := Range + 1;
      D := Range;
    end;
  end
  { Without either of them: infinite and NaN are 0, fractions are cut off, and the rest is taken modulo 2 to the number
    of bits. }
  else if not IsFinite(D) then
    D := 0
  else
  begin
    D := Int(D);
    if (D < Low_) or (D > High_) then
    begin
      { This is 2 to the 64th, which no whole number of Pascal can hold. }
      Range := 18446744073709551616.0;
      if kBits[Kind] < 64 then
        Range := Int64(1) shl kBits[Kind];
      D := D - Floor_(D / Range) * Range;
      if kIsSigned[Kind] and (D >= Range / 2) then
        D := D - Range;
    end;
  end;
  { Adding zero makes a plain 0 of -0. }
  R.Number := D + 0.0;
  { The upper half of unsigned long long: the bits are put together by hand, as Trunc only reaches to 2 to the 63rd. }
  if D >= 9223372036854775808.0 then
    R.Int := Int64(Trunc(D - 9223372036854775808.0)) or Low(Int64)
  else
    R.Int := Trunc(D);
end;

{ JavaScript allows halves of surrogate pairs that stand alone. Nearly no text has them, so it is worth looking first. }
function IsWellFormed(const S: UnicodeString): Boolean;
var
  I: LongInt;
begin
  I := 1;
  while I <= Length(S) do
  begin
    case Ord(S[I]) of
      $D800..$DBFF:
        if (I < Length(S)) and (Ord(S[I + 1]) and $FC00 = $DC00) then
          Inc(I)
        else
          Exit(False);
      $DC00..$DFFF:
        Exit(False);
    end;
    Inc(I);
  end;
  Result := True;
end;

procedure MakeWellFormed(var S: UnicodeString);
var
  I: LongInt;
begin
  if IsWellFormed(S) then
    Exit;
  I := 1;
  while I <= Length(S) do
  begin
    if Ord(S[I]) and $F800 = $D800 then
      if (Ord(S[I]) < $DC00) and (I < Length(S)) and (Ord(S[I + 1]) and $FC00 = $DC00) then
        Inc(I)
      else
        S[I] := #$FFFD;
    Inc(I);
  end;
end;

{ which word of the enumeration it is, or -1 }
function FindWord(const E: TIdlEnum; const S: UnicodeString): LongInt;
var
  I: LongInt;
begin
  for I := 0 to E.Count - 1 do
    if UnicodeString(kIdlWords[E.First + I]) = S then
      Exit(I);
  Result := -1;
end;

{ The three types of texts and the words of an enumeration. A setter with an unknown word does nothing instead of
  throwing, which SetterCalled sees by the -1. }
procedure ConvertString(const T: TIdlType; V: TTagged; R: PIdlValue; C: TCall; Index: LongInt);
var
  I: LongInt;
begin
  if (V = NullValue) and (T.Flags and kIdlNullToEmpty <> 0) then
    Exit;
  V := ToString(V);
  R.Text := ToUnicodeString(V);
  case TIdlKind(T.Kind) of
    TIdlKind.kUSVString:
      MakeWellFormed(R.Text);
    TIdlKind.kByteString:
      for I := 1 to Length(R.Text) do
        if Ord(R.Text[I]) > 255 then
          ThrowIn(C, 'String contains non ISO-8859-1 code point.');
    TIdlKind.kEnumeration:
      begin
        R.Int := FindWord(kIdlEnums[T.Ref], R.Text);
        if (R.Int < 0) and ((C = nil) or not C.FIsSetter
          or (TIdlKind(kIdlTypes[C.Member.First].Kind) = TIdlKind.kUnion)) then
          ThrowIn(C, 'The provided value ''' + R.Text + ''' is not a valid enum value of type ' +
            UnicodeString(kIdlEnums[T.Ref].Name) + '.');
      end;
  end;
end;

{ Reads all fields that the dictionary knows from an object. The order can be seen by a script that has getters there:
  parents first, and within one dictionary by the alphabet, which is how the tables have them. null and undefined are an
  empty dictionary. }
procedure ConvertDictionary(const T: TIdlType; V: TTagged; R: PIdlValue; C: TCall; Index: LongInt);
var
  Chain: array[0..15] of LongInt;
  Depth, D, I, Place, Total: LongInt;
  F: PIdlField;
  Item: TTagged;
begin
  if (T.Ref = dCanvasContextCreationAttributesModule) and not IsReceiver(V) then
    { the one that takes anything: PermissiveDictionaryConversion }
    V := UndefinedValue
  else if not IsNullOrUndefined(V) and not IsReceiver(V) then
    ThrowIn(C, ParameterText(C, Index) + ' is not of type ''' + UnicodeString(kIdlDictionaries[T.Ref].Name) + '''.');
  D := T.Ref;
  Depth := 0;
  Total := 0;
  while D >= 0 do
  begin
    Chain[Depth] := D;
    Inc(Depth);
    Inc(Total, kIdlDictionaries[D].Count);
    D := kIdlDictionaries[D].Parent;
  end;
  R.Items := nil;
  SetLength(R.Items, Total);
  Place := 0;
  while Depth > 0 do
  begin
    Dec(Depth);
    D := Chain[Depth];
    for I := 0 to kIdlDictionaries[D].Count - 1 do
    begin
      F := @kIdlFields[kIdlDictionaries[D].First + I];
      Item := UndefinedValue;
      if IsReceiver(V) then
        Item := GetProperty(V, InternalizeAscii(F.Name));
      if Item <> UndefinedValue then
        ConvertTo(F.IdlType, Item, @R.Items[Place], C, -1)
      else if F.Default_ <> 0 then
        ConvertDefault(F.Default_, F.IdlType, @R.Items[Place])
      else if (F.Flags and kIdlRequired <> 0) and not IgnoresRequired then
        ThrowIn(C, 'Failed to read the ''' + UnicodeString(F.Name) + ''' property from ''' +
          UnicodeString(kIdlDictionaries[D].Name) + ''': Required member is undefined.');
      Inc(Place);
    end;
  end;
end;

{ Runs the iterator of the object. Method_ has been fetched before by the one who calls, because Web IDL wants it to be
  fetched only once. }
procedure ConvertList(const T: TIdlType; V, Method_: TTagged; R: PIdlValue; C: TCall);
var
  It: TIteratorRecord;
  Item: TTagged;
  Count: LongInt;
begin
  It := GetIteratorRecord(V, Method_);
  Count := 0;
  R.Items := nil;
  while IteratorStep(It, Item) do
  begin
    if Count = Length(R.Items) then
      SetLength(R.Items, Count * 2 + 8);
    ConvertTo(T.Ref, Item, @R.Items[Count], C, -1);
    Inc(Count);
  end;
  SetLength(R.Items, Count);
end;

{ An object with any names, as new Headers takes. All its own enumerable properties count. Items has a name and its
  value by turns. }
procedure ConvertRecord(const T: TIdlType; V: TTagged; R: PIdlValue; C: TCall);
var
  Keys, Key: TTagged;
  I, J, Count: LongInt;
  D: TPropertyDescriptor;
begin
  if not IsReceiver(V) then
    ThrowIn(C, 'The object can not be converted to a record.');
  Keys := OwnPropertyKeys(V, [TKeyFilter.kStrings, TKeyFilter.kSymbols]);
  Count := 0;
  R.Items := nil;
  SetLength(R.Items, FixedArray(Keys).Length * 2);
  for I := 0 to FixedArray(Keys).Length - 1 do
  begin
    Key := FixedArray(Keys).Items[I];
    if not GetOwnPropertyDescriptor(V, ToPropertyKey(Key), D) or (D.IsEnumerable <> 1) then
      Continue;
    ConvertTo(T.Count, Key, @R.Items[Count], C, -1);
    { two keys can become the same }
    J := 0;
    while (J < Count) and (R.Items[J].Text <> R.Items[Count].Text) do
      Inc(J, 2);
    ConvertTo(T.Ref, GetProperty(V, ToPropertyKey(Key), V), @R.Items[J + 1], C, -1);
    if J = Count then
      Inc(Count, 2);
  end;
  SetLength(R.Items, Count);
end;

type
  TTypeTest = set of TIdlKind;

const
  kNumericKinds = [TIdlKind.kByte..TIdlKind.kUnrestrictedDouble];
  kStringKinds = [TIdlKind.kDOMString, TIdlKind.kByteString, TIdlKind.kUSVString, TIdlKind.kEnumeration];
  kListKinds = [TIdlKind.kSequence, TIdlKind.kFrozenArray, TIdlKind.kObservableArray];
  kDictionaryKinds = [TIdlKind.kDictionary, TIdlKind.kRecord, TIdlKind.kCallbackInterface];

{ The type itself, or the first member of the union that is of one of those kinds; -1 if there is none. }
function PartOf(IdlType: LongInt; const Kinds: TTypeTest): LongInt;
var
  T: PIdlType;
  I: LongInt;
begin
  T := @kIdlTypes[IdlType];
  if TIdlKind(T.Kind) in Kinds then
    Exit(IdlType);
  if TIdlKind(T.Kind) = TIdlKind.kUnion then
    for I := 0 to T.Count - 1 do
      if TIdlKind(kIdlTypes[kIdlUnions[T.Ref + I]].Kind) in Kinds then
        Exit(kIdlUnions[T.Ref + I]);
  Result := -1;
end;

{ Is null a value of this type? Also if only one member of a union allows it. }
function IsNullableType(IdlType: LongInt): Boolean;
var
  T: PIdlType;
  I: LongInt;
begin
  T := @kIdlTypes[IdlType];
  if T.Flags and kIdlNullable <> 0 then
    Exit(True);
  if TIdlKind(T.Kind) = TIdlKind.kUnion then
    for I := 0 to T.Count - 1 do
      if kIdlTypes[kIdlUnions[T.Ref + I]].Flags and kIdlNullable <> 0 then
        Exit(True);
  Result := False;
end;

{ The member of a type that fits this very object: an interface that it implements, the kind of buffer that it is, or a
  promise; -1 if there is none. }
function PartForObject(IdlType: LongInt; V: TTagged): LongInt;
var
  T: PIdlType;
  Count, I, Part: LongInt;
  Obj: TScriptWrappable;
begin
  T := @kIdlTypes[IdlType];
  Count := 1;
  if TIdlKind(T.Kind) = TIdlKind.kUnion then
    Count := T.Count;
  Obj := Unwrap(V);
  for I := 0 to Count - 1 do
  begin
    Part := IdlType;
    if TIdlKind(T.Kind) = TIdlKind.kUnion then
      Part := kIdlUnions[T.Ref + I];
    case TIdlKind(kIdlTypes[Part].Kind) of
      TIdlKind.kInterface:
        if (Obj <> nil) and (kIdlTypes[Part].Ref >= 0) and InheritsIdl(Obj.IdlInterface, kIdlTypes[Part].Ref) then
          Exit(Part);
      TIdlKind.kArrayBuffer:
        if TypeOf(V) = TInstanceType.JS_ARRAY_BUFFER then
          Exit(Part);
      TIdlKind.kSharedArrayBuffer:
        if TypeOf(V) = TInstanceType.JS_SHARED_ARRAY_BUFFER then
          Exit(Part);
      TIdlKind.kArrayBufferView:
        if TypeOf(V) in [TInstanceType.JS_TYPED_ARRAY, TInstanceType.JS_DATA_VIEW] then
          Exit(Part);
      TIdlKind.kTypedArray:
        if IsTypedArrayOf(V, kIdlTypes[Part].Ref) then
          Exit(Part);
      TIdlKind.kPromise:
        if IsPromise(V) then
          Exit(Part);
    end;
  end;
  Result := -1;
end;

{ Finds out which member of a union the script means, and converts to that one. The order of the questions is that of
  the Web IDL standard, chapter "Union types": objects of the page, functions, lists, dictionaries, and at last the
  simple values, where a text takes anything. }
procedure ConvertUnion(IdlType: LongInt; V: TTagged; R: PIdlValue; C: TCall; Index: LongInt);
var
  Part: LongInt;
  Method_: TTagged;

  function Try_(const Kinds: TTypeTest): Boolean;
  begin
    Part := PartOf(IdlType, Kinds);
    Result := Part >= 0;
  end;

begin
  if IsNullOrUndefined(V) then
  begin
    if Try_([TIdlKind.kDictionary]) or ((V = UndefinedValue) and Try_([TIdlKind.kUndefined])) then
    begin
      ConvertTo(Part, V, R, C, Index);
      Exit;
    end;
  end;
  { An object. Lists come before dictionaries, but only for something that can be iterated. }
  if IsReceiver(V) then
  begin
    Part := PartForObject(IdlType, V);
    if (Part < 0) and IsCallable(V) then
      Part := PartOf(IdlType, [TIdlKind.kCallbackFunction]);
    if (Part < 0) and Try_(kListKinds) then
    begin
      Method_ := GetMethod(V, KeyOfName(Sym[yIterator]));
      if Method_ = UndefinedValue then
        Part := -1
      else
      begin
        R.IdlType := Part;
        R.Kind := TIdlKind(kIdlTypes[Part].Kind);
        R.IsThere := True;
        R.Value := V;
        ConvertList(kIdlTypes[Part], V, Method_, R, C);
        Exit;
      end;
    end;
    if Part < 0 then
      Part := PartOf(IdlType, kDictionaryKinds);
    if Part < 0 then
      Part := PartOf(IdlType, [TIdlKind.kObject, TIdlKind.kAny]);
    if Part >= 0 then
    begin
      ConvertTo(Part, V, R, C, Index);
      Exit;
    end;
  end;
  if (IsBoolean(V) and Try_([TIdlKind.kBoolean])) or (IsNumber(V) and Try_(kNumericKinds)) or
    (HasType(V, TInstanceType.BIGINT) and Try_([TIdlKind.kBigInt])) or Try_(kStringKinds) or Try_(kNumericKinds) or
    Try_([TIdlKind.kBoolean]) or Try_([TIdlKind.kAny]) then
    ConvertTo(Part, V, R, C, Index)
  else
    ThrowIn(C, ParameterText(C, Index) + ' is not of the right type.');
end;

{ From a value of JavaScript to one of any type of the tables. This is the heart of the unit: arguments, fields, items
  of lists and values of setters all come through here. It may run scripts (valueOf, getters, iterators) and may throw.
  }
procedure ConvertTo(IdlType: LongInt; V: TTagged; R: PIdlValue; C: TCall; Index: LongInt);
var
  T: PIdlType;
  Method_: TTagged;
begin
  T := @kIdlTypes[IdlType];
  R.Kind := TIdlKind(T.Kind);
  R.IdlType := IdlType;
  R.IsThere := True;
  R.IsNull := False;
  R.Value := V;
  R.Obj := nil;
  R.Int := 0;
  R.Number := 0;
  R.Text := '';
  R.Items := nil;
  { null for a type that has it. undefined counts as null too, unless the union has a member for undefined. }
  if IsNullOrUndefined(V) and (R.Kind <> TIdlKind.kAny) and IsNullableType(IdlType) and not ((R.Kind = TIdlKind.kUnion)
    and (V = UndefinedValue) and (PartOf(IdlType, [TIdlKind.kUndefined]) >= 0)) then
  begin
    R.IsNull := True;
    R.Value := NullValue;
    Exit;
  end;
  case R.Kind of
    TIdlKind.kUndefined, TIdlKind.kAny: ;
    TIdlKind.kBoolean:
      begin
        R.Int := Ord(ToBoolean(V));
        R.Number := R.Int;
      end;
    TIdlKind.kByte..TIdlKind.kUnsignedLongLong:
      ConvertInteger(T^, V, R, C);
    TIdlKind.kFloat..TIdlKind.kUnrestrictedDouble:
      begin
        R.Number := ToNumberValue(V);
        if (R.Kind in [TIdlKind.kFloat, TIdlKind.kDouble]) and not IsFinite(R.Number) then
          ThrowIn(C, 'The provided ' + UnicodeString(Copy('float double', 1 + 6 * Ord(R.Kind = TIdlKind.kDouble), 6)) +
            ' value is non-finite.');
        if R.Kind in [TIdlKind.kFloat, TIdlKind.kUnrestrictedFloat] then
        begin
          { float has only 32 bits. This number is the first one that would round to infinity. }
          if IsFinite(R.Number) and (Abs(R.Number) < 3.4028235677973366e38) then
            R.Number := Single(R.Number)
          else if IsFinite(R.Number) then
            if R.Kind = TIdlKind.kFloat then
              ThrowIn(C, 'The provided float value is out of range.')
            else if R.Number > 0 then
              R.Number := NumberValue(InfinityValue)
            else
              R.Number := NumberValue(MinusInfinityValue);
        end;
      end;
    TIdlKind.kBigInt:
      R.Value := ToBigInt(V);
    TIdlKind.kDOMString, TIdlKind.kByteString, TIdlKind.kUSVString, TIdlKind.kEnumeration:
      ConvertString(T^, V, R, C, Index);
    TIdlKind.kObject:
      if not IsReceiver(V) then
        ThrowIn(C, ParameterText(C, Index) + ' is not an object.');
    TIdlKind.kSymbol:
      if not HasType(V, TInstanceType.SYMBOL) then
        ThrowIn(C, ParameterText(C, Index) + ' is not a symbol.');
    TIdlKind.kInterface:
      begin
        if IsReceiver(V) and (T.Ref >= 0) then
          R.Obj := Unwrap(V, T.Ref);
        if R.Obj = nil then
          if T.Ref >= 0 then
            ThrowIn(C, ParameterText(C, Index) + ' is not of type ''' + UnicodeString(kIdlInterfaces[T.Ref].Name) +
              '''.')
          else
            ThrowIn(C, ParameterText(C, Index) + ' is not of the right type.');
      end;
    TIdlKind.kDictionary:
      ConvertDictionary(T^, V, R, C, Index);
    { Handlers of events are a special case: anything that is not an object is null there, without an error. }
    TIdlKind.kCallbackFunction:
      if kIdlCallbacks[T.Ref].Flags and 1 <> 0 then
      begin
        if not IsReceiver(V) then
        begin
          R.IsNull := True;
          R.Value := NullValue;
        end;
      end
      else if not IsCallable(V) then
        ThrowIn(C, ParameterText(C, Index) + ' is not of type ''Function''.');
    TIdlKind.kCallbackInterface:
      if not IsReceiver(V) then
        ThrowIn(C, ParameterText(C, Index) + ' is not an object.');
    TIdlKind.kSequence, TIdlKind.kFrozenArray, TIdlKind.kObservableArray:
      begin
        if not IsReceiver(V) then
          ThrowIn(C, 'The provided value cannot be converted to a sequence.');
        Method_ := GetMethod(V, KeyOfName(Sym[yIterator]));
        if Method_ = UndefinedValue then
          ThrowIn(C, 'The object must have a callable @@iterator property.');
        ConvertList(T^, V, Method_, R, C);
      end;
    TIdlKind.kRecord:
      ConvertRecord(T^, V, R, C);
    { Any value will do. One that is no promise becomes one that is fulfilled already. }
    TIdlKind.kPromise:
      R.Value := PromiseResolve(Native(TNativeSlot.sPromiseFunction), V);
    TIdlKind.kUnion:
      ConvertUnion(IdlType, V, R, C, Index);
  else
    if not IsReceiver(V) or (PartForObject(IdlType, V) < 0) then
      ThrowIn(C, ParameterText(C, Index) + ' is not of the right type.');
  end;
end;

{ --- TCall --- }

function TCall.GetArg(Index: LongInt): PIdlValue;
begin
  Result := @Values[Index];
end;

{ Was there such an argument, or is there a default for it? }
function TCall.Has(Index: LongInt): Boolean;
begin
  Result := (Index < Count) and Values[Index].IsThere;
end;

{ Also True if it is missing, since most handlers treat both in the same way. }
function TCall.IsNull(Index: LongInt): Boolean;
begin
  Result := (Index >= Count) or not Values[Index].IsThere or Values[Index].IsNull;
end;

{ For all of these an argument that is missing is empty: '', 0, False or nil. }
function TCall.Text(Index: LongInt): UnicodeString;
begin
  if Index >= Count then
    Exit('');
  Result := Values[Index].Text;
end;

function TCall.Int(Index: LongInt): Int64;
begin
  if Index >= Count then
    Exit(0);
  Result := Values[Index].Int;
end;

function TCall.Number(Index: LongInt): Double;
begin
  if Index >= Count then
    Exit(0);
  Result := Values[Index].Number;
end;

function TCall.Flag(Index: LongInt): Boolean;
begin
  Result := (Index < Count) and (Values[Index].Int <> 0);
end;

function TCall.Obj(Index: LongInt): TScriptWrappable;
begin
  if Index >= Count then
    Exit(nil);
  Result := Values[Index].Obj;
end;

{ The value as the script gave it. }
function TCall.Value(Index: LongInt): TTagged;
begin
  if (Index >= Count) or not Values[Index].IsThere then
    Exit(UndefinedValue);
  Result := Values[Index].Value;
end;

{ The wrapper of the object, the same one each time. nil becomes null. }
procedure TCall.Return(Obj: TScriptWrappable);
begin
  Result := Realm.Wrap(Obj);
end;

procedure TCall.ReturnText(const S: UnicodeString);
begin
  Result := NewText(S);
end;

procedure TCall.ReturnTextOrNull(const S: UnicodeString; IsNull: Boolean);
begin
  if IsNull then
    Result := NullValue
  else
    Result := NewText(S);
end;

procedure TCall.ReturnInt(I: Int64);
begin
  Result := NewNumberFromInt(I);
end;

procedure TCall.ReturnNumber(D: Double);
begin
  Result := NewNumber(D);
end;

procedure TCall.ReturnFlag(B: Boolean);
begin
  Result := ToBoolean_(B);
end;

procedure TCall.ReturnNull;
begin
  Result := NullValue;
end;

procedure TCall.ReturnValue(V: TTagged);
begin
  Result := V;
end;

{ A new array for each call, which the script may change as it likes. }
procedure TCall.ReturnTexts(const Texts: array of UnicodeString);
var
  I: LongInt;
begin
  Result := ArrayOfObjects(Realm, []);
  for I := 0 to High(Texts) do
    ArrayPush(Result, NewText(Texts[I]));
end;

procedure TCall.ReturnObjects(const Objects: array of TScriptWrappable);
var
  I: LongInt;
begin
  Result := NewArray([]);
  for I := 0 to High(Objects) do
    ArrayPush(Result, Realm.Wrap(Objects[I]));
end;

function TCall.HasThrown: Boolean;
begin
  Result := FError <> TheHoleValue;
end;

{ The beginning of each message, as V8ExceptionState has it. }
function Prefix(C: TCall): UnicodeString;
var
  Name, Owner: UnicodeString;
begin
  if C.FInterface < 0 then
    Exit('');
  Owner := UnicodeString(kIdlInterfaces[C.FInterface].Name);
  if C.FMember = nil then
    Exit('Failed to construct ''' + Owner + ''': ');
  Name := UnicodeString(C.FMember.Name);
  if TIdlMemberKind(C.FMember.Kind) <> TIdlMemberKind.kAttribute then
    Result := 'Failed to execute ''' + Name + ''' on ''' + Owner + ''': '
  else if C.FIsSetter then
    Result := 'Failed to set the ''' + Name + ''' property on ''' + Owner + ''': '
  else
    Result := 'Failed to read the ''' + Name + ''' property from ''' + Owner + ''': ';
end;

{ Only the first error counts: a handler may go on after it without doing harm. The exception is thrown by Finish, once
  no Pascal code of the handler is on the stack any more. }
procedure TCall.Throw(Code: TDOMExceptionCode; const Message: UnicodeString);
begin
  if FError = TheHoleValue then
    FError := NewDOMException(Code, Prefix(Self) + Message);
end;

procedure TCall.ThrowType(const Message: UnicodeString);
begin
  if FError = TheHoleValue then
    FError := NewTypeError(Prefix(Self) + Message);
end;

procedure TCall.ThrowRange(const Message: UnicodeString);
begin
  if FError = TheHoleValue then
    FError := NewRangeError(Prefix(Self) + Message);
end;

{ Mostly CaughtException: what a script threw that the handler has called. }
procedure TCall.ThrowValue(V: TTagged);
begin
  FError := V;
end;

{ For the garbage collector. While a handler runs, its arguments and its answer may be held by nothing but the TCall. }
procedure MarkCalls;

  procedure MarkIn(const V: TIdlValue);
  var
    I: LongInt;
  begin
    if V.Value <> 0 then
      MarkValue(V.Value);
    for I := 0 to High(V.Items) do
      MarkIn(V.Items[I]);
  end;

var
  I, J: LongInt;
  C: TCall;
begin
  for I := 0 to CallCount - 1 do
  begin
    C := Calls[I];
    MarkValue(C.ThisValue);
    MarkValue(C.NewTarget);
    MarkValue(C.Result);
    MarkValue(C.FError);
    for J := 0 to C.Count - 1 do
      MarkIn(C.Values[J]);
  end;
end;

{ Takes a TCall for a new call. They are kept in an array and used again, as calls into the page are frequent and always
  end in the opposite order of their beginning. }
function NewCall(Realm: TRealm; ThisValue: TTagged; Member: PIdlMember; Interface_, Room: LongInt): TCall;
var
  Place: PtrUInt;
begin
  { an exception passes over the ends of calls. Those that are gone were further inside than this one is }
  Place := PtrUInt(@Place);
  while (CallCount > 0) and (Calls[CallCount - 1].FStack <= Place) do
    Dec(CallCount);
  if CallCount = Length(Calls) then
  begin
    SetLength(Calls, CallCount + 1);
    Calls[CallCount] := TCall.Create;
  end;
  Result := Calls[CallCount];
  Result.FStack := Place;
  Result.FMember := Member;
  Result.FInterface := Interface_;
  Result.FIsSetter := False;
  Result.FError := TheHoleValue;
  Result.This := nil;
  Result.ThisValue := ThisValue;
  Result.Realm := Realm;
  Result.NewTarget := UndefinedValue;
  Result.Overload := 0;
  Result.Count := 0;
  Result.Result := UndefinedValue;
  Result.IsMissing := False;
  if Length(Result.Values) < Room then
    SetLength(Result.Values, Room + 4);
  Inc(CallCount);
end;

{ The end of each call: gives the TCall back, and throws what the handler has told, or gives its result. }
function Finish(C: TCall): TTagged;
var
  Error: TTagged;
begin
  Error := C.FError;
  Result := C.Result;
  C.FError := TheHoleValue;
  while (CallCount > 0) and (Calls[CallCount - 1] <> C) do
    Dec(CallCount);
  Dec(CallCount);
  if Error <> TheHoleValue then
    Throw(Error);
  { A script that is being stopped must not go on after the handler either. }
  if IsTerminating then
    Rethrow;
end;

{ Calls the handler. Members marked [CEReactions] may change elements of classes that a script has made; their methods
  connectedCallback and so on run right after the handler, before the script goes on. }
procedure RunHandler(C: TCall; Handler: THandler; Flags: LongInt);
begin
  if (Flags and kIdlCEReactions <> 0) and Assigned(PushReactions) then
  begin
    PushReactions();
    Handler(C);
    PopReactions();
  end
  else
    Handler(C);
end;

{ --- arguments --- }

{ Rounds down, for numbers that no whole number of Pascal can hold. }
function Floor_(D: Double): Double;
begin
  Result := Int(D);
  if Result > D then
    Result := Result - 1;
end;

{ Is it a view of just this kind, for example a Uint8Array? }
function IsTypedArrayOf(V: TTagged; Which: LongInt): Boolean;
const
  { in the order of TYPED in tools/bindings.py, from the second on }
  kKinds: array[1..12] of TElementsKind = (TElementsKind.INT8_ELEMENTS, TElementsKind.UINT8_ELEMENTS,
    TElementsKind.UINT8_CLAMPED_ELEMENTS, TElementsKind.INT16_ELEMENTS, TElementsKind.UINT16_ELEMENTS,
    TElementsKind.INT32_ELEMENTS, TElementsKind.UINT32_ELEMENTS, TElementsKind.FLOAT16_ELEMENTS,
    TElementsKind.FLOAT32_ELEMENTS, TElementsKind.FLOAT64_ELEMENTS, TElementsKind.BIGINT64_ELEMENTS,
    TElementsKind.BIGUINT64_ELEMENTS);
begin
  if Which = 0 then
    Exit(TypeOf(V) = TInstanceType.JS_DATA_VIEW);
  Result := (TypeOf(V) = TInstanceType.JS_TYPED_ARRAY) and (KindOf(V) = kKinds[Which]);
end;

{ The value that an interface file gives for an argument or a field that is missing. In a union it belongs to the member
  of the matching kind. }
procedure ConvertDefault(Default_, IdlType: LongInt; R: PIdlValue);
var
  D: PIdlDefault;
  Part: LongInt;
begin
  D := @kIdlDefaults[Default_];
  R.IdlType := IdlType;
  R.Kind := TIdlKind(kIdlTypes[IdlType].Kind);
  R.IsThere := True;
  R.IsNull := False;
  R.Value := UndefinedValue;
  R.Number := D.Number;
  R.Int := Trunc(D.Number);
  R.Text := '';
  R.Obj := nil;
  R.Items := nil;
  Part := -1;
  case TIdlDefaultKind(D.Kind) of
    TIdlDefaultKind.kNull:
      begin
        R.IsNull := True;
        R.Value := NullValue;
      end;
    TIdlDefaultKind.kBoolean:
      begin
        Part := PartOf(IdlType, [TIdlKind.kBoolean]);
        R.Value := ToBoolean_(R.Int <> 0);
      end;
    TIdlDefaultKind.kNumber:
      begin
        Part := PartOf(IdlType, kNumericKinds);
        R.Value := NewNumber(D.Number);
      end;
    TIdlDefaultKind.kString:
      begin
        Part := PartOf(IdlType, kStringKinds);
        R.Text := UnicodeString(D.Text);
        R.Value := NewText(R.Text);
        if (Part >= 0) and (kIdlTypes[Part].Kind = Ord(TIdlKind.kEnumeration)) then
          R.Int := FindWord(kIdlEnums[kIdlTypes[Part].Ref], R.Text);
      end;
    TIdlDefaultKind.kSequence:
      Part := PartOf(IdlType, kListKinds);
    TIdlDefaultKind.kDictionary:
      begin
        Part := PartOf(IdlType, [TIdlKind.kDictionary]);
        if Part >= 0 then
          ConvertTo(Part, UndefinedValue, R, nil, -1);
      end;
  end;
  if Part >= 0 then
  begin
    R.IdlType := Part;
    R.Kind := TIdlKind(kIdlTypes[Part].Kind);
  end;
end;

{ Converts one argument of a function into its place in the call. The last one can stand for any number of them. }
procedure ConvertArgument(C: TCall; const F: TIdlFunction; Index: LongInt; const A: TArguments);
var
  P: PIdlArgument;
  I: LongInt;
begin
  P := @kIdlArguments[F.First + Index];
  if P.Flags and kIdlVariadic <> 0 then
  begin
    for I := Index to A.Count - 1 do
    begin
      ConvertTo(P.IdlType, A[I], @C.Values[I], C, I);
      C.Count := I + 1;
    end;
    Exit;
  end;
  { It is missing. undefined counts as missing for an optional one. }
  if (Index >= A.Count) or ((A[Index] = UndefinedValue) and (P.Flags and kIdlOptional <> 0)) then
  begin
    if P.Default_ <> 0 then
      ConvertDefault(P.Default_, P.IdlType, @C.Values[Index])
    else
    begin
      { a dictionary is always there }
      C.Values[Index].IsThere := False;
      C.Values[Index].Value := UndefinedValue;
      C.Values[Index].Obj := nil;
      C.Values[Index].Int := 0;
      C.Values[Index].Number := 0;
      C.Values[Index].Text := '';
      C.Values[Index].Items := nil;
      if PartOf(P.IdlType, [TIdlKind.kDictionary]) >= 0 then
        ConvertTo(P.IdlType, UndefinedValue, @C.Values[Index], C, Index);
    end;
  end
  else
    ConvertTo(P.IdlType, A[Index], @C.Values[Index], C, Index);
  C.Count := Index + 1;
end;

{ The type of the argument at that place; the last one goes on forever if the function takes any number. -1 behind the
  end. }
function TypeAt(const F: TIdlFunction; Index: LongInt): LongInt;
begin
  if Index >= F.Count then
  begin
    if (F.Count = 0) or (kIdlArguments[F.First + F.Count - 1].Flags and kIdlVariadic = 0) then
      Exit(-1);
    Index := F.Count - 1;
  end;
  Result := kIdlArguments[F.First + Index].IdlType;
end;

{ Which one of several functions of the same name is meant: the "overload resolution algorithm" of Web IDL. -1: there
  are too few arguments for any of them. -2: no function takes a value of this kind. }
function PickOverload(First, Total: LongInt; const A: TArguments; C: TCall): LongInt;
var
  Fits: array[0..31] of LongInt;
  Count, I, J, D, Arguments: LongInt;
  F: PIdlFunction;
  V, Method_: TTagged;
  IsSame: Boolean;

  { Is there a function that takes such a value at the place where they differ? }
  function Find(const Kinds: TTypeTest): Boolean;
  var
    K: LongInt;
  begin
    for K := 0 to Count - 1 do
      if PartOf(TypeAt(kIdlFunctions[First + Fits[K]], D), Kinds) >= 0 then
      begin
        PickOverload := Fits[K];
        Exit(True);
      end;
    Result := False;
  end;

begin
  { arguments behind the last that any of them takes do not matter }
  Arguments := 0;
  for I := 0 to Total - 1 do
  begin
    F := @kIdlFunctions[First + I];
    if (F.Count > 0) and (kIdlArguments[F.First + F.Count - 1].Flags and kIdlVariadic <> 0) then
      Arguments := A.Count
    else if F.Count > Arguments then
      Arguments := F.Count;
  end;
  if A.Count < Arguments then
    Arguments := A.Count;
  { Fits: the functions that take this number of arguments. }
  Count := 0;
  for I := 0 to Total - 1 do
  begin
    F := @kIdlFunctions[First + I];
    if (Arguments >= F.Required) and ((Arguments <= F.Count) or (TypeAt(F^, Arguments - 1) >= 0)) then
    begin
      Fits[Count] := I;
      Inc(Count);
    end;
  end;
  if Count = 0 then
    Exit(-1);
  Result := Fits[0];
  if Count = 1 then
    Exit;
  { D becomes the first place where they want different types. Only the argument there decides. }
  D := 0;
  repeat
    IsSame := True;
    for J := 1 to Count - 1 do
      if TypeAt(kIdlFunctions[First + Fits[J]], D) <> TypeAt(kIdlFunctions[First + Fits[0]], D) then
        IsSame := False;
    if not IsSame then
      Break;
    Inc(D);
  until D >= Arguments;
  if D >= Arguments then
    Exit;
  V := A[D];
  if V = UndefinedValue then
    for J := 0 to Count - 1 do
    begin
      F := @kIdlFunctions[First + Fits[J]];
      if (D < F.Count) and (kIdlArguments[F.First + D].Flags and kIdlOptional <> 0) then
        Exit(Fits[J]);
    end;
  if IsNullOrUndefined(V) then
  begin
    for J := 0 to Count - 1 do
      if IsNullableType(TypeAt(kIdlFunctions[First + Fits[J]], D)) then
        Exit(Fits[J]);
    if Find([TIdlKind.kDictionary]) then
      Exit;
  end;
  if IsReceiver(V) then
  begin
    for J := 0 to Count - 1 do
      if PartForObject(TypeAt(kIdlFunctions[First + Fits[J]], D), V) >= 0 then
        Exit(Fits[J]);
    if IsCallable(V) and Find([TIdlKind.kCallbackFunction]) then
      Exit;
    if Find(kListKinds) then
    begin
      Method_ := GetMethod(V, KeyOfName(Sym[yIterator]));
      if Method_ <> UndefinedValue then
        Exit;
    end;
    if Find(kDictionaryKinds + [TIdlKind.kObject]) then
      Exit;
  end;
  if (IsBoolean(V) and Find([TIdlKind.kBoolean])) or (IsNumber(V) and Find(kNumericKinds)) or Find(kStringKinds) or
    Find(kNumericKinds) or Find([TIdlKind.kBoolean]) or Find([TIdlKind.kAny]) then
    Exit;
  Result := -2;
end;

{ Finds the function that is meant, and converts all arguments from left to right. }
procedure ConvertArguments(C: TCall; First, Total: LongInt; const A: TArguments);
var
  I, Least: LongInt;
  F: PIdlFunction;
begin
  if Total > 1 then
    C.Overload := PickOverload(First, Total, A, C)
  else if A.Count < kIdlFunctions[First].Required then
    C.Overload := -1;
  if C.Overload = -2 then
    ThrowIn(C, 'The provided value is not of the right type.');
  if C.Overload < 0 then
  begin
    Least := MaxInt;
    for I := First to First + Total - 1 do
      if kIdlFunctions[I].Required < Least then
        Least := kIdlFunctions[I].Required;
    ThrowIn(C, UnicodeString(Format('%d argument%s required, but only %d present.', [Least,
      Copy('s', 1, Ord(Least <> 1)), A.Count])));
  end;
  F := @kIdlFunctions[First + C.Overload];
  I := F.Count;
  if A.Count > I then
    I := A.Count;
  if Length(C.Values) < I then
    SetLength(C.Values, I + 4);
  for I := 0 to F.Count - 1 do
    ConvertArgument(C, F^, I, A);
end;

{ --- functions of scripts that come here --- }

{ The few members that pages of another origin may use, as the HTML standard lists them. They can call postMessage and
  send the page elsewhere, but never read where it is. }
function ForeignUse(const M: TIdlMember; IsSetter: Boolean): Boolean;
begin
  case M.Code of
    Window_window, Window_self, Window_closed, Window_frames, Window_length, Window_top, Window_opener, Window_parent:
      Result := not IsSetter;
    Window_location, Window_close, Window_focus, Window_blur, Window_postMessage, Location_replace: Result := True;
    Location_href: Result := IsSetter;
  else
    Result := False;
  end;
end;

{ The object that a member is called on. Members of the global object also work without one, as in
  addEventListener(...). This is also where pages of another origin are stopped. }
function FindThis(C: TCall; Interface_: LongInt; Receiver: TTagged): Boolean;
begin
  if (kIdlInterfaces[Interface_].Flags and kIdlGlobal <> 0) or (Interface_ = iEventTarget) or
    (Interface_ = iWorkerGlobalScope) then
    if IsNullOrUndefined(Receiver) then
      Receiver := C.Realm.GlobalProxy;
  C.ThisValue := Receiver;
  C.This := Unwrap(Receiver, Interface_);
  Result := C.This <> nil;
  if Result and ((C.This.IdlInterface = iWindow) or (C.This.IdlInterface = iLocation)) and Assigned(IsForeign) and
    not (ForeignUse(C.Member^, C.FIsSetter)) and IsForeign(C.Realm, C.This) then
    DenyAccess(C.Realm);
end;

{ What a method that promises something gives instead of throwing. }
function RejectedPromise(Reason: TTagged): TTagged;
begin
  Result := NewPromise;
  RejectPromise(Result, Reason);
end;

{ A member was called on an object that is not of its interface. }
procedure IllegalInvocation;
begin
  Throw(NewTypeError('Illegal invocation'));
end;

{ V8 calls this for each reading of an attribute. The function that was called has two slots, which say which member of
  which interface it is. }
function GetterCalled(const A: TArguments): TTagged;
var
  C: TCall;
  M: PIdlMember;
  I: LongInt;
begin
  M := @kIdlMembers[SmiValue(ClosureSlot(A.Callee, kMemberSlot)^)];
  I := SmiValue(ClosureSlot(A.Callee, kInterfaceSlot)^);
  C := NewCall(CurrentRealm, A.Receiver, M, I, 1);
  { On a wrong object: old attributes marked [LegacyLenientThis] say undefined, those that promise something give a
    rejected promise, and all others throw. }
  if (M.Flags and kIdlStatic = 0) and not FindThis(C, I, A.Receiver) then
  begin
    if M.Flags and kIdlLenientThis <> 0 then
      Exit(UndefinedValue);
    if TIdlKind(kIdlTypes[M.First].Kind) = TIdlKind.kPromise then
      Exit(RejectedPromise(NewTypeError('Illegal invocation')));
    IllegalInvocation;
  end;
  if Assigned(Handlers[M.Code]) then
    Handlers[M.Code](C)
  else if M.Flags and kIdlReflect <> 0 then
    ReflectGet(C, kIdlReflections[M.Extra], kIdlTypes[M.First])
  else
    EventHandlerGet(C);
  Result := Finish(C);
end;

{ The same for setting an attribute. }
function SetterCalled(const A: TArguments): TTagged;
var
  C: TCall;
  M: PIdlMember;
  I: LongInt;
  Name, Target: TTagged;
begin
  M := @kIdlMembers[SmiValue(ClosureSlot(A.Callee, kMemberSlot)^)];
  I := SmiValue(ClosureSlot(A.Callee, kInterfaceSlot)^);
  C := NewCall(CurrentRealm, A.Receiver, M, I, 1);
  C.FIsSetter := True;
  Result := UndefinedValue;
  if M.Flags and kIdlStatic = 0 then
    if not FindThis(C, I, A.Receiver) then
    begin
      if M.Flags and kIdlLenientThis <> 0 then
        Exit;
      IllegalInvocation;
    end;
  if A.Count < 1 then
    ThrowIn(C, '1 argument required, but only 0 present.');
  { An attribute that is read only but still has a setter, for one of two reasons. [Replaceable]: the script gets an
    ordinary property of that name, as after window.parent = 1. [PutForwards]: the value goes to an
    attribute of the object that is there, as in element.style = "color: red". }
  if M.Flags and kIdlReadOnly <> 0 then
  begin
    Name := InternalizeAscii(M.Name);
    if M.Flags and kIdlReplaceable <> 0 then
      CreateDataProperty(C.ThisValue, KeyOfName(Name), A[0], TShouldThrow.kThrowOnError)
    else if M.Flags and kIdlPutForwards <> 0 then
    begin
      Target := GetProperty(C.ThisValue, Name);
      if not IsReceiver(Target) then
        ThrowIn(C, 'The value is not an object.');
      SetProperty(Target, KeyOfName(InternalizeAscii(kIdlWords[M.Extra])), A[0], Target, TShouldThrow.kDontThrow);
    end;
    Exit;
  end;
  { onclick and the like take any object, and everything else is null. }
  if kIdlTypes[M.First].Flags and kIdlEventHandler <> 0 then
  begin
    C.Values[0] := Default(TIdlValue);
    C.Values[0].IsThere := True;
    C.Values[0].Value := A[0];
    C.Values[0].IsNull := not IsReceiver(A[0]);
  end
  else
    ConvertTo(M.First, A[0], @C.Values[0], C, 0);
  C.Count := 1;
  if (C.Values[0].Kind = TIdlKind.kEnumeration) and not C.Values[0].IsNull and (C.Values[0].Int < 0) then
    { a word that it does not have changes nothing }
  else if Assigned(Setters[M.Code]) then
    RunHandler(C, Setters[M.Code], M.Flags)
  else if Assigned(Handlers[M.Code]) then
  else if M.Flags and kIdlReflect <> 0 then
  begin
    if Assigned(PushReactions) then
      PushReactions();
    ReflectSet(C, kIdlReflections[M.Extra], kIdlTypes[M.First]);
    if Assigned(PopReactions) then
      PopReactions();
  end
  else
    EventHandlerSet(C);
  Finish(C);
end;

{ V8 calls this for each method. A method that promises something never throws: all errors become a rejected promise,
  even those of the conversion of its arguments. }
function OperationCalled(const A: TArguments): TTagged;
var
  Outcome: TTagged;

  procedure Run;
  var
    C: TCall;
    M: PIdlMember;
    I: LongInt;
  begin
    M := @kIdlMembers[SmiValue(ClosureSlot(A.Callee, kMemberSlot)^)];
    I := SmiValue(ClosureSlot(A.Callee, kInterfaceSlot)^);
    C := NewCall(CurrentRealm, A.Receiver, M, I, 4);
    if (M.Flags and kIdlStatic = 0) and (kIdlInterfaces[I].Flags and kIdlNamespace = 0) and not FindThis(C, I,
      A.Receiver) then
      IllegalInvocation;
    if M.Count > 0 then
      ConvertArguments(C, M.First, M.Count, A);
    RunHandler(C, Handlers[M.Code], M.Flags);
    Outcome := Finish(C);
  end;

var
  M: PIdlMember;
begin
  M := @kIdlMembers[SmiValue(ClosureSlot(A.Callee, kMemberSlot)^)];
  if (M.Count > 0) and (TIdlKind(kIdlTypes[kIdlFunctions[M.First].Result].Kind) = TIdlKind.kPromise) then
  begin
    if not TryRun(Run) then
    begin
      if IsTerminating then
        Rethrow;
      Outcome := RejectedPromise(CaughtException);
    end;
  end
  else
    Run;
  Result := Outcome;
end;

{ Gives a new object its wrapper: one of the class that was named with new. For class MyEvent extends Event, new MyEvent
  has to have the prototype of MyEvent. }
function WrapNew(C: TCall; Obj: TScriptWrappable; Constructor_: TTagged): TTagged;
var
  Own: TTagged;
begin
  Result := C.Realm.Wrap(Obj);
  if C.NewTarget <> Constructor_ then
  begin
    Own := DerivedMap(Constructor_, C.NewTarget);
    if PMap(At(Own)).Prototype <> MapOf(Result).Prototype then
      SetPrototypeOf(Result, PMap(At(Own)).Prototype, TShouldThrow.kDontThrow);
  end;
end;

{ V8 calls this for new Event(...) and all other interfaces. }
function InterfaceCalled(const A: TArguments): TTagged;
var
  C: TCall;
  I: LongInt;
  P: PIdlInterface;
  Obj: TScriptWrappable;
begin
  I := SmiValue(ClosureSlot(A.Callee, kInterfaceSlot)^);
  P := @kIdlInterfaces[I];
  if P.ConstructorCount = 0 then
    Throw(NewTypeError('Illegal constructor'));
  C := NewCall(CurrentRealm, UndefinedValue, nil, I, 4);
  if not A.IsConstructCall then
    ThrowIn(C, 'Please use the ''new'' operator, this DOM object constructor cannot be called as a function.');
  C.NewTarget := A.NewTarget;
  C.ThisValue := A.Callee;
  { Elements can only be constructed as the parent of a class that customElements knows. }
  if P.Flags and kIdlHtmlConstructor <> 0 then
  begin
    if not Assigned(ConstructElement) then
      Throw(NewTypeError('Illegal constructor'));
    ConstructElement(C);
    Exit(Finish(C));
  end;
  if not Assigned(Handlers[P.ConstructorCode]) then
    Throw(NewTypeError('Illegal constructor'));
  ConvertArguments(C, P.Constructor_, P.ConstructorCount, A);
  Handlers[P.ConstructorCode](C);
  Result := Finish(C);
  Obj := Unwrap(Result);
  if (Obj <> nil) and (A.NewTarget <> A.Callee) then
    Result := WrapNew(C, Obj, A.Callee);
end;

{ new Image(), new Option() and new Audio(): constructors with a name of their own. }
function FactoryCalled(const A: TArguments): TTagged;
var
  C: TCall;
  M: PIdlMember;
begin
  M := @kIdlMembers[SmiValue(ClosureSlot(A.Callee, kMemberSlot)^)];
  C := NewCall(CurrentRealm, UndefinedValue, M, SmiValue(ClosureSlot(A.Callee, kInterfaceSlot)^), 4);
  if not A.IsConstructCall then
    ThrowIn(C, 'Please use the ''new'' operator, this DOM object constructor cannot be called as a function.');
  C.NewTarget := A.NewTarget;
  ConvertArguments(C, M.First, M.Count, A);
  Handlers[M.Code](C);
  Result := Finish(C);
end;

{ --- pairs --- }

type
  { What entries(), keys() and values() of Headers, FormData and the like give. It keeps its place by an index, so that
    changes meanwhile are seen as the standard wants it. }
  TPairIterator = class(TScriptWrappable)
    Interface_: LongInt;
    Target: TScriptWrappable;
    Kind, Index: LongInt;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { The object between Window.prototype and EventTarget.prototype, in which elements are found by their id: the standard
    calls it the named properties object. }
  TWindowProperties = class(TScriptWrappable)
    Realm: TRealm;
    procedure Trace(Visitor: TVisitor); override;
  end;

procedure TPairIterator.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Target);
end;

procedure TWindowProperties.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Realm);
end;

const
  { what IteratorCalled does, in the first slot }
  kForEach = 3;
  kNext = 4;

{ One function for all that has to do with pairs. Its first slot says what to do: give an iterator of some kind, run
  forEach, or go on with an iterator (next). }
function IteratorCalled(const A: TArguments): TTagged;
var
  What, I, N: LongInt;
  Obj: TScriptWrappable;
  It: TPairIterator;
  Key, Value: TTagged;
  W: PJSApiObject;
begin
  What := SmiValue(ClosureSlot(A.Callee, 0)^);
  I := SmiValue(ClosureSlot(A.Callee, 1)^);
  if What = kNext then
  begin
    Obj := Unwrap(A.Receiver);
    if not (Obj is TPairIterator) or (TPairIterator(Obj).Interface_ <> I) then
      IllegalInvocation;
    It := TPairIterator(Obj);
    if (It.Target = nil) or not SpecialOf(It.Target).Pair(It.Target, It.Index, Key, Value) then
    begin
      It.Target := nil;
      Exit(NewIteratorResult(UndefinedValue, True));
    end;
    Inc(It.Index);
    case It.Kind of
      kIterateKeys: Result := Key;
      kIterateValues: Result := Value;
    else
      Result := NewArray([Key, Value]);
    end;
    Exit(NewIteratorResult(Result, False));
  end;
  Obj := Unwrap(A.Receiver, I);
  if Obj = nil then
    IllegalInvocation;
  { The index is counted here, so pairs that the function adds are visited as well. }
  if What = kForEach then
  begin
    if not IsCallable(A[0]) then
      Throw(NewTypeError('The callback provided as parameter 1 is not a function.'));
    N := 0;
    while SpecialOf(Obj).Pair(Obj, N, Key, Value) do
    begin
      Call(A[0], A[1], Value, Key, A.Receiver);
      Inc(N);
    end;
    Exit(UndefinedValue);
  end;
  It := TPairIterator.Create;
  It.Interface_ := I;
  It.Target := Obj;
  It.Kind := What;
  { its prototype is in the last slot }
  Result := NewJSObjectFromMap(NewMap(TInstanceType.JS_API_OBJECT, SizeOf(TJSApiObject), 0,
    ClosureSlot(A.Callee, 2)^));
  It.Wrapper := Result;
  W := At(Result);
  W.Embedded := Smi(It.Number);
end;

{ --- TRealm --- }

{ The context of V8 has a slot for the one who uses V8. In it is an object with the number of our realm. }
function RealmOfContext(Context: TTagged): TRealm;
var
  V: TTagged;
begin
  V := NativeOf(Context, TNativeSlot.sEmbedderData);
  if V = UndefinedValue then
    Exit(nil);
  Result := TRealm(WrappableAt(SmiValue(PJSApiObject(At(V)).Embedded)));
end;

{ Looks for the script function that is innermost on the stack. A handler runs in the realm of its method, which can be
  another one: frame.contentWindow.postMessage(...) is called by this page. }
function CallerRealm: TRealm;
var
  Base: PTagged;
begin
  Result := nil;
  Base := InnermostScriptFrame;
  if Base <> nil then
    Result := RealmOfValue(Base[kFrameClosure]);
  if Result = nil then
    Result := CurrentRealm;
end;

function CurrentRealm: TRealm;
begin
  Result := RealmOfContext(CurrentNativeContext);
end;

{ Of the proxy of a window it is the page that is in it now; of a function the page where it was made. }
function RealmOfValue(V: TTagged): TRealm;
var
  Context: TTagged;
begin
  if TypeOf(V) = TInstanceType.JS_GLOBAL_PROXY then
    Context := JSObject(V).Fields[0]
  else if TypeOf(V) in [TInstanceType.JS_API_OBJECT, TInstanceType.JS_SPECIAL_API_OBJECT] then
    Context := MapOf(V).NativeContext
  else
    Context := FunctionRealm(V);
  Result := RealmOfContext(Context);
end;

constructor TValueHolder.Create(AValue: TTagged);
begin
  Value := AValue;
end;

procedure TValueHolder.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(Value);
end;

{ Constructors and maps are held by the realm. A page that nobody holds goes together with all of them. }
procedure TRealm.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  Visitor.TraceValue(FContext);
  Visitor.TraceValue(FConstructors);
  for I := 0 to High(FForeign) do
  begin
    Visitor.Trace(FForeign[I].Obj);
    Visitor.TraceValue(FForeign[I].Facade);
  end;
  for I := 0 to High(FAccessors) do
  begin
    Visitor.TraceValue(FAccessors[I].Get);
    Visitor.TraceValue(FAccessors[I].Set_);
  end;
  Visitor.TraceValue(FMaps);
  Visitor.TraceValue(AsyncIteratorPrototype);
  Visitor.TraceValue(SizeFunctions[False]);
  Visitor.TraceValue(SizeFunctions[True]);
  Visitor.Trace(Window);
  Visitor.Trace(CurrentEvent);
  Visitor.Trace(CustomElements);
end;

{ For attributes that give the same list again and again; so no script can spoil it for the others. }
function FrozenArray(Realm: TRealm; const Values: array of TTagged): TTagged;
begin
  Result := ArrayOfValues(Realm, Values);
  SetIntegrityLevel(Result, TIntegrityLevel.kFrozen, TShouldThrow.kDontThrow);
end;

function FrozenTexts(Realm: TRealm; const Texts: array of UnicodeString): TTagged;
var
  I: LongInt;
begin
  Result := ArrayOfValues(Realm, []);
  for I := 0 to High(Texts) do
    ArrayPush(Result, NewText(Texts[I]));
  SetIntegrityLevel(Result, TIntegrityLevel.kFrozen, TShouldThrow.kDontThrow);
end;

{ Scripts only get to see this one. The global object behind it changes with each new page in the frame. }
function TRealm.GlobalProxy: TTagged;
begin
  Result := NativeOf(FContext, TNativeSlot.sGlobalProxy);
end;

{ The property length of a method: the number of arguments that it needs at least. }
function MethodLength(First, Count: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  if Count = 0 then
    Exit;
  Result := MaxInt;
  for I := First to First + Count - 1 do
    if kIdlFunctions[I].Required < Result then
      Result := kIdlFunctions[I].Required;
end;

{ A function of V8 that leads to one of the four routines above, with its member and interface in the slots. }
function NewMemberFunction(Id, Member, Interface_, Length: LongInt; const Name: RawByteString): TTagged;
begin
  Result := NewBuiltinClosure(Id, InternalizeAscii(PAnsiChar(Name)), Length, 2);
  ClosureSlot(Result, kMemberSlot)^ := Smi(Member);
  ClosureSlot(Result, kInterfaceSlot)^ := Smi(Interface_);
end;

{ The accessor of an attribute that each object has for itself. It is made for the first object and kept. }
function TRealm.AccessorOf(M, Index: LongInt; HasSetter: Boolean): TAccessor;
var
  I: LongInt;
begin
  for I := 0 to High(FAccessors) do
    if FAccessors[I].Member = M then
      Exit(FAccessors[I]);
  I := Length(FAccessors);
  SetLength(FAccessors, I + 1);
  FAccessors[I].Member := M;
  FAccessors[I].Set_ := UndefinedValue;
  FAccessors[I].Get := NewMemberFunction(GetterId, M, Index, 0, 'get ' + RawByteString(kIdlMembers[M].Name));
  if HasSetter then
    FAccessors[I].Set_ := NewMemberFunction(SetterId, M, Index, 1, 'set ' + RawByteString(kIdlMembers[M].Name));
  Result := FAccessors[I];
end;

{ Puts all members of an interface that are written and visible here into an object. Target gets those of the objects,
  mostly the prototype, and Constructor_ those that are static; either may be 0. OnlyUnforgeable: those marked
  [LegacyUnforgeable], which belong to each object itself and which no script can replace, such as window.document. }
procedure TRealm.AddMembers(Index: LongInt; Target, Constructor_: TTagged; OnlyUnforgeable: Boolean);
var
  I, Attributes: LongInt;
  M: PIdlMember;
  Key: TPropertyKey;
  Holder, Get, Set_, Unscopable: TTagged;
  Known: TAccessor;
  HasSetter: Boolean;
begin
  Unscopable := 0;
  for I := kIdlInterfaces[Index].First to kIdlInterfaces[Index].First + kIdlInterfaces[Index].Count - 1 do
  begin
    M := @kIdlMembers[I];
    if TIdlMemberKind(M.Kind) in [TIdlMemberKind.kConstant, TIdlMemberKind.kFactory, TIdlMemberKind.kAlias] then
      Continue;
    if not IsWritten(M^) or (M.Scopes and Scope = 0) or ((M.Flags and kIdlSecureContext <> 0) and not IsSecure) or
      ((M.Flags and kIdlUnforgeable <> 0) <> OnlyUnforgeable) then
      Continue;
    Holder := Target;
    if M.Flags and kIdlStatic <> 0 then
      Holder := Constructor_;
    if Holder = 0 then
      Continue;
    Key := KeyOfName(InternalizeAscii(M.Name));
    Attributes := 0;
    if M.Flags and kIdlNotEnumerable <> 0 then
      Attributes := kDontEnum;
    if OnlyUnforgeable then
      Attributes := Attributes or kDontDelete;
    { Attributes become pairs of functions, just as in a browser: scripts can read them with getOwnPropertyDescriptor. }
    if TIdlMemberKind(M.Kind) = TIdlMemberKind.kAttribute then
    begin
      HasSetter := M.Flags and (kIdlReadOnly or kIdlReplaceable or kIdlPutForwards or kIdlLenientSetter) <>
        kIdlReadOnly;
      Set_ := UndefinedValue;
      if OnlyUnforgeable then
      begin
        Known := AccessorOf(I, Index, HasSetter);
        Get := Known.Get;
        Set_ := Known.Set_;
      end
      else
      begin
        Get := NewMemberFunction(GetterId, I, Index, 0, 'get ' + RawByteString(M.Name));
        if HasSetter then
          Set_ := NewMemberFunction(SetterId, I, Index, 1, 'set ' + RawByteString(M.Name));
      end;
      SetOwnProperty(Holder, Key, NewAccessorPair(Get, Set_), Attributes, True);
    end
    else
    begin
      if OnlyUnforgeable then
        Attributes := Attributes or kReadOnly;
      SetOwnProperty(Holder, Key, NewMemberFunction(OperationId, I, Index, MethodLength(M.First, M.Count), M.Name),
        Attributes);
    end;
    { Names that must not be found within the statement with, or old pages that have a variable of this name would
      break. }
    if M.Flags and kIdlUnscopable <> 0 then
    begin
      if Unscopable = 0 then
        Unscopable := NewObjectWithPrototype(NullValue);
      AddProperty(Unscopable, Key, TrueValue, 0);
    end;
  end;
  if Unscopable <> 0 then
    AddProperty(Target, KeyOfName(Sym[yUnscopables]), Unscopable, kDontEnum or kReadOnly);
end;

{ What makes an object work with for..of. Interfaces with an index borrow the methods of Array, as the standard says.
  Those with pairs get their own. }
procedure TRealm.AddIteration(Index: LongInt; Prototype: TTagged);
var
  P: PIdlInterface;
  ArrayPrototype, F, Iterators: TTagged;

  procedure Take(Name: PAnsiChar);
  begin
    SetOwnProperty(Prototype, KeyOfName(InternalizeAscii(Name)), GetProperty(ArrayPrototype, InternalizeAscii(Name)),
      0);
  end;

  function Add(Name: PAnsiChar; What, Length: LongInt): TTagged;
  begin
    Result := NewBuiltinClosure(IteratorId, InternalizeAscii(Name), Length, 3);
    ClosureSlot(Result, 0)^ := Smi(What);
    ClosureSlot(Result, 1)^ := Smi(Index);
    ClosureSlot(Result, 2)^ := Iterators;
    if What = kNext then
      AddProperty(Iterators, KeyOfName(InternalizeAscii(Name)), Result, 0)
    else if P.Flags and kIdlSetlike <> 0 then
      { it is there, but only says that it is missing }
      SetOwnProperty(Prototype, KeyOfName(InternalizeAscii(Name)), Result, 0)
    else
      AddProperty(Prototype, KeyOfName(InternalizeAscii(Name)), Result, 0);
  end;

begin
  P := @kIdlInterfaces[Index];
  if P.Flags and kIdlAsyncIterable <> 0 then
  begin
    if (Special[Index] <> nil) and Assigned(Special[Index].Complete) then
      Special[Index].Complete(Self, Prototype);
    Exit;
  end;
  if P.Flags and kIdlMaplike <> 0 then
    Exit;
  if P.Flags and kIdlIndexedGetter <> 0 then
  begin
    ArrayPrototype := Native(TNativeSlot.sArrayPrototype);
    SetOwnProperty(Prototype, KeyOfName(Sym[yIterator]), GetProperty(ArrayPrototype, InternalizeAscii('values')),
      kDontEnum);
    if P.IteratedValue <> 0 then
    begin
      Take('entries');
      Take('forEach');
      Take('keys');
      Take('values');
    end;
  end
  else if ((P.IteratedKey <> 0) or (P.Flags and kIdlSetlike <> 0)) and (Special[Index] <> nil) and
    Assigned(Special[Index].Pair) then
  begin
    Iterators := NewObjectWithPrototype(Native(TNativeSlot.sIteratorPrototype));
    Add('next', kNext, 0);
    AddProperty(Iterators, KeyOfName(Sym[yToStringTag]), InternalizeAscii(PAnsiChar(RawByteString(P.Name) +
      ' Iterator')), kDontEnum or kReadOnly);
    F := Add('entries', kIterateEntries, 0);
    Add('forEach', kForEach, 1);
    Add('keys', kIterateKeys, 0);
    if P.Flags and kIdlSetlike <> 0 then
      F := Add('values', kIterateValues, 0)
    else
      Add('values', kIterateValues, 0);
    AddProperty(Prototype, KeyOfName(Sym[yIterator]), F, kDontEnum);
  end;
end;

{ Makes the constructor of an interface, its prototype with all members, and the map for its objects. It is done when
  somebody needs the interface for the first time: there are a thousand of them, and a page uses a few dozen. }
function TRealm.MakeInterface(Index: LongInt): TTagged;
var
  P: PIdlInterface;
  M: PIdlMember;
  Prototype, Parent, Map, Names: TTagged;
  I: LongInt;
  InstanceType: TInstanceType;
  Properties: TWindowProperties;
begin
  P := @kIdlInterfaces[Index];
  { A namespace, such as CSS, is just an object with functions. }
  if P.Flags and kIdlNamespace <> 0 then
  begin
    Result := NewPlainObject;
    FixedArray(FConstructors).Items[Index] := Result;
    AddMembers(Index, Result, Result, False);
    AddProperty(Result, KeyOfName(Sym[yToStringTag]), InternalizeAscii(P.Name), kDontEnum or kReadOnly);
    Exit;
  end;
  { The next steps find the prototype of the prototype. }
  if Index = iWindow then
    { the interface between them stands for the object with the names, made below }
    Parent := PrototypeOf(iEventTarget)
  else if P.Parent >= 0 then
    Parent := PrototypeOf(P.Parent)
  else if Index = iDOMException then
    Parent := Native(TNativeSlot.sErrorPrototype)
  else
    Parent := Native(TNativeSlot.sObjectPrototype);
  if Index = iWindow then
  begin
    Properties := TWindowProperties.Create;
    Properties.Realm := Self;
    Names := NewJSObjectFromMap(NewMap(TInstanceType.JS_SPECIAL_API_OBJECT, SizeOf(TJSApiObject), kWrapperFields,
      Parent));
    Properties.Wrapper := Names;
    AddProperty(Names, KeyOfName(Sym[yToStringTag]), InternalizeAscii('WindowProperties'), kDontEnum or kReadOnly);
    PJSApiObject(At(Names)).Embedded := Smi(Properties.Number);
    Parent := Names;
  end;
  Prototype := NewObjectWithPrototype(Parent);
  { Objects with an index or names of their own get a type for which V8 asks our hooks first. }
  InstanceType := TInstanceType.JS_API_OBJECT;
  I := Index;
  while I >= 0 do
  begin
    if kIdlInterfaces[I].Flags and kIdlExotic <> 0 then
      InstanceType := TInstanceType.JS_SPECIAL_API_OBJECT;
    I := kIdlInterfaces[I].Parent;
  end;
  Result := NewConstructorClosure(InterfaceId, InternalizeAscii(P.Name), MethodLength(P.Constructor_,
    P.ConstructorCount), 2, Prototype, InstanceType, SizeOf(TJSApiObject), kWrapperFields);
  ClosureSlot(Result, kInterfaceSlot)^ := Smi(Index);
  Map := InitialMap(Result);
  { V8 asks IsForeign before each access. }
  if Index = iLocation then
    PMap(At(Map)).Flags := PMap(At(Map)).Flags + [TMapFlag.kIsAccessCheckNeeded];
  { document.all: typeof says that it is undefined, and it can be called like a function. }
  if Index = iHTMLAllCollection then
    PMap(At(Map)).Flags := PMap(At(Map)).Flags + [TMapFlag.kIsUndetectable, TMapFlag.kIsCallable];
  FixedArray(FConstructors).Items[Index] := Result;
  FixedArray(FMaps).Items[Index] := Map;
  if (P.Parent >= 0) and (kIdlInterfaces[P.Parent].Flags and kIdlNoObject = 0) then
    SetConstructorParent(Result, ConstructorOf(P.Parent));
  { Constants, such as Node.TEXT_NODE, are on the constructor and on the prototype. }
  for I := P.First to P.First + P.Count - 1 do
  begin
    M := @kIdlMembers[I];
    if (TIdlMemberKind(M.Kind) = TIdlMemberKind.kConstant) and (M.Scopes and Scope <> 0) then
    begin
      AddProperty(Result, KeyOfName(InternalizeAscii(M.Name)), NewNumber(M.Value), kDontDelete or kReadOnly);
      AddProperty(Prototype, KeyOfName(InternalizeAscii(M.Name)), NewNumber(M.Value), kDontDelete or kReadOnly);
    end;
  end;
  { The members of Window are on the window itself, see Create. }
  if P.Flags and kIdlGlobal <> 0 then
    AddMembers(Index, 0, Result, False)
  else
  begin
    AddMembers(Index, Prototype, Result, False);
    AddIteration(Index, Prototype);
  end;
  AddProperty(Prototype, KeyOfName(Sym[yToStringTag]), InternalizeAscii(P.Name), kDontEnum or kReadOnly);
end;

{ Makes the interface if it is not there yet. That has to happen with the context of this realm as the current one,
  since all prototypes are taken from there. }
function TRealm.ConstructorOf(Index: LongInt): TTagged;
var
  Saved: TTagged;
begin
  Result := FixedArray(FConstructors).Items[Index];
  if Result <> UndefinedValue then
    Exit;
  Saved := CurrentNativeContext;
  CurrentNativeContext := FContext;
  Result := MakeInterface(Index);
  CurrentNativeContext := Saved;
end;

function TRealm.PrototypeOf(Index: LongInt): TTagged;
begin
  ConstructorOf(Index);
  Result := PMap(At(FixedArray(FMaps).Items[Index])).Prototype;
end;

{ Few interfaces have members that sit on each object, so most wrappers need nothing but their map. }
var
  { Asked for each new wrapper, so the answer is kept. 0: nobody has looked yet, 1: no, 2: yes }
  KnownUnforgeable: array[0..High(kIdlInterfaces)] of Byte;

function HasUnforgeable(Index: LongInt): Boolean;
var
  I: LongInt;
begin
  if KnownUnforgeable[Index] = 0 then
  begin
    KnownUnforgeable[Index] := 1;
    for I := kIdlInterfaces[Index].First to kIdlInterfaces[Index].First + kIdlInterfaces[Index].Count - 1 do
      if (kIdlMembers[I].Flags and kIdlUnforgeable <> 0) and IsWritten(kIdlMembers[I]) then
        KnownUnforgeable[Index] := 2;
  end;
  Result := KnownUnforgeable[Index] = 2;
end;

{ The one wrapper of an object. It is made when a script gets hold of the object for the first time, and remains as long
  as either of them is alive. Objects that belong to another page, for example the nodes of its document, are wrapped
  there. }
function TRealm.Wrap(Obj: TScriptWrappable): TTagged;
var
  Index: LongInt;
  Other: TRealm;
  Saved: TTagged;
begin
  if Obj = nil then
    Exit(NullValue);
  Result := Obj.Wrapper;
  if Result <> 0 then
    Exit;
  if Assigned(RealmOfObject) then
  begin
    Other := RealmOfObject(Obj);
    if (Other <> nil) and (Other <> Self) then
      Exit(Other.Wrap(Obj));
  end;
  Index := Obj.IdlInterface;
  if Index < 0 then
    Exit(NullValue);
  ConstructorOf(Index);
  Saved := CurrentNativeContext;
  CurrentNativeContext := FContext;
  Result := NewJSObjectFromMap(FixedArray(FMaps).Items[Index]);
  Obj.Wrapper := Result;
  PJSApiObject(At(Result)).Embedded := Smi(Obj.Number);
  while Index >= 0 do
  begin
    if HasUnforgeable(Index) then
      AddMembers(Index, Result, 0, True);
    Index := kIdlInterfaces[Index].Parent;
  end;
  CurrentNativeContext := Saved;
end;

{ Makes the global object of a page with everything that scripts find in it. The constructors of all interfaces are
  added as properties without a value; V8 asks ApiMakeValue when one is used. }
constructor TRealm.Create(AWindow: TScriptWrappable; Proxy: TTagged; ASecure: Boolean; AInterface: LongInt);
var
  Saved, G, Data: TTagged;
  I, J: LongInt;
  P: PIdlInterface;

  procedure AddLazy(Name: PAnsiChar);
  var
    Key: TPropertyKey;
  begin
    Key := KeyOfName(InternalizeAscii(Name));
    if not HasOwnProperty(G, Key) then
      AddProperty(G, Key, 0, kDontEnum, True, NewNativeInfo(Key.Name, Ord(TNativeProperty.kLazy)));
  end;

begin
  Window := AWindow;
  IsSecure := ASecure;
  GlobalInterface := AInterface;
  Scope := kIdlOfWindow;
  if AInterface < 0 then
    GlobalInterface := iWindow
  else if AInterface = iDedicatedWorkerGlobalScope then
    Scope := kIdlOfDedicatedWorker
  else
    Scope := kIdlOfSharedWorker;
  { What has to be done once in the program, before the first realm. }
  if not IsReady then
  begin
    IsReady := True;
    FindShown;
    GetterId := RegisterBuiltin(GetterCalled);
    SetterId := RegisterBuiltin(SetterCalled);
    OperationId := RegisterBuiltin(OperationCalled);
    InterfaceId := RegisterBuiltin(InterfaceCalled);
    FactoryId := RegisterBuiltin(FactoryCalled);
    IteratorId := RegisterBuiltin(IteratorCalled);
    SetApiHooks;
  end;
  Saved := CurrentNativeContext;
  FContext := CreateNativeContext(Proxy);
  FConstructors := NewFixedArray(Length(kIdlInterfaces));
  FMaps := NewFixedArray(Length(kIdlInterfaces));
  { The object by which RealmOfContext finds this realm again. }
  Data := NewJSObjectFromMap(NewMap(TInstanceType.JS_API_OBJECT, SizeOf(TJSApiObject), 0, NullValue));
  Wrapper := Data;
  PJSApiObject(At(Data)).Embedded := Smi(Number);
  SetNative(TNativeSlot.sEmbedderData, Data);
  Window.Wrapper := GlobalProxy;
  G := Global;
  JSObject(G).Map := MapWithPrototype(JSObject(G).Map, PrototypeOf(GlobalInterface));
  { Methods and attributes of the global object are properties of its own. }
  AddMembers(GlobalInterface, G, 0, True);
  AddMembers(GlobalInterface, G, 0, False);
  { Each interface under its name; besides it other names for it, such as webkitURL, and constructors such as Image. }
  for I := 0 to High(kIdlInterfaces) do
  begin
    P := @kIdlInterfaces[I];
    if not Shown[I] or (P.Scopes and Scope = 0) or (P.Flags and kIdlNoObject <> 0) or
      ((P.Flags and kIdlInterfaceSecure <> 0) and not IsSecure) then
      Continue;
    AddLazy(P.Name);
    for J := P.First to P.First + P.Count - 1 do
      if (kIdlMembers[J].Scopes and Scope <> 0) and (TIdlMemberKind(kIdlMembers[J].Kind) = TIdlMemberKind.kAlias) or
        ((TIdlMemberKind(kIdlMembers[J].Kind) =
        TIdlMemberKind.kFactory) and Assigned(Handlers[kIdlMembers[J].Code])) then
        AddLazy(kIdlMembers[J].Name);
  end;
  if Scope = kIdlOfWindow then
    AddProperty(G, KeyOfName(Sym[yToStringTag]), InternalizeAscii('Window'), kDontEnum or kReadOnly);
  if Assigned(CompleteGlobal) then
    CompleteGlobal(Self, G);
  CurrentNativeContext := Saved;
  if Saved = 0 then
    CurrentNativeContext := FContext;
end;

{ --- objects of other origins --- }

function NameOf(const Key: TPropertyKey): UnicodeString; forward;
function IsSymbolKey(const Key: TPropertyKey): Boolean; forward;

{ V8 asks what stands in the place of V for the scripts that run now. 0: V itself. For a window of another origin it is
  a small object with the few allowed members, whose functions belong to the realm of the viewer. It is made once for
  each viewer and window. }
function ApiForeign(V: TTagged): TTagged;
const
  kOfWindow: array[0..12] of LongInt = (Window_window, Window_self, Window_location, Window_close, Window_closed,
    Window_focus, Window_blur, Window_frames, Window_length, Window_top, Window_opener, Window_parent,
    Window_postMessage);
  kOfLocation: array[0..1] of LongInt = (Location_href, Location_replace);
var
  Viewer: TRealm;
  Obj: TScriptWrappable;
  I: LongInt;

  procedure Add(Code, Index: LongInt);
  var
    I: LongInt;
    M: PIdlMember;
    Key: TPropertyKey;
    Get, Set_: TTagged;
  begin
    for I := kIdlInterfaces[Index].First to kIdlInterfaces[Index].First + kIdlInterfaces[Index].Count - 1 do
    begin
      M := @kIdlMembers[I];
      if M.Code <> Code then
        Continue;
      Key := KeyOfName(InternalizeAscii(M.Name));
      if TIdlMemberKind(M.Kind) = TIdlMemberKind.kAttribute then
      begin
        Get := UndefinedValue;
        Set_ := UndefinedValue;
        if ForeignUse(M^, False) then
          Get := NewMemberFunction(GetterId, I, Index, 0, 'get ' + RawByteString(M.Name));
        if ForeignUse(M^, True) then
          Set_ := NewMemberFunction(SetterId, I, Index, 1, 'set ' + RawByteString(M.Name));
        SetOwnProperty(Result, Key, NewAccessorPair(Get, Set_), kDontEnum, True);
      end
      else
        AddProperty(Result, Key, NewMemberFunction(OperationId, I, Index, MethodLength(M.First, M.Count), M.Name),
          kDontEnum or kReadOnly);
      Exit;
    end;
  end;

begin
  if not Assigned(IsForeign) or ((TypeOf(V) = TInstanceType.JS_GLOBAL_PROXY) and
    (JSObject(V).Fields[0] = CurrentNativeContext)) then
    Exit(0);
  Viewer := CurrentRealm;
  Obj := Unwrap(V);
  if (Viewer = nil) or (Obj = nil) or not IsForeign(Viewer, Obj) then
    Exit(0);
  for I := 0 to High(Viewer.FForeign) do
    if Viewer.FForeign[I].Obj = Obj then
      Exit(Viewer.FForeign[I].Facade);
  Result := NewObjectWithPrototype(NullValue);
  if Obj.IdlInterface = iLocation then
    for I := 0 to High(kOfLocation) do
      Add(kOfLocation[I], iLocation)
  else
    for I := 0 to High(kOfWindow) do
      Add(kOfWindow[I], iWindow);
  { These four are undefined instead of throwing, so that promises, String() and instanceof can cope with such an
    object. }
  AddProperty(Result, KeyOfName(InternalizeAscii('then')), UndefinedValue, kDontEnum or kReadOnly);
  AddProperty(Result, KeyOfName(Sym[yToStringTag]), UndefinedValue, kDontEnum or kReadOnly);
  AddProperty(Result, KeyOfName(Sym[yHasInstance]), UndefinedValue, kDontEnum or kReadOnly);
  AddProperty(Result, KeyOfName(Sym[yIsConcatSpreadable]), UndefinedValue, kDontEnum or kReadOnly);
  SetLength(Viewer.FForeign, Length(Viewer.FForeign) + 1);
  Viewer.FForeign[High(Viewer.FForeign)].Obj := Obj;
  Viewer.FForeign[High(Viewer.FForeign)].Facade := Result;
end;

{ What is not in that small object: the frames of the window, by number or by name. }
function ApiForeignItem(V: TTagged; const Key: TPropertyKey; out Value: TTagged): Boolean;
var
  Realm: TRealm;
begin
  Value := UndefinedValue;
  if TypeOf(V) <> TInstanceType.JS_GLOBAL_PROXY then
    Exit(False);
  Realm := RealmOfContext(JSObject(V).Fields[0]);
  if Key.Name = 0 then
  begin
    Result := Key.Index < WindowLength(Realm);
    if Result then
      Value := WindowItem(Realm, Key.Index);
  end
  else
    Result := not IsSymbolKey(Key) and WindowNamed(Realm, NameOf(Key), Value);
end;

{ Everything else is refused. }
procedure ApiDeny(V: TTagged);
begin
  DenyAccess(CurrentRealm);
end;

{ --- objects with more than their properties --- }

function NameOf(const Key: TPropertyKey): UnicodeString;
begin
  Result := ToUnicodeString(KeyToValue(Key));
end;

function IsSymbolKey(const Key: TPropertyKey): Boolean;
begin
  Result := (Key.Name <> 0) and (TypeOf(Key.Name) = TInstanceType.SYMBOL);
end;

{ What an object and all that it comes from can do beyond ordinary properties. }
function FlagsOf(Obj: TScriptWrappable): LongInt;
var
  I: LongInt;
begin
  if Obj is TWindowProperties then
    Exit(kIdlNamedGetter or kIdlUnenumerableNames);
  Result := 0;
  I := Obj.IdlInterface;
  while I >= 0 do
  begin
    Result := Result or (kIdlInterfaces[I].Flags and (kIdlExotic or kIdlIndexedSetter or kIdlNamedSetter or
      kIdlNamedDeleter or kIdlOverrideBuiltIns or kIdlUnenumerableNames));
    I := kIdlInterfaces[I].Parent;
  end;
end;

{ The object with the names of a window is of no interface, so it has a place of its own in the table. }
function HandlersOf(Obj: TScriptWrappable): PSpecialHandlers;
begin
  if Obj is TWindowProperties then
    Result := Special[kWindowProperties]
  else
    Result := SpecialOf(Obj);
end;

{ Calls a getter or setter that has no name. Argument 0 is the index or the name. Value: TheHoleValue if there is none;
  0 is a number like any other. WantsText: the setter takes a text, as that of dataset does. Found becomes False if the
  handler says that there is nothing under this name. }
function CallSpecial(Obj: TScriptWrappable; V: TTagged; Handler: THandler; const Key: TPropertyKey; IsIndex: Boolean;
  Value: TTagged; WantsText: Boolean; out Found: Boolean): TTagged;
var
  C: TCall;
begin
  C := NewCall(RealmOfContext(MapOf(V).NativeContext), V, nil, -1, 2);
  C.This := Obj;
  if Obj is TWindowProperties then
    C.This := TWindowProperties(Obj).Realm.Window;
  C.Values[0].IsThere := True;
  C.Values[0].IsNull := False;
  C.Values[0].Items := nil;
  C.Values[0].Value := UndefinedValue;
  if IsIndex then
  begin
    C.Values[0].Int := Key.Index;
    C.Values[0].Text := '';
  end
  else
    C.Values[0].Text := NameOf(Key);
  C.Count := 1;
  if Value <> TheHoleValue then
  begin
    C.Values[1].Items := nil;
    C.Values[1].Value := UndefinedValue;
    C.Count := 2;
    if WantsText then
      ConvertTo(TextType, Value, @C.Values[1], C, 0)
    else
    begin
      C.Values[1].IsThere := True;
      C.Values[1].IsNull := IsNullOrUndefined(Value);
      C.Values[1].Value := Value;
      C.Values[1].Obj := Unwrap(Value);
    end;
    RunHandler(C, Handler, kIdlCEReactions);
  end
  else
    Handler(C);
  Found := not C.IsMissing;
  Result := Finish(C);
end;

{ Does an ordinary property go before the names of the object? So form.submit stays the method, even if a field is named
  submit. With [LegacyOverrideBuiltIns] the names win. The names of a window are the exception in the other direction. }
function IsHidden(V: TTagged; const Key: TPropertyKey; Obj: TScriptWrappable; Flags: LongInt): Boolean;
var
  P: TOwnProperty;
begin
  if Flags and kIdlOverrideBuiltIns <> 0 then
    Exit(False);
  if GetOwnOrdinary(V, Key, P) then
    Exit(True);
  Result := (MapOf(V).Prototype <> NullValue) and HasProperty(MapOf(V).Prototype, Key);
end;

{ V8 asks for a property that such an object has of its own: list[3], or form.city. False if there is none; then the
  ordinary way goes on. }
function ApiGetOwn(V: TTagged; const Key: TPropertyKey; out Value: TTagged; out Attributes: LongInt): Boolean;
var
  Obj: TScriptWrappable;
  H: PSpecialHandlers;
  Flags: LongInt;
  Realm: TRealm;
begin
  { window[0] is the first frame. }
  if TypeOf(V) = TInstanceType.JS_GLOBAL_PROXY then
  begin
    Realm := RealmOfContext(JSObject(V).Fields[0]);
    if (Realm = nil) or not Assigned(WindowLength) or (Key.Index >= WindowLength(Realm)) then
      Exit(False);
    Value := WindowItem(Realm, Key.Index);
    Attributes := kReadOnly;
    Exit(True);
  end;
  Result := False;
  if IsSymbolKey(Key) then
    Exit;
  Obj := Unwrap(V);
  H := HandlersOf(Obj);
  if H = nil then
    Exit;
  Flags := FlagsOf(Obj);
  Attributes := 0;
  if (Flags and kIdlIndexedGetter <> 0) and (Key.Name = 0) then
  begin
    if Key.Index >= H.Length(Obj) then
      Exit(False);
    if Flags and kIdlIndexedSetter = 0 then
      Attributes := kReadOnly;
    Value := CallSpecial(Obj, V, H.Item, Key, True, TheHoleValue, False, Result);
    Exit(True);
  end;
  if (Flags and kIdlNamedGetter = 0) or not Assigned(H.Named) then
    Exit;
  Value := CallSpecial(Obj, V, H.Named, Key, False, TheHoleValue, False, Result);
  if not Result then
    Exit;
  if IsHidden(V, Key, Obj, Flags) then
    Exit(False);
  if (Flags and kIdlNamedSetter = 0) and not (Obj is TWindowProperties) then
    Attributes := kReadOnly;
  if Flags and kIdlUnenumerableNames <> 0 then
    Attributes := Attributes or kDontEnum;
end;

{ list[3] = value, or dataset.city = value. False: it is an ordinary property. }
function ApiSet(V: TTagged; const Key: TPropertyKey; Value: TTagged): Boolean;
var
  Obj: TScriptWrappable;
  H: PSpecialHandlers;
  Flags: LongInt;
  Found: Boolean;
begin
  Result := False;
  if IsSymbolKey(Key) then
    Exit;
  Obj := Unwrap(V);
  H := HandlersOf(Obj);
  if H = nil then
    Exit;
  Flags := FlagsOf(Obj);
  if (Key.Name = 0) and (Flags and kIdlIndexedGetter <> 0) then
  begin
    if (Flags and kIdlIndexedSetter = 0) or not Assigned(H.SetItem) then
      Exit;
    CallSpecial(Obj, V, H.SetItem, Key, True, Value, False, Found);
    Exit(True);
  end;
  if (Flags and kIdlNamedSetter = 0) or not Assigned(H.SetNamed) then
    Exit;
  { what is a property of the interface goes there }
  if IsHidden(V, Key, Obj, Flags) then
    Exit;
  CallSpecial(Obj, V, H.SetNamed, Key, False, Value, True, Found);
  Result := True;
end;

{ The same by Object.defineProperty. Result: we have dealt with it. Result_: and it worked. }
function ApiDefine(V: TTagged; const Key: TPropertyKey; const D: TPropertyDescriptor; out Result_: Boolean): Boolean;
var
  Obj: TScriptWrappable;
  H: PSpecialHandlers;
  Flags: LongInt;
  Found: Boolean;
  P: TOwnProperty;
begin
  Result := False;
  Result_ := False;
  if IsSymbolKey(Key) then
    Exit;
  if TypeOf(V) = TInstanceType.JS_GLOBAL_PROXY then
    Exit(Assigned(WindowLength));
  Obj := Unwrap(V);
  H := HandlersOf(Obj);
  if Obj is TWindowProperties then
    Exit(True);
  if H = nil then
    Exit;
  Flags := FlagsOf(Obj);
  if (Key.Name = 0) and (Flags and kIdlIndexedGetter <> 0) then
  begin
    if D.IsAccessor or (Flags and kIdlIndexedSetter = 0) or not Assigned(H.SetItem) then
      Exit(True);
    CallSpecial(Obj, V, H.SetItem, Key, True, D.Value, False, Found);
    Result_ := True;
    Exit(True);
  end;
  if (Flags and kIdlNamedGetter = 0) or not Assigned(H.Named) then
    Exit;
  if (Flags and kIdlOverrideBuiltIns = 0) and GetOwnOrdinary(V, Key, P) then
    Exit;
  if (Flags and kIdlNamedSetter <> 0) and Assigned(H.SetNamed) then
  begin
    if D.IsAccessor then
      Exit(True);
    CallSpecial(Obj, V, H.SetNamed, Key, False, D.Value, True, Found);
    Result_ := True;
    Exit(True);
  end;
  CallSpecial(Obj, V, H.Named, Key, False, TheHoleValue, False, Found);
  Result := Found;
end;

{ delete dataset.city and the like. Numbers within the list cannot be deleted. }
function ApiDelete(V: TTagged; const Key: TPropertyKey; out Result_: Boolean): Boolean;
var
  Obj: TScriptWrappable;
  H: PSpecialHandlers;
  Flags: LongInt;
  Found: Boolean;
  Realm: TRealm;
begin
  Result := False;
  Result_ := False;
  if IsSymbolKey(Key) then
    Exit;
  if TypeOf(V) = TInstanceType.JS_GLOBAL_PROXY then
  begin
    Realm := RealmOfContext(JSObject(V).Fields[0]);
    Exit((Realm <> nil) and Assigned(WindowLength) and (Key.Index < WindowLength(Realm)));
  end;
  Obj := Unwrap(V);
  if Obj is TWindowProperties then
    Exit(True);
  H := HandlersOf(Obj);
  if H = nil then
    Exit;
  Flags := FlagsOf(Obj);
  if (Key.Name = 0) and (Flags and kIdlIndexedGetter <> 0) then
  begin
    Result_ := Key.Index >= H.Length(Obj);
    Exit(True);
  end;
  if (Flags and kIdlNamedGetter = 0) or not Assigned(H.Named) then
    Exit;
  CallSpecial(Obj, V, H.Named, Key, False, TheHoleValue, False, Found);
  if not Found or IsHidden(V, Key, Obj, Flags) then
    Exit;
  Result := True;
  if (Flags and kIdlNamedDeleter = 0) or not Assigned(H.DeleteNamed) then
    Exit;
  { there is no value, but it changes things }
  CallSpecial(Obj, V, H.DeleteNamed, Key, False, UndefinedValue, False, Found);
  Result_ := True;
end;

{ What Object.keys and for..in find: first the numbers, then the names, without those that are hidden by something else.
  }
function ApiKeys(V: TTagged; OnlyEnumerable: Boolean): TTagged;
var
  Obj: TScriptWrappable;
  H: PSpecialHandlers;
  Flags, Count, Total, I, Kept: LongInt;
  Names: TNameArray;
  Realm: TRealm;
begin
  Result := EmptyFixedArray;
  Count := 0;
  Names := nil;
  Flags := 0;
  if TypeOf(V) = TInstanceType.JS_GLOBAL_PROXY then
  begin
    Realm := RealmOfContext(JSObject(V).Fields[0]);
    if (Realm <> nil) and Assigned(WindowLength) then
      Count := WindowLength(Realm);
  end
  else
  begin
    Obj := Unwrap(V);
    if Obj is TWindowProperties then
      Exit;
    H := HandlersOf(Obj);
    if H = nil then
      Exit;
    Flags := FlagsOf(Obj);
    if Flags and kIdlIndexedGetter <> 0 then
      Count := H.Length(Obj);
    if (Flags and kIdlNamedGetter <> 0) and Assigned(H.Names) and not (OnlyEnumerable and
      (Flags and kIdlUnenumerableNames <> 0)) then
      Names := H.Names(Obj);
  end;
  Total := Count + Length(Names);
  if Total = 0 then
    Exit;
  Result := NewFixedArray(Total);
  for I := 0 to Count - 1 do
    FixedArray(Result).Items[I] := NumberToString(Smi(I));
  Kept := Count;
  for I := 0 to High(Names) do
  begin
    FixedArray(Result).Items[Kept] := NewText(Names[I]);
    if not IsHidden(V, ToPropertyKey(FixedArray(Result).Items[Kept]), Obj, Flags) then
      Inc(Kept);
  end;
  if Kept < Total then
    Result := CopyFixedArray(Result, Kept, Kept);
end;

{ Somebody uses a name of the global object that was added without a value: an interface, another name for one, or a
  constructor such as Image. }
function ApiMakeValue(Holder, Name: TTagged): TTagged;
var
  Realm: TRealm;
  Text: RawByteString;
  I, J: LongInt;
  M: PIdlMember;
  Saved: TTagged;
begin
  Realm := RealmOfContext(PJSGlobalObject(At(Holder)).NativeContext);
  Text := ToUtf8(Name);
  I := FindIdlInterface(PAnsiChar(Text));
  if I >= 0 then
    Exit(Realm.ConstructorOf(I));
  Result := UndefinedValue;
  for I := 0 to High(kIdlInterfaces) do
    for J := kIdlInterfaces[I].First to kIdlInterfaces[I].First + kIdlInterfaces[I].Count - 1 do
    begin
      M := @kIdlMembers[J];
      if not (TIdlMemberKind(M.Kind) in [TIdlMemberKind.kAlias, TIdlMemberKind.kFactory]) or
        (StrComp(M.Name, PAnsiChar(Text)) <> 0) then
        Continue;
      if TIdlMemberKind(M.Kind) = TIdlMemberKind.kAlias then
        Exit(Realm.ConstructorOf(I));
      Saved := CurrentNativeContext;
      CurrentNativeContext := Realm.Context;
      Realm.ConstructorOf(I);
      Result := NewConstructorClosure(FactoryId, Name, MethodLength(M.First, M.Count), 2, NewPlainObject,
        TInstanceType.JS_OBJECT, kJSObjectHeaderSize, 0);
      PMap(At(InitialMap(Result))).Prototype := Realm.PrototypeOf(I);
      ClosureSlot(Result, kMemberSlot)^ := Smi(J);
      ClosureSlot(Result, kInterfaceSlot)^ := Smi(I);
      CurrentNativeContext := Saved;
      Exit;
    end;
end;

{ Tells V8 to ask us. It also joins the two heaps, so that a cycle through scripts and the page is found to be garbage.
  }
procedure SetApiHooks;
var
  I: LongInt;
begin
  ApiHooks.GetOwn := ApiGetOwn;
  ApiHooks.SetValue := ApiSet;
  ApiHooks.Define := ApiDefine;
  ApiHooks.Delete := ApiDelete;
  ApiHooks.Keys := ApiKeys;
  ApiHooks.MakeValue := ApiMakeValue;
  ApiHooks.Foreign := ApiForeign;
  ApiHooks.HasFixedPrototype := HasFixedPrototype;
  ApiHooks.ForeignItem := ApiForeignItem;
  ApiHooks.Deny := ApiDeny;
  for I := 0 to High(kIdlTypes) do
    if (TIdlKind(kIdlTypes[I].Kind) = TIdlKind.kDOMString) and (kIdlTypes[I].Flags = 0) then
      TextType := I;
  AddValueRoots(MarkCalls);
  JoinHeaps;
end;

{ The array is one of Realm, whatever realm is the current one. }
function ArrayOfObjects(Realm: TRealm; const Objects: array of TScriptWrappable): TTagged;
var
  I: LongInt;
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Realm.Context;
  Result := NewArray([]);
  for I := 0 to High(Objects) do
    ArrayPush(Result, Realm.Wrap(Objects[I]));
  CurrentNativeContext := Saved;
end;

function ArrayOfValues(Realm: TRealm; const Values: array of TTagged): TTagged;
var
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Realm.Context;
  Result := NewArray(Values);
  CurrentNativeContext := Saved;
end;

{ --- what stays of a call --- }

{ Whoever keeps an argument for later, such as the fields of an event, calls this in its Trace. }
procedure TraceIdlValue(const V: TIdlValue; Visitor: TVisitor);
var
  I: LongInt;
begin
  Visitor.TraceValue(V.Value);
  Visitor.Trace(V.Obj);
  for I := 0 to High(V.Items) do
    TraceIdlValue(V.Items[I], Visitor);
  for I := 0 to High(V.Extras) do
    TraceIdlValue(V.Extras[I], Visitor);
end;

{ Back from Pascal to JavaScript. }
function ValueOf(const V: TIdlValue; Realm: TRealm): TTagged;
var
  I: LongInt;
begin
  if not V.IsThere then
    Exit(UndefinedValue);
  if V.IsNull then
    Exit(NullValue);
  case V.Kind of
    TIdlKind.kBoolean:
      Result := ToBoolean_(V.Int <> 0);
    TIdlKind.kByte..TIdlKind.kUnrestrictedDouble:
      Result := NewNumber(V.Number);
    TIdlKind.kDOMString..TIdlKind.kUSVString, TIdlKind.kEnumeration:
      Result := NewText(V.Text);
    TIdlKind.kInterface:
      Result := Realm.Wrap(V.Obj);
    TIdlKind.kSequence..TIdlKind.kObservableArray:
      begin
        Result := NewArray([]);
        for I := 0 to High(V.Items) do
          ArrayPush(Result, ValueOf(V.Items[I], Realm));
        if V.Kind <> TIdlKind.kSequence then
          SetIntegrityLevel(Result, TIntegrityLevel.kFrozen, TShouldThrow.kDontThrow);
      end;
  else
    if V.Obj <> nil then
      Exit(Realm.Wrap(V.Obj));
    Result := V.Value;
  end;
end;

{ A dictionary in which nobody has said anything, with its defaults. Fields that a script must give may be missing in
  it. }
type
  { a dictionary in which nobody has put anything }
  TKeptDictionary = record
    { 0: not asked for yet. 1: Value can be handed out again. 2: it has to be made anew each time }
    State: Byte;
    Value: TIdlValue;
  end;

var
  { those of DefaultDictionary, by their number in kIdlDictionaries }
  KeptDictionaries: array of TKeptDictionary;

{ Every event has the dictionary of its interface, so this is asked for very often, and the answer is always the same.
  It is made once and kept. The collector does not know of what is kept here. Therefore a dictionary is only kept if all
  its values are ones that live for ever (undefined, null, true, false) or are no objects at all (small integers). }
function DefaultDictionary(Dictionary: LongInt): TIdlValue;
var
  I: LongInt;
  CanKeep: Boolean;
begin
  if KeptDictionaries = nil then
    SetLength(KeptDictionaries, Length(kIdlDictionaries));
  if KeptDictionaries[Dictionary].State = 1 then
  begin
    Result := KeptDictionaries[Dictionary].Value;
    { the one who asks may change the fields, so it gets an array of its own }
    Result.Items := Copy(Result.Items);
    Exit;
  end;
  Result := Default(TIdlValue);
  for I := 0 to High(kIdlTypes) do
    if (TIdlKind(kIdlTypes[I].Kind) = TIdlKind.kDictionary) and (kIdlTypes[I].Ref = Dictionary) and
      (kIdlTypes[I].Flags = 0) then
    begin
      Result.IdlType := I;
      Break;
    end;
  Result.Kind := TIdlKind.kDictionary;
  Result.IsThere := True;
  Result.Value := UndefinedValue;
  IgnoresRequired := True;
  ConvertDictionary(kIdlTypes[Result.IdlType], UndefinedValue, @Result, nil, -1);
  IgnoresRequired := False;
  if KeptDictionaries[Dictionary].State = 0 then
  begin
    CanKeep := True;
    for I := 0 to High(Result.Items) do
      with Result.Items[I] do
        { a field that is not there has nothing in Value but zeros, which is the small integer 0 }
        if (Obj <> nil) or (Items <> nil) or (Extras <> nil) or not (IsSmi(Value) or (Value = UndefinedValue) or
          (Value = NullValue) or (Value = TrueValue) or (Value = FalseValue)) then
          CanKeep := False;
    if CanKeep then
    begin
      KeptDictionaries[Dictionary].Value := Result;
      KeptDictionaries[Dictionary].Value.Items := Copy(Result.Items);
      KeptDictionaries[Dictionary].State := 1;
    end
    else
      KeptDictionaries[Dictionary].State := 2;
  end;
end;

{ --- from Pascal into scripts --- }

{ ConvertTo for those who are not in a call. }
function TryConvert(IdlType: LongInt; V: TTagged; out R: TIdlValue): Boolean;
var
  P: PIdlValue;

  procedure Run;
  begin
    ConvertTo(IdlType, V, P, nil, -1);
  end;

begin
  P := @R;
  Result := TryRun(Run);
end;

{ Runs P with the scripts' world of this page as the current one. False if it threw; what was thrown is in
  CaughtException. }
function RunInRealm(Realm: TRealm; P: TNestedProcedure): Boolean;
var
  Saved: TTagged;
begin
  Saved := CurrentNativeContext;
  CurrentNativeContext := Realm.Context;
  Result := TryRun(P);
  CurrentNativeContext := Saved;
end;

var
  { how often they are held }
  Held: LongInt;

var
  { nil when no script runs }
  Entered: TRealm;

{ The realm whose script was called by the browser, however many functions of other pages have been called since. Some
  addresses are relative to its page. }
function EnteredRealm: TRealm;
begin
  Result := Entered;
  if Result = nil then
    Result := CallerRealm;
end;

function EnterRealm(Realm: TRealm): TRealm;
begin
  Result := Entered;
  Entered := Realm;
end;

procedure LeaveRealm(Before: TRealm);
begin
  Entered := Before;
end;

{ As long as this holds, no microtask runs, even if no script is on the stack. For steps of the browser that call
  several scripts one after the other as if from one. }
procedure HoldMicrotasks;
begin
  Inc(Held);
end;

procedure ReleaseMicrotasks;
begin
  Dec(Held);
  CheckpointIfIdle;
end;

{ The "microtask checkpoint" of the HTML standard: once no script is on the stack, everything that promises have put off
  is done, before the browser does anything else. }
procedure CheckpointIfIdle;
var
  Saved: TTagged;
begin
  if (CurrentFrame <> nil) or (CurrentTask <> 0) or (Held > 0) then
    Exit;
  { Microtasks can throw and catch as well; the one who called still wants to see its own exception. }
  Saved := CaughtException;
  RunMicrotasks;
  if Assigned(AfterMicrotasks) then
    AfterMicrotasks();
  if not IsTerminating then
    CaughtException := Saved;
end;

{ Each call from the browser into a script comes through here. }
function CallScript(Realm: TRealm; Function_, This: TTagged; const Args: array of TTagged;
  out Value: TTagged): Boolean;
var
  Outcome: TTagged;
  First: PTagged;
  Count: LongInt;
  Before: TRealm;

  procedure Run;
  begin
    Outcome := CallFunction(Function_, This, First, Count);
  end;

begin
  First := nil;
  Count := Length(Args);
  if Count > 0 then
    First := @Args[0];
  Outcome := UndefinedValue;
  { while it runs, addresses are relative to the page that the function belongs to, which may be another one than that
    whose timer or event has called it }
  Before := RealmOfValue(Function_);
  if Before = nil then
    Before := Realm;
  Before := EnterRealm(Before);
  Result := RunInRealm(Realm, Run);
  LeaveRealm(Before);
  CheckpointIfIdle;
  Value := Outcome;
end;

{ For listeners and timers: nobody is there who could catch the exception, so the page gets the event error. That
  happens before the microtasks run. }
function CallAndReport(Realm: TRealm; Function_, This: TTagged; const Args: array of TTagged): TTagged;
begin
  HoldMicrotasks;
  if not CallScript(Realm, Function_, This, Args, Result) then
  begin
    Result := UndefinedValue;
    if Assigned(ReportException) and not IsTerminating then
      ReportException(Realm);
  end;
  ReleaseMicrotasks;
end;

{ A callback interface, such as EventListener: either a function, or an object with a method of this name, which is
  looked up anew each time. }
function CallbackFunction(Realm: TRealm; Callback: TTagged; Name: PAnsiChar; out Function_, This: TTagged): Boolean;
var
  F: TTagged;

  procedure Run;
  begin
    F := GetProperty(Callback, InternalizeAscii(Name));
    if not IsCallable(F) then
      Throw(NewTypeError('The provided callback is not callable.'));
  end;

begin
  if IsCallable(Callback) then
  begin
    Function_ := Callback;
    This := UndefinedValue;
    Exit(True);
  end;
  F := UndefinedValue;
  Result := RunInRealm(Realm, Run);
  Function_ := F;
  This := Callback;
end;

end.
