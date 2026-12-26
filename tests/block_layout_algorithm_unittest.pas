{ block_layout_algorithm_unittest - after Chromium 150's
  third_party/blink/renderer/core/layout/block_layout_algorithm_test.cc. Copyright 2017 The Chromium Authors. Pascal
  version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  Sizes and offsets are compared as one text. Left out are the tests of caches and of columns, and those that change a
  style between two layouts. Whole pages are compared with Chromium by tools/layout.py. }
unit block_layout_algorithm_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blink.layout_unit, blink.text_direction, blink.writing_mode, blink.layout_geometry,
  blink.layout_object, blink.constraint_space, blink.layout_result, blink.length_utils, blink.block_node,
  layout_test_page;

{ width x height(child, child ...), each child with its place before it }
function Dump(Fragment: TPhysicalFragment): string;
var
  I: SizeInt;
begin
  Result := Fragment.Size.Width.ToInt.ToString + 'x' + Fragment.Size.Height.ToInt.ToString;
  if Fragment.Children = nil then
    Exit;
  Result := Result + '(';
  for I := 0 to High(Fragment.Children) do
  begin
    if I > 0 then
      Result := Result + ', ';
    Result := Result + Fragment.Children[I].Offset.Left.ToInt.ToString + ',' +
      Fragment.Children[I].Offset.Top.ToInt.ToString + ' ' + Dump(Fragment.Children[I].Fragment);
  end;
  Result := Result + ')';
end;

{ the box with the id container, in a space of that size. -1: no height }
function LayoutIn(Width, Height: LongInt; IsStretched: Boolean = True; IsNewFc: Boolean = False): TPhysicalFragment;
var
  Space: TConstraintSpace;
  Size: TLogicalSize;
  Box: TLayoutBox;
begin
  Box := TLayoutBox(BoxOf('container'));
  Space := TConstraintSpace.Create(TWritingMode.kHorizontalTb,
    TWritingDirectionMode.Create(TWritingMode.kHorizontalTb, TTextDirection.kLtr), IsNewFc or
    Box.CreatesNewFormattingContext);
  Size.InlineSize := LayoutUnit(Width);
  Size.BlockSize := LayoutUnit(Height);
  if Height < 0 then
    Size.BlockSize := kIndefiniteSize;
  Space.SetAvailableSize(Size);
  Space.SetPercentageSize(Size);
  if IsStretched then
    Space.SetInlineAutoBehavior(TAutoSizeBehavior.kStretchImplicit);
  Result := LayoutBlockNode(Box, Space).Fragment;
end;

function FragmentOf(const Id: UnicodeString): TPhysicalFragment;

  function Find(Fragment: TPhysicalFragment): TPhysicalFragment;
  var
    I: SizeInt;
  begin
    if Fragment.LayoutObject = BoxOf(Id) then
      Exit(Fragment);
    Result := nil;
    for I := 0 to High(Fragment.Children) do
    begin
      Result := Find(Fragment.Children[I].Fragment);
      if Result <> nil then
        Exit;
    end;
  end;

begin
  Result := Find(LayoutPage(LayoutView).Box);
end;

function MinMax: string;
var
  Space: TConstraintSpace;
  Sizes: TMinMaxSizes;
begin
  Space := TConstraintSpace.Create(TWritingMode.kHorizontalTb,
    TWritingDirectionMode.Create(TWritingMode.kHorizontalTb, TTextDirection.kLtr), False);
  Sizes := ComputeMinMaxSizes(TLayoutBox(BoxOf('container')), TWritingMode.kHorizontalTb, TSizeType.kContent,
    Space).Sizes;
  Result := Sizes.MinSize.ToInt.ToString + ' ' + Sizes.MaxSize.ToInt.ToString;
end;

procedure LayoutBlockChildren;
begin
  LoadPage('<div id="container" style="width: 30px"> <div style="height: 20px"> </div> ' +
    '<div style="height: 30px; margin-top: 5px; margin-bottom: 20px"> </div> </div>');
  EXPECT_EQ('30x55(0,0 30x20, 0,25 30x30)', Dump(LayoutIn(100, -1)));
