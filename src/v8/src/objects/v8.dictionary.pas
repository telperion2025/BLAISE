{ v8.dictionary - hash tables from names or numbers to values and what is known of them. After Chromium 150's
  v8/src/objects/dictionary.*, hash-table.* and property-details.h. Copyright 2012 the V8 project authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see licences/v8.txt.
  They are arrays: the count, how many were deleted, the number of the next one in the order of adding, something free,
  and then a key, a value and details each. }
unit v8.dictionary;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}{$Q-}{$R-}
{$excessprecision off}{$minfpconstprec 64}

interface

uses
  v8.objects;

const
  { attributes of a property }
  kNoAttributes = 0;
  kReadOnly = 1;
  kDontEnum = 2;
  kDontDelete = 4;
  kFrozenAttributes = kReadOnly or kDontDelete;

  { the details of a property, as a small number: bit 0 is 1 if it has functions, the next three are attributes. What
    comes above is where its value is, or its place in the order, or the highest two bits of a number }
  kAccessorBit = 1;
  kAttributesShift = 1;
  kDetailsShift = 4;
  { of an entry with a number }
  kIndexIsUsed = 64;
  kIndexWasDeleted = 128;

  kDictionaryHeader = 4;
  kDictionaryEntrySize = 3;
  kEntryValue = 1;
  kEntryDetails = 2;

{ Value above the attributes }
function MakeDetails(IsAccessor: Boolean; Attributes: LongInt; Value: LongInt = 0): LongInt; inline;
{ only the three attributes }
function DetailsAttributes(Details: LongInt): LongInt; inline;

{ InstanceType tells whether the keys are names or numbers. There is room for ExpectedCount without growing }
function NewDictionary(InstanceType: TInstanceType; ExpectedCount: LongInt): TTagged;
{ without those that were deleted }
function DictionaryCount(Dictionary: TTagged): LongInt; inline;
{ where the entry begins, or -1 }
function FindName(Dictionary, Name: TTagged): LongInt;
{ the same for a number }
function FindIndex(Dictionary: TTagged; Index: LongWord): LongInt;
{ of what is not there yet. Details without what is above the attributes. The result may be a new one }
function AddName(Dictionary, Name, Value: TTagged; Details: LongInt): TTagged;
function AddIndex(Dictionary: TTagged; Index: LongWord; Value: TTagged; Details: LongInt): TTagged;
{ Entry is what FindName or FindIndex gave }
procedure DeleteEntry(Dictionary: TTagged; Entry: LongInt);
{ False if it is free }
function EntryIndex(Dictionary: PFixedArray; Entry: LongInt; out Index: LongWord): Boolean; inline;
{ where entries are, in the order they were added or that of their numbers. Give it back with FreeMem }
function SortedEntries(Dictionary: TTagged; out Count: LongInt): PLongInt;

implementation

uses
  v8.roots;

function MakeDetails(IsAccessor: Boolean; Attributes, Value: LongInt): LongInt;
begin
  Result := Ord(IsAccessor) or Attributes shl kAttributesShift or Value shl kDetailsShift;
end;

function DetailsAttributes(Details: LongInt): LongInt;
begin
  Result := (Details shr kAttributesShift) and 7;
end;

function NewDictionary(InstanceType: TInstanceType; ExpectedCount: LongInt): TTagged;
var
  Capacity: LongInt;
begin
  { the capacity is a power of two, and it is never more than two thirds full }
  Capacity := 4;
  while Capacity * 2 < ExpectedCount * 3 do
    Capacity := Capacity * 2;
  Result := NewFixedArrayOf(kDictionaryHeader + Capacity * kDictionaryEntrySize, 0, InstanceType);
end;

function DictionaryCount(Dictionary: TTagged): LongInt;
begin
  Result := SmiValue(FixedArray(Dictionary).Items[0]);
end;

{ the number of places }
function CapacityOf(D: PFixedArray): LongInt; inline;
begin
  Result := (D.Length - kDictionaryHeader) div kDictionaryEntrySize;
end;

{ numbers often follow each other, so their bits are mixed to spread them over the table }
function MixIndex(Index: LongWord): LongWord; inline;
begin
  Result := Index xor (Index shr 16);
  Result := LongWord(Result * $45D9F3B);
  Result := Result xor (Result shr 16);
end;

function FindName(Dictionary, Name: TTagged): LongInt;
var
  D: PFixedArray;
  Mask, I: LongWord;
  Key: TTagged;
begin
  D := FixedArray(Dictionary);
  { the capacity is a power of two, so an and does the work of a division }
  Mask := CapacityOf(D) - 1;
  I := (PName(At(Name)).Hash shr kHashShift) and Mask;
  while True do
  begin
    Result := kDictionaryHeader + LongInt(I) * kDictionaryEntrySize;
    Key := D.Items[Result];
    if Key = Name then
      Exit;
    { a place that was never used ends the search. One that was deleted does not }
    if Key = 0 then
      Exit(-1);
    { taken by another one, so try the next place }
    I := (I + 1) and Mask;
  end;
