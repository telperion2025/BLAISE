{ v8.roots - the values, maps, strings and symbols that are always there, and functions that make simple objects. After
  Chromium 150's v8/src/roots/roots.*, v8/src/heap/factory.*, factory-base.* and setup-heap-internal.cc. Copyright 2012
  the V8 project authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt. }
unit v8.roots;

{$mode delphi}{$H+}{$implicitexceptions off}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

{$I v8.root_strings.inc}

type
  { y stands for symbol, as s does for strings }
  TRootSymbol = (
    { those that scripts can get at }
    yAsyncDispose, yAsyncIterator, yDispose, yHasInstance, yIsConcatSpreadable, yIterator, yMatch, yMatchAll, yReplace,
    ySearch, ySpecies, ySplit, yToPrimitive, yToStringTag, yUnscopables,
    { and those that they cannot }
    yClassFields, yClassPositions, yHomeObject, yErrorStack, yErrorMessage, yErrorMessageObject, yCallSiteInfo,
      yFrozen, ySealed,
    yNormalized, yNonextensible, yTemplateRaw, yPromiseHandledBy, yPromiseForwarding,
    yBrand, yIntlFallback);

{ the numbers and values that JavaScript has only once }
var
  UndefinedValue, NullValue, TrueValue, FalseValue,
    { of a place that has no value }
    TheHoleValue,
    { something else that no script sees }
    UninitializedValue: TTagged;
  NaNValue, MinusZeroValue, InfinityValue, MinusInfinityValue: TTagged;
  { those without anything in them are shared }
  EmptyString, EmptyFixedArray, EmptyByteArray, EmptyNumberDictionary, EmptyDescriptorArray: TTagged;
  { of all that is no object of a script }
  Maps: array[TInstanceType] of TTagged;
  Str: array[TRootString] of TTagged;
  Sym: array[TRootSymbol] of TTagged;

{ an object without properties of its own: its Fields are 0 }
function NewStruct(InstanceType: TInstanceType): TTagged; inline;
{ filled with undefined. 0 gives EmptyFixedArray }
function NewFixedArray(Length: LongInt): TTagged;
function NewFixedArrayOf(Length: LongInt; Fill: TTagged; InstanceType: TInstanceType = TInstanceType.FIXED_ARRAY):
  TTagged;
function NewArrayOf(const Values: array of TTagged): TTagged;
{ the first Count, and then undefined up to Length }
function CopyFixedArray(V: TTagged; Count, Length: LongInt): TTagged;
function NewByteArray(Length: LongInt): TTagged;
function NewHeapNumber(Value: Double): TTagged;
{ a small number if it is one }
function NewNumber(Value: Double): TTagged;
function NewNumberFromInt(Value: Int64): TTagged; inline;
function NewSymbol(Description: TTagged; Flags: LongWord): TTagged;
function NewForeign(Kind: LongInt; Address: Pointer; Size: PtrUInt): TTagged;
function NewAccessorPair(Getter, Setter: TTagged): TTagged;
function ToBoolean_(Value: Boolean): TTagged; inline;
{ has undefined or null, or a value of the browser that behaves like that }
function IsNullOrUndefined(V: TTagged): Boolean; inline;
function IsBoolean(V: TTagged): Boolean; inline;

procedure InitializeRoots;

implementation

uses
  Math, v8.elements_kind, v8.heap, v8.string_;

{ the memory comes from the heap filled with 0 }
function NewStruct(InstanceType: TInstanceType): TTagged;
begin
  Result := AllocateRaw(Maps[InstanceType], PMap(At(Maps[InstanceType])).InstanceSize);
end;

{ also for dictionaries and contexts, which are lists as well }
function NewFixedArrayOf(Length: LongInt; Fill: TTagged; InstanceType: TInstanceType): TTagged;
var
  P: PFixedArray;
begin
  Result := AllocateRaw(Maps[InstanceType], kFixedArrayHeaderSize + PtrUInt(Length) * kTaggedSize);
  P := At(Result);
  P.Length := Length;
  { 0 is there already }
  if (Fill <> 0) and (Length > 0) then
    FillDWord(P.Items[0], Length, Fill);
end;

{ scripts see undefined, so that is what they begin with }
function NewFixedArray(Length: LongInt): TTagged;
begin
  if Length = 0 then
    Result := EmptyFixedArray
  else
    Result := NewFixedArrayOf(Length, UndefinedValue);
