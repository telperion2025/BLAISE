{ blink.paint_layer - which boxes are drawn as a whole, one after the other, and in which order. After Chromium 150's
  third_party/blink/renderer/core/paint/paint_layer.cc,
  third_party/blink/renderer/core/paint/paint_layer_stacking_node.cc and
  third_party/blink/renderer/core/paint/fragment_data.h. Copyright (C) 1998-1999 Netscape Communications Corporation,
  2003-2015 Apple Inc., Robert O'Callahan, David Baron, Christian Biesinger and others; Pascal version copyright (c)
  2026 telperion2025. LGPL 2.1 or later (LGPL 2 or later, see licences/lgpl-2.txt). What is different here:
  - There are only layers that draw themselves. One that only cuts off what overflows needs none here.
  - Everything is made anew for each picture of the page, so nothing has to be kept up to date.
  - No top layer, and nothing for scrolling. }
unit blink.paint_layer;

{$mode delphi}{$H+}

interface

uses
  blink.computed_style, blink.layout_geometry, blink.layout_object, blink.layout_result, blink.paint_property_nodes;

type
  TPaintLayer = class;

  { what is known of each box and inline while the page is drawn }
  TObjectPaint = class
  public
    LayoutObject: TLayoutObject;
    { nil for an inline, and for one that has not been laid out }
    Fragment: TPhysicalBoxFragment;
    { only for an inline: the box with its lines }
    Container: TPhysicalBoxFragment;
    { of its corner, in the box that it was placed in }
    Location: TPhysicalOffset;
    { the same in the space of State. For an inline it is that of Container }
    PaintOffset: TPhysicalOffset;
    { for itself, and for what is in it }
    State, Contents: TPropertyState;
    { as PaintOffset, but in the space of Contents }
    ContentsOffset: TPhysicalOffset;
    { did it get a place of its own, so that its offset starts anew? }
    HasOffsetTranslation: Boolean;
    { of blink.sticky_position: how far such a box is moved within the one that holds it, and with all around that }
    StickyBoxOffset, StickyContainerOffset: TPhysicalOffset;
    { without its own properties transform, rotate and so on }
    TransformBefore: TTransformNode;
    { nil if there is none }
    Effect, Filter, Mask, ClipPathMask: TEffectNode;
    { how much the masks can leave, and what clip-path leaves without a mask }
    MaskClip, ClipPathClip: TClipNode;
    { cuts off nothing, but what is in it is moved by Filter }
    FilterClip: TClipNode;
    { only of something in an svg: how it is moved, and what cuts off its content }
    Transform: TTransformNode;
    OverflowClip: TClipNode;
    Layer: TPaintLayer;
  end;

  TPaintLayers = array of TPaintLayer;

  TPaintLayer = class
  private
    FObject: TLayoutObject;
    FParent: TPaintLayer;
    FChildren: TPaintLayers;
    FChildCount: LongInt;
    FIsStacked, FIsStackingContext: Boolean;
    procedure Collect(Into: TPaintLayer);
  public
    { only of a stacking context. In the order in which they are drawn }
    Negative, Positive: TPaintLayers;
    { it is not drawn by itself, but by the one that Children has it from }
    NormalFlow: TPaintLayers;
    { one in it is mixed with what is behind it, and that must not be anything outside of this layer }
    HasNonIsolatedDescendantWithBlendMode: Boolean;
    { the boxes that such ones in it are placed against, if those are outside of this layer }
    AbsoluteContainer, FixedContainer: TLayoutObject;
    HasBackdropFilterDescendant: Boolean;
    { more than one layer, counting those that only cut off what overflows }
    HasSeveralInside: Boolean;
    property LayoutObject: TLayoutObject read FObject;
    property Parent: TPaintLayer read FParent;
    property IsStacked: Boolean read FIsStacked;
    property IsStackingContext: Boolean read FIsStackingContext;
  end;

  { of any box with a layer in Chromium, also of one that only cuts off what overflows }
  TLayerCount = record
    Around: ^TLayerCount;
    Layer: TPaintLayer;
    Children: LongInt;
    IsFirst: Boolean;
  end;
  PLayerCount = ^TLayerCount;

  { all of a page. The layout objects know theirs until this is freed }
  TPaintLayerTree = class
  private
    FObjects: array of TObjectPaint;
    FCount: LongInt;
    FLayers: TPaintLayers;
    FLayerCount: LongInt;
    FRoot: TPaintLayer;
    procedure Walk(Fragment: TPhysicalBoxFragment);
    procedure WalkSVG(Parent: TLayoutObject);
    procedure MakeLayers(AnObject: TLayoutObject; AParent: TPaintLayer; Around: PLayerCount);
    procedure MarkContainers(AnObject: TLayoutObject);
  public
    { Fragment is that of the whole page }
    constructor Create(View: TLayoutView; Fragment: TPhysicalBoxFragment);
    destructor Destroy; override;
    property Root: TPaintLayer read FRoot;
  end;

