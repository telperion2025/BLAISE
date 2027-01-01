{ blink.svg_path - the outline that the attribute d of a path describes. After Chromium 150's
  third_party/blink/renderer/core/svg/: svg_path_data.h, svg_path_string_source.*, svg_path_parser.*,
  svg_path_builder.* and svg_point_list.*. Copyright (C) 2002, 2003 The Karbon Developers, 2006 Alexander Kellett, Rob
  Buis, 2007, 2009 Apple Inc. All rights reserved. Copyright (C) Research In Motion Limited 2010. All rights reserved.
  Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - The segments are kept as they are, and not packed into a string of bytes. }
unit blink.svg_path;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}{$pointermath on}

interface

uses
  gfx.geometry, skia.path, blink.svg_parser_utilities;

type
  { those from kMoveToAbs on are in pairs: from the origin, and from where the last one ended }
  TSVGPathSegType = (
    kUnknown, kClosePath, kMoveToAbs, kMoveToRel, kLineToAbs, kLineToRel, kCurveToCubicAbs, kCurveToCubicRel,
    kCurveToQuadraticAbs, kCurveToQuadraticRel, kArcAbs, kArcRel, kLineToHorizontalAbs, kLineToHorizontalRel,
    kLineToVerticalAbs, kLineToVerticalRel, kCurveToCubicSmoothAbs, kCurveToCubicSmoothRel,
    kCurveToQuadraticSmoothAbs, kCurveToQuadraticSmoothRel);

  TSVGPathSegment = record
    Command: TSVGPathSegType;
    TargetPoint: TPointF;
    { of an arc: its radii, and its angle in X of the second }
    Point1, Point2: TPointF;
    ArcLarge, ArcSweep: Boolean;
  end;
  TSVGPathSegments = array of TSVGPathSegment;
  TPointFs = array of TPointF;

  TSVGPathError = (kNone, kExpectedArcFlag, kExpectedMoveToCommand, kExpectedNumber, kExpectedPathCommand);

  { takes a text apart }
  TSVGPathStringSource = record
  private
    FText: UnicodeString;
    FCursor: TSVGCursor;
    FPrevious: TSVGPathSegType;
    FError: TSVGPathError;
    FErrorPlace: SizeInt;
    procedure Fail(Error: TSVGPathError);
    function Number: Single;
    function Point: TPointF;
    function ArcFlag: Boolean;
  public
    procedure Init(const Text: UnicodeString);
    function HasMoreData: Boolean;
    { kUnknown if it is wrong }
    function ParseSegment: TSVGPathSegment;
    property Error: TSVGPathError read FError;
    { how many letters are before it }
    property ErrorPlace: SizeInt read FErrorPlace;
  end;

  { gives segments again as lines and cubic curves from the origin }
  TSVGPathNormalizer = class
  private
    FControlPoint, FCurrentPoint, FSubPathPoint: TPointF;
    FLastCommand: TSVGPathSegType;
  protected
    { gets what they have become }
    procedure Consume(const Segment: TSVGPathSegment); virtual; abstract;
    { False if a line is all that is left of it }
    function DecomposeArc(const Segment: TSVGPathSegment; out Curves: TSVGPathSegments): Boolean;
    property CurrentPoint: TPointF read FCurrentPoint;
  public
    procedure EmitSegment(const Segment: TSVGPathSegment); virtual;
  end;

{ False if something is wrong with it. Segments are those before that }
function ParseSVGPath(const Text: UnicodeString; out Segments: TSVGPathSegments): Boolean;
function BuildPath(const Segments: TSVGPathSegments; IsEvenOdd: Boolean = False): TSkPath;
{ with its points counted from the origin, if the last one ended at Current and the line began at SubPath. Its Command
  stays as it is }
function Absolute(const Segment: TSVGPathSegment; const Current, SubPath: TPointF): TSVGPathSegment;
{ the same outline, all of it counted from the origin }
function AbsoluteSegments(const Segments: TSVGPathSegments): TSVGPathSegments;
{ as d has it }
function TextOfPath(const Segments: TSVGPathSegments): UnicodeString;
function SameSegments(const A, B: TSVGPathSegments): Boolean;
{ the points of a polygon. If something is wrong with them there are none }
function ParseSVGPoints(const Text: UnicodeString; out Points: TPointFs): Boolean;

