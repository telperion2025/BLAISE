{ v8.builtins_array - Array, its prototype, and iterators of arrays. After Chromium 150's
  v8/src/builtins/builtins-array.cc, builtins-array-gen.cc and array-*.tq. Copyright 2012 the V8 project authors. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt.
  What is different here: these follow the steps of the standard for any object, and go to the elements directly where
  nobody can tell. V8 has each of them twice. }
unit v8.builtins_array;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

procedure InstallArray;
{ an array of the page itself. Throws if it is too long }
function NewArrayOfLength(Length: Double): TTagged;
{ an array that may have an element at its end without anybody knowing: nothing about it was changed }
function IsPlainArray(V: TTagged): Boolean;
{ what an argument says that counts from the end if it is negative. 0 to Length }
function RelativeIndex(V: TTagged; Length, Default_: Double): Double;
{ with all its elements: they may be holes }
function NewArrayFromList(List: TTagged): TTagged; inline;
{ of an argument of sort and the like }
procedure CheckComparator(V: TTagged);
{ what join does, or toLocaleString, for which Locales and Options are }
function JoinElements(V: TTagged; Length: Double; Separator, Locales, Options: TTagged; IsLocale: Boolean): TTagged;
procedure CheckCallable(V: TTagged); inline;

implementation

uses
  v8.array_sort, v8.builtins, v8.builtins_async, v8.builtins_object, v8.contexts, v8.dictionary, v8.execution,
    v8.install, v8.isolate,
  v8.iterator, v8.js_objects, v8.map, v8.message_template, v8.messages, v8.object_, v8.roots, v8.string_;

const
  { longer ones get their elements when these are set }
  kMaxPreallocated = 1 shl 20;
  { a list with more does not fit }
  kMaxListLength = 1 shl 27;

type
  { an array that is being joined, so that one that contains itself does not go on forever. These are on the stack }
  PJoined = ^TJoined;
  TJoined = record
    V: TTagged;
    Previous: PJoined;
  end;

procedure CheckCallable(V: TTagged);
begin
  if not IsCallable(V) then
    ThrowTypeError(TMessageTemplate.kCalledNonCallable, DescribeValue(V));
end;

procedure CheckComparator(V: TTagged);
begin
  if (V <> UndefinedValue) and not IsCallable(V) then
    ThrowTypeError(TMessageTemplate.kBadSortComparisonFunction, V);
end;

procedure ThrowInvalidLength;
begin
  ThrowRangeError(TMessageTemplate.kInvalidArrayLength);
end;

{ --- elements --- }

{ what an array has as long as nobody has changed its form }
function PlainMap: TTagged; inline;
begin
  Result := JSFunction(Native(TNativeSlot.sArrayFunction)).PrototypeOrInitialMap;
end;

function IsPlainArray(V: TTagged): Boolean;
begin
  { its map, its elements and those of its prototypes are all as they were made }
  Result := (V and 1 <> 0) and (PTagged(At(V))^ = PlainMap) and
    (PTagged(At(JSObject(V).Elements))^ = Maps[TInstanceType.FIXED_ARRAY]) and ArePrototypesWithoutElements;
end;

{ the place of an element that is there, and is nothing but a value; or nil }
function FastSlot(V: TTagged; Index: Double): PTagged; inline;
var
  { all in one list, with nothing done by functions }
  E: PFixedArray;
  I: LongInt;
begin
  Result := nil;
  if (TypeOf(V) = TInstanceType.JS_ARRAY) and (Index < kMaxListLength) then
  begin
    E := FixedArray(JSObject(V).Elements);
    I := Trunc(Index);
    if (E.Map = Maps[TInstanceType.FIXED_ARRAY]) and (I < E.Length) and (E.Items[I] <> TheHoleValue) then
      Result := @E.Items[I];
  end;
end;

function ElementAt(V: TTagged; Index: Double): TTagged;
var
  Slot: PTagged;
begin
  Slot := FastSlot(V, Index);
  if Slot <> nil then
    Exit(Slot^);
  { this may call a getter or a proxy }
  Result := GetProperty(V, KeyOfNumber(Index), V);
end;

{ False if it is not there }
function FindElement(V: TTagged; Index: Double; out Value: TTagged): Boolean;
var
  Slot: PTagged;
begin
  Slot := FastSlot(V, Index);
  if Slot <> nil then
  begin
    Value := Slot^;
    Exit(True);
  end;
  Result := HasProperty(V, KeyOfNumber(Index));
  if Result then
    Value := GetProperty(V, KeyOfNumber(Index), V);
end;

procedure PutElement(V: TTagged; Index: Double; Value: TTagged);
var
  Slot: PTagged;
begin
  Slot := FastSlot(V, Index);
  if Slot <> nil then
    Slot^ := Value
  else
    PutProperty(V, KeyOfNumber(Index), Value);
end;

{ in a new object }
procedure CreateElement(V: TTagged; Index: Double; Value: TTagged);
var
  E: PFixedArray;
begin
  { only if nothing that a script has done can be noticed }
  if (PTagged(At(V))^ = PlainMap) and (Index < kMaxListLength) then
  begin
    E := FixedArray(JSObject(V).Elements);
    if (E.Map = Maps[TInstanceType.FIXED_ARRAY]) and (Index <= ArrayLength(V)) then
    begin
      { the usual case: one behind the other }
      if Index = ArrayLength(V) then
        ArrayPush(V, Value)
      else if Index < E.Length then
        E.Items[Trunc(Index)] := Value
      else
        CreateDataProperty(V, KeyOfNumber(Index), Value, TShouldThrow.kThrowOnError);
      Exit;
    end;
  end;
  CreateDataProperty(V, KeyOfNumber(Index), Value, TShouldThrow.kThrowOnError);
end;

{ fails if the element is fixed, as when an object is frozen }
procedure DeleteElement(V: TTagged; Index: Double); inline;
begin
  DeleteProperty(V, KeyOfNumber(Index), TShouldThrow.kThrowOnError);
end;

procedure PutLength(V: TTagged; Length: Double); inline;
begin
  PutProperty(V, Str[sLength], NewNumber(Length));
end;

{ the methods work on anything that can be an object }
function Coerce(const A: TArguments; Method: PAnsiChar): TTagged;
begin
  if IsNullOrUndefined(A.Receiver) then
    ThrowTypeError(TMessageTemplate.kCalledOnNullOrUndefined, InternalizeAscii(Method));
  Result := ToObject(A.Receiver);
