{ affine_transform_unittest - after Chromium 150's
  third_party/blink/renderer/platform/transforms/affine_transform_test.cc. Copyright 2023 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. ToString is left out, as there is no such
  function. The tests of transform lists and of preserveAspectRatio are written for BLAISE. }
unit affine_transform_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, Math, blaise.testing, gfx.geometry, blink.affine_transform, blink.css_value, blink.svg_transform_list,
  blink.svg_preserve_aspect_ratio;

function T(A, B, C, D, E, F: Double): TAffineTransform;
begin
  Result := TAffineTransform.Create(A, B, C, D, E, F);
end;

{ so that a failure shows all six numbers }
function Text(const M: TAffineTransform): string;
begin
  Result := Format('%.6g %.6g %.6g %.6g %.6g %.6g', [M.A, M.B, M.C, M.D, M.E, M.F]);
end;

procedure Same(const Expected, Actual: TAffineTransform);
begin
  EXPECT_TRUE(Expected = Actual, Text(Expected) + ' is not ' + Text(Actual));
end;

{ each number by itself is enough to make it something else }
procedure IsIdentity;
var
  A: TAffineTransform;
begin
  EXPECT_TRUE(A.IsIdentity, 'new');
  EXPECT_FALSE(T(2, 0, 0, 1, 0, 0).IsIdentity, 'A');
  EXPECT_FALSE(T(1, 2, 0, 1, 0, 0).IsIdentity, 'B');
  EXPECT_FALSE(T(1, 0, 2, 1, 0, 0).IsIdentity, 'C');
  EXPECT_FALSE(T(1, 0, 0, 2, 0, 0).IsIdentity, 'D');
  EXPECT_FALSE(T(1, 0, 0, 1, 2, 0).IsIdentity, 'E');
  EXPECT_FALSE(T(1, 0, 0, 1, 0, 2).IsIdentity, 'F');
end;

{ scaling and turning are more than moving }
procedure IsIdentityOrTranslation;
var
  A: TAffineTransform;
begin
  EXPECT_TRUE(A.IsIdentityOrTranslation, 'new');
  A.Translate(1, 2);
  EXPECT_TRUE(A.IsIdentityOrTranslation, 'moved');
  A.Scale(2);
  EXPECT_FALSE(A.IsIdentityOrTranslation, 'scaled');
  A := TAffineTransform.Identity;
  A.Rotate(1);
  EXPECT_FALSE(A.IsIdentityOrTranslation, 'turned');
end;

{ the order matters: A * B is not B * A }
procedure Multiply;
var
  A, B, C, D, A1: TAffineTransform;
begin
  A := T(1, 2, 3, 4, 5, 6);
  B := T(10, 20, 30, 40, 50, 60);
  C := A * B;
  D := B * A;
  Same(T(70, 100, 150, 220, 235, 346), C);
  Same(T(70, 100, 150, 220, 280, 400), D);
  A1 := A;
  { the same, but in place }
  A.PreConcat(B);
  B.PreConcat(A1);
  Same(C, A);
  Same(D, B);
end;

{ like Multiply, with the factors the other way round }
procedure PreMultiply;
var
  A, B, A1: TAffineTransform;
begin
  A := T(1, 2, 3, 4, 5, 6);
  B := T(10, 20, 30, 40, 50, 60);
  A1 := A;
  A.PostConcat(B);
  B.PostConcat(A1);
  Same(T(70, 100, 150, 220, 280, 400), A);
  Same(T(70, 100, 150, 220, 235, 346), B);
end;

{ a matrix that only moves is multiplied in a shorter way }
procedure MultiplyOneTranslation;
var
  A, B: TAffineTransform;
begin
  A := T(1, 2, 3, 4, 5, 6);
  B := T(1, 0, 0, 1, 50, 60);
  Same(T(1, 2, 3, 4, 235, 346), A * B);
  Same(T(1, 2, 3, 4, 55, 66), B * A);
end;

{ what makes everything flat cannot be undone }
procedure IsInvertible;
var
  A: TAffineTransform;
begin
  EXPECT_TRUE(A.IsInvertible, 'new');
  EXPECT_TRUE(TAffineTransform.Translation(1, 2).IsInvertible, 'moved');
  A.Rotate(10);
  EXPECT_TRUE(A.IsInvertible, 'turned');
  EXPECT_FALSE(TAffineTransform.Scaling(0, 1).IsInvertible, 'no width');
  EXPECT_FALSE(TAffineTransform.Scaling(1, 0).IsInvertible, 'no height');
  EXPECT_FALSE(T(2, 1, 2, 1, 0, 0).IsInvertible, 'a line');
end;

{ what was done last is undone first }
procedure Inverse;
var
  A, B: TAffineTransform;
begin
  Same(A, A.Inverse);
  Same(TAffineTransform.Translation(1, -2), TAffineTransform.Translation(-1, 2).Inverse);
  Same(TAffineTransform.Scaling(2, -0.25), TAffineTransform.Scaling(0.5, -4).Inverse);
  A.Translate(-1, 2);
  { two steps, undone in the opposite order }
  A.Scale(0.5, -4);
  B.Scale(2, -0.25);
  B.Translate(1, -2);
  Same(B, A.Inverse);
end;

{ a matrix may be multiplied by itself in place }
procedure MultiplySelf;
var
  A, B: TAffineTransform;
begin
  A := T(1, 2, 3, 4, 5, 6);
  B := A;
  A.PreConcat(A);
  Same(T(7, 10, 15, 22, 28, 40), A);
  B.PostConcat(B);
  Same(A, B);
