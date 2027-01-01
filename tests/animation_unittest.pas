{ animation_unittest - the curves, the timing and the values in between of animations. The tests of the curves follow
  Chromium 150's ui/gfx/geometry/cubic_bezier_unittest.cc, those of the staircases
  third_party/blink/renderer/platform/animation/timing_function_test.cc. Copyright 2014 The Chromium Authors. The others
  are written for BLAISE. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit animation_unittest;

{$mode delphi}{$H+}{$scopedenums on}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, Math, blaise.testing, gfx.geometry, gfx.transform, gfx.cubic_bezier, gfx.decomposed_transform,
  blink.css_property_names, blink.css_value, blink.css_value_text, blink.css_parser_context, blink.css_parser_mode,
  blink.style_transform, blink.timing,
  blink.interpolation;

{ as in a style sheet of our time }
function Context: TCSSParserContext;
begin
  Result := TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode);
end;

{ --- curves --- }

procedure Near(Wanted, Got: Double; const What: string = '');
begin
  EXPECT_TRUE(Abs(Wanted - Got) < 0.00015, Format('%s: %.6g is not %.6g', [What, Got, Wanted]));
end;

procedure Basic;
var
  Curve: TCubicBezier;
  I: LongInt;
begin
  Curve := TCubicBezier.Create(0.25, 0, 0.75, 1);
  Near(0, Curve.Solve(0));
  Near(0.01136, Curve.Solve(0.05));
  Near(0.03978, Curve.Solve(0.1));
  Near(0.079780, Curve.Solve(0.15));
  Near(0.12803, Curve.Solve(0.2));
  Near(0.18235, Curve.Solve(0.25));
  Near(0.24115, Curve.Solve(0.3));
  Near(0.5, Curve.Solve(0.5));
  Near(0.86153, Curve.Solve(0.79), 'near the end');
  Near(1, Curve.Solve(1));
  { a straight one }
  Curve := TCubicBezier.Create(0, 0, 1, 1);
  for I := 0 to 10 do Near(I / 10, Curve.Solve(I / 10));
end;

{ It may go beyond its end and come back. }
procedure Overshoot;
var
  Curve: TCubicBezier;
begin
  Curve := TCubicBezier.Create(0.5, -0.5, 0.5, 1.5);
  EXPECT_TRUE(Curve.Solve(0.2) < 0);
  EXPECT_TRUE(Curve.Solve(0.8) > 1);
  { before the beginning and after the end it goes straight on }
  Curve := TCubicBezier.Create(0.5, 0.75, 0.25, 0.75);
  Near(-1.5, Curve.Solve(-1));
  Near(1 + 1 / 3, Curve.Solve(2));
end;

procedure Slopes;
var
  Curve: TCubicBezier;
begin
  Curve := TCubicBezier.Create(0.25, 0, 0.75, 1);
  Near(0, Curve.Slope(0));
  Near(4 / 3, Curve.Slope(0.5));
  Near(0, Curve.Slope(1));
end;

{ --- timing --- }

function Easing(const Text: UnicodeString): TCSSValue;
begin
  Result := ParseValueText(TCSSPropertyID.kAnimationTimingFunction, Text, Context);
  if Result is TCSSValueList then Result := TCSSValueList(Result)[0];
end;

procedure Steps;

  procedure Check(const Text: UnicodeString; T, Wanted: Double; IsBefore: Boolean = False);
  begin
    Near(Wanted, Ease(Easing(Text), T, IsBefore), string(Text));
  end;

begin
  Check('steps(4, start)', 0, 0.25);
  Check('steps(4, start)', 0, 0, True);
  Check('steps(4, start)', 0.24, 0.25);
  Check('steps(4, start)', 0.25, 0.5);
  Check('steps(4, start)', 1, 1);
  Check('steps(4)', 0.24, 0);
  Check('steps(4)', 0.25, 0.25);
  Check('steps(4)', 0.25, 0, True);
  Check('steps(4)', 1, 1);
  Check('steps(3, jump-none)', 0.1, 0);
  Check('steps(3, jump-none)', 0.5, 0.5);
  Check('steps(3, jump-none)', 0.9, 1);
  Check('steps(3, jump-both)', 0, 0.25);
  Check('steps(3, jump-both)', 0.99, 0.75);
  Check('linear(0, 0.5 20%, 1)', 0.1, 0.25);
  Check('linear(0, 0.5 20%, 1)', 0.6, 0.75);
  Check('linear(0, 0.5 20%, 1)', 1, 1);
  Check('ease', 0.5, 0.8024);
  Check('linear', 0.3, 0.3);