end;

function RelativeIndex(V: TTagged; Length, Default_: Double): Double;
begin
  if V = UndefinedValue then
    Exit(Default_);
  Result := ToInteger(V);
  if Result < 0 then
  begin
    Result := Result + Length;
    if Result < 0 then
      Result := 0;
  end
  else if Result > Length then
    Result := Length;
end;

{ --- new arrays --- }

{ the elements are only set aside if they are not too many }
procedure GiveLength(V: TTagged; Length: Double);
begin
  if Length > kMaxUInt32 then
    ThrowInvalidLength;
  if Length <= kMaxPreallocated then
    JSObject(V).Elements := NewHoleyElements(Trunc(Length));
  PJSArray(At(V)).Length := NewNumber(Length);
end;

function NewArrayOfLength(Length: Double): TTagged;
begin
  Result := NewArrayWithElements(EmptyFixedArray, 0);
  GiveLength(Result, Length);
end;

function NewArrayFromList(List: TTagged): TTagged;
begin
  Result := NewArrayWithElements(List, FixedArray(List).Length);
end;

{ a list for the elements of an array that is as long }
function NewList(Length: Double): TTagged;
begin
  if Length > kMaxListLength then
    ThrowInvalidLength;
  Result := NewFixedArray(Trunc(Length));
end;

{ the constructor of an array can say of which class the results are }
function ArraySpeciesCreate(V: TTagged; Length: Double): TTagged;
var
  C, Realm: TTagged;
begin
  if not IsArray(V) then
    Exit(NewArrayOfLength(Length));
  { a script can have put anything there }
  C := GetProperty(V, Str[sConstructor]);
  if IsConstructor(C) then
  begin
    { an array of another page gives one of this page }
    Realm := FunctionRealm(C);
    if (Realm <> CurrentNativeContext) and (C = NativeOf(Realm, TNativeSlot.sArrayFunction)) then
      C := UndefinedValue;
  end;
  if C = Native(TNativeSlot.sArrayFunction) then
  begin
    { mostly it says itself }
    C := GetProperty(C, Sym[ySpecies]);
    if C = Native(TNativeSlot.sArrayFunction) then
      Exit(NewArrayOfLength(Length));
    if C = NullValue then
      C := UndefinedValue;
  end
  else if IsReceiver(C) then
  begin
    C := GetProperty(C, Sym[ySpecies]);
    if C = NullValue then
      C := UndefinedValue;
  end;
  if C = UndefinedValue then
    Exit(NewArrayOfLength(Length));
  if not IsConstructor(C) then
    ThrowTypeError(TMessageTemplate.kSpeciesNotConstructor);
  Result := Construct(C, [NewNumber(Length)]);
end;

{ --- Array --- }

{ new Array(3) has three holes, new Array(3, 4) two elements }
function ArrayConstructor(const A: TArguments): TTagged;
var
  Length: Double;
  I: LongInt;
begin
  if A.IsConstructCall then
    Result := NewObjectFromConstructor(A.Callee, A.NewTarget)
  else
    Result := NewJSObjectFromMap(InitialMap(A.Callee));
  PJSArray(At(Result)).Length := 0;
  if (A.Count = 1) and IsNumber(A[0]) then
  begin
    { a number alone is a length, if it can be one }
    Length := NumberValue(A[0]);
    if (Length < 0) or (Length > kMaxUInt32) or (Length <> DoubleToInteger(Length)) then
      ThrowInvalidLength;
    GiveLength(Result, Length);
    Exit;
  end;
  if A.Count = 0 then
    Exit;
  JSObject(Result).Elements := NewFixedArray(A.Count);
  for I := 0 to A.Count - 1 do
    FixedArray(JSObject(Result).Elements).Items[I] := A[I];
  PJSArray(At(Result)).Length := Smi(A.Count);
end;

function ArrayIsArray(const A: TArguments): TTagged;
begin
  Result := ToBoolean_(IsArray(A[0]));
end;

{ from whatever can be gone through, or has a length }
function ArrayFrom(const A: TArguments): TTagged;
var
  Items, Mapper, Method, Value: TTagged;
  R: TIteratorRecord;
  K, Length: Double;

  procedure Add;
  begin
    if Mapper <> UndefinedValue then
      Value := Call(Mapper, A[2], Value, NewNumber(K));
    CreateElement(Result, K, Value);
  end;

  { the iterator is told if something fails }
  procedure AddOfIterator;
  begin
    if not TryRun(Add) then
      IteratorCloseAndRethrow(R.Iterator);
  end;

begin
  Items := A[0];
  Mapper := A[1];
  if Mapper <> UndefinedValue then
    CheckCallable(Mapper);
  if IsNullOrUndefined(Items) then
    ThrowNotIterable(Items);
  { the iterator is preferred }
  Method := GetV(Items, KeyOfName(Sym[yIterator]));
  if Method = NullValue then
    Method := UndefinedValue;
  if (Method <> UndefinedValue) and not IsCallable(Method) then
    ThrowTypeError(TMessageTemplate.kFirstArgumentIteratorSymbolNonCallable, AsciiString('%Array%.from'));
  K := 0;
  if Method <> UndefinedValue then
  begin
    { this may be another class than Array }
    if IsConstructor(A.Receiver) then
      Result := Construct(A.Receiver, [])
    else
      Result := NewArrayOfLength(0);
    R := GetIteratorRecord(Items, Method);
    while IteratorStep(R, Value) do
    begin
      { nothing can fail here, so there is no need to be ready for it }
      if (Mapper = UndefinedValue) and (JSObject(Result).Map = PlainMap) then
        CreateElement(Result, K, Value)
      else
        AddOfIterator;
      K := K + 1;
    end;
    PutLength(Result, K);
    Exit;
  end;
  { it has a length and elements with numbers }
  Items := ToObject(Items);
  Length := LengthOfArrayLike(Items);
  if IsConstructor(A.Receiver) then
    Result := Construct(A.Receiver, [NewNumber(Length)])
  else
    Result := NewArrayOfLength(Length);
  while K < Length do
  begin
    Value := ElementAt(Items, K);
    Add;
    K := K + 1;
  end;
  PutLength(Result, Length);
end;