end;

procedure LayoutBlockChildrenWithWritingMode;
begin
  LoadPage('<style> #div2 { width: 50px; height: 50px; margin-left: 100px; writing-mode: horizontal-tb; } ' +
    '</style> <div id="container"> <div id="div1" style="writing-mode: vertical-lr;"> <div id="div2"> ' +
    '</div> </div> </div>');
  EXPECT_EQ('500x50(0,0 150x50(100,0 50x50))', Dump(LayoutIn(500, 500)));
end;

procedure CollapsingMarginsCase1WithFloats;
begin
  LoadPage('<style> #container { height: 200px; width: 200px; margin-top: 10px; padding: 0 7px; ' +
    'background-color: red; } #first-child { margin-top: 20px; height: 10px; background-color: blue; } ' +
    '#float-child-left { float: left; height: 10px; width: 10px; padding: 10px; margin: 10px; ' +
    'background-color: green; } #float-child-right { float: right; height: 30px; width: 30px; ' +
    'background-color: pink; } </style> <div id=''container''> <div id=''float-child-left''></div> ' +
    '<div id=''float-child-right''></div> <div id=''first-child''></div> </div>');
  EXPECT_EQ('800x228(8,20 784x200(0,0 214x200(17,10 30x30, 177,0 30x30, 7,0 200x10)))',
    Dump(LayoutPage(LayoutView).Box.Children[0].Fragment));
end;

procedure NewFormattingContextAutoMargins;
begin
  LoadPage('<style> #container { width: 200px; direction: rtl; display: flow-root; } ' +
    '#float { width: 100px; height: 60px; background: hotpink; float: left; } ' +
    '#newfc { direction: rtl; width: 50px; height: 20px; background: green; overflow: hidden; } </style> ' +
    '<div id="container"> <div id="float"></div> <div id="newfc" style="margin-right: auto;"></div> ' +
    '<div id="newfc" style="margin-left: auto; margin-right: auto;"></div> ' +
    '<div id="newfc" style="margin-left: auto;"></div> </div>');
  EXPECT_EQ('200x60(0,0 100x60, 100,0 50x20, 125,20 50x20, 150,40 50x20)', Dump(FragmentOf('container')));
end;

procedure BorderAndPadding;
begin
  LoadPage('<style> #div1 { width: 100px; height: 100px; border-style: solid; border-width: 1px 2px 3px 4px; ' +
    'padding: 5px 6px 7px 8px; } </style> <div id="container"> <div id="div1"> <div id="div2"></div> ' +
    '</div> </div>');
  EXPECT_EQ('1000x116(0,0 120x116(12,6 100x0))', Dump(LayoutIn(1000, -1)));
end;

procedure PercentageResolutionSize;
begin
  LoadPage('<div id="container" style="width: 30px; padding-left: 10px"> <div id="div1" style="width: 40%"></div> ' +
    '</div>');
  EXPECT_EQ('40x0(10,0 12x0)', Dump(LayoutIn(100, -1)));
end;

procedure AutoMargin;
begin
  LoadPage('<style> #first { width: 10px; margin-left: auto; margin-right: auto; } </style> ' +
    '<div id="container" style="width: 30px; padding-left: 10px"> <div id="first"> </div> </div>');
  EXPECT_EQ('40x0(20,0 10x0)', Dump(LayoutIn(100, -1)));
end;

procedure ComputeMinMaxContent;
begin
  LoadPage('<div id="container"> <div id="first-child" style="width: 20px"></div> ' +
    '<div id="second-child" style="width: 30px"></div> </div>');
  EXPECT_EQ('30 30', MinMax);
end;

procedure ComputeMinMaxContentFloats;
begin
  LoadPage('<style> #f1 { float: left; width: 20px; } #f2 { float: left; width: 30px; } ' +
    '#f3 { float: right; width: 40px; } </style> <div id="container"> <div id="f1"></div> ' +
    '<div id="f2"></div> <div id="f3"></div> </div>');
  EXPECT_EQ('40 90', MinMax);
