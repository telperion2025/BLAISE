{ v8.ordered_hash_table - what is in a Map or a Set, in the order in which it was added; and in a WeakMap or a WeakSet,
  whose keys it does not keep alive. After Chromium 150's v8/src/objects/ordered-hash-table.*, js-collection.* and
  hash-table.*. Copyright 2014 the V8 project authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see
  licences/v8.txt.
  What is different here: sets have values too, which nobody looks at. An object needs no hash of its own, because it
  never moves. }
unit v8.ordered_hash_table;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

function NewOrderedTable: TTagged;
{ 0 becomes the same as -0 }
function NormalizeKey(Key: TTagged): TTagged; inline;
{ where its value is, or nil }
function FindEntry(Table, Key: TTagged): PTagged;
{ of the TJSCollection V }
procedure PutEntry(V, Key, Value: TTagged);
{ False if it was not there }
function RemoveEntry(V, Key: TTagged): Boolean;
procedure ClearEntries(V: TTagged);
function EntryCount(Table: TTagged): LongInt; inline;
function CopyTable(Table: TTagged): TTagged;
{ goes on behind Index, which begins with 0. Both change if the table became another one meanwhile. False at the end }
function NextEntry(var Table: TTagged; var Index: LongInt; out Key, Value: TTagged): Boolean;

{ --- of keys that may go --- }

function NewWeakTable: TTagged;
function CanBeHeldWeakly(V: TTagged): Boolean;
function FindWeakEntry(Table, Key: TTagged): PTagged;
procedure PutWeakEntry(V, Key, Value: TTagged);
function RemoveWeakEntry(V, Key: TTagged): Boolean;

implementation

uses
  v8.object_, v8.roots, v8.string_;

const
  { small numbers. Once there is a newer table, that is in the place of the first }
  kCount = 0;
  { of those deleted. -1 if all were at once }
  kDeleted = 1;
  kBucketCount = 2;
  kFirstBucket = 3;
  { entries come behind the buckets }
  kEntrySize = 3;
  kValue = 1;
  { the next one of the same bucket, as the number of the entry, or -1 }
  kChain = 2;
  kEntriesPerBucket = 2;
  kInitialBuckets = 2;

function Mix(Value: LongWord): LongWord; inline;
begin
  Value := Value xor (Value shr 16);
  Value := Value * $85EBCA6B;
  Value := Value xor (Value shr 13);
  Result := Value xor (Value shr 16);
end;

function HashOfKey(Key: TTagged): LongWord;
var
  Value: Double;
  Bits: QWord;
begin
  if IsSmi(Key) then
    Exit(Mix(LongWord(SmiValue(Key))));
  if IsString(Key) then
    Exit(Mix(HashOf(Key)));
  case TypeOf(Key) of
    TInstanceType.HEAP_NUMBER:
      begin
        Value := NumberValue(Key);
        if IsNaN(Value) then
          Exit(1);
        if (Abs(Value) < 1 shl 30) and (Value = Trunc(Value)) then
          Exit(Mix(LongWord(Trunc(Value))));
        Bits := PQWord(@Value)^;
        Result := Mix(LongWord(Bits) xor LongWord(Bits shr 32));
      end;
    TInstanceType.BIGINT:
      if PBigInt(At(Key)).Length = 0 then
        Result := 2
      else
        Result := Mix(PBigInt(At(Key)).Digits[0]);
  else
    Result := Mix(LongWord(Key));
  end;
end;

function NormalizeKey(Key: TTagged): TTagged;
begin
  Result := Key;
  if IsHeapNumber(Key) and (NumberValue(Key) = 0) then
    Result := Smi(0);
end;

function IsSameKey(A, B: TTagged): Boolean; inline;
begin
  if A = B then
    Exit(True);
  if IsSmi(A) and IsSmi(B) then
    Exit(False);
  Result := SameValueZero(A, B);
end;

function NewTableOf(Buckets: LongInt): TTagged;
var
  T: PFixedArray;
  I: LongInt;
begin
  Result := NewFixedArrayOf(kFirstBucket + Buckets * (1 + kEntriesPerBucket * kEntrySize), 0,
    TInstanceType.ORDERED_HASH_TABLE);
  T := FixedArray(Result);
  T.Items[kBucketCount] := Smi(Buckets);
  for I := 0 to Buckets - 1 do
    T.Items[kFirstBucket + I] := Smi(-1);
end;

function NewOrderedTable: TTagged;
begin
  Result := NewTableOf(kInitialBuckets);
end;

function EntryCount(Table: TTagged): LongInt;
begin
  Result := SmiValue(FixedArray(Table).Items[kCount]);
end;

function EntryAt(T: PFixedArray; Entry: LongInt): PTagged; inline;
begin
  Result := @T.Items[kFirstBucket + SmiValue(T.Items[kBucketCount]) + Entry * kEntrySize];