function ArrayOf_(const A: TArguments): TTagged;
var
  I: LongInt;
begin
  if IsConstructor(A.Receiver) then
    Result := Construct(A.Receiver, [Smi(A.Count)])
  else
    Result := NewArrayOfLength(A.Count);
  for I := 0 to A.Count - 1 do
    CreateElement(Result, I, A[I]);
  PutLength(Result, A.Count);
end;

{ --- the prototype: what changes an array --- }

function ArrayPop(const A: TArguments): TTagged;
var
  V: TTagged;
  Length: Double;
  Last: LongInt;
begin
  V := ToObject(A.Receiver);
  { nobody can tell the difference from the way of the standard }
  if IsPlainArray(V) and (ArrayLength(V) > 0) then
  begin
    Last := ArrayLength(V) - 1;
    Result := ElementAt(V, Last);
    SetArrayLength(V, Last);
    Exit;
  end;
  { for all other objects it is done step by step, as each step can be seen }
  Length := LengthOfArrayLike(V);
  if Length = 0 then
  begin
    PutLength(V, 0);
    Exit(UndefinedValue);
  end;
  Result := ElementAt(V, Length - 1);
  DeleteElement(V, Length - 1);
  PutLength(V, Length - 1);
end;

function ArrayPush_(const A: TArguments): TTagged;
var
  V: TTagged;
  Length: Double;
  I: LongInt;
begin
  V := ToObject(A.Receiver);
  if IsPlainArray(V) and (ArrayLength(V) < kMaxPreallocated) and IsLengthWritable(V) then
  begin
    for I := 0 to A.Count - 1 do
      ArrayPush(V, A[I]);
    Exit(PJSArray(At(V)).Length);
  end;
  Length := LengthOfArrayLike(V);
  { beyond this numbers are not exact any more }
  if Length + A.Count > kMaxSafeInteger then
    ThrowTypeError(TMessageTemplate.kPushPastSafeLength, Smi(A.Count), NewNumber(Length));
  for I := 0 to A.Count - 1 do
    PutProperty(V, KeyOfNumber(Length + I), A[I]);
  PutLength(V, Length + A.Count);
  Result := NewNumber(Length + A.Count);
end;

function ArrayReverse(const A: TArguments): TTagged;
var
  V, Low_, High_: TTagged;
  Length, I, J: Double;
  HasLow, HasHigh: Boolean;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  I := 0;
  { swaps the first and the last, and so on up to the middle }
  while I < Int(Length / 2) do
  begin
    J := Length - I - 1;
    HasLow := FindElement(V, I, Low_);
    HasHigh := FindElement(V, J, High_);
    { a hole is moved like a value }
    if HasHigh then
      PutElement(V, I, High_)
    else if HasLow then
      DeleteElement(V, I);
    if HasLow then
      PutElement(V, J, Low_)
    else if HasHigh then
      DeleteElement(V, J);
    I := I + 1;
  end;
  Result := V;
end;

{ moves Count elements. They may overlap }
procedure MoveElements(V: TTagged; From, To_, Count: Double);
var
  Step: Double;
  Value: TTagged;
begin
  Step := 1;
  { from the end if they go up, so that nothing is written over that is still needed }
  if From < To_ then
  begin
    Step := -1;
    From := From + Count - 1;
    To_ := To_ + Count - 1;
  end;
  while Count > 0 do
  begin
    if FindElement(V, From, Value) then
      PutElement(V, To_, Value)
    else
      DeleteElement(V, To_);
    From := From + Step;
    To_ := To_ + Step;
    Count := Count - 1;
  end;
end;

{ replaces Count elements of a plain array at Start by those of the arguments from First on }
procedure PlainSplice(V: TTagged; Start, Count: LongInt; const A: TArguments; First: LongInt);
var
  Length, Added, I: LongInt;
  E: PFixedArray;
begin
  Length := ArrayLength(V);
  Added := A.Count - First;
  if Added < 0 then
    Added := 0;
  { may make the list longer }
  EnsureCapacity(V, Length + Added - Count);
  if FixedArray(JSObject(V).Elements).Length < Length then
    EnsureCapacity(V, Length);
  E := FixedArray(JSObject(V).Elements);
  if E = At(EmptyFixedArray) then
    Exit;
  { what is behind them moves up or down }
  if Added <> Count then
    Move(E.Items[Start + Count], E.Items[Start + Added], (Length - Start - Count) * kTaggedSize);
  for I := 0 to Added - 1 do
    E.Items[Start + I] := A[First + I];
  if Added < Count then
    SetArrayLength(V, Length + Added - Count)
  else
    PJSArray(At(V)).Length := Smi(Length + Added - Count);
end;

{ without this an array with many holes would take a lot of memory }
function CanSplice(V: TTagged): Boolean; inline;
begin
  Result := IsPlainArray(V) and (ArrayLength(V) < kMaxListLength) and
    (ArrayLength(V) <= FixedArray(JSObject(V).Elements).Length * 2 + 1024);
end;

function ArrayShift(const A: TArguments): TTagged;
var
  V: TTagged;
  Length: Double;
begin
  V := ToObject(A.Receiver);
  if CanSplice(V) and (ArrayLength(V) > 0) then
  begin
    Result := ElementAt(V, 0);
    { the first one is removed, and nothing is put there }
    PlainSplice(V, 0, 1, A, A.Count);
    Exit;
  end;
  Length := LengthOfArrayLike(V);
  if Length = 0 then
  begin
    PutLength(V, 0);
    Exit(UndefinedValue);
  end;
  Result := ElementAt(V, 0);
  MoveElements(V, 1, 0, Length - 1);
  DeleteElement(V, Length - 1);
  PutLength(V, Length - 1);
end;

function ArrayUnshift(const A: TArguments): TTagged;
var
  V: TTagged;
  Length: Double;
  I: LongInt;
begin
  V := ToObject(A.Receiver);
  if CanSplice(V) then
  begin
    PlainSplice(V, 0, 0, A, 0);
    Exit(PJSArray(At(V)).Length);
  end;
  Length := LengthOfArrayLike(V);
  if A.Count > 0 then
  begin
    if Length + A.Count > kMaxSafeInteger then
      ThrowTypeError(TMessageTemplate.kInvalidArrayLength);
    MoveElements(V, 0, A.Count, Length);
    for I := 0 to A.Count - 1 do
      PutElement(V, I, A[I]);
  end;
  PutLength(V, Length + A.Count);
  Result := NewNumber(Length + A.Count);
