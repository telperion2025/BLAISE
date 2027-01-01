{ fieldset_layout_algorithm_unittest - after Chromium 150's
  third_party/blink/renderer/core/layout/forms/: fieldset_layout_algorithm_test.cc and
  layout_text_control_inner_editor_test.cc. Copyright 2018-2024 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out are the tests of pages and columns that a fieldset is broken into, and those that change a page or write
  into a text field. Whole pages are compared with Chromium by tools/layout.py. }
unit fieldset_layout_algorithm_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses blaise.testing, blink.dom, blink.layout_object, layout_test_page;

{ a box with a border that has a title in it. The sizes below are written as width x height, with the boxes within
  and where they are }
procedure Empty;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px}</style><div ' +
    'id="container"><fieldset></fieldset></div>');
  EXPECT_EQ('1000x26(0,0 126x26(3,3 120x20))', Dump(LayoutIn(1000, -1)));
end;

{ everything within lies in a box of its own }
procedure NoLegend;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px}</style><div ' +
    'id="container"><fieldset><div style="height: 100px"></div></fieldset></div>');
  EXPECT_EQ('1000x126(0,0 126x126(3,3 120x120(10,10 100x100)))', Dump(LayoutIn(1000, -1)));
end;

{ the title is higher than the border, which moves down }
procedure Legend;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px}</style><div ' +
    'id="container"><fieldset><legend style="padding: 0; width: 50px; height: 200px"></legend><div ' +
    'style="height: 100px"></div></fieldset></div>');
  EXPECT_EQ('1000x323(0,0 126x323(13,0 50x200, 3,200 120x120(10,10 100x100)))', Dump(LayoutIn(1000, -1)));
end;

{ the border is higher than the title, which lies in the middle of it }
procedure SmallLegendLargeBorder;
begin
  LoadPage('<style> fieldset{margin: 0; border: 40px solid; padding: 10px; width: 100px} legend{padding: 0; width: ' +
    '10px; height: 10px; margin-top: 5px; margin-bottom: 15px}</style><div ' +
    'id="container"><fieldset><legend></legend><div style="height: 100px"></div></fieldset></div>');
  EXPECT_EQ('1000x200(0,0 200x200(50,15 10x10, 40,40 120x120(10,10 100x100)))', Dump(LayoutIn(1000, -1)));
end;

{ the title is written from top to bottom }
procedure LegendOrthogonalWritingMode;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px} legend{writing-mode: ' +
    'vertical-rl; padding: 0; margin: 10px 15px 20px 30px; width: 10px; height: 50px}</style><div ' +
    'id="container"><fieldset><legend></legend><div style="height: 100px"></div></fieldset></div>');
  EXPECT_EQ('1000x193(0,0 126x193(43,0 10x50, 3,70 120x120(10,10 100x100)))', Dump(LayoutIn(1000, -1)));
end;

{ the whole box is written from top to bottom, with lines from left to right }
procedure VerticalLr;
begin
  LoadPage('<style> fieldset{writing-mode: vertical-lr; margin: 0; border: 3px solid; padding: 10px; height: 100px} ' +
    'legend{padding: 0; margin: 10px 15px 20px 30px; width: 10px; height: 50px}</style><div ' +
    'id="container"><fieldset><legend></legend><div style="width: 100px"></div></fieldset></div>');
  EXPECT_EQ('1000x126(0,0 148x126(0,23 10x50, 25,3 120x120(10,10 100x100)))', Dump(LayoutIn(1000, -1)));
end;

{ and with lines from right to left }
procedure VerticalRl;
begin
  LoadPage('<style> fieldset{writing-mode: vertical-rl; margin: 0; border: 3px solid; padding: 10px; height: 100px} ' +
    'legend{padding: 0; margin: 10px 15px 20px 30px; width: 10px; height: 50px}</style><div ' +
    'id="container"><fieldset><legend></legend><div style="width: 100px"></div></fieldset></div>');
  EXPECT_EQ('1000x126(0,0 163x126(153,23 10x50, 3,3 120x120(10,10 100x100)))', Dump(LayoutIn(1000, -1)));
end;

