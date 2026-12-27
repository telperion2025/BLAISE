{ v8.iterator - going through whatever can be iterated. After Chromium 150's v8/src/builtins/iterator.tq,
  builtins-iterator-gen.cc and builtins-array-gen.cc (%ArrayIteratorPrototype%.next). Copyright 2018 the V8 project
  authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see licences/v8.txt. }
unit v8.iterator;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$modeswitch nestedprocvars}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects, v8.message_template;

const
  { what an iterator of an array, a map or a set gives }
  kIterateKeys = 0;
  kIterateValues = 1;
  kIterateEntries = 2;

type
  TIteratorRecord = record
    Iterator, Next: TTagged;
  end;
  TValueVisitor = procedure(Value: TTagged) is nested;

{ throws if it cannot be iterated }
function GetIteratorMethod(V: TTagged): TTagged;
function GetIteratorRecord(V, Method: TTagged): TIteratorRecord; overload;
function GetIteratorRecord(V: TTagged): TIteratorRecord; overload; inline;
{ of an object that is an iterator itself }
function GetIteratorDirect(V: TTagged): TIteratorRecord;
{ False at the end }
function IteratorStep(const R: TIteratorRecord; out Value: TTagged): Boolean;
{ when what goes through it stops before the end }
procedure IteratorClose(Iterator: TTagged);
{ the same after something was thrown, which is then thrown again. What closing itself throws is forgotten }
procedure IteratorCloseAndRethrow(Iterator: TTagged);
{ if P throws the iterator is closed }
procedure ForEachIn(V: TTagged; P: TValueVisitor);
{ a FIXED_ARRAY }
function IterableToList(V: TTagged): TTagged; overload;
function IterableToList(V, Method: TTagged): TTagged; overload;

{ the elements of any object with a length, as apply takes them. A FIXED_ARRAY }
function ListFromArrayLike(V: TTagged): TTagged;

{ --- arrays --- }

function NewArrayIterator(V: TTagged; Kind: LongInt): TTagged;
{ what its method next does. False at the end }
function ArrayIteratorStep(Iterator: TTagged; out Value: TTagged): Boolean;
{ an array for which nobody changed what iterating does: its elements may be read one after the other }
function IsArrayIterationIntact(V: TTagged): Boolean;


implementation

uses
  v8.contexts, v8.execution, v8.isolate, v8.js_array_buffer, v8.js_objects, v8.map, v8.messages, v8.object_,
  v8.roots, v8.string_;

function GetIteratorMethod(V: TTagged): TTagged;
begin
  if IsNullOrUndefined(V) then
    ThrowNotIterable(V);
  Result := GetV(V, KeyOfName(Sym[yIterator]));
  if not IsCallable(Result) then
    ThrowNotIterable(V);
end;

function GetIteratorRecord(V, Method: TTagged): TIteratorRecord;
begin
  { a new one for each time }
  Result.Iterator := Call(Method, V);
  if not IsReceiver(Result.Iterator) then
    ThrowTypeError(TMessageTemplate.kSymbolIteratorInvalid);
  { next is looked up only once }
  Result.Next := GetProperty(Result.Iterator, Str[sNext]);
end;

function GetIteratorRecord(V: TTagged): TIteratorRecord;
begin
  Result := GetIteratorRecord(V, GetIteratorMethod(V));
end;

function GetIteratorDirect(V: TTagged): TIteratorRecord;
begin
  Result.Iterator := V;
  Result.Next := GetProperty(V, Str[sNext]);
end;

function IteratorStep(const R: TIteratorRecord; out Value: TTagged): Boolean;
var
  Step: TTagged;
