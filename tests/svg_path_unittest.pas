{ svg_path_unittest - after Chromium 150's third_party/blink/renderer/core/svg/svg_path_parser_test.cc. Copyright 2015
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. The tests of arcs,
  points and markers are written for BLAISE. }
unit svg_path_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, gfx.geometry, skia.path, skia.rect, blink.svg_path, blink.svg_marker_data;

{ up to six digits }
function Number(Value: Double): string;
begin
  Result := FloatToStrF(Value, ffGeneral, 6, 0);
end;

{ the path as text again, always written in the same way }
function PathText(const Segments: TSVGPathSegments): string;
const
  kLetters: array[TSVGPathSegType] of Char = (
    '?', 'Z', 'M', 'm', 'L', 'l', 'C', 'c', 'Q', 'q', 'A', 'a', 'H', 'h', 'V', 'v', 'S', 's', 'T', 't');

  function Point(const P: TPointF): string;
  begin
    Result := ' ' + Number(P.X) + ' ' + Number(P.Y);
  end;

var
  I: LongInt;
begin
  Result := '';
  for I := 0 to High(Segments) do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + kLetters[Segments[I].Command];
    { each letter needs other numbers }
    case kLetters[Segments[I].Command] of
      'Z': ;
      'H', 'h': Result := Result + ' ' + Number(Segments[I].TargetPoint.X);
      'V', 'v': Result := Result + ' ' + Number(Segments[I].TargetPoint.Y);
      'C', 'c': Result := Result + Point(Segments[I].Point1) + Point(Segments[I].Point2);
      'S', 's': Result := Result + Point(Segments[I].Point2);
      'Q', 'q': Result := Result + Point(Segments[I].Point1);
      'A', 'a': Result := Result + Point(Segments[I].Point1) + ' ' + Number(Segments[I].Point2.X) + ' ' +
        Number(Ord(Segments[I].ArcLarge)) + ' ' + Number(Ord(Segments[I].ArcSweep));
    end;
    { all others end with their point }
    if not (kLetters[Segments[I].Command] in ['Z', 'H', 'h', 'V', 'v']) then
      Result := Result + Point(Segments[I].TargetPoint);
  end;
end;

{ what was read before a mistake counts too }
procedure Check(const Text: UnicodeString; const Expected: string; IsValid: Boolean);
var
  Segments: TSVGPathSegments;
begin
  EXPECT_TRUE(ParseSVGPath(Text, Segments) = IsValid, string(Text));
  EXPECT_EQ(Expected, PathText(Segments));
end;

procedure Valid(const Text: UnicodeString; const Expected: string);
begin
  Check(Text, Expected, True);
end;

procedure Malformed(const Text: UnicodeString; const Expected: string);
begin
  Check(Text, Expected, False);
end;

