{ blink.svg_layout_data - what is known of where things are in an svg. After the fields of the classes in Chromium 150's
  third_party/blink/renderer/core/layout/svg/. Copyright (C) 2004-2008 Nikolas Zimmermann, 2004-2010 Rob Buis, 2005,
  2006 Apple Inc., 2009 Google Inc., 2011, 2012 Research In Motion Limited, 2012, 2014 Intel Corporation and others.
  Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - It is one record of facts for all sorts of them, and not a class for each. blink.svg_layout fills it in. }
unit blink.svg_layout_data;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  gfx.geometry, blink.image_resource, blink.layout_geometry, skia.path, blink.affine_transform, blink.dom, blink.heap,
  blink.svg_marker_data, blink.svg_view_spec, blink.font;

type
  { what an object in an svg is }
  TSVGKind = (
    { a g, a, switch or use }
    kContainer,
    { an svg within another one, or a symbol that is used }
    kViewportContainer,
    { it is not drawn: defs, or a symbol }
    kHiddenContainer,
    { not drawn either, but others ask for them }
    kClipper, kMasker, kMarker, kPattern, kGradient, kFilter,
    kShape, kImage, kForeignObject, kText,
    { in a text: a tspan, textPath or a, and the letters themselves }
    kInline, kInlineText,
    { the svg in a page }
    kRoot);
  TSVGKinds = set of TSVGKind;

  { not looked at yet, just being looked at, there is none, or there is one }
  TSVGCycleState = (kUnknown, kChecking, kNone, kFound);

  { kinds of shapes, as some can be drawn quicker }
  TSVGGeometry = (kEmpty, kPath, kLine, kRectangle, kRoundedRectangle, kEllipse, kCircle);

  TSVGLayoutData = class(TGarbageCollected)
  public
    Kind: TSVGKind;
    { the use that this stands for, if it is what that names }
    UseElement: TElement;

    { --- from here on it is found out by the layout }
    IsLaidOut, IsInLayout: Boolean;
    { does a resource need itself, by way of others? }
    Cycle: TSVGCycleState;
    { of the property transform, with x and y of a use }
    LocalTransform: TAffineTransform;
    { with the view box also: from what is in it to its parent. Of the root it is to its border box }
    ToParent: TAffineTransform;
    { of a container that is empty this is wrong, and of a shape that cannot be seen }
    HasBox: Boolean;
    { without and with lines and markers }
    ObjectBox, DecoratedBox: TRectF;
    { of the root, of one within it, of a marker and of a foreignObject. In its parent }
    Viewport: TRectF;
    { empty without one }
    ViewBox: TRectF;
    { there is one, but it is empty: then nothing is drawn }
    HasEmptyViewBox: Boolean;

    { --- shapes }
    Geometry: TSVGGeometry;
    { the outline without its line }
    Path: TSkPath;
    Markers: TSVGMarkerPositions;
    { of the shape, or of the text }
    StrokeWidth: Single;
    { what lengths of dashes are multiplied by }
    DashScale: Single;
    { vector-effect: non-scaling-stroke: from here to the page, without zoom, and the path there }
    HasNonScalingStroke: Boolean;
    NonScalingTransform: TAffineTransform;
    NonScalingPath: TSkPath;

    { --- of the root of a file that is shown as a picture }
    IsInImage: Boolean;
    { of any root: the box that it was laid out for last, if doing that again would change nothing }
    LaidOutFor: TGarbageCollected;
    { which part of it is asked for. nil for all }
    View: TSVGViewSpec;

    { --- of an image, nil if there is none }
    Image: TImageResource;
    { of a foreignObject and of a text: a TPhysicalBoxFragment, and where it is }
    Content: TGarbageCollected;
    Location: TPhysicalOffset;

    { --- of a text and all in it: letters are shaped as large as they are on the screen, and then made as much smaller
      as this says }
    ScaledFont: TFont;
    ScalingFactor: Single;
    constructor Create(AKind: TSVGKind);
    procedure Trace(Visitor: TVisitor); override;
    function IsContainer: Boolean;
    { it and what is in it are not drawn where they are }
    function IsHidden: Boolean;
    function IsText: Boolean;
  end;

const
  { what others name with url() }
  kSVGResourceKinds = [TSVGKind.kClipper, TSVGKind.kMasker, TSVGKind.kMarker, TSVGKind.kPattern, TSVGKind.kGradient,
    TSVGKind.kFilter];

implementation

constructor TSVGLayoutData.Create(AKind: TSVGKind);
begin
  { until a layout has said something else }
  Kind := AKind;
  DashScale := 1;
  ScalingFactor := 1;
  LocalTransform := TAffineTransform.Identity;
  ToParent := LocalTransform;
  NonScalingTransform := LocalTransform;
end;

procedure TSVGLayoutData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(UseElement);
  Visitor.Trace(LaidOutFor);
  Visitor.Trace(View);
  Visitor.Trace(Image);
  Visitor.Trace(Content);
  Visitor.Trace(ScaledFont);
end;

function TSVGLayoutData.IsContainer: Boolean;
begin
  { the order of the kinds matters here }
  Result := (Kind <= TSVGKind.kFilter) or (Kind = TSVGKind.kRoot);
end;

function TSVGLayoutData.IsText: Boolean;
begin
  Result := Kind in [TSVGKind.kText, TSVGKind.kInline, TSVGKind.kInlineText];
end;

function TSVGLayoutData.IsHidden: Boolean;
begin
  Result := (Kind = TSVGKind.kHiddenContainer) or (Kind in kSVGResourceKinds);
end;

end.
