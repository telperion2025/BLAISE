{ css_value_unittest - after Chromium 150's third_party/blink/renderer/core/css/
  css_value_clamping_utils_test.cc, and tests written for BLAISE. Copyright 2020
  The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD
  licence, see LICENSE. }
unit css_value_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  Math, blaise.testing, blink.heap, blink.atomic_string, blink.css_unit_type, blink.css_value_keywords,
  blink.css_property_names, blink.math_functions, blink.length, blink.css_length_resolver, blink.css_value;

procedure CSSValueClampingTest_IsLengthNotClampedZeroValue;
begin
  EXPECT_TRUE(ClampCSSDouble(0) = 0);
end;

procedure CSSValueClampingTest_IsLengthNotClampedPositiveFiniteValue;
begin
  EXPECT_TRUE(ClampCSSDouble(10) = 10);
end;

procedure CSSValueClampingTest_IsLengthNotClampedNegativeFiniteValue;
begin
  EXPECT_TRUE(ClampCSSDouble(-10) = -10);
end;

procedure CSSValueClampingTest_IsLengthClampedPositiveInfinity;
begin
  EXPECT_TRUE(ClampCSSDouble(Infinity) = kMaxDouble);
end;

procedure CSSValueClampingTest_IsLengthClampedNaN;
begin
  EXPECT_TRUE(ClampCSSDouble(NaN) = 0);
end;

procedure CSSValueClampingTest_IsLengthClampedNegativeInfinity;
begin
  EXPECT_TRUE(ClampCSSDouble(NegInfinity) = -kMaxDouble);
end;

type
  { a window of 800 by 600, 100 less with all bars shown; a box of 200 by 50 around, and text from top to bottom }
  TTestResolver = class(TCSSLengthResolver)
  protected
    function FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single; override;
    function ViewportWidth(Kind: TViewportKind): Double; override;
    function ViewportHeight(Kind: TViewportKind): Double; override;
    function ContainerWidth: Double; override;
    function ContainerHeight: Double; override;
    function IsHorizontalWritingMode: Boolean; override;
  end;

function TTestResolver.FontUnit(Which: TFontUnit; OfRoot: Boolean; Zoom: Single): Single;
begin
  Result := 10 + Ord(Which);
  if OfRoot then Result := Result * 2;
  Result := Result * Zoom;
end;

function TTestResolver.ViewportWidth(Kind: TViewportKind): Double;
begin
  Result := 800;
end;

function TTestResolver.ViewportHeight(Kind: TViewportKind): Double;
begin
  if Kind = TViewportKind.kSmall then Result := 500 else Result := 600;
end;

function TTestResolver.ContainerWidth: Double;
begin
  Result := 200;
end;

function TTestResolver.ContainerHeight: Double;
begin
  Result := 50;
end;

function TTestResolver.IsHorizontalWritingMode: Boolean;
begin
  Result := False;
end;

procedure CSSLengthResolverTest_ZoomedComputedPixels;
var Resolver: TTestResolver;

  procedure Check(Wanted, Value: Double; UnitType: TUnitType);
  begin
    EXPECT_DOUBLE_EQ(Wanted, Resolver.ZoomedComputedPixels(Value, UnitType));
  end;

begin
  Resolver := TTestResolver.Create(2);
  try
    Check(6, 3, TUnitType.kPixels);
    Check(192, 1, TUnitType.kInches);
    Check(192, 2.54, TUnitType.kCentimeters);
    Check(192, 25.4, TUnitType.kMillimeters);
    Check(192, 101.6, TUnitType.kQuarterMillimeters);
    Check(192, 72, TUnitType.kPoints);
    Check(192, 6, TUnitType.kPicas);
    Check(16, 1, TUnitType.kViewportWidth);
    Check(12, 1, TUnitType.kViewportHeight);
    Check(12, 1, TUnitType.kViewportInlineSize);
    Check(16, 1, TUnitType.kViewportBlockSize);
    Check(10, 1, TUnitType.kSmallViewportHeight);
    Check(10, 1, TUnitType.kSmallViewportMin);
    Check(12, 1, TUnitType.kLargeViewportMin);
    Check(16, 1, TUnitType.kDynamicViewportMax);
    Check(4, 1, TUnitType.kContainerWidth);
    Check(1, 1, TUnitType.kContainerInlineSize);
    Check(4, 1, TUnitType.kContainerMax);
    Check(20, 1, TUnitType.kEms);
    Check(40, 1, TUnitType.kRems);
    Check(22, 1, TUnitType.kExs);
    Check(48, 1, TUnitType.kRchs);
    Check(30, 1, TUnitType.kLhs);
  finally
    Resolver.Free;
  end;
end;

procedure CSSValueTest_Text;
var
  List: TCSSValueList;
  Blur: TCSSFunctionValue;