{ each letter, big for places on the page and small for steps }
procedure Simple;
begin
  Valid('M1,2', 'M 1 2');
  Valid('m1,2', 'm 1 2');
  Valid('M100,200 m3,4', 'M 100 200 m 3 4');
  Valid('M100,200 L3,4', 'M 100 200 L 3 4');
  Valid('M100,200 l3,4', 'M 100 200 l 3 4');
  Valid('M100,200 H3', 'M 100 200 H 3');
  Valid('M100,200 h3', 'M 100 200 h 3');
  Valid('M100,200 V3', 'M 100 200 V 3');
  Valid('M100,200 v3', 'M 100 200 v 3');
  Valid('M100,200 Z', 'M 100 200 Z');
  Valid('M100,200 z', 'M 100 200 Z');
  Valid('M100,200 C3,4,5,6,7,8', 'M 100 200 C 3 4 5 6 7 8');
  Valid('M100,200 c3,4,5,6,7,8', 'M 100 200 c 3 4 5 6 7 8');
  Valid('M100,200 S3,4,5,6', 'M 100 200 S 3 4 5 6');
  Valid('M100,200 s3,4,5,6', 'M 100 200 s 3 4 5 6');
  Valid('M100,200 Q3,4,5,6', 'M 100 200 Q 3 4 5 6');
  Valid('M100,200 q3,4,5,6', 'M 100 200 q 3 4 5 6');
  Valid('M100,200 T3,4', 'M 100 200 T 3 4');
  Valid('M100,200 t3,4', 'M 100 200 t 3 4');
  Valid('M100,200 A3,4,5,0,0,6,7', 'M 100 200 A 3 4 5 0 0 6 7');
  Valid('M100,200 A3,4,5,1,0,6,7', 'M 100 200 A 3 4 5 1 0 6 7');
  Valid('M100,200 A3,4,5,0,1,6,7', 'M 100 200 A 3 4 5 0 1 6 7');
  Valid('M100,200 A3,4,5,1,1,6,7', 'M 100 200 A 3 4 5 1 1 6 7');
  Valid('M100,200 a3,4,5,0,0,6,7', 'M 100 200 a 3 4 5 0 0 6 7');
  Valid('M100,200 a3,4,5,0,1,6,7', 'M 100 200 a 3 4 5 0 1 6 7');
  Valid('M100,200 a3,4,5,1,0,6,7', 'M 100 200 a 3 4 5 1 0 6 7');
  Valid('M100,200 a3,4,5,1,1,6,7', 'M 100 200 a 3 4 5 1 1 6 7');
  { the two flags need nothing between them }
  Valid('M100,200 a3,4,5,006,7', 'M 100 200 a 3 4 5 0 0 6 7');
  Valid('M100,200 a3,4,5,016,7', 'M 100 200 a 3 4 5 0 1 6 7');
  Valid('M100,200 a3,4,5,106,7', 'M 100 200 a 3 4 5 1 0 6 7');
  Valid('M100,200 a3,4,5,116,7', 'M 100 200 a 3 4 5 1 1 6 7');
  { a flag is 0 or 1 }
  Malformed('M100,200 a3,4,5,2,1,6,7', 'M 100 200');
  Malformed('M100,200 a3,4,5,1,2,6,7', 'M 100 200');
  Valid('M100,200 a0,4,5,0,0,10,0 a4,0,5,0,0,0,10 a0,0,5,0,0,-10,0 z',
    'M 100 200 a 0 4 5 0 0 10 0 a 4 0 5 0 0 0 10 a 0 0 5 0 0 -10 0 Z');
  { more points after a move are lines }
  Valid('M1,2,3,4', 'M 1 2 L 3 4');
  Valid('m100,200,3,4', 'm 100 200 l 3 4');
  { a sign or a second point begins a new number }
  Valid('M 100-200', 'M 100 -200');
  Valid('M 0.6.5', 'M 0.6 0.5');
  Valid(' M1,2', 'M 1 2');
  Valid('  M1,2', 'M 1 2');
  Valid(#9'M1,2', 'M 1 2');
  Valid(#10'M1,2', 'M 1 2');
  Valid(#13'M1,2', 'M 1 2');
  { this character is no blank here }
  Malformed(#11'M1,2', '');
  Malformed('xM1,2', '');
  Valid('M1,2 ', 'M 1 2');
  Valid('M1,2'#9, 'M 1 2');
  Valid('M1,2'#10, 'M 1 2');
  Valid('M1,2'#13, 'M 1 2');
  Malformed('M1,2'#11, 'M 1 2');
  Malformed('M1,2x', 'M 1 2');
  Malformed('M1,2 L40,0#90', 'M 1 2 L 40 0');
  Valid('', '');
  Valid(' ', '');
  Malformed('x', '');
  { it must begin with a move }
  Malformed('L1,2', '');
  Valid('M.1 .2 L.3 .4 .5 .6', 'M 0.1 0.2 L 0.3 0.4 L 0.5 0.6');
  Malformed('M', '');
  Malformed('M', '');
  { nothing may follow after it but a letter }
  Malformed('M1,1Z0', 'M 1 1 Z');
  Malformed('M1,1z0', 'M 1 1 Z');
  { the same letter again need not be written }
  Valid('M1,1h2,3', 'M 1 1 h 2 h 3');
  Valid('M1,1H2,3', 'M 1 1 H 2 H 3');
  Valid('M1,1v2,3', 'M 1 1 v 2 v 3');
  Valid('M1,1V2,3', 'M 1 1 V 2 V 3');
  { a number is left over }
  Malformed('M1,1c2,3 4,5 6,7 8', 'M 1 1 c 2 3 4 5 6 7');
  Valid('M1,1c2,3 4,5 6,7 8,9 10,11 12,13', 'M 1 1 c 2 3 4 5 6 7 c 8 9 10 11 12 13');
  Malformed('M1,1C2,3 4,5 6,7 8', 'M 1 1 C 2 3 4 5 6 7');
  Valid('M1,1C2,3 4,5 6,7 8,9 10,11 12,13', 'M 1 1 C 2 3 4 5 6 7 C 8 9 10 11 12 13');
  Malformed('M1,1s2,3 4,5 6', 'M 1 1 s 2 3 4 5');
  Valid('M1,1s2,3 4,5 6,7 8,9', 'M 1 1 s 2 3 4 5 s 6 7 8 9');
  Malformed('M1,1S2,3 4,5 6', 'M 1 1 S 2 3 4 5');
  Valid('M1,1S2,3 4,5 6,7 8,9', 'M 1 1 S 2 3 4 5 S 6 7 8 9');
  Malformed('M1,1q2,3 4,5 6', 'M 1 1 q 2 3 4 5');
  Valid('M1,1q2,3 4,5 6,7 8,9', 'M 1 1 q 2 3 4 5 q 6 7 8 9');
  Malformed('M1,1Q2,3 4,5 6', 'M 1 1 Q 2 3 4 5');
  Valid('M1,1Q2,3 4,5 6,7 8,9', 'M 1 1 Q 2 3 4 5 Q 6 7 8 9');
  Malformed('M1,1t2,3 4', 'M 1 1 t 2 3');
  Valid('M1,1t2,3 4,5', 'M 1 1 t 2 3 t 4 5');
  Malformed('M1,1T2,3 4', 'M 1 1 T 2 3');
  Valid('M1,1T2,3 4,5', 'M 1 1 T 2 3 T 4 5');
  Malformed('M1,1a2,3,4,0,0,5,6 7', 'M 1 1 a 2 3 4 0 0 5 6');
  Valid('M1,1a2,3,4,0,0,5,6 7,8,9,0,0,10,11', 'M 1 1 a 2 3 4 0 0 5 6 a 7 8 9 0 0 10 11');
  Malformed('M1,1A2,3,4,0,0,5,6 7', 'M 1 1 A 2 3 4 0 0 5 6');
  Valid('M1,1A2,3,4,0,0,5,6 7,8,9,0,0,10,11', 'M 1 1 A 2 3 4 0 0 5 6 A 7 8 9 0 0 10 11');
  { powers of ten, and where the numbers end }
  Valid('M1e2,10e1', 'M 100 100');
  Valid('M100e0,100', 'M 100 100');
  Valid('M1e+2,1000e-1', 'M 100 100');
  Valid('M1e2.5', 'M 100 0.5');
  Valid('M0.00000001e10 100', 'M 100 100');
  Valid('M1e-46,50 h1e38', 'M 0 50 h 1E38');
  Valid('M0,50 h1e-123456789123456789123', 'M 0 50 h 0');
  Malformed('M0,50 h1e39', 'M 0 50');
  Malformed('M0,50 h1e123456789123456789123', 'M 0 50');
  Malformed('M0,50 h1e-.5', 'M 0 50');
  Malformed('M0,50 h1e+.5', 'M 0 50');
end;

{ where the mistake is, and what was expected there }
procedure ErrorReporting;

  procedure Check(const Text: UnicodeString; Place: LongInt; Error: TSVGPathError);
  var
    Source: TSVGPathStringSource;
  begin
    Source.Init(Text);
    while Source.HasMoreData and (Source.Error = TSVGPathError.kNone) do
      Source.ParseSegment;
    EXPECT_EQ(Ord(Error), Ord(Source.Error));
    EXPECT_EQ(Place, Source.ErrorPlace);
  end;

begin
  Check(' 10 10', 1, TSVGPathError.kExpectedMoveToCommand);
  Check('L 10 10', 0, TSVGPathError.kExpectedMoveToCommand);
  Check('M 10 10 #', 8, TSVGPathError.kExpectedPathCommand);
  Check('M 10 10 E 100 100', 8, TSVGPathError.kExpectedPathCommand);
  Check('M 10 10 L100 ', 13, TSVGPathError.kExpectedNumber);
  Check('M 10 10 L100 #', 13, TSVGPathError.kExpectedNumber);
  Check('M 10 10 L100#100', 12, TSVGPathError.kExpectedNumber);
  Check('M0,0 A#,10 0 0,0 20,20', 6, TSVGPathError.kExpectedNumber);
  Check('M0,0 A10,# 0 0,0 20,20', 9, TSVGPathError.kExpectedNumber);
  Check('M0,0 A10,10 # 0,0 20,20', 12, TSVGPathError.kExpectedNumber);
  Check('M0,0 A10,10 0 0,0 #,20', 18, TSVGPathError.kExpectedNumber);
  Check('M0,0 A10,10 0 0,0 20,#', 21, TSVGPathError.kExpectedNumber);
  Check('M0,0 A10,10 0 #,0 20,20', 14, TSVGPathError.kExpectedArcFlag);
  Check('M0,0 A10,10 0 0,# 20,20', 16, TSVGPathError.kExpectedArcFlag);
  Check('M0,0 A10,10 0 0,2 20,20', 16, TSVGPathError.kExpectedArcFlag);
end;

{ the box around the path when it is drawn }
function BoundsOf(const Text: UnicodeString): string;
var
  Segments: TSVGPathSegments;
  R: TSkRect;
begin
  ParseSVGPath(Text, Segments);
  R := BuildPath(Segments).TightBounds;
  Result := Format('%.2f %.2f %.2f %.2f', [R.Left, R.Top, R.Right, R.Bottom]);
end;

procedure Building;
begin
  EXPECT_EQ('10.00 10.00 90.00 60.00', BoundsOf('M10 10 h80 v50 H10 z'));
  { the second is the first seen in a mirror }
  EXPECT_EQ('0.00 -7.50 20.00 7.50', BoundsOf('M0 0 C0 10 10 10 10 0 S 20 -10 20 0'));
  EXPECT_EQ('0.00 -5.00 20.00 5.00', BoundsOf('m0 0 q5 10 10 0 t10 0'));
  { after something else a smooth one starts straight away }
  EXPECT_EQ('0.00 0.00 20.00 0.00', BoundsOf('M0 0 L10 0 T20 0'));
  { half a circle, one way around and the other }
  EXPECT_EQ('0.00 0.00 100.00 50.00', BoundsOf('M0 50 A50 50 0 0 1 100 50'));
  EXPECT_EQ('0.00 50.00 100.00 100.00', BoundsOf('M0 50 a50 50 0 0 0 100 0'));
  { radii that are too small }
  EXPECT_EQ('0.00 0.00 100.00 50.00', BoundsOf('M0 50 A1 1 0 0 1 100 50'));
end;

{ as polyline and polygon have them }
procedure Points;
var
  P: TPointFs;
begin
  EXPECT_TRUE(ParseSVGPoints('1,2 3 4-5 6', P), 'three points');
  EXPECT_EQ(3, Length(P));
  EXPECT_DOUBLE_EQ(-5, P[2].X);
  EXPECT_DOUBLE_EQ(6, P[2].Y);
  EXPECT_TRUE(ParseSVGPoints(' 1 2 3', P), 'half a point is left out');
  EXPECT_EQ(1, Length(P));
  EXPECT_FALSE(ParseSVGPoints('1 2 x', P), 'a letter');
  EXPECT_EQ(0, Length(P));
  EXPECT_TRUE(ParseSVGPoints(' ', P), 'nothing');
  EXPECT_EQ(0, Length(P));
end;

{ where arrows can be put, and in which direction they point }
procedure Markers;

  procedure Check(const Text: UnicodeString; const Expected: string);
  const
    kNames: array[TSVGMarkerType] of string = ('start', 'mid', 'end');
  var
    Segments: TSVGPathSegments;
    Positions: TSVGMarkerPositions;
    I: LongInt;
    Found: string;
  begin
    ParseSVGPath(Text, Segments);
    Positions := MarkerPositionsOf(Segments);
    Found := '';
    for I := 0 to High(Positions) do
      Found := Found + Format('%s %.0f,%.0f %.0f; ', [kNames[Positions[I].MarkerType], Positions[I].Origin.X,
        Positions[I].Origin.Y, Positions[I].Angle]);
    EXPECT_EQ(Expected, Found);
  end;

begin
  { nothing to put one on }
  Check('', '');
  { in the middle it points between the two lines }
  Check('M0 0 L10 0 L10 10', 'start 0,0 0; mid 10,0 45; end 10,10 90; ');
  { a closed one ends where it began }
  Check('M0 0 h10 v10 h-10 z', 'start 0,0 -45; mid 10,0 45; mid 10,10 135; mid 0,10 225; end 0,0 -45; ');
  { one for the whole arc }
  Check('M0 50 A50 50 0 0 1 100 50', 'start 0,50 -90; end 100,50 90; ');
  Check('M0 0 C0 0 0 10 10 10', 'start 0,0 90; end 10,10 0; ');
end;

procedure RegisterTests;
begin
  TEST('SVGPathParserTest', 'Simple', Simple);
  TEST('SVGPathParserTest', 'ErrorReporting', ErrorReporting);
  TEST('SVGPathTest', 'Building', Building);
  TEST('SVGPathTest', 'Points', Points);
  TEST('SVGPathTest', 'Markers', Markers);
end;

end.
