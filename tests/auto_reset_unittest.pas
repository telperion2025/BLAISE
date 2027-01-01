{ auto_reset_unittest - tests of base.auto_reset. Ported from
  base/auto_reset_unittest.cc, Chromium 150.0.7871.323. Copyright 2023 The
  Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see LICENSE. }
unit auto_reset_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses base.auto_reset, blaise.testing;

type
  TReset = TAutoReset<LongInt>;

{ the duty to put the old value back can be handed over }
procedure Move;
var Value: LongInt;

  procedure Inner(var Resetter1: TReset);
  var Resetter2: TReset;
  begin
    { the one that has the duty now does not care what was set in between }
    Value := 15;
    Resetter2.MoveFrom(Resetter1);
    EXPECT_EQ(15, Value);
  end;

  procedure Outer;
  var Resetter1: TReset;
  begin
    Resetter1.Set_(@Value, 20);
    EXPECT_EQ(20, Value);
    { Inner's own one has put the old value back at its end }
    Inner(Resetter1);
    EXPECT_EQ(10, Value);
    Value := 105;
  end;

begin
  Value := 10;
  Outer;
  { the first had nothing to do any more }
  EXPECT_EQ(105, Value);
end;

{ one that already has a duty takes another one }
procedure MoveAssign;
var Value1, Value2: LongInt;

  procedure Inner;
  var Resetter1, Resetter2: TReset;
  begin
    { when they end, both variables get their old values back }
    Resetter1.Set_(@Value1, 20);
    Resetter2.Set_(@Value2, 200);
    EXPECT_EQ(20, Value1);
    EXPECT_EQ(200, Value2);
    { gives Value2 its old value now }
    Resetter2.MoveFrom(Resetter1);
    EXPECT_EQ(20, Value1);
    EXPECT_EQ(100, Value2);
  end;

begin
  Value1 := 10;
  Value2 := 100;
  Inner;
  EXPECT_EQ(10, Value1);
  EXPECT_EQ(100, Value2);
end;

{ the same with two for one variable }
procedure MoveAssignSameVariable;
var Value: LongInt;

  procedure Inner;
  var Resetter1, Resetter2: TReset;
  begin
    Resetter1.Set_(@Value, 20);
    EXPECT_EQ(20, Value);
    Resetter2.Set_(@Value, 30);
    EXPECT_EQ(30, Value);
    { the second one ends, so the value of the first one is back }
    Resetter2.MoveFrom(Resetter1);
    EXPECT_EQ(20, Value);
  end;

begin
  Value := 10;
  Inner;
  EXPECT_EQ(10, Value);
end;

procedure RegisterTests;
begin
  TEST('AutoReset', 'Move', Move);
  TEST('AutoReset', 'MoveAssign', MoveAssign);
  TEST('AutoReset', 'MoveAssignSameVariable', MoveAssignSameVariable);
end;

end.