end;

function At(const Timing: TTiming; Time: Double): Double;
begin
  Result := CalculateTiming(Timing, Time, 1).Progress;
end;

procedure PhasesAndRuns;
var
  Timing: TTiming;
  Now: TCalculatedTiming;
begin
  Timing := TTiming.Create;
  Timing.Duration := 2;
  Timing.StartDelay := 1;
  Timing.IterationCount := 2.5;
  Near(6, Timing.EndTime);
  EXPECT_TRUE(IsNoTime(At(Timing, 0.5)), 'before it begins');
  EXPECT_TRUE(CalculateTiming(Timing, 0.5, 1).IsCurrent, 'but it will');
  Near(0, At(Timing, 1));
  Near(0.5, At(Timing, 2));
  Now := CalculateTiming(Timing, 3, 1);
  Near(0, Now.Progress);
  Near(1, Now.CurrentIteration);
  EXPECT_TRUE(IsNoTime(At(Timing, 6)), 'over');
  EXPECT_FALSE(CalculateTiming(Timing, 6, 1).IsCurrent);
  Timing.Fill := TFillMode.kBoth;
  Near(0, At(Timing, 0));
  Near(0.5, At(Timing, 6), 'stays in the middle of the third');
  Timing.IterationCount := 2;
  Near(1, At(Timing, 6), 'stays at the end');
  Near(1, CalculateTiming(Timing, 6, 1).CurrentIteration);
  { back and forth }
  Timing.Direction := TPlaybackDirection.kAlternate;
  Near(0.25, At(Timing, 1.5));
  Near(0.75, At(Timing, 3.5));
  Near(0, At(Timing, 6));
  Timing.Direction := TPlaybackDirection.kReverse;
  Near(0.75, At(Timing, 1.5));
  Near(1, At(Timing, 0));
  { without end }
  Timing.Direction := TPlaybackDirection.kNormal;
  Timing.IterationCount := Infinity;
  Near(0.5, At(Timing, 1002));
  EXPECT_TRUE(IsInfinite(Timing.EndTime));
  { one that takes no time is over at once }
  Timing.Duration := 0;
  Timing.IterationCount := 1;
  Near(1, At(Timing, 1));
  { a delay that is less than nothing has it begin in the middle }
  Timing.Duration := 2;
  Timing.StartDelay := -1;
  Near(0.5, At(Timing, 0));
end;

{ --- values --- }

function Value(ID: TCSSPropertyID; const Text: UnicodeString): TCSSValue;
begin
  Result := ParseValueText(ID, Text, Context);
  EXPECT_TRUE(Result <> nil, string(Text));
end;

procedure Mid(ID: TCSSPropertyID; const A, B: UnicodeString; T: Double; const Wanted: UnicodeString);
var
  Got: TCSSValue;
begin
  Got := InterpolateValues(ID, Value(ID, A), Value(ID, B), T);
  if Got = nil then EXPECT_EQ(Wanted, 'nothing', string(A))
  else EXPECT_EQ(Wanted, Got.CssText, string(A));
end;

