{ scrolled_boxes_unittest - what goes beyond a box that scrolls, the backgrounds that move with it, and what sticks to
  its sides. After Chromium 150's third_party/blink/renderer/core/layout/: layout_box_test.cc and
  layout_box_model_object_test.cc. Copyright 2013 and 2015 The Chromium Authors; Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. Left out:
  - LayoutBoxBackgroundPaintLocationTest BorderBoxClipColorSolidBorderWithBorderShape and CustomScrollbar: there is no
    border-shape and there are no scrollbars;
  - LayoutBoxModelObjectTest: what changes a page. }
unit scrolled_boxes_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, layout_test_page, blink.block_node, blink.box_decoration_painter, blink.layout_geometry,
  blink.layout_object, blink.layout_result, blink.layout_unit, blink.paint_layer, blink.scrollable_overflow,
  blink.sticky_position, gfx.geometry;

{ place and size in whole pixels, for comparing }
function Text(const R: TPhysicalRect): string;
var
  Around: TRect;
begin
  Around := blink.layout_geometry.ToEnclosingRect(R);
  Result := Format('%d,%d %dx%d', [Around.X, Around.Y, Around.Width, Around.Height]);
end;

{ what was laid out for this element }
function FragmentOf(const Id: UnicodeString): TPhysicalBoxFragment;
begin
  Result := PaintOf(BoxOf(Id)).Fragment;
end;

{ --- LayoutBoxBackgroundPaintLocationTest }

{ where the background is drawn: with the box, with what is scrolled, or in both places }
type
  TLocation = (kNowhere, kBorderBox, kContents, kBoth);

procedure CheckLocation(Expected: TLocation; const Style: UnicodeString);
var
  Painter: TBoxDecorationPainter;
  Layers: TPaintLayerTree;
  InBorderBox, InContents: Boolean;
begin
  { a box of 300 pixels with 1000 in it, so it can be scrolled }
  LoadPage('<style>#scroller { overflow: scroll; width: 300px; height: 300px; will-change: transform; }' +
    '.spacer { height: 1000px; }</style><div id="scroller" style="' + Style + '"><div class="spacer"></div></div>');
  Layers := TPaintLayerTree.Create(LayoutView, LayoutPage(LayoutView).Box);
  Painter := TBoxDecorationPainter.Create(StyleEngine.Images);
  Painter.LocateBackground(FragmentOf('scroller'), InBorderBox, InContents);
  { the numbers of the kinds are made so that this fits }
  EXPECT_EQ(Ord(Expected), Ord(InBorderBox) + 2 * Ord(InContents));
  Painter.Free;
  Layers.Free;
end;

{ the background is only behind the content, but the box could show it elsewhere }
procedure ContentBoxClipZeroPadding;
begin
  CheckLocation(kBorderBox,
    'background: white content-box; padding: 10px;');
end;

{ this one says itself that it moves with the content }
procedure AttachmentLocalContentBoxClipNonZeroPadding;
begin
  CheckLocation(kContents,
    'background: white local content-box; padding: 10px;');
end;

{ the picture stays where it is }
procedure NonLocalImage;
begin
  CheckLocation(kBorderBox,
    'background: url(data:image/png;base64,iVBORw0KGgoAAAANSUhEUg), white local;');
end;

{ both move }
procedure LocalImageAndColor;
begin
  CheckLocation(kContents,
    'background: url(data:image/png;base64,iVBORw0KGgoAAAANSUhEUg) local, white local;');
end;

{ the color reaches as far as what is scrolled }
procedure LocalImageAndNonLocalClipPaddingColor;
begin
  CheckLocation(kContents,
    'background: url(data:image/png;base64,iVBORw0KGgoAAAANSUhEUg) local, white padding-box; padding: 10px;');
end;

{ the color ends before the padding, and does not move }
procedure LocalImageAndNonLocalClipContentColorNonZeroPadding;
begin
  CheckLocation(kBorderBox,
    'background: url(data:image/png;base64,iVBORw0KGgoAAAANSUhEUg) local, white content-box; padding: 10px;');
end;

{ without a border there is no difference }
procedure BorderBoxClipColorNoBorder;
begin
  CheckLocation(kContents,
    'background: white border-box;');
end;

