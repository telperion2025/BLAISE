{ blink.css_parsing_utils_paths - reads path() and shape(). After Chromium 150's
  third_party/blink/renderer/core/css/properties/css_parsing_utils.cc. Copyright 2016-2025 The Chromium Authors.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.css_parsing_utils_paths;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_tokenizer, blink.css_parser_context, blink.css_value;

{ what is between the brackets; nil if it is wrong }
function PathArguments(var Stream: TCSSParserTokenStream): TCSSValue;
function ShapeArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ path() with only a text, or none. path("") is none too }
function ConsumePathOrNone(var Stream: TCSSParserTokenStream): TCSSValue;

implementation

uses
  blink.css_value_keywords, blink.css_primitive_value, blink.css_unit_type, blink.css_parsing_utils,
  blink.css_parsing_utils_images, blink.css_path_values, blink.svg_path;

type
  Kw = TCSSValueID;
  T = TSVGPathSegType;

{ The path itself, in the way of SVG, as a string. }
function PathText(var Stream: TCSSParserTokenStream; out Segments: TSVGPathSegments): Boolean;
begin
  Segments := nil;
  if Stream.Peek.GetType <> kStringToken then
    Exit(False);
  Result := ParseSVGPath(Stream.ConsumeIncludingWhitespace.Value.ToString, Segments);
end;

{ What stands in the brackets of path(), with the rule for the inside before it. }
function PathArguments(var Stream: TCSSParserTokenStream): TCSSValue;
var
  Rule: TCSSIdentifierValue;
  Segments: TSVGPathSegments;
begin
  Rule := ConsumeIdent(Stream, [Kw.kEvenodd, Kw.kNonzero]);
  if (Rule <> nil) and not ConsumeCommaIncludingWhitespace(Stream) then
    Exit(nil);
  if not PathText(Stream, Segments) or (Segments = nil) then
    Exit(nil);
  Result := TCSSPathValue.Create(Segments, (Rule <> nil) and (Rule.ValueID = Kw.kEvenodd));
end;

{ The property d. An empty path is the same as none. }
function ConsumePathOrNone(var Stream: TCSSParserTokenStream): TCSSValue;
var
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;
  Segments: TSVGPathSegments;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if (Result <> nil) or (Stream.Peek.GetType <> kFunctionToken) or (Stream.Peek.FunctionId <> Kw.kPath) then
    Exit;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if PathText(Stream, Segments) then
    if Segments = nil then
      Result := TCSSIdentifierValue.Create(Kw.kNone)
    else
      Result := TCSSPathValue.Create(Segments);
  if (Result <> nil) and not Guard.Release then
    Result := nil;
  Guard.Leave;
  if Result <> nil then
    Stream.ConsumeWhitespace;
end;

{ --- shape() }

{ Two values that belong together, or nil if one of them failed. }
function PairOf(X, Y: TCSSValue): TCSSValue;
begin
  if (X = nil) or (Y = nil) then
    Exit(nil);
  Result := TCSSValuePair.Create(X, Y, TIdenticalValuesPolicy.kKeepIdenticalValues);
end;

type
  { reads the commands. What gives a value gives nil if it is wrong }
  TShapeReader = record
    Stream: ^TCSSParserTokenStream;
    Context: TCSSParserContext;
    { is the command that is being read one from where the last one ended? }
    IsBy: Boolean;
    function NextWord: TCSSValueID;
    function LengthOrPercent: TCSSValue;
    function Coordinates: TCSSValue;
    function Position: TCSSValue;
    function ReadsWay: Boolean;
    function EndPoint: TCSSValue;
    function EndOnLine(IsVertical: Boolean): TCSSValue;
    function Control(out Origin: TCSSValueID): TCSSValue;
    function Curve: TCSSShapeCommand;
    function Smooth: TCSSShapeCommand;
    function Arc: TCSSShapeCommand;
    function Command: TCSSShapeCommand;
    { of the two that Absolute begins, the one that is meant }
    function Of_(Absolute: TSVGPathSegType): TSVGPathSegType;
  end;

function TShapeReader.NextWord: TCSSValueID;
begin
  Result := Stream.ConsumeIncludingWhitespace.Id;
end;

function TShapeReader.LengthOrPercent: TCSSValue;
begin
  Result := ConsumeLengthOrPercent(Stream^, Context, TCSSValueRange.kAll);
end;

function TShapeReader.Coordinates: TCSSValue;
var
  X: TCSSValue;