begin
  Value := UndefinedValue;
  { the short way without an object for each step }
  if (R.Next = Native(TNativeSlot.sArrayIteratorNext)) and HasType(R.Iterator, TInstanceType.JS_ARRAY_ITERATOR) then
    Exit(ArrayIteratorStep(R.Iterator, Value));
  Step := Call(R.Next, R.Iterator);
  if not IsReceiver(Step) then
    ThrowTypeError(TMessageTemplate.kIteratorResultNotAnObject, Step);
  if ToBoolean(GetProperty(Step, Str[sDone])) then
    Exit(False);
  Value := GetProperty(Step, Str[sValue]);
  Result := True;
end;

procedure IteratorClose(Iterator: TTagged);
var
  Method, Answer: TTagged;
begin
  Method := GetMethod(Iterator, KeyOfName(Str[sReturn]));
  if Method = UndefinedValue then
    Exit;
  { it is told that no more is asked for }
  Answer := Call(Method, Iterator);
  if not IsReceiver(Answer) then
    ThrowTypeError(TMessageTemplate.kIteratorResultNotAnObject, Answer);
end;

procedure IteratorCloseAndRethrow(Iterator: TTagged);
var
  Saved: TTagged;

  procedure Try_;
  var
    Method: TTagged;
  begin
    Method := GetMethod(Iterator, KeyOfName(Str[sReturn]));
    if Method <> UndefinedValue then
      Call(Method, Iterator);
  end;

begin
  Saved := CaughtException;
  { when the script is stopped nothing of it may run any more }
  if not IsTerminating then
    TryRun(Try_);
  Throw(Saved);
end;

procedure ForEachIn(V: TTagged; P: TValueVisitor);
var
  R: TIteratorRecord;
  IsInside: Boolean;

  procedure Run;
  var
    Value: TTagged;
  begin
    { only what P throws closes it. If next throws the iterator is done anyway }
    while IteratorStep(R, Value) do
    begin
      IsInside := True;
      P(Value);
      IsInside := False;
    end;
  end;

begin
  IsInside := False;
  R := GetIteratorRecord(V);
  if TryRun(Run) then
    Exit;
  if IsInside then
    IteratorCloseAndRethrow(R.Iterator);
  Rethrow;
end;

function IterableToList(V: TTagged): TTagged;
var
  I: LongInt;
begin
  { the elements can be copied at once }
  if IsArrayIterationIntact(V) and IsFastArray(V) then
  begin
    Result := CopyFixedArray(JSObject(V).Elements, ArrayLength(V), ArrayLength(V));
    { holes are undefined to an iterator }
    for I := 0 to FixedArray(Result).Length - 1 do
      if FixedArray(Result).Items[I] = TheHoleValue then
        FixedArray(Result).Items[I] := UndefinedValue;
    Exit;
  end;
  Result := IterableToList(V, GetIteratorMethod(V));
end;

function IterableToList(V, Method: TTagged): TTagged;
var
  R: TIteratorRecord;
  Count: LongInt;
  Value: TTagged;
begin
  R := GetIteratorRecord(V, Method);
  Result := EmptyFixedArray;
  Count := 0;
  while IteratorStep(R, Value) do
  begin
    if Count = FixedArray(Result).Length then
      { it is not known how many there are }
      Result := CopyFixedArray(Result, Count, Count * 2 + 8);
    FixedArray(Result).Items[Count] := Value;
    Inc(Count);
  end;
  Result := CopyFixedArray(Result, Count, Count);
end;

function ListFromArrayLike(V: TTagged): TTagged;
var
  I, Length: LongInt;
  Count: Double;
begin
  if not IsReceiver(V) then
    ThrowTypeError(TMessageTemplate.kCalledOnNonObject, InternalizeAscii('CreateListFromArrayLike'));
  { the elements can be copied at once }
  if IsFastArray(V) then
  begin
    Result := CopyFixedArray(JSObject(V).Elements, ArrayLength(V), ArrayLength(V));
    for I := 0 to FixedArray(Result).Length - 1 do
      if FixedArray(Result).Items[I] = TheHoleValue then
        FixedArray(Result).Items[I] := UndefinedValue;
    Exit;
  end;
  Count := LengthOfArrayLike(V);
  { so many cannot be given to a function }
  if Count > kValueStackSize then
    ThrowRangeError(TMessageTemplate.kTooManyArguments);
  Length := Trunc(Count);
  Result := NewFixedArray(Length);
  for I := 0 to Length - 1 do
    FixedArray(Result).Items[I] := GetElement(V, I);
