{ blink.css_parsing_utils_images - reads positions, pictures, gradients and
  basic shapes. After Chromium 150's
  third_party/blink/renderer/core/css/properties/css_parsing_utils.h and .cc.
  Copyright 2016-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - path(), shape() and ray() wait for the paths of SVG, and paint() for
    scripts.
  - A gradient is read by one procedure for its beginning, whatever its order,
    and one for its colours. }
unit blink.css_parsing_utils_images;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_tokenizer, blink.css_parser_context, blink.css_value,
  blink.css_primitive_value,
  blink.css_image_values, blink.css_parsing_utils;

{ --- positions }
type TCSSPosition = record
  X, Y: TCSSValue;
end;

{ such as "left 10px top". Three: may there be three parts? }
function ConsumePosition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk;
  Three: Boolean; out Position: TCSSPosition): Boolean; overload;
{ the same as a pair }
function ConsumePosition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk;
  Three: Boolean = False): TCSSValue; overload;
{ without lengths after the words: "top 10px" is wrong }
function ConsumeOneOrTwoValuedPosition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  out Position: TCSSPosition): Boolean;
{ background-position-x and its kind, of which Start is left or top }
function ConsumeBackgroundPositionLonghand(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Start, Finish: TCSSValueID): TCSSValue;
{ perspective-origin-x and so on: a word becomes a percentage }
function ConsumePositionLonghand(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Start, Finish: TCSSValueID): TCSSValue;

{ --- pictures }
type
  { what may be read as one }
  TImageKind = (kGenerated, kStringUrl, kImageSet);
  TImageKinds = set of TImageKind;

function ConsumeImage(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Kinds: TImageKinds = [TImageKind.kGenerated, TImageKind.kImageSet]): TCSSValue;
function ConsumeImageOrNone(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ is there a picture with this name of a function? }
function IsGeneratedImage(ID: TCSSValueID): Boolean;

{ --- shapes }
type TCSSRadii = array[0..3] of TCSSValue;

{ TwoAreOneCorner: "1px 2px" is that wide and that high for each corner, as -webkit-border-radius had it }
function ConsumeRadii(out Horizontal, Vertical: TCSSRadii; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext; TwoAreOneCorner: Boolean = False): Boolean;
{ WithRectangles: may it be rect() or xywh()? }
function ConsumeBasicShape(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  WithRectangles: Boolean = True): TCSSValue;

implementation

uses Math, blink.css_unit_type, blink.color, blink.css_length_resolver, blink.css_basic_shape_values,
  blink.css_parsing_utils_paths;

const
  kAll = TCSSValueRange.kAll;
  kNonNegative = TCSSValueRange.kNonNegative;

{ --- positions }

{ One of the parts that a position is made of. }
function PositionComponent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk;
  var Horizontal, Vertical: Boolean): TCSSValue;
begin
  if Stream.Peek.GetType <> kIdentToken then Exit(ConsumeLengthOrPercent(Stream, Context, kAll, Unitless));
  case Stream.Peek.Id of
    TCSSValueID.kLeft, TCSSValueID.kRight:
      begin
        if Horizontal then Exit(nil);
        Horizontal := True;
      end;
    TCSSValueID.kTop, TCSSValueID.kBottom:
      begin
        if Vertical then Exit(nil);
        Vertical := True;
      end;
    TCSSValueID.kCenter: ;
    else Exit(nil);
  end;
  Result := ConsumeIdent(Stream);
end;

function IsWord(Value: TCSSValue; const IDs: array of TCSSValueID): Boolean;
begin
  Result := (Value is TCSSIdentifierValue) and IdentMatches(TCSSIdentifierValue(Value).ValueID, IDs);
end;

function IsHorizontalWord(Value: TCSSValue): Boolean;
begin
  Result := IsWord(Value, [TCSSValueID.kLeft, TCSSValueID.kRight]);
end;

function IsVerticalWord(Value: TCSSValue): Boolean;
begin
  Result := IsWord(Value, [TCSSValueID.kTop, TCSSValueID.kBottom]);
end;

{ Two parts as X and Y. The words may stand the wrong way round, as in top left. }
function PositionOf(A, B: TCSSValue): TCSSPosition;
begin
  if B = nil then B := TCSSIdentifierValue.Create(TCSSValueID.kCenter);
  if IsVerticalWord(A) or IsHorizontalWord(B) then
  begin
    Result.X := B;
    Result.Y := A;
  end
  else
  begin
    Result.X := A;
    Result.Y := B;
  end;
end;

{ Three or four parts, such as right 10px bottom 20%. }
function PositionOfSides(const Values: array of TCSSValue): TCSSPosition;
var I: SizeInt; Side, Center, Value: TCSSValue;
begin
  Result.X := nil;
  Result.Y := nil;
  Center := nil;
  I := 0;
  while (I < Length(Values)) and (Values[I] <> nil) do
  begin
    Side := Values[I];
    Inc(I);
    if IsWord(Side, [TCSSValueID.kCenter]) then
    begin
      Center := Side;
      Continue;
    end;
    Value := Side;
    if (I < Length(Values)) and (Values[I] <> nil) and not (Values[I] is TCSSIdentifierValue) then
    begin
      Value := TCSSValuePair.Create(Side, Values[I], TIdenticalValuesPolicy.kKeepIdenticalValues);
      Inc(I);
    end;
    if IsHorizontalWord(Side) then Result.X := Value else Result.Y := Value;
  end;
  if Center = nil then Exit;
  if Result.X = nil then Result.X := Center else Result.Y := Center;
