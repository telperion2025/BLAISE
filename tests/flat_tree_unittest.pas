{ flat_tree_unittest - tests of base.containers.flat_tree. Ported from
  base/containers/flat_tree_unittest.cc, flat_set_unittest.cc and
  flat_map_unittest.cc, Chromium 150.0.7871.323. Copyright 2017 The Chromium
  Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  Of the three files' tests of the same thing only one is here. Not here at all
  are those of what C++ has and Pascal has not: moving, constructors, iterators,
  emplacing, hints, other comparisons and looking up by another type.
  SharedCopies is not the original's. }
unit flat_tree_unittest;

{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

procedure RegisterTests;

implementation

uses base.containers.flat_tree, base.strings.string_number_conversions, blaise.testing;

type
  { a set and two maps, kept as sorted arrays }
  TIntSet = TFlatSet<LongInt>;
  TIntMap = TFlatMap<LongInt, LongInt>;
  TStringMap = TFlatMap<string, string>;

function MakeSet(const Keys: array of LongInt): TIntSet;
begin
  Result.Assign(Keys);
end;

function Pair(Key, Value: LongInt): TIntMap.TEntry;
begin
  Result.Key := Key;
  Result.Value := Value;
end;

{ compares as text, with a space behind each key }
procedure Expect(const Wanted: string; const Got: TIntSet); overload;
var Key: LongInt; Text: string;
begin
  Text := '';
  for Key in Got do Text := Text + NumberToString(Key) + ' ';
  EXPECT_EQ(Wanted, Text);
end;

procedure Expect(const Wanted: string; const Got: TIntMap); overload;
var Entry: TIntMap.TEntry; Text: string;
begin
  Text := '';
  for Entry in Got do Text := Text + NumberToString(Entry.Key) + ':' + NumberToString(Entry.Value) + ' ';
  EXPECT_EQ(Wanted, Text);
end;

{ the constructors of the original }
procedure Assign;
{ out of order and twice, but in the set sorted and once }
var S, Copied: TIntSet; M: TIntMap;
begin
  EXPECT_TRUE(S.Empty);
  S.Assign([1, 2, 3, 4, 5, 6, 10, 8]);
  Expect('1 2 3 4 5 6 8 10 ', S);
  S.Assign([1, 2, 1, 1, 2, 2, 3, 3, 3, 4]);
  Expect('1 2 3 4 ', S);
  { a copy }
  Copied := S;
  Expect('1 2 3 4 ', Copied);
  { of several with the same key the first one stays }
  M.Assign([Pair(1, 1), Pair(1, 2), Pair(1, 3), Pair(2, 1), Pair(2, 2), Pair(2, 3), Pair(3, 1), Pair(3, 2)]);
  Expect('1:1 2:1 3:1 ', M);
end;

{ what is there is not replaced by Insert }
procedure Stability;
var M: TIntMap;
begin
  M.Assign([Pair(0, 0), Pair(1, 0), Pair(0, 1), Pair(2, 0), Pair(0, 2), Pair(1, 1)]);
  Expect('0:0 1:0 2:0 ', M);
  EXPECT_FALSE(M.Insert(0, 2));
  EXPECT_FALSE(M.Insert(1, 2));
  EXPECT_FALSE(M.Insert(2, 2));
  EXPECT_TRUE(M.Insert(3, 0));
  EXPECT_FALSE(M.Insert(3, 2));
  Expect('0:0 1:0 2:0 3:0 ', M);
end;

{ Reserve and ShrinkToFit }
procedure Capacity;
var S: TIntSet;
begin
  S := MakeSet([1, 2, 3]);
  EXPECT_TRUE(S.Size <= S.Capacity);
  S.Reserve(5);
  EXPECT_TRUE(S.Capacity >= 5);
  EXPECT_EQ(3, S.Size);
  S.ShrinkToFit;
  EXPECT_EQ(3, S.Capacity);
  Expect('1 2 3 ', S);
end;

{ and Clear and Empty }
procedure Size;
var S: TIntSet;
begin
  EXPECT_TRUE(S.Empty);
  EXPECT_EQ(0, S.Size);
  S.Insert(2);
  EXPECT_EQ(1, S.Size);
  S.Insert(1);
  EXPECT_EQ(2, S.Size);
  S.Insert(3);
  EXPECT_EQ(3, S.Size);
  S.EraseAt(0);
  EXPECT_EQ(2, S.Size);
  S.EraseAt(0);
  EXPECT_EQ(1, S.Size);
  EXPECT_FALSE(S.Empty);
  S.EraseAt(0);
  EXPECT_EQ(0, S.Size);
  S := MakeSet([1, 2, 3, 4, 5, 6, 7, 8]);
  S.Clear;
  Expect('', S);
  EXPECT_TRUE(S.Empty);
end;

{ True only if it is new }
procedure Insert;
var S: TIntSet;
begin
  EXPECT_TRUE(S.Insert(2));
  Expect('2 ', S);
  EXPECT_TRUE(S.Insert(1));
  Expect('1 2 ', S);
  EXPECT_TRUE(S.Insert(3));
  Expect('1 2 3 ', S);
  EXPECT_FALSE(S.Insert(2));
  Expect('1 2 3 ', S);
end;

{ many at once }
procedure InsertRange;

  { a map, what is added to it, and what it must hold then }
  procedure Try_(const Before, Range: array of TIntMap.TEntry; const Wanted: string);
  var M: TIntMap;
  begin
    M.Assign(Before);
    M.InsertRange(Range);
    Expect(Wanted, M);
  end;

const
  Four = '1:1 2:1 3:1 4:1 ';
begin
  { into an empty one, out of order }
  Try_([], [Pair(3, 1), Pair(1, 1), Pair(4, 1), Pair(2, 1)], Four);
  { nothing is added }
  Try_([Pair(1, 1), Pair(2, 1), Pair(3, 1), Pair(4, 1)], [], Four);
  Try_([Pair(1, 1), Pair(2, 1), Pair(3, 1), Pair(4, 1)], [Pair(1, 1)], Four);
  Try_([Pair(1, 1), Pair(2, 1), Pair(3, 1), Pair(4, 1)], [Pair(5, 1)], Four + '5:1 ');
  { all are there already, so their old values stay }
  Try_([Pair(1, 1), Pair(2, 1), Pair(3, 1), Pair(4, 1)], [Pair(3, 2), Pair(1, 2), Pair(4, 2), Pair(2, 2)], Four);
  { some are there and some are not, and those twice }
  Try_([Pair(1, 1), Pair(2, 1), Pair(3, 1), Pair(4, 1)],
    [Pair(3, 2), Pair(1, 2), Pair(4, 2), Pair(2, 2), Pair(7, 2), Pair(6, 2), Pair(8, 2), Pair(5, 2), Pair(5, 3),
    Pair(6, 3), Pair(7, 3), Pair(8, 3)], Four + '5:2 6:2 7:2 8:2 ');
end;

{ the array can be taken out, and given back }
procedure ExtractAndReplace;
var S: TIntSet; Body: TIntSet.TItems;
begin
  S.Insert(3);
  S.Insert(1);
  S.Insert(2);
  S.Insert(4);
  Body := S.Extract;
  EXPECT_TRUE(S.Empty);
  EXPECT_EQ(4, Length(Body));
  EXPECT_EQ(1, Body[0]);
  EXPECT_EQ(4, Body[3]);
  { it must be sorted, which is checked }
  S.Replace(Body);
  Expect('1 2 3 4 ', S);
end;

{ a wrong array ends the program }
procedure ReplaceDCHECKs;
var S: TIntSet;

  procedure Unsorted;
  var Body: TIntSet.TItems;
  begin
    { not in order }
    SetLength(Body, 2);
    Body[0] := 2;
    Body[1] := 1;
    S.Replace(Body);
  end;

  procedure Repeated;
  var Body: TIntSet.TItems;
  begin
    { the same key twice }
    SetLength(Body, 3);
    Body[0] := 1;
    Body[1] := 2;
    Body[2] := 2;
    S.Replace(Body);
  end;

begin
  EXPECT_CHECK_DEATH(Unsorted);
  EXPECT_CHECK_DEATH(Repeated);
end;

{ by the place in the array }
procedure ErasePosition;
var S: TIntSet;
begin
  S := MakeSet([1, 2, 3, 4, 5, 6, 7, 8]);
  S.EraseAt(3);
  Expect('1 2 3 5 6 7 8 ', S);
  S.EraseAt(0);
  Expect('2 3 5 6 7 8 ', S);
  S.EraseAt(5);
  Expect('2 3 5 6 7 ', S);
  S.EraseAt(1);
  Expect('2 5 6 7 ', S);
  S.EraseAt(2);
  Expect('2 5 7 ', S);
  S.EraseAt(2);
  Expect('2 5 ', S);
  S.EraseAt(0);
  Expect('5 ', S);
  S.EraseAt(0);
  Expect('', S);
end;

{ from the first place up to, but not including, the second }
procedure EraseRange;
var S: TIntSet;
begin
  S := MakeSet([1, 2, 3, 4, 5, 6, 7, 8]);
  { no place at all }
  S.EraseRange(5, 5);
  Expect('1 2 3 4 5 6 7 8 ', S);
  S.EraseRange(3, 4);
  Expect('1 2 3 5 6 7 8 ', S);
  S.EraseRange(2, 5);
  Expect('1 2 7 8 ', S);
  S.EraseRange(0, 2);
  Expect('7 8 ', S);
  S.EraseRange(0, S.Size);
  Expect('', S);
end;

{ by the key; False if it is not there }
procedure EraseKey;
var S: TIntSet;
begin
  S := MakeSet([1, 2, 3, 4, 5, 6, 7, 8]);
  EXPECT_FALSE(S.Erase(9));
  Expect('1 2 3 4 5 6 7 8 ', S);
  EXPECT_TRUE(S.Erase(4));
  Expect('1 2 3 5 6 7 8 ', S);
  EXPECT_TRUE(S.Erase(1));
  Expect('2 3 5 6 7 8 ', S);
  EXPECT_TRUE(S.Erase(8));
  Expect('2 3 5 6 7 ', S);
  EXPECT_TRUE(S.Erase(3));
  EXPECT_TRUE(S.Erase(6));
  EXPECT_TRUE(S.Erase(7));
  EXPECT_TRUE(S.Erase(2));
  Expect('5 ', S);
  EXPECT_TRUE(S.Erase(5));
  Expect('', S);
end;

{ a place that does not exist ends the program }
procedure EraseEndDeath;
var S: TIntSet;

  procedure Beyond;
  begin
    S.EraseAt(S.Size);
  end;

  { Find gives -1 here }
  procedure NotFound;
  begin
    S.EraseAt(S.Find(5));
  end;

begin
  EXPECT_CHECK_DEATH(Beyond);
  S := MakeSet([1, 2, 3, 4]);
  EXPECT_CHECK_DEATH(NotFound);
end;

{ and Contains }
procedure Find;
var S: TIntSet; I: LongInt;
begin
  S := MakeSet([5, 6, 7, 8, 9, 10, 11, 12]);
  for I := 5 to 12 do
  begin
    EXPECT_EQ(I - 5, S.Find(I));
    EXPECT_TRUE(S.Contains(I));
  end;
  EXPECT_EQ(-1, S.Find(4));
  EXPECT_FALSE(S.Contains(4));
  EXPECT_FALSE(S.Contains(13));
end;

{ LowerBound, UpperBound and EqualRange }
procedure Bounds;
var S: TIntSet; I: LongInt;
begin
  { only every second number is there, so that there are gaps }
  S := MakeSet([5, 7, 9, 11, 13, 15, 17, 19]);
  EXPECT_EQ(0, S.LowerBound(4));
  EXPECT_EQ(0, S.UpperBound(4));
  for I := 0 to 7 do
  begin
    { for a key that is there: its place, and the one behind it }
    EXPECT_EQ(I, S.LowerBound(5 + 2 * I));
    EXPECT_EQ(I + 1, S.UpperBound(5 + 2 * I));
    { for one between two: the place where it would go }
    EXPECT_EQ(I + 1, S.LowerBound(6 + 2 * I));
    EXPECT_EQ(I + 1, S.UpperBound(6 + 2 * I));
  end;
end;

{ the two exchange what they hold }
procedure Swap;
var X, Y: TIntSet;
begin
  X := MakeSet([1, 2, 3]);
  Y := MakeSet([4]);
  X.Swap(Y);
  Expect('4 ', X);
  Expect('1 2 3 ', Y);
  Y.Swap(X);
  Expect('1 2 3 ', X);
  Expect('4 ', Y);
end;

{ like words: the first difference decides, and a shorter one comes first }
procedure Comparison;
var Biggest, Smallest, Middle: TIntSet;
begin
  Biggest := MakeSet([3]);
  Smallest := MakeSet([1]);
  Middle := MakeSet([1, 2]);
  EXPECT_TRUE(Biggest.SameAs(Biggest));
  EXPECT_FALSE(Biggest.SameAs(Smallest));
  EXPECT_TRUE(Smallest.LessThan(Middle));
  EXPECT_FALSE(Middle.LessThan(Smallest));
  EXPECT_FALSE(Middle.LessThan(Middle));
  EXPECT_TRUE(Middle.LessThan(Biggest));
  EXPECT_FALSE(Biggest.LessThan(Middle));
  EXPECT_FALSE(Biggest.LessThan(Biggest));
end;

function IsEven(const Key: LongInt): Boolean;
begin
  Result := not Odd(Key);
end;

function IsOdd(const Key: LongInt): Boolean;
begin
  Result := Odd(Key);
end;

{ all that fulfil a condition; the number of them comes back }
procedure EraseIf;
var S: TIntSet;
begin
  EXPECT_EQ(0, S.EraseIf(IsOdd));
  Expect('', S);
  S := MakeSet([1, 2, 3]);
  EXPECT_EQ(1, S.EraseIf(IsEven));
  Expect('1 3 ', S);
  S := MakeSet([1, 2, 3, 4]);
  EXPECT_EQ(2, S.EraseIf(IsOdd));
  Expect('2 4 ', S);
end;

{ ---------------------------------------------------------- of maps --- }

{ a changed copy leaves the original alone }
procedure CopySwap;
var Original, Copied: TIntMap;
begin
  Original.Insert(1, 1);
  Original.Insert(2, 2);
  Copied := Original;
  Copied.EraseAt(0);
  Copied.Insert(10, 10);
  Expect('2:2 10:10 ', Copied);
  Expect('1:1 2:2 ', Original);
  Original.Swap(Copied);
  Expect('2:2 10:10 ', Original);
  Expect('1:1 2:2 ', Copied);
end;

{ the tests of operator[] }
procedure Subscript;
{ Ref makes an entry if there is none }
var M: TFlatMap<string, LongInt>;
begin
  EXPECT_EQ(0, M.Ref('a')^);
  EXPECT_EQ(1, M.Size);
  M.Ref('a')^ := 22;
  EXPECT_EQ(22, M.Ref('a')^);
  M.Ref('a')^ := 44;
  EXPECT_EQ(44, M.Ref('a')^);
  EXPECT_EQ(1, M.Size);
end;

{ At does not make one }
procedure AtFunction;
var M: TFlatMap<LongInt, string>;

  procedure NotThere;
  begin
    M.At(-1)^ := 'z';
  end;

begin
  M.Insert(1, 'a');
  M.Insert(2, 'b');
  EXPECT_EQ('a', M.At(1)^);
  EXPECT_EQ('b', M.At(2)^);
  M.At(1)^ := 'x';
  EXPECT_EQ('x', M.At(1)^);
  { nil instead of the end of the program }
  EXPECT_TRUE(M.FindValue(-1) = nil);
  EXPECT_CHECK_DEATH(NotThere);
end;

{ True only if it was new, but it is written in any case }
procedure InsertOrAssign;
const Order: array[0..9] of LongInt = (3, 1, 5, 6, 8, 7, 0, 9, 4, 2);
var M: TIntMap; I: LongInt;
begin
  EXPECT_TRUE(M.InsertOrAssign(1, 22));
  Expect('1:22 ', M);
  EXPECT_FALSE(M.InsertOrAssign(1, 44));
  Expect('1:44 ', M);
  M.Clear;
  { out of order, and in order afterwards }
  for I in Order do M.InsertOrAssign(I, I);
  Expect('0:0 1:1 2:2 3:3 4:4 5:5 6:6 7:7 8:8 9:9 ', M);
end;

{ Copies share one array until one of them is changed, in whatever way. With
  strings, so that a wrong count of them would show }
procedure SharedCopies;
{ the text of the original must be the same after each change of the copy }
var Original, Copied: TStringMap; I: LongInt; Text: string; Entry: TStringMap.TEntry;

  procedure CheckOriginal;
  begin
    Text := '';
    for Entry in Original do Text := Text + Entry.Key + Entry.Value;
    EXPECT_EQ('k0v0k1v1k2v2k3v3', Text);
  end;

begin
  for I := 0 to 3 do Original.Insert('k' + NumberToString(I), 'v' + NumberToString(I));
  Copied := Original;
  { one value is changed }
  Copied.At('k1')^ := 'other';
  EXPECT_EQ('other', Copied.At('k1')^);
  CheckOriginal;
  Copied := Original;
  { one is taken out }
  Copied.Erase('k0');
  EXPECT_EQ(3, Copied.Size);
  CheckOriginal;
  Copied := Original;
  { the array has another size }
  Copied.ShrinkToFit;
  Copied.Insert('a', 'b');
  EXPECT_EQ('b', Copied.Items[0].Value);
  CheckOriginal;
  Copied := Original;
  { several are taken out }
  Copied.EraseRange(1, 3);
  EXPECT_EQ(2, Copied.Size);
  CheckOriginal;
  { a key that is moved by its own insertion }
  Copied := Original;
  for I := 0 to 20 do Copied.Insert(Copied.Items[0].Key + 'x', Copied.Items[Copied.Size - 1].Value);
  EXPECT_EQ('v3', Copied.At('k0x')^);
  CheckOriginal;
end;

procedure RegisterTests;
begin
  TEST('FlatTree', 'Assign', Assign);
  TEST('FlatTree', 'Stability', Stability);
  TEST('FlatTree', 'Capacity', Capacity);
  TEST('FlatTree', 'Size', Size);
  TEST('FlatTree', 'Insert', Insert);
  TEST('FlatTree', 'InsertRange', InsertRange);
  TEST('FlatTree', 'ExtractAndReplace', ExtractAndReplace);
  TEST('FlatTree', 'ReplaceDCHECKs', ReplaceDCHECKs);
  TEST('FlatTree', 'ErasePosition', ErasePosition);
  TEST('FlatTree', 'EraseRange', EraseRange);
  TEST('FlatTree', 'EraseKey', EraseKey);
  TEST('FlatTree', 'EraseEndDeath', EraseEndDeath);
  TEST('FlatTree', 'Find', Find);
  TEST('FlatTree', 'Bounds', Bounds);
  TEST('FlatTree', 'Swap', Swap);
  TEST('FlatTree', 'Comparison', Comparison);
  TEST('FlatTree', 'EraseIf', EraseIf);
  TEST('FlatMap', 'CopySwap', CopySwap);
  TEST('FlatMap', 'Subscript', Subscript);
  TEST('FlatMap', 'AtFunction', AtFunction);
  TEST('FlatMap', 'InsertOrAssign', InsertOrAssign);
  TEST('FlatMap', 'SharedCopies', SharedCopies);
end;

end.
