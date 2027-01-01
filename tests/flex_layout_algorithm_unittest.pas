{ flex_layout_algorithm_unittest - after Chromium 150's
  third_party/blink/renderer/core/layout/flex/flex_layout_algorithm_test.cc and geometry/layout_unit_diffuser_test.cc.
  Copyright 2018 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The original reads the rectangles that developer tools get; here the boxes themselves are compared, as one text. Left
  out are the tests of lines between items, of columns, of scrollbars and of SVG. Those under "FlexLayoutTest" are ours.
  Whole pages are compared with Chromium by tools/layout.py. }
unit flex_layout_algorithm_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blink.layout_unit, blink.layout_unit_diffuser, blink.layout_result, blink.block_node,
  layout_test_page;

{ the box with the id flexbox: its size, and place and size of what is in it }
function Flexbox: string;

  { looks through all boxes in the box }
  function Find(Fragment: TPhysicalFragment): TPhysicalFragment;
  var
    I: SizeInt;
  begin
    if Fragment.LayoutObject = BoxOf('flexbox') then
      Exit(Fragment);
    Result := nil;
    for I := 0 to High(Fragment.Children) do
    begin
      Result := Find(Fragment.Children[I].Fragment);
      if Result <> nil then
        Exit;
    end;
  end;

var
  Fragment: TPhysicalFragment;
  I: SizeInt;
begin
  Fragment := Find(LayoutPage(LayoutView).Box);
  Result := Fragment.Size.Width.ToInt.ToString + 'x' + Fragment.Size.Height.ToInt.ToString + ':';
  for I := 0 to High(Fragment.Children) do
    Result := Result + ' ' + Fragment.Children[I].Offset.Left.ToInt.ToString + ',' +
      Fragment.Children[I].Offset.Top.ToInt.ToString + ' ' + Fragment.Children[I].Fragment.Size.Width.ToInt.ToString +
      'x' + Fragment.Children[I].Fragment.Size.Height.ToInt.ToString;
end;

{ items in a row that share the width. The one without a height is as high as the other }
procedure DevtoolsBasic;
begin
  LoadPage('<div style="display:flex; width: 100px;" id=flexbox> <div style="flex-grow: 1; height: 50px;"></div> ' +
    '<div style="flex-grow: 1"></div> </div>');
  EXPECT_EQ('100x50: 0,0 50x50 50,0 50x50', Flexbox);
end;

{ the second one goes to a new line }
procedure DevtoolsWrap;
begin
  LoadPage('<div style="display:flex; width: 100px; flex-wrap: wrap;" id=flexbox> ' +
    '<div style="min-width: 100px; height: 50px;"></div> <div style="flex: 1 0 20px; height: 90px;"></div> </div>');
  EXPECT_EQ('100x140: 0,0 100x50 0,50 100x90', Flexbox);
end;

{ where they are includes the border, the padding and the margin of the item }
procedure DevtoolsCoordinates;
begin
  LoadPage('<div style="display:flex; width: 100px; flex-wrap: wrap; border-top: 2px solid; padding-top: 3px; ' +
    'border-left: 3px solid; padding-left: 5px; margin-left: 19px;" id=flexbox> ' +
    '<div style="margin-left: 5px; min-width: 95px; height: 50px;"></div> ' +
    '<div style="flex: 1 0 20px; height: 90px;"></div> </div>');
  EXPECT_EQ('108x145: 13,5 95x50 8,55 100x90', Flexbox);
end;

{ an item that is too wide sticks out }
procedure DevtoolsOverflow;
begin
  LoadPage('<div style="display:flex; width: 100px; border-left: 1px solid; border-right: 3px solid;" id=flexbox> ' +
    '<div style="min-width: 150px; height: 75px;"></div> </div>');
  EXPECT_EQ('104x75: 1,0 150x75', Flexbox);
end;

{ a picture without a source once made the browser crash }
procedure DevtoolsOneImageItemCrash;
begin
  LoadPage('<div style="display: flex;" id=flexbox><img></div>');
  EXPECT_EQ('784x0: 0,0 0x0', Flexbox);
end;

{ in columns, with a height in percent within an item }
procedure DevtoolsColumnWrap;
begin
  LoadPage('<div style="display: flex; flex-flow: column wrap; width: 300px; height: 100px;" id=flexbox> ' +
    '<div style="height: 200px"> <div style="height: 90%"></div> </div> </div>');
  EXPECT_EQ('300x100: 0,0 300x100', Flexbox);
end;

{ the same with text from top to bottom }
procedure DevtoolsColumnWrapOrtho;
begin
  LoadPage('<div style="display: flex; flex-flow: column wrap; width: 300px; height: 100px;" id=flexbox> ' +
    '<div style="height: 200px; writing-mode: vertical-lr;"> <div style="width: 90%"></div> </div> </div>');
  EXPECT_EQ('300x100: 0,0 300x100', Flexbox);
end;

{ what an item cannot shrink by goes to the others }
procedure Shrink;
begin
  LoadPage('<div style="display: flex; width: 100px" id=flexbox> <div style="flex: 0 1 100px"></div> ' +
    '<div style="flex: 0 1 100px; min-width: 80px"></div> <div style="flex: 0 0 10px"></div> </div>');
  EXPECT_EQ('100x0: 0,0 10x0 10,0 80x0 90,0 10x0', Flexbox);
end;

