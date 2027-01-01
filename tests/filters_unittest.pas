{ filters_unittest - after Chromium 150's cc/paint/filter_operations_unittest.cc and
  third_party/blink/renderer/platform/graphics/filters/fe_composite_test.cc, with tests of our own for what goes
  through a filter and for what is seen behind a layer. Copyright 2013, 2016 The Chromium Authors. Pascal version
  copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  Left out: all with MapRectReverse and with a matrix, which are not needed here, offsets, zoom and brightness that
  saturates, which no web page asks for, SaveAndRestore and ToString, and Blend..., which is for animations.
  FETurbulenceTest asks for a size that is not kept here; ImageFilterBuilderTest for the kinds of the steps in a
  filter }
unit filters_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blink.compositor_filter_operations, blink.filter_effect, gfx.geometry, skia.blend_mode,
  skia.canvas, skia.color, skia.effect_shaders, skia.image_filter_types, skia.image_filters, skia.image,
  skia.matrix, skia.paint, skia.path, skia.pixmap, skia.rect, skia.shader;

{ --- FilterOperationsTest }

{ as text, so that a failure shows all four numbers }
procedure ExpectRect(X, Y, Width, Height: LongInt; const R: TRect);
begin
  EXPECT_EQ(Format('%d,%d %dx%d', [X, Y, Width, Height]), Format('%d,%d %dx%d', [R.X, R.Y, R.Width, R.Height]));
end;

{ a list with one filter that was made elsewhere }
function ReferenceTo(const Filter: ISkImageFilter): ICompositorFilters;
begin
  Result := MakeCompositorFilters;
  Result.AppendReference(Filter);
end;

{ a blur reaches three times its size to each side }
procedure MapRectBlur;
var
  Filters: ICompositorFilters;
begin
  Filters := MakeCompositorFilters;
  Filters.Append(kFilterBlur, 20);
  ExpectRect(-60, -60, 130, 130, Filters.MapRect(TRect.Create(0, 0, 10, 10)));
end;

{ so large that whole numbers would overflow }
procedure MapRectBlurOverflow;
var
  Filters: ICompositorFilters;
begin
  Filters := MakeCompositorFilters;
  Filters.Append(kFilterBlur, 2e9);
  EXPECT_TRUE(Filters.MapRect(TRect.Create(0, 0, 10, 10)).Width > 0, 'as wide as can be');
end;

{ the shadow is moved and blurred, and the thing itself is there too }
procedure MapRectDropShadowReferenceFilter;
begin
  ExpectRect(-9, -19, 34, 64, ReferenceTo(SkMakeDropShadowFilter(3, 8, 4, 9, TSkColor4f.Create(0, 0, 0, 1), False,
    nil)).MapRect(TRect.Create(0, 0, 10, 10)));
end;

procedure MapRectOffsetReferenceFilter;
begin
  ExpectRect(30, 40, 10, 10, ReferenceTo(SkMakeOffsetFilter(30, 40, nil)).MapRect(TRect.Create(0, 0, 10, 10)));
end;

{ the order of the filters matters }
procedure MapRectCombineNonCommutative;
var
  Filters: ICompositorFilters;
begin
  { moved by 100, and then all twice as large }
  Filters := ReferenceTo(SkMakeOffsetFilter(100, 100, nil));
  Filters.AppendReference(SkMakeMatrixFilter(TSkMatrix.Scale(2, 2), TSkSampling.Make(kSkFilterNearest), nil));
  ExpectRect(200, 200, 20, 20, Filters.MapRect(TRect.Create(0, 0, 10, 10)));
end;

{ no filter leaves all as it is }
procedure MapRectNullReferenceFilter;
begin
  ExpectRect(0, 0, 10, 10, ReferenceTo(nil).MapRect(TRect.Create(0, 0, 10, 10)));
end;

{ what a shadow at 3, 8 needs, with this much blur }
function MapRectOfShadow(Amount: Single): TRect;
var
  Filters: ICompositorFilters;