{ makes it if there is none yet }
function PaintOf(AnObject: TLayoutObject): TObjectPaint; inline;
function IsStackingContext(AnObject: TLayoutObject): Boolean;
{ will it be drawn after others, by its z-index? }
function IsStacked(AnObject: TLayoutObject): Boolean;
function Preserves3d(Style: TComputedStyle): Boolean;
{ is it not in the way of a click on what is behind it? }
function IsClickedThrough(Style: TComputedStyle): Boolean;
{ of a container in an svg or the svg: is something in it mixed with what is behind it, and nothing in between does it
  by itself first? }
function HasNonIsolatedBlending(Container: TLayoutObject): Boolean;

implementation

uses
  blink.svg_layout_data,
  blink.css_value, blink.css_value_keywords, blink.computed_style_constants, blink.layout_style;

type
  Kw = TCSSValueID;

var
  Current: TPaintLayerTree;

function PaintOf(AnObject: TLayoutObject): TObjectPaint;
begin
  Result := TObjectPaint(AnObject.PaintData);
end;

function NeedPaintOf(AnObject: TLayoutObject): TObjectPaint;
begin
  Result := TObjectPaint(AnObject.PaintData);
  if Result <> nil then
    Exit;
  Result := TObjectPaint.Create;
  Result.LayoutObject := AnObject;
  AnObject.PaintData := Result;
  if Current.FCount = Length(Current.FObjects) then
    SetLength(Current.FObjects, 2 * Current.FCount + 256);
  Current.FObjects[Current.FCount] := Result;
  Inc(Current.FCount);
end;

function Preserves3d(Style: TComputedStyle): Boolean;
begin
  Result := (Style.TransformStyle = Kw.kPreserve3d) and not HasGroupingProperty(Style)
    and Style.IsOverflowVisibleAlongBothAxes;
end;

function IsClickedThrough(Style: TComputedStyle): Boolean;
begin
  Result := (Style.Visibility <> Kw.kVisible) or (Style.PointerEvents = Kw.kNone);
end;

function WillChangeMakesStackingContext(Style: TComputedStyle): Boolean;
const
  kNames: array[0..19] of UnicodeString = ('opacity', 'transform', 'transform-style', 'perspective', 'translate',
    'rotate', 'scale', 'offset-path', 'offset-position', 'mask-image', '-webkit-mask-box-image-source', 'clip-path',
    '-webkit-box-reflect', 'filter', 'backdrop-filter', 'position', 'mix-blend-mode', 'isolation', 'contain',
    'view-transition-name');
var
  I: LongInt;
begin
  if (Style.WillChange = nil) or IsWordValue(Style.WillChange, Kw.kAuto) then
    Exit(False);
  for I := 0 to High(kNames) do
    if Style.HasWillChange(kNames[I]) then
      Exit(True);
  Result := Style.AllowsZIndex and Style.HasWillChange('z-index');
end;

function IsStackingContext(AnObject: TLayoutObject): Boolean;
var
  Style: TComputedStyle;
begin
  Style := AnObject.Style;
  Result := (Style.TransformStyle = Kw.kPreserve3d) or Style.ForcesStackingContext
    or (Style.StyleType = kPseudoIdBackdrop) or Style.HasTransformRelatedProperty or HasStackingGroupingProperty(Style)
    or (Style.Position = Kw.kFixed) or (Style.Position = Kw.kSticky)
    or WillChangeMakesStackingContext(Style)
    or AnObject.ShouldApplyLayoutContainment or AnObject.ShouldApplyPaintContainment;
