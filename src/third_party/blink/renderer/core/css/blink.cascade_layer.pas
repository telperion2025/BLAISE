{ blink.cascade_layer - the layers of @layer, and which comes before which. After
  Chromium 150's third_party/blink/renderer/core/css/cascade_layer.* and
  cascade_layer_map.*. Copyright 2021 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.cascade_layer;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.heap, blink.vector, blink.hash_map, blink.atomic_string, blink.style_rule;

const
  { of rules that are in no layer: they win over those that are }
  kImplicitOuterLayerOrder = High(Word);

type
  { of one style sheet, or, in a map, of all }
  TCascadeLayer = class(TGarbageCollected)
  private
    FName: TAtomicString;
    FSubLayers: TVector<TCascadeLayer>;
  public
    constructor Create(const Name: TAtomicString);
    procedure Trace(Visitor: TVisitor); override;
    { each time a new one, if the name is empty }
    function GetOrAddSubLayer(const Name: TLayerName): TCascadeLayer;
    { names with commas between them, for tests }
    function ToString: UnicodeString; reintroduce;
    property Name: TAtomicString read FName;
    property SubLayers: TVector<TCascadeLayer> read FSubLayers;
  end;

  TCascadeLayerMap = class(TGarbageCollected)
  private
    FRoot: TCascadeLayer;
    FOrder: THashMap<TCascadeLayer, Word>;
  public
    { Roots: the outer layer of each style sheet, in their order. Those of the same name are one }
    constructor Create(const Roots: TVector<TCascadeLayer>);
    procedure Trace(Visitor: TVisitor); override;
    { nil is no layer. What is higher wins, but for what is !important }
    function GetLayerOrder(Layer: TCascadeLayer): Word;
    property Root: TCascadeLayer read FRoot;
  end;

implementation

constructor TCascadeLayer.Create(const Name: TAtomicString);
begin
  FName := Name;
end;

procedure TCascadeLayer.Trace(Visitor: TVisitor);
begin
  TraceVector<TCascadeLayer>(Visitor, FSubLayers);
end;

{ Name may have several parts, a.b.c. A part without a name always makes a new layer. }
function TCascadeLayer.GetOrAddSubLayer(const Name: TLayerName): TCascadeLayer;
var
  Part: TAtomicString;
  Layer, Found: TCascadeLayer;
begin
  Result := Self;
  for Part in Name do
  begin
    Found := nil;
    if not Part.IsEmpty then
      for Layer in Result.FSubLayers do
        if Layer.FName = Part then Found := Layer;
    if Found = nil then
    begin
      Found := TCascadeLayer.Create(Part);
      Result.FSubLayers.PushBack(Found);
    end;
    Result := Found;
  end;
end;

{ For the tests: all layers in it, separated by commas. }
function TCascadeLayer.ToString: UnicodeString;

  procedure Add(Layer: TCascadeLayer; const Prefix: UnicodeString);
  var
    Sub: TCascadeLayer;
    Name: UnicodeString;
  begin
    for Sub in Layer.FSubLayers do
    begin
      if Sub.FName.IsEmpty then Name := Prefix + '(anonymous)'
      else Name := Prefix + UnicodeString(Sub.FName);
      if Result <> '' then Result := Result + ',';
      Result := Result + Name;
      Add(Sub, Name + '.');
    end;
  end;

begin
  Result := '';
  Add(Self, '');
end;

{ --- TCascadeLayerMap }

{ Every style sheet has its own tree of layers. Here they become one, and each layer gets its number: what comes later
  wins, and what is in no layer wins over all. }
constructor TCascadeLayerMap.Create(const Roots: TVector<TCascadeLayer>);
type
  TLayers = THashMap<TCascadeLayer, TCascadeLayer>;
var
  { from those of the sheets to those of the map }
  Canonical: TLayers;
  Order: THashMap<TCascadeLayer, Word>;
  Next: Word;
  Layer: TCascadeLayer;
  Entry: TLayers.PEntry;

  procedure AddLayers(Target, Source: TCascadeLayer);
  var
    Sub: TCascadeLayer;
    Name: TLayerName;
  begin
    Canonical.Set_(Source, Target);
    for Sub in Source.SubLayers do
    begin
      Name := [Sub.Name];
      AddLayers(Target.GetOrAddSubLayer(Name), Sub);
    end;
  end;

  { a layer comes after those within it }
  procedure ComputeOrder(Layer: TCascadeLayer);
  var Sub: TCascadeLayer;
  begin
    for Sub in Layer.SubLayers do ComputeOrder(Sub);
    Order.Set_(Layer, Next);
    Inc(Next);
  end;

begin
  FRoot := TCascadeLayer.Create(TAtomicString.Create(''));
  for Layer in Roots do
    if Layer <> nil then AddLayers(FRoot, Layer);
  Next := 0;
  ComputeOrder(FRoot);
  Order.Set_(FRoot, kImplicitOuterLayerOrder);
  for Entry in Canonical do FOrder.Set_(Entry.Key, Order.At(Entry.Value));
end;

procedure TCascadeLayerMap.Trace(Visitor: TVisitor);
var Entry: THashMap<TCascadeLayer, Word>.PEntry;
begin
  Visitor.Trace(FRoot);
  for Entry in FOrder do Visitor.Trace(Entry.Key);
end;

{ For rules in no layer Layer is nil. }
function TCascadeLayerMap.GetLayerOrder(Layer: TCascadeLayer): Word;
begin
  if Layer = nil then Result := kImplicitOuterLayerOrder else Result := FOrder.At(Layer);
end;

end.
