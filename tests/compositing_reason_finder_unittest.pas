{ compositing_reason_finder_unittest - after Chromium 150's
  third_party/blink/renderer/core/paint/compositing/compositing_reason_finder_test.cc. Copyright 2016 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
  Not here: tests for animations, anchors, pages from elsewhere, scrolling beyond the end, and for
  BackfaceVisibilityInterop, which is off in Chromium 150. }
unit compositing_reason_finder_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  blaise.testing, layout_test_page, blink.block_node, blink.compositing_reason_finder, blink.layout_object,
  blink.paint_layer, blink.paint_property_nodes;

var
  Layers: TPaintLayerTree;

{ the page, laid out, with its paint layers }
procedure Load(const Html: UnicodeString);
begin
  LoadPage(Html);
  Layers.Free;
  Layers := TPaintLayerTree.Create(LayoutView, LayoutPage(LayoutView).Box);
end;

{ why this element should get a layer of its own on the graphics card }
procedure Check(Expected: TCompositingReasons; AnObject: TLayoutObject);
begin
  EXPECT_TRUE(DirectCompositingReasons(AnObject) = Expected);
end;

procedure Done;
begin
  Layers.Free;
  Layers := nil;
end;

{ it does nothing, but authors use it to ask for a layer }
procedure PromoteTrivial3D;
begin
  Load('<div id=target style="width: 100px; height: 100px; transform: translateZ(0)"></div>');
  Check([kTrivial3DTransformReason], BoxOf('target'));
  Done;
end;

{ here it is really moved towards the viewer }
procedure PromoteNonTrivial3D;
begin
  Load('<div id=target style="width: 100px; height: 100px; transform: translateZ(1px)"></div>');
  Check([k3DTransformReason], BoxOf('target'));
  Done;
end;

{ a sticky box needs an edge at which it stays }
procedure OnlyAnchoredStickyPositionPromoted;
begin
  Load('<style>.scroller {contain: paint; width: 400px; height: 400px; overflow: auto; will-change: transform;}' +
    '.sticky { position: sticky; width: 10px; height: 10px;}</style>' +
    '<div class=scroller>' +
    '<div id=sticky-top class=sticky style="top: 0px;"></div>' +
    '<div id=sticky-no-anchor class=sticky></div>' +
    '<div style="height: 2000px;"></div></div>');
  Check([kStickyPositionReason], BoxOf('sticky-top'));
  Check([], BoxOf('sticky-no-anchor'));
  Done;
end;

{ and something that scrolls below it }
procedure OnlyScrollingStickyPositionPromoted;
begin
  Load('<style>.scroller { width: 400px; height: 400px; overflow: auto; will-change: transform; }' +
    '.sticky { position: sticky; top: 0; width: 10px; height: 10px; }' +
    '.overflow-hidden { width: 400px; height: 400px; overflow: hidden; will-change: transform; }</style>' +
    '<div class=scroller><div id=sticky-scrolling class=sticky></div><div style="height: 2000px;"></div></div>' +
    '<div class=scroller><div id=sticky-no-scrolling class=sticky></div></div>' +
    '<div class=overflow-hidden><div id=overflow-hidden-scrolling class=sticky></div>' +
    '<div style="height: 2000px;"></div></div>' +
    '<div class=overflow-hidden><div id=overflow-hidden-no-scrolling class=sticky></div></div>' +
    '<div style="position: fixed"><div id=under-fixed class=sticky></div></div>');
  Check([kStickyPositionReason], BoxOf('sticky-scrolling'));
  Check([], BoxOf('sticky-no-scrolling'));
  Check([kStickyPositionReason], BoxOf('overflow-hidden-scrolling'));
  Check([], BoxOf('overflow-hidden-no-scrolling'));
  Check([], BoxOf('under-fixed'));
  Done;
end;

{ the text element gets the layer, and not the text in it }
procedure CompositedSVGText;
var
  Text: TLayoutObject;
begin
  Load('<svg><text id=text style="will-change: opacity">Text</text></svg>');
  Text := BoxOf('text');
  Check([kWillChangeOpacityReason], Text);
  EXPECT_TRUE(Text.FirstChild.IsText);
  Check([], Text.FirstChild);
  Done;
end;

{ a promise that it will scroll is no reason }
procedure WillChangeScrollPosition;
begin
  Load('<div id=target style="width: 100px; height: 100px; overflow: scroll; will-change: scroll-position">' +
    '<div style="height: 2000px"></div></div>');
  Check([], BoxOf('target'));
  Done;
end;

procedure RegisterTests;
begin
  TEST('CompositingReasonFinderTest', 'PromoteTrivial3D', PromoteTrivial3D);
  TEST('CompositingReasonFinderTest', 'PromoteNonTrivial3D', PromoteNonTrivial3D);
  TEST('CompositingReasonFinderTest', 'OnlyAnchoredStickyPositionPromoted', OnlyAnchoredStickyPositionPromoted);
  TEST('CompositingReasonFinderTest', 'OnlyScrollingStickyPositionPromoted', OnlyScrollingStickyPositionPromoted);
  TEST('CompositingReasonFinderTest', 'CompositedSVGText', CompositedSVGText);
  TEST('CompositingReasonFinderTest', 'WillChangeScrollPosition', WillChangeScrollPosition);
end;

end.