{ nobody sees what is behind the border }
procedure BorderBoxClipColorSolidBorder;
begin
  CheckLocation(kContents,
    'background: white border-box; border: 10px solid black;');
end;

{ the color shines through the border, so it is needed there too }
procedure BorderBoxClipColorTranslucentBorder;
begin
  CheckLocation(kBoth,
    'background: white border-box; border: 10px solid rgba(0, 0, 0, 0.5);');
end;

{ the same between the dashes }
procedure BorderBoxClipColorDashedBorder;
begin
  CheckLocation(kBoth,
    'background: white; border: 5px dashed black;');
end;

procedure ContentClipColorZeroPadding;
begin
  CheckLocation(kContents,
    'background: white content-box;');
end;

procedure ContentClipColorNonZeroPadding;
begin
  CheckLocation(kBorderBox,
    'background: white content-box; padding: 10px;');
end;

{ drawn twice it would look darker }
procedure TranslucentColorAndTranslucentBorder;
begin
  CheckLocation(kBorderBox,
    'background: rgba(255, 255, 255, 0.5) border-box; border: 5px solid rgba(0, 0, 0, 0.5);');
end;

procedure LocalImageTranslucentColorAndTransparentBorder;
begin
  CheckLocation(kBorderBox,
    'background: local linear-gradient(blue, red), rgba(0, 128, 0, 0.5); border: 10px solid transparent');
end;

{ the shadow stays with the box }
procedure InsetBoxShadow;
begin
  CheckLocation(kBorderBox,
    'background: white; box-shadow: 10px 10px black inset');
end;

{ a shadow outside changes nothing }
procedure OutsetBoxShadow;
begin
  CheckLocation(kContents,
    'background: white; box-shadow: 10px 10px black');
end;

{ a border from a picture may have holes }
procedure BorderImage;
begin
  CheckLocation(kBorderBox,
    'background: white; border: 2px solid; border-image-width: 5px; border-image-source: ' +
    'linear-gradient(blue, red)');
end;

