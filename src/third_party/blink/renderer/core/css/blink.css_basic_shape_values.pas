{ blink.css_basic_shape_values - circle(), polygon() and the like, for clip-
  path. After Chromium 150's
  third_party/blink/renderer/core/css/css_basic_shape_values.h and .cc.
  Copyright (C) 2011 Adobe Systems Incorporated. Pascal version copyright (c)
  2026 Andrew Christison. BSD licence, see licences/blink-apple.txt.

  What is different here:
  - path() and shape() are in blink.css_path_values.
  - What the five kinds with corners have in common is in one class. }
unit blink.css_basic_shape_values;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.css_value_keywords, blink.css_value, blink.css_primitive_value;

type
  { circle() and ellipse(). Every part may be nil; a center has both or none }
  TCSSBasicShapeEllipseValue = class(TCSSCompoundValue)
  private
    FIsCircle: Boolean;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(RadiusX, RadiusY, CenterX, CenterY: TCSSValue);
    constructor CreateCircle(Radius, CenterX, CenterY: TCSSValue);
    function CssText: UnicodeString; override;
    property IsCircle: Boolean read FIsCircle;
    property RadiusX: TCSSValue index 0 read GetPart;
    property RadiusY: TCSSValue index 1 read GetPart;
    property CenterX: TCSSValue index 2 read GetPart;
    property CenterY: TCSSValue index 3 read GetPart;
  end;

  TCSSBasicShapePolygonValue = class(TCSSValueList)
  private
    FIsEvenOdd: Boolean;
    FRoundingRadius: TCSSPrimitiveValue;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { its values are X and Y in turn. RoundingRadius may be nil }
    constructor Create(IsEvenOdd: Boolean; RoundingRadius: TCSSPrimitiveValue);
    procedure Trace(Visitor: TVisitor); override;
    function CssText: UnicodeString; override;
    property IsEvenOdd: Boolean read FIsEvenOdd;
    property RoundingRadius: TCSSPrimitiveValue read FRoundingRadius;
  end;

  { the radii of the corners from the top left on clockwise; nil if there are none }
  TCSSCornerRadii = array[0..3] of TCSSValuePair;

  { one with corners }
  TCSSBasicShapeBoxValue = class(TCSSCompoundValue)
  private
    function GetRadius(Index: LongInt): TCSSValuePair;
    function CornersText: UnicodeString;
  public
    constructor Create(Part0, Part1, Part2, Part3: TCSSValue; const Radii: TCSSCornerRadii);
    property TopLeftRadius: TCSSValuePair index 4 read GetRadius;
    property TopRightRadius: TCSSValuePair index 5 read GetRadius;
    property BottomRightRadius: TCSSValuePair index 6 read GetRadius;
    property BottomLeftRadius: TCSSValuePair index 7 read GetRadius;
  end;

  { inset(): how far from each side }
  TCSSBasicShapeInsetValue = class(TCSSBasicShapeBoxValue)
  public
    function CssText: UnicodeString; override;
    property Top: TCSSValue index 0 read GetPart;
    property Right: TCSSValue index 1 read GetPart;
    property Bottom: TCSSValue index 2 read GetPart;
    property Left: TCSSValue index 3 read GetPart;
  end;

  { rect(): all from the top left, or auto }
  TCSSBasicShapeRectValue = class(TCSSBasicShapeBoxValue)
  public
    function CssText: UnicodeString; override;
    property Top: TCSSValue index 0 read GetPart;
    property Right: TCSSValue index 1 read GetPart;
    property Bottom: TCSSValue index 2 read GetPart;
    property Left: TCSSValue index 3 read GetPart;
  end;

  TCSSBasicShapeXYWHValue = class(TCSSBasicShapeBoxValue)
  public
    function CssText: UnicodeString; override;
    property X: TCSSValue index 0 read GetPart;
    property Y: TCSSValue index 1 read GetPart;
    property Width: TCSSValue index 2 read GetPart;
    property Height: TCSSValue index 3 read GetPart;
  end;

{ a shape's four values with as few as say the same }
function FourSidesText(A, B, C, D: TCSSValue): UnicodeString;

implementation

{ Top, right, bottom and left, without those that follow from the others, as with margin. }
function FourSidesText(A, B, C, D: TCSSValue): UnicodeString;
var ShowC, ShowD: Boolean;
begin
  ShowD := not B.SameAs(D);
  ShowC := ShowD or not C.SameAs(A);
  Result := A.CssText;
  if ShowC or not B.SameAs(A) then Result := Result + ' ' + B.CssText;
  if ShowC then Result := Result + ' ' + C.CssText;
  if ShowD then Result := Result + ' ' + D.CssText;
end;

{ --- circles }

constructor TCSSBasicShapeEllipseValue.Create(RadiusX, RadiusY, CenterX, CenterY: TCSSValue);
begin
  CreateOf([RadiusX, RadiusY, CenterX, CenterY]);
end;

constructor TCSSBasicShapeEllipseValue.CreateCircle(Radius, CenterX, CenterY: TCSSValue);
begin
  CreateOf([Radius, Radius, CenterX, CenterY]);
  FIsCircle := True;
end;

procedure TCSSBasicShapeEllipseValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FIsCircle := TCSSBasicShapeEllipseValue(Source).FIsCircle;
end;

function TCSSBasicShapeEllipseValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FIsCircle = TCSSBasicShapeEllipseValue(Other).FIsCircle);
end;