end;

{ --- arrays --- }

function NewArrayIterator(V: TTagged; Kind: LongInt): TTagged;
var
  P: PJSArrayIterator;
begin
  Result := NewJSObjectFromMap(Native(TNativeSlot.sArrayIteratorMap));
  P := At(Result);
  P.Iterated := V;
  P.NextIndex := 0;
  P.Kind := Smi(Kind);
end;

function ArrayIteratorStep(Iterator: TTagged; out Value: TTagged): Boolean;
var
  P: PJSArrayIterator;
  V, Key: TTagged;
  Index, Length: Double;
  E: PFixedArray;
  I: LongInt;
begin
  P := At(Iterator);
  V := P.Iterated;
  Value := UndefinedValue;
  { it has come to the end before }
  if V = UndefinedValue then
    Exit(False);
  { mostly it is one of these }
  if IsSmi(P.NextIndex) and (P.Kind = Smi(kIterateValues)) and (TypeOf(V) = TInstanceType.JS_ARRAY) then
  begin
    I := SmiValue(P.NextIndex);
    E := FixedArray(JSObject(V).Elements);
    if (I < ArrayLength(V)) and (E.Map = Maps[TInstanceType.FIXED_ARRAY]) and (I < E.Length) and
      (E.Items[I] <> TheHoleValue) then
    begin
      Value := E.Items[I];
      P.NextIndex := Smi(I + 1);
      Exit(True);
    end;
  end;
  { its buffer could be gone meanwhile }
  if TypeOf(V) = TInstanceType.JS_TYPED_ARRAY then
  begin
    if IsOutOfBounds(V) then
      ThrowTypeError(TMessageTemplate.kTypedArrayDetachedErrorOperation, Str[sNext]);
    Length := TypedArrayLength(V);
  end
  else
    Length := LengthOfArrayLike(V);
  Index := NumberValue(P.NextIndex);
  if Index >= Length then
  begin
    { it stays at its end, even if the array grows }
    P.Iterated := UndefinedValue;
    Exit(False);
  end;
  Key := NewNumber(Index);
  P.NextIndex := NewNumber(Index + 1);
  if P.Kind = Smi(kIterateKeys) then
  begin
    Value := Key;
    Exit(True);
  end;
  Value := GetProperty(V, KeyOfNumber(Index), V);
  if P.Kind = Smi(kIterateEntries) then
    Value := NewArray([Key, Value]);
  Result := True;
end;

function HasValue(V, Name, Value: TTagged): Boolean;
var
  P: TOwnProperty;
begin
  Result := GetOwn(V, KeyOfName(Name), P) and (P.Kind = TPropertyKind.kData) and (P.Value = Value);
end;

function IsArrayIterationIntact(V: TTagged): Boolean;
var
  P: TOwnProperty;
begin
  Result := HasType(V, TInstanceType.JS_ARRAY) and (MapOf(V).Prototype = Native(TNativeSlot.sArrayPrototype)) and
    { each of these could be replaced by a script }
    HasValue(Native(TNativeSlot.sArrayPrototype), Sym[yIterator], Native(TNativeSlot.sArrayProtoValues)) and
    HasValue(Native(TNativeSlot.sArrayIteratorPrototype), Str[sNext], Native(TNativeSlot.sArrayIteratorNext)) and
    ((MapOf(V).OwnDescriptorCount = 1) or not GetOwn(V, KeyOfName(Sym[yIterator]), P)) and ArePrototypesWithoutElements;
end;

end.