end;

function IsStacked(AnObject: TLayoutObject): Boolean;
begin
  Result := (AnObject.Style.Position <> Kw.kStatic) or IsStackingContext(AnObject);
end;

function EffectiveZIndex(Layer: TPaintLayer): LongInt; inline;
begin
  Result := Layer.FObject.Style.EffectiveZIndex;
end;

function HasNonIsolatedBlending(Container: TLayoutObject): Boolean;
var
  Child: TLayoutObject;
begin
  Child := Container.FirstChild;
  while Child <> nil do
  begin
    if (Child.SVG <> nil) and not Child.SVG.IsHidden then
    begin
      if Child.Style.MixBlendMode <> Kw.kNormal then
        Exit(True);
      if Child.SVG.IsContainer and not HasGroupingProperty(Child.Style) and HasNonIsolatedBlending(Child) then
        Exit(True);
    end;
    Child := Child.NextSibling;
  end;
  Result := False;
end;

{ TPaintLayer }

{ a box with order, or an ancestor of it that is one }
function ItemWithOrder(Layer: TPaintLayer): TLayoutObject;
var
  Up: TLayoutObject;
begin
  Up := Layer.LayoutObject.Parent;
  if Up = nil then
    Exit(nil);
  if Up.IsFlexibleBox or Up.IsGrid then
    Exit(Layer.LayoutObject);
  if (Up.Parent <> nil) and (Up.Parent.IsFlexibleBox or Up.Parent.IsGrid) then
    Exit(Up);
  Result := nil;
end;

function OrderIsLess(First, Second: TPaintLayer): Boolean;
var
  A, B: TLayoutObject;
  OrderA, OrderB: LongInt;
begin
  A := ItemWithOrder(First);
  B := ItemWithOrder(Second);
  if (A = nil) or (B = nil) or (A.Parent <> B.Parent) then
    Exit(False);
  OrderA := 0;
  OrderB := 0;
  if (A <> First.LayoutObject) or not A.IsOutOfFlow then
    OrderA := A.Style.Order;
  if (B <> Second.LayoutObject) or not B.IsOutOfFlow then
    OrderB := B.Style.Order;
  Result := OrderA < OrderB;
end;

function ZIndexIsLess(First, Second: TPaintLayer): Boolean;
begin
  Result := EffectiveZIndex(First) < EffectiveZIndex(Second);
end;

type
  TIsLess = function(First, Second: TPaintLayer): Boolean;

{ those that are equal stay in their order }
procedure StableSort(var List: TPaintLayers; Count: LongInt; IsLess: TIsLess);
var
  Other: TPaintLayers;
  Width, Low_, Middle, High_, A, B, I: LongInt;
begin
  SetLength(Other, Count);
  Width := 1;
  while Width < Count do
  begin
    Low_ := 0;
    while Low_ < Count do
    begin
      Middle := Low_ + Width;
      if Middle > Count then
        Middle := Count;
      High_ := Middle + Width;
      if High_ > Count then
        High_ := Count;
      A := Low_;
      B := Middle;
      for I := Low_ to High_ - 1 do
        if (A < Middle) and ((B >= High_) or not IsLess(List[B], List[A])) then
        begin
          Other[I] := List[A];
          Inc(A);
        end
        else
        begin
          Other[I] := List[B];
          Inc(B);
        end;
      Low_ := High_;
    end;
    for I := 0 to Count - 1 do
      List[I] := Other[I];
    Width := 2 * Width;
  end;
end;

procedure TPaintLayer.Collect(Into: TPaintLayer);
var
  I: LongInt;
  Child: TPaintLayer;
begin
  StableSort(FChildren, FChildCount, OrderIsLess);
  for I := 0 to FChildCount - 1 do
  begin
    Child := FChildren[I];
    if Child.IsStacked then
      if EffectiveZIndex(Child) < 0 then
        Insert(Child, Into.Negative, Length(Into.Negative))
      else
        Insert(Child, Into.Positive, Length(Into.Positive))
    else
      Insert(Child, NormalFlow, Length(NormalFlow));
    if not Child.IsStackingContext then
      Child.Collect(Into);
  end;