implementation

uses
  Math, skia.geometry, skia.rect, libm.singles, blink.affine_transform, blink.math_functions,
  blink.string_functions;

const
  kPiFloat: Single = 3.14159265358979323846;

{ Capital letters are for places counted from the origin, small ones for places counted from where the last one ended. }
function SegTypeOfLetter(C: WideChar): TSVGPathSegType;
begin
  case C of
    'Z', 'z': Result := TSVGPathSegType.kClosePath;
    'M': Result := TSVGPathSegType.kMoveToAbs;
    'm': Result := TSVGPathSegType.kMoveToRel;
    'L': Result := TSVGPathSegType.kLineToAbs;
    'l': Result := TSVGPathSegType.kLineToRel;
    'C': Result := TSVGPathSegType.kCurveToCubicAbs;
    'c': Result := TSVGPathSegType.kCurveToCubicRel;
    'Q': Result := TSVGPathSegType.kCurveToQuadraticAbs;
    'q': Result := TSVGPathSegType.kCurveToQuadraticRel;
    'A': Result := TSVGPathSegType.kArcAbs;
    'a': Result := TSVGPathSegType.kArcRel;
    'H': Result := TSVGPathSegType.kLineToHorizontalAbs;
    'h': Result := TSVGPathSegType.kLineToHorizontalRel;
    'V': Result := TSVGPathSegType.kLineToVerticalAbs;
    'v': Result := TSVGPathSegType.kLineToVerticalRel;
    'S': Result := TSVGPathSegType.kCurveToCubicSmoothAbs;
    's': Result := TSVGPathSegType.kCurveToCubicSmoothRel;
    'T': Result := TSVGPathSegType.kCurveToQuadraticSmoothAbs;
    't': Result := TSVGPathSegType.kCurveToQuadraticSmoothRel;
  else
    Result := TSVGPathSegType.kUnknown;
  end;
end;

{ TSVGPathStringSource }

procedure TSVGPathStringSource.Init(const Text: UnicodeString);
begin
  FText := Text;
  FCursor.Init(FText);
  FCursor.SkipSpaces;
  FPrevious := TSVGPathSegType.kUnknown;
  FError := TSVGPathError.kNone;
  FErrorPlace := 0;
end;

function TSVGPathStringSource.HasMoreData: Boolean;
begin
  Result := not FCursor.AtEnd;
end;

{ The first error counts. }
procedure TSVGPathStringSource.Fail(Error: TSVGPathError);
begin
  if FError <> TSVGPathError.kNone then
    Exit;
  FError := Error;
  FErrorPlace := FCursor.Current - PWideChar(FText);
end;

function TSVGPathStringSource.Number: Single;
begin
  if not FCursor.ParseNumber(Result) then
    Fail(TSVGPathError.kExpectedNumber);
end;

function TSVGPathStringSource.Point: TPointF;
begin
  Result.X := Number;
  Result.Y := Number;
end;

{ no space is needed after it }
function TSVGPathStringSource.ArcFlag: Boolean;
begin
  Result := False;
  if FCursor.AtEnd or (FCursor.Current^ <> '0') and (FCursor.Current^ <> '1') then
  begin
    Fail(TSVGPathError.kExpectedArcFlag);
    Exit;
  end;
  Result := FCursor.Current^ = '1';
  Inc(FCursor.Current);
  FCursor.SkipSpacesOrDelimiter;
end;

{ Reads one letter with its numbers. Of an unknown command everything before it is still drawn. }
function TSVGPathStringSource.ParseSegment: TSVGPathSegment;
var
  Next: WideChar;
  Command: TSVGPathSegType;