{ the title is as wide as what it holds }
procedure LegendAutoSize;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px}</style><div ' +
    'id="container"><fieldset><legend style="padding: 0"><div style="float: left; width: 25px; height: ' +
    '200px"></div><div style="float: left; width: 25px; height: 200px"></div></legend><div style="height: ' +
    '100px"></div></fieldset></div>');
  EXPECT_EQ('1000x323(0,0 126x323(13,0 50x200(0,0 25x200, 25,0 25x200), 3,200 120x120(10,10 100x100)))',
    Dump(LayoutIn(1000, -1)));
end;

{ a hundred per cent is what the title leaves }
procedure PercentageHeightChild;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px; height: 100px}</style><div ' +
    'id="container"><fieldset><legend style="padding: 0; width: 30px; height: 30px"></legend><div ' +
    'style="height: 100%"></div></fieldset></div>');
  EXPECT_EQ('1000x126(0,0 126x126(13,0 30x30, 3,30 120x93(10,10 100x73)))', Dump(LayoutIn(1000, -1)));
end;

{ it is placed in the box within, not in the whole one }
procedure AbsposChild;
begin
  LoadPage('<style> fieldset{position: relative; margin: 0; border: 3px solid; padding: 10px; width: 100px; height: ' +
    '100px}</style><div id="container"><fieldset><legend style="padding: 0; width: 30px; height: ' +
    '30px"></legend><div style="position: absolute; top: 0; right: 0; bottom: 0; left: ' +
    '0"></div></fieldset></div>');
  EXPECT_EQ('1000x126(0,0 126x126(13,0 30x30, 3,30 120x93(0,0 120x93)))', Dump(LayoutIn(1000, -1)));
end;

{ what is too low for its title grows as high as that }
procedure ZeroHeight;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px; height: 0}</style><div ' +
    'id="container"><fieldset><legend style="padding: 0; width: 30px; height: 30px"></legend><div ' +
    'style="height: 200px"></div></fieldset></div>');
  EXPECT_EQ('1000x53(0,0 126x53(13,0 30x30, 3,30 120x20(10,10 100x200)))', Dump(LayoutIn(1000, -1)));
end;

{ the same for a height that it may not go beyond }
procedure ZeroMaxHeight;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px; max-height: 0}</style><div ' +
    'id="container"><fieldset><legend style="padding: 0; width: 30px; height: 30px"></legend><div ' +
    'style="height: 200px"></div></fieldset></div>');
  EXPECT_EQ('1000x53(0,0 126x53(13,0 30x30, 3,30 120x20(10,10 100x200)))', Dump(LayoutIn(1000, -1)));
end;

{ in an old page a percentage counts from a box further out, if this one has no height }
procedure PercentHeightQuirks;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px}</style><div id="container" ' +
    'style="height: 200px"><fieldset><legend style="padding: 0"><div style="width: 100px; height: ' +
    '50%"></div></legend><div style="width: 40px; height: 20%"></div></fieldset></div>', True);
  EXPECT_EQ('1000x200(0,0 126x163(13,0 100x100(0,0 100x100), 3,100 120x60(10,10 40x40)))', Dump(LayoutIn(1000, -1)));
end;

procedure LegendPercentHeightQuirks;
begin
  LoadPage('<style> fieldset{margin: 0; border: 3px solid; padding: 10px; width: 100px}</style><div id="container" ' +
    'style="height: 200px"><fieldset><legend style="padding: 0; width: 100px; height: 50%"></legend><div ' +
    'style="width: 40px; height: 20%"></div></fieldset></div>', True);
  EXPECT_EQ('1000x200(0,0 126x163(13,0 100x100, 3,100 120x60(10,10 40x40)))', Dump(LayoutIn(1000, -1)));
end;

{ the title is higher than the box, which still has room for its padding }
procedure FieldsetPaddingWithLegend;
begin
  LoadPage('<style> #fieldset{border: none; margin: 0; padding: 10px; width: 150px; height: 100px} #legend{padding: ' +
    '0px; margin: 0; width: 50px; height: 120px} #child{width: 100px; height: 40px}</style><fieldset ' +
    'id="fieldset"><legend id="legend"></legend><div id="child"></div></fieldset>');
  EXPECT_EQ('170x140(10,0 50x120, 0,120 170x20(10,10 100x40))', Dump(LayoutIn(1000, -1, True, True, 'fieldset')));
end;

