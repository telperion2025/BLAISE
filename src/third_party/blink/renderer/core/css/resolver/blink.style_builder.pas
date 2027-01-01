{ blink.style_builder - gives the value of one property to a style. After
  Chromium 150's third_party/blink/renderer/core/css/resolver/style_builder.*,
  css/resolver/style_builder_converter.*, css/properties/longhands/
  longhands_custom.cc and custom_property.cc. (C) 1999 Lars Knoll, (C) 2004,
  2005 Allan Sandfeld Jensen, (C) 2005-2011 Apple Inc., (C) 2006, 2007 Nicholas
  Shanks, (C) 2007 Alexey Proskuryakov, (C) 2007, 2008 Eric Seidel, (C) 2008,
  2009 Torch Mobile Inc., (c) 2011 Code Aurora Forum, (C) Research In Motion
  Limited 2011, (C) 2013 Google Inc. Pascal version copyright (c) 2026
  Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - Chromium has a class with three functions for each property, most of them made by a script. Here the table of
    blink.computed_style says of what kind a property is, and only those that need more have code of their own. }
unit blink.style_builder;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}

interface

uses blink.atomic_string, blink.css_property_names, blink.css_value, blink.computed_style, blink.style_resolver_state;

{ ID is no shorthand and no surrogate. Value has no var() in it any more, and is not revert }
procedure ApplyProperty(ID: TCSSPropertyID; State: TStyleResolverState; Value: TCSSValue);
{ of a property that the page made }
procedure ApplyCustomProperty(const Name: TAtomicString; State: TStyleResolverState; Value: TCSSValue);
{ every property as it is at first. Settings needs only the document and the default sizes }
function CreateInitialStyle(const Settings: TStyleSettings): TComputedStyle;

implementation

uses
  Math, blink.optional, blink.color, blink.length, blink.math_functions, blink.layout_unit, blink.string_view,
  blink.css_unit_type, blink.css_value_keywords, blink.css_length_resolver, blink.css_parser_mode, blink.css_tokenizer,
  blink.css_parser_context, blink.css_primitive_value, blink.css_values, blink.css_color_value, blink.css_grid_values,
  blink.css_basic_shape_values, blink.css_path_values,
  blink.css_unparsed_values, blink.css_syntax_definition, blink.css_property_value, blink.css_property_parser,
  blink.computed_style_constants, blink.grid_area, blink.style_color, blink.computed_value,
  blink.property_registration;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

{ kInvalid if it is no keyword. }
function WordOf(Value: TCSSValue): TCSSValueID;
begin
  if Value is TCSSIdentifierValue then Result := TCSSIdentifierValue(Value).ValueID else Result := Kw.kInvalid;
end;

function Word(ID: TCSSValueID): TCSSValue; inline;
begin
  Result := TCSSIdentifierValue.Create(ID);
end;

function NumberValue(Number: Double; UnitType: TUnitType): TCSSPrimitiveValue; inline;
begin
  Result := TCSSNumericLiteralValue.Create(Number, UnitType);
end;

{ --- lengths and widths }

{ From the value in the rule to the one in the style. }
function ConvertLength(State: TStyleResolverState; Value: TCSSValue): TLength;
begin
  if Value is TCSSPrimitiveValue then
  begin
    Result := TCSSPrimitiveValue(Value).ConvertToLength(State.Lengths);
    if Value is TCSSNumericLiteralValue then
      Result.Quirk := TCSSNumericLiteralValue(Value).UnitType = TUnitType.kQuirkyEms;
    Exit;
  end;
  case WordOf(Value) of
    Kw.kMinContent, Kw.kWebkitMinContent: Result := TLength.Create(TLengthType.kMinContent);
    Kw.kMaxContent, Kw.kWebkitMaxContent: Result := TLength.Create(TLengthType.kMaxContent);
    Kw.kStretch, Kw.kWebkitFillAvailable: Result := TLength.Create(TLengthType.kStretch);
    Kw.kFitContent, Kw.kWebkitFitContent: Result := TLength.Create(TLengthType.kFitContent);
    Kw.kContent: Result := TLength.Create(TLengthType.kContent);
    Kw.kNone: Result := TLength.Create(TLengthType.kNone);
    Kw.kOverlapJoin: Result := TLength.Create(TLengthType.kOverlapJoin);
    { auto, and normal of gaps }
    else Result := TLength.Create(TLengthType.kAuto);
  end;
end;

{ a thin line does not vanish, and all others are whole pixels }
function ClampLineWidth(Width: Double): Single;
begin
  if (Width > 0) and (Width < 1) then Exit(1);
  Result := Floor(EnsureRange(Width, 0, 33554431));
end;

{ thin, medium and thick are 1, 3 and 5 pixels. }
function ConvertBorderWidth(State: TStyleResolverState; Value: TCSSValue): Single;
begin
  case WordOf(Value) of
    Kw.kThin: Result := State.Lengths.Zoom;
    Kw.kMedium: Result := 3 * State.Lengths.Zoom;
    Kw.kThick: Result := 5 * State.Lengths.Zoom;
    else Result := TCSSPrimitiveValue(Value).ComputeLength(State.Lengths);
  end;
  Result := ClampLineWidth(Result);
end;

{ This one may be below 0. }
function ConvertOutlineOffset(State: TStyleResolverState; Value: TCSSValue): Single;
var Offset: Double;
begin
  Offset := TCSSPrimitiveValue(Value).ComputeLength(State.Lengths);
  Result := ClampLineWidth(Abs(Offset));
  if Offset < 0 then Result := -Result;
end;

{ A number stays relative, and so do children compute theirs from their own size. A percentage becomes a length at once.
  }
function ConvertLineHeight(State: TStyleResolverState; Value: TCSSValue): TLength;
var
  Primitive: TCSSPrimitiveValue;
  FontSize: Single;
begin
  if not (Value is TCSSPrimitiveValue) then Exit(TLength.Create(TLengthType.kAuto));
  Primitive := TCSSPrimitiveValue(Value);
  if Primitive.IsLength then Exit(TLength.FromPixels(Primitive.ComputeLength(State.Lengths)));
  if Primitive.IsNumber then Exit(TLength.FromPercent(Primitive.ComputeNumber(State.Lengths) * 100));
  FontSize := State.Style.FontSize;
  if Primitive.IsPercentage then
    Exit(TLength.FromPixels(FontSize * Trunc(Primitive.ComputePercentage(State.Lengths)) / 100));
  Result := TLength.FromPixels(TLayoutUnit.Clamp(
    Primitive.ConvertToLength(State.Lengths).AsCalculationValue.Evaluate(
    TLayoutUnit.Clamp(FontSize).ToFloat)).ToFloat);
end;

{ the word itself for one, and a third of it at the usual size of text }
function ConvertTextStrokeWidth(State: TStyleResolverState; Value: TCSSValue): Single;
var Width: Single;
begin
  if Value is TCSSPrimitiveValue then Exit(TCSSPrimitiveValue(Value).ComputeLength(State.Lengths));
  Width := ConvertBorderWidth(State, Value);
  Result := NumberValue(Width / 48, TUnitType.kEms).ComputeLength(State.Lengths);
end;

{ --- positions }

function ComputePositionPart(State: TStyleResolverState; Value: TCSSValue): TCSSValue; inline;
begin
  Result := State.Computer.ComputePosition(Value);
end;

{ a pair for both directions, a list with one part for each layer or direction, or just one part }
function ComputePosition(State: TStyleResolverState; Value: TCSSValue; IsPair: Boolean): TCSSValue;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  if IsPair and (Value is TCSSValuePair) then
    Exit(TCSSValuePair.Create(ComputePositionPart(State, TCSSValuePair(Value).First),
      ComputePositionPart(State, TCSSValuePair(Value).Second), TIdenticalValuesPolicy.kKeepIdenticalValues));
  if Value is TCSSValueList then
  begin
    List := TCSSValueList.Create(TCSSValueList(Value).Separator);
    for I := 0 to TCSSValueList(Value).Count - 1 do
      List.Append(ComputePositionPart(State, TCSSValueList(Value)[I]));
    Exit(List);
  end;
  Result := ComputePositionPart(State, Value);
end;

{ --- lists of words }

{ The items of a list, or the value itself as the only one. }
procedure Collect(Value: TCSSValue; out Words: TCSSValues);
var I: SizeInt;
begin
  Words := nil;
  if Value is TCSSValueList then
  begin
    SetLength(Words, TCSSValueList(Value).Count);
    for I := 0 to High(Words) do Words[I] := TCSSValueList(Value)[I];
  end
  else
  begin
    SetLength(Words, 1);
    Words[0] := Value;
  end;
end;

{ those of Order that are in Value, in that order }
function InOrder(Value: TCSSValue; const Order: array of TCSSValueID): TCSSValue;
var
  Words: TCSSValues;
  Item: TCSSValue;
  List: TCSSValueList;
  ID: TCSSValueID;
begin
  if not (Value is TCSSValueList) then Exit(Value);
  Collect(Value, Words);
  List := TCSSValueList.CreateSpaceSeparated;
  for ID in Order do
    for Item in Words do
      if WordOf(Item) = ID then
      begin
        List.Append(Item);
        Break;
      end;
  if List.Count = 1 then Result := List[0] else Result := List;
end;

{ dense and column dense are all that there is of dense }
function ComputeGridAutoFlow(Value: TCSSValue): TCSSValue;
var
  Words: TCSSValues;
  Item: TCSSValue;
  IsColumn, IsDense: Boolean;
begin
  IsColumn := False;
  IsDense := False;
  Collect(Value, Words);
  for Item in Words do
    case WordOf(Item) of
      Kw.kColumn: IsColumn := True;
      Kw.kDense: IsDense := True;
    end;
  if not IsColumn and IsDense then Exit(Word(Kw.kDense));
  if IsColumn then Result := Word(Kw.kColumn) else Result := Word(Kw.kRow);
  if IsDense then Result := TCSSValueList.SpaceSeparatedOf([Result, Word(Kw.kDense)]);
end;

{ balance is wrap balance }
function ComputeFlexWrap(Value: TCSSValue): TCSSValue;
var
  Words: TCSSValues;
  Item: TCSSValue;
  Mode: TCSSValueID;
  IsBalanced: Boolean;