end;

{ TPaintLayerTree }

constructor TPaintLayerTree.Create(View: TLayoutView; Fragment: TPhysicalBoxFragment);
var
  I: LongInt;
  Layer: TPaintLayer;
begin
  Current := Self;
  NeedPaintOf(View).Fragment := Fragment;
  Walk(Fragment);
  MakeLayers(View, nil, nil);
  for I := 0 to FLayerCount - 1 do
  begin
    Layer := FLayers[I];
    if not Layer.IsStackingContext then
      Continue;
    Layer.Collect(Layer);
    StableSort(Layer.Negative, Length(Layer.Negative), ZIndexIsLess);
    StableSort(Layer.Positive, Length(Layer.Positive), ZIndexIsLess);
  end;
  Current := nil;
end;

destructor TPaintLayerTree.Destroy;
var
  I: LongInt;
begin
  for I := 0 to FLayerCount - 1 do
    FLayers[I].Free;
  for I := 0 to FCount - 1 do
  begin
    FObjects[I].LayoutObject.PaintData := nil;
    FObjects[I].Free;
  end;
  inherited;
end;

{ finds out where each box was placed }
procedure TPaintLayerTree.Walk(Fragment: TPhysicalBoxFragment);

  procedure Add(Box: TPhysicalBoxFragment; const Location: TPhysicalOffset);
  var
    Data: TObjectPaint;
  begin
    if Box.LayoutObject = nil then
      Exit;
    Data := NeedPaintOf(Box.LayoutObject);
    { one that is drawn in several places belongs to the first }
    if Data.Fragment = nil then
    begin
      Data.Fragment := Box;
      Data.Location := Location;
    end;
    if Box.LayoutObject is TLayoutSVGRoot then
      WalkSVG(Box.LayoutObject)
    else
      Walk(Box);
  end;

var
  I: SizeInt;
  Item: TFragmentItem;
  Data: TObjectPaint;
begin
  for I := 0 to High(Fragment.Children) do
    if Fragment.Children[I].Fragment.IsBox then
      Add(TPhysicalBoxFragment(Fragment.Children[I].Fragment), Fragment.Children[I].Offset);
  if Fragment.Items = nil then
    Exit;
  for I := 0 to High(Fragment.Items.Items) do
  begin
    Item := Fragment.Items.Items[I];
    if Item.ItemType <> TFragmentItemType.kBox then
      Continue;
    if Item.LayoutObject.IsBox then
    begin
      if Item.Box <> nil then
        Add(Item.Box, Item.Rect.Offset);
    end
    else
    begin
      Data := NeedPaintOf(Item.LayoutObject);
      if Data.Container = nil then
        Data.Container := Fragment;
    end;
  end;
end;

procedure TPaintLayerTree.WalkSVG(Parent: TLayoutObject);
var
  Child: TLayoutObject;
  Data: TObjectPaint;
begin
  Child := Parent.FirstChild;
  while Child <> nil do
  begin
    { the letters have the style of what is around them }
    if (Child.SVG <> nil) and (Child.SVG.Kind <> TSVGKind.kInlineText) then
    begin
      Data := NeedPaintOf(Child);
      if Child.SVG.Kind <> TSVGKind.kForeignObject then
        WalkSVG(Child)
      else if Child.SVG.Content <> nil then
      begin
        Data.Fragment := TPhysicalBoxFragment(Child.SVG.Content);
        Data.Location := Child.SVG.Location;
        Walk(Data.Fragment);
      end;
    end;
    Child := Child.NextSibling;
  end;
end;

{ tells all layers between AnObject and the box that it is placed against }
procedure TPaintLayerTree.MarkContainers(AnObject: TLayoutObject);
var
  Container, Up: TLayoutObject;
  Layer: TPaintLayer;
begin
  Container := AnObject.Container;
  Up := AnObject;
  while (Up <> nil) and (Up <> Container) do
  begin
    Layer := nil;
    if Up.PaintData <> nil then
      Layer := PaintOf(Up).Layer;
    if (Layer <> nil) and (Up <> AnObject) then
      if AnObject.Style.Position = Kw.kFixed then
        Layer.FixedContainer := Container
      else
        Layer.AbsoluteContainer := Container;
    Up := Up.Parent;
  end;
