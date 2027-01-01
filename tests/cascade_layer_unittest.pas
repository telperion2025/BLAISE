{ cascade_layer_unittest - after Chromium 150's third_party/blink/renderer/core/
  css/cascade_layer_test.cc. Copyright 2021 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit cascade_layer_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses blaise.testing, blink.atomic_string, blink.style_rule, blink.cascade_layer;

function Name(const Parts: array of UnicodeString): TLayerName;
var I: SizeInt;
begin
  Result := nil;
  SetLength(Result, Length(Parts));
  for I := 0 to High(Parts) do Result[I] := TAtomicString.Create(Parts[I]);
end;

function NewRoot: TCascadeLayer;
begin
  Result := TCascadeLayer.Create(TAtomicString.Create(''));
end;

{ layers in layers; one without a name is written as anonymous }
procedure CascadeLayerTest_Basic;
var Root, One: TCascadeLayer;
begin
  Root := NewRoot;
  One := Root.GetOrAddSubLayer(Name(['one']));
  One.GetOrAddSubLayer(Name(['two']));
  Root.GetOrAddSubLayer(Name(['three', 'four']));
  Root.GetOrAddSubLayer(Name(['']));
  Root.GetOrAddSubLayer(Name(['five']));
  EXPECT_EQ('one,one.two,three,three.four,(anonymous),five', Root.ToString);
end;

{ no layer is added twice }
procedure CascadeLayerTest_RepeatedGetOrAdd;
var Root: TCascadeLayer;
begin
  Root := NewRoot;
  Root.GetOrAddSubLayer(Name(['one', 'two']));
  Root.GetOrAddSubLayer(Name(['three']));
  Root.GetOrAddSubLayer(Name(['one'])).GetOrAddSubLayer(Name(['two']));
  Root.GetOrAddSubLayer(Name(['three']));
  EXPECT_EQ('one,one.two,three', Root.ToString);
end;

{ all layers without a name are different, and so are those of the same name in them }
procedure CascadeLayerTest_RepeatedGetOrAddAnonymous;
var Root, One, Anonymous: TCascadeLayer;
begin
  Root := NewRoot;
  Root.GetOrAddSubLayer(Name(['']));
  Root.GetOrAddSubLayer(Name(['']));
  One := Root.GetOrAddSubLayer(Name(['one']));
  Root.GetOrAddSubLayer(Name(['one', '']));
  Anonymous := One.GetOrAddSubLayer(Name(['']));
  Anonymous.GetOrAddSubLayer(Name(['two']));
  Root.GetOrAddSubLayer(Name(['one', '', 'two']));
  EXPECT_EQ('(anonymous),(anonymous),one,one.(anonymous),one.(anonymous),one.(anonymous).two,one.(anonymous),' +
    'one.(anonymous).two', Root.ToString);
end;

{ a layer that is added later stands where its parent is }
procedure CascadeLayerTest_LayerOrderNotInsertionOrder;
var Root: TCascadeLayer;
begin
  Root := NewRoot;
  Root.GetOrAddSubLayer(Name(['one']));
  Root.GetOrAddSubLayer(Name(['two']));
  Root.GetOrAddSubLayer(Name(['one', 'three']));
  EXPECT_EQ('one,one.three,two', Root.ToString);
end;

procedure RegisterTests;
begin
  TEST('CascadeLayerTest', 'Basic', CascadeLayerTest_Basic);
  TEST('CascadeLayerTest', 'RepeatedGetOrAdd', CascadeLayerTest_RepeatedGetOrAdd);
  TEST('CascadeLayerTest', 'RepeatedGetOrAddAnonymous', CascadeLayerTest_RepeatedGetOrAddAnonymous);
  TEST('CascadeLayerTest', 'LayerOrderNotInsertionOrder', CascadeLayerTest_LayerOrderNotInsertionOrder);
end;

end.