end;

{ as a literal in Pascal }
function NewArrayOf(const Values: array of TTagged): TTagged;
begin
  if Length(Values) = 0 then
    Exit(EmptyFixedArray);
  Result := NewFixedArrayOf(Length(Values), 0);
  { nothing can collect in between, so it can be copied at once }
  Move(Values[0], FixedArray(Result).Items[0], Length(Values) * kTaggedSize);
end;

{ to make a list longer or shorter }
function CopyFixedArray(V: TTagged; Count, Length: LongInt): TTagged;
begin
  if Length = 0 then
    Exit(EmptyFixedArray);
  Result := NewFixedArrayOf(Length, UndefinedValue);
  if Count > 0 then
    Move(FixedArray(V).Items[0], FixedArray(Result).Items[0], Count * kTaggedSize);
end;

function NewByteArray(Length: LongInt): TTagged;
begin
  Result := AllocateRaw(Maps[TInstanceType.BYTE_ARRAY], kByteArrayHeaderSize + PtrUInt(Length));
  PByteArray(At(Result)).Length := Length;
end;

{ a number that does not fit into 31 bits, or has a fraction }
function NewHeapNumber(Value: Double): TTagged;
begin
  Result := AllocateRaw(Maps[TInstanceType.HEAP_NUMBER], SizeOf(THeapNumber));
  PHeapNumber(At(Result)).Value := Value;
end;

{ the usual way for results of arithmetic }
function NewNumber(Value: Double): TTagged;
var
  I: LongInt;
begin
  { NaN is not in there either }
  if (Value >= -1073741824) and (Value <= 1073741823) then
  begin
    I := Trunc(Value);
    { -0 is equal to 0, but it must not become a small number }
    if (I = Value) and ((I <> 0) or (PInt64(@Value)^ >= 0)) then
      Exit(Smi(I));
  end;
  Result := NewHeapNumber(Value);
end;

{ no fraction, so this is quicker }
function NewNumberFromInt(Value: Int64): TTagged;
begin
  if IsValidSmi(Value) then
    Result := Smi(Value)
  else
    Result := NewHeapNumber(Value);
end;

{ symbols are compared by address, so each is a new one }
function NewSymbol(Description: TTagged; Flags: LongWord): TTagged;
var
  P: PSymbol;
begin
  Result := NewStruct(TInstanceType.SYMBOL);
  P := At(Result);
  { objects stay where they are }
  P.Hash := (LongWord(Result) * $9E3779B1) shr 4 shl kHashShift or kHashIsKnown;
  P.Flags := Flags;
  P.Description := Description;
end;

{ a pointer to memory outside of the heap. Size tells the collector how much hangs on it }
function NewForeign(Kind: LongInt; Address: Pointer; Size: PtrUInt): TTagged;
var
  P: PForeign;
begin
  Result := NewStruct(TInstanceType.FOREIGN);
  P := At(Result);
  P.Kind := Kind;
  P.Address := Address;
  P.Size := Size;
  AdjustExternalMemory(Size);
end;

{ a getter and a setter. 0 for one that is missing }
function NewAccessorPair(Getter, Setter: TTagged): TTagged;
begin
  Result := NewStruct(TInstanceType.ACCESSOR_PAIR);
  PAccessorPair(At(Result)).Getter := Getter;
  PAccessorPair(At(Result)).Setter := Setter;
end;

{ the underscore keeps it apart from ToBoolean, which converts }
function ToBoolean_(Value: Boolean): TTagged;
begin
  if Value then
    Result := TrueValue
  else
    Result := FalseValue;
end;

function IsNullOrUndefined(V: TTagged): Boolean;
begin
  Result := (V = UndefinedValue) or (V = NullValue);
end;

function IsBoolean(V: TTagged): Boolean;
begin
  Result := (V = TrueValue) or (V = FalseValue);
end;

{ --- the beginning --- }