begin
  Filters := MakeCompositorFilters;
  Filters.AppendDropShadow(TPoint.Create(3, 8), Amount, TSkColor4f.Create(0, 0, 0, 0));
  Result := Filters.MapRect(TRect.Create(0, 0, 10, 10));
end;

procedure MapRectDropShadow;
begin
  ExpectRect(-57, -52, 130, 130, MapRectOfShadow(20));
end;

{ what the shadow is of is still drawn }
procedure MapRectDropShadowDoesNotContract;
begin
  ExpectRect(0, 0, 13, 18, MapRectOfShadow(0));
end;

{ two copies, far apart to both sides: the width must not turn negative }
procedure MapRectTypeConversionDoesNotOverflow;
const
  kFar = 1431655765.0;
var
  R: TRect;
begin
  R := ReferenceTo(SkMakeBlendFilter(kSkBlendSrcOver, SkMakeOffsetFilter(-kFar, -kFar, nil),
    SkMakeOffsetFilter(kFar, kFar, nil))).MapRect(TRect.Create(-10, -10, 20, 20));
  EXPECT_TRUE((R.Width > 0) and (R.Height > 0), 'it has a size');
end;

{ --- FECompositeTest }

type
  { goes there, whatever the filter is for }
  TFixedEffect = class(TFilterEffect)
  protected
    function MapInputs(const R: TRectF): TRectF; override;
  end;

  { what is left of the two inputs of a step }
  TExpected = (kIntersection, kInput1, kInput2, kUnion, kEmpty);

function TFixedEffect.MapInputs(const R: TRectF): TRectF;
begin
  Result := TRectF.Create(50, -50, 100, 100);
end;

{ empty ones count as equal, wherever they are }
procedure ExpectRectF(const Expected, R: TRectF);
begin
  if Expected.IsEmpty then
    EXPECT_TRUE(R.IsEmpty, 'nothing is left')
  else
    EXPECT_EQ(Format('%g,%g %gx%g', [Expected.X, Expected.Y, Expected.Width, Expected.Height]),
      Format('%g,%g %gx%g', [R.X, R.Y, R.Width, R.Height]));
end;

{ a step that puts two pictures together: the first always at one place, the second is what comes in }
function MakeComposite(Filter: TFilter; Kind: TCompositeOperator; K1, K2, K3, K4: Single): TFEComposite;
var
  K: TSkFour;
  Input: TFilterEffect;
begin
  K[0] := K1;
  K[1] := K2;
  K[2] := K3;
  K[3] := K4;
  { without a limit, so that only the way they are put together counts }
  Result := TFEComposite.Create(Filter, Kind, K);
  Result.ClipsToBounds := False;
  Input := TFixedEffect.Create(Filter);
  Input.ClipsToBounds := False;
  Result.AddInput(Input);
  Input := TFilterEffect.Create(Filter);
  Input.ClipsToBounds := False;
  Result.AddInput(Input);
end;

{ for three sizes of the second picture }
procedure CheckComposite(Expected: TExpected; Kind: TCompositeOperator; K1: Single = 0; K2: Single = 0;
  K3: Single = 0; K4: Single = 0);
const
  { of nothing, of 50 by 50 and of 200 by 200 pixels }
  kExpected: array[TExpected, 0..2, 0..3] of Single = (
    ((0, 0, 0, 0), (0, 0, 0, 0), (50, 0, 100, 50)),
    ((50, -50, 100, 100), (50, -50, 100, 100), (50, -50, 100, 100)),
    ((0, 0, 0, 0), (0, 0, 50, 50), (0, 0, 200, 200)),
    ((50, -50, 100, 100), (0, -50, 150, 100), (0, -50, 200, 250)),
    ((0, 0, 0, 0), (0, 0, 0, 0), (0, 0, 0, 0)));
  kSizes: array[0..2] of Single = (0, 50, 200);