end;

{ whatever goes in, no coordinate comes out as infinite }
procedure ValidRangedMatrix;
const
  kMost: Double = 1.7976931348623157e308;

  function IsFinite(X: Single): Boolean;
  begin
    Result := not IsNan(X) and not IsInfinite(X);
  end;

  procedure CheckOne(const M: TAffineTransform; Factor: Single);
  var
    P: TPointF;
    R: TRectF;
  begin
    P := M.MapPoint(TPointF.Create(Factor, Factor));
    EXPECT_TRUE(IsFinite(P.X) and IsFinite(P.Y), 'point');
    R := M.MapRect(TRectF.Create(Factor, Factor, Factor, Factor));
    EXPECT_TRUE(IsFinite(R.X) and IsFinite(R.Y) and IsFinite(R.Width) and IsFinite(R.Height), 'rectangle');
  end;

  procedure Check(V: Double; Factor: Single);
  begin
    CheckOne(T(V, V, V, V, V, V), Factor);
    CheckOne(TAffineTransform.Translation(V, V), Factor);
  end;

begin
  Check(kMost, Infinity);
  Check(1, Infinity);
  Check(-1, Infinity);
  Check(1, NegInfinity);
  Check(-kMost, NegInfinity);
end;

{ the transform attribute of SVG: what is read, and how it is written back }
procedure TransformList;

  procedure Check(const Source: UnicodeString; const Expected: string);
  begin
    EXPECT_EQ(Expected, string(ParseSVGTransformList(Source).CssText));
  end;

begin
  Check('', 'none');
  { what is left out gets its usual value }
  Check(' translate(10) ', 'translate(10, 0)');
  Check('translate( 10,20 )scale(2) , rotate(45 1 2)', 'translate(10, 20) scale(2, 2) rotate(45deg, 1, 2)');
  Check('rotate(45 0 0) skewX(1)skewY(-2)', 'rotate(45deg) skewX(1deg) skewY(-2deg)');
  Check('matrix (1 0 0 1 5 6)', 'matrix(1, 0, 0, 1, 5, 6)');
  { one mistake, and nothing of the list counts }
  Check('rotate(45 1)', 'none');
  Check('scale(1,)', 'none');
  Check('scale(1),', 'none');
  Check('scale(1) turn(2)', 'none');
  Check('scale(1px)', 'none');
  Check('Scale(1)', 'none');
end;

{ the preserveAspectRatio attribute: where a picture goes in a box of another shape }
procedure AspectRatio;

  procedure Check(const Source: UnicodeString; const Expected, Placed: string);
  var
    Ratio: TSVGPreserveAspectRatio;
    Dest, Picture: TRectF;
  begin
    Ratio := TSVGPreserveAspectRatio.Parse(Source);
    { as a matrix, for a view box }
    EXPECT_EQ(Expected, Text(Ratio.ComputeTransform(TRectF.Create(10, 20, 100, 50), TSizeF.Create(200, 200))));
    { as two rectangles, for a picture }
    Dest := TRectF.Create(0, 0, 200, 200);
    Picture := TRectF.Create(0, 0, 100, 50);
    Ratio.TransformRect(Dest, Picture);
    EXPECT_EQ(Placed, Format('%g %g %g %g < %g %g %g %g', [Dest.X, Dest.Y, Dest.Width, Dest.Height, Picture.X,
      Picture.Y, Picture.Width, Picture.Height]));
  end;

begin
  { nothing given: the whole picture, in the middle }
  Check('', '2 0 0 2 -20 10', '0 50 200 100 < 0 0 100 50');
  Check('xMidYMin', '2 0 0 2 -20 -40', '0 0 200 100 < 0 0 100 50');
  Check(' xMaxYMax meet ', '2 0 0 2 -20 60', '0 100 200 100 < 0 0 100 50');
  Check('none slice', '2 0 0 4 -20 -80', '0 0 200 200 < 0 0 100 50');
  { slice: the box is full, and what is too much is cut off }
  Check('xMidYMid slice', '4 0 0 4 -140 -80', '0 0 200 200 < 25 0 50 50');
  Check('xMinYMin slice', '4 0 0 4 -40 -80', '0 0 200 200 < 0 0 50 50');
  Check('xMaxYMin slice', '4 0 0 4 -240 -80', '0 0 200 200 < 50 0 50 50');
  { a word that does not exist, so all of it counts as not given }
  Check('xMinYMin cut', '2 0 0 2 -20 10', '0 50 200 100 < 0 0 100 50');
end;

procedure RegisterTests;
begin
  TEST('AffineTransformTest', 'IsIdentity', IsIdentity);
  TEST('AffineTransformTest', 'IsIdentityOrTranslation', IsIdentityOrTranslation);
  TEST('AffineTransformTest', 'Multiply', Multiply);
  TEST('AffineTransformTest', 'PreMultiply', PreMultiply);
  TEST('AffineTransformTest', 'MultiplyOneTranslation', MultiplyOneTranslation);
  TEST('AffineTransformTest', 'IsInvertible', IsInvertible);
  TEST('AffineTransformTest', 'Inverse', Inverse);
  TEST('AffineTransformTest', 'MultiplySelf', MultiplySelf);
  TEST('AffineTransformTest', 'ValidRangedMatrix', ValidRangedMatrix);
  TEST('SVGTransformListTest', 'Parsing', TransformList);
  TEST('SVGPreserveAspectRatioTest', 'Fitting', AspectRatio);
end;

end.