end;

function FindEntry(Table, Key: TTagged): PTagged;
var
  T: PFixedArray;
  Entry: LongInt;
begin
  T := FixedArray(Table);
  Entry := SmiValue(T.Items[kFirstBucket + LongInt(HashOfKey(Key) and LongWord(SmiValue(T.Items[kBucketCount]) - 1))]);
  while Entry >= 0 do
  begin
    Result := EntryAt(T, Entry);
    if IsSameKey(Result^, Key) then
      Exit(Result + kValue);
    Entry := SmiValue(Result[kChain]);
  end;
  Result := nil;
end;

{ of a key that is not there. There is room }
procedure Append(Table, Key, Value: TTagged);
var
  T: PFixedArray;
  Bucket, P: PTagged;
  Entry: LongInt;
begin
  T := FixedArray(Table);
  Entry := SmiValue(T.Items[kCount]) + SmiValue(T.Items[kDeleted]);
  Bucket := @T.Items[kFirstBucket + LongInt(HashOfKey(Key) and LongWord(SmiValue(T.Items[kBucketCount]) - 1))];
  P := EntryAt(T, Entry);
  P[0] := Key;
  P[kValue] := Value;
  P[kChain] := Bucket^;
  Bucket^ := Smi(Entry);
  T.Items[kCount] := Smi(SmiValue(T.Items[kCount]) + 1);
end;

function WithBuckets(Table: TTagged; Buckets: LongInt): TTagged;
var
  T: PFixedArray;
  P: PTagged;
  I: LongInt;
begin
  Result := NewTableOf(Buckets);
  T := FixedArray(Table);
  for I := 0 to SmiValue(T.Items[kCount]) + SmiValue(T.Items[kDeleted]) - 1 do
  begin
    P := EntryAt(T, I);
    if P^ <> TheHoleValue then
      Append(Result, P^, P[kValue]);
  end;
end;

{ iterators find the new one through the old one }
procedure Replace(V, NewTable: TTagged);
begin
  FixedArray(PJSCollection(At(V)).Table).Items[kCount] := NewTable;
  PJSCollection(At(V)).Table := NewTable;
end;

function CopyTable(Table: TTagged): TTagged;
begin
  Result := WithBuckets(Table, SmiValue(FixedArray(Table).Items[kBucketCount]));
end;

procedure PutEntry(V, Key, Value: TTagged);
var
  Table: TTagged;
  T: PFixedArray;
  P: PTagged;
  Buckets, Count: LongInt;
begin
  Table := PJSCollection(At(V)).Table;
  P := FindEntry(Table, Key);
  if P <> nil then
  begin
    P^ := Value;
    Exit;
  end;
  T := FixedArray(Table);
  Buckets := SmiValue(T.Items[kBucketCount]);
  Count := SmiValue(T.Items[kCount]);
  if Count + SmiValue(T.Items[kDeleted]) >= Buckets * kEntriesPerBucket then
  begin
    if Count >= Buckets then
      Buckets := Buckets * 2;
    Replace(V, WithBuckets(Table, Buckets));
    Table := PJSCollection(At(V)).Table;
  end;
  Append(Table, NormalizeKey(Key), Value);
end;

function RemoveEntry(V, Key: TTagged): Boolean;
var
  T: PFixedArray;
  P: PTagged;
  Buckets, Count: LongInt;
begin
  P := FindEntry(PJSCollection(At(V)).Table, Key);
  if P = nil then
    Exit(False);
  P^ := TheHoleValue;
  P[-kValue] := TheHoleValue;
  T := FixedArray(PJSCollection(At(V)).Table);
  Count := SmiValue(T.Items[kCount]) - 1;
  T.Items[kCount] := Smi(Count);
  T.Items[kDeleted] := Smi(SmiValue(T.Items[kDeleted]) + 1);
  Buckets := SmiValue(T.Items[kBucketCount]);
  if (Buckets > kInitialBuckets) and (Count < Buckets div 2) then
    Replace(V, WithBuckets(PJSCollection(At(V)).Table, Buckets div 2));
  Result := True;
end;

procedure ClearEntries(V: TTagged);
var
  Old: TTagged;
begin
  Old := PJSCollection(At(V)).Table;
  Replace(V, NewOrderedTable);
  FixedArray(Old).Items[kDeleted] := Smi(-1);
end;

function NextEntry(var Table: TTagged; var Index: LongInt; out Key, Value: TTagged): Boolean;
var
  T: PFixedArray;
  P: PTagged;
  I, Holes: LongInt;