begin
  List := TCSSValueList.CreateCommaSeparated;
  List.Append(TCSSStringValue.Create('a "b"'));
  List.Append(TCSSCustomIdentValue.Create(TAtomicString.Create('1st name')));
  List.Append(TCSSIdentifierValue.Create(TCSSValueID.kSansSerif));
  EXPECT_EQ('"a \"b\"", \31 st\ name, sans-serif', List.CssText);
  Blur := TCSSFunctionValue.Create(TCSSValueID.kBlur);
  Blur.Append(TCSSCustomIdentValue.Create(TCSSPropertyID.kMarginLeft));
  EXPECT_EQ('blur(margin-left)', Blur.CssText);
  EXPECT_EQ('revert-layer', TCSSWideKeywordValue.Create(TCSSWideKeyword.kRevertLayer).CssText);
  EXPECT_EQ('fit-content', TCSSIdentifierValue.Create(TLength.Create(TLengthType.kFitContent)).CssText);
end;

procedure CSSValueTest_SameAs;
var A, B: TCSSValueList;
begin
  A := TCSSValueList.CreateSpaceSeparated;
  A.Append(TCSSStringValue.Create('x'));
  A.Append(TCSSIdentifierValue.Create(TCSSValueID.kAuto));
  B := A.Copy;
  EXPECT_TRUE(A.SameAs(B));
  B.Append(TCSSStringValue.Create('x'));
  EXPECT_FALSE(A.SameAs(B));
  EXPECT_EQ(2, A.Count);
  EXPECT_TRUE(B.RemoveAll(TCSSStringValue.Create('x')));
  EXPECT_FALSE(B.RemoveAll(TCSSStringValue.Create('x')));
  EXPECT_EQ('auto', B.CssText);
  EXPECT_TRUE(A.HasValue(TCSSStringValue.Create('x')));
  EXPECT_FALSE(A.HasValue(TCSSStringValue.Create('y')));
  EXPECT_FALSE(TCSSStringValue.Create('auto').SameAs(TCSSCustomIdentValue.Create(TAtomicString.Create('auto'))));
  EXPECT_FALSE(TCSSStringValue.Create('auto').SameAs(nil));
  EXPECT_FALSE(TCSSValueList.CreateSpaceSeparated.SameAs(TCSSValueList.CreateCommaSeparated));
  EXPECT_TRUE(TCSSIdentifierValue.Create(TCSSValueID.kAuto) = TCSSIdentifierValue.Create(TCSSValueID.kAuto));
end;

procedure CSSValueTest_Pair;
var X, Y: TCSSValue;
begin
  X := TCSSIdentifierValue.Create(TCSSValueID.kLeft);
  Y := TCSSIdentifierValue.Create(TCSSValueID.kTop);
  EXPECT_EQ('left top', TCSSValuePair.Create(X, Y, TIdenticalValuesPolicy.kDropIdenticalValues).CssText);
  EXPECT_EQ('left', TCSSValuePair.Create(X, X, TIdenticalValuesPolicy.kDropIdenticalValues).CssText);
  EXPECT_EQ('left left', TCSSValuePair.Create(X, X, TIdenticalValuesPolicy.kKeepIdenticalValues).CssText);
end;

{ the words stay, and what a list holds stays with it }
procedure CSSValueTest_Heap;
var
  List: TPersistent<TCSSValueList>;
  Auto: TCSSValue;
begin
  Auto := TCSSIdentifierValue.Create(TCSSValueID.kAuto);
  List.Obj := TCSSValueList.CreateSpaceSeparated;
  List.Obj.Append(TCSSValuePair.Create(TCSSStringValue.Create('a'), Auto,
    TIdenticalValuesPolicy.kDropIdenticalValues));
  CollectAllGarbage;
  EXPECT_EQ('"a" auto', List.Obj.CssText);
  EXPECT_TRUE(TCSSIdentifierValue.Create(TCSSValueID.kAuto) = Auto);
end;

procedure RegisterTests;
begin
  TEST('CSSValueClampingTest', 'IsLengthNotClampedZeroValue', CSSValueClampingTest_IsLengthNotClampedZeroValue);
  TEST('CSSValueClampingTest', 'IsLengthNotClampedPositiveFiniteValue',
    CSSValueClampingTest_IsLengthNotClampedPositiveFiniteValue);
  TEST('CSSValueClampingTest', 'IsLengthNotClampediNegativeFiniteValue',
    CSSValueClampingTest_IsLengthNotClampedNegativeFiniteValue);
  TEST('CSSValueClampingTest', 'IsLengthClampedPositiveInfinity',
    CSSValueClampingTest_IsLengthClampedPositiveInfinity);
  TEST('CSSValueClampingTest', 'IsLengthClampedNaN', CSSValueClampingTest_IsLengthClampedNaN);
  TEST('CSSValueClampingTest', 'IsLengthClampedNegativeInfinity',
    CSSValueClampingTest_IsLengthClampedNegativeInfinity);
  TEST('CSSLengthResolverTest', 'ZoomedComputedPixels', CSSLengthResolverTest_ZoomedComputedPixels);
  TEST('CSSValueTest', 'Text', CSSValueTest_Text);
  TEST('CSSValueTest', 'SameAs', CSSValueTest_SameAs);
  TEST('CSSValueTest', 'Pair', CSSValueTest_Pair);
  TEST('CSSValueTest', 'Heap', CSSValueTest_Heap);
end;

end.