{ To the closest side is how it is without a word. }
function TCSSBasicShapeEllipseValue.CssText: UnicodeString;

  function IsClosestSide(Value: TCSSValue): Boolean;
  begin
    Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = TCSSValueID.kClosestSide);
  end;

begin
  Result := '';
  if (RadiusX <> nil) and not (IsClosestSide(RadiusX) and IsClosestSide(RadiusY)) then
  begin
    Result := RadiusX.CssText;
    if not FIsCircle then Result := Result + ' ' + RadiusY.CssText;
  end;
  if CenterX <> nil then
  begin
    if Result <> '' then Result := Result + ' ';
    Result := Result + 'at ' + CenterX.CssText + ' ' + CenterY.CssText;
  end;
  if FIsCircle then Result := 'circle(' + Result + ')' else Result := 'ellipse(' + Result + ')';
end;

{ --- polygons }

constructor TCSSBasicShapePolygonValue.Create(IsEvenOdd: Boolean; RoundingRadius: TCSSPrimitiveValue);
begin
  inherited Create(TCSSValueListSeparator.kSpace);
  FIsEvenOdd := IsEvenOdd;
  FRoundingRadius := RoundingRadius;
end;

procedure TCSSBasicShapePolygonValue.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FRoundingRadius);
end;

procedure TCSSBasicShapePolygonValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FIsEvenOdd := TCSSBasicShapePolygonValue(Source).FIsEvenOdd;
  FRoundingRadius := TCSSPrimitiveValue(Map.Map(TCSSBasicShapePolygonValue(Source).FRoundingRadius));
end;

function TCSSBasicShapePolygonValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FIsEvenOdd = TCSSBasicShapePolygonValue(Other).FIsEvenOdd) and
    Same(FRoundingRadius, TCSSBasicShapePolygonValue(Other).FRoundingRadius);
end;

{ The items are x and y in turn. }
function TCSSBasicShapePolygonValue.CssText: UnicodeString;
var I: SizeInt;
begin
  Result := '';
  if FIsEvenOdd then Result := 'evenodd';
  if (FRoundingRadius <> nil) and not ((FRoundingRadius is TCSSNumericLiteralValue) and
    (TCSSNumericLiteralValue(FRoundingRadius).DoubleValue = 0)) then
  begin
    if Result <> '' then Result := Result + ' ';
    Result := Result + 'round ' + FRoundingRadius.CssText;
  end;
  I := 0;
  while I < Count do
  begin
    if Result <> '' then Result := Result + ', ';
    Result := Result + Items[I].CssText + ' ' + Items[I + 1].CssText;
    Inc(I, 2);
  end;
  Result := 'polygon(' + Result + ')';
end;

{ --- those with corners }

constructor TCSSBasicShapeBoxValue.Create(Part0, Part1, Part2, Part3: TCSSValue; const Radii: TCSSCornerRadii);
begin
  CreateOf([Part0, Part1, Part2, Part3, Radii[0], Radii[1], Radii[2], Radii[3]]);
end;

function TCSSBasicShapeBoxValue.GetRadius(Index: LongInt): TCSSValuePair;
begin
  Result := TCSSValuePair(GetPart(Index));
end;

{ The round corners, first across and then, if they differ, down. }
function TCSSBasicShapeBoxValue.CornersText: UnicodeString;
var Horizontal, Vertical: UnicodeString;
begin
  if TopLeftRadius = nil then Exit('');
  Horizontal := FourSidesText(TopLeftRadius.First, TopRightRadius.First, BottomRightRadius.First,
    BottomLeftRadius.First);
  Vertical := FourSidesText(TopLeftRadius.Second, TopRightRadius.Second, BottomRightRadius.Second,
    BottomLeftRadius.Second);
  if Horizontal <> Vertical then Result := ' round ' + Horizontal + ' / ' + Vertical
  else if Horizontal = '0px' then Result := ''
  else Result := ' round ' + Horizontal;
end;

function TCSSBasicShapeInsetValue.CssText: UnicodeString;
begin
  Result := 'inset(' + FourSidesText(Top, Right, Bottom, Left) + CornersText + ')';
end;

function TCSSBasicShapeRectValue.CssText: UnicodeString;
begin
  Result := 'rect(' + Top.CssText + ' ' + Right.CssText + ' ' + Bottom.CssText + ' ' + Left.CssText + CornersText + ')';
end;

function TCSSBasicShapeXYWHValue.CssText: UnicodeString;
begin
  Result := 'xywh(' + X.CssText + ' ' + Y.CssText + ' ' + Width.CssText + ' ' + Height.CssText + CornersText + ')';
end;

end.