begin
  T := FixedArray(Table);
  while not IsSmi(T.Items[kCount]) do
  begin
    if T.Items[kDeleted] = Smi(-1) then
      Index := 0
    else if T.Items[kDeleted] <> 0 then
    begin
      Holes := 0;
      for I := 0 to Index - 1 do
        Inc(Holes, Ord(EntryAt(T, I)^ = TheHoleValue));
      Dec(Index, Holes);
    end;
    Table := T.Items[kCount];
    T := FixedArray(Table);
  end;
  while Index < SmiValue(T.Items[kCount]) + SmiValue(T.Items[kDeleted]) do
  begin
    P := EntryAt(T, Index);
    Inc(Index);
    if P^ <> TheHoleValue then
    begin
      Key := P^;
      Value := P[kValue];
      Exit(True);
    end;
  end;
  Key := UndefinedValue;
  Value := UndefinedValue;
  Result := False;
end;

{ --- of keys that may go --- }

const
  { in EPHEMERON_TABLE: kCount and kDeleted as above, then one that is free, then pairs. A key is 0 where nothing ever
    was, and a small number where something was: see v8.heap }
  kFirstPair = 3;
  kWasDeleted = 1;
  kInitialPairs = 4;

function CanBeHeldWeakly(V: TTagged): Boolean;
begin
  Result := IsReceiver(V) or IsSymbol(V) and (PSymbol(At(V)).Flags and kSymbolIsInRegistry = 0);
end;

function NewWeakTableOf(Pairs: LongInt): TTagged;
begin
  Result := NewFixedArrayOf(kFirstPair + Pairs * 2, 0, TInstanceType.EPHEMERON_TABLE);
end;

function NewWeakTable: TTagged;
begin
  Result := NewWeakTableOf(kInitialPairs);
end;

{ the key, or the first free place for it }
function Probe(T: PFixedArray; Key: TTagged): PTagged;
var
  Mask, I: LongWord;
  Free: PTagged;
begin
  Mask := LongWord(T.Length - kFirstPair) div 2 - 1;
  I := Mix(LongWord(Key)) and Mask;
  Free := nil;
  repeat
    Result := @T.Items[kFirstPair + LongInt(I) * 2];
    if Result^ = Key then
      Exit;
    if Result^ = 0 then
    begin
      if Free <> nil then
        Result := Free;
      Exit;
    end;
    if (Free = nil) and IsSmi(Result^) then
      Free := Result;
    I := (I + 1) and Mask;
  until False;
end;

function FindWeakEntry(Table, Key: TTagged): PTagged;
begin
  Result := Probe(FixedArray(Table), Key);
  if Result^ = Key then
    Inc(Result)
  else
    Result := nil;
end;

procedure PutWeakEntry(V, Key, Value: TTagged);
var
  Table, Bigger: TTagged;
  T: PFixedArray;
  P, Q: PTagged;
  Pairs, I: LongInt;
begin
  Table := PJSCollection(At(V)).Table;
  T := FixedArray(Table);
  P := Probe(T, Key);
  if P^ = Key then
  begin
    P[1] := Value;
    Exit;
  end;
  Pairs := (T.Length - kFirstPair) div 2;
  if (SmiValue(T.Items[kCount]) + SmiValue(T.Items[kDeleted]) + 1) * 4 > Pairs * 3 then
  begin
    while (SmiValue(T.Items[kCount]) + 1) * 2 > Pairs do
      Pairs := Pairs * 2;
    Bigger := NewWeakTableOf(Pairs);
    for I := 0 to (T.Length - kFirstPair) div 2 - 1 do
    begin
      P := @T.Items[kFirstPair + I * 2];
      if IsSmi(P^) then
        Continue;
      Q := Probe(FixedArray(Bigger), P^);
      Q[0] := P[0];
      Q[1] := P[1];
    end;
    FixedArray(Bigger).Items[kCount] := T.Items[kCount];
    PJSCollection(At(V)).Table := Bigger;
    T := FixedArray(Bigger);
    P := Probe(T, Key);
  end;
  if P^ <> 0 then
    T.Items[kDeleted] := Smi(SmiValue(T.Items[kDeleted]) - 1);
  P[0] := Key;
  P[1] := Value;
  T.Items[kCount] := Smi(SmiValue(T.Items[kCount]) + 1);
end;

function RemoveWeakEntry(V, Key: TTagged): Boolean;
var
  T: PFixedArray;
  P: PTagged;
begin
  T := FixedArray(PJSCollection(At(V)).Table);
  P := Probe(T, Key);
  if P^ <> Key then
    Exit(False);
  P[0] := Smi(kWasDeleted);
  P[1] := 0;
  T.Items[kCount] := Smi(SmiValue(T.Items[kCount]) - 1);
  T.Items[kDeleted] := Smi(SmiValue(T.Items[kDeleted]) + 1);
  Result := True;
end;

end.