end;

function EntryIndex(Dictionary: PFixedArray; Entry: LongInt; out Index: LongWord): Boolean;
var
  Details: LongInt;
begin
  Details := SmiValue(Dictionary.Items[Entry + kEntryDetails]);
  { a small number holds 30 bits of the index, and the details have the other two }
  Index := LongWord(SmiValue(Dictionary.Items[Entry])) or LongWord(Details shr kDetailsShift and 3) shl 30;
  Result := Details and kIndexIsUsed <> 0;
end;

function FindIndex(Dictionary: TTagged; Index: LongWord): LongInt;
var
  D: PFixedArray;
  Mask, I, Found: LongWord;
begin
  D := FixedArray(Dictionary);
  { an empty one without any places }
  if D.Length = kDictionaryHeader then
    Exit(-1);
  Mask := CapacityOf(D) - 1;
  I := MixIndex(Index) and Mask;
  while True do
  begin
    Result := kDictionaryHeader + LongInt(I) * kDictionaryEntrySize;
    { details of 0 mean that the place was never used }
    if D.Items[Result + kEntryDetails] = 0 then
      Exit(-1);
    if EntryIndex(D, Result, Found) and (Found = Index) then
      Exit;
    I := (I + 1) and Mask;
  end;
end;

{ how it is without what is above: the details of a number hold two of its bits and marks }
function IndexDetails(Index: LongWord; Details: LongInt): TTagged; inline;
begin
  Result := Smi(Details and 15 or LongInt(Index shr 30) shl kDetailsShift or kIndexIsUsed);
end;

procedure PutIndex(D: PFixedArray; Index: LongWord; Value: TTagged; Details: LongInt);
var
  Mask, I: LongWord;
  E: LongInt;
begin
  Mask := CapacityOf(D) - 1;
  I := MixIndex(Index) and Mask;
  { a place that was deleted is used again }
  while SmiValue(D.Items[kDictionaryHeader + I * kDictionaryEntrySize + kEntryDetails]) and kIndexIsUsed <> 0 do
    I := (I + 1) and Mask;
  E := kDictionaryHeader + I * kDictionaryEntrySize;
  { it was a deleted one, so there is one less of these }
  if D.Items[E + kEntryDetails] <> 0 then
    D.Items[1] := Smi(SmiValue(D.Items[1]) - 1);
  D.Items[E] := Smi(LongInt(Index and $3FFFFFFF));
  D.Items[E + kEntryValue] := Value;
  D.Items[E + kEntryDetails] := IndexDetails(Index, Details);
  D.Items[0] := Smi(SmiValue(D.Items[0]) + 1);
end;

procedure PutName(D: PFixedArray; Name, Value: TTagged; Details: LongInt);
var
  Mask, I: LongWord;
  E: LongInt;
begin
  Mask := CapacityOf(D) - 1;
  I := (PName(At(Name)).Hash shr kHashShift) and Mask;
  { the lowest bit is set in a pointer. 0 and the mark of a deleted one are small numbers }
  while D.Items[kDictionaryHeader + I * kDictionaryEntrySize] and 1 <> 0 do
    I := (I + 1) and Mask;
  E := kDictionaryHeader + I * kDictionaryEntrySize;
  if D.Items[E] <> 0 then
    D.Items[1] := Smi(SmiValue(D.Items[1]) - 1);
  D.Items[E] := Name;
  D.Items[E + kEntryValue] := Value;
  D.Items[E + kEntryDetails] := Smi(Details);
  D.Items[0] := Smi(SmiValue(D.Items[0]) + 1);
end;

{ True if there is no room for one more }
function IsFull(D: PFixedArray): Boolean; inline;
begin
  { keep a quarter free, or searching would take long. Deleted places count as used }
  Result := (SmiValue(D.Items[0]) + SmiValue(D.Items[1]) + 1) * 4 > CapacityOf(D) * 3;
end;

function AddName(Dictionary, Name, Value: TTagged; Details: LongInt): TTagged;
const
  { the order has to fit into the details, above the attributes }
  kMaximumOrder = 1 shl 25;
var
  D, Old: PFixedArray;
  Entries: PLongInt;
  I, Count, Order: LongInt;