end;

{ without a second argument all to the end are removed }
function DeleteCount(const A: TArguments; Length, Start: Double): Double;
begin
  if A.Count = 0 then
    Exit(0);
  Result := Length - Start;
  if A.Count > 1 then
  begin
    Result := ToInteger(A[1]);
    if Result < 0 then
      Result := 0
    else if Result > Length - Start then
      Result := Length - Start;
  end;
end;

{ removes some and puts others there. The result has those that were removed }
function ArraySplice(const A: TArguments): TTagged;
var
  V, Value: TTagged;
  Length, Start, Count, K: Double;
  Added, I: LongInt;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  Start := RelativeIndex(A[0], Length, 0);
  Count := DeleteCount(A, Length, Start);
  Added := A.Count - 2;
  if Added < 0 then
    Added := 0;
  if Length + Added - Count > kMaxSafeInteger then
    ThrowTypeError(TMessageTemplate.kInvalidArrayLength);
  Result := ArraySpeciesCreate(V, Count);
  K := 0;
  while K < Count do
  begin
    if FindElement(V, Start + K, Value) then
      CreateElement(Result, K, Value);
    K := K + 1;
  end;
  PutLength(Result, Count);
  { a function may have changed it since }
  if CanSplice(V) and (ArrayLength(V) = Length) then
  begin
    PlainSplice(V, Trunc(Start), Trunc(Count), A, 2);
    Exit;
  end;
  if Added <> Count then
  begin
    MoveElements(V, Start + Count, Start + Added, Length - Start - Count);
    K := Length;
    { those at the end that are left over }
    while K > Length + Added - Count do
    begin
      DeleteElement(V, K - 1);
      K := K - 1;
    end;
  end;
  for I := 0 to Added - 1 do
    PutElement(V, Start + I, A[I + 2]);
  PutLength(V, Length + Added - Count);
end;

function ArrayFill(const A: TArguments): TTagged;
var
  Length, K, Stop: Double;
begin
  Result := ToObject(A.Receiver);
  Length := LengthOfArrayLike(Result);
  K := RelativeIndex(A[1], Length, 0);
  Stop := RelativeIndex(A[2], Length, Length);
  if IsPlainArray(Result) and (ArrayLength(Result) = Length) and (Length < kMaxPreallocated) and (K < Stop) then
  begin
    if FixedArray(JSObject(Result).Elements).Length < Length then
      EnsureCapacity(Result, Trunc(Length));
    { one value for all of them }
    FillDWord(FixedArray(JSObject(Result).Elements).Items[Trunc(K)], Trunc(Stop - K), A[0]);
    Exit;
  end;
  while K < Stop do
  begin
    PutElement(Result, K, A[0]);
    K := K + 1;
  end;
end;

function ArrayCopyWithin(const A: TArguments): TTagged;
var
  Length, To_, From, Count: Double;
begin
  Result := ToObject(A.Receiver);
  Length := LengthOfArrayLike(Result);
  To_ := RelativeIndex(A[0], Length, 0);
  From := RelativeIndex(A[1], Length, 0);
  Count := RelativeIndex(A[2], Length, Length) - From;
  if Count > Length - To_ then
    Count := Length - To_;
  { only then the order matters. Otherwise it is always from the first to the last }
  if (From < To_) and (To_ < From + Count) then
    MoveElements(Result, From, To_, Count)
  else
    while Count > 0 do
    begin
      MoveElements(Result, From, To_, 1);
      From := From + 1;
      To_ := To_ + 1;
      Count := Count - 1;
    end;
end;

{ a list of the elements, without those that are undefined, which are counted. Holes are left out, or undefined }
function CompactElements(V: TTagged; Length: Double; CountsHoles: Boolean; out Count: LongInt;
  out Undefineds: Double): TTagged;
var
  K: Double;
  Value: TTagged;
begin
  Count := 0;
  Undefineds := 0;
  { it is not known how many there are, so it begins small and grows }
  if Length > kMaxListLength then
    Result := NewFixedArray(1024)
  else
    Result := NewFixedArray(Trunc(Length));
  K := 0;
  while K < Length do
  begin
    if CountsHoles then
      Value := ElementAt(V, K)
    else if not FindElement(V, K, Value) then
      Value := TheHoleValue;
    if Value = UndefinedValue then
      Undefineds := Undefineds + 1
    else if Value <> TheHoleValue then
    begin
      if Count = FixedArray(Result).Length then
        Result := CopyFixedArray(Result, Count, Count * 2);
      FixedArray(Result).Items[Count] := Value;
      Inc(Count);
    end;
    K := K + 1;
  end;
end;

{ the values are taken out, put in order and put back }
function ArraySort(const A: TArguments): TTagged;
var
  List: TTagged;
  Length, Undefineds, K: Double;
  Count, I: LongInt;
begin
  CheckComparator(A[0]);
  Result := ToObject(A.Receiver);
  Length := LengthOfArrayLike(Result);
  if Length < 2 then
    Exit;
  List := CompactElements(Result, Length, False, Count, Undefineds);
  SortValues(List, Count, A[0]);
  for I := 0 to Count - 1 do
    PutElement(Result, I, FixedArray(List).Items[I]);
  K := Count;
  { undefined always comes last }
  while K < Count + Undefineds do
  begin
    PutElement(Result, K, UndefinedValue);
    K := K + 1;
  end;
  { and behind it the holes }
  while K < Length do
  begin
    if not IsPlainArray(Result) or (FastSlot(Result, K) <> nil) then
      DeleteElement(Result, K);
    K := K + 1;
  end;
end;

{ --- the prototype: what makes new ones --- }

{ is it taken apart? A script can say so for its own objects }
function IsConcatSpreadable(V: TTagged): Boolean;
var
  Spreadable: TTagged;
begin
  if not IsReceiver(V) then
    Exit(False);
  Spreadable := GetProperty(V, Sym[yIsConcatSpreadable]);
  if Spreadable <> UndefinedValue then
    Exit(ToBoolean(Spreadable));
  Result := IsArray(V);
end;

{ the array itself comes first, then the arguments }
function ArrayConcat(const A: TArguments): TTagged;
var
  V, Item, Value: TTagged;
  N, Length, K: Double;
  I: LongInt;