begin
  Result := Default(TSVGPathSegment);
  Next := FCursor.Current^;
  Command := SegTypeOfLetter(Next);
  if FPrevious = TSVGPathSegType.kUnknown then
  begin
    if (Command <> TSVGPathSegType.kMoveToAbs) and (Command <> TSVGPathSegType.kMoveToRel) then
    begin
      Fail(TSVGPathError.kExpectedMoveToCommand);
      Exit;
    end;
    Inc(FCursor.Current);
  end
  else if Command <> TSVGPathSegType.kUnknown then
    Inc(FCursor.Current)
  else
  begin
    { a number: it is the last letter again, but that of a move is a line then }
    if not ((Next >= '0') and (Next <= '9') or (Next = '+') or (Next = '-') or (Next = '.')) or
      (FPrevious = TSVGPathSegType.kClosePath) then
    begin
      Fail(TSVGPathError.kExpectedPathCommand);
      Exit;
    end;
    case FPrevious of
      TSVGPathSegType.kMoveToAbs: Command := TSVGPathSegType.kLineToAbs;
      TSVGPathSegType.kMoveToRel: Command := TSVGPathSegType.kLineToRel;
    else
      Command := FPrevious;
    end;
  end;
  FPrevious := Command;
  Result.Command := Command;
  case Command of
    TSVGPathSegType.kClosePath:
      FCursor.SkipSpaces;
    TSVGPathSegType.kLineToHorizontalAbs, TSVGPathSegType.kLineToHorizontalRel:
      Result.TargetPoint.X := Number;
    TSVGPathSegType.kLineToVerticalAbs, TSVGPathSegType.kLineToVerticalRel:
      Result.TargetPoint.Y := Number;
    TSVGPathSegType.kCurveToCubicAbs, TSVGPathSegType.kCurveToCubicRel:
      begin
        Result.Point1 := Point;
        Result.Point2 := Point;
        Result.TargetPoint := Point;
      end;
    TSVGPathSegType.kCurveToCubicSmoothAbs, TSVGPathSegType.kCurveToCubicSmoothRel:
      begin
        Result.Point2 := Point;
        Result.TargetPoint := Point;
      end;
    TSVGPathSegType.kCurveToQuadraticAbs, TSVGPathSegType.kCurveToQuadraticRel:
      begin
        Result.Point1 := Point;
        Result.TargetPoint := Point;
      end;
    TSVGPathSegType.kArcAbs, TSVGPathSegType.kArcRel:
      begin
        Result.Point1 := Point;
        Result.Point2.X := Number;
        Result.ArcLarge := ArcFlag;
        Result.ArcSweep := ArcFlag;
        Result.TargetPoint := Point;
      end;
  else
    Result.TargetPoint := Point;
  end;
  if FError <> TSVGPathError.kNone then
    Result.Command := TSVGPathSegType.kUnknown;
end;

{ Reads the "d" of a path. False if it has an error: then Segments has what came before that. }
function ParseSVGPath(const Text: UnicodeString; out Segments: TSVGPathSegments): Boolean;
var
  Source: TSVGPathStringSource;
  Segment: TSVGPathSegment;
  Count: SizeInt;
begin
  Segments := nil;
  Count := 0;
  Result := True;
  Source.Init(Text);
  while Source.HasMoreData do
  begin
    Segment := Source.ParseSegment;
    if Segment.Command = TSVGPathSegType.kUnknown then
    begin
      Result := False;
      Break;
    end;
    if Count = Length(Segments) then
      SetLength(Segments, Count * 2 + 8);
    Segments[Count] := Segment;
    Inc(Count);
  end;
  SetLength(Segments, Count);
end;

{ Reads the "points" of a <polygon> or <polyline>. A number that is left over is ignored. }
function ParseSVGPoints(const Text: UnicodeString; out Points: TPointFs): Boolean;
var
  Cursor: TSVGCursor;
  X, Number: Single;
  IsSecond: Boolean;
  Count: SizeInt;
begin
  Points := nil;
  Count := 0;
  X := 0;
  IsSecond := False;
  Cursor.Init(Text);
  Cursor.SkipSpaces;
  while not Cursor.AtEnd do
  begin
    if not Cursor.ParseNumber(Number, TSVGWhitespaceMode.kDisallow) then
    begin
      Points := nil;
      Exit(False);
    end;
    if IsSecond then
    begin
      if Count = Length(Points) then
        SetLength(Points, Count * 2 + 8);
      Points[Count] := TPointF.Create(X, Number);
      Inc(Count);
    end
    else
      X := Number;
    IsSecond := not IsSecond;
    Cursor.SkipSpacesOrDelimiter;
  end;
  SetLength(Points, Count);
  Result := True;