var
  Filter: TFilter;
  Composite: TFEComposite;
  I: LongInt;
begin
  { large, so that it cuts nothing off }
  Filter := TFilter.Create(TRectF.Create(0, 0, 0, 0), TRectF.Create(-10000, -10000, 20000, 20000), 1, False);
  Composite := MakeComposite(Filter, Kind, K1, K2, K3, K4);
  for I := 0 to 2 do
    ExpectRectF(TRectF.Create(kExpected[Expected, I, 0], kExpected[Expected, I, 1], kExpected[Expected, I, 2],
      kExpected[Expected, I, 3]), Composite.MapRect(TRectF.Create(0, 0, kSizes[I], kSizes[I])));
  Filter.Free;
end;

{ only where both are }
procedure MapRectIn;
begin
  CheckComposite(kIntersection, kCompositeIn);
end;

{ only where the second one is }
procedure MapRectATop;
begin
  CheckComposite(kInput2, kCompositeAtop);
end;

{ wherever one of them is }
procedure MapRectOtherOperators;
begin
  CheckComposite(kUnion, kCompositeOver);
  CheckComposite(kUnion, kCompositeOut);
  CheckComposite(kUnion, kCompositeXor);
  CheckComposite(kUnion, kCompositeLighter);
end;

{ the four numbers are for both together, the first, the second, and for everywhere }
procedure MapRectArithmetic;
begin
  { nothing at all }
  CheckComposite(kEmpty, kCompositeArithmetic, 0, 0, 0, 0);
  { the last number colours even what is empty }
  CheckComposite(kUnion, kCompositeArithmetic, 0, 0, 0, 1);
  CheckComposite(kInput2, kCompositeArithmetic, 0, 0, 1, 0);
  CheckComposite(kUnion, kCompositeArithmetic, 0, 0, 1, 1);
  CheckComposite(kInput1, kCompositeArithmetic, 0, 1, 0, 0);
  CheckComposite(kUnion, kCompositeArithmetic, 0, 1, 0, 1);
  CheckComposite(kUnion, kCompositeArithmetic, 0, 1, 1, 0);
  CheckComposite(kUnion, kCompositeArithmetic, 0, 1, 1, 1);
  CheckComposite(kIntersection, kCompositeArithmetic, 1, 0, 0, 0);
  CheckComposite(kUnion, kCompositeArithmetic, 1, 0, 0, 1);
  CheckComposite(kInput2, kCompositeArithmetic, 1, 0, 1, 0);
  CheckComposite(kUnion, kCompositeArithmetic, 1, 0, 1, 1);
  CheckComposite(kInput1, kCompositeArithmetic, 1, 1, 0, 0);
  CheckComposite(kUnion, kCompositeArithmetic, 1, 1, 0, 1);
  CheckComposite(kUnion, kCompositeArithmetic, 1, 1, 1, 0);
  CheckComposite(kUnion, kCompositeArithmetic, 1, 1, 1, 1);
end;