{ the usual one, without a sign, which Intel's processors give theirs }
function QuietNaN: Double;
begin
  PQWord(@Result)^ := QWord($7FF8000000000000);
end;

{ the order matters: each value needs the ones before it }
procedure InitializeRoots;

  { Size 0: not the same for all }
  procedure Make(InstanceType: TInstanceType; Size, TaggedStart, TaggedEnd: LongInt;
    Visitor: TVisitorKind = TVisitorKind.kFixed);
  var
    P: PMap;
  begin
    { the first one made is that of maps }
    if Maps[InstanceType] = 0 then
      Maps[InstanceType] := AllocateRaw(Maps[TInstanceType.MAP], SizeOf(TMap));
    P := At(Maps[InstanceType]);
    P.InstanceType := InstanceType;
    P.InstanceSize := Size;
    P.TaggedStart := TaggedStart;
    P.TaggedEnd := TaggedEnd;
    P.Visitor := Visitor;
    P.ElementsKind := TElementsKind.NO_ELEMENTS;
  end;

  { of Count values }
  procedure Struct(InstanceType: TInstanceType; Count: LongInt);
  begin
    Make(InstanceType, (Count + 1) * kTaggedSize, kTaggedSize, (Count + 1) * kTaggedSize);
  end;

  { their length is in the object }
  procedure ArrayLike(InstanceType: TInstanceType);
  begin
    Make(InstanceType, 0, 0, 0, TVisitorKind.kArray);
  end;

  { undefined, null and the like: what they are as a number, as a string, and for typeof }
  function NewOddball(ToNumber: TTagged; ToString, TypeOf: TRootString): TTagged;
  begin
    Result := AllocateRaw(Maps[TInstanceType.ODDBALL], SizeOf(TOddball));
    POddball(At(Result)).ToNumber := ToNumber;
    POddball(At(Result)).ToString := Str[ToString];
    POddball(At(Result)).TypeOf := Str[TypeOf];
  end;

  { symbols that only the engine sees have no description }
  procedure Symbol(Which: TRootSymbol; Name: PAnsiChar; Flags: LongWord);
  begin
    if Name^ = #0 then
      Sym[Which] := NewSymbol(UndefinedValue, Flags)
    else
      Sym[Which] := NewSymbol(InternalizeAscii(Name), Flags);
  end;

var
  C: WideChar;
  T: TInstanceType;
  S: TRootString;
  Y: TRootSymbol;
  I: LongInt;
begin
  { all variables are known to the collector before anything is allocated }
  RegisterRoots(@UndefinedValue, 1);
  RegisterRoots(@NullValue, 1);
  RegisterRoots(@TrueValue, 1);
  RegisterRoots(@FalseValue, 1);
  RegisterRoots(@TheHoleValue, 1);
  RegisterRoots(@UninitializedValue, 1);
  RegisterRoots(@NaNValue, 1);
  RegisterRoots(@MinusZeroValue, 1);
  RegisterRoots(@InfinityValue, 1);
  RegisterRoots(@MinusInfinityValue, 1);
  RegisterRoots(@EmptyString, 1);
  RegisterRoots(@EmptyFixedArray, 1);
  RegisterRoots(@EmptyByteArray, 1);
  RegisterRoots(@EmptyNumberDictionary, 1);
  RegisterRoots(@EmptyDescriptorArray, 1);
  RegisterRoots(@Maps, Length(Maps));
  RegisterRoots(@Str, Length(Str));
  RegisterRoots(@Sym, Length(Sym));

  { the map of maps is its own }
  Make(TInstanceType.MAP, SizeOf(TMap), 0, 28);
  { its first field is the map, which did not exist when it was made }
  PTagged(At(Maps[TInstanceType.MAP]))^ := Maps[TInstanceType.MAP];
  { strings have no values in them, unless they are made of others }
  for T := TInstanceType.INTERNALIZED_ONE_BYTE_STRING to TInstanceType.SEQ_TWO_BYTE_STRING do
    Make(T, 0, 0, 0);
  Make(TInstanceType.CONS_ONE_BYTE_STRING, SizeOf(TConsString), kStringHeaderSize, SizeOf(TConsString));
  Make(TInstanceType.CONS_TWO_BYTE_STRING, SizeOf(TConsString), kStringHeaderSize, SizeOf(TConsString));
  Make(TInstanceType.SLICED_ONE_BYTE_STRING, SizeOf(TSlicedString), kStringHeaderSize, SizeOf(TSlicedString));
  Make(TInstanceType.SLICED_TWO_BYTE_STRING, SizeOf(TSlicedString), kStringHeaderSize, SizeOf(TSlicedString));
  Make(TInstanceType.THIN_ONE_BYTE_STRING, SizeOf(TThinString), kStringHeaderSize, SizeOf(TThinString));
  Make(TInstanceType.THIN_TWO_BYTE_STRING, SizeOf(TThinString), kStringHeaderSize, SizeOf(TThinString));
  Make(TInstanceType.SYMBOL, SizeOf(TSymbol), 12, SizeOf(TSymbol));
  Make(TInstanceType.HEAP_NUMBER, SizeOf(THeapNumber), 0, 0);
  Make(TInstanceType.BIGINT, 0, 0, 0);
  Struct(TInstanceType.ODDBALL, 3);
  Make(TInstanceType.BYTE_ARRAY, 0, 0, 0);
  { all of these have a length and then values }
  ArrayLike(TInstanceType.FIXED_ARRAY);
  ArrayLike(TInstanceType.NAME_DICTIONARY);
  ArrayLike(TInstanceType.GLOBAL_DICTIONARY);
  ArrayLike(TInstanceType.NUMBER_DICTIONARY);
  ArrayLike(TInstanceType.ORDERED_HASH_TABLE);
  ArrayLike(TInstanceType.DESCRIPTOR_ARRAY);
  ArrayLike(TInstanceType.TRANSITION_ARRAY);
  ArrayLike(TInstanceType.FEEDBACK_VECTOR);
  ArrayLike(TInstanceType.SLOPPY_ARGUMENTS_ELEMENTS);
  ArrayLike(TInstanceType.OBJECT_BOILERPLATE_DESCRIPTION);
  ArrayLike(TInstanceType.STACK_TRACE);
  ArrayLike(TInstanceType.STRUCT);
  for T := FIRST_CONTEXT to LAST_CONTEXT do
    ArrayLike(T);
  { the values in it live only as long as their keys }
  Make(TInstanceType.EPHEMERON_TABLE, 0, 0, 0, TVisitorKind.kEphemeronTable);
  Struct(TInstanceType.PROPERTY_CELL, 3);
  Struct(TInstanceType.FEEDBACK_CELL, 1);
  Struct(TInstanceType.CELL, 1);
  Struct(TInstanceType.ACCESSOR_PAIR, 2);
  Struct(TInstanceType.ACCESSOR_INFO, 2);
  Struct(TInstanceType.PROTOTYPE_INFO, 1);
  Struct(TInstanceType.ENUM_CACHE, 2);
  { only the start of these has values }
  Struct(TInstanceType.SCRIPT, (SizeOf(TScript) - 4) div 4);
  Make(TInstanceType.SHARED_FUNCTION_INFO, SizeOf(TSharedFunctionInfo), 4,
    PtrUInt(@PSharedFunctionInfo(nil).StartPosition));
  Make(TInstanceType.SCOPE_INFO, SizeOf(TScopeInfoRecord), 4, PtrUInt(@PScopeInfo(nil).StartPosition));
  Make(TInstanceType.BYTECODE_ARRAY, 0, 4, 16);
  Make(TInstanceType.FOREIGN, SizeOf(TForeign), 0, 0);
  { what it points to may be collected }
  Make(TInstanceType.WEAK_CELL, SizeOf(TWeakCell), 4, 20, TVisitorKind.kWeakCell);
  Struct(TInstanceType.ARRAY_BOILERPLATE_DESCRIPTION, 2);
  Struct(TInstanceType.CLASS_BOILERPLATE, 6);
  Struct(TInstanceType.REG_EXP_BOILERPLATE_DESCRIPTION, 3);
  Struct(TInstanceType.TEMPLATE_OBJECT_DESCRIPTION, 3);
  Struct(TInstanceType.PROMISE_CAPABILITY, 3);
  Struct(TInstanceType.PROMISE_REACTION, 5);
  Struct(TInstanceType.MICROTASK, 6);
  Struct(TInstanceType.ASYNC_GENERATOR_REQUEST, 4);
  Make(TInstanceType.SOURCE_TEXT_MODULE, SizeOf(TModule), 4, PtrUInt(@PModule(nil).Status));
  Make(TInstanceType.SYNTHETIC_MODULE, SizeOf(TModule), 4, PtrUInt(@PModule(nil).Status));
  Struct(TInstanceType.MODULE_REQUEST, 4);
  Struct(TInstanceType.REG_EXP_DATA, 10);
  Struct(TInstanceType.IC_HANDLER, 3);

  { strings can be made now, and what else is needed for more }
  EmptyFixedArray := NewFixedArrayOf(0, 0);
  { a list with other contents, that gets the map of descriptors }
  EmptyDescriptorArray := NewArrayOf([Smi(0), 0]);
  PTagged(At(EmptyDescriptorArray))^ := Maps[TInstanceType.DESCRIPTOR_ARRAY];
  EmptyByteArray := NewByteArray(0);
  EmptyNumberDictionary := NewFixedArrayOf(4, 0, TInstanceType.NUMBER_DICTIONARY);
  { the names that the engine uses itself }
  for S := Low(TRootString) to High(TRootString) do
    Str[S] := InternalizeAscii(kRootStrings[S]);
  EmptyString := Str[sEmpty];
  { strings of one character are never made twice }
  for I := 0 to 255 do
  begin
    C := WideChar(I);
    SingleCharacters[I] := InternalizeTwoByte(@C, 1);
  end;
  { the numbers that are no small ones }
  NaNValue := NewHeapNumber(QuietNaN);
  MinusZeroValue := NewHeapNumber(-0.0);
  InfinityValue := NewHeapNumber(Infinity);
  MinusInfinityValue := NewHeapNumber(NegInfinity);
  { some compilers write -0.0 as 0 }
  PQWord(@PHeapNumber(At(MinusZeroValue)).Value)^ := QWord($8000000000000000);
  UndefinedValue := NewOddball(NaNValue, sUndefined, sUndefined);
  { typeof null is 'object' }
  NullValue := NewOddball(Smi(0), sNull, sObject);
  TrueValue := NewOddball(Smi(1), sTrue, sBoolean);
  FalseValue := NewOddball(Smi(0), sFalse, sBoolean);
  { the values that no script sees are made in the same way }
  TheHoleValue := NewOddball(NaNValue, sHole, sUndefined);
  UninitializedValue := NewOddball(NaNValue, sUninitialized, sUndefined);
  { the maps are completed, as null exists only now }
  for T := Low(TInstanceType) to High(TInstanceType) do
    if Maps[T] <> 0 then
    begin
      PMap(At(Maps[T])).Prototype := NullValue;
      PMap(At(Maps[T])).Descriptors := EmptyDescriptorArray;
    end;
  { for the maps of these values: they behave as if they were not there }
  Include(PMap(At(Maps[TInstanceType.ODDBALL])).Flags, TMapFlag.kIsUndetectable);

  { the well known ones, whose names scripts can see }
  Symbol(yAsyncDispose, 'Symbol.asyncDispose', kSymbolIsWellKnown);
  Symbol(yAsyncIterator, 'Symbol.asyncIterator', kSymbolIsWellKnown);
  Symbol(yDispose, 'Symbol.dispose', kSymbolIsWellKnown);
  Symbol(yHasInstance, 'Symbol.hasInstance', kSymbolIsWellKnown);
  Symbol(yIsConcatSpreadable, 'Symbol.isConcatSpreadable', kSymbolIsWellKnown);
  Symbol(yIterator, 'Symbol.iterator', kSymbolIsWellKnown);
  Symbol(yMatch, 'Symbol.match', kSymbolIsWellKnown);
  Symbol(yMatchAll, 'Symbol.matchAll', kSymbolIsWellKnown);
  Symbol(yReplace, 'Symbol.replace', kSymbolIsWellKnown);
  Symbol(ySearch, 'Symbol.search', kSymbolIsWellKnown);
  Symbol(ySpecies, 'Symbol.species', kSymbolIsWellKnown);
  Symbol(ySplit, 'Symbol.split', kSymbolIsWellKnown);
  Symbol(yToPrimitive, 'Symbol.toPrimitive', kSymbolIsWellKnown);
  Symbol(yToStringTag, 'Symbol.toStringTag', kSymbolIsWellKnown or kSymbolIsInteresting);
  Symbol(yUnscopables, 'Symbol.unscopables', kSymbolIsWellKnown);
  { private ones are never listed, and proxies do not see them }
  for Y := yClassFields to High(TRootSymbol) do
    Symbol(Y, '', kSymbolIsPrivate);
end;

end.