end;

function IsCubic(Command: TSVGPathSegType): Boolean;
begin
  Result := Command in [TSVGPathSegType.kCurveToCubicAbs, TSVGPathSegType.kCurveToCubicRel,
    TSVGPathSegType.kCurveToCubicSmoothAbs, TSVGPathSegType.kCurveToCubicSmoothRel];
end;

function IsQuadratic(Command: TSVGPathSegType): Boolean;
begin
  Result := Command in [TSVGPathSegType.kCurveToQuadraticAbs, TSVGPathSegType.kCurveToQuadraticRel,
    TSVGPathSegType.kCurveToQuadraticSmoothAbs, TSVGPathSegType.kCurveToQuadraticSmoothRel];
end;

{ the segment with its points from the origin. Which letter it had stays }
function Absolute(const Segment: TSVGPathSegment; const Current, SubPath: TPointF): TSVGPathSegment;
begin
  Result := Segment;
  case Segment.Command of
    TSVGPathSegType.kClosePath:
      Result.TargetPoint := SubPath;
    TSVGPathSegType.kLineToHorizontalAbs:
      Result.TargetPoint.Y := Current.Y;
    TSVGPathSegType.kLineToVerticalAbs:
      Result.TargetPoint.X := Current.X;
  else
    { In the enumeration each small letter follows its capital and has an odd number. }
    if not Odd(Ord(Segment.Command)) then
      Exit;
    Result.TargetPoint := Current + Segment.TargetPoint;
    if Segment.Command <> TSVGPathSegType.kArcRel then
    begin
      Result.Point1 := Current + Segment.Point1;
      Result.Point2 := Current + Segment.Point2;
    end;
  end;
end;

{ The same path with capital letters only. }
function AbsoluteSegments(const Segments: TSVGPathSegments): TSVGPathSegments;
var
  Current, SubPath: TPointF;
  Whole: TSVGPathSegment;
  I: SizeInt;
begin
  Result := nil;
  SetLength(Result, Length(Segments));
  Current := TPointF.Create(0, 0);
  SubPath := Current;
  for I := 0 to High(Segments) do
  begin
    Whole := Absolute(Segments[I], Current, SubPath);
    if (Whole.Command >= TSVGPathSegType.kMoveToAbs) and Odd(Ord(Whole.Command)) then
      Dec(Whole.Command);
    Result[I] := Whole;
    Current := Whole.TargetPoint;
    if Whole.Command = TSVGPathSegType.kMoveToAbs then
      SubPath := Current;
  end;
end;

{ Writes a path the way that path() is written in CSS. }
function TextOfPath(const Segments: TSVGPathSegments): UnicodeString;
const
  kLetters: array[TSVGPathSegType] of WideChar = (#32, 'Z', 'M', 'm', 'L', 'l', 'C', 'c', 'Q', 'q', 'A', 'a', 'H', 'h',
    'V', 'v', 'S', 's', 'T', 't');
  kFlags: array[Boolean] of string[2] = (' 0', ' 1');
var
  Segment: TSVGPathSegment;

  function PointText(const P: TPointF): UnicodeString;
  begin
    Result := ' ' + NumberToText(P.X) + ' ' + NumberToText(P.Y);
  end;

begin
  Result := '';
  for Segment in Segments do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + kLetters[Segment.Command];
    case Segment.Command of
      TSVGPathSegType.kClosePath: ;
      TSVGPathSegType.kLineToHorizontalAbs, TSVGPathSegType.kLineToHorizontalRel:
        Result := Result + ' ' + NumberToText(Segment.TargetPoint.X);
      TSVGPathSegType.kLineToVerticalAbs, TSVGPathSegType.kLineToVerticalRel:
        Result := Result + ' ' + NumberToText(Segment.TargetPoint.Y);
      TSVGPathSegType.kCurveToCubicAbs, TSVGPathSegType.kCurveToCubicRel:
        Result := Result + PointText(Segment.Point1) + PointText(Segment.Point2) + PointText(Segment.TargetPoint);
      TSVGPathSegType.kCurveToCubicSmoothAbs, TSVGPathSegType.kCurveToCubicSmoothRel:
        Result := Result + PointText(Segment.Point2) + PointText(Segment.TargetPoint);
      TSVGPathSegType.kCurveToQuadraticAbs, TSVGPathSegType.kCurveToQuadraticRel:
        Result := Result + PointText(Segment.Point1) + PointText(Segment.TargetPoint);
      TSVGPathSegType.kArcAbs, TSVGPathSegType.kArcRel:
        Result := Result + PointText(Segment.Point1) + ' ' + NumberToText(Segment.Point2.X)
          + UnicodeString(kFlags[Segment.ArcLarge]) + UnicodeString(kFlags[Segment.ArcSweep])
          + PointText(Segment.TargetPoint);
    else
      Result := Result + PointText(Segment.TargetPoint);
    end;
  end;