procedure Numbers;
begin
  Mid(TCSSPropertyID.kOpacity, '0', '1', 0.25, '0.25');
  Mid(TCSSPropertyID.kOpacity, '0', '1', 1.5, '1');
  Mid(TCSSPropertyID.kWidth, '10px', '20px', 0.5, '15px');
  Mid(TCSSPropertyID.kWidth, '10px', '0px', 1.5, '0px');
  Mid(TCSSPropertyID.kMarginLeft, '10px', '0px', 1.5, '-5px');
  Mid(TCSSPropertyID.kWidth, '10px', '50%', 0.5, 'calc(25% + 5px)');
  Mid(TCSSPropertyID.kWidth, 'auto', '20px', 0.5, 'nothing');
  Mid(TCSSPropertyID.kZIndex, '1', '4', 0.5, '3');
  Mid(TCSSPropertyID.kLineHeight, '1', '20px', 0.5, 'nothing');
  Mid(TCSSPropertyID.kAspectRatio, '1 / 1', '4 / 1', 0.5, '2 / 1');
  Mid(TCSSPropertyID.kVisibility, 'visible', 'hidden', 0.9, 'visible');
  Mid(TCSSPropertyID.kVisibility, 'hidden', 'visible', 0.1, 'visible');
  Mid(TCSSPropertyID.kVisibility, 'visible', 'hidden', 1, 'hidden');
  Mid(TCSSPropertyID.kBorderTopLeftRadius, '10px 20px', '20px 0px', 0.5, '15px 10px');
end;

procedure ColorsAndLists;
begin
  Mid(TCSSPropertyID.kBackgroundColor, 'rgb(0, 0, 0)', 'rgb(200, 100, 0)', 0.5, 'rgb(100, 50, 0)');
  { a colour that nobody sees does not make it darker }
  Mid(TCSSPropertyID.kBackgroundColor, 'rgba(0, 0, 0, 0)', 'rgb(200, 100, 0)', 0.5, 'rgba(200, 100, 0, 0.5)');
  Mid(TCSSPropertyID.kBoxShadow, 'none', 'rgb(0, 0, 0) 10px 20px 4px 2px', 0.5, 'rgba(0, 0, 0, 0.5) 5px 10px 2px 1px');
  Mid(TCSSPropertyID.kBoxShadow, 'rgb(0, 0, 0) 1px 1px', 'inset rgb(0, 0, 0) 1px 1px', 0.5, 'nothing');
  Mid(TCSSPropertyID.kFilter, 'none', 'blur(10px)', 0.5, 'blur(5px)');
  Mid(TCSSPropertyID.kFilter, 'blur(2px)', 'blur(4px) brightness(3)', 0.5, 'blur(3px) brightness(2)');
  Mid(TCSSPropertyID.kFilter, 'blur(2px)', 'brightness(3)', 0.5, 'nothing');
  Mid(TCSSPropertyID.kGridTemplateColumns, '10px 1fr', '30px 3fr', 0.5, '20px 2fr');
  Mid(TCSSPropertyID.kClipPath, 'circle(10px at 0px 0px)', 'circle(20px at 10px 0px)', 0.5, 'circle(15px at 5px 0px)');
  Mid(TCSSPropertyID.kClipPath, 'inset(0px)', 'circle(20px)', 0.5, 'nothing');
end;

procedure Transforms;
begin
  Mid(TCSSPropertyID.kTransform, 'none', 'translateX(10px)', 0.5, 'translate(5px, 0px)');
  Mid(TCSSPropertyID.kTransform, 'translateX(10px)', 'translateY(50%)', 0.5, 'translate(5px, 25%)');
  Mid(TCSSPropertyID.kTransform, 'none', 'rotate(720deg)', 0.25, 'rotate(180deg)');
  Mid(TCSSPropertyID.kTransform, 'scale(2)', 'scaleX(4)', 0.5, 'scale(3, 1.5)');
  Mid(TCSSPropertyID.kTransform, 'none', 'rotateX(90deg) scale(3)', 0.5, 'rotate3d(1, 0, 0, 45deg) scale(2, 2)');
  Mid(TCSSPropertyID.kTransform, 'perspective(100px)', 'perspective(none)', 0.5, 'perspective(200px)');
  Mid(TCSSPropertyID.kScale, 'none', '3', 0.5, '2');
  Mid(TCSSPropertyID.kRotate, 'none', '90deg', 0.5, '45deg');
  Mid(TCSSPropertyID.kTranslate, '10px', '10px 20px', 0.5, '10px 10px');
end;