end;

procedure ComputeMinMaxContentFloatsClearance;
begin
  LoadPage('<style> #f1 { float: left; width: 20px; } #f2 { float: left; width: 30px; } ' +
    '#f3 { float: right; width: 40px; clear: left; } </style> <div id="container"> <div id="f1"></div> ' +
    '<div id="f2"></div> <div id="f3"></div> </div>');
  EXPECT_EQ('40 50', MinMax);
end;

procedure ComputeMinMaxContentNewFormattingContext;
begin
  LoadPage('<style> #f1 { float: left; width: 20px; } #f2 { float: left; width: 30px; } ' +
    '#fc { display: flex; width: 40px; margin-left: 60px; } </style> <div id="container"> ' +
    '<div id="f1"></div> <div id="f2"></div> <div id="fc"></div> </div>');
  EXPECT_EQ('100 100', MinMax);
end;

procedure ComputeMinMaxContentNewFormattingContextNegativeMargins;
begin
  LoadPage('<style> #f1 { float: left; width: 20px; } #f2 { float: left; width: 30px; } ' +
    '#fc { display: flex; width: 40px; margin-left: -20px; } </style> <div id="container"> ' +
    '<div id="f1"></div> <div id="f2"></div> <div id="fc"></div> </div>');
  EXPECT_EQ('30 70', MinMax);
end;

procedure ComputeMinMaxContentSingleNewFormattingContextNegativeMargins;
begin
  LoadPage('<style> #fc { display: flex; width: 20px; margin-left: -40px; } </style> <div id="container"> ' +
    '<div id="fc"></div> </div>');
  EXPECT_EQ('0 0', MinMax);
end;

procedure ShrinkToFit;
begin
  LoadPage('<div id="container"> <div id="first-child" style="width: 20px"></div> ' +
    '<div id="second-child" style="width: 30px"></div> </div>');
  EXPECT_EQ('30x0(0,0 20x0, 0,0 30x0)', Dump(LayoutIn(100, -1, False)));
end;

procedure PositionEmptyBlocksInNewBfc;
begin
  LoadPage('<style> #container { overflow: hidden; } #empty-block1 { margin: 8px; } #left-float { float: left; ' +
    'background: red; height: 20px; width: 10px; margin: 15px; } #empty-block2 { margin-top: 50px; } ' +
    '</style> <div id="container"> <div id="left-float"></div> <div id="empty-block1"></div> ' +
    '<div id="empty-block2"></div> </div>');
  EXPECT_EQ('784x50(15,15 10x20, 8,8 768x0, 0,50 784x0)', Dump(FragmentOf('container')));
end;

procedure NewFcAvoidsFloats;
begin
  LoadPage('<style> #container { width: 200px; } #float { ' +
    'float: left; width: 100px; height: 30px; background: red; } #fc { ' +
    'width: 150px; height: 120px; display: flow-root; } </style> <div id="container"> ' +
    '<div id="float"></div> <div id="fc"></div> </div>');
  EXPECT_EQ('200x150(0,0 100x30, 0,30 150x120)', Dump(LayoutIn(1000, -1)));
end;

procedure ZeroBlockSizeAboveEdge;
begin
  LoadPage('<style> #container { width: 200px; display: flow-root; } ' +
    '#inflow { width: 50px; height: 50px; background: red; margin-top: -70px; } ' +
    '#zero { width: 70px; margin: 10px 0 30px 0; } </style> <div id="container"> <div id="inflow"></div> ' +
    '<div id="zero"></div> </div>');
  EXPECT_EQ('200x10(0,-70 50x50, 0,-10 70x0)', Dump(LayoutIn(1000, -1, True, True)));
end;

procedure NewFcFirstChildIsZeroBlockSize;
begin
  LoadPage('<style> #container { width: 200px; display: flow-root; } ' +
    '#zero1 { width: 50px; margin-top: -30px; margin-bottom: 10px; } ' +
    '#zero2 { width: 70px; margin-top: 20px; margin-bottom: -40px; } ' +
    '#inflow { width: 90px; height: 20px; margin-top: 30px; } </style> <div id="container"> ' +
    '<div id="zero1"></div> <div id="zero2"></div> <div id="inflow"></div> </div>');
  EXPECT_EQ('200x10(0,-30 50x0, 0,-10 70x0, 0,-10 90x20)', Dump(LayoutIn(1000, -1, True, True)));