end;

function SameSegments(const A, B: TSVGPathSegments): Boolean;
var
  I: SizeInt;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for I := 0 to High(A) do
    if (A[I].Command <> B[I].Command) or (A[I].TargetPoint <> B[I].TargetPoint) or (A[I].Point1 <> B[I].Point1)
      or (A[I].Point2 <> B[I].Point2) or (A[I].ArcLarge <> B[I].ArcLarge) or (A[I].ArcSweep <> B[I].ArcSweep) then
      Exit(False);
  Result := True;
end;

{ Makes a path that can be drawn. }
function BuildPath(const Segments: TSVGPathSegments; IsEvenOdd: Boolean): TSkPath;
const
  kSizes: array[Boolean] of TSkArcSize = (kSkSmallArc, kSkLargeArc);
  kSweeps: array[Boolean] of TSkPathDirection = (kSkPathCCW, kSkPathCW);
var
  Builder: TSkPathBuilder;
  Current, SubPath, LastControl: TPointF;
  LastCommand: TSVGPathSegType;
  S: TSVGPathSegment;
  I: SizeInt;

  { straight on from the last curve, if that was one of the same sort }
  function SmoothControl(LastWasSame: Boolean): TPointF;
  begin
    Result := Current;
    if LastWasSame then
      Result := Result + (Current - LastControl);
  end;

begin
  if IsEvenOdd then
    Builder.FillType := kSkEvenOdd;
  Current := TPointF.Create(0, 0);
  SubPath := Current;
  LastControl := Current;
  LastCommand := TSVGPathSegType.kUnknown;
  for I := 0 to High(Segments) do
  begin
    S := Absolute(Segments[I], Current, SubPath);
    case S.Command of
      TSVGPathSegType.kClosePath:
        Builder.Close;
      TSVGPathSegType.kMoveToAbs, TSVGPathSegType.kMoveToRel:
        begin
          Builder.MoveTo(S.TargetPoint.X, S.TargetPoint.Y);
          SubPath := S.TargetPoint;
        end;
      TSVGPathSegType.kCurveToQuadraticAbs, TSVGPathSegType.kCurveToQuadraticRel,
      TSVGPathSegType.kCurveToQuadraticSmoothAbs, TSVGPathSegType.kCurveToQuadraticSmoothRel:
        begin
          if S.Command >= TSVGPathSegType.kCurveToQuadraticSmoothAbs then
            S.Point1 := SmoothControl(IsQuadratic(LastCommand));
          Builder.QuadTo(S.Point1.X, S.Point1.Y, S.TargetPoint.X, S.TargetPoint.Y);
          LastControl := S.Point1;
        end;
      TSVGPathSegType.kCurveToCubicAbs, TSVGPathSegType.kCurveToCubicRel,
      TSVGPathSegType.kCurveToCubicSmoothAbs, TSVGPathSegType.kCurveToCubicSmoothRel:
        begin
          if S.Command >= TSVGPathSegType.kCurveToCubicSmoothAbs then
            S.Point1 := SmoothControl(IsCubic(LastCommand));
          Builder.CubicTo(S.Point1.X, S.Point1.Y, S.Point2.X, S.Point2.Y, S.TargetPoint.X, S.TargetPoint.Y);
          LastControl := S.Point2;
        end;
      TSVGPathSegType.kArcAbs, TSVGPathSegType.kArcRel:
        Builder.ArcTo(TSkPoint.Make(S.Point1.X, S.Point1.Y), S.Point2.X, kSizes[S.ArcLarge], kSweeps[S.ArcSweep],
          TSkPoint.Make(S.TargetPoint.X, S.TargetPoint.Y));
    else
      Builder.LineTo(S.TargetPoint.X, S.TargetPoint.Y);
    end;
    Current := S.TargetPoint;
    LastCommand := S.Command;
  end;
  Result := Builder.Detach;