begin
  X := LengthOrPercent;
  if X = nil then
    Exit(nil);
  Result := PairOf(X, LengthOrPercent);
end;

function TShapeReader.Position: TCSSValue;
begin
  Result := ConsumePosition(Stream^, Context, TUnitlessQuirk.kForbid);
end;

{ Each kind of segment with absolute places is followed by the one with relative places in the enumeration. }
function TShapeReader.Of_(Absolute: TSVGPathSegType): TSVGPathSegType;
begin
  Result := Absolute;
  if IsBy then
    Inc(Result);
end;

{ Reads by or to, and notes which it was. False if it was neither. }
function TShapeReader.ReadsWay: Boolean;
var
  Word: TCSSValueID;
begin
  Word := NextWord;
  IsBy := Word = Kw.kBy;
  Result := IsBy or (Word = Kw.kTo);
end;

{ by takes a distance, to takes a place, which may be said with words too. }
function TShapeReader.EndPoint: TCSSValue;
begin
  if not ReadsWay then
    Result := nil
  else if IsBy then
    Result := Coordinates
  else
    Result := Position;
end;

{ Where a horizontal or a vertical line ends. One value is enough for that. }
function TShapeReader.EndOnLine(IsVertical: Boolean): TCSSValue;
begin
  if not ReadsWay then
    Exit(nil);
  Result := nil;
  if not IsBy then
    if IsVertical then
      Result := ConsumeIdent(Stream^, [Kw.kYStart, Kw.kYEnd, Kw.kTop, Kw.kBottom, Kw.kCenter])
    else
      Result := ConsumeIdent(Stream^, [Kw.kXStart, Kw.kXEnd, Kw.kLeft, Kw.kRight, Kw.kCenter]);
  if Result = nil then
    Result := LengthOrPercent;
end;

{ A control point of a curve. Origin says where a distance counts from: the start of the command, its end, or the corner
  of the box. }
function TShapeReader.Control(out Origin: TCSSValueID): TCSSValue;
var
  Pair: TCSSValuePair;
begin
  if IsBy then
  begin
    Origin := Kw.kStart;
    Result := Coordinates;
  end
  else
  begin
    Origin := Kw.kOrigin;
    Result := Position;
    if Result = nil then
      Exit;
    Pair := TCSSValuePair(Result);
    { A place that is said with words is always one in the box. }
    if (Pair.First is TCSSIdentifierValue) or (Pair.Second is TCSSIdentifierValue) then
      Exit;
  end;
  if (Result = nil) or (Stream.Peek.Id <> Kw.kFrom) then
    Exit;
  NextWord;
  Origin := NextWord;
  if (Origin <> Kw.kStart) and (Origin <> Kw.kEnd) and (Origin <> Kw.kOrigin) then
    Result := nil;
end;

{ curve to X Y with C1 / C2. With one control point it is a quadratic curve, with two a cubic one. }
function TShapeReader.Curve: TCSSShapeCommand;
var
  Target, Control1, Control2: TCSSValue;
  Origin1, Origin2: TCSSValueID;
begin
  Result := nil;
  Target := EndPoint;
  if (Target = nil) or (Stream.Peek.Id <> Kw.kWith) then
    Exit;
  NextWord;
  Control1 := Control(Origin1);
  if Control1 = nil then
    Exit;
  if not ConsumeSlashIncludingWhitespace(Stream^) then
    Exit(TCSSShapeCommand.CreateCurve(Of_(T.kCurveToQuadraticAbs), Target, Control1, nil, Origin1, Kw.kInvalid));
  Control2 := Control(Origin2);
  if Control2 <> nil then
    Result := TCSSShapeCommand.CreateCurve(Of_(T.kCurveToCubicAbs), Target, Control1, Control2, Origin1, Origin2);
end;

{ A curve that goes on in the direction in which the last one ended, so the first control point follows from that. }
function TShapeReader.Smooth: TCSSShapeCommand;
var
  Target, Control1: TCSSValue;
  Origin: TCSSValueID;
begin
  Result := nil;
  Target := EndPoint;
  if Target = nil then
    Exit;
  if Stream.Peek.Id <> Kw.kWith then
    Exit(TCSSShapeCommand.Create(Of_(T.kCurveToQuadraticSmoothAbs), Target));
  NextWord;
  Control1 := Control(Origin);
  if Control1 <> nil then
    Result := TCSSShapeCommand.CreateCurve(Of_(T.kCurveToCubicSmoothAbs), Target, Control1, nil, Origin, Kw.kInvalid);