end;

function ConsumePosition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk;
  Three: Boolean; out Position: TCSSPosition): Boolean;
var
  Horizontal, Vertical: Boolean;
  V1, V2, V3, V4: TCSSValue;
  AfterFirst, AfterSecond: TCSSParserTokenStream.TState;

  { The next part, or nil if what follows is none. }
  function Next: TCSSValue;
  begin
    Result := PositionComponent(Stream, Context, Unitless, Horizontal, Vertical);
  end;

  { the third one is a word after a length, or a length after a word that is not center }
  function ThirdMayCome: Boolean;
  var IsLast: TCSSValue;
  begin
    if not (V1 is TCSSIdentifierValue) or
      ((V2 is TCSSIdentifierValue) = (Stream.Peek.GetType = kIdentToken)) then
      Exit(False);
    if V2 is TCSSIdentifierValue then IsLast := V2 else IsLast := V1;
    Result := not IsWord(IsLast, [TCSSValueID.kCenter]);
  end;

  { "top 10px": the length is not a part of it }
  procedure OneOrTwo;
  begin
    if Vertical and not (V2 is TCSSIdentifierValue) then
    begin
      Stream.Restore(AfterFirst);
      V2 := nil;
    end;
    Position := PositionOf(V1, V2);
  end;

begin
  Position.X := nil;
  Position.Y := nil;
  Horizontal := False;
  Vertical := False;
  V1 := Next;
  if V1 = nil then Exit(False);
  Result := True;
  if not (V1 is TCSSIdentifierValue) then Horizontal := True;
  Stream.EnsureLookAhead;
  AfterFirst := Stream.Save;
  V2 := Next;
  if V2 = nil then
  begin
    Position := PositionOf(V1, nil);
    Exit;
  end;
  Stream.EnsureLookAhead;
  AfterSecond := Stream.Save;
  V3 := nil;
  if ThirdMayCome then V3 := Next;
  if V3 = nil then
  begin
    OneOrTwo;
    Exit;
  end;
  V4 := nil;
  if (V3 is TCSSIdentifierValue) and not IsWord(V3, [TCSSValueID.kCenter]) and
    (Stream.Peek.GetType <> kIdentToken) then
    V4 := Next;
  if (V4 = nil) and not Three then
  begin
    Stream.Restore(AfterSecond);
    OneOrTwo;
  end
  else Position := PositionOfSides([V1, V2, V3, V4]);
end;

{ A position of one to four parts. Three: whether three are good, which is so only for backgrounds, where it was always
  allowed. What does not belong to it is left in the stream. }
function ConsumePosition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless: TUnitlessQuirk;
  Three: Boolean): TCSSValue;
var Position: TCSSPosition;
begin
  if not ConsumePosition(Stream, Context, Unitless, Three, Position) then Exit(nil);
  Result := TCSSValuePair.Create(Position.X, Position.Y, TIdenticalValuesPolicy.kKeepIdenticalValues);
end;

{ The form that the older gradients take. }
function ConsumeOneOrTwoValuedPosition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  out Position: TCSSPosition): Boolean;
var Horizontal, Vertical: Boolean; First, Second: TCSSValue;
begin
  Position.X := nil;
  Position.Y := nil;
  Horizontal := False;
  Vertical := False;
  First := PositionComponent(Stream, Context, TUnitlessQuirk.kForbid, Horizontal, Vertical);
  if First = nil then Exit(False);
  if not (First is TCSSIdentifierValue) then Horizontal := True;
  if Vertical and (ConsumeLengthOrPercent(Stream, Context, kAll) <> nil) then Exit(False);
  Second := PositionComponent(Stream, Context, TUnitlessQuirk.kForbid, Horizontal, Vertical);
  Position := PositionOf(First, Second);
  Result := True;
end;