procedure SameMatrix(const Wanted, Got: TTransform; const What: string);
var
  I, J: LongInt;
begin
  for I := 0 to 3 do
    for J := 0 to 3 do
      EXPECT_TRUE(Abs(Wanted.RC[I, J] - Got.RC[I, J]) < 1E-5,
        Format('%s: %.6g and not %.6g in row %d, column %d', [What, Got.RC[I, J], Wanted.RC[I, J], I, J]));
end;

{ What does not go together is blended as a matrix. }
procedure Matrices;
var
  Size: TSizeF;

  function MatrixOf(Value: TCSSValue): TTransform;
  begin
    ApplyTransformValue(Value, 1, Size, Result);
  end;

  procedure Check(const A, B: UnicodeString; T: Double; const Wanted: UnicodeString);
  const
    ID = TCSSPropertyID.kTransform;
  begin
    SameMatrix(MatrixOf(Value(ID, Wanted)), MatrixOf(InterpolateValues(ID, Value(ID, A), Value(ID, B), T)),
      string(A + ' ' + B));
  end;

begin
  Size := TSizeF.Create(100, 200);
  Check('translateX(50%)', 'scale(3)', 0.5, 'translateX(25px) scale(2)');
  Check('rotate(90deg)', 'translateY(50%)', 0.5, 'translateY(50px) rotate(45deg)');
  Check('scale(2) rotate(90deg)', 'scale(4) translateX(10px)', 0.5, 'scale(3) translateX(5px) rotate(45deg)');
  Check('rotateY(60deg) translateX(1px)', 'scale(1) translateX(1px)', 0.5,
    'translate3d(0.75px, 0px, -0.4330127px) rotateY(30deg)');
  Check('matrix(1, 0, 0, 1, 0, 0)', 'matrix(0, 1, -1, 0, 0, 0)', 0.5, 'rotate(45deg)');
end;

{ taken apart and put together it is the same }
procedure Decompose;

  procedure Check(const M: TTransform; const What: string);
  var
    Parts: TDecomposedTransform;
    Whole: TTransform;
    W: Double;
    I, J: LongInt;
  begin
    EXPECT_TRUE(DecomposeTransform(M, Parts), What);
    { all sixteen numbers times the same one do the same as before, so the last one may be 1 }
    W := M.RC[3, 3];
    Whole := ComposeTransform(Parts);
    for I := 0 to 3 do
      for J := 0 to 3 do Whole.RC[I, J] := Whole.RC[I, J] * W;
    SameMatrix(M, Whole, What);
  end;

var
  M: TTransform;
  Parts: TDecomposedTransform;
begin
  Check(TTransform.Affine(1, 2, 3, 4, 5, 6), 'plane');
  Check(TTransform.Affine(-1, 0, 0, 1, 5, 6), 'turned over');
  M := TTransform.Scaling(2, 3);
  M.ApplyPerspectiveDepth(500);
  M.Translate3d(1, 2, 3);
  M.RotateAbout(1, 2, 3, 70);
  M.Skew(10, 20);
  M.Scale3d(2, -3, 4);
  Check(M, 'space');
  M.RotateAbout(1, 0, 0, 180);
  Check(M, 'turned by half');
  EXPECT_FALSE(DecomposeTransform(TTransform.Scaling(0, 1), Parts), 'flat');
end;

procedure RegisterTests;
begin
  TEST('CubicBezierTest', 'Basic', Basic);
  TEST('CubicBezierTest', 'Overshoot', Overshoot);
  TEST('CubicBezierTest', 'Slopes', Slopes);
  TEST('TimingTest', 'Steps', Steps);
  TEST('TimingTest', 'PhasesAndRuns', PhasesAndRuns);
  TEST('InterpolationTest', 'Numbers', Numbers);
  TEST('InterpolationTest', 'ColorsAndLists', ColorsAndLists);
  TEST('InterpolationTest', 'Transforms', Transforms);
  TEST('InterpolationTest', 'Matrices', Matrices);
  TEST('DecomposedTransformTest', 'Decompose', Decompose);
end;

end.