end;

{ TSVGPathNormalizer }

{ The point opposite of P. }
function Reflected(const Around, P: TPointF): TPointF;
begin
  Result := TPointF.Create(2 * Around.X - P.X, 2 * Around.Y - P.Y);
end;

{ A third of the way from B to A. A quadratic curve becomes a cubic one with such control points. }
function Blend(const A, B: TPointF): TPointF;
const
  kThird: Single = 1 / 3;
begin
  Result := TPointF.Create(Single(A.X + 2 * B.X) * kThird, Single(A.Y + 2 * B.Y) * kThird);
end;

{ Passes the segment on as moves, lines, cubic curves and closings, all counted from the origin. }
procedure TSVGPathNormalizer.EmitSegment(const Segment: TSVGPathSegment);
var
  S: TSVGPathSegment;
  Curves: TSVGPathSegments;
  IsArc: Boolean;
  I: LongInt;
begin
  S := Absolute(Segment, FCurrentPoint, FSubPathPoint);
  IsArc := False;
  Curves := nil;
  case Segment.Command of
    TSVGPathSegType.kClosePath: ;
    TSVGPathSegType.kMoveToAbs, TSVGPathSegType.kMoveToRel:
      begin
        FSubPathPoint := S.TargetPoint;
        S.Command := TSVGPathSegType.kMoveToAbs;
      end;
    TSVGPathSegType.kCurveToCubicAbs, TSVGPathSegType.kCurveToCubicRel,
    TSVGPathSegType.kCurveToCubicSmoothAbs, TSVGPathSegType.kCurveToCubicSmoothRel:
      begin
        if Segment.Command >= TSVGPathSegType.kCurveToCubicSmoothAbs then
          if IsCubic(FLastCommand) then
            S.Point1 := Reflected(FCurrentPoint, FControlPoint)
          else
            S.Point1 := FCurrentPoint;
        FControlPoint := S.Point2;
        S.Command := TSVGPathSegType.kCurveToCubicAbs;
      end;
    TSVGPathSegType.kCurveToQuadraticAbs, TSVGPathSegType.kCurveToQuadraticRel,
    TSVGPathSegType.kCurveToQuadraticSmoothAbs, TSVGPathSegType.kCurveToQuadraticSmoothRel:
      begin
        if Segment.Command >= TSVGPathSegType.kCurveToQuadraticSmoothAbs then
          if IsQuadratic(FLastCommand) then
            S.Point1 := Reflected(FCurrentPoint, FControlPoint)
          else
            S.Point1 := FCurrentPoint;
        FControlPoint := S.Point1;
        S.Point1 := Blend(FCurrentPoint, FControlPoint);
        S.Point2 := Blend(S.TargetPoint, FControlPoint);
        S.Command := TSVGPathSegType.kCurveToCubicAbs;
      end;
    TSVGPathSegType.kArcAbs, TSVGPathSegType.kArcRel:
      begin
        IsArc := DecomposeArc(S, Curves);
        S.Command := TSVGPathSegType.kLineToAbs;
      end;
  else
    S.Command := TSVGPathSegType.kLineToAbs;
  end;
  if IsArc then
    for I := 0 to High(Curves) do
      Consume(Curves[I])
  else
    Consume(S);
  FCurrentPoint := S.TargetPoint;
  if not IsCubic(Segment.Command) and not IsQuadratic(Segment.Command) then
    FControlPoint := FCurrentPoint;
  FLastCommand := Segment.Command;
end;

{ Makes cubic curves of a part of an ellipse. False if it is just a line. }
function TSVGPathNormalizer.DecomposeArc(const Segment: TSVGPathSegment; out Curves: TSVGPathSegments): Boolean;
var
  RX, RY, Angle, RadiiScale, Factor, Theta1, Theta2, ThetaArc, StartTheta, EndTheta, T: Single;
  SinStart, CosStart, SinEnd, CosEnd: Single;
  M: TAffineTransform;
  Middle, Point1, Point2, Center, Target: TPointF;
  Delta: TPointF;
  Count, I: LongInt;