end;

{ a layer in the one that Around counts for }
procedure CountLayer(Around: PLayerCount; Layer: TPaintLayer; out Count: TLayerCount);
begin
  Count.Around := Around;
  Count.Layer := Layer;
  Count.Children := 0;
  Count.IsFirst := False;
  if Around = nil then
    Exit;
  Inc(Around.Children);
  Count.IsFirst := Around.Children = 1;
  if (Around.Children = 2) and (Around.Layer <> nil) then
    Around.Layer.HasSeveralInside := True;
  if Around.IsFirst and (Around.Around.Layer <> nil) then
    Around.Around.Layer.HasSeveralInside := True;
end;

procedure TPaintLayerTree.MakeLayers(AnObject: TLayoutObject; AParent: TPaintLayer; Around: PLayerCount);
var
  Layer, Up: TPaintLayer;
  Child: TLayoutObject;
  Style: TComputedStyle;
  IsInSVG, HasBlending, HasLayer: Boolean;
  Count: TLayerCount;
begin
  Style := AnObject.Style;
  { what is in an svg is drawn with it, in the order that it has there }
  IsInSVG := (AnObject.SVG <> nil) and (AnObject.SVG.Kind <> TSVGKind.kRoot);
  HasBlending := (AnObject.SVG <> nil) and (AnObject.SVG.Kind = TSVGKind.kRoot) and HasNonIsolatedBlending(AnObject);
  if IsInSVG then
    HasLayer := AnObject.SVG.Kind = TSVGKind.kForeignObject
  else
    HasLayer := (AParent = nil)
      or AnObject.IsBox and (IsStacked(AnObject) or (Style.BackfaceVisibility = Kw.kHidden))
      or AnObject.IsLayoutInline and (HasGroupingProperty(Style) or (Style.Position <> Kw.kStatic));
  if HasLayer then
  begin
    Layer := TPaintLayer.Create;
    if FLayerCount = Length(FLayers) then
      SetLength(FLayers, 2 * FLayerCount + 16);
    FLayers[FLayerCount] := Layer;
    Inc(FLayerCount);
    Layer.FObject := AnObject;
    Layer.FParent := AParent;
    Layer.FIsStacked := (AParent = nil) or IsStacked(AnObject);
    Layer.FIsStackingContext := (AParent = nil) or IsStackingContext(AnObject) or IsInSVG;
    NeedPaintOf(AnObject).Layer := Layer;
    CountLayer(Around, Layer, Count);
    Around := @Count;
    if AParent = nil then
      FRoot := Layer
    else if not IsInSVG then
    begin
      if AParent.FChildCount = Length(AParent.FChildren) then
        SetLength(AParent.FChildren, 2 * AParent.FChildCount + 4);
      AParent.FChildren[AParent.FChildCount] := Layer;
      Inc(AParent.FChildCount);
    end;
    if (Style.MixBlendMode <> Kw.kNormal) and not IsInSVG then
    begin
      Up := AParent;
      while Up <> nil do
      begin
        Up.HasNonIsolatedDescendantWithBlendMode := True;
        if Up.IsStackingContext then
          Break;
        Up := Up.FParent;
      end;
    end;
    if Style.HasBackdropFilter then
    begin
      Up := AParent;
      while Up <> nil do
      begin
        Up.HasBackdropFilterDescendant := True;
        Up := Up.FParent;
      end;
    end;
    if AnObject.IsOutOfFlow then
      MarkContainers(AnObject);
    AParent := Layer;
  end
  else if AnObject.IsBox and not IsInSVG and AnObject.HasNonVisibleOverflow then
  begin
    CountLayer(Around, nil, Count);
    Around := @Count;
  end;
  if HasBlending then
  begin
    Up := AParent;
    while Up <> nil do
    begin
      Up.HasNonIsolatedDescendantWithBlendMode := True;
      if Up.IsStackingContext then
        Break;
      Up := Up.FParent;
    end;
  end;
  Child := AnObject.FirstChild;
  while Child <> nil do
  begin
    if not Child.IsText then
      MakeLayers(Child, AParent, Around);
    Child := Child.NextSibling;
  end;
end;

end.