begin
  Mode := Kw.kNowrap;
  IsBalanced := False;
  Collect(Value, Words);
  for Item in Words do
    if WordOf(Item) = Kw.kBalance then IsBalanced := True else Mode := WordOf(Item);
  if IsBalanced and (Mode = Kw.kNowrap) then Mode := Kw.kWrap;
  Result := Word(Mode);
  if IsBalanced then
    if Mode = Kw.kWrap then Result := Word(Kw.kBalance)
    else Result := TCSSValueList.SpaceSeparatedOf([Result, Word(Kw.kBalance)]);
end;

{ what is not named comes last, and is named only if the order needs it }
function ComputePaintOrder(Value: TCSSValue): TCSSValue;
var
  First: TCSSValueID;
  Words: TCSSValues;

  function Two(B: TCSSValueID): TCSSValue;
  begin
    Result := TCSSValueList.SpaceSeparatedOf([Word(First), Word(B)]);
  end;

begin
  if not (Value is TCSSValueList) then Exit(Value);
  Collect(Value, Words);
  First := WordOf(Words[0]);
  if Length(Words) = 1 then Exit(Word(First));
  case First of
    Kw.kFill: Result := Two(Kw.kMarkers);
    Kw.kStroke: Result := Two(Kw.kMarkers);
    else Result := Two(Kw.kStroke);
  end;
end;

{ --- others }