{ One half of a background's position. Start and Finish are the words of its direction. }
function ConsumeBackgroundPositionLonghand(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Start, Finish: TCSSValueID): TCSSValue;
var Origin: TCSSIdentifierValue;
begin
  Origin := ConsumeIdent(Stream, [Start, Finish, TCSSValueID.kCenter]);
  if IsWord(Origin, [TCSSValueID.kCenter]) then Exit(Origin);
  Result := ConsumeLengthOrPercent(Stream, Context, kAll);
  if Origin = nil then Exit;
  if Result = nil then Result := Origin
  else Result := TCSSValuePair.Create(Origin, Result, TIdenticalValuesPolicy.kDropIdenticalValues);
end;

{ The same for the older properties, where a word turns into a percentage at once. }
function ConsumePositionLonghand(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Start, Finish: TCSSValueID): TCSSValue;
var ID: TCSSValueID; Percent: LongInt;
begin
  if Stream.Peek.GetType <> kIdentToken then Exit(ConsumeLengthOrPercent(Stream, Context, kAll));
  ID := Stream.Peek.Id;
  if ID = Start then Percent := 0
  else if ID = TCSSValueID.kCenter then Percent := 50
  else if ID = Finish then Percent := 100
  else Exit(nil);
  Stream.ConsumeIncludingWhitespace;
  Result := TCSSNumericLiteralValue.Create(Percent, TUnitType.kPercentage);
end;

{ --- gradients. Each is within its parentheses }

{ -webkit-gradient() is the first gradient there was. Its points are numbers without units, percentages or words. }
function DeprecatedGradientPoint(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Start, Finish: TCSSValueID): TCSSPrimitiveValue;
var Percent: LongInt;
begin
  if Stream.Peek.GetType <> kIdentToken then
  begin
    Result := ConsumePercent(Stream, Context, kAll);
    if Result = nil then Result := ConsumeNumber(Stream, Context, kAll);
    Exit;
  end;
  if ConsumeIdent(Stream, [Start]) <> nil then Percent := 0
  else if ConsumeIdent(Stream, [Finish]) <> nil then Percent := 100
  else if ConsumeIdent(Stream, [TCSSValueID.kCenter]) <> nil then Percent := 50
  else Exit(nil);
  Result := TCSSNumericLiteralValue.Create(Percent, TUnitType.kPercentage);
end;

{ from(red), color-stop(50%, green) and to(blue) }
function DeprecatedGradientColorStop(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  out Stop: TCSSGradientColorStop): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard; ID: TCSSValueID;
begin
  ID := Stream.Peek.FunctionId;
  if not IdentMatches(ID, [TCSSValueID.kFrom, TCSSValueID.kTo, TCSSValueID.kColorStop]) then Exit(False);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Result := True;
  if ID = TCSSValueID.kColorStop then
  begin
    Stop.Offset := ConsumeNumberOrPercent(Stream, Context, kAll);
    Result := (Stop.Offset <> nil) and ConsumeCommaIncludingWhitespace(Stream);
  end
  else Stop.Offset := TCSSNumericLiteralValue.Create(Ord(ID = TCSSValueID.kTo), TUnitType.kNumber);
  { currentcolor was never known here }
  if Result and (Stream.Peek.Id <> TCSSValueID.kCurrentcolor) then Stop.Color := ConsumeColor(Stream, Context)
  else Stop.Color := nil;
  Result := (Stop.Color <> nil) and Stream.AtEnd;
  Guard.Leave;
  Stream.ConsumeWhitespace;
end;

{ -webkit-gradient(linear, left top, left bottom, from(red), to(blue)). }
function DeprecatedGradient(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var IsRadial: Boolean; Gradient: TCSSGradientValue; Stop: TCSSGradientColorStop;

  { One point, and for a radial gradient also the radius of the circle around it. }
  function Point(out X, Y, Radius: TCSSPrimitiveValue): Boolean;
  begin
    Radius := nil;
    X := DeprecatedGradientPoint(Stream, Context, TCSSValueID.kLeft, TCSSValueID.kRight);
    if X = nil then Exit(False);
    Y := DeprecatedGradientPoint(Stream, Context, TCSSValueID.kTop, TCSSValueID.kBottom);
    if (Y = nil) or not IsRadial then Exit(Y <> nil);
    if not ConsumeCommaIncludingWhitespace(Stream) then Exit(False);
    Radius := ConsumeNumber(Stream, Context, kNonNegative);
    Result := Radius <> nil;
  end;

var X1, Y1, R1, X2, Y2, R2: TCSSPrimitiveValue;
begin
  IsRadial := Stream.Peek.Id = TCSSValueID.kRadial;
  if (ConsumeIdent(Stream, [TCSSValueID.kRadial, TCSSValueID.kLinear]) = nil) or
    not ConsumeCommaIncludingWhitespace(Stream) or not Point(X1, Y1, R1) or
    not ConsumeCommaIncludingWhitespace(Stream) or not Point(X2, Y2, R2) then
    Exit(nil);
  if IsRadial then Gradient := TCSSRadialGradientValue.CreateDeprecated(X1, Y1, R1, X2, Y2, R2)
  else Gradient := TCSSLinearGradientValue.Create(X1, Y1, X2, Y2, nil, False, TCSSGradientType.kDeprecatedLinear);
  while ConsumeCommaIncludingWhitespace(Stream) do
  begin
    if not DeprecatedGradientColorStop(Stream, Context, Stop) then Exit(nil);
    Gradient.AddStop(Stop);
  end;
  Result := Gradient;
end;

{ Where a colour is on a straight gradient or one from a center. }
function GradientLengthOrPercent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;
begin
  Result := ConsumeLengthOrPercent(Stream, Context, kAll);
end;

{ Where a colour is on a gradient that runs round a point. }
function GradientAngleOrPercent(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;
begin
  case Stream.Peek.GetType of
    kDimensionToken, kNumberToken: Result := ConsumeAngle(Stream, Context, True);
    kPercentageToken: Result := ConsumePercent(Stream, Context, kAll);
    else
      Result := ConsumeCalculation(Stream, Context, kAll, [TCalculationResultCategory.kCalcAngle,
        TCalculationResultCategory.kCalcPercent, TCalculationResultCategory.kCalcPercentAngle]);
  end;
end;

type TConsumeOffset = function(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSPrimitiveValue;

{ The colours with their places. A place between two commas without a colour is a hint, which says where the middle
  between its neighbours is. }
function WithColorStops(Gradient: TCSSGradientValue; var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  ConsumeOffset: TConsumeOffset): TCSSValue;
var HintsAllowed, PreviousWasHint: Boolean; Stop: TCSSGradientColorStop;
begin
  HintsAllowed := Gradient.GradientType in [TCSSGradientType.kLinear, TCSSGradientType.kRadial,
    TCSSGradientType.kConic];
  { the first may not be one }
  PreviousWasHint := True;
  repeat
    Stop.Color := ConsumeColor(Stream, Context);
    if Stop.IsHint and (not HintsAllowed or PreviousWasHint) then Exit(nil);
    PreviousWasHint := Stop.IsHint;
    Stop.Offset := ConsumeOffset(Stream, Context);
    if Stop.IsHint and (Stop.Offset = nil) then Exit(nil);
    Gradient.AddStop(Stop);
    if Stop.IsHint or (Stop.Offset = nil) then Continue;
    { a second one is the same colour again there }
    Stop.Offset := ConsumeOffset(Stream, Context);
    if Stop.Offset <> nil then Gradient.AddStop(Stop);
  until not ConsumeCommaIncludingWhitespace(Stream);
  if PreviousWasHint then Result := nil else Result := Gradient;
end;

{ -webkit-radial-gradient(). Center, form and size stand in another order there. }
function PrefixedRadialGradient(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsRepeating: Boolean):
  TCSSValue;
var Center: TCSSPosition; Shape, Size: TCSSIdentifierValue; Width, Height: TCSSPrimitiveValue;
begin
  ConsumeOneOrTwoValuedPosition(Stream, Context, Center);
  if (Center.X <> nil) and not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
  Shape := ConsumeIdent(Stream, [TCSSValueID.kCircle, TCSSValueID.kEllipse]);
  Size := ConsumeIdent(Stream, [TCSSValueID.kClosestSide, TCSSValueID.kClosestCorner, TCSSValueID.kFarthestSide,
    TCSSValueID.kFarthestCorner, TCSSValueID.kContain, TCSSValueID.kCover]);
  if Shape = nil then Shape := ConsumeIdent(Stream, [TCSSValueID.kCircle, TCSSValueID.kEllipse]);
  Width := nil;
  Height := nil;
  if (Shape = nil) and (Size = nil) then
  begin
    Width := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
    if Width <> nil then
    begin
      Height := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
      if Height = nil then Exit(nil);
      ConsumeCommaIncludingWhitespace(Stream);
    end;
  end
  else ConsumeCommaIncludingWhitespace(Stream);
  Result := WithColorStops(TCSSRadialGradientValue.Create(Center.X, Center.Y, Shape, Size, Width, Height, IsRepeating,
    TCSSGradientType.kPrefixedRadial), Stream, Context, @GradientLengthOrPercent);
end;

type
  { "in oklch", which may be before or after the rest }
  TInterpolation = record
    Space: TColorSpace;
    Method: THueInterpolationMethod;
    function IsGiven: Boolean;
    { again only if there was none; False if it is wrong }
    function Read(var Stream: TCSSParserTokenStream): Boolean;
    procedure Give(Gradient: TCSSGradientValue);
  end;

function TInterpolation.IsGiven: Boolean;
begin
  Result := Space <> TColorSpace.kNone;
end;

{ True also if there is nothing of the kind. }
function TInterpolation.Read(var Stream: TCSSParserTokenStream): Boolean;
begin
  Result := ConsumeColorInterpolationSpace(Stream, Space, Method);
end;

procedure TInterpolation.Give(Gradient: TCSSGradientValue);
begin
  if IsGiven then Gradient.SetColorInterpolationSpace(Space, Method);
end;

{ circle, closest-side, 10px 20px and so on in any order. False if they do not fit }
function RadialShapeAndSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  out Shape, Size: TCSSIdentifierValue; out Width, Height: TCSSPrimitiveValue): Boolean;
var Parts: LongInt; Value: TCSSPrimitiveValue;
begin
  Shape := nil;
  Size := nil;
  Width := nil;
  Height := nil;
  Result := False;
  Parts := 0;
  while Parts < 3 do
  begin
    Inc(Parts);
    if Stream.Peek.GetType = kIdentToken then
    begin
      if PeekedIdentMatches(Stream, [TCSSValueID.kCircle, TCSSValueID.kEllipse]) then
      begin
        if Shape <> nil then Exit;
        Shape := ConsumeIdent(Stream);
      end
      else if PeekedIdentMatches(Stream, [TCSSValueID.kClosestSide, TCSSValueID.kClosestCorner,
        TCSSValueID.kFarthestSide, TCSSValueID.kFarthestCorner]) then
      begin
        if Size <> nil then Exit;
        Size := ConsumeIdent(Stream);
      end
      else Break;
      Continue;
    end;
    Value := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
    if Value = nil then Break;
    if Width <> nil then Exit;
    Width := Value;
    Height := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
    if Height <> nil then Inc(Parts);
  end;
  if (Size <> nil) and (Width <> nil) then Exit;
  if (Shape <> nil) and (Shape.ValueID = TCSSValueID.kCircle) and (Height <> nil) then Exit;
  if (Shape <> nil) and (Shape.ValueID = TCSSValueID.kEllipse) and (Width <> nil) and (Height = nil) then Exit;
  if (Height = nil) and (Width <> nil) and Width.IsPercentage then Exit;
  { Sizes that depend on the layout, such as those with anchor-size(), cannot be used in a picture. }
  Result := ((Width = nil) or Width.IsResolvableBeforeLayout) and
    ((Height = nil) or Height.IsResolvableBeforeLayout);
end;

{ radial-gradient(circle at center in oklch, red, blue). }
function RadialGradient(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsRepeating: Boolean):
  TCSSValue;
var Interpolation: TInterpolation; Shape, Size: TCSSIdentifierValue; Width, Height: TCSSPrimitiveValue;
  Center: TCSSPosition; Gradient: TCSSRadialGradientValue;
begin
  if not Interpolation.Read(Stream) or not RadialShapeAndSize(Stream, Context, Shape, Size, Width, Height) then
    Exit(nil);
  Center.X := nil;
  Center.Y := nil;
  if (ConsumeIdent(Stream, [TCSSValueID.kAt]) <> nil) and
    not ConsumePosition(Stream, Context, TUnitlessQuirk.kForbid, False, Center) then
    Exit(nil);
  if not Interpolation.IsGiven and not Interpolation.Read(Stream) then Exit(nil);
  if ((Shape <> nil) or (Size <> nil) or (Width <> nil) or (Center.X <> nil) or Interpolation.IsGiven) and
    not ConsumeCommaIncludingWhitespace(Stream) then
    Exit(nil);
  Gradient := TCSSRadialGradientValue.Create(Center.X, Center.Y, Shape, Size, Width, Height, IsRepeating,
    TCSSGradientType.kRadial);
  Interpolation.Give(Gradient);
  Result := WithColorStops(Gradient, Stream, Context, @GradientLengthOrPercent);
end;

{ linear-gradient(to right, red, blue). The prefixed kind says left where the new one says to right. }
function LinearGradient(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsRepeating: Boolean;
  GradientType: TCSSGradientType): TCSSValue;
var Interpolation: TInterpolation; Angle: TCSSPrimitiveValue; EndX, EndY: TCSSIdentifierValue; CommaExpected: Boolean;
  Gradient: TCSSLinearGradientValue;
begin
  if not Interpolation.Read(Stream) then Exit(nil);
  CommaExpected := True;
  Angle := ConsumeAngle(Stream, Context, True);
  EndX := nil;
  EndY := nil;
  if Angle = nil then
    if (GradientType = TCSSGradientType.kPrefixedLinear) or (ConsumeIdent(Stream, [TCSSValueID.kTo]) <> nil) then
    begin
      EndX := ConsumeIdent(Stream, [TCSSValueID.kLeft, TCSSValueID.kRight]);
      EndY := ConsumeIdent(Stream, [TCSSValueID.kBottom, TCSSValueID.kTop]);
      if (EndX = nil) and (EndY = nil) then
      begin
        if GradientType = TCSSGradientType.kLinear then Exit(nil);
        { Nothing was said, so the prefixed one runs from the top down. }
        EndY := TCSSIdentifierValue.Create(TCSSValueID.kTop);
        CommaExpected := False;
      end
      else if EndX = nil then EndX := ConsumeIdent(Stream, [TCSSValueID.kLeft, TCSSValueID.kRight]);
    end
    else CommaExpected := False;
  if not Interpolation.IsGiven and not Interpolation.Read(Stream) then Exit(nil);
  if (CommaExpected or Interpolation.IsGiven) and not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
  Gradient := TCSSLinearGradientValue.Create(EndX, EndY, nil, nil, Angle, IsRepeating, GradientType);
  Interpolation.Give(Gradient);
  Result := WithColorStops(Gradient, Stream, Context, @GradientLengthOrPercent);
end;

{ conic-gradient(from 45deg at center, red, blue). }
function ConicGradient(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsRepeating: Boolean):
  TCSSValue;
var Interpolation: TInterpolation; FromAngle: TCSSPrimitiveValue; Center: TCSSPosition;
  Gradient: TCSSConicGradientValue;
begin
  if not Interpolation.Read(Stream) then Exit(nil);
  FromAngle := nil;
  if ConsumeIdent(Stream, [TCSSValueID.kFrom]) <> nil then
  begin
    FromAngle := ConsumeAngle(Stream, Context, True);
    if FromAngle = nil then Exit(nil);
  end;
  Center.X := nil;
  Center.Y := nil;
  if (ConsumeIdent(Stream, [TCSSValueID.kAt]) <> nil) and
    not ConsumePosition(Stream, Context, TUnitlessQuirk.kForbid, False, Center) then
    Exit(nil);
  if not Interpolation.IsGiven and not Interpolation.Read(Stream) then Exit(nil);
  if ((FromAngle <> nil) or (Center.X <> nil) or Interpolation.IsGiven) and
    not ConsumeCommaIncludingWhitespace(Stream) then
    Exit(nil);
  Gradient := TCSSConicGradientValue.Create(Center.X, Center.Y, FromAngle, IsRepeating);
  Interpolation.Give(Gradient);
  Result := WithColorStops(Gradient, Stream, Context, @GradientAngleOrPercent);
end;

{ --- pictures }

{ -webkit-cross-fade(one, other, 50%). }
function DeprecatedCrossFade(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var FromImage, ToImage: TCSSValue; Percentage: TCSSPrimitiveValue;
begin
  FromImage := ConsumeImageOrNone(Stream, Context);
  if (FromImage = nil) or not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
  ToImage := ConsumeImageOrNone(Stream, Context);
  if (ToImage = nil) or not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
  Percentage := ConsumeNumberOrPercent(Stream, Context, kAll);
  if Percentage = nil then Exit(nil);
  if Percentage is TCSSNumericLiteralValue then
    Percentage := TCSSNumericLiteralValue.Create(EnsureRange(
      ClampCSSDouble(TCSSNumericLiteralValue(Percentage).DoubleValue), 0.0, 1.0), TUnitType.kNumber);
  Result := TCSSCrossfadeValue.Create(FromImage, ToImage, Percentage);
end;

{ image(red): a colour as a picture. }
function ColorImage(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeColor(Stream, Context);
  if Result <> nil then Result := TCSSColorImageValue.Create(Result);
end;

{ Is it a function that makes a picture? }
function IsGeneratedImage(ID: TCSSValueID): Boolean;
begin
  case ID of
    TCSSValueID.kLinearGradient, TCSSValueID.kRadialGradient, TCSSValueID.kConicGradient,
    TCSSValueID.kRepeatingLinearGradient, TCSSValueID.kRepeatingRadialGradient, TCSSValueID.kRepeatingConicGradient,
    TCSSValueID.kWebkitLinearGradient, TCSSValueID.kWebkitRadialGradient, TCSSValueID.kWebkitRepeatingLinearGradient,
    TCSSValueID.kWebkitRepeatingRadialGradient, TCSSValueID.kWebkitGradient, TCSSValueID.kWebkitCrossFade,
    TCSSValueID.kImage: Result := True;
    else Result := False;
  end;
end;

{ What stands in the brackets of one of these functions. }
function GeneratedImageArguments(ID: TCSSValueID; var Stream: TCSSParserTokenStream; Context: TCSSParserContext):
  TCSSValue;
const kPrefixed = TCSSGradientType.kPrefixedLinear;
begin
  case ID of
    TCSSValueID.kLinearGradient: Result := LinearGradient(Stream, Context, False, TCSSGradientType.kLinear);
    TCSSValueID.kRepeatingLinearGradient: Result := LinearGradient(Stream, Context, True, TCSSGradientType.kLinear);
    TCSSValueID.kWebkitLinearGradient: Result := LinearGradient(Stream, Context, False, kPrefixed);
    TCSSValueID.kWebkitRepeatingLinearGradient: Result := LinearGradient(Stream, Context, True, kPrefixed);
    TCSSValueID.kRadialGradient: Result := RadialGradient(Stream, Context, False);
    TCSSValueID.kRepeatingRadialGradient: Result := RadialGradient(Stream, Context, True);
    TCSSValueID.kWebkitRadialGradient: Result := PrefixedRadialGradient(Stream, Context, False);
    TCSSValueID.kWebkitRepeatingRadialGradient: Result := PrefixedRadialGradient(Stream, Context, True);
    TCSSValueID.kConicGradient: Result := ConicGradient(Stream, Context, False);
    TCSSValueID.kRepeatingConicGradient: Result := ConicGradient(Stream, Context, True);
    TCSSValueID.kWebkitGradient: Result := DeprecatedGradient(Stream, Context);
    TCSSValueID.kWebkitCrossFade: Result := DeprecatedCrossFade(Stream, Context);
    TCSSValueID.kImage: Result := ColorImage(Stream, Context);
    else Result := nil;
  end;
end;

{ type("image/avif"), which tells what kind of file it is, so that one that cannot be shown is not even fetched. }
function ImageSetType(var Stream: TCSSParserTokenStream): TCSSImageSetTypeValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Name: TCSSStringValue;
begin
  if Stream.Peek.FunctionId <> TCSSValueID.kType then Exit(nil);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Name := ConsumeString(Stream);
  Result := nil;
  if (Name <> nil) and (Name.Value <> '') and Guard.Release then Result := TCSSImageSetTypeValue.Create(Name.Value);
  Guard.Leave;
  if Result <> nil then Stream.ConsumeWhitespace;
end;

{ image-set("a.png" 1x, "b.png" 2x). There a plain string is an address too, but another image-set() is not allowed. }
function ImageSetArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Kinds: TImageKinds):
  TCSSValue;
var ImageSet: TCSSImageSetValue; Image: TCSSValue; MimeType: TCSSImageSetTypeValue; Resolution: TCSSPrimitiveValue;
  Known: Double;
begin
  Kinds := Kinds * [TImageKind.kGenerated] + [TImageKind.kStringUrl];
  ImageSet := TCSSImageSetValue.Create;
  repeat
    Image := ConsumeImage(Stream, Context, Kinds);
    if Image = nil then Exit(nil);
    MimeType := ImageSetType(Stream);
    Resolution := ConsumeResolution(Stream, Context);
    { The choice is made when it is parsed, so the resolution must be known. }
    if (Resolution <> nil) and not Resolution.GetValueIfKnown(Known) then Exit(nil);
    if MimeType = nil then MimeType := ImageSetType(Stream);
    ImageSet.Append(TCSSImageSetOptionValue.Create(Image, Resolution, MimeType));
  until not ConsumeCommaIncludingWhitespace(Stream);
  Result := ImageSet;
end;

{ An address, a gradient or another function that gives a picture. Kinds says which of them are allowed. }
function ConsumeImage(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Kinds: TImageKinds): TCSSValue;
var Token: TCSSParserToken; Modifiers: TCSSUrlRequestModifiers; ID: TCSSValueID;
  Guard: TCSSParserTokenStream.TRestoringBlockGuard; IsImageSet: Boolean;
begin
  if ConsumeUrlAsToken(Stream, Context, Token, Modifiers) then
    Exit(TCSSImageValue.Create(CollectUrlData(Token.Value.ToString, Modifiers, Context)));
  if (TImageKind.kStringUrl in Kinds) and (Stream.Peek.GetType = kStringToken) and (Stream.Peek.Value.Length > 0) then
  begin
    Token := Stream.ConsumeIncludingWhitespace;
    Modifiers.Clear;
    Exit(TCSSImageValue.Create(CollectUrlData(Token.Value.ToString, Modifiers, Context)));
  end;
  if Stream.Peek.GetType <> kFunctionToken then Exit(nil);
  ID := Stream.Peek.FunctionId;
  IsImageSet := (TImageKind.kImageSet in Kinds) and
    IdentMatches(ID, [TCSSValueID.kImageSet, TCSSValueID.kWebkitImageSet]);
  if not IsImageSet and not ((TImageKind.kGenerated in Kinds) and IsGeneratedImage(ID)) then
    Exit(ConsumeLightDark(@ConsumeImageOrNone, Stream, Context));
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if IsImageSet then Result := ImageSetArguments(Stream, Context, Kinds)
  else Result := GeneratedImageArguments(ID, Stream, Context);
  if (Result <> nil) and not Guard.Release then Result := nil;
  Guard.Leave;
  if Result <> nil then Stream.ConsumeWhitespace;
end;

function ConsumeImageOrNone(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  if Stream.Peek.Id = TCSSValueID.kNone then Result := ConsumeIdent(Stream)
  else Result := ConsumeImage(Stream, Context);
end;

{ --- shapes }

{ The radii of four corners, horizontal and vertical. TwoAreOneCorner: -webkit-border-radius: 1px 2px means the two
  radii of all corners, not two pairs of corners. }
function ConsumeRadii(out Horizontal, Vertical: TCSSRadii; var Stream: TCSSParserTokenStream;
  Context: TCSSParserContext; TwoAreOneCorner: Boolean): Boolean;

  function Read(out Radii: TCSSRadii): LongInt;
  var I: LongInt;
  begin
    for I := 0 to 3 do Radii[I] := nil;
    Result := 0;
    while Result < 4 do
    begin
      Radii[Result] := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
      if Radii[Result] = nil then Exit;
      Inc(Result);
    end;
  end;

var Count: LongInt;
begin
  Count := Read(Horizontal);
  if Count = 0 then Exit(False);
  if ConsumeSlashIncludingWhitespace(Stream) then
  begin
    if Read(Vertical) = 0 then Exit(False);
  end
  else if TwoAreOneCorner and (Count = 2) then
  begin
    Vertical[0] := Horizontal[1];
    Vertical[1] := nil;
    Vertical[2] := nil;
    Vertical[3] := nil;
    Horizontal[1] := nil;
  end
  else
  begin
    Complete4Sides(Horizontal);
    Vertical := Horizontal;
    Exit(True);
  end;
  Complete4Sides(Horizontal);
  Complete4Sides(Vertical);
  Result := True;
end;

{ "at left top", if it comes }
function ShapeCenter(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; out Center: TCSSPosition): Boolean;
begin
  Center.X := nil;
  Center.Y := nil;
  Result := (ConsumeIdent(Stream, [TCSSValueID.kAt]) = nil) or
    ConsumePosition(Stream, Context, TUnitlessQuirk.kForbid, False, Center);
end;

{ A word for how far it is to the sides, or a length. }
function ShapeRadius(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [TCSSValueID.kClosestSide, TCSSValueID.kFarthestSide]);
  if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
end;

{ circle(10px at center). }
function CircleArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Radius: TCSSValue; Center: TCSSPosition;
begin
  Radius := ShapeRadius(Stream, Context);
  if not ShapeCenter(Stream, Context, Center) then Exit(nil);
  Result := TCSSBasicShapeEllipseValue.CreateCircle(Radius, Center.X, Center.Y);
end;

{ ellipse(10px 20px at center). There are two radii or none. }
function EllipseArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var RadiusX, RadiusY: TCSSValue; Center: TCSSPosition;
begin
  RadiusX := ShapeRadius(Stream, Context);
  RadiusY := nil;
  if RadiusX <> nil then
  begin
    RadiusY := ShapeRadius(Stream, Context);
    if RadiusY = nil then Exit(nil);
  end;
  if not ShapeCenter(Stream, Context, Center) then Exit(nil);
  Result := TCSSBasicShapeEllipseValue.Create(RadiusX, RadiusY, Center.X, Center.Y);
end;

{ polygon(evenodd, 0 0, 100% 0, 50% 100%). The corners are kept as one list of X and Y in turn. }
function PolygonArguments(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Rule: TCSSIdentifierValue; Rounding, X, Y: TCSSPrimitiveValue; Polygon: TCSSBasicShapePolygonValue;
begin
  Rule := ConsumeIdent(Stream, [TCSSValueID.kEvenodd, TCSSValueID.kNonzero]);
  Rounding := nil;
  if ConsumeIdent(Stream, [TCSSValueID.kRound]) <> nil then
  begin
    Rounding := ConsumeLength(Stream, Context, kNonNegative);
    if Rounding = nil then Exit(nil);
  end;
  if ((Rule <> nil) or (Rounding <> nil)) and not ConsumeCommaIncludingWhitespace(Stream) then Exit(nil);
  Polygon := TCSSBasicShapePolygonValue.Create(IsWord(Rule, [TCSSValueID.kEvenodd]), Rounding);
  repeat
    X := ConsumeLengthOrPercent(Stream, Context, kAll);
    if X = nil then Exit(nil);
    Y := ConsumeLengthOrPercent(Stream, Context, kAll);
    if Y = nil then Exit(nil);
    Polygon.Append(X);
    Polygon.Append(Y);
  until not ConsumeCommaIncludingWhitespace(Stream);
  Result := Polygon;
end;

{  }
function BoxArguments(ID: TCSSValueID; var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Sides: array[0..3] of TCSSValue; Horizontal, Vertical: TCSSRadii; Corners: TCSSCornerRadii; I: LongInt;
  Range: TCSSValueRange;
begin
  for I := 0 to 3 do Sides[I] := nil;
  for I := 0 to 3 do
  begin
    Range := kAll;
    if (ID = TCSSValueID.kXywh) and (I > 1) then Range := kNonNegative;
    Sides[I] := ConsumeLengthOrPercent(Stream, Context, Range);
    if (Sides[I] = nil) and (ID = TCSSValueID.kRect) then Sides[I] := ConsumeIdent(Stream, [TCSSValueID.kAuto]);
    { Only inset() may have less than four values. }
    if Sides[I] <> nil then Continue;
    if (ID <> TCSSValueID.kInset) or (I = 0) then Exit(nil);
    Complete4Sides(Sides);
    Break;
  end;
  for I := 0 to 3 do Corners[I] := nil;
  if ConsumeIdent(Stream, [TCSSValueID.kRound]) <> nil then
  begin
    if not ConsumeRadii(Horizontal, Vertical, Stream, Context) then Exit(nil);
    for I := 0 to 3 do
      Corners[I] := TCSSValuePair.Create(Horizontal[I], Vertical[I], TIdenticalValuesPolicy.kDropIdenticalValues);
  end;
  if ID = TCSSValueID.kInset then
    Result := TCSSBasicShapeInsetValue.Create(Sides[0], Sides[1], Sides[2], Sides[3], Corners)
  else if ID = TCSSValueID.kRect then
    Result := TCSSBasicShapeRectValue.Create(Sides[0], Sides[1], Sides[2], Sides[3], Corners)
  else Result := TCSSBasicShapeXYWHValue.Create(Sides[0], Sides[1], Sides[2], Sides[3], Corners);
end;

{ One of the functions that describe a form. WithRectangles: are rect() and xywh() known here? }
function ConsumeBasicShape(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; WithRectangles: Boolean):
  TCSSValue;
var ID: TCSSValueID; Guard: TCSSParserTokenStream.TRestoringBlockGuard;
begin
  if Stream.Peek.GetType <> kFunctionToken then Exit(nil);
  ID := Stream.Peek.FunctionId;
  case ID of
    TCSSValueID.kCircle, TCSSValueID.kEllipse, TCSSValueID.kPolygon, TCSSValueID.kInset, TCSSValueID.kPath,
    TCSSValueID.kShape: ;
    TCSSValueID.kRect, TCSSValueID.kXywh: if not WithRectangles then Exit(nil);
    else Exit(nil);
  end;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  case ID of
    TCSSValueID.kCircle: Result := CircleArguments(Stream, Context);
    TCSSValueID.kEllipse: Result := EllipseArguments(Stream, Context);
    TCSSValueID.kPolygon: Result := PolygonArguments(Stream, Context);
    TCSSValueID.kPath: Result := PathArguments(Stream);
    TCSSValueID.kShape: Result := ShapeArguments(Stream, Context);
    else Result := BoxArguments(ID, Stream, Context);
  end;
  if (Result <> nil) and not Guard.Release then Result := nil;
  Guard.Leave;
  if Result <> nil then Stream.ConsumeWhitespace;
end;

end.