end;

{ arc to X Y of 10px cw large rotate 20deg. What stands behind the end may be in any order, each at most once, and only
  the radius must be there. }
function TShapeReader.Arc: TCSSShapeCommand;
var
  Target, Radius, RadiusY, Angle: TCSSValue;
  Size, Sweep, Word: TCSSValueID;
begin
  Result := nil;
  Target := EndPoint;
  if Target = nil then
    Exit;
  Radius := nil;
  Angle := nil;
  Size := Kw.kInvalid;
  Sweep := Kw.kInvalid;
  while not Stream.AtEnd and (Stream.Peek.GetType <> kCommaToken) do
  begin
    Word := NextWord;
    if Word = Kw.kOf then
    begin
      if Radius <> nil then
        Exit;
      Radius := LengthOrPercent;
      if Radius = nil then
        Exit;
      RadiusY := LengthOrPercent;
      if RadiusY <> nil then
        Radius := PairOf(Radius, RadiusY);
    end
    else if (Word = Kw.kCw) or (Word = Kw.kCcw) then
    begin
      if Sweep <> Kw.kInvalid then
        Exit;
      Sweep := Word;
    end
    else if (Word = Kw.kLarge) or (Word = Kw.kSmall) then
    begin
      if Size <> Kw.kInvalid then
        Exit;
      Size := Word;
    end
    else if Word = Kw.kRotate then
    begin
      if Angle <> nil then
        Exit;
      Angle := ConsumeAngle(Stream^, Context);
      if Angle = nil then
        Exit;
    end
    else
      Exit;
  end;
  if Radius = nil then
    Exit;
  if Angle = nil then
    Angle := TCSSNumericLiteralValue.Create(0, TUnitType.kDegrees);
  Result := TCSSShapeCommand.CreateArc(Of_(T.kArcAbs), Target, Radius, Angle, Size = Kw.kLarge, Sweep = Kw.kCw);
end;

{ One command, by the word that it begins with. }
function TShapeReader.Command: TCSSShapeCommand;
var
  Word: TCSSValueID;
  Target: TCSSValue;
  Absolute: TSVGPathSegType;
begin
  Word := NextWord;
  case Word of
    Kw.kCurve: Exit(Curve);
    Kw.kSmooth: Exit(Smooth);
    Kw.kArc: Exit(Arc);
    Kw.kClose: Exit(TCSSShapeCommand.Create(T.kClosePath, nil));
    Kw.kMove, Kw.kLine:
      begin
        Target := EndPoint;
        if Word = Kw.kMove then
          Absolute := T.kMoveToAbs
        else
          Absolute := T.kLineToAbs;
      end;
    Kw.kHline, Kw.kVline:
      begin
        Target := EndOnLine(Word = Kw.kVline);
        if Word = Kw.kHline then
          Absolute := T.kLineToHorizontalAbs
        else
          Absolute := T.kLineToVerticalAbs;
      end;
  else
    Exit(nil);
  end;
  if Target = nil then
    Exit(nil);
  Result := TCSSShapeCommand.Create(Of_(Absolute), Target);
end;

{ What stands in the brackets of shape(): the rule for the inside, where it starts, and the commands with commas between
  them. }
function ShapeArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var
  Reader: TShapeReader;
  Rule: TCSSIdentifierValue;
  Origin: TCSSValue;
  Commands: TArray<TCSSShapeCommand>;
  Command: TCSSShapeCommand;
begin
  Rule := ConsumeIdent(Stream, [Kw.kEvenodd, Kw.kNonzero]);
  if ConsumeIdent(Stream, [Kw.kFrom]) = nil then
    Exit(nil);
  Reader.Stream := @Stream;
  Reader.Context := Context;
  Origin := Reader.Position;
  if (Origin = nil) or not ConsumeCommaIncludingWhitespace(Stream) then
    Exit(nil);
  Commands := nil;
  while not Stream.AtEnd do
  begin
    Command := Reader.Command;
    if Command = nil then
      Exit(nil);
    SetLength(Commands, Length(Commands) + 1);
    Commands[High(Commands)] := Command;
    if not Stream.AtEnd and not ConsumeCommaIncludingWhitespace(Stream) then
      Exit(nil);
  end;
  if Commands = nil then
    Exit(nil);
  Result := TCSSShapeValue.Create((Rule <> nil) and (Rule.ValueID = Kw.kEvenodd), Origin, Commands);
end;

end.