{ a container that runs backwards lists its boxes from left to right }
procedure Order;
begin
  { the numbers in order decide first, and then the row runs from right to left }
  LoadPage('<div style="display: flex; width: 100px; height: 10px; flex-direction: row-reverse" id=flexbox> ' +
    '<div style="width: 10px; order: 1"></div> <div style="width: 20px"></div> <div style="width: 30px"></div> </div>');
  EXPECT_EQ('100x10: 40,0 10x10 50,0 30x10 80,0 20x10', Flexbox);
end;

{ space between them, and each at another height }
procedure Alignment;
begin
  LoadPage('<div style="display: flex; width: 100px; height: 40px; justify-content: space-between; ' +
    'align-items: center" id=flexbox> <div style="width: 10px; height: 10px"></div> ' +
    '<div style="width: 10px; height: 20px; align-self: flex-end"></div> ' +
    '<div style="width: 10px; height: 20px; margin-top: auto"></div> <div style="width: 10px; align-self: stretch">' +
    '</div> </div>');
  EXPECT_EQ('100x40: 0,15 10x10 30,20 10x20 60,20 10x20 90,0 10x40', Flexbox);
end;

{ lines from bottom to top, with space around each }
procedure AlignContent;
begin
  LoadPage('<div style="display: flex; flex-wrap: wrap-reverse; width: 20px; height: 100px; ' +
    'align-content: space-around" id=flexbox> <div style="width: 20px; height: 10px"></div> ' +
    '<div style="width: 20px; height: 30px"></div> </div>');
  EXPECT_EQ('20x100: 0,15 20x30 0,75 20x10', Flexbox);
end;

{ the space between two lines and between two items }
procedure Gaps;
begin
  LoadPage('<div style="display: flex; flex-wrap: wrap; width: 100px; gap: 5px 20px" id=flexbox> ' +
    '<div style="flex: 1 0 30px; height: 10px"></div> <div style="flex: 1 0 30px; height: 10px"></div> ' +
    '<div style="flex: 1 0 30px; height: 10px"></div> </div>');
  EXPECT_EQ('100x25: 0,0 40x10 60,0 40x10 0,15 100x10', Flexbox);
end;

{ the third item would still fit on the first line }
procedure Balance;
const
  kItems = ' <div style="width: 30px; height: 10px"></div>';
begin
  { three on the first line and one on the second }
  LoadPage('<div style="display: flex; flex-wrap: wrap; width: 100px" id=flexbox>' + kItems + kItems + kItems +
    kItems + ' </div>');
  EXPECT_EQ('100x20: 0,0 30x10 30,0 30x10 60,0 30x10 0,10 30x10', Flexbox);
  { two and two }
  LoadPage('<div style="display: flex; flex-wrap: balance; width: 100px" id=flexbox>' + kItems + kItems + kItems +
    kItems + ' </div>');
  EXPECT_EQ('100x20: 0,0 30x10 30,0 30x10 0,10 30x10 30,10 30x10', Flexbox);
end;

{ which of the places get one of the units that are left over }
procedure Diffuser;

  function Places(Units, Count: LongInt): string;
  var
    Diffuser: TLayoutUnitDiffuser;
    I: LongInt;
  begin
    Result := '';
    Diffuser := TLayoutUnitDiffuser.Create(TLayoutUnit.FromRawValue(Units), Count);
    for I := 0 to Count do
      Result := Result + Diffuser.Next.RawValue.ToString;
  end;

begin
  { in 64ths of a pixel }
  EXPECT_EQ('1491501490', Places(7 * 64, 3));
  EXPECT_EQ('1711701710', Places(8 * 64, 3));
  { fewer units than places }
  EXPECT_EQ('01000', Places(1, 4));
  EXPECT_EQ('10100', Places(2, 4));
  EXPECT_EQ('11010', Places(3, 4));
  EXPECT_EQ('00010000', Places(1, 7));
  EXPECT_EQ('01000100', Places(2, 7));
  EXPECT_EQ('01010100', Places(3, 7));
  EXPECT_EQ('10101010', Places(4, 7));
  EXPECT_EQ('10111010', Places(5, 7));
  EXPECT_EQ('11101110', Places(6, 7));
end;

procedure RegisterTests;
begin
  TEST('FlexLayoutAlgorithmTest', 'DevtoolsBasic', DevtoolsBasic);
  TEST('FlexLayoutAlgorithmTest', 'DevtoolsWrap', DevtoolsWrap);
  TEST('FlexLayoutAlgorithmTest', 'DevtoolsCoordinates', DevtoolsCoordinates);
  TEST('FlexLayoutAlgorithmTest', 'DevtoolsOverflow', DevtoolsOverflow);
  TEST('FlexLayoutAlgorithmTest', 'DevtoolsOneImageItemCrash', DevtoolsOneImageItemCrash);
  TEST('FlexLayoutAlgorithmTest', 'DevtoolsColumnWrap', DevtoolsColumnWrap);
  TEST('FlexLayoutAlgorithmTest', 'DevtoolsColumnWrapOrtho', DevtoolsColumnWrapOrtho);
  TEST('FlexLayoutTest', 'Shrink', Shrink);
  TEST('FlexLayoutTest', 'Order', Order);
  TEST('FlexLayoutTest', 'Alignment', Alignment);
  TEST('FlexLayoutTest', 'AlignContent', AlignContent);
  TEST('FlexLayoutTest', 'Gaps', Gaps);
  TEST('FlexLayoutTest', 'Balance', Balance);
  TEST('LayoutUnitDiffuserTest', 'Diffuser', Diffuser);
end;

end.
