{ element_rule_collector_unittest - does sorting the rules that match an element by the two keys that are kept
  for them give the same order as comparing the five values themselves? The present way of comparing is kept here
  as the measure. Written for this port. Copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit element_rule_collector_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, base.rand_util, blink.element_rule_collector, blink.selector_checker;

{ The present way of comparing two rules, kept here as the measure: first the layer, then how specific the selector
  is, then how near the root of its @scope the rule is, where what is nearer comes later, then the sheet, and at
  last the position in it. }
function Precedes(const A, B: TRuleOrder): Boolean;
begin
  if A.LayerOrder <> B.LayerOrder then Exit(A.LayerOrder < B.LayerOrder);
  if A.Specificity <> B.Specificity then Exit(A.Specificity < B.Specificity);
  if A.Proximity <> B.Proximity then Exit(A.Proximity > B.Proximity);
  if A.SheetIndex <> B.SheetIndex then Exit(A.SheetIndex < B.SheetIndex);
  Result := A.Position < B.Position;
end;

{ Stably sorts the list itself by the present way. }
procedure SortInPlace(var Orders: array of TRuleOrder);
var
  I, J: SizeInt;
  Order: TRuleOrder;
begin
  for I := 1 to High(Orders) do
  begin
    Order := Orders[I];
    J := I;
    while (J > 0) and Precedes(Order, Orders[J - 1]) do
    begin
      Orders[J] := Orders[J - 1];
      Dec(J);
    end;
    Orders[J] := Order;
  end;
end;

procedure ReverseInPlace(var Orders: array of TRuleOrder);
var
  I, J: SizeInt;
  Swap: TRuleOrder;
begin
  I := 0;
  J := High(Orders);
  while I < J do
  begin
    Swap := Orders[I];
    Orders[I] := Orders[J];
    Orders[J] := Swap;
    Inc(I);
    Dec(J);
  end;
end;

{ The order that the present way gives, as the places the rules had in the list: a stable insertion sort over the
  places, which is easy to see through. }
procedure ReferenceOrder(const Orders: array of TRuleOrder; var Places: array of SizeInt);
var
  I, J: SizeInt;
  Place: SizeInt;
  Order: TRuleOrder;
begin
  for I := 0 to High(Orders) do Places[I] := I;
  for I := 1 to High(Orders) do
  begin
    Order := Orders[Places[I]];
    Place := Places[I];
    J := I;
    while (J > 0) and Precedes(Order, Orders[Places[J - 1]]) do
    begin
      Places[J] := Places[J - 1];
      Dec(J);
    end;
    Places[J] := Place;
  end;
end;

{ The order that the unit gives, the same way the collector does it: every rule is packed as it is added, each key
  is compared with the one before it, and then the keys are sorted when all of them fit and they are not in order
  already, or the values themselves are sorted when one does not fit. }
procedure UnitOrder(const Orders: array of TRuleOrder; var Places: array of SizeInt);
var
  I, Count: SizeInt;
  AllFit, InOrder: Boolean;
  Key1, Key2, LastKey1, LastKey2: QWord;
  Keys: array of TRuleKey;
  Entries: array of TRuleOrderEntry;
begin
  Count := Length(Orders);
  SetLength(Keys, Count);
  SetLength(Entries, Count);
  AllFit := True;
  InOrder := True;
  LastKey1 := 0;
  LastKey2 := 0;
  for I := 0 to Count - 1 do
  begin
    Entries[I].Order := Orders[I];
    Entries[I].Index := I;
    Keys[I].Index := I;
    Key2 := SheetPartOf(Orders[I].SheetIndex) or QWord(Orders[I].Position);
    if RuleKeysFit(Orders[I].Specificity, Orders[I].Proximity) then
    begin
      Key1 := LayerPartOf(Orders[I].LayerOrder) or
        SpecPartOf(Orders[I].Specificity, TurnedProximity(Orders[I].Proximity));
      if AllFit and (I > 0) then
        if (Key1 < LastKey1) or ((Key1 = LastKey1) and (Key2 < LastKey2)) then InOrder := False;
    end
    else
    begin
      Key1 := LayerPartOf(Orders[I].LayerOrder);
      AllFit := False;
    end;
    Keys[I].Key1 := Key1;
    Keys[I].Key2 := Key2;
    LastKey1 := Key1;
    LastKey2 := Key2;
  end;
  if AllFit and InOrder then
    for I := 0 to Count - 1 do Places[I] := I
  else if AllFit then
  begin
    if Count <= 8 then SortSmallRuleKeys(Keys) else SortRuleKeys(Keys);
    for I := 0 to Count - 1 do Places[I] := Keys[I].Index;
  end
  else
  begin
    SortRuleOrderEntries(Entries);
    for I := 0 to Count - 1 do Places[I] := Entries[I].Index;
  end;
end;

{ Do the two ways give the same order? }
procedure CheckList(const Orders: array of TRuleOrder; const What: string);
var
  Expected, Got: array of SizeInt;
  I, Count, Wrong: SizeInt;
begin
  Count := Length(Orders);
  SetLength(Expected, Count);
  SetLength(Got, Count);
  ReferenceOrder(Orders, Expected);
  UnitOrder(Orders, Got);
  Wrong := 0;
  for I := 0 to Count - 1 do
    if Expected[I] <> Got[I] then Inc(Wrong);
  EXPECT_EQ(0, Wrong, What);
end;

{ One value out of a pool, so that many rules have the same fields. }
function Pick(var Gen: TInsecureRandomGenerator; const Pool: array of LongWord): LongWord;
begin
  Result := Pool[Gen.RandUint32 mod LongWord(Length(Pool))];
end;

{ The five values of one rule. Kind 0 takes them from small pools, so that many are equal; kind 1 from pools with
  the limits of the fields, some of which do not fit into the two keys; kind 2 from the whole of the types, and
  then most rules do not fit. }
function RandomOrder(var Gen: TInsecureRandomGenerator; Kind: LongInt): TRuleOrder;
begin
  Result := Default(TRuleOrder);
  case Kind of
    0:
      begin
        Result.LayerOrder := Word(Pick(Gen, [0, 1, 2, 3]));
        Result.Specificity := Pick(Gen, [0, 1, $100, $101, $10000, $10001]);
        Result.Proximity := Pick(Gen, [0, 1, 2, 3, 5]);
        Result.SheetIndex := LongInt(Pick(Gen, [0, 1, 2, 3, 5]));
        Result.Position := Pick(Gen, [0, 1, 2, 3, 7, 100]);
      end;
    1:
      begin
        Result.LayerOrder := Word(Pick(Gen, [0, 1, $FFFF]));
        Result.Specificity := Pick(Gen, [0, $FFFFFF, $1000000]);
        Result.Proximity := Pick(Gen, [0, 1, $FFFFFE, $FFFFFF, $FFFFFFFF]);
        Result.SheetIndex := LongInt(Pick(Gen, [0, 1, $7FFFFFFF, $80000000, $FFFFFFFF]));
        Result.Position := Pick(Gen, [0, 1, $FFFFFFFF]);
      end;
    2:
      begin
        Result.LayerOrder := Word(Gen.RandUint32);
        Result.Specificity := Gen.RandUint32;
        Result.Proximity := Gen.RandUint32;
        Result.SheetIndex := LongInt(Gen.RandUint32);
        Result.Position := Gen.RandUint32;
      end;
  end;
end;

{ Each field at the limit of what fits into the two keys, and just over it. The layer, the sheet and the position
  must come back whole from the keys, whatever the answer is. }
procedure ElementRuleCollectorTest_PackingLimits;
var
  Order: TRuleOrder;
  Key1, Key2: QWord;

  function Fits(LayerOrder: Word; Specificity, Proximity: LongWord; SheetIndex: LongInt; Position: LongWord): Boolean;
  begin
    Order.LayerOrder := LayerOrder;
    Order.Specificity := Specificity;
    Order.Proximity := Proximity;
    Order.SheetIndex := SheetIndex;
    Order.Position := Position;
    Result := RuleKeysFit(Order.Specificity, Order.Proximity);
    Key2 := SheetPartOf(Order.SheetIndex) or QWord(Order.Position);
    if Result then
      Key1 := LayerPartOf(Order.LayerOrder) or
        SpecPartOf(Order.Specificity, TurnedProximity(Order.Proximity))
    else
      Key1 := LayerPartOf(Order.LayerOrder);
    { the layer, the sheet and the position are in the keys whatever the answer was }
    if (Word(Key1 >> 48) <> Order.LayerOrder) or
      (LongInt(LongWord(Key2 >> 32) xor LongWord($80000000)) <> Order.SheetIndex) or
      (LongWord(Key2) <> Order.Position) then
      Result := False;
  end;

begin
  EXPECT_TRUE(Fits(0, 0, 0, 0, 0));
  EXPECT_TRUE(Fits(High(Word), kMaxPackedSpecificity, kMaxPackedProximity, High(LongInt), High(LongWord)));
  { what stands in no @scope fits, with the highest proximity of all }
  EXPECT_TRUE(Fits(0, 0, kNoProximity, 0, 0));
  EXPECT_TRUE(Fits(High(Word), kMaxPackedSpecificity, kNoProximity, Low(LongInt), High(LongWord)));
  { the sheet takes its whole type, with either sign }
  EXPECT_TRUE(Fits(0, 0, 0, Low(LongInt), 0));
  EXPECT_TRUE(Fits(0, 0, 0, High(LongInt), High(LongWord)));
  { one over the limit does not fit, and neither does what lies between the limit and kNoProximity }
  EXPECT_FALSE(Fits(0, kMaxPackedSpecificity + 1, 0, 0, 0));
  EXPECT_FALSE(Fits(0, High(LongWord), 0, 0, 0));
  EXPECT_FALSE(Fits(0, 0, kMaxPackedProximity + 1, 0, 0));
  EXPECT_FALSE(Fits(0, 0, kNoProximity - 1, 0, 0));
end;

{ A list in which all rules are equal must keep its order, which only a stable sort does, on both ways. }
procedure ElementRuleCollectorTest_AllEqual;
const
  kSizes: array[0..8] of LongInt = (0, 1, 2, 7, 8, 9, 64, 65, 600);
var
  Gen: TInsecureRandomGenerator;
  Orders: array of TRuleOrder;
  One: TRuleOrder;
  S, I, Count: LongInt;
begin
  Gen.ReseedForTesting($85EBCA6B);
  for S := 0 to High(kSizes) do
  begin
    Count := kSizes[S];
    SetLength(Orders, Count);
    One := RandomOrder(Gen, 0);
    for I := 0 to Count - 1 do Orders[I] := One;
    CheckList(Orders, 'all equal and fitting, ' + IntToStr(Count));
    { the same, with a value that does not fit, so that the way that is fallen back to is taken }
    One.Specificity := kMaxPackedSpecificity + 1;
    for I := 0 to Count - 1 do Orders[I] := One;
    CheckList(Orders, 'all equal and not fitting, ' + IntToStr(Count));
  end;
end;

{ 2000 lists of 0 to 600 rules: many equal fields, values at the limits, lists that are in order already, lists in
  the opposite order, and lists that need the way that is fallen back to. }
procedure ElementRuleCollectorTest_RandomLists;
var
  Gen: TInsecureRandomGenerator;
  Orders: array of TRuleOrder;
  Round, I, Count, Kind, Base: LongInt;
  One: TRuleOrder;
begin
  Gen.ReseedForTesting($9E3779B9);
  for Round := 0 to 1999 do
  begin
    Count := LongInt(Gen.RandUint32 mod 601);
    SetLength(Orders, Count);
    Kind := LongInt(Gen.RandUint32 mod 6);
    case Kind of
      0, 1, 2:
        for I := 0 to Count - 1 do Orders[I] := RandomOrder(Gen, Kind);
      3, 4:
        begin
          { in order already, or in the opposite order }
          Base := LongInt(Gen.RandUint32 mod 3);
          for I := 0 to Count - 1 do Orders[I] := RandomOrder(Gen, Base);
          SortInPlace(Orders);
          if Kind = 4 then ReverseInPlace(Orders);
        end;
      5:
        begin
          { all equal, which only a stable sort leaves alone }
          One := RandomOrder(Gen, LongInt(Gen.RandUint32 mod 3));
          for I := 0 to Count - 1 do Orders[I] := One;
        end;
    end;
    CheckList(Orders, 'round ' + IntToStr(Round) + ': ' + IntToStr(Count) + ' rules, kind ' + IntToStr(Kind));
  end;
end;

procedure RegisterTests;
begin
  TEST('ElementRuleCollectorTest', 'PackingLimits', ElementRuleCollectorTest_PackingLimits);
  TEST('ElementRuleCollectorTest', 'AllEqual', ElementRuleCollectorTest_AllEqual);
  TEST('ElementRuleCollectorTest', 'RandomLists', ElementRuleCollectorTest_RandomLists);
end;

end.