{ with a fourth number it is all of the step's own rectangle }
procedure MapRectArithmeticK4Clipped;
var
  Filter: TFilter;
  Composite: TFEComposite;
  Bounds: TRectF;
begin
  Filter := TFilter.Create(TRectF.Create(0, 0, 0, 0), TRectF.Create(-10000, -10000, 20000, 20000), 1, False);
  Composite := MakeComposite(Filter, kCompositeArithmetic, 1, 1, 1, 1);
  Composite.ClipsToBounds := True;
  Bounds := TRectF.Create(222, 333, 444, 555);
  Composite.Subregion := Bounds;
  ExpectRectF(Bounds, Composite.MapRect(TRectF.Create(0, 0, 0, 0)));
  ExpectRectF(Bounds, Composite.MapRect(TRectF.Create(100, 200, 300, 400)));
  Filter.Free;
end;

{ --- what is drawn }

function Opaque(Red, Green, Blue: Single): TSkPaint;
begin
  Result := Default(TSkPaint);
  Initialize(Result);
  Result.Color := TSkColor4f.Create(Red, Green, Blue, 1);
end;

{ 8 by 8 pixels, green but for the lower half }
function MakeHalfGreen(out Bitmap: TSkBitmap): TSkCanvas;
begin
  Bitmap.Allocate(8, 8);
  Result := TSkCanvas.Create(Bitmap.Pixmap);
  Result.DrawRect(TSkRect.MakeWH(8, 4), Opaque(0, 1, 0));
end;

{ as eight hexadecimal digits: how dense, red, green, blue }
function Pixel(const Bitmap: TSkBitmap; X, Y: LongInt): string;
begin
  Result := IntToHex(Bitmap.Pixmap.Addr32(X, Y)^, 8);
end;

{ the shape of the source in black, and that moved: two steps, of which the first gives what the second starts with }
procedure SourceAlphaIsMoved;
var
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Filter: TFilter;
  Offset: TFEOffset;
  Paint: TSkPaint;
begin
  { the filter covers all 8 by 8 pixels }
  Filter := TFilter.Create(TRectF.Create(0, 0, 8, 8), TRectF.Create(0, 0, 8, 8), 1, False);
  { two pixels to the right }
  Offset := TFEOffset.Create(Filter, 2, 0);
  Offset.Subregion := TRectF.Create(0, 0, 8, 8);
  { the first step takes only the shape }
  Offset.AddInput(TSourceAlpha.Create(Filter.SourceGraphic));
  PopulateSourceGraphicImageFilters(Filter.SourceGraphic, kInterpolationSpaceSRGB);
  Bitmap.Allocate(8, 8);
  Canvas := TSkCanvas.Create(Bitmap.Pixmap);
  Canvas.SaveLayer(nil, Paint, BuildImageFilter(Offset, kInterpolationSpaceSRGB));
  { red, but the result is black }
  Canvas.DrawRect(TSkRect.MakeWH(3, 8), Opaque(1, 0, 0));
  Canvas.Restore;
  Canvas.Free;
  Filter.Free;
  { the shape begins at 2 and ends before 5 }
  EXPECT_EQ('00000000', Pixel(Bitmap, 1, 3));
  EXPECT_EQ('FF000000', Pixel(Bitmap, 2, 3));
  EXPECT_EQ('FF000000', Pixel(Bitmap, 4, 3));
  EXPECT_EQ('00000000', Pixel(Bitmap, 5, 3));
end;

function PathOfRect(const R: TSkRect): TSkPath;
var
  Builder: TSkPathBuilder;
begin
  Builder.AddRect(R);
  Result := Builder.Detach;
end;

{ what lies behind a layer is turned into its opposite colours, and only within the shape }
procedure BackdropGoesThroughFilter;
var
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Filters: ICompositorFilters;
  Paint: TSkPaint;
begin
  Canvas := MakeHalfGreen(Bitmap);
  Filters := MakeCompositorFilters;
  Filters.Append(kFilterInvert, 1);
  Canvas.Translate(1, 1);
  Canvas.SaveBackdropLayer(nil, Paint, PathOfRect(TSkRect.MakeWH(4, 2)), Filters.BuildImageFilter);
  { the content of the layer itself, in blue }
  Canvas.DrawRect(TSkRect.MakeWH(1, 1), Opaque(0, 0, 1));
  Canvas.Restore;
  Canvas.Free;
  { outside of the shape nothing changes }
  EXPECT_EQ('FF00FF00', Pixel(Bitmap, 0, 0));
  { the content is not changed }
  EXPECT_EQ('FF0000FF', Pixel(Bitmap, 1, 1));
  EXPECT_EQ('FFFF00FF', Pixel(Bitmap, 2, 1));
  EXPECT_EQ('FFFF00FF', Pixel(Bitmap, 4, 2));
  EXPECT_EQ('FF00FF00', Pixel(Bitmap, 5, 2));
end;

{ what is needed from beside the box is the box seen in a mirror }
procedure BackdropIsMirroredAtItsEdge;
var
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Paint: TSkPaint;
begin
  Canvas := MakeHalfGreen(Bitmap);
  { a red line beside the box }
  Canvas.DrawRect(TSkRect.MakeWH(1, 8), Opaque(1, 0, 0));
  Canvas.SaveBackdropLayer(nil, Paint, PathOfRect(TSkRect.MakeXYWH(1, 0, 4, 4)), SkMakeOffsetFilter(1, 0, nil));
  Canvas.Restore;
  Canvas.Free;
  { not the red that is there }
  EXPECT_EQ('FF00FF00', Pixel(Bitmap, 1, 0));
end;

{ a mask is for both the content and what is seen behind it }
procedure BackdropIsMasked;
var
  Bitmap: TSkBitmap;
  Canvas: TSkCanvas;
  Filters: ICompositorFilters;
  Paint: TSkPaint;
begin
  { the same, with a mask over the left half }
  Canvas := MakeHalfGreen(Bitmap);
  Filters := MakeCompositorFilters;
  Filters.Append(kFilterInvert, 1);
  Canvas.SaveBackdropLayer(nil, Paint, PathOfRect(TSkRect.MakeWH(4, 4)), Filters.BuildImageFilter);
  { leaves only what the mask covers }
  Paint.BlendMode := kSkBlendDstIn;
  Canvas.SaveLayer(nil, Paint);
  Canvas.DrawRect(TSkRect.MakeWH(2, 4), Opaque(0, 0, 0));
  Canvas.Restore;
  Canvas.Restore;
  Canvas.Free;
  EXPECT_EQ('FFFF00FF', Pixel(Bitmap, 1, 0));
  { the mask is not here, so the old picture is seen }
  EXPECT_EQ('FF00FF00', Pixel(Bitmap, 2, 0));
end;

procedure RegisterTests;
begin
  TEST('FilterOperationsTest', 'MapRectBlur', MapRectBlur);
  TEST('FilterOperationsTest', 'MapRectBlurOverflow', MapRectBlurOverflow);
  TEST('FilterOperationsTest', 'MapRectDropShadowReferenceFilter', MapRectDropShadowReferenceFilter);
  TEST('FilterOperationsTest', 'MapRectOffsetReferenceFilter', MapRectOffsetReferenceFilter);
  TEST('FilterOperationsTest', 'MapRectCombineNonCommutative', MapRectCombineNonCommutative);
  TEST('FilterOperationsTest', 'MapRectNullReferenceFilter', MapRectNullReferenceFilter);
  TEST('FilterOperationsTest', 'MapRectDropShadow', MapRectDropShadow);
  TEST('FilterOperationsTest', 'MapRectDropShadowDoesNotContract', MapRectDropShadowDoesNotContract);
  TEST('FilterOperationsTest', 'MapRectTypeConversionDoesNotOverflow', MapRectTypeConversionDoesNotOverflow);
  TEST('FECompositeTest', 'MapRectIn', MapRectIn);
  TEST('FECompositeTest', 'MapRectATop', MapRectATop);
  TEST('FECompositeTest', 'MapRectOtherOperators', MapRectOtherOperators);
  TEST('FECompositeTest', 'MapRectArithmetic', MapRectArithmetic);
  TEST('FECompositeTest', 'MapRectArithmeticK4Clipped', MapRectArithmeticK4Clipped);
  TEST('Filters', 'SourceAlphaIsMoved', SourceAlphaIsMoved);
  TEST('Filters', 'BackdropGoesThroughFilter', BackdropGoesThroughFilter);
  TEST('Filters', 'BackdropIsMirroredAtItsEdge', BackdropIsMirroredAtItsEdge);
  TEST('Filters', 'BackdropIsMasked', BackdropIsMasked);
end;

end.