begin
  V := Coerce(A, 'Array.prototype.concat');
  Result := ArraySpeciesCreate(V, 0);
  N := 0;
  { -1 is the array }
  for I := -1 to A.Count - 1 do
  begin
    if I < 0 then
      Item := V
    else
      Item := A[I];
    if IsConcatSpreadable(Item) then
    begin
      Length := LengthOfArrayLike(Item);
      if N + Length > kMaxSafeInteger then
        ThrowTypeError(TMessageTemplate.kInvalidArrayLength);
      { V8 takes no elements from objects that are longer than an array can be }
      if Length > High(LongWord) then
        Length := 0;
      K := 0;
      while K < Length do
      begin
        if FindElement(Item, K, Value) then
        begin
          if N >= High(LongWord) then
            ThrowInvalidLength;
          CreateElement(Result, N, Value);
        end
        { nothing comes before the next one that is there }
        else if (TypeOf(Item) = TInstanceType.JS_ARRAY) and ArePrototypesWithoutElements and
          (TypeOf(JSObject(Item).Elements) = TInstanceType.FIXED_ARRAY) and
          (K >= FixedArray(JSObject(Item).Elements).Length) then
        begin
          N := N + Length - K;
          Break;
        end;
        N := N + 1;
        K := K + 1;
      end;
    end
    else
    begin
      if N >= kMaxSafeInteger then
        ThrowTypeError(TMessageTemplate.kInvalidArrayLength);
      if N >= High(LongWord) then
        ThrowInvalidLength;
      CreateElement(Result, N, Item);
      N := N + 1;
    end;
  end;
  { here V8 is not the standard's either }
  if N > High(LongWord) then
    N := High(LongWord);
  PutLength(Result, N);
end;

{ the elements from one place up to another }
function ArraySlice(const A: TArguments): TTagged;
var
  V, Value: TTagged;
  Length, K, Stop, Count, N: Double;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  K := RelativeIndex(A[0], Length, 0);
  Stop := RelativeIndex(A[1], Length, Length);
  Count := Stop - K;
  if Count < 0 then
    Count := 0;
  Result := ArraySpeciesCreate(V, Count);
  N := 0;
  while K < Stop do
  begin
    if FindElement(V, K, Value) then
      CreateElement(Result, N, Value);
    K := K + 1;
    N := N + 1;
  end;
  PutLength(Result, N);
end;

{ Mapper is 0 if there is none }
function Flatten(Target, Source: TTagged; Length, Start, Depth: Double; Mapper, ThisArg: TTagged): Double;
var
  K: Double;
  Value: TTagged;
begin
  { one array may contain itself }
  CheckStack;
  K := 0;
  while K < Length do
  begin
    if FindElement(Source, K, Value) then
    begin
      { the function is only called on the first level }
      if Mapper <> 0 then
        Value := Call(Mapper, ThisArg, Value, NewNumber(K), Source);
      if (Depth > 0) and IsArray(Value) then
        Start := Flatten(Target, Value, LengthOfArrayLike(Value), Start, Depth - 1, 0, 0)
      else
      begin
        if Start >= kMaxSafeInteger then
          ThrowTypeError(TMessageTemplate.kInvalidArrayLength);
        CreateElement(Target, Start, Value);
        Start := Start + 1;
      end;
    end;
    K := K + 1;
  end;
  Result := Start;
end;

function ArrayFlat(const A: TArguments): TTagged;
var
  V: TTagged;
  Length, Depth: Double;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  Depth := 1;
  if A[0] <> UndefinedValue then
    Depth := ToInteger(A[0]);
  Result := ArraySpeciesCreate(V, 0);
  Flatten(Result, V, Length, 0, Depth, 0, 0);
end;

function ArrayFlatMap(const A: TArguments): TTagged;
var
  V: TTagged;
  Length: Double;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  CheckCallable(A[0]);
  Result := ArraySpeciesCreate(V, 0);
  Flatten(Result, V, Length, 0, 1, A[0], A[1]);
end;

{ those that begin with to leave the array as it is }
function ArrayToReversed(const A: TArguments): TTagged;
var
  V, List: TTagged;
  Length: Double;
  I: LongInt;
{ holes become undefined in all of these }
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  List := NewList(Length);
  for I := 0 to FixedArray(List).Length - 1 do
    FixedArray(List).Items[I] := ElementAt(V, Length - I - 1);
  Result := NewArrayFromList(List);
end;

function ArrayToSorted(const A: TArguments): TTagged;
var
  V, List: TTagged;
  Length, Undefineds: Double;
  Count: LongInt;
begin
  CheckComparator(A[0]);
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  if Length > kMaxListLength then
    ThrowInvalidLength;
  List := CompactElements(V, Length, True, Count, Undefineds);
  SortValues(List, Count, A[0]);
  { the rest is undefined }
  Result := NewArrayFromList(CopyFixedArray(List, Count, Trunc(Length)));
end;

function ArrayToSpliced(const A: TArguments): TTagged;
var
  V, List: TTagged;
  Length, Start, Count, K: Double;
  Added, I, N: LongInt;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  Start := RelativeIndex(A[0], Length, 0);
  Count := DeleteCount(A, Length, Start);
  Added := A.Count - 2;
  if Added < 0 then
    Added := 0;
  if Length + Added - Count > kMaxSafeInteger then
    ThrowTypeError(TMessageTemplate.kInvalidArrayLength);
  List := NewList(Length + Added - Count);
  N := 0;
  while N < Start do
  begin
    FixedArray(List).Items[N] := ElementAt(V, N);
    Inc(N);
  end;
  for I := 0 to Added - 1 do
  begin
    FixedArray(List).Items[N] := A[I + 2];
    Inc(N);
  end;
  K := Start + Count;
  while K < Length do
  begin
    FixedArray(List).Items[N] := ElementAt(V, K);
    Inc(N);
    K := K + 1;
  end;
  Result := NewArrayFromList(List);
end;

function ArrayWith(const A: TArguments): TTagged;
var
  V, List: TTagged;
  Length, Index: Double;
  I: LongInt;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  { an index outside is an error here, as nothing would be changed }
  Index := ToInteger(A[0]);
  if Index < 0 then
    Index := Index + Length;
  if (Index < 0) or (Index >= Length) then
    ThrowRangeError(TMessageTemplate.kInvalid, Str[sIndex], A[0]);
  List := NewList(Length);
  for I := 0 to FixedArray(List).Length - 1 do
    if I = Index then
      FixedArray(List).Items[I] := A[1]
    else
      FixedArray(List).Items[I] := ElementAt(V, I);
  Result := NewArrayFromList(List);
end;

{ --- the prototype: looking for something --- }

function ArrayAt(const A: TArguments): TTagged;
var
  V: TTagged;
  Length, Index: Double;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  Index := ToInteger(A[0]);
  if Index < 0 then
    Index := Index + Length;
  if (Index < 0) or (Index >= Length) then
    Exit(UndefinedValue);
  Result := ElementAt(V, Index);
end;

function ArrayIncludes(const A: TArguments): TTagged;
var
  V: TTagged;
  Length, K: Double;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  if Length > 0 then
  begin
    K := RelativeIndex(A[1], Length, 0);
    while K < Length do
    begin
      { NaN is found here, but not by indexOf }
      if SameValueZero(ElementAt(V, K), A[0]) then
        Exit(TrueValue);
      K := K + 1;
    end;
  end;
  Result := FalseValue;
end;

{ in an array with few elements far apart: where the first one or the last one from Start on is, or -1 }
function FindInDictionary(V, Value: TTagged; Start: Double; IsForward: Boolean): Double;
var
  Entries: PLongInt;
  Count, I: LongInt;
  Index: LongWord;
  E: PFixedArray;
begin
  Result := -1;
  { by their numbers, which is not the order in which they are kept }
  Entries := SortedEntries(JSObject(V).Elements, Count);
  E := FixedArray(JSObject(V).Elements);
  for I := 0 to Count - 1 do
    if EntryIndex(E, Entries[I], Index) and StrictEquals(E.Items[Entries[I] + kEntryValue], Value) then
      if IsForward then
      begin
        if Index >= Start then
        begin
          Result := Index;
          Break;
        end;
      end
      else if Index <= Start then
        Result := Index;
  FreeMem(Entries);
end;

{ an array with such elements can be searched without going over all numbers }
function HasPlainDictionary(V: TTagged): Boolean;
var
  E: PFixedArray;
  I: LongInt;
begin
  Result := (TypeOf(V) = TInstanceType.JS_ARRAY) and
    (TypeOf(JSObject(V).Elements) = TInstanceType.NUMBER_DICTIONARY) and
    (MapOf(V).Prototype = Native(TNativeSlot.sArrayPrototype)) and ArePrototypesWithoutElements;
  if not Result then
    Exit;
  E := FixedArray(JSObject(V).Elements);
  I := kDictionaryHeader;
  while I < E.Length do
  begin
    { a getter can do anything }
    if IsSmi(E.Items[I + kEntryDetails]) and (SmiValue(E.Items[I + kEntryDetails]) and kAccessorBit <> 0) then
      Exit(False);
    Inc(I, kDictionaryEntrySize);
  end;
end;

function ArrayIndexOf(const A: TArguments): TTagged;
var
  V, Value: TTagged;
  Length, K: Double;
begin
  V := Coerce(A, 'Array.prototype.indexOf');
  Length := LengthOfArrayLike(V);
  if Length > 0 then
  begin
    K := RelativeIndex(A[1], Length, 0);
    if HasPlainDictionary(V) then
      Exit(NewNumber(FindInDictionary(V, A[0], K, True)));
    while K < Length do
    begin
      { === is what counts, and holes are passed over }
      if FindElement(V, K, Value) and StrictEquals(Value, A[0]) then
        Exit(NewNumber(K));
      K := K + 1;
    end;
  end;
  Result := Smi(-1);
end;

function ArrayLastIndexOf(const A: TArguments): TTagged;
var
  V, Value: TTagged;
  Length, K: Double;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  if Length > 0 then
  begin
    { from the end to the beginning }
    K := Length - 1;
    if A.Count > 1 then
    begin
      K := ToInteger(A[1]);
      if K < 0 then
        K := K + Length
      else if K > Length - 1 then
        K := Length - 1;
    end;
    if HasPlainDictionary(V) then
      Exit(NewNumber(FindInDictionary(V, A[0], K, False)));
    while K >= 0 do
    begin
      if FindElement(V, K, Value) and StrictEquals(Value, A[0]) then
        Exit(NewNumber(K));
      K := K - 1;
    end;
  end;
  Result := Smi(-1);
end;

{ --- the prototype: what calls a function for each --- }

type
  TVisit = (kForEach, kEvery, kSome, kFilter, kMap);

{ all five go through the array in the same way, and differ only in what they do with the answer }
function Visit(const A: TArguments; Kind: TVisit; Method: PAnsiChar): TTagged;
var
  V, Value, R: TTagged;
  Length, K, N: Double;
begin
  V := Coerce(A, Method);
  Length := LengthOfArrayLike(V);
  CheckCallable(A[0]);
  case Kind of
    TVisit.kForEach: Result := UndefinedValue;
    TVisit.kEvery: Result := TrueValue;
    TVisit.kSome: Result := FalseValue;
    { filter does not know yet how many there will be }
    TVisit.kFilter: Result := ArraySpeciesCreate(V, 0);
    TVisit.kMap: Result := ArraySpeciesCreate(V, Length);
  end;
  K := 0;
  N := 0;
  { the length is that from the beginning, even if it changes }
  while K < Length do
  begin
    { a hole is no reason to call it }
    if FindElement(V, K, Value) then
    begin
      R := Call(A[0], A[1], Value, NewNumber(K), V);
      case Kind of
        TVisit.kForEach: ;
        TVisit.kEvery:
          { the first no ends every, the first yes ends some }
          if not ToBoolean(R) then
            Exit(FalseValue);
        TVisit.kSome:
          if ToBoolean(R) then
            Exit(TrueValue);
        TVisit.kFilter:
          if ToBoolean(R) then
          begin
            CreateElement(Result, N, Value);
            N := N + 1;
          end;
        TVisit.kMap:
          { a hole in the array stays one in the result }
          CreateElement(Result, K, R);
      end;
    end;
    K := K + 1;
  end;
end;

function ArrayForEach(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kForEach, 'Array.prototype.forEach');
end;

function ArrayEvery(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kEvery, 'Array.prototype.every');
end;

function ArraySome(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kSome, 'Array.prototype.some');
end;

function ArrayFilter(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kFilter, 'Array.prototype.filter');
end;

function ArrayMap(const A: TArguments): TTagged;
begin
  Result := Visit(A, TVisit.kMap, 'Array.prototype.map');
end;

{ holes are undefined here }
function Find(const A: TArguments; IsForward, WantsIndex: Boolean; Method: PAnsiChar): TTagged;
var
  V, Value: TTagged;
  Length, K, Index: Double;
begin
  V := Coerce(A, Method);
  Length := LengthOfArrayLike(V);
  CheckCallable(A[0]);
  K := 0;
  while K < Length do
  begin
    if IsForward then
      Index := K
    else
      Index := Length - 1 - K;
    Value := ElementAt(V, Index);
    if ToBoolean(Call(A[0], A[1], Value, NewNumber(Index), V)) then
      if WantsIndex then
        Exit(NewNumber(Index))
      else
        Exit(Value);
    K := K + 1;
  end;
  if WantsIndex then
    Result := Smi(-1)
  else
    Result := UndefinedValue;
end;

function ArrayFind(const A: TArguments): TTagged;
begin
  Result := Find(A, True, False, 'Array.prototype.find');
end;

function ArrayFindIndex(const A: TArguments): TTagged;
begin
  Result := Find(A, True, True, 'Array.prototype.findIndex');
end;

function ArrayFindLast(const A: TArguments): TTagged;
begin
  Result := Find(A, False, False, 'Array.prototype.findLast');
end;

function ArrayFindLastIndex(const A: TArguments): TTagged;
begin
  Result := Find(A, False, True, 'Array.prototype.findLastIndex');
end;

{ joins all values to one, by a function that gets two of them }
function Reduce(const A: TArguments; IsForward: Boolean; Method: PAnsiChar): TTagged;
var
  V, Value: TTagged;
  Length, K, Index: Double;
begin
  V := Coerce(A, Method);
  Length := LengthOfArrayLike(V);
  CheckCallable(A[0]);
  { without a start the first value is it }
  Result := TheHoleValue;
  if A.Count > 1 then
    Result := A[1];
  K := 0;
  while K < Length do
  begin
    if IsForward then
      Index := K
    else
      Index := Length - 1 - K;
    if FindElement(V, Index, Value) then
      if Result = TheHoleValue then
        Result := Value
      else
        Result := Call(A[0], UndefinedValue, Result, Value, NewNumber(Index), V);
    K := K + 1;
  end;
  { an empty array without a start has no answer }
  if Result = TheHoleValue then
    ThrowTypeError(TMessageTemplate.kReduceNoInitial, InternalizeAscii(Method));
end;

function ArrayReduce(const A: TArguments): TTagged;
begin
  Result := Reduce(A, True, 'Array.prototype.reduce');
end;

function ArrayReduceRight(const A: TArguments): TTagged;
begin
  Result := Reduce(A, False, 'Array.prototype.reduceRight');
end;

{ --- the prototype: text --- }

{ all elements as text, with something between them }
function JoinElements(V: TTagged; Length: Double; Separator, Locales, Options: TTagged; IsLocale: Boolean): TTagged;
var
  Self: TJoined;
  P: PJoined;
  B: TStringBuilder;
  Value, Method: TTagged;
  K: Double;
begin
  CheckStack;
  P := InnermostJoin;
  { an array within itself gives an empty text }
  while P <> nil do
  begin
    if P.V = V then
      Exit(EmptyString);
    P := P.Previous;
  end;
  Self.V := V;
  Self.Previous := InnermostJoin;
  InnermostJoin := @Self;
  { it would be too long in any case }
  if (Length - 1) * StringLength(Separator) > kMaxStringLength then
    ThrowRangeError(TMessageTemplate.kInvalidStringLength);
  B.Init;
  K := 0;
  while K < Length do
  begin
    if K > 0 then
      B.AddString(Separator);
    Value := ElementAt(V, K);
    { undefined and null give an empty text too }
    if not IsNullOrUndefined(Value) then
    begin
      if IsLocale then
      begin
        Method := GetV(Value, KeyOfName(InternalizeAscii('toLocaleString')));
        if Options <> UndefinedValue then
          Value := Call(Method, Value, Locales, Options)
        else if Locales <> UndefinedValue then
          Value := Call(Method, Value, Locales)
        else
          Value := Call(Method, Value);
      end;
      B.AddString(ToString(Value));
    end
    else if (Separator = EmptyString) and (K >= kMaxPreallocated) and IsPlainArray(V) then
      { nothing comes any more }
      Break;
    K := K + 1;
  end;
  { it is finished, so another join may meet it again }
  InnermostJoin := Self.Previous;
  Result := B.Finish;
end;

function ArrayJoin(const A: TArguments): TTagged;
var
  V, Separator: TTagged;
  Length: Double;
begin
  V := ToObject(A.Receiver);
  Length := LengthOfArrayLike(V);
  Separator := Str[sComma];
  if A[0] <> UndefinedValue then
    Separator := ToString(A[0]);
  Result := JoinElements(V, Length, Separator, 0, 0, False);
end;

function ArrayToLocaleString(const A: TArguments): TTagged;
var
  V: TTagged;
begin
  V := ToObject(A.Receiver);
  Result := JoinElements(V, LengthOfArrayLike(V), Str[sComma], A[0], A[1], True);
end;

function ArrayToString(const A: TArguments): TTagged;
var
  V, Join: TTagged;
begin
  V := ToObject(A.Receiver);
  { an array without join is written like any other object }
  Join := GetProperty(V, Str[sJoin]);
  if IsCallable(Join) then
    Result := Call(Join, V)
  else
    Result := ObjectProtoToString(V);
end;

{ --- iterators --- }

function ArrayKeys(const A: TArguments): TTagged;
begin
  Result := NewArrayIterator(ToObject(A.Receiver), kIterateKeys);
end;

function ArrayValues(const A: TArguments): TTagged;
begin
  Result := NewArrayIterator(ToObject(A.Receiver), kIterateValues);
end;

function ArrayEntries(const A: TArguments): TTagged;
begin
  Result := NewArrayIterator(ToObject(A.Receiver), kIterateEntries);
end;

function ArrayIteratorNext(const A: TArguments): TTagged;
var
  Value: TTagged;
  IsMore: Boolean;
begin
  { the object must be one of these, as its fields are used directly }
  if not HasType(A.Receiver, TInstanceType.JS_ARRAY_ITERATOR) then
    ThrowTypeError(TMessageTemplate.kIncompatibleMethodReceiver, InternalizeAscii('Array Iterator.prototype.next'),
      A.Receiver);
  IsMore := ArrayIteratorStep(A.Receiver, Value);
  Result := NewIteratorResult(Value, not IsMore);
end;

{ makes all that a script can see of it }
procedure InstallArray;
const
  { names that old pages use in with, where an array would hide them }
  kUnscopables: array[0..15] of PAnsiChar = ('at', 'copyWithin', 'entries', 'fill', 'find', 'findIndex', 'findLast',
    'findLastIndex', 'flat', 'flatMap', 'includes', 'keys', 'toReversed', 'toSorted', 'toSpliced', 'values');
var
  F, P, Names, Map: TTagged;
  I: LongInt;
begin
  { the prototype is an array too }
  Map := NewMap(TInstanceType.JS_ARRAY, SizeOf(TJSArray), 0, Native(TNativeSlot.sObjectPrototype));
  Map := MapWithProperty(Map, Str[sLength], True, kDontEnum or kDontDelete, NewNativeInfo(Str[sLength],
    Ord(TNativeProperty.kArrayLength)));
  P := NewJSObjectFromMap(Map);
  PJSArray(At(P)).Length := 0;
  { a prototype keeps its form apart, as it is asked often }
  MakePrototypeMap(P);
  SetNative(TNativeSlot.sArrayPrototype, P);
  F := InstallConstructor(Global, 'Array', ArrayConstructor, 1, P, TInstanceType.JS_ARRAY, SizeOf(TJSArray), 0);
  HideInStacks(F);
  SetNative(TNativeSlot.sArrayFunction, F);
  { length is in all of them at the same place }
  JSFunction(F).PrototypeOrInitialMap := MapWithProperty(InitialMap(F), Str[sLength], True, kDontEnum or kDontDelete,
    NewNativeInfo(Str[sLength], Ord(TNativeProperty.kArrayLength)));
  InstallFunction(F, 'isArray', ArrayIsArray, 1);
  InstallFunction(F, 'from', ArrayFrom, 1);
  InstallFunction(F, 'fromAsync', ArrayFromAsync, 1);
  InstallFunction(F, 'of', ArrayOf_, 0);
  InstallSpecies(F);

  InstallFunction(P, 'at', ArrayAt, 1);
  InstallFunction(P, 'concat', ArrayConcat, 1);
  InstallFunction(P, 'copyWithin', ArrayCopyWithin, 2);
  InstallFunction(P, 'fill', ArrayFill, 1);
  InstallFunction(P, 'find', ArrayFind, 1);
  InstallFunction(P, 'findIndex', ArrayFindIndex, 1);
  InstallFunction(P, 'findLast', ArrayFindLast, 1);
  InstallFunction(P, 'findLastIndex', ArrayFindLastIndex, 1);
  InstallFunction(P, 'lastIndexOf', ArrayLastIndexOf, 1);
  InstallFunction(P, 'pop', ArrayPop, 0);
  InstallFunction(P, 'push', ArrayPush_, 1);
  InstallFunction(P, 'reverse', ArrayReverse, 0);
  InstallFunction(P, 'shift', ArrayShift, 0);
  InstallFunction(P, 'unshift', ArrayUnshift, 1);
  InstallFunction(P, 'slice', ArraySlice, 2);
  InstallFunction(P, 'sort', ArraySort, 1);
  InstallFunction(P, 'splice', ArraySplice, 2);
  InstallFunction(P, 'includes', ArrayIncludes, 1);
  InstallFunction(P, 'indexOf', ArrayIndexOf, 1);
  InstallFunction(P, 'join', ArrayJoin, 1);
  InstallFunction(P, 'keys', ArrayKeys, 0);
  InstallFunction(P, 'entries', ArrayEntries, 0);
  SetNative(TNativeSlot.sArrayProtoValues, InstallFunction(P, 'values', ArrayValues, 0));
  { the same function as values }
  AddProperty(P, KeyOfName(Sym[yIterator]), Native(TNativeSlot.sArrayProtoValues), kDontEnum);
  InstallFunction(P, 'forEach', ArrayForEach, 1);
  InstallFunction(P, 'filter', ArrayFilter, 1);
  InstallFunction(P, 'flat', ArrayFlat, 0);
  InstallFunction(P, 'flatMap', ArrayFlatMap, 1);
  InstallFunction(P, 'map', ArrayMap, 1);
  InstallFunction(P, 'every', ArrayEvery, 1);
  InstallFunction(P, 'some', ArraySome, 1);
  InstallFunction(P, 'reduce', ArrayReduce, 1);
  InstallFunction(P, 'reduceRight', ArrayReduceRight, 1);
  InstallFunction(P, 'toReversed', ArrayToReversed, 0);
  InstallFunction(P, 'toSorted', ArrayToSorted, 1);
  InstallFunction(P, 'toSpliced', ArrayToSpliced, 2);
  InstallFunction(P, 'with', ArrayWith, 2);
  InstallFunction(P, 'toLocaleString', ArrayToLocaleString, 0);
  InstallFunction(P, 'toString', ArrayToString, 0);
  Names := NewObjectWithPrototype(NullValue);
  for I := 0 to High(kUnscopables) do
    InstallValue(Names, kUnscopables[I], TrueValue, kNoAttributes);
  AddProperty(P, KeyOfName(Sym[yUnscopables]), Names, kDontEnum or kReadOnly);

  { what all iterators of arrays inherit from }
  P := NewObjectWithPrototype(Native(TNativeSlot.sIteratorPrototype));
  MakePrototypeMap(P);
  SetNative(TNativeSlot.sArrayIteratorPrototype, P);
  SetNative(TNativeSlot.sArrayIteratorMap, NewMap(TInstanceType.JS_ARRAY_ITERATOR, SizeOf(TJSArrayIterator), 0, P));
  SetNative(TNativeSlot.sArrayIteratorNext, InstallFunction(P, 'next', ArrayIteratorNext, 0));
  InstallToStringTag(P, 'Array Iterator');
end;

end.