{ --- LayoutBoxModelObjectTest: the box Id sticks to the sides of #scroller }

{ the edges that Chromium counts are those of the direction in which it sticks }
procedure CheckConstraints(const Html, Room, Box, Shown: string);
var
  Layers: TPaintLayerTree;
  Constraints: TStickyConstraints;
begin
  { as in Chromium's tests }
  LoadPage(UnicodeString(Html), True);
  { the place of each box must be known }
  Layers := TPaintLayerTree.Create(LayoutView, LayoutPage(LayoutView).Box);
  EXPECT_TRUE(HasStickyPosition(BoxOf('sticky').Style), 'sticky');
  EXPECT_TRUE(StickyConstraintsOf(BoxOf('sticky'), Constraints), 'it sticks to something');
  EXPECT_TRUE(Constraints.Scroller = BoxOf('scroller'), 'to the box that scrolls');
  { sticks to the left, so nothing from top to bottom matters }
  if not BoxOf('sticky').Style.Left.IsAuto then
  begin
    Constraints.Room.Top := LayoutUnit(0);
    Constraints.Room.Height := LayoutUnit(0);
    Constraints.Box.Top := LayoutUnit(0);
    Constraints.Box.Height := LayoutUnit(0);
  end
  else
  begin
    { sticks to the top, so nothing from left to right matters }
    Constraints.Room.Left := LayoutUnit(0);
    Constraints.Room.Width := LayoutUnit(0);
    Constraints.Box.Left := LayoutUnit(0);
    Constraints.Box.Width := LayoutUnit(0);
    Constraints.Shown.Left := LayoutUnit(0);
    Constraints.Shown.Width := LayoutUnit(0);
  end;
  EXPECT_EQ(Room, Text(Constraints.Room));
  EXPECT_EQ(Box, Text(Constraints.Box));
  if Shown <> '' then
    EXPECT_EQ(Shown, Text(Constraints.Shown));
  Layers.Free;
end;

{ how far each of Ids is moved down, from the outermost inwards }
procedure CheckOffsets(const Html: string; Scrolled: LongInt; const Ids: array of UnicodeString;
  const Expected: array of LongInt);
var
  Layers: TPaintLayerTree;
  I: LongInt;
  Offset, Before: TPhysicalOffset;
begin
  LoadPage(UnicodeString(Html), True);
  Layers := TPaintLayerTree.Create(LayoutView, LayoutPage(LayoutView).Box);
  for I := 0 to High(Ids) do
  begin
    Before := Default(TPhysicalOffset);
    { only what is in #scroller has been scrolled }
    if StickyScroller(BoxOf(Ids[I])) = BoxOf('scroller') then
      Before.Top := LayoutUnit(Scrolled);
    { how far it moves so that it stays where it can be seen }
    Offset := ComputeStickyOffset(BoxOf(Ids[I]), Before);
    EXPECT_EQ(0, Offset.Left.ToInt);
    EXPECT_EQ(Expected[I], Offset.Top.ToInt);
  end;
  Layers.Free;
end;

{ the room in which it may move, its own place, and the part that is shown }
procedure StickyPositionConstraints;
begin
  CheckConstraints(
    '<style>#sticky { position: sticky; top: 0; width: 100px; height: 100px; } #container { box-sizing: ' +
    'border-box; position: relative; top: 100px; height: 400px; width: 200px; padding: 10px; border: 5px ' +
    'solid black; } #scroller { width: 400px; height: 100px; overflow: auto; position: relative; top: 200px; ' +
    'border: 2px solid black; } .spacer { height: 1000px; }</style> <div id="scroller"><div ' +
    'id="container"><div id="sticky"></div></div><div class="spacer"></div></div>',
    '0,115 0x370', '0,115 0x100', '0,0 0x100');
end;

{ with lines from top to bottom, the first one on the right }
procedure StickyPositionVerticalRLConstraints;
begin
  CheckConstraints(
    '<style> html { -webkit-writing-mode: vertical-rl; } #sticky { position: sticky; top: 0; width: 100px; ' +
    'height: 100px; } #container { box-sizing: border-box; position: relative; top: 100px; height: 400px; ' +
    'width: 200px; padding: 10px; border: 5px solid black; } #scroller { width: 400px; height: 100px; ' +
    'overflow: auto; position: relative; top: 200px; border: 2px solid black; } .spacer { height: 1000px; ' +
    '}</style> <div id="scroller"><div id="container"><div id="sticky"></div></div><div ' +
    'class="spacer"></div></div>',
    '0,115 0x370', '0,115 0x100', '0,0 0x100');
end;

{ the box is in a line of text }
procedure StickyPositionInlineConstraints;
begin
  CheckConstraints(
    '<style> body { margin: 0; } .scroller { overflow: scroll; width: 100px; height: 100px; top: 100px; ' +
    'position: absolute; } .container { position: relative; top: 100px; height: 400px; width: 200px; } ' +
    '.sticky_box { width: 10px; height: 10px; top: 10px; position: sticky; } .inline { display: ' +
    'inline-block; } .spacer { height: 2000px; } </style> <div class="scroller" id="scroller"> <div ' +
    'class="container"> <div class="inline sticky_box" id="sticky"></div> </div> <div class="spacer"></div> ' +
    '</div>',
    '0,100 0x400', '0,100 0x10', '0,0 0x100');
end;

procedure StickyPositionVerticalRLInlineConstraints;
begin
  CheckConstraints(
    '<style> body { margin: 0; } .scroller { writing-mode: vertical-rl; overflow: scroll; width: 100px; ' +
    'height: 100px; top: 100px; position: absolute; } .container { position: relative; top: 100px; height: ' +
    '400px; width: 200px; } .sticky_box { width: 10px; height: 10px; top: 10px; position: sticky; } .inline ' +
    '{ display: inline-block; } .spacer { width: 2000px; height: 2000px; } </style> <div class="scroller" ' +
    'id="scroller"> <div class="container"> <div class="inline sticky_box" id="sticky"></div> </div> <div ' +
    'class="spacer"></div> </div>',
    '0,100 0x400', '0,100 0x10', '0,0 0x100');
end;

{ what makes it look larger does not count }
procedure StickyPositionTransforms;
begin
  CheckConstraints(
    '<style>#sticky { position: sticky; top: 0; width: 100px; height: 100px; transform: scale(2); ' +
    'transform-origin: top left; } #container { box-sizing: border-box; position: relative; top: 100px; ' +
    'height: 400px; width: 200px; padding: 10px; border: 5px solid black; transform: scale(2); ' +
    'transform-origin: top left; } #scroller { height: 100px; overflow: auto; position: relative; top: ' +
    '200px; } .spacer { height: 1000px; }</style> <div id="scroller"><div id="container"><div ' +
    'id="sticky"></div></div><div class="spacer"></div></div>',
    '0,115 0x370', '0,115 0x100', '');
end;

{ sizes that depend on that of the box around }
procedure StickyPositionPercentageStyles;
begin
  CheckConstraints(
    '<style>#sticky { position: sticky; margin-top: 10%; top: 0; width: 100px; height: 100px; } #container { ' +
    'box-sizing: border-box; position: relative; top: 100px; height: 400px; width: 250px; padding: 5%; ' +
    'border: 5px solid black; } #scroller { width: 400px; height: 100px; overflow: auto; position: relative; ' +
    'top: 200px; } .spacer { height: 1000px; }</style> <div id="scroller"><div id="container"><div ' +
    'id="sticky"></div></div><div class="spacer"></div></div>',
    '0,145 0x330', '0,145 0x100', '');
end;

{ the room is all of what is scrolled }
procedure StickyPositionContainerIsScroller;
begin
  CheckConstraints(
    '<style>#sticky { position: sticky; top: 0; width: 100px; height: 100px; } #scroller { height: 100px; ' +
    'width: 400px; overflow: auto; position: relative; top: 200px; border: 2px solid black; } .spacer { ' +
    'height: 1000px; }</style> <div id="scroller"><div id="sticky"></div><div class="spacer"></div></div>',
    '0,0 0x1100', '0,0 0x100', '');
end;

{ its line has a box of its own, which nobody has named }
procedure StickyPositionAnonymousContainer;
begin
  CheckConstraints(
    '<style>#sticky { display: inline-block; position: sticky; top: 0; width: 100px; height: 100px; } ' +
    '#container { box-sizing: border-box; position: relative; top: 100px; height: 400px; width: 200px; ' +
    'padding: 10px; border: 5px solid black; } #scroller { height: 100px; overflow: auto; position: ' +
    'relative; top: 200px; } .header { height: 50px; } .spacer { height: 1000px; }</style> <div ' +
    'id="scroller"><div id="container"><div class="header"></div><div id="sticky"></div></div><div ' +
    'class="spacer"></div></div>',
    '0,115 0x370', '0,165 0x100', '');
end;

{ a cell of a table that sticks to the left }
procedure StickyPositionTableContainers;
begin
  CheckConstraints(
    '<style> td, th { height: 50px; width: 50px; } #sticky { position: sticky; left: 0; will-change: ' +
    'transform; } table {border: none; } #scroller { overflow: auto; } </style> <div id="scroller"> <table ' +
    'cellspacing="0" cellpadding="0"> <thead><tr><td></td></tr></thead> <tr><td id="sticky"></td></tr> ' +
    '</table></div>',
    '0,0 50x0', '0,0 50x0', '');
end;

{ one sticks within the other, and moves with it }
procedure StickyPositionNested;
const
  kPage =
    '<style>#scroller { height: 100px; width: 100px; overflow-y: auto; } #prePadding { height: 50px } ' +
    '#stickyParent { position: sticky; top: 0; height: 50px; } #stickyChild { position: sticky; top: 0; ' +
    'height: 25px; } #postPadding { height: 200px }</style> <div id="scroller"><div ' +
    'id="prePadding"></div><div id="stickyParent"> <div id="stickyChild"></div></div><div ' +
    'id="postPadding"></div></div>';
begin
  CheckOffsets(kPage, 100, ['stickyParent', 'stickyChild'], [50, 0]);
end;

{ the inner one wants to be lower }
procedure StickyPositionChildHasLargerTop;
const
  kPage =
    '<style>#scroller { height: 100px; width: 100px; overflow-y: auto; } #prePadding { height: 50px } ' +
    '#stickyParent { position: sticky; top: 0; height: 50px; } #stickyChild { position: sticky; top: 25px; ' +
    'height: 25px; } #postPadding { height: 200px }</style> <div id="scroller"><div ' +
    'id="prePadding"></div><div id="stickyParent"> <div id="stickyChild"></div></div><div ' +
    'id="postPadding"></div></div>';
begin
  CheckOffsets(kPage, 100, ['stickyParent', 'stickyChild'], [50, 25]);
end;

{ the outer one wants to be lower }
procedure StickyPositionParentHasLargerTop;
const
  kPage =
    '<style>#scroller { height: 100px; width: 100px; overflow-y: auto; } #prePadding { height: 50px } ' +
    '#stickyParent { position: sticky; top: 25px; height: 50px; } #stickyChild { position: sticky; top: 0; ' +
    'height: 25px; } #postPadding { height: 200px }</style> <div id="scroller"><div ' +
    'id="prePadding"></div><div id="stickyParent"> <div id="stickyChild"></div></div><div ' +
    'id="postPadding"></div></div>';
begin
  CheckOffsets(kPage, 100, ['stickyParent', 'stickyChild'], [75, 0]);
end;

{ the inner one cannot leave the outer one }
procedure StickyPositionChildPushingOutsideParent;
const
  kPage =
    '<style> #scroller { height: 100px; width: 100px; overflow-y: auto; } #prePadding { height: 50px; } ' +
    '#stickyParent { position: sticky; top: 0; height: 50px; } #stickyChild { position: sticky; top: 50px; ' +
    'height: 25px; } #postPadding { height: 200px }</style> <div id="scroller"><div ' +
    'id="prePadding"></div><div id="stickyParent"> <div id="stickyChild"></div></div><div ' +
    'id="postPadding"></div></div>';
begin
  CheckOffsets(kPage, 100, ['stickyParent', 'stickyChild'], [50, 25]);
end;

{ three of them }
procedure StickyPositionTripleNestedDiv;
const
  kPage =
    '<style>#scroller { height: 200px; width: 100px; overflow-y: auto; } #prePadding { height: 50px; } ' +
    '#outmostSticky { position: sticky; top: 0; height: 100px; } #middleSticky { position: sticky; top: 0; ' +
    'height: 75px; } #innerSticky { position: sticky; top: 25px; height: 25px; } #postPadding { height: ' +
    '400px }</style> <div id="scroller"><div id="prePadding"></div><div id="outmostSticky"> <div ' +
    'id="middleSticky"><div id="innerSticky"></div></div></div> <div id="postPadding"></div></div>';
begin
  CheckOffsets(kPage, 100, ['outmostSticky', 'middleSticky', 'innerSticky'], [50, 0, 25]);
end;

{ the head of a table, with three places to which the page is scrolled }
procedure StickyPositionNestedStickyTable;
const
  kPage =
    '<style>table { border-collapse: collapse; } td, th { height: 25px; width: 25px; padding: 0; } #scroller ' +
    '{ height: 100px; width: 100px; overflow-y: auto; } #prePadding { height: 50px; } #stickyDiv { position: ' +
    'sticky; top: 0; height: 200px; } #stickyTh { position: sticky; top: 0; } #postPadding { height: 200px; ' +
    '}</style> <div id="scroller"><div id="prePadding"></div><div id="stickyDiv"> <table><thead><tr><th ' +
    'id="stickyTh"></th></tr></thead><tbody><tr><td> ' +
    '</td></tr><tr><td></td></tr><tr><td></td></tr><tr><td></td></tr></tbody> </table></div><div ' +
    'id="postPadding"></div></div>';
begin
  CheckOffsets(kPage, 150, ['stickyDiv', 'stickyTh'], [100, 0]);
  CheckOffsets(kPage, 275, ['stickyDiv', 'stickyTh'], [200, 25]);
  CheckOffsets(kPage, 350, ['stickyDiv', 'stickyTh'], [200, 100]);
end;

{ a table in the head of a table }
procedure StickyPositionComplexTableNesting;
const
  kPage =
    '<style>table { border-collapse: collapse; } td, th { height: 25px; width: 25px; padding: 0; } #scroller ' +
    '{ height: 100px; width: 100px; overflow-y: auto; } #prePadding { height: 50px; } #outerStickyTh { ' +
    'height: 50px; position: sticky; top: 0; } #innerStickyTh { position: sticky; top: 25px; } #postPadding ' +
    '{ height: 200px; }</style> <div id="scroller"><div id="prePadding"></div> <table><thead><tr><th ' +
    'id="outerStickyTh"><table><thead><tr> <th ' +
    'id="innerStickyTh"></th></tr></thead><tbody><tr><td></td></tr> ' +
    '</tbody></table></th></tr></thead><tbody><tr><td></td></tr><tr><td></td> ' +
    '</tr><tr><td></td></tr><tr><td></td></tr></tbody></table> <div id="postPadding"></div></div>';
begin
  CheckOffsets(kPage, 150, ['outerStickyTh', 'innerStickyTh'], [100, 25]);
end;

{ parts of a line, with one between them that sticks to nothing }
procedure StickyPositionNestedInlineElements;
const
  kPage =
    '<style>#scroller { width: 100px; height: 100px; overflow-y: scroll; } #paddingBefore { height: 50px; } ' +
    '#outerInline { display: inline; position: sticky; top: 0; } #unanchoredSticky { position: sticky; ' +
    'display: inline; } .inline {display: inline;} #innerInline { display: inline; position: sticky; top: ' +
    '25px; } #paddingAfter { height: 200px; }</style> <div id="scroller"> <div id="paddingBefore"></div> ' +
    '<div id="outerInline"> <div id="unanchoredSticky"> <div class="inline"> <div id="innerInline"></div> ' +
    '</div> </div> </div> <div id="paddingAfter"></div> </div>';
begin
  CheckOffsets(kPage, 50, ['outerInline', 'innerInline'], [0, 25]);
end;

{ the ones inside do not scroll with the box, but stick to the window }
procedure StickyPositionNestedFixedPos;
const
  kPage =
    '<style> ::-webkit-scrollbar { width: 0; height: 0; } body { margin: 0; } #scroller { height: 200px; ' +
    'width: 100px; overflow-y: auto; } #outerSticky { position: sticky; top: 0; height: 50px; } #fixedDiv { ' +
    'position: fixed; top: 0; left: 300px; height: 1000px; width: 100px; } #innerStickyTop { position: ' +
    'sticky; top: 25px; height: 25px; } #innerStickyBottom { position: sticky; bottom: 25px; height: 25px; } ' +
    '.padding { height: 600px; } </style> <div id="scroller"> <div id="outerSticky"> <div id="fixedDiv"> ' +
    '<div id="innerStickyTop"></div> <div class="padding"></div> <div id="innerStickyBottom"></div> </div> ' +
    '</div> <div class="padding"></div> </div> <div class="padding"></div>';
begin
  CheckOffsets(kPage, 100, ['outerSticky', 'innerStickyTop', 'innerStickyBottom'], [100, 25, -75]);
end;

{ --- how far it goes }

{ what is outside of the list's text must be counted too }
procedure MarkerContainerScrollableOverflowRect;
var
  Layers: TPaintLayerTree;
  Data: TObjectPaint;
begin
  LoadPage('<style>html { font-size: 16px; }</style><div id="target" style="display: list-item;">' +
    '<div style="overflow: hidden; line-height:100px;">hello</div></div>');
  Layers := TPaintLayerTree.Create(LayoutView, LayoutPage(LayoutView).Box);
  Data := PaintOf(BoxOf('target').FirstChild);
  EXPECT_TRUE((Data <> nil) and (Data.Fragment <> nil)
    and ((Data.Location.Top + ScrollableOverflowOf(Data.Fragment).Bottom).ToFloat >= 50), 'the line is that high');
  Layers.Free;
end;

{ how large all of it is, and whether there is something to scroll }
procedure CheckOverflow(const Expected: string; const Style, Content: UnicodeString; Scrolls: Boolean = True);
var
  Layers: TPaintLayerTree;
begin
  LoadPage('<style>#box { width: 100px; height: 80px; border: 5px solid; overflow: auto; }' +
    '#in { width: 20px; height: 200px; }</style><div id="box" style="' + Style + '">' + Content + '</div>');
  Layers := TPaintLayerTree.Create(LayoutView, LayoutPage(LayoutView).Box);
  EXPECT_EQ(Expected, Text(ScrollableOverflowOf(FragmentOf('box'))));
  EXPECT_EQ(Scrolls, ScrollsOverflow(FragmentOf('box')));
  Layers.Free;
end;

{ measured in Chromium with scrollWidth and scrollHeight }
procedure OverflowOfContent;
begin
  { it fits }
  CheckOverflow('5,5 100x80', '', '', False);
  CheckOverflow('5,5 100x200', '', '<div id="in"></div>');
  { the padding counts too }
  CheckOverflow('5,5 120x220', 'padding: 10px', '<div id="in"></div>');
  CheckOverflow('5,5 100x200', 'overflow: hidden', '<div id="in"></div>', False);
  CheckOverflow('5,5 100x200', 'visibility: hidden', '<div id="in"></div>', False);
  { to the left there is nothing to scroll to, but for text from right to left }
  CheckOverflow('5,5 100x200', '', '<div id="in" style="margin-left: -50px"></div>');
  CheckOverflow('-25,5 130x200', 'direction: rtl', '<div id="in" style="margin-right: 110px"></div>');
  CheckOverflow('5,5 100x400', '', '<div id="in" style="transform: scale(2); transform-origin: 0 0"></div>');
  { what is cut off within it does not count }
  CheckOverflow('5,5 100x80', '', '<div style="height: 30px; overflow: hidden"><div id="in"></div></div>', False);
  CheckOverflow('5,5 100x80', '', '<div style="height: 30px; contain: layout"><div id="in"></div></div>', False);
end;

procedure RegisterTests;
begin
  TEST('LayoutBoxBackgroundPaintLocationTest', 'ContentBoxClipZeroPadding', ContentBoxClipZeroPadding);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'AttachmentLocalContentBoxClipNonZeroPadding',
    AttachmentLocalContentBoxClipNonZeroPadding);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'NonLocalImage', NonLocalImage);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'LocalImageAndColor', LocalImageAndColor);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'LocalImageAndNonLocalClipPaddingColor',
    LocalImageAndNonLocalClipPaddingColor);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'LocalImageAndNonLocalClipContentColorNonZeroPadding',
    LocalImageAndNonLocalClipContentColorNonZeroPadding);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'BorderBoxClipColorNoBorder', BorderBoxClipColorNoBorder);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'BorderBoxClipColorSolidBorder', BorderBoxClipColorSolidBorder);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'BorderBoxClipColorTranslucentBorder',
    BorderBoxClipColorTranslucentBorder);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'BorderBoxClipColorDashedBorder', BorderBoxClipColorDashedBorder);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'ContentClipColorZeroPadding', ContentClipColorZeroPadding);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'ContentClipColorNonZeroPadding', ContentClipColorNonZeroPadding);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'TranslucentColorAndTranslucentBorder',
    TranslucentColorAndTranslucentBorder);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'LocalImageTranslucentColorAndTransparentBorder',
    LocalImageTranslucentColorAndTransparentBorder);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'InsetBoxShadow', InsetBoxShadow);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'OutsetBoxShadow', OutsetBoxShadow);
  TEST('LayoutBoxBackgroundPaintLocationTest', 'BorderImage', BorderImage);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionConstraints', StickyPositionConstraints);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionVerticalRLConstraints', StickyPositionVerticalRLConstraints);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionInlineConstraints', StickyPositionInlineConstraints);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionVerticalRLInlineConstraints',
    StickyPositionVerticalRLInlineConstraints);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionTransforms', StickyPositionTransforms);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionPercentageStyles', StickyPositionPercentageStyles);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionContainerIsScroller', StickyPositionContainerIsScroller);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionAnonymousContainer', StickyPositionAnonymousContainer);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionTableContainers', StickyPositionTableContainers);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionNested', StickyPositionNested);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionChildHasLargerTop', StickyPositionChildHasLargerTop);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionParentHasLargerTop', StickyPositionParentHasLargerTop);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionChildPushingOutsideParent',
    StickyPositionChildPushingOutsideParent);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionTripleNestedDiv', StickyPositionTripleNestedDiv);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionNestedStickyTable', StickyPositionNestedStickyTable);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionComplexTableNesting', StickyPositionComplexTableNesting);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionNestedInlineElements', StickyPositionNestedInlineElements);
  TEST('LayoutBoxModelObjectTest', 'StickyPositionNestedFixedPos', StickyPositionNestedFixedPos);
  TEST('LayoutBoxTest', 'MarkerContainerScrollableOverflowRect', MarkerContainerScrollableOverflowRect);
  TEST('ScrollableOverflow', 'OverflowOfContent', OverflowOfContent);
end;

end.