begin
  D := FixedArray(Dictionary);
  Result := Dictionary;
  Order := SmiValue(D.Items[2]);
  { make a new one if it is full or if the numbers for the order have run out }
  if IsFull(D) or (Order >= kMaximumOrder) then
  begin
    Old := D;
    Result := NewDictionary(MapOf(Dictionary).InstanceType, (SmiValue(D.Items[0]) + 1) * 2);
    D := FixedArray(Result);
    { count the order from 0 again }
    if Order >= kMaximumOrder then
    begin
      Entries := SortedEntries(Dictionary, Count);
      for I := 0 to Count - 1 do
        PutName(D, Old.Items[Entries[I]], Old.Items[Entries[I] + kEntryValue],
          SmiValue(Old.Items[Entries[I] + kEntryDetails]) and 15 or I shl kDetailsShift);
      FreeMem(Entries);
      Order := Count;
    end
    else
    { otherwise it does not matter in which order they are moved }
    begin
      I := kDictionaryHeader;
      while I < Old.Length do
      begin
        if Old.Items[I] and 1 <> 0 then
          PutName(D, Old.Items[I], Old.Items[I + kEntryValue], SmiValue(Old.Items[I + kEntryDetails]));
        Inc(I, kDictionaryEntrySize);
      end;
    end;
    { the free place in the header goes along }
    D.Items[3] := Old.Items[3];
  end;
  { the place in the order is in the details, above the attributes }
  PutName(D, Name, Value, Details and 15 or Order shl kDetailsShift);
  D.Items[2] := Smi(Order + 1);
end;

function AddIndex(Dictionary: TTagged; Index: LongWord; Value: TTagged; Details: LongInt): TTagged;
var
  D, Old: PFixedArray;
  I: LongInt;
  Other: LongWord;
begin
  D := FixedArray(Dictionary);
  Result := Dictionary;
  if IsFull(D) then
  begin
    Old := D;
    Result := NewDictionary(TInstanceType.NUMBER_DICTIONARY, (SmiValue(D.Items[0]) + 1) * 2);
    { all numbers go to their new places. Those that were deleted are left behind }
    D := FixedArray(Result);
    I := kDictionaryHeader;
    while I < Old.Length do
    begin
      if EntryIndex(Old, I, Other) then
        PutIndex(D, Other, Old.Items[I + kEntryValue], SmiValue(Old.Items[I + kEntryDetails]));
      Inc(I, kDictionaryEntrySize);
    end;
  end;
  PutIndex(D, Index, Value, Details);
end;

procedure DeleteEntry(Dictionary: TTagged; Entry: LongInt);
var
  D: PFixedArray;
begin
  D := FixedArray(Dictionary);
  { a small number other than 0 is a place that was used }
  D.Items[Entry] := Smi(1);
  D.Items[Entry + kEntryValue] := 0;
  { for numbers the mark is in the details, and for names it is the key }
  if D.Map = Maps[TInstanceType.NUMBER_DICTIONARY] then
    D.Items[Entry + kEntryDetails] := Smi(kIndexWasDeleted)
  else
    D.Items[Entry + kEntryDetails] := 0;
  D.Items[0] := Smi(SmiValue(D.Items[0]) - 1);
  D.Items[1] := Smi(SmiValue(D.Items[1]) + 1);
end;

{ sorts by the index, or by the order in which names were added }
function SortedEntries(Dictionary: TTagged; out Count: LongInt): PLongInt;
var
  D: PFixedArray;
  Keys: PLongWord;
  IsNumbers: Boolean;
  I: LongInt;
  Index: LongWord;

  { the keys and the entries always move together }
  procedure Exchange(A, B: LongInt);
  var
    K: LongWord;
    E: LongInt;
  begin
    K := Keys[A];
    Keys[A] := Keys[B];
    Keys[B] := K;
    E := Result[A];
    Result[A] := Result[B];
    Result[B] := E;
  end;

  { a heap at first, so that nothing makes it slow }
  procedure Sink(Root, Last: LongInt);
  var
    Child: LongInt;
  begin
    while Root * 2 + 1 <= Last do
    begin
      { the larger child of the two }
      Child := Root * 2 + 1;
      if (Child < Last) and (Keys[Child] < Keys[Child + 1]) then
        Inc(Child);
      if Keys[Root] >= Keys[Child] then
        Exit;
      Exchange(Root, Child);
      Root := Child;
    end;
  end;

begin
  D := FixedArray(Dictionary);
  IsNumbers := D.Map = Maps[TInstanceType.NUMBER_DICTIONARY];
  Count := SmiValue(D.Items[0]);
  Result := GetMem((Count + 1) * SizeOf(LongInt));
  Keys := GetMem((Count + 1) * SizeOf(LongWord));
  Count := 0;
  I := kDictionaryHeader;
  { collect what is in use }
  while I < D.Length do
  begin
    if IsNumbers then
    begin
      if EntryIndex(D, I, Index) then
      begin
        Keys[Count] := Index;
        Result[Count] := I;
        Inc(Count);
      end;
    end
    else if D.Items[I] and 1 <> 0 then
    begin
      Keys[Count] := SmiValue(D.Items[I + kEntryDetails]) shr kDetailsShift;
      Result[Count] := I;
      Inc(Count);
    end;
    Inc(I, kDictionaryEntrySize);
  end;
  for I := Count div 2 - 1 downto 0 do
    Sink(I, Count - 1);
  { the largest goes to the end, and the rest becomes a heap again }
  for I := Count - 1 downto 1 do
  begin
    Exchange(0, I);
    Sink(0, I - 1);
  end;
  FreeMem(Keys);
end;

end.
