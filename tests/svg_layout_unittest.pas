{ svg_layout_unittest - tests of what is in an svg. After Chromium 150's
  third_party/blink/renderer/core/layout/svg/{layout_svg_shape,layout_svg_inline,layout_svg_text,
  svg_text_layout_algorithm,svg_text_layout_attributes_builder}_test.cc and core/svg/svg_foreign_object_element_test.cc.
  Copyright The Chromium Authors; Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: all that asks which box is at a point, that counts how often something is used, that changes the page after
  it was laid out, and that has a filter. }
unit svg_layout_unittest;

{$mode delphi}{$H+}{$codepage utf8}

interface

procedure RegisterTests;

implementation

uses
  Math, blaise.testing, layout_test_page, shaping_fonts, blink.block_node, blink.layout_object,
  blink.layout_result, blink.svg_layout, blink.svg_layout_data, blink.svg_text_data, gfx.geometry;

{ a page with the fonts that Chromium's tests have }
procedure LoadAndLayout(const Html: UnicodeString);
begin
  UseTestFonts;
  LoadPage(Html);
  LayoutPage(LayoutView);
end;

{ no endless numbers, and none that are none }
function IsFinite(const R: TRectF): Boolean;
begin
  Result := not (IsNan(R.X) or IsInfinite(R.X) or IsNan(R.Y) or IsInfinite(R.Y) or IsNan(R.Width) or
    IsInfinite(R.Width) or IsNan(R.Height) or IsInfinite(R.Height));
end;

{ what once made it fail. All that is asked is that there is a box }
procedure ExpectLaidOut(const Html: UnicodeString);
begin
  LoadAndLayout(Html);
  EXPECT_TRUE((BoxOf('t') <> nil) and (BoxOf('t').SVG.Content <> nil), 'the text is laid out');
  EXPECT_TRUE(IsFinite(BoxOf('t').SVG.ObjectBox), 'its box is finite');
end;

{ --- LayoutSVGShapeTest }

{ without a radius there is no circle, however thick its line is }
procedure StrokeBoundingBoxOnEmptyShape;
var
  R: TRectF;
begin
  LoadAndLayout('<svg><circle id="target" stroke="white" stroke-width="100"/></svg>');
  R := StrokeBoxOf(BoxOf('target'));
  EXPECT_TRUE((R.X = 0) and (R.Y = 0) and (R.Width = 0) and (R.Height = 0), 'nothing around nothing');
end;

{ --- LayoutSVGInlineTest }

{ a path within a path is not allowed }
procedure IsChildAllowed;
begin
  LoadPage('<svg><text><textPath><a id="anchor"><textPath />');
  EXPECT_TRUE(BoxOf('anchor') <> nil, 'the link has a box');
  EXPECT_TRUE(BoxOf('anchor').FirstChild = nil, 'the second textPath has none');
end;

{ --- LayoutSVGTextTest }

{ the text is stretched to 300 pixels }
procedure AbsoluteQuads;
var
  R: TRectF;
  Item: TFragmentItem;
begin
  LoadAndLayout('<style>body { margin:0; padding: 0; }</style><svg xmlns="http://www.w3.org/2000/svg" width="400"' +
    ' height="400"><text id="t" font-size="16" x="7" textLength="300">Foo</text></svg>');
  { without the ink of letters that reaches out of it }
  R := TRectF.Create(0, 0, 0, 0);
  { the boxes of the letters }
  for Item in TPhysicalBoxFragment(BoxOf('t').SVG.Content).Items.Items do
    if Item.SVG <> nil then
      R.Union(Item.SVG.Rect);
  EXPECT_DOUBLE_EQ(7, R.X);
  EXPECT_DOUBLE_EQ(307, R.Right);
end;

{ with a scale that is far too large }
procedure ObjectBoundingBox;
begin
  ExpectLaidOut('<html><body><svg xmlns="http://www.w3.org/2000/svg" width="100%" height="100%"' +
    ' viewBox="0 0 480 360"><text text-anchor="middle" x="240" y="25" font-size="16" id="t">' +
    'qqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqqq</text></svg></body><style>* { scale: 4294967108 33 -0.297499; }</style>');
end;

{ a part has its own box, but what is painted in fractions of a box counts from that of the whole text }
procedure BoxesOfParts;
var
  Part: TLayoutObject;
begin
  { the part is moved down by 30 }
  LoadAndLayout('<svg><text id="t" x="10" y="50" textLength="100">ab<tspan id="p" dy="30">cd</tspan></text></svg>');
  Part := BoxOf('p');
  EXPECT_TRUE(Part.SVG.HasBox, 'the part has a box');
  EXPECT_TRUE(Part.SVG.ObjectBox.X > 10, 'it is behind the first letters');
  EXPECT_DOUBLE_EQ(BoxOf('t').SVG.ObjectBox.Right, Part.SVG.ObjectBox.Right);
  EXPECT_DOUBLE_EQ(BoxOf('t').SVG.ObjectBox.X, ReferenceBoxOf(Part).X);
end;

{ --- SvgTextLayoutAlgorithmTest }

{ letters of other scripts along a line }
procedure PositionOnPathCrash;
begin
  ExpectLaidOut('<svg xmlns="http://www.w3.org/2000/svg" width="400" height="400">' +
    '<path fill="transparent" id="f" d="m100 200 L 300 200"/><text id="t" font-size="28" textLength="400">' +
    '<textPath xlink:href="#f">&#x633;&#x644;&#x627;&#x645;'#10 +
    '&#xE0A;&#xE38;&#xE15;&#xE34;&#xE19;&#xE31;&#xE19;&#xE17;&#xE4C;</textPath></text></svg>');
end;

{ a length for no text at all }
procedure EmptyTextLengthCrash;
begin
  ExpectLaidOut('<svg><text id="t">'#10'C AxBxC'#10'<textPath textLength="100"></textPath></text>');
end;

{ only characters that cannot be seen }
procedure EmptyTextLengthSpacingAndGlyphsCrash;
begin
  ExpectLaidOut('<svg xmlns="http://www.w3.org/2000/svg"><text id="t" textLength="5"' +
    ' lengthAdjust="spacingAndGlyphs">&zwj;<!---->&zwj;</text></svg>');
end;

procedure HugeScaleCrash;
begin
  LoadAndLayout('<svg xmlns="http://www.w3.org/2000/svg" width="450" height="450"><style>#test-body-content {' +
    ' scale: 16420065941240262705269076410170673060945878020586681613052798923953430637521913631296811416; }' +
    '</style><text id="test-body-content" x="-10" y="14">A</text></svg>');
  EXPECT_TRUE(BoxOf('test-body-content').SVG.Content <> nil, 'the text is laid out');
end;

{ a character that begins a new page }
procedure ControlCharCrash;
begin
  ExpectLaidOut('<style>text { white-space: pre; }</style><svg xmlns="http://www.w3.org/2000/svg">' +
    '<text id="t">a&#xC;d</text>');
end;

{ --- SvgTextLayoutAttributesBuilderTest }

{ the text path within the link within the text path }
procedure TextPathCrash;
begin
  LoadAndLayout('<svg><text id="t"><textPath><a><textPath />');
  EXPECT_TRUE(BoxOf('t') <> nil, 'the text has a box');
end;

{ --- SVGForeignObjectElementTest }

{ a pattern is only used by others, and not shown itself }
procedure NoLayoutObjectInNonRendered;
begin
  LoadPage('<svg><pattern><foreignObject id="fo"></foreignObject></pattern></svg>');
  EXPECT_TRUE(BoxOf('fo') = nil, 'it has no box in a pattern');
end;

{ the pattern stands within the gradient that it uses }
procedure ReferenceForeignObjectInNonRenderedCrash;
begin
  LoadAndLayout('<style>div { writing-mode: vertical-rl; } div > svg { float: right; }</style><svg>' +
    '<radialGradient id="gradient"><pattern><foreignObject><div id="foRoot"><svg><rect fill="url(#gradient)" />' +
    '</svg></div></foreignObject></pattern></radialGradient></svg>');
  EXPECT_TRUE(BoxOf('foRoot') = nil, 'nor has what is in it');
end;

procedure RegisterTests;
begin
  TEST('LayoutSVGShapeTest', 'StrokeBoundingBoxOnEmptyShape', StrokeBoundingBoxOnEmptyShape);
  TEST('LayoutSVGInlineTest', 'IsChildAllowed', IsChildAllowed);
  TEST('LayoutSVGTextTest', 'AbsoluteQuads', AbsoluteQuads);
  TEST('LayoutSVGTextTest', 'ObjectBoundingBox', ObjectBoundingBox);
  TEST('LayoutSVGTextTest', 'BoxesOfParts', BoxesOfParts);
  TEST('SvgTextLayoutAlgorithmTest', 'PositionOnPathCrash', PositionOnPathCrash);
  TEST('SvgTextLayoutAlgorithmTest', 'EmptyTextLengthCrash', EmptyTextLengthCrash);
  TEST('SvgTextLayoutAlgorithmTest', 'EmptyTextLengthSpacingAndGlyphsCrash', EmptyTextLengthSpacingAndGlyphsCrash);
  TEST('SvgTextLayoutAlgorithmTest', 'HugeScaleCrash', HugeScaleCrash);
  TEST('SvgTextLayoutAlgorithmTest', 'ControlCharCrash', ControlCharCrash);
  TEST('SvgTextLayoutAttributesBuilderTest', 'TextPathCrash', TextPathCrash);
  TEST('SVGForeignObjectElementTest', 'NoLayoutObjectInNonRendered', NoLayoutObjectInNonRendered);
  TEST('SVGForeignObjectElementTest', 'ReferenceForeignObjectInNonRenderedCrash',
    ReferenceForeignObjectInNonRenderedCrash);
end;

end.