{ the smallest and the largest useful width, where the title counts too }
procedure MinMax;
begin
  LoadPage('<style> fieldset{margin: 123px; border: 3px solid; padding: 10px; width: 100px} legend{margin: 20px; ' +
    'border: 11px solid; padding: 7px} .float{float: left; width: 50px; height: 50px}</style><div ' +
    'id="container"><fieldset id="fieldset1"></fieldset><fieldset ' +
    'id="fieldset2"><legend></legend></fieldset><fieldset id="fieldset3"><legend></legend><div ' +
    'class="float"></div><div class="float"></div></fieldset><fieldset id="fieldset4"><legend><div ' +
    'class="float"></div><div class="float"></div></legend><div class="float"></div></fieldset><fieldset ' +
    'id="fieldset5"><legend><div class="float"></div></legend><div class="float"></div><div ' +
    'class="float"></div><div class="float"></div></fieldset><fieldset id="fieldset6"><div ' +
    'class="float"></div><div class="float"></div></fieldset></div>');
  EXPECT_EQ('26 26', layout_test_page.MinMax('fieldset1'));
  EXPECT_EQ('102 102', layout_test_page.MinMax('fieldset2'));
  EXPECT_EQ('102 126', layout_test_page.MinMax('fieldset3'));
  EXPECT_EQ('152 202', layout_test_page.MinMax('fieldset4'));
  EXPECT_EQ('152 176', layout_test_page.MinMax('fieldset5'));
  EXPECT_EQ('76 126', layout_test_page.MinMax('fieldset6'));
end;

{ --- layout_text_control_inner_editor_test --- }

function InnerEditor: UnicodeString;
begin
  { the lines of a text area }
  Result := Tree(BoxOf('ta').FirstChild);
end;

{ each line of a text field is a box }
procedure AddChildWithoutTrailingLf;
begin
  LoadPage('<textarea id=ta>foo'#10'bar</textarea>');
  EXPECT_EQ('DIV:TextControlInnerEditor(BlockFlow("foo" BR:BR) BlockFlow("bar"))', InnerEditor);
end;

{ a line end at the end makes one more, which is empty }
procedure AddChildWithTrailingLf;
begin
  LoadPage('<textarea id=ta>foo'#10'bar'#10'</textarea>');
  EXPECT_EQ('DIV:TextControlInnerEditor(BlockFlow("foo" BR:BR) BlockFlow("bar" BR:BR) BlockFlow(BR:BR))',
    InnerEditor);
end;

procedure RegisterTests;
begin
  TEST('FieldsetLayoutAlgorithmTest', 'Empty', Empty);
  TEST('FieldsetLayoutAlgorithmTest', 'NoLegend', NoLegend);
  TEST('FieldsetLayoutAlgorithmTest', 'Legend', Legend);
  TEST('FieldsetLayoutAlgorithmTest', 'SmallLegendLargeBorder', SmallLegendLargeBorder);
  TEST('FieldsetLayoutAlgorithmTest', 'LegendOrthogonalWritingMode', LegendOrthogonalWritingMode);
  TEST('FieldsetLayoutAlgorithmTest', 'VerticalLr', VerticalLr);
  TEST('FieldsetLayoutAlgorithmTest', 'VerticalRl', VerticalRl);
  TEST('FieldsetLayoutAlgorithmTest', 'LegendAutoSize', LegendAutoSize);
  TEST('FieldsetLayoutAlgorithmTest', 'PercentageHeightChild', PercentageHeightChild);
  TEST('FieldsetLayoutAlgorithmTest', 'AbsposChild', AbsposChild);
  TEST('FieldsetLayoutAlgorithmTest', 'ZeroHeight', ZeroHeight);
  TEST('FieldsetLayoutAlgorithmTest', 'ZeroMaxHeight', ZeroMaxHeight);
  TEST('FieldsetLayoutAlgorithmTest', 'PercentHeightQuirks', PercentHeightQuirks);
  TEST('FieldsetLayoutAlgorithmTest', 'LegendPercentHeightQuirks', LegendPercentHeightQuirks);
  TEST('FieldsetLayoutAlgorithmTest', 'FieldsetPaddingWithLegend', FieldsetPaddingWithLegend);
  TEST('FieldsetLayoutAlgorithmTest', 'MinMax', MinMax);
  TEST('LayoutTextControlInnerEditorTest', 'AddChildWithoutTrailingLf', AddChildWithoutTrailingLf);
  TEST('LayoutTextControlInnerEditorTest', 'AddChildWithTrailingLf', AddChildWithTrailingLf);
end;

end.