{ the line numbers are not too large }
function ComputeGridPosition(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Words: TCSSValues;
  Item: TCSSValue;
  List: TCSSValueList;
  Name: TCSSValue;
  Number: LongInt;
  IsSpan, HasNumber: Boolean;
begin
  if not (Value is TCSSValueList) then Exit(Value);
  Collect(Value, Words);
  IsSpan := False;
  HasNumber := False;
  Number := 1;
  Name := nil;
  for Item in Words do
    if WordOf(Item) = Kw.kSpan then IsSpan := True
    else if Item is TCSSPrimitiveValue then
    begin
      Number := TCSSPrimitiveValue(Item).ComputeInteger(State.Lengths);
      HasNumber := True;
      if IsSpan then Number := EnsureRange(Number, 1, kGridMaxTracks)
      else if Number = 0 then Number := 1
      else Number := EnsureRange(Number, -kGridMaxTracks, kGridMaxTracks);
    end
    else Name := Item;
  List := TCSSValueList.CreateSpaceSeparated;
  if IsSpan then List.Append(Word(Kw.kSpan));
  { of `span 1 a` the 1 is not needed }
  if (HasNumber or (Name = nil)) and not (IsSpan and (Name <> nil) and (Number = 1)) then
    List.Append(NumberValue(Number, TUnitType.kInteger));
  if Name <> nil then List.Append(Name);
  Result := List;
end;

{ Text that is put before or after an element with "content". What stands behind a slash is for people who cannot see
  it. }
function ComputeContent(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Outer, Joined: TCSSValueList;
  Parts: array of TCSSValue;
  Part: TCSSValue;
  Text: UnicodeString;
  HasText: Boolean;
  I: SizeInt;

  procedure FlushText;
  begin
    if HasText then Joined.Append(TCSSStringValue.Create(Text));
    HasText := False;
    Text := '';
  end;

begin
  if (WordOf(Value) = Kw.kNone) and (State.PseudoId = TPseudoId.kPseudoIdNone) then Exit(Word(Kw.kNormal));
  if not (Value is TCSSValueList) then Exit(Value);
  Outer := TCSSValueList.CreateSlashSeparated;
  Text := '';
  HasText := False;
  for I := 0 to TCSSValueList(Value).Count - 1 do
  begin
    Joined := TCSSValueList.CreateSpaceSeparated;
    Collect(TCSSValueList(Value)[I], Parts);
    for Part in Parts do
      { texts that follow each other are one }
      if Part is TCSSStringValue then
      begin
        Text := Text + TCSSStringValue(Part).Value;
        HasText := True;
        if I > 0 then FlushText;
      end
      else
      begin
        FlushText;
        Joined.Append(State.Computer.Compute(Part, False));
      end;
    FlushText;
    Outer.Append(Joined);
  end;
  Result := Outer;
end;

{ filled is not said, but if it is alone }
function ComputeTextEmphasisStyle(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Words: TCSSValues;
  Item: TCSSValue;
  Mark: TCSSValueID;
  IsOpen: Boolean;
begin
  Collect(Value, Words);
  if (Words[0] is TCSSStringValue) or (WordOf(Words[0]) = Kw.kNone) then Exit(Words[0]);
  IsOpen := False;
  Mark := Kw.kInvalid;
  for Item in Words do
    case WordOf(Item) of
      Kw.kOpen: IsOpen := True;
      Kw.kFilled: ;
      else Mark := WordOf(Item);
    end;
  if Mark = Kw.kInvalid then
    if State.Style.IsHorizontalWritingMode then Mark := Kw.kDot else Mark := Kw.kSesame;
  Result := Word(Mark);
  if IsOpen then Result := TCSSValueList.SpaceSeparatedOf([Word(Kw.kOpen), Result]);
end;

{ "reverse" is auto and half a turn. }
function ComputeOffsetRotate(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Words: TCSSValues;
  Item: TCSSValue;
  Angle: Double;
  IsAuto: Boolean;
begin
  Collect(Value, Words);
  IsAuto := False;
  Angle := 0;
  for Item in Words do
    if WordOf(Item) = Kw.kAuto then IsAuto := True
    else if WordOf(Item) = Kw.kReverse then
    begin
      IsAuto := True;
      Angle := Angle + 180;
    end
    else Angle := Angle + TCSSPrimitiveValue(Item).ComputeDegrees(State.Lengths);
  Result := NumberValue(Angle, TUnitType.kDegrees);
  if IsAuto then Result := TCSSValueList.SpaceSeparatedOf([Word(Kw.kAuto), Result]);
end;

{ Always as two numbers, even if only one was given. }
function ComputeAspectRatio(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Words, Numbers: TCSSValues;
  Item, Ratio: TCSSValue;
  Slashed: TCSSValueList;
  HasAuto: Boolean;
  Second: TCSSValue;
begin
  if not (Value is TCSSValueList) then Exit(Value);
  Collect(Value, Words);
  HasAuto := False;
  Ratio := nil;
  for Item in Words do
    if WordOf(Item) = Kw.kAuto then HasAuto := True else Ratio := Item;
  if Ratio = nil then Exit(Word(Kw.kAuto));
  if Ratio is TCSSRatioValue then
  begin
    SetLength(Numbers, 2);
    Numbers[0] := TCSSRatioValue(Ratio).First;
    Numbers[1] := TCSSRatioValue(Ratio).Second;
  end
  else Collect(Ratio, Numbers);
  if Length(Numbers) > 1 then Second := State.Computer.Compute(Numbers[1], False)
  else Second := NumberValue(1, TUnitType.kNumber);
  Slashed := TCSSValueList.CreateSlashSeparated;
  Slashed.Append(State.Computer.Compute(Numbers[0], False));
  Slashed.Append(Second);
  if HasAuto then Result := TCSSValueList.SpaceSeparatedOf([Word(Kw.kAuto), Slashed]) else Result := Slashed;
end;

{ Angles are kept in quarters of a degree. }
function ComputeFontStyle(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  List: TCSSValueList;
  Angle: Single;
begin
  if WordOf(Value) = Kw.kOblique then Exit(Word(Kw.kItalic));
  if not (Value is TCSSFontStyleRangeValue) then Exit(Value);
  List := TCSSFontStyleRangeValue(Value);
  if (List.Count < 2) or not (List[1] is TCSSPrimitiveValue) then Exit(ComputeFontStyle(State, List[0]));
  Angle := Trunc(TCSSPrimitiveValue(List[1]).ComputeDegrees(State.Lengths) * 4) / 4;
  if Angle = 0 then Exit(Word(Kw.kNormal));
  Angle := Max(-90, Min(Angle, 90));
  { this is the angle of italic }
  if Angle = 14 then Exit(Word(Kw.kItalic));
  Result := TCSSFontStyleRangeValue.Create(TCSSPrimitiveValue(NumberValue(Angle, TUnitType.kDegrees)), nil);
end;

{ Compares two tags of features letter by letter. }
function IsBefore(const A, B: TAtomicString): Boolean;
var
  Left, Right: UnicodeString;
  I: SizeInt;
begin
  Left := UnicodeString(A);
  Right := UnicodeString(B);
  for I := 1 to Min(Length(Left), Length(Right)) do
    if Left[I] <> Right[I] then Exit(Left[I] < Right[I]);
  Result := False;
end;

{ Sorted by their tags, and of several with the same tag only the last stays. Computed values are compared as text by
  scripts, so the order matters. }
function ComputeFontFeatures(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Source, List: TCSSValueList;
  Tags: array of TAtomicString;
  Found: TCSSValues;
  Tag: TAtomicString;
  I, J, K, Count: SizeInt;
begin
  Result := State.Computer.Compute(Value, False);
  if not (Result is TCSSValueList) then Exit;
  Source := TCSSValueList(Result);
  Tags := nil;
  Found := nil;
  SetLength(Tags, Source.Count);
  SetLength(Found, Source.Count);
  Count := 0;
  for I := 0 to Source.Count - 1 do
  begin
    Tag := TCSSFontFeatureValue(Source[I]).Tag;
    J := 0;
    { Sorted by insertion, because there are hardly ever more than a few. }
    while (J < Count) and IsBefore(Tags[J], Tag) do Inc(J);
    if (J = Count) or (Tags[J] <> Tag) then
    begin
      for K := Count downto J + 1 do
      begin
        Tags[K] := Tags[K - 1];
        Found[K] := Found[K - 1];
      end;
      Inc(Count);
    end;
    Tags[J] := Tag;
    Found[J] := Source[I];
  end;
  List := TCSSValueList.CreateCommaSeparated;
  for I := 0 to Count - 1 do List.Append(Found[I]);
  Result := List;
end;

{ every length is said, but Spread only of a box }
function ComputeShadows(State: TStyleResolverState; Value: TCSSValue; HasSpread: Boolean): TCSSValue;
var
  Shadow: TCSSShadowValue;
  Blur, Spread: TCSSPrimitiveValue;
  Color: TCSSValue;
  Source, List: TCSSValueList;
  I: SizeInt;
begin
  Result := State.Computer.Compute(Value, True);
  if not (Result is TCSSValueList) then Exit;
  Source := TCSSValueList(Result);
  List := TCSSValueList.Create(Source.Separator);
  for I := 0 to Source.Count - 1 do
  begin
    Shadow := TCSSShadowValue(Source[I]);
    Color := Shadow.Color;
    if Color = nil then Color := Word(Kw.kCurrentcolor);
    Blur := Shadow.Blur;
    if Blur = nil then Blur := TCSSPrimitiveValue(NumberValue(0, TUnitType.kPixels));
    Spread := Shadow.Spread;
    if not HasSpread then Spread := nil
    else if Spread = nil then Spread := TCSSPrimitiveValue(NumberValue(0, TUnitType.kPixels));
    List.Append(TCSSShadowValue.Create(Shadow.X, Shadow.Y, Blur, Spread, Shadow.Style, Color));
  end;
  Result := List;
end;

{ consistent is not said }
function ComputeTextFit(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Words: TCSSValues;
  Item: TCSSValue;
  List: TCSSValueList;
begin
  Collect(State.Computer.Compute(Value, False), Words);
  List := TCSSValueList.CreateSpaceSeparated;
  for Item in Words do
    if WordOf(Item) <> Kw.kConsistent then List.Append(Item);
  Result := List;
end;

{ those from the end on that are Default are not said. One stays }
function WithoutLast(Value: TCSSValue; Default_: TCSSValueID): TCSSValue;
var
  List: TCSSValueList;
  I, Count: SizeInt;
begin
  if not (Value is TCSSValueList) then Exit(Value);
  Count := TCSSValueList(Value).Count;
  while (Count > 1) and (WordOf(TCSSValueList(Value)[Count - 1]) = Default_) do Dec(Count);
  List := TCSSValueList.CreateSpaceSeparated;
  for I := 0 to Count - 1 do List.Append(TCSSValueList(Value)[I]);
  if Count = 1 then Result := List[0] else Result := List;
end;

{ Words in a fixed order. All four that switch something off are none. }
function ComputeLigatures(Value: TCSSValue): TCSSValue;
begin
  Result := InOrder(Value, [Kw.kNoCommonLigatures, Kw.kCommonLigatures, Kw.kNoDiscretionaryLigatures,
    Kw.kDiscretionaryLigatures, Kw.kNoHistoricalLigatures, Kw.kHistoricalLigatures, Kw.kNoContextual,
    Kw.kContextual]);
  if Result.CssText = 'no-common-ligatures no-discretionary-ligatures no-historical-ligatures no-contextual' then
    Result := Word(Kw.kNone);
end;

{ in the order in which a script sees them }
function ComputeAlternates(Value: TCSSValue): TCSSValue;
const
  kOrder: array[0..6] of TCSSValueID = (Kw.kStylistic, Kw.kHistoricalForms, Kw.kSwash, Kw.kOrnaments,
    Kw.kAnnotation, Kw.kStyleset, Kw.kCharacterVariant);
var
  Words: TCSSValues;
  Item: TCSSValue;
  ID: TCSSValueID;
  List: TCSSValueList;
begin
  if not (Value is TCSSValueList) then Exit(Value);
  Collect(Value, Words);
  List := TCSSValueList.CreateSpaceSeparated;
  for ID in kOrder do
    for Item in Words do
      if (WordOf(Item) = ID) or (Item is TCSSFunctionValue) and (TCSSFunctionValue(Item).FunctionType = ID) then
        List.Append(Item);
  Result := List;
end;

{ In a fixed order, and with the short words strict and content where they say the same. }
function ComputeContain(Value: TCSSValue): TCSSValue;
var Text: UnicodeString;
begin
  if not (Value is TCSSValueList) or (WordOf(TCSSValueList(Value)[0]) = Kw.kStrict) or
    (WordOf(TCSSValueList(Value)[0]) = Kw.kContent) then Exit(Value);
  Result := InOrder(Value, [Kw.kSize, Kw.kInlineSize, Kw.kLayout, Kw.kStyle, Kw.kPaint]);
  Text := Result.CssText;
  if Text = 'size layout style paint' then Result := Word(Kw.kStrict)
  else if Text = 'layout style paint' then Result := Word(Kw.kContent);
end;

{ rect() and xywh() are inset() }
function InsetOf(State: TStyleResolverState; Value: TCSSBasicShapeBoxValue): TCSSValue;
var
  Resolver: TCSSLengthResolver;

  { The distance of one edge from the edge of the box. The right and lower ones are given from the left and top, so that
    they are taken from 100 percent. Size is what an xywh() adds. }
  function Side(Edge: TCSSValue; IsEnd: Boolean; Size: TCSSValue = nil): TCSSValue;
  var Length: TLength;
  begin
    if WordOf(Edge) = Kw.kAuto then Length := TLength.FromPercent(0)
    else
    begin
      Length := TCSSPrimitiveValue(Edge).ConvertToLength(Resolver);
      if Size <> nil then Length := Length.Add(TCSSPrimitiveValue(Size).ConvertToLength(Resolver));
      if IsEnd then Length := Length.SubtractFromOneHundredPercent;
    end;
    Result := TCSSPrimitiveValue.CreateFromLength(Length, 1);
  end;

var
  Radii: TCSSCornerRadii;
  Rect: TCSSBasicShapeRectValue;
  Box: TCSSBasicShapeXYWHValue;
begin
  Resolver := State.Unzoomed;
  Radii[0] := Value.TopLeftRadius;
  Radii[1] := Value.TopRightRadius;
  Radii[2] := Value.BottomRightRadius;
  Radii[3] := Value.BottomLeftRadius;
  if Value is TCSSBasicShapeRectValue then
  begin
    Rect := TCSSBasicShapeRectValue(Value);
    Result := TCSSBasicShapeInsetValue.Create(Side(Rect.Top, False), Side(Rect.Right, True), Side(Rect.Bottom, True),
      Side(Rect.Left, False), Radii);
  end
  else
  begin
    Box := TCSSBasicShapeXYWHValue(Value);
    Result := TCSSBasicShapeInsetValue.Create(Side(Box.Y, False), Side(Box.X, True, Box.Width),
      Side(Box.Y, True, Box.Height), Side(Box.X, False), Radii);
  end;
end;

{ of shape(): the words for places become lengths }
function ComputeCommands(State: TStyleResolverState; Shape: TCSSShapeValue): TCSSValue;
var
  Commands: TArray<TCSSShapeCommand>;
  Command: TCSSShapeCommand;
  I: SizeInt;

  { A place or a control point. Radius and angle are computed as usual. }
  function Place(Value: TCSSValue): TCSSValue;
  begin
    if Value = nil then Exit(nil);
    case WordOf(Value) of
      Kw.kXStart, Kw.kYStart: Result := NumberValue(0, TUnitType.kPercentage);
      Kw.kXEnd, Kw.kYEnd: Result := NumberValue(100, TUnitType.kPercentage);
      else Result := ComputePosition(State, Value, True);
    end;
  end;

begin
  Commands := nil;
  SetLength(Commands, Length(Shape.Commands));
  for I := 0 to High(Commands) do
  begin
    Command := Shape.Commands[I];
    Commands[I] := Command.WithParts(Place(Command.EndPoint), Place(Command.Control1), Place(Command.Control2),
      State.Computer.Compute(Command.Radius, False), State.Computer.Compute(Command.Angle, False));
  end;
  Result := TCSSShapeValue.Create(Shape.IsEvenOdd, Place(Shape.Origin), Commands);
end;

{ Shapes of clip-path and its like. A path takes the form in which its places are absolute, and the center of an ellipse
  becomes lengths. }
function ComputeShape(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  List: TCSSValueList;
  Ellipse: TCSSBasicShapeEllipseValue;
  X, Y: TCSSValue;
  I: SizeInt;
begin
  if (Value is TCSSValueList) and not (Value is TCSSBasicShapePolygonValue) then
  begin
    List := TCSSValueList.Create(TCSSValueList(Value).Separator);
    for I := 0 to TCSSValueList(Value).Count - 1 do List.Append(ComputeShape(State, TCSSValueList(Value)[I]));
    Exit(List);
  end;
  if Value is TCSSPathValue then
    Exit(TCSSPathValue.Create(TCSSPathValue(Value).Segments, TCSSPathValue(Value).IsEvenOdd, True));
  if Value is TCSSShapeValue then Exit(ComputeCommands(State, TCSSShapeValue(Value)));
  Result := State.Computer.Compute(Value, False);
  if (Value is TCSSBasicShapeRectValue) or (Value is TCSSBasicShapeXYWHValue) then
    Exit(InsetOf(State, TCSSBasicShapeBoxValue(Result)));
  if not (Value is TCSSBasicShapeEllipseValue) then Exit;
  Ellipse := TCSSBasicShapeEllipseValue(Value);
  if Ellipse.CenterX = nil then Exit;
  X := ComputePositionPart(State, Ellipse.CenterX);
  Y := ComputePositionPart(State, Ellipse.CenterY);
  Ellipse := TCSSBasicShapeEllipseValue(Result);
  if Ellipse.IsCircle then Result := TCSSBasicShapeEllipseValue.CreateCircle(Ellipse.RadiusX, X, Y)
  else Result := TCSSBasicShapeEllipseValue.Create(Ellipse.RadiusX, Ellipse.RadiusY, X, Y);
end;

{ the boxes that need not be said are left out }
function ComputeBorderShape(State: TStyleResolverState; Value: TCSSValue): TCSSValue;

  { Box is the one that is taken when none is said. }
  function Without(Shape: TCSSValue; Box: TCSSValueID): TCSSValue;
  begin
    if not (Shape is TCSSValuePair) then Exit(ComputeShape(State, Shape));
    Result := ComputeShape(State, TCSSValuePair(Shape).First);
    if WordOf(TCSSValuePair(Shape).Second) <> Box then
      Result := TCSSValuePair.Create(Result, TCSSValuePair(Shape).Second, TIdenticalValuesPolicy.kKeepIdenticalValues);
  end;

begin
  if WordOf(Value) <> Kw.kInvalid then Exit(Value);
  if (Value is TCSSValueList) and not (Value is TCSSBasicShapePolygonValue) then
    Result := TCSSValueList.SpaceSeparatedOf([Without(TCSSValueList(Value)[0], Kw.kBorderBox),
      Without(TCSSValueList(Value)[1], Kw.kPaddingBox)])
  else Result := Without(Value, Kw.kHalfBorderBox);
end;

{ step-start and step-end are other names of steps(1, start) and steps(1). }
function ComputeTimingFunctions(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Source, List: TCSSValueList;
  I: SizeInt;
  Item: TCSSValue;

  function OneStep(Position: TStepPosition): TCSSValue;
  begin
    Result := TCSSStepsTimingFunctionValue.Create(TCSSPrimitiveValue(NumberValue(1, TUnitType.kInteger)), Position);
  end;

begin
  Result := State.Computer.Compute(Value, False);
  if not (Result is TCSSValueList) then Exit;
  Source := TCSSValueList(Result);
  List := TCSSValueList.CreateCommaSeparated;
  for I := 0 to Source.Count - 1 do
  begin
    Item := Source[I];
    case WordOf(Item) of
      Kw.kStepStart: Item := OneStep(TStepPosition.kStart);
      Kw.kStepEnd: Item := OneStep(TStepPosition.kEnd);
    end;
    List.Append(Item);
  end;
  Result := List;
end;

{ percentages are numbers }
function ComputeScale(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Words: TCSSValues;
  Item: TCSSValue;
  List: TCSSValueList;
begin
  if WordOf(Value) <> Kw.kInvalid then Exit(Value);
  Collect(Value, Words);
  List := TCSSValueList.CreateSpaceSeparated;
  for Item in Words do
    if TCSSPrimitiveValue(Item).IsPercentage then
      List.Append(NumberValue(TCSSPrimitiveValue(Item).ComputePercentage(State.Lengths) / 100, TUnitType.kNumber))
    else List.Append(NumberValue(TCSSPrimitiveValue(Item).ComputeNumber(State.Lengths), TUnitType.kNumber));
  Result := List;
end;

function ComputeRuleColor(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
begin
  { within a link only one colour is taken, so that nothing can be learned of the pages that were visited }
  if State.Style.IsInsideLink and (Value is TCSSValueList) and ((TCSSValueList(Value).Count <> 1) or
    (TCSSValueList(Value)[0] is TCSSRepeatValue)) then Exit(Word(Kw.kCurrentcolor));
  Result := State.Computer.Compute(Value, True);
end;

{ amounts are numbers, not percentages }
function ComputeFilters(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Words: TCSSValues;
  List: TCSSValueList;
  Item: TCSSValue;
  Source, Target: TCSSFunctionValue;
  Primitive: TCSSPrimitiveValue;
  Amount: Double;
begin
  if not (Value is TCSSValueList) then Exit(Value);
  Collect(Value, Words);
  List := TCSSValueList.CreateSpaceSeparated;
  for Item in Words do
  begin
    if not (Item is TCSSFunctionValue) then
    begin
      List.Append(State.Computer.Compute(Item, False));
      Continue;
    end;
    Source := TCSSFunctionValue(Item);
    Target := TCSSFunctionValue.Create(Source.FunctionType);
    Primitive := nil;
    if (Source.Count > 0) and (Source[0] is TCSSPrimitiveValue) then Primitive := TCSSPrimitiveValue(Source[0]);
    case Source.FunctionType of
      Kw.kBlur:
        if Primitive = nil then Target.Append(NumberValue(0, TUnitType.kPixels))
        else Target.Append(State.Computer.Compute(Primitive, False));
      Kw.kDropShadow: Target.Append(TCSSValueList(ComputeShadows(State, Source, False))[0]);
      Kw.kHueRotate:
        if Primitive = nil then Target.Append(NumberValue(0, TUnitType.kDegrees))
        else Target.Append(NumberValue(Primitive.ComputeDegrees(State.Lengths), TUnitType.kDegrees));
      else
      begin
        if Primitive = nil then Amount := 1
        else if Primitive.IsPercentage then Amount := Primitive.ComputePercentage(State.Lengths) / 100
        else Amount := Primitive.ComputeNumber(State.Lengths);
        case Source.FunctionType of
          { These may be more than the whole. The others are cut at 1. }
          Kw.kBrightness, Kw.kSaturate, Kw.kContrast: ;
          else Amount := Max(0, Min(Amount, 1));
        end;
        Target.Append(NumberValue(Amount, TUnitType.kNumber));
      end;
    end;
    List.Append(Target);
  end;
  Result := List;
end;

{ is any word that is also the name of a colour one? }
function TakesColors(ID: TCSSPropertyID): Boolean;
begin
  case ID of
    P.kAccentColor, P.kBackgroundColor, P.kBorderBottomColor, P.kBorderLeftColor, P.kBorderRightColor,
    P.kBorderTopColor, P.kBoxShadow, P.kCaretColor, P.kColumnRuleColor, P.kFill, P.kFilter, P.kBackdropFilter,
    P.kFloodColor, P.kLightingColor, P.kOutlineColor, P.kRowRuleColor, P.kScrollbarColor, P.kStopColor, P.kStroke,
    P.kTextDecorationColor, P.kTextEmphasisColor, P.kTextShadow, P.kWebkitTapHighlightColor,
    P.kWebkitTextFillColor, P.kWebkitTextStrokeColor: Result := True;
    else Result := False;
  end;
end;

{ Widths of rules between columns, snapped to whole pixels of the screen as those of borders are. There may be a list
  with repeat() in it. }
function ComputeLineWidths(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  if Value is TCSSValueList then
  begin
    List := TCSSValueList.Create(TCSSValueList(Value).Separator);
    for I := 0 to TCSSValueList(Value).Count - 1 do
      List.Append(ComputeLineWidths(State, TCSSValueList(Value)[I]));
    Exit(List);
  end;
  if Value is TCSSRepeatValue then
    Exit(TCSSRepeatValue.Create(TCSSRepeatValue(Value).Repetitions,
      TCSSValueList(ComputeLineWidths(State, TCSSRepeatValue(Value).Values))));
  if (Value is TCSSPrimitiveValue) or (WordOf(Value) <> Kw.kInvalid) then
    Exit(NumberValue(ConvertBorderWidth(State, Value) / State.Lengths.Zoom, TUnitType.kPixels));
  Result := State.Computer.Compute(Value, False);
end;

{ A reflection without a mask says none. }
function ComputeReflection(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  Reflection: TCSSReflectValue;
  Mask: TCSSValue;
begin
  Result := State.Computer.Compute(Value, False);
  if not (Result is TCSSReflectValue) then Exit;
  Reflection := TCSSReflectValue(Result);
  Mask := Reflection.Mask;
  if Mask = nil then Mask := Word(Kw.kNone);
  Result := TCSSReflectValue.Create(Reflection.Direction, Reflection.Offset, Mask);
end;

{ words that mean the same as newer ones }
function ComputeFillLayerWords(Value: TCSSValue): TCSSValue;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  if Value is TCSSValueList then
  begin
    List := TCSSValueList.Create(TCSSValueList(Value).Separator);
    for I := 0 to TCSSValueList(Value).Count - 1 do
      List.Append(ComputeFillLayerWords(TCSSValueList(Value)[I]));
    Exit(List);
  end;
  case WordOf(Value) of
    Kw.kBorder: Result := Word(Kw.kBorderBox);
    Kw.kPadding: Result := Word(Kw.kPaddingBox);
    Kw.kContent: Result := Word(Kw.kContentBox);
    else Result := Value;
  end;
end;

{ The names with -webkit- are given as the ones that became standard. }
function ComputeCursor(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  if Value is TCSSValueList then
  begin
    List := TCSSValueList.Create(TCSSValueList(Value).Separator);
    for I := 0 to TCSSValueList(Value).Count - 1 do List.Append(ComputeCursor(State, TCSSValueList(Value)[I]));
    Exit(List);
  end;
  case WordOf(Value) of
    Kw.kWebkitGrab: Result := Word(Kw.kGrab);
    Kw.kWebkitGrabbing: Result := Word(Kw.kGrabbing);
    Kw.kWebkitZoomIn: Result := Word(Kw.kZoomIn);
    Kw.kWebkitZoomOut: Result := Word(Kw.kZoomOut);
    else Result := State.Computer.Compute(Value, False);
  end;
end;

{ auto auto is auto }
function ComputeFillSize(State: TStyleResolverState; Value: TCSSValue): TCSSValue;
var
  List: TCSSValueList;
  I: SizeInt;
begin
  if Value is TCSSValueList then
  begin
    List := TCSSValueList.Create(TCSSValueList(Value).Separator);
    for I := 0 to TCSSValueList(Value).Count - 1 do List.Append(ComputeFillSize(State, TCSSValueList(Value)[I]));
    Exit(List);
  end;
  if (Value is TCSSValuePair) and (WordOf(TCSSValuePair(Value).Second) = Kw.kAuto) then
    Value := TCSSValuePair(Value).First;
  Result := State.Computer.Compute(Value, False);
end;

{ The computed value of a property: what a script sees, and what children inherit. Most need only the general way at the
  end, and the ones above have rules of their own for it. }
function ComputeValueOf(ID: TCSSPropertyID; State: TStyleResolverState; Value: TCSSValue): TCSSValue;
begin
  case ID of
    P.kBaselineShift:
      if WordOf(Value) = Kw.kBaseline then Result := NumberValue(0, TUnitType.kPixels)
      else Result := State.Computer.Compute(Value, False);
    P.kCursor: Result := ComputeCursor(State, Value);
    P.kWebkitBoxReflect: Result := ComputeReflection(State, Value);
    P.kBackgroundClip, P.kBackgroundOrigin, P.kMaskClip, P.kMaskOrigin: Result := ComputeFillLayerWords(Value);
    P.kBackgroundSize, P.kMaskSize: Result := ComputeFillSize(State, Value);
    P.kTextSizeAdjust:
      if WordOf(Value) = Kw.kNone then Result := NumberValue(100, TUnitType.kPercentage)
      else Result := State.Computer.Compute(Value, False);
    P.kObjectPosition, P.kPerspectiveOrigin, P.kOffsetAnchor, P.kOffsetPosition:
      Result := ComputePosition(State, Value, True);
    P.kTransformOrigin, P.kBackgroundPositionX, P.kBackgroundPositionY, P.kWebkitMaskPositionX,
    P.kWebkitMaskPositionY:
      Result := ComputePosition(State, Value, False);
    P.kGridAutoFlow: Result := ComputeGridAutoFlow(Value);
    P.kFlexWrap: Result := ComputeFlexWrap(Value);
    P.kPaintOrder: Result := ComputePaintOrder(Value);
    P.kGridColumnStart, P.kGridColumnEnd, P.kGridRowStart, P.kGridRowEnd:
      Result := ComputeGridPosition(State, Value);
    P.kContent: Result := ComputeContent(State, Value);
    P.kTextEmphasisStyle: Result := ComputeTextEmphasisStyle(State, Value);
    P.kOffsetRotate: Result := ComputeOffsetRotate(State, Value);
    P.kAspectRatio: Result := ComputeAspectRatio(State, Value);
    P.kFontStyle: Result := ComputeFontStyle(State, Value);
    P.kFontFeatureSettings, P.kFontVariationSettings: Result := ComputeFontFeatures(State, Value);
    P.kBoxShadow: Result := ComputeShadows(State, Value, True);
    P.kTextShadow: Result := ComputeShadows(State, Value, False);
    P.kColumnRuleColor, P.kRowRuleColor: Result := ComputeRuleColor(State, Value);
    P.kFontVariantLigatures: Result := ComputeLigatures(Value);
    P.kFontVariantNumeric:
      Result := InOrder(Value, [Kw.kLiningNums, Kw.kOldstyleNums, Kw.kProportionalNums, Kw.kTabularNums,
        Kw.kDiagonalFractions, Kw.kStackedFractions, Kw.kOrdinal, Kw.kSlashedZero]);
    P.kFontVariantAlternates: Result := ComputeAlternates(Value);
    P.kContain: Result := ComputeContain(Value);
    P.kScrollMarkerGroup:
      if (WordOf(Value) = Kw.kBefore) or (WordOf(Value) = Kw.kAfter) then
        Result := TCSSValueList.SpaceSeparatedOf([Value, Word(Kw.kLinks)])
      else Result := Value;
    P.kBorderShape: Result := ComputeBorderShape(State, Value);
    P.kAnimationTimingFunction, P.kTransitionTimingFunction: Result := ComputeTimingFunctions(State, Value);
    P.kScale: Result := ComputeScale(State, Value);
    P.kHyphenateLimitChars: Result := WithoutLast(State.Computer.Compute(Value, False), Kw.kAuto);
    P.kTextEmphasisPosition: Result := WithoutLast(Value, Kw.kRight);
    P.kTextFit: Result := ComputeTextFit(State, Value);
    P.kFilter, P.kBackdropFilter: Result := ComputeFilters(State, Value);
    P.kClipPath, P.kShapeOutside, P.kObjectViewBox, P.kD: Result := ComputeShape(State, Value);
    P.kColumnRuleWidth, P.kRowRuleWidth: Result := ComputeLineWidths(State, Value);
    P.kTextDecorationLine:
      Result := InOrder(Value, [Kw.kUnderline, Kw.kOverline, Kw.kLineThrough, Kw.kBlink,
        Kw.kSpellingError, Kw.kGrammarError]);
    else Result := State.Computer.Compute(Value, TakesColors(ID));
  end;
end;

{ --- the properties that are more than a field }

{ display as one of the values of an enumeration. A single word is the usual case. Several, such as inline flow-root,
  name what is outside and what is inside separately. }
function DisplayOf(Value: TCSSValue): TDisplay;
var
  Words: TCSSValues;
  Item: TCSSValue;
  Inside: TCSSValueID;
  IsBlock, IsInline, IsItem: Boolean;

  { IsBlock was found out by then. }
  function Choose(Block, Inline_: TDisplay): TDisplay;
  begin
    if IsBlock then Result := Block else Result := Inline_;
  end;

begin
  Collect(Value, Words);
  if Length(Words) = 1 then
    case WordOf(Words[0]) of
      Kw.kInline: Exit(TDisplay.kInline);
      Kw.kBlock: Exit(TDisplay.kBlock);
      Kw.kListItem: Exit(TDisplay.kListItem);
      Kw.kInlineBlock: Exit(TDisplay.kInlineBlock);
      Kw.kTable: Exit(TDisplay.kTable);
      Kw.kInlineTable: Exit(TDisplay.kInlineTable);
      Kw.kTableRowGroup: Exit(TDisplay.kTableRowGroup);
      Kw.kTableHeaderGroup: Exit(TDisplay.kTableHeaderGroup);
      Kw.kTableFooterGroup: Exit(TDisplay.kTableFooterGroup);
      Kw.kTableRow: Exit(TDisplay.kTableRow);
      Kw.kTableColumnGroup: Exit(TDisplay.kTableColumnGroup);
      Kw.kTableColumn: Exit(TDisplay.kTableColumn);
      Kw.kTableCell: Exit(TDisplay.kTableCell);
      Kw.kTableCaption: Exit(TDisplay.kTableCaption);
      Kw.kWebkitBox: Exit(TDisplay.kWebkitBox);
      Kw.kWebkitInlineBox: Exit(TDisplay.kWebkitInlineBox);
      Kw.kFlex, Kw.kWebkitFlex: Exit(TDisplay.kFlex);
      Kw.kInlineFlex, Kw.kWebkitInlineFlex: Exit(TDisplay.kInlineFlex);
      Kw.kGrid: Exit(TDisplay.kGrid);
      Kw.kInlineGrid: Exit(TDisplay.kInlineGrid);
      Kw.kContents: Exit(TDisplay.kContents);
      Kw.kFlowRoot: Exit(TDisplay.kFlowRoot);
      Kw.kMath: Exit(TDisplay.kMath);
      Kw.kRuby: Exit(TDisplay.kRuby);
      Kw.kRubyText: Exit(TDisplay.kRubyText);
      else Exit(TDisplay.kNone);
    end;
  Inside := Kw.kFlow;
  IsBlock := False;
  IsInline := False;
  IsItem := False;
  for Item in Words do
    case WordOf(Item) of
      Kw.kBlock: IsBlock := True;
      Kw.kInline: IsInline := True;
      Kw.kListItem: IsItem := True;
      else Inside := WordOf(Item);
    end;
  { A list item is a block unless something else is said. }
  if IsItem then
  begin
    IsBlock := not IsInline;
    if Inside = Kw.kFlowRoot then Exit(Choose(TDisplay.kFlowRootListItem, TDisplay.kInlineFlowRootListItem));
    Exit(Choose(TDisplay.kListItem, TDisplay.kInlineListItem));
  end;
  case Inside of
    Kw.kFlowRoot: Result := Choose(TDisplay.kFlowRoot, TDisplay.kInlineBlock);
    Kw.kTable: Result := Choose(TDisplay.kTable, TDisplay.kInlineTable);
    Kw.kFlex: Result := Choose(TDisplay.kFlex, TDisplay.kInlineFlex);
    Kw.kGrid: Result := Choose(TDisplay.kGrid, TDisplay.kInlineGrid);
    Kw.kMath: Result := Choose(TDisplay.kBlockMath, TDisplay.kMath);
    Kw.kRuby: Result := Choose(TDisplay.kBlockRuby, TDisplay.kRuby);
    else Result := Choose(TDisplay.kBlock, TDisplay.kInline);
  end;
end;

{ The colour is kept twice: as the value that a script sees, and as the colour that currentcolor stands for. }
procedure SetColor(Style: TComputedStyle; const Color: TColor);
begin
  Style.SetColor(TCSSColor.Create(Color));
  Style.SetCurrentColor(Color);
end;

{ Black, or white where the page is dark. }
function InitialColor(Style: TComputedStyle): TColor;
begin
  Result := ColorFromKeyword(Kw.kCanvastext, Style.DarkColorScheme);
end;

{ currentcolor in the property color itself is the colour of the parent, so it is the same as inherit. }
procedure ApplyColor(State: TStyleResolverState; Value: TCSSValue);
var
  Parent: TColor;
  Computed: TCSSValue;
begin
  if Value is TCSSInitialColorValue then
  begin
    SetColor(State.Style, InitialColor(State.Style));
    Exit;
  end;
  if State.ParentStyle <> nil then Parent := State.ParentStyle.CurrentColor else Parent := InitialColor(State.Style);
  Computed := ComputeColor(Value, State.ColorContext);
  if IsCurrentColor(Computed) then SetColor(State.Style, Parent)
  else SetColor(State.Style, ResolveColor(Computed, Parent));
end;

{ `dark` alone makes a page dark, and with light it is as the user wishes }
procedure ApplyColorScheme(State: TStyleResolverState; Value: TCSSValue);
var
  Words: TCSSValues;
  Item: TCSSValue;
  HasDark, HasLight: Boolean;
begin
  Collect(Value, Words);
  HasDark := False;
  HasLight := False;
  for Item in Words do
    if Item is TCSSIdentifierValue then
    begin
      HasDark := HasDark or (WordOf(Item) = Kw.kDark);
      HasLight := HasLight or (WordOf(Item) = Kw.kLight);
    end
    else if Item is TCSSCustomIdentValue then
    begin
      HasDark := HasDark or (TCSSCustomIdentValue(Item).Value = TAtomicString.Create('dark'));
      HasLight := HasLight or (TCSSCustomIdentValue(Item).Value = TAtomicString.Create('light'));
    end;
  State.Style.SetColorScheme(Value);
  State.Style.SetDarkColorScheme(HasDark and (State.Settings.PrefersDark or not HasLight));
  State.Computer.Context := State.ColorContext;
end;

{ --- of the font }

{ how much smaller text is in a formula. https://www.w3.org/TR/mathml-core/#the-math-script-level-property }
function MathScriptScaleFactor(State: TStyleResolverState): Single;
var
  A, B: LongInt;
begin
  A := State.ParentStyle.MathDepth;
  B := State.Style.MathDepth;
  Result := Power(0.71, B - A);
end;

{ The size that font-size asks for. A word such as large is kept as a word too, because what it means depends on the
  family: monospace is smaller by default. IsAbsolute says that the user's own default had no part in it. }
function ConvertFontSize(State: TStyleResolverState; Value: TCSSValue): TFontSize;
var
  Parent: TFontSize;
  Primitive: TCSSPrimitiveValue;
  ID: TCSSValueID;
  Literal: TCSSNumericLiteralValue;
begin
  Result := Default(TFontSize);
  Parent := State.ParentSize;
  if Value is TCSSPendingSystemFontValue then
  begin
    Result.Value := State.Settings.DefaultFontSize;
    { as in Gecko, 2 points smaller }
    case TCSSPendingSystemFontValue(Value).SystemFontID of
      Kw.kWebkitMiniControl, Kw.kWebkitSmallControl, Kw.kWebkitControl:
        Result.Value := Result.Value - Single(Single(2 / Single(72)) * 96);
    end;
    Result.IsAbsolute := True;
    Exit;
  end;
  { The eight steps are numbered from 1. The table for them is with the font builder. }
  ID := WordOf(Value);
  case ID of
    Kw.kXxSmall: Result.Keyword := 1;
    Kw.kXSmall: Result.Keyword := 2;
    Kw.kSmall: Result.Keyword := 3;
    Kw.kMedium: Result.Keyword := 4;
    Kw.kLarge: Result.Keyword := 5;
    Kw.kXLarge: Result.Keyword := 6;
    Kw.kXxLarge: Result.Keyword := 7;
    Kw.kXxxLarge, Kw.kWebkitXxxLarge: Result.Keyword := 8;
    Kw.kSmaller, Kw.kLarger, Kw.kMath:
      begin
        Result.IsAbsolute := Parent.IsAbsolute;
        if ID = Kw.kSmaller then Result.Value := Double(Parent.Value) / Double(1.2)
        else if ID = Kw.kLarger then Result.Value := Double(Parent.Value) * Double(1.2)
        else if State.ParentStyle <> nil then Result.Value := Parent.Value * MathScriptScaleFactor(State);
      end;
  end;
  if ID <> Kw.kInvalid then Exit;
  Primitive := TCSSPrimitiveValue(Value);
  if Primitive.IsPercentage then
  begin
    Result.Value := Primitive.ComputePercentage(State.Unzoomed) * Parent.Value / 100;
    Result.IsAbsolute := Parent.IsAbsolute;
    Exit;
  end;
  if Value is TCSSNumericLiteralValue then
  begin
    Literal := TCSSNumericLiteralValue(Value);
    Result.IsAbsolute := Parent.IsAbsolute or not Literal.IsFontRelativeLength or
      (Literal.UnitType = TUnitType.kRems);
  end
  else Result.IsAbsolute := True;
  { Else it is a calc() with percentages, which count from the size of the parent. }
  if Primitive.IsLength then Result.Value := Primitive.ComputeLength(State.Unzoomed)
  else Result.Value := Primitive.ConvertToLength(State.Unzoomed).AsCalculationValue.Evaluate(Parent.Value);
end;

{ A number from 1 to 1000, in quarters as the original keeps it. The steps of bolder and lighter are given by the
  standard as a table: https://www.w3.org/TR/css-fonts-4/#relative-weights }
function ConvertFontWeight(State: TStyleResolverState; Value: TCSSValue): Single;
var Parent: Single;
begin
  if Value is TCSSPrimitiveValue then
    Exit(Trunc(EnsureRange(TCSSPrimitiveValue(Value).ComputeNumber(State.Lengths), 1, 1000) * 4) / 4);
  if State.ParentStyle <> nil then Parent := State.ParentStyle.FontWeight else Parent := 400;
  case WordOf(Value) of
    Kw.kBold: Result := 700;
    Kw.kBolder:
      if Parent < 350 then Result := 400
      else if Parent < 550 then Result := 700
      else if Parent < 900 then Result := 900
      else Result := Parent;
    Kw.kLighter:
      if Parent < 100 then Result := Parent
      else if Parent < 550 then Result := 100
      else if Parent < 750 then Result := 400
      else Result := 700;
    else Result := 400;
  end;
end;

{ The width of the letters in percent of the normal one. }
function ConvertFontStretch(State: TStyleResolverState; Value: TCSSValue): Single;
begin
  if Value is TCSSPrimitiveValue then
    Exit(Trunc(EnsureRange(TCSSPrimitiveValue(Value).ComputePercentage(State.Lengths), 0, 8191) * 4) / 4);
  case WordOf(Value) of
    Kw.kUltraCondensed: Result := 50;
    Kw.kExtraCondensed: Result := 62.5;
    Kw.kCondensed: Result := 75;
    Kw.kSemiCondensed: Result := 87.5;
    Kw.kSemiExpanded: Result := 112.5;
    Kw.kExpanded: Result := 125;
    Kw.kExtraExpanded: Result := 150;
    Kw.kUltraExpanded: Result := 200;
    else Result := 100;
  end;
end;

{ A list with a single family. }
function FontFamilyOf(const Name: UnicodeString): TCSSValue;
var List: TCSSValueList;
begin
  List := TCSSValueList.CreateCommaSeparated;
  List.Append(TCSSFontFamilyValue.Create(TAtomicString.Create(Name)));
  Result := List;
end;

{ What Chromium takes on Linux when nobody has chosen a font. }
function InitialFontFamily: TCSSValue; inline;
begin
  Result := FontFamilyOf('Times New Roman');
end;

{ --- text-align }

{ match-parent takes over what start and end meant in the parent, even if the direction is another one here. The word
  -internal-center is that of <th>, which gives way to any alignment that was inherited. }
function ConvertTextAlign(State: TStyleResolverState; Value: TCSSValue): TCSSValueID;
var
  Parent: TComputedStyle;
begin
  Result := WordOf(Value);
  Parent := State.ParentStyle;
  if (Result = Kw.kMatchParent) or (Result = Kw.kWebkitMatchParent) then
  begin
    if State.IsRoot or (Parent = nil) then Exit(Kw.kStart);
    Result := Parent.TextAlign;
    if (Result = Kw.kStart) or (Result = Kw.kEnd) then
      if (Result = Kw.kStart) = Parent.IsLeftToRight then Result := Kw.kLeft else Result := Kw.kRight;
  end
  else if Result = Kw.kInternalCenter then
  begin
    if (Parent <> nil) and (Parent.TextAlign <> Kw.kStart) then Result := Parent.TextAlign
    else Result := Kw.kCenter;
  end
  else if Result = Kw.kWebkitAuto then Result := Kw.kStart;
end;

{ --- one part of a property that holds several }

{ Changes one part and leaves the others. The Index counts from 0. The value itself is not changed, since other styles
  may share it, but replaced by a new one. }
procedure SetPart(State: TStyleResolverState; ID: TCSSPropertyID; Index: SizeInt; Value: TCSSValue);
var
  Old: TCSSValue;
  Words: TCSSValues;
  List: TCSSValueList;
begin
  Old := State.Style.Value(ID);
  if Old is TCSSValuePair then
  begin
    if Index = 0 then
      Old := TCSSValuePair.Create(Value, TCSSValuePair(Old).Second, TIdenticalValuesPolicy.kKeepIdenticalValues)
    else
      Old := TCSSValuePair.Create(TCSSValuePair(Old).First, Value, TIdenticalValuesPolicy.kKeepIdenticalValues);
    State.Style.SetValue(ID, Old);
    Exit;
  end;
  Collect(Old, Words);
  while Length(Words) <= Index do
  begin
    SetLength(Words, Length(Words) + 1);
    Words[High(Words)] := NumberValue(0, TUnitType.kPixels);
  end;
  Words[Index] := Value;
  List := TCSSValueList.CreateSpaceSeparated;
  for Old in Words do List.Append(Old);
  State.Style.SetValue(ID, List);
end;

{ Reads one part. One that is not said is 0, such as the third of transform-origin. }
function PartOf(Style: TComputedStyle; ID: TCSSPropertyID; Index: SizeInt): TCSSValue;
var
  Value: TCSSValue;
  Words: TCSSValues;
begin
  Value := Style.Value(ID);
  if Value is TCSSValuePair then
  begin
    if Index = 0 then Exit(TCSSValuePair(Value).First);
    Exit(TCSSValuePair(Value).Second);
  end;
  Collect(Value, Words);
  if Index < Length(Words) then Result := Words[Index] else Result := NumberValue(0, TUnitType.kPixels);
end;

{ is it one that only sets a part of another? }
function IsPartOfOther(ID: TCSSPropertyID; out Whole: TCSSPropertyID; out Index: SizeInt): Boolean;
begin
  Result := True;
  case ID of
    P.kWebkitPerspectiveOriginX, P.kWebkitPerspectiveOriginY:
      begin
        Whole := P.kPerspectiveOrigin;
        Index := Ord(ID) - Ord(P.kWebkitPerspectiveOriginX);
      end;
    P.kWebkitTransformOriginX, P.kWebkitTransformOriginY, P.kWebkitTransformOriginZ:
      begin
        Whole := P.kTransformOrigin;
        Index := Ord(ID) - Ord(P.kWebkitTransformOriginX);
      end;
    else Result := False;
  end;
end;

{ source, slice, width, outset and repeat with slashes between some of them }
procedure ApplyWebkitBorderImage(State: TStyleResolverState; Value: TCSSValue);
var
  Words, Sides: TCSSValues;
  Item: TCSSValue;

  { lengths are for the border too }
  procedure SetBorderWidths(Widths: TCSSValue);
  var
    Quad: TCSSQuadValue;

    { Is it a plain length? A number or a percentage says nothing about the border itself. }
    function IsFixed(Side: TCSSValue; out Width: Single): Boolean;
    var
      Primitive: TCSSPrimitiveValue;
      Length: TLength;
    begin
      Result := False;
      Width := 0;
      if not (Side is TCSSPrimitiveValue) then Exit;
      Primitive := TCSSPrimitiveValue(Side);
      if Primitive.IsNumber then Exit;
      Length := Primitive.ConvertToLength(State.Lengths);
      Result := Length.IsFixed;
      if Result then Width := Length.Pixels;
    end;

  var
    Width: Single;
  begin
    if not (Widths is TCSSQuadValue) then Exit;
    Quad := TCSSQuadValue(Widths);
    if IsFixed(Quad.Top, Width) then State.Style.SetBorderTopWidth(Width);
    if IsFixed(Quad.Right, Width) then State.Style.SetBorderRightWidth(Width);
    if IsFixed(Quad.Bottom, Width) then State.Style.SetBorderBottomWidth(Width);
    if IsFixed(Quad.Left, Width) then State.Style.SetBorderLeftWidth(Width);
  end;

begin
  Collect(Value, Words);
  for Item in Words do
    if (Item is TCSSValueList) and (TCSSValueList(Item).Separator = TCSSValueListSeparator.kSlash) then
    begin
      Collect(Item, Sides);
      if Length(Sides) > 0 then State.Style.SetBorderImageSlice(State.Computer.Compute(Sides[0], False));
      if Length(Sides) > 1 then
      begin
        State.Style.SetBorderImageWidth(State.Computer.Compute(Sides[1], False));
        SetBorderWidths(Sides[1]);
      end;
      if Length(Sides) > 2 then State.Style.SetBorderImageOutset(State.Computer.Compute(Sides[2], False));
    end
    else if Item is TCSSBorderImageSliceValue then
      State.Style.SetBorderImageSlice(State.Computer.Compute(Item, False))
    else if (Item is TCSSValuePair) or ((Item is TCSSIdentifierValue) and (WordOf(Item) <> Kw.kNone)) then
      State.Style.SetBorderImageRepeat(Item)
    else State.Style.SetBorderImageSource(State.Computer.Compute(Item, False));
end;

{ --- numbers }

{ Properties whose value is a number without a unit in the style. Most are cut to the range that they may have. }
function ConvertNumber(ID: TCSSPropertyID; State: TStyleResolverState; Value: TCSSValue): Single;
var Primitive: TCSSPrimitiveValue;
begin
  case ID of
    P.kFontWeight: Exit(ConvertFontWeight(State, Value));
    P.kFontStretch: Exit(ConvertFontStretch(State, Value));
    P.kBorderBottomWidth, P.kBorderLeftWidth, P.kBorderRightWidth, P.kBorderTopWidth, P.kOutlineWidth:
      Exit(ConvertBorderWidth(State, Value));
    P.kOutlineOffset: Exit(ConvertOutlineOffset(State, Value));
    P.kWebkitTextStrokeWidth: Exit(ConvertTextStrokeWidth(State, Value));
  end;
  Primitive := TCSSPrimitiveValue(Value);
  case ID of
    P.kScrollMarginBottom, P.kScrollMarginLeft, P.kScrollMarginRight, P.kScrollMarginTop:
      Result := Primitive.ComputeLength(State.Lengths);
    P.kWebkitBorderHorizontalSpacing, P.kWebkitBorderVerticalSpacing:
      Result := Primitive.ComputeLengthAsInteger(State.Lengths);
    P.kOpacity, P.kFillOpacity, P.kStrokeOpacity, P.kFloodOpacity, P.kStopOpacity, P.kShapeImageThreshold:
      Result := EnsureRange(Primitive.ComputeNumber(State.Lengths), 0, 1);
    else Result := EnsureRange(Primitive.ComputeNumber(State.Lengths), -kMaxFloat, kMaxFloat);
  end;
end;

{ Properties that are whole numbers. }
function ConvertInteger(ID: TCSSPropertyID; State: TStyleResolverState; Value: TCSSValue): LongInt;
begin
  { none of -webkit-line-clamp }
  if not (Value is TCSSPrimitiveValue) then Exit(0);
  Result := TCSSPrimitiveValue(Value).ComputeInteger(State.Lengths);
  case ID of
    P.kOrphans, P.kWidows: Result := EnsureRange(Result, 1, High(SmallInt));
    P.kWebkitBoxOrdinalGroup: Result := Max(Result, 1);
  end;
end;

{ How deep in fractions and exponents an element of a formula is. auto-add counts one deeper, but only within a parent
  that is set compactly, and add(n) counts n deeper. }
procedure ApplyMathDepth(State: TStyleResolverState; Value: TCSSValue);
var Parent, Depth: LongInt;
begin
  Parent := 0;
  if State.ParentStyle <> nil then Parent := State.ParentStyle.MathDepth;
  if Value is TCSSValueList then
    Depth := EnsureRange(Parent + TCSSPrimitiveValue(TCSSValueList(Value)[0]).ComputeInteger(State.Lengths),
      Low(SmallInt), High(SmallInt))
  else if Value is TCSSPrimitiveValue then
    Depth := EnsureRange(TCSSPrimitiveValue(Value).ComputeInteger(State.Lengths), Low(SmallInt), High(SmallInt))
  else
  begin
    Depth := Parent;
    if (State.ParentStyle <> nil) and (State.ParentStyle.MathStyle = Kw.kCompact) then Inc(Depth);
  end;
  State.Style.SetMathDepth(Depth);
end;

{ --- applying }

{ Older names of the same thing, from the time when the browsers each had their own. }
function CanonicalWord(ID: TCSSPropertyID; Word: TCSSValueID): TCSSValueID;
begin
  Result := Word;
  case ID of
    P.kOverflowX, P.kOverflowY:
      if Word = Kw.kOverlay then Result := Kw.kAuto;
    P.kUnicodeBidi:
      case Word of
        Kw.kWebkitIsolate: Result := Kw.kIsolate;
        Kw.kWebkitIsolateOverride: Result := Kw.kIsolateOverride;
        Kw.kWebkitPlaintext: Result := Kw.kPlaintext;
      end;
    P.kWebkitBoxOrient:
      case Word of
        Kw.kInlineAxis: Result := Kw.kHorizontal;
        Kw.kBlockAxis: Result := Kw.kVertical;
      end;
    P.kWritingMode:
      case Word of
        Kw.kLr, Kw.kLrTb, Kw.kRl, Kw.kRlTb: Result := Kw.kHorizontalTb;
        Kw.kTb, Kw.kTbRl: Result := Kw.kVerticalRl;
      end;
    P.kRubyPosition:
      if Word = Kw.kBefore then Result := Kw.kOver
      else if Word = Kw.kAfter then Result := Kw.kUnder;
    P.kTextOrientation:
      if Word = Kw.kVerticalRight then Result := Kw.kMixed
      else if Word = Kw.kSidewaysRight then Result := Kw.kSideways;
    P.kTextCombineUpright: if Word = Kw.kHorizontal then Result := Kw.kAll;
  end;
end;

{ Sets a property to a value of its own, which is not initial or inherit. The few with special rules come first. For all
  others the table of fields says what kind of thing the style keeps. }
procedure ApplyValue(ID: TCSSPropertyID; State: TStyleResolverState; Value: TCSSValue);
var
  Style: TComputedStyle;
  Field: PStyleField;
  Zoom: Single;
  Whole: TCSSPropertyID;
  Index: SizeInt;
begin
  Style := State.Style;
  case ID of
    P.kDisplay: Style.SetDisplay(DisplayOf(Value));
    P.kColor: ApplyColor(State, Value);
    P.kColorScheme: ApplyColorScheme(State, Value);
    P.kZoom:
      begin
        if WordOf(Value) <> Kw.kInvalid then Zoom := 1
        else Zoom := TCSSPrimitiveValue(Value).ComputeNumber(State.Lengths);
        if Zoom = 0 then Zoom := 1;
        State.SetZoom(Zoom);
      end;
    P.kFontSize: State.SetFontSize(ConvertFontSize(State, Value));
    P.kFontFamily:
      if Value is TCSSValueList then Style.SetFontFamily(Value)
      else if Value is TCSSPendingSystemFontValue then Style.SetFontFamily(FontFamilyOf('Arial'))
      { the very same, as a font that nobody chose is told by that }
      else Style.SetFontFamily(State.Settings.InitialStyle.FontFamily);
    P.kLineHeight: Style.SetLineHeight(ConvertLineHeight(State, Value));
    P.kLetterSpacing, P.kWordSpacing:
      if WordOf(Value) = Kw.kNormal then Style.SetLength(ID, TLength.FromPixels(0))
      else Style.SetLength(ID, ConvertLength(State, Value));
    P.kTextAlign: Style.SetTextAlign(ConvertTextAlign(State, Value));
    P.kMathDepth: ApplyMathDepth(State, Value);
    P.kZIndex:
      begin
        Style.SetHasAutoZIndex(WordOf(Value) = Kw.kAuto);
        Style.SetZIndex(ConvertInteger(ID, State, Value));
      end;
    P.kOutlineStyle:
      begin
        Style.SetOutlineStyleIsAuto(WordOf(Value) = Kw.kAuto);
        Style.SetOutlineStyle(WordOf(Value));
      end;
    P.kResize:
      if (WordOf(Value) <> Kw.kAuto) and (WordOf(Value) <> Kw.kInternalTextareaAuto) then
        Style.SetResize(WordOf(Value))
      else if State.Settings.TextAreasAreResizable then Style.SetResize(Kw.kBoth)
      else Style.SetResize(Kw.kNone);
    P.kWebkitBorderImage: ApplyWebkitBorderImage(State, Value);
    P.kWebkitBoxDecorationBreak: Style.SetBoxDecorationBreak(WordOf(Value));
    { of a page that is printed }
    P.kSize: ;
    else
    begin
      if IsPartOfOther(ID, Whole, Index) then
      begin
        SetPart(State, Whole, Index, ComputePositionPart(State, Value));
        Exit;
      end;
      Field := FieldOf(ID);
      { font: menu }
      { A system font has nothing to say about these, so they are as at the beginning. }
      if (Value is TCSSPendingSystemFontValue) and (Field.Kind <> TStyleFieldKind.kNoField) and
        (State.Settings.InitialStyle <> nil) then
      begin
        Style.CopyField(ID, State.Settings.InitialStyle);
        Exit;
      end;
      case Field.Kind of
        TStyleFieldKind.kKeyword: Style.SetKeyword(ID, CanonicalWord(ID, WordOf(Value)));
        TStyleFieldKind.kLength: Style.SetLength(ID, ConvertLength(State, Value));
        TStyleFieldKind.kNumber: Style.SetNumber(ID, ConvertNumber(ID, State, Value));
        TStyleFieldKind.kInteger: Style.SetInteger(ID, ConvertInteger(ID, State, Value));
        TStyleFieldKind.kValue: Style.SetValue(ID, ComputeValueOf(ID, State, Value));
      end;
    end;
  end;
end;

{ The value a property has when nobody says anything. It is copied from the initial style, which was made once. }
procedure ApplyInitial(ID: TCSSPropertyID; State: TStyleResolverState);
var
  Style, Initial: TComputedStyle;
  Whole: TCSSPropertyID;
  Index: SizeInt;
  Size: TFontSize;
begin
  Style := State.Style;
  Initial := State.Settings.InitialStyle;
  case ID of
    P.kDisplay: Style.SetDisplay(TDisplay.kInline);
    P.kColor: SetColor(Style, InitialColor(Style));
    P.kColorScheme: ApplyColorScheme(State, Word(Kw.kNormal));
    P.kZoom: State.SetZoom(1);
    P.kFontSize:
      begin
        Size := Default(TFontSize);
        Size.Keyword := kInitialKeywordSize;
        State.SetFontSize(Size);
      end;
    P.kBorderBottomWidth, P.kBorderLeftWidth, P.kBorderRightWidth, P.kBorderTopWidth, P.kOutlineWidth:
      Style.SetNumber(ID, ConvertBorderWidth(State, Word(Kw.kMedium)));
    P.kZIndex:
      begin
        Style.SetHasAutoZIndex(True);
        Style.SetZIndex(0);
      end;
    P.kOutlineStyle:
      begin
        Style.SetOutlineStyleIsAuto(False);
        Style.SetOutlineStyle(Kw.kNone);
      end;
    P.kWebkitBorderImage:
      for Whole in [P.kBorderImageOutset, P.kBorderImageRepeat, P.kBorderImageSlice, P.kBorderImageSource,
        P.kBorderImageWidth] do Style.CopyField(Whole, Initial);
    P.kWebkitBoxDecorationBreak: Style.CopyField(P.kBoxDecorationBreak, Initial);
    else
      if IsPartOfOther(ID, Whole, Index) then SetPart(State, Whole, Index, PartOf(Initial, Whole, Index))
      else if FieldOf(ID).Kind <> TStyleFieldKind.kNoField then Style.CopyField(ID, Initial);
  end;
end;

{ The value of the parent. }
procedure ApplyInherit(ID: TCSSPropertyID; State: TStyleResolverState);
var
  Style, Parent: TComputedStyle;
  Whole: TCSSPropertyID;
  Index: SizeInt;
  Factor: Double;
begin
  Style := State.Style;
  Parent := State.ParentStyle;
  case ID of
    P.kDisplay: Style.SetDisplay(Parent.Display);
    P.kColor: SetColor(Style, Parent.CurrentColor);
    P.kColorScheme:
      begin
        Style.SetColorScheme(Parent.ColorScheme);
        Style.SetDarkColorScheme(Parent.DarkColorScheme);
        State.Computer.Context := State.ColorContext;
      end;
    P.kZoom: State.SetZoom(Parent.Zoom);
    P.kFontSize: State.SetFontSize(State.ParentSize);
    P.kZIndex:
      begin
        Style.SetHasAutoZIndex(Parent.HasAutoZIndex);
        Style.SetZIndex(Parent.ZIndex);
      end;
    P.kOutlineStyle:
      begin
        Style.SetOutlineStyleIsAuto(Parent.OutlineStyleIsAuto);
        Style.SetOutlineStyle(Parent.OutlineStyle);
      end;
    P.kWebkitBorderImage:
      for Whole in [P.kBorderImageOutset, P.kBorderImageRepeat, P.kBorderImageSlice, P.kBorderImageSource,
        P.kBorderImageWidth] do Style.CopyField(Whole, Parent);
    P.kWebkitBoxDecorationBreak: Style.CopyField(P.kBoxDecorationBreak, Parent);
    else
    begin
      if IsPartOfOther(ID, Whole, Index) then
      begin
        SetPart(State, Whole, Index, PartOf(Parent, Whole, Index));
        Exit;
      end;
      if FieldOf(ID).Kind = TStyleFieldKind.kNoField then Exit;
      Style.CopyField(ID, Parent);
      if Parent.EffectiveZoom = Style.EffectiveZoom then Exit;
      { what is a length on the screen is another one now }
      Factor := Style.EffectiveZoom / Parent.EffectiveZoom;
      case FieldOf(ID).Kind of
        TStyleFieldKind.kLength:
          if Parent.Length(ID).IsFixed or Parent.Length(ID).IsCalculated then
            Style.SetLength(ID, Parent.Length(ID).Zoom(Factor));
        TStyleFieldKind.kNumber:
          case ID of
            P.kBorderBottomWidth, P.kBorderLeftWidth, P.kBorderRightWidth, P.kBorderTopWidth, P.kOutlineWidth:
              Style.SetNumber(ID, ClampLineWidth(Parent.Number(ID) * Factor));
            P.kOutlineOffset, P.kWebkitTextStrokeWidth, P.kWebkitBorderHorizontalSpacing,
            P.kWebkitBorderVerticalSpacing, P.kScrollMarginBottom, P.kScrollMarginLeft, P.kScrollMarginRight,
            P.kScrollMarginTop:
              Style.SetNumber(ID, Parent.Number(ID) * Factor);
          end;
      end;
    end;
  end;
end;

type
  TWideKind = (kNone, kIsInitial, kIsInherited);

{ Is it initial, inherit or unset, and what does unset mean for this property? At the root there is nobody to inherit
  from. }
function WideKind(Value: TCSSValue; State: TStyleResolverState; IsInherited: Boolean): TWideKind;
begin
  if not (Value is TCSSWideKeywordValue) then Exit(TWideKind.kNone);
  Result := TWideKind.kIsInitial;
  case TCSSWideKeywordValue(Value).Keyword of
    TCSSWideKeyword.kInherit: Result := TWideKind.kIsInherited;
    TCSSWideKeyword.kInitial: ;
    else if IsInherited then Result := TWideKind.kIsInherited;
  end;
  if State.ParentStyle = nil then Result := TWideKind.kIsInitial;
end;

{ Sets a property, whatever kind of value it is. This is what the cascade calls. }
procedure ApplyProperty(ID: TCSSPropertyID; State: TStyleResolverState; Value: TCSSValue);
begin
  case WideKind(Value, State, TCSSPropertyFlag.kInherited in PropertyData(ID).Flags) of
    TWideKind.kIsInitial: ApplyInitial(ID, State);
    TWideKind.kIsInherited: ApplyInherit(ID, State);
    else ApplyValue(ID, State, Value);
  end;
end;

{ --- properties that the page made }

{ Sets a custom property. One without registration keeps its text as it is. One that the page registered with a syntax
  is parsed and computed here, and falls back to the parent or its initial value if it does not fit. }
procedure ApplyCustomProperty(const Name: TAtomicString; State: TStyleResolverState; Value: TCSSValue);
var
  Registration: TPropertyRegistration;
  Variable: TStyleVariable;
  IsInherited, HasColors: Boolean;
  Declaration: TCSSUnparsedDeclarationValue;
  Context: TCSSParserContext;
  Component: TCSSSyntaxComponent;

  { One without registration has no initial value, so its variable stays empty. }
  procedure SetInitial;
  begin
    Variable := Default(TStyleVariable);
    if Registration <> nil then
    begin
      Variable.Data := Registration.InitialData;
      Variable.Value := Registration.InitialValue;
    end;
  end;

  procedure SetInherited;
  begin
    if (State.ParentStyle = nil) or not State.ParentStyle.FindVariable(Name, IsInherited, Variable) then SetInitial;
  end;

begin
  Registration := nil;
  if State.Settings.Registry <> nil then Registration := State.Settings.Registry.Find(Name);
  IsInherited := (Registration = nil) or Registration.Inherits_;
  Variable := Default(TStyleVariable);
  case WideKind(Value, State, IsInherited) of
    TWideKind.kIsInitial: SetInitial;
    TWideKind.kIsInherited: SetInherited;
    else
      if Value is TCSSInvalidVariableValue then
      begin
        if (Registration <> nil) and not Registration.Syntax.IsUniversal then
          if IsInherited then SetInherited else SetInitial;
      end
      else
      begin
        Declaration := nil;
        if Value is TCSSUnparsedDeclarationValue then Declaration := TCSSUnparsedDeclarationValue(Value);
        if Registration = nil then
        begin
          if Declaration = nil then Exit;
          Variable.Data := Declaration.Data;
        end
        else
        begin
          if Declaration <> nil then
          begin
            Context := Declaration.Context;
            if Context = nil then Context := State.Settings.ParserContext;
            Value := Registration.Syntax.Parse(Declaration.Data.Text, Context);
          end;
          if Value = nil then
          begin
            if IsInherited then SetInherited else SetInitial;
          end
          else
          begin
            HasColors := False;
            for Component in Registration.Syntax.Components do
              HasColors := HasColors or (Component.SyntaxType = TCSSSyntaxType.kColor);
            if not (Value is TCSSUnparsedDeclarationValue) then Value := State.Computer.Compute(Value, HasColors);
            Variable.Value := Value;
            Variable.Data := TCSSVariableData.Create(Value.CssText);
          end;
        end;
      end;
  end;
  State.Style.SetVariable(Name, Variable, IsInherited);
end;

{ --- the first style }

{ The style with all properties at their initial values. All others are made as copies of it. The initial values stand
  as text in the table of fields and go through the same parser as those of a page. }
function CreateInitialStyle(const Settings: TStyleSettings): TComputedStyle;
var
  State: TStyleResolverState;
  Copy: TStyleSettings;
  ID: TCSSPropertyID;
  Stream: TCSSParserTokenStream;
  Context: TCSSParserContext;
  Value: TCSSValue;
  Size: TFontSize;
begin
  Copy := Settings;
  Copy.InitialStyle := nil;
  Result := TComputedStyle.Create;
  Result.SetEffectiveZoom(1);
  Context := TCSSParserContext.Create(kUASheetMode);
  State := TStyleResolverState.Create(@Copy, nil, kPseudoIdNone, nil, nil, nil);
  try
    State.Style := Result;
    { the size first, as others are given in em }
    Size := Default(TFontSize);
    Size.Keyword := kInitialKeywordSize;
    State.SetFontSize(Size);
    Result.SetFontFamily(InitialFontFamily);
    State.UpdateFont;
    for ID := kFirstCSSProperty to kLastLonghand do
    begin
      if (FieldOf(ID).Kind = TStyleFieldKind.kNoField) or (ID = P.kFontFamily) or (ID = P.kFontSize) then Continue;
      Stream.Init(FieldOf(ID).Initial);
      Value := ParseSingleValue(ID, Stream, Context);
      { a word that no style sheet may use, or a property that is not read yet }
      if Value = nil then Value := Word(CssValueKeywordID(TStringView.Create(UnicodeString(FieldOf(ID).Initial))));
      Assert(not (Value is TCSSIdentifierValue) or (WordOf(Value) <> Kw.kInvalid),
        GetCSSPropertyName(ID) + ': ' + FieldOf(ID).Initial);
      { Nothing else is special here. }
      case ID of
        { the word stays, as this one is not zoomed: it is always 3 pixels of the screen }
        P.kColumnRuleWidth, P.kRowRuleWidth: Result.SetValue(ID, Value);
        else ApplyValue(ID, State, Value);
      end;
    end;
    SetColor(Result, TColor.FromRGBA32($FF000000));
    Result.SetDisplay(TDisplay.kInline);
    Result.SetOriginalDisplay(TDisplay.kInline);
    State.FinishFont;
  finally
    State.Free;
  end;
end;

end.