begin
  Curves := nil;
  RX := Abs(Segment.Point1.X);
  RY := Abs(Segment.Point1.Y);
  if (RX = 0) or (RY = 0) or (Segment.TargetPoint = FCurrentPoint) then
    Exit(False);
  Angle := Segment.Point2.X;
  Delta := FCurrentPoint - Segment.TargetPoint;
  M := TAffineTransform.Identity;
  M.Rotate(-Angle);
  Middle := M.MapPoint(TPointF.Create(Delta.X * 0.5, Delta.Y * 0.5));
  { radii that are too small become as large as they have to be }
  RadiiScale := Single(Single(Middle.X * Middle.X) / Single(RX * RX)) +
    Single(Single(Middle.Y * Middle.Y) / Single(RY * RY));
  if RadiiScale > 1 then
  begin
    RX := RX * Single(Sqrt(RadiiScale));
    RY := RY * Single(Sqrt(RadiiScale));
  end;
  { from here on it is a circle with a radius of 1 }
  M := TAffineTransform.Identity;
  M.Scale(Single(1 / RX), Single(1 / RY));
  M.Rotate(-Angle);
  Point1 := M.MapPoint(FCurrentPoint);
  Point2 := M.MapPoint(Segment.TargetPoint);
  Delta := Point2 - Point1;
  Factor := ClampToFloat(Sqrt(StdMax(Double(1) / Delta.LengthSquared - 0.25, 0)));
  if Segment.ArcSweep = Segment.ArcLarge then
    Factor := -Factor;
  Delta := TPointF.Create(Delta.X * Factor, Delta.Y * Factor);
  Center := Point1 + Point2;
  Center := TPointF.Create(Center.X * 0.5, Center.Y * 0.5);
  Center := TPointF.Create(Center.X - Delta.Y, Center.Y + Delta.X);
  Theta1 := Atan2F(Point1.Y - Center.Y, Point1.X - Center.X);
  Theta2 := Atan2F(Point2.Y - Center.Y, Point2.X - Center.X);
  ThetaArc := Theta2 - Theta1;
  if (ThetaArc < 0) and Segment.ArcSweep then
    ThetaArc := ThetaArc + 2 * kPiFloat
  else if (ThetaArc > 0) and not Segment.ArcSweep then
    ThetaArc := ThetaArc - 2 * kPiFloat;
  M := TAffineTransform.Identity;
  M.Rotate(Angle);
  M.Scale(RX, RY);
  { with a little more than a right angle for each, or what is lost on the way makes one too many }
  Count := Ceil(Abs(Single(ThetaArc / Single(kPiFloat / 2 + Single(0.001)))));
  SetLength(Curves, Count);
  for I := 0 to Count - 1 do
  begin
    StartTheta := Theta1 + Single(Single(I * ThetaArc) / Count);
    EndTheta := Theta1 + Single(Single((I + 1) * ThetaArc) / Count);
    T := Single(8 / 6) * TanF(Single(0.25) * Single(EndTheta - StartTheta));
    if IsNan(T) or IsInfinite(T) then
      Exit(False);
    SinStart := SinF(StartTheta);
    CosStart := CosF(StartTheta);
    SinEnd := SinF(EndTheta);
    CosEnd := CosF(EndTheta);
    Point1 := TPointF.Create(CosStart - Single(T * SinStart), SinStart + Single(T * CosStart)) + Center;
    Target := TPointF.Create(CosEnd, SinEnd) + Center;
    Point2 := TPointF.Create(Target.X + Single(T * SinEnd), Target.Y - Single(T * CosEnd));
    Curves[I] := Default(TSVGPathSegment);
    Curves[I].Command := TSVGPathSegType.kCurveToCubicAbs;
    Curves[I].Point1 := M.MapPoint(Point1);
    Curves[I].Point2 := M.MapPoint(Point2);
    Curves[I].TargetPoint := M.MapPoint(Target);
  end;
  Result := True;
end;

end.