end;

{ --- after out_of_flow_layout_part_test.cc }

procedure FixedInsideAbs;
var
  Page: TPhysicalFragment;
begin
  LoadPage('<style> body{ padding:0px; margin:0px} #rel { position:relative } ' +
    '#abs { position: absolute; top:49px; left:0px; } #pad { width:100px; height:50px; } ' +
    '#fixed1 { position:fixed; width:50px; } #fixed2 { position:fixed; top:9px; left:7px; } </style> ' +
    '<div id="rel"> <div id="abs"> <div id="pad"></div> <div id="fixed1"></div> <div id="fixed2"></div> </div> </div>');
  Page := LayoutPage(LayoutView).Box;
  EXPECT_EQ(2, Length(FragmentOf('rel').OofDescendants));
  EXPECT_EQ('800x600(0,0 800x0(0,0 800x0(0,0 800x0(0,49 100x50(0,0 100x50)))), 0,99 50x0, 7,9 0x0)', Dump(Page));
end;

procedure RegisterTests;
begin
  TEST('BlockLayoutAlgorithmTest', 'LayoutBlockChildren', LayoutBlockChildren);
  TEST('BlockLayoutAlgorithmTest', 'LayoutBlockChildrenWithWritingMode', LayoutBlockChildrenWithWritingMode);
  TEST('BlockLayoutAlgorithmTest', 'CollapsingMarginsCase1WithFloats', CollapsingMarginsCase1WithFloats);
  TEST('BlockLayoutAlgorithmTest', 'NewFormattingContextAutoMargins', NewFormattingContextAutoMargins);
  TEST('BlockLayoutAlgorithmTest', 'BorderAndPadding', BorderAndPadding);
  TEST('BlockLayoutAlgorithmTest', 'PercentageResolutionSize', PercentageResolutionSize);
  TEST('BlockLayoutAlgorithmTest', 'AutoMargin', AutoMargin);
  TEST('BlockLayoutAlgorithmTest', 'ComputeMinMaxContent', ComputeMinMaxContent);
  TEST('BlockLayoutAlgorithmTest', 'ComputeMinMaxContentFloats', ComputeMinMaxContentFloats);
  TEST('BlockLayoutAlgorithmTest', 'ComputeMinMaxContentFloatsClearance', ComputeMinMaxContentFloatsClearance);
  TEST('BlockLayoutAlgorithmTest', 'ComputeMinMaxContentNewFormattingContext',
    ComputeMinMaxContentNewFormattingContext);
  TEST('BlockLayoutAlgorithmTest', 'ComputeMinMaxContentNewFormattingContextNegativeMargins',
    ComputeMinMaxContentNewFormattingContextNegativeMargins);
  TEST('BlockLayoutAlgorithmTest', 'ComputeMinMaxContentSingleNewFormattingContextNegativeMargins',
    ComputeMinMaxContentSingleNewFormattingContextNegativeMargins);
  TEST('BlockLayoutAlgorithmTest', 'ShrinkToFit', ShrinkToFit);
  TEST('BlockLayoutAlgorithmTest', 'PositionEmptyBlocksInNewBfc', PositionEmptyBlocksInNewBfc);
  TEST('BlockLayoutAlgorithmTest', 'NewFcAvoidsFloats', NewFcAvoidsFloats);
  TEST('BlockLayoutAlgorithmTest', 'ZeroBlockSizeAboveEdge', ZeroBlockSizeAboveEdge);
  TEST('BlockLayoutAlgorithmTest', 'NewFcFirstChildIsZeroBlockSize', NewFcFirstChildIsZeroBlockSize);
  TEST('OutOfFlowLayoutPartTest', 'FixedInsideAbs', FixedInsideAbs);
end;

end.
