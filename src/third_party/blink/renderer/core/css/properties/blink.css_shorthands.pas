{ blink.css_shorthands - reads a property that sets several others. After
  Chromium 150's third_party/blink/renderer/core/css/properties/
  shorthands/shorthands_custom.cc, css/properties/css_parsing_utils.cc and the InitialValue
  functions of css/properties/longhands/longhands_custom.cc. Copyright
  2016-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - There is no class for each property, but one function with a case.
  - Not here yet: offset, position-try, animation-range and timeline-trigger. }
unit blink.css_shorthands;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_property_names, blink.css_tokenizer, blink.css_parser_context, blink.css_value,
  blink.css_property_value;

{ adds the values to Properties. False if it is wrong, and then
  some may have been added. What is left in the stream is for
  the caller to look at. UseAlias: it was written under its old name }
function ParseShorthand(Prop: TCSSPropertyID; var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  UseAlias: Boolean; var Properties: TCSSPropertyValues): Boolean;

{ what a property is set to by a shorthand that has nothing for it }
function InitialValueOf(Prop: TCSSPropertyID): TCSSValue;

implementation

uses blink.css_value_keywords, blink.css_unit_type, blink.css_primitive_value, blink.css_values,
  blink.css_grid_values, blink.css_parsing_utils,
  blink.css_parsing_utils_images, blink.css_parsing_utils_layout, blink.css_parsing_utils_text,
    blink.css_parsing_utils_effects,
  blink.css_longhands, blink.css_parser_fast_paths, blink.grid_area;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

const
  kAll = TCSSValueRange.kAll;
  kNonNegative = TCSSValueRange.kNonNegative;
  kUnitlessForbidden = TUnitlessQuirk.kForbid;

function Word(ID: TCSSValueID): TCSSValue;
begin
  Result := TCSSIdentifierValue.Create(ID);
end;

function Initial: TCSSValue;
begin
  Result := TCSSWideKeywordValue.Create(TCSSWideKeyword.kInitial);
end;

{ What a part of a shorthand is when it was left out, in the cases where the original writes the value itself and not
  the word initial. Scripts can see the difference in the text of a rule. }
function InitialValueOf(Prop: TCSSPropertyID): TCSSValue;

  { The same number on all four sides. }
  function Quad(Number: Double): TCSSQuadValue;
  begin
    Result := TCSSQuadValue.Create(TCSSNumericLiteralValue.Create(Number, TUnitType.kInteger));
  end;

begin
  case Prop of
    P.kAnimationName, P.kAnimationFillMode, P.kBorderTopStyle, P.kBorderRightStyle, P.kBorderBottomStyle,
    P.kBorderLeftStyle, P.kBorderImageSource, P.kGridTemplateAreas: Result := Word(Kw.kNone);
    P.kAnimationDirection, P.kAnimationRangeStart, P.kAnimationRangeEnd, P.kTransitionBehavior, P.kColorScheme:
      Result := Word(Kw.kNormal);
    P.kAnimationTimeline, P.kAnimationDuration, P.kGridAutoColumns, P.kGridAutoRows, P.kMaskSize: Result := Word(
      Kw.kAuto);
    P.kAnimationPlayState: Result := Word(Kw.kRunning);
    P.kAnimationTimingFunction, P.kTransitionTimingFunction: Result := Word(Kw.kEase);
    P.kAnimationDelay, P.kTransitionDelay, P.kTransitionDuration:
      Result := TCSSNumericLiteralValue.Create(0, TUnitType.kSeconds);
    P.kAnimationIterationCount: Result := TCSSNumericLiteralValue.Create(1, TUnitType.kNumber);
    P.kTransitionProperty: Result := Word(Kw.kAll);
    P.kBorderTopColor, P.kBorderRightColor, P.kBorderBottomColor, P.kBorderLeftColor: Result := Word(
      Kw.kCurrentcolor);
    P.kBorderTopWidth, P.kBorderRightWidth, P.kBorderBottomWidth, P.kBorderLeftWidth: Result := Word(Kw.kMedium);
    P.kBorderImageOutset: Result := Quad(0);
    P.kBorderImageWidth: Result := Quad(1);
    P.kBorderImageRepeat:
      Result := TCSSValuePair.Create(Word(Kw.kStretch), Word(Kw.kStretch),
        TIdenticalValuesPolicy.kDropIdenticalValues);
    P.kBorderImageSlice:
      Result := TCSSBorderImageSliceValue.Create(
        TCSSQuadValue.Create(TCSSNumericLiteralValue.Create(100, TUnitType.kPercentage)), False);
    P.kFlexDirection, P.kGridAutoFlow: Result := Word(Kw.kRow);
    P.kFlexWrap: Result := Word(Kw.kNowrap);
    P.kMaskClip, P.kMaskOrigin: Result := Word(Kw.kBorderBox);
    P.kMaskComposite: Result := Word(Kw.kAdd);
    P.kMaskMode: Result := Word(Kw.kMatchSource);
    P.kWebkitMaskPositionX, P.kWebkitMaskPositionY:
      Result := TCSSNumericLiteralValue.Create(0, TUnitType.kPercentage);
    P.kMaskRepeat: Result := TCSSRepeatStyleValue.Create(Kw.kRepeat);
    else Result := Initial;
  end;
end;

type
  { one shorthand that is being read }
  TReader = record
  private
    FProp: TCSSPropertyID;
    FUseAlias: Boolean;
    FStream: ^TCSSParserTokenStream;
    FContext: TCSSParserContext;
    FProperties: ^TCSSPropertyValues;

    procedure Add(ID: TCSSPropertyID; Value: TCSSValue; IsImplicit: Boolean = False);
    procedure AddWord(ID: TCSSPropertyID; Value: TCSSValueID);
    { Value or, if that is nil, Default }
    procedure AddOr(ID: TCSSPropertyID; Value: TCSSValue; Default: TCSSValueID);
    { the Index-th property that this one sets }
    function Part(Index: LongInt): TCSSPropertyID;
    function ParseLonghand(ID: TCSSPropertyID): TCSSValue;
    function Slash: Boolean;
    function AtEndOrImportant: Boolean;

    { the same for two sides, or one for each }
    function TwoSides: Boolean;
    function FourSides: Boolean;
    { the parts in any order. UseInitialValue: what is not there is not just "initial" }
    function AnyOrder(UseInitialValue: Boolean = False): Boolean;
    { one value for all }
    function SameForAll: Boolean;
    function Animation(const Parts: array of TCSSPropertyID): Boolean;
    function Timeline: Boolean;
    function BackgroundOrMask: Boolean;
    function BackgroundOrMaskPosition: Boolean;
    function Border(Width, Style, Color: TCSSPropertyID): Boolean;
    function BorderImage(DefaultFill: Boolean): Boolean;
    function BorderRadius: Boolean;
    function BorderSpacing: Boolean;
    function PageBreak(Prop: TCSSPropertyID; Always: TCSSValueID; Sides: Boolean): Boolean;
    function Columns: Boolean;
    function Container: Boolean;
    function Flex: Boolean;
    function Font: Boolean;
    function FontSynthesis: Boolean;
    function FontVariant: Boolean;
    function GridLines: Boolean;
    function GridArea: Boolean;
    function GridTemplateParts(out Rows, Columns, Areas: TCSSValue): Boolean;
    function GridTemplate: Boolean;
    function Grid: Boolean;
    function ListStyle: Boolean;
    function PlaceContent: Boolean;
    { place-items and place-self }
    function Place: Boolean;
    function Rules(const Directions: array of TCSSPropertyID): Boolean;
    function RuleBreak: Boolean;
    function RuleInsetValue: TCSSValue;
    function RuleInset: Boolean;
    function RuleInsetPair: Boolean;
    function TextBox: Boolean;
    function WhiteSpace: Boolean;
    function Read: Boolean;
  end;

{ --- helpers }

{ The value for one longhand. IsImplicit: it was not in the text, but comes from the shorthand. }
procedure TReader.Add(ID: TCSSPropertyID; Value: TCSSValue; IsImplicit: Boolean);
begin
  FProperties.Add(ID, Value, FProp, IsImplicit);
end;

{ A longhand whose value is a single word. }
procedure TReader.AddWord(ID: TCSSPropertyID; Value: TCSSValueID);
begin
  Add(ID, Word(Value));
end;

procedure TReader.AddOr(ID: TCSSPropertyID; Value: TCSSValue; Default: TCSSValueID);
begin
  if Value = nil then Value := Word(Default);
  Add(ID, Value);
end;

function TReader.Part(Index: LongInt): TCSSPropertyID;
begin
  Result := LonghandOf(FProp, Index);
end;

{ Reads a value by the rules of a longhand. If it does not fit, nothing is read and the result is nil. }
function TReader.ParseLonghand(ID: TCSSPropertyID): TCSSValue;
begin
  Result := blink.css_longhands.ParseLonghand(ID, FStream^, FContext, FProp, FUseAlias);
end;

function TReader.Slash: Boolean;
begin
  Result := ConsumeSlashIncludingWhitespace(FStream^);
end;

{ Is the value over? Only !important may follow. }
function TReader.AtEndOrImportant: Boolean;
begin
  Result := FStream.AtEnd or AtDelimiter(FStream.Peek^, '!');
end;

{ --- the simple ones }

{ margin-block: 1px 2px. A single value counts for both. }
function TReader.TwoSides: Boolean;
var First, Second: TCSSValue;
begin
  First := ParseLonghand(Part(0));
  if First = nil then Exit(False);
  Second := ParseLonghand(Part(1));
  if Second = nil then Second := First;
  Add(Part(0), First);
  Add(Part(1), Second);
  Result := True;
end;

{ margin: 1px 2px 3px 4px, from the top and round with the clock. What is missing is taken from the side across. }
function TReader.FourSides: Boolean;
var Sides: array[0..3] of TCSSValue; I: LongInt;
begin
  FillChar(Sides, SizeOf(Sides), 0);
  for I := 0 to 3 do
  begin
    Sides[I] := ParseLonghand(Part(I));
    if Sides[I] = nil then Break;
  end;
  if Sides[0] = nil then Exit(False);
  Complete4Sides(Sides);
  for I := 0 to 3 do Add(Part(I), Sides[I]);
  Result := True;
end;

{ outline: red 1px solid. In each round every part that has no value yet may try. The words do not overlap, so the order
  of trying makes no difference. }
function TReader.AnyOrder(UseInitialValue: Boolean): Boolean;
var Values: array[0..5] of TCSSValue; I, Last: LongInt; Found: Boolean;
begin
  FillChar(Values, SizeOf(Values), 0);
  Result := False;
  Last := LonghandCount(FProp) - 1;
  repeat
    Found := False;
    { What did not appear is set back all the same. That is the point of a shorthand. }
    for I := 0 to Last do
    begin
      if Values[I] <> nil then Continue;
      Values[I] := ParseLonghand(Part(I));
      if Values[I] = nil then Continue;
      Found := True;
      Result := True;
      Break;
    end;
  until not Found or FStream.AtEnd;
  if not Result then Exit;
  for I := 0 to Last do
  begin
    if Values[I] = nil then
      if UseInitialValue then Values[I] := InitialValueOf(Part(I)) else Values[I] := Initial;
    Add(Part(I), Values[I]);
  end;
end;

function TReader.SameForAll: Boolean;
var Value: TCSSValue; I: LongInt;
begin
  Value := ParseLonghand(Part(0));
  Result := Value <> nil;
  if Result then
    for I := 0 to LonghandCount(FProp) - 1 do Add(Part(I), Value);
end;

{ --- animations }

{  }
function TReader.Animation(const Parts: array of TCSSPropertyID): Boolean;
var
  Values: array[0..10] of TCSSValueList;
  IsRead: array[0..10] of Boolean;
  Value: TCSSValue;
  I: LongInt;
  FoundAny, Found: Boolean;

  { Can it be set back by the shorthand, but not said in it? }
  function IsResetOnly(ID: TCSSPropertyID): Boolean;
  begin
    Result := (ID = P.kAnimationTimeline) or (ID = P.kAnimationRangeStart) or (ID = P.kAnimationRangeEnd);
  end;

  { Tries to read the value that one longhand has for one animation. }
  function OneValue(ID: TCSSPropertyID): TCSSValue;
  var Stream: ^TCSSParserTokenStream; Context: TCSSParserContext;
  begin
    Stream := @FStream^;
    Context := FContext;
    case ID of
      P.kAnimationDelay, P.kTransitionDelay: Result := ConsumeAnimationDelay(Stream^, Context);
      P.kAnimationDirection:
        Result := ConsumeIdent(Stream^, [Kw.kNormal, Kw.kAlternate, Kw.kReverse, Kw.kAlternateReverse]);
      P.kAnimationDuration: Result := ConsumeAnimationDuration(Stream^, Context);
      P.kAnimationFillMode: Result := ConsumeIdent(Stream^, [Kw.kNone, Kw.kForwards, Kw.kBackwards, Kw.kBoth]);
      P.kAnimationIterationCount: Result := ConsumeAnimationIterationCount(Stream^, Context);
      P.kAnimationName: Result := ConsumeAnimationName(Stream^, Context);
      P.kAnimationPlayState: Result := ConsumeIdent(Stream^, [Kw.kRunning, Kw.kPaused]);
      P.kAnimationTimingFunction, P.kTransitionTimingFunction:
        Result := ConsumeAnimationTimingFunction(Stream^, Context);
      P.kTransitionDuration: Result := ConsumeTransitionDuration(Stream^, Context);
      P.kTransitionProperty: Result := ConsumeTransitionProperty(Stream^, Context);
      P.kTransitionBehavior: Result := ConsumeIdent(Stream^, [Kw.kNormal, Kw.kAllowDiscrete]);
      else Result := nil;
    end;
  end;

begin
  { One list for each longhand, with an entry for each animation. }
  for I := 0 to High(Parts) do Values[I] := TCSSValueList.CreateCommaSeparated;
  repeat
    FillChar(IsRead, SizeOf(IsRead), 0);
    FoundAny := False;
    repeat
      Found := False;
      for I := 0 to High(Parts) do
      begin
        if IsRead[I] then Continue;
        Value := OneValue(Parts[I]);
        if Value = nil then Continue;
        Values[I].Append(Value);
        IsRead[I] := True;
        Found := True;
        FoundAny := True;
        Break;
      end;
    { The first time is the duration and the second the delay, because the duration stands before it in Parts. }
    until not Found or FStream.AtEnd or (FStream.Peek.GetType = kCommaToken);
    if not FoundAny then Exit(False);
    for I := 0 to High(Parts) do
      if not IsRead[I] and (not IsResetOnly(Parts[I]) or (Values[I].Count = 0)) then
        Values[I].Append(InitialValueOf(Parts[I]));
  until not ConsumeCommaIncludingWhitespace(FStream^);
  for I := 0 to High(Parts) do
    if (Parts[I] = P.kTransitionProperty) and not IsValidPropertyList(Values[I]) then Exit(False);
  for I := 0 to High(Parts) do Add(Parts[I], Values[I]);
  Result := True;
end;

{ scroll-timeline and view-timeline: a name, an axis and, with view-timeline, how much is cut off at the ends. }
function TReader.Timeline: Boolean;
var Names, Axes, Insets: TCSSValueList; Name, Axis, Inset: TCSSValue; HasInset: Boolean;
begin
  Names := TCSSValueList.CreateCommaSeparated;
  Axes := TCSSValueList.CreateCommaSeparated;
  Insets := TCSSValueList.CreateCommaSeparated;
  HasInset := LonghandCount(FProp) = 3;
  repeat
    Name := ConsumeIdent(FStream^, [Kw.kNone]);
    if Name = nil then Name := ConsumeDashedIdent(FStream^);
    if Name = nil then Exit(False);
    Axis := ConsumeIdent(FStream^, [Kw.kBlock, Kw.kInline, Kw.kX, Kw.kY]);
    Inset := nil;
    if HasInset then
    begin
      Inset := ConsumeTimelineInset(FStream^, FContext);
      if Inset = nil then Inset := TCSSValuePair.Create(Word(Kw.kAuto), Word(Kw.kAuto),
        TIdenticalValuesPolicy.kDropIdenticalValues)
      else if Axis = nil then Axis := ConsumeIdent(FStream^, [Kw.kBlock, Kw.kInline, Kw.kX, Kw.kY]);
      Insets.Append(Inset);
    end;
    if Axis = nil then Axis := Word(Kw.kBlock);
    Names.Append(Name);
    Axes.Append(Axis);
  until not ConsumeCommaIncludingWhitespace(FStream^);
  Add(Part(0), Names);
  Add(Part(1), Axes);
  if HasInset then Add(Part(2), Insets);
  Result := True;
end;

{ --- backgrounds and borders }

{ a list with only one value is that value }
function ListOrValue(List: TCSSValueList): TCSSValue;
begin
  if List.Count = 1 then Result := List[0] else Result := List;
end;

{ Several layers with commas between them. The parts of each are in any order, except that the size stands behind the
  position and a slash. }
function TReader.BackgroundOrMask: Boolean;
var
  Layers: array[0..9] of TCSSValueList;
  Current: array[0..9] of TCSSValue;
  Position: TCSSPosition;
  I, Last: LongInt;
  Found, FoundAny, HasPosition, IsFinal: Boolean;
  Origin, Clip: TCSSValue;

  { One part of one layer, other than its position and its size. }
  function Component(ID: TCSSPropertyID): TCSSValue;
  begin
    case ID of
      P.kBackgroundClip: Result := ConsumeBackgroundClip(FStream^, FContext);
      P.kBackgroundAttachment: Result := ConsumeBackgroundAttachment(FStream^, FContext);
      P.kBackgroundOrigin: Result := ConsumeBackgroundBox(FStream^, FContext);
      P.kBackgroundImage, P.kMaskImage: Result := ConsumeImageOrNone(FStream^, FContext);
      P.kBackgroundColor: Result := ConsumeColor(FStream^, FContext);
      P.kMaskClip:
        if FUseAlias then Result := ConsumePrefixedBackgroundBoxOrText(FStream^, FContext)
        else Result := ConsumeCoordBoxOrNoClip(FStream^, FContext);
      P.kMaskOrigin:
        if FUseAlias then Result := ConsumePrefixedBackgroundBox(FStream^, FContext)
        else Result := ConsumeCoordBox(FStream^, FContext);
      P.kBackgroundRepeat, P.kMaskRepeat: Result := ConsumeRepeatStyle(FStream^, FContext);
      P.kMaskComposite: Result := ConsumeMaskComposite(FStream^, FContext);
      P.kMaskMode: Result := ConsumeMaskMode(FStream^, FContext);
      else Result := nil;
    end;
  end;

  { of what the layer does not say }
  function Missing(ID: TCSSPropertyID): TCSSValue;
  begin
    if ((ID = P.kBackgroundClip) or (ID = P.kMaskClip)) and (Origin <> nil) then Exit(Origin);
    if (ID = P.kBackgroundOrigin) and (Clip <> nil) and
      ((Clip is TCSSValuePair) or (TCSSIdentifierValue(Clip).ValueID = Kw.kBorderArea)) then
      Exit(Word(Kw.kBorderBox));
    if FProp = P.kMask then Result := InitialValueOf(ID) else Result := Initial;
  end;

begin
  Result := False;
  Last := LonghandCount(FProp) - 1;
  for I := 0 to Last do Layers[I] := TCSSValueList.CreateCommaSeparated;
  IsFinal := False;
  repeat
    { a colour is for the last layer only }
    if IsFinal then Exit;
    FillChar(Current, SizeOf(Current), 0);
    Origin := nil;
    Clip := nil;
    FoundAny := False;
    repeat
      Found := False;
      HasPosition := False;
      for I := 0 to Last do
      begin
        if Current[I] <> nil then Continue;
        { A position sets two longhands at once, X and Y. }
        case Part(I) of
          P.kBackgroundPositionX, P.kWebkitMaskPositionX:
          begin
            if not ConsumePosition(FStream^, FContext, kUnitlessForbidden, True, Position) then Continue;
            Current[I] := Position.X;
            Current[I + 1] := Position.Y;
            HasPosition := True;
          end;
          P.kBackgroundPositionY, P.kWebkitMaskPositionY: Continue;
          P.kBackgroundSize, P.kMaskSize:
          begin
            if not Slash then Continue;
            Current[I] := ConsumeBackgroundSize(FStream^, FContext);
            { it comes right after the position }
            if (Current[I] = nil) or not HasPosition then Exit;
          end;
          else Current[I] := Component(Part(I));
        end;
        if Current[I] = nil then Continue;
        case Part(I) of
          P.kBackgroundOrigin, P.kMaskOrigin: Origin := Current[I];
          P.kBackgroundClip: Clip := Current[I];
          P.kBackgroundColor: IsFinal := True;
        end;
        Found := True;
        FoundAny := True;
      end;
    until not Found or FStream.AtEnd or (FStream.Peek.GetType = kCommaToken);
    if not FoundAny then Exit;
    for I := 0 to Last do
    begin
      if Current[I] = nil then Current[I] := Missing(Part(I));
      Layers[I].Append(Current[I]);
    end;
  until not ConsumeCommaIncludingWhitespace(FStream^);
  for I := 0 to Last do
    if Part(I) = P.kBackgroundColor then Add(P.kBackgroundColor, Layers[I][Layers[I].Count - 1])
    else Add(Part(I), ListOrValue(Layers[I]));
  Result := True;
end;

{ Splits each position into its horizontal and its vertical half. }
function TReader.BackgroundOrMaskPosition: Boolean;
var X, Y: TCSSValueList; Position: TCSSPosition;
begin
  X := TCSSValueList.CreateCommaSeparated;
  Y := TCSSValueList.CreateCommaSeparated;
  repeat
    if not ConsumePosition(FStream^, FContext, TUnitlessQuirk.kAllow, (FProp = P.kBackgroundPosition) or FUseAlias,
      Position) then
      Exit(False);
    X.Append(Position.X);
    Y.Append(Position.Y);
  until not ConsumeCommaIncludingWhitespace(FStream^);
  Add(Part(0), ListOrValue(X));
  Add(Part(1), ListOrValue(Y));
  Result := True;
end;

{ border: 1px solid red, which sets four sides at once and takes the border image away. }
function TReader.Border(Width, Style, Color: TCSSPropertyID): Boolean;
const
  Sides: array[0..2] of TCSSPropertyID = (P.kBorderTopWidth, P.kBorderTopStyle, P.kBorderTopColor);
var Values: array[0..2] of TCSSValue; I: LongInt; Found: Boolean;

  { Here a word is written in the place of what is missing, not initial. }
  procedure AddAll(Shorthand: TCSSPropertyID; Value: TCSSValue; Usual: TCSSValueID);
  begin
    if Value = nil then Value := Word(Usual);
    FProperties.AddExpanded(Shorthand, Value);
  end;

begin
  FillChar(Values, SizeOf(Values), 0);
  Result := False;
  repeat
    Found := False;
    for I := 0 to 2 do
      if not Found and (Values[I] = nil) then
      begin
        Values[I] := ParseLonghand(Sides[I]);
        Found := Values[I] <> nil;
        { commas were always let through here }
        if Found then ConsumeCommaIncludingWhitespace(FStream^);
      end;
    Result := Result or Found;
  until not Found;
  if not Result then Exit;
  AddAll(Width, Values[0], Kw.kMedium);
  AddAll(Style, Values[1], Kw.kNone);
  AddAll(Color, Values[2], Kw.kCurrentcolor);
  if FProp <> P.kBorder then Exit;
  for I := 0 to LonghandCount(P.kBorderImage) - 1 do
    FProperties.Add(LonghandOf(P.kBorderImage, I), InitialValueOf(LonghandOf(P.kBorderImage, I)), P.kBorderImage,
      True);
end;

{ DefaultFill: the older -webkit-mask-box-image fills the middle without being told to. }
function TReader.BorderImage(DefaultFill: Boolean): Boolean;
var Parts: TBorderImageParts; I: LongInt; Value: TCSSValue;
begin
  Result := ConsumeBorderImageComponents(FStream^, FContext, DefaultFill, Parts);
  if not Result then Exit;
  for I := 0 to LonghandCount(FProp) - 1 do
  begin
    case Part(I) of
      P.kBorderImageSource, P.kWebkitMaskBoxImageSource: Value := Parts.Source;
      P.kBorderImageSlice, P.kWebkitMaskBoxImageSlice: Value := Parts.Slice;
      P.kBorderImageWidth, P.kWebkitMaskBoxImageWidth: Value := Parts.Width;
      P.kBorderImageOutset, P.kWebkitMaskBoxImageOutset: Value := Parts.Outset;
      else Value := Parts.Repeat_;
    end;
    if Value = nil then Value := InitialValueOf(Part(I));
    Add(Part(I), Value);
  end;
end;

{ Radii with a slash: the horizontal ones stand before it, the vertical ones after it. }
function TReader.BorderRadius: Boolean;
const
  Corners: array[0..3] of TCSSPropertyID = (P.kBorderTopLeftRadius, P.kBorderTopRightRadius,
    P.kBorderBottomRightRadius,
    P.kBorderBottomLeftRadius);
var Horizontal, Vertical: TCSSRadii; I: LongInt;
begin
  Result := ConsumeRadii(Horizontal, Vertical, FStream^, FContext, FUseAlias);
  if Result then
    for I := 0 to 3 do
      Add(Corners[I], TCSSValuePair.Create(Horizontal[I], Vertical[I], TIdenticalValuesPolicy.kDropIdenticalValues));
end;

{ Horizontal, then vertical. One value counts for both. }
function TReader.BorderSpacing: Boolean;
var First, Second: TCSSValue;
begin
  First := ConsumeLength(FStream^, FContext, kNonNegative, TUnitlessQuirk.kAllow);
  if First = nil then Exit(False);
  Second := ConsumeLength(FStream^, FContext, kNonNegative, TUnitlessQuirk.kAllow);
  if Second = nil then Second := First;
  Add(P.kWebkitBorderHorizontalSpacing, First);
  Add(P.kWebkitBorderVerticalSpacing, Second);
  Result := True;
end;

{ --- columns, flexible boxes and grids }

{ the old names of break-after and so on. Always: what "always" is now, or kInvalid }
function TReader.PageBreak(Prop: TCSSPropertyID; Always: TCSSValueID; Sides: Boolean): Boolean;
var ID: TCSSValueID;
begin
  ID := FStream.ConsumeIncludingWhitespace.Id;
  if (ID = Kw.kAlways) and (Always <> Kw.kInvalid) then ID := Always
  else if not IdentMatches(ID, [Kw.kAuto, Kw.kAvoid]) and
    not (Sides and IdentMatches(ID, [Kw.kLeft, Kw.kRight])) then Exit(False);
  AddWord(Prop, ID);
  Result := True;
end;

{ A width and a number of columns in any order, and a height after a slash. auto may stand for either. }
function TReader.Columns: Boolean;
var Width, Count, Height: TCSSValue; I, Found: LongInt;
begin
  Width := nil;
  Count := nil;
  Found := 0;
  for I := 1 to 2 do
  begin
    if ConsumeIdent(FStream^, [Kw.kAuto]) <> nil then
    begin
      Inc(Found);
      Continue;
    end;
    if Width = nil then
    begin
      Width := ConsumeColumnLength(FStream^, FContext);
      if Width <> nil then
      begin
        Inc(Found);
        Continue;
      end;
    end;
    if Count = nil then
    begin
      Count := ConsumePositiveInteger(FStream^, FContext);
      if Count <> nil then Inc(Found);
    end;
  end;
  if Found = 0 then Exit(False);
  Height := nil;
  if Slash then
  begin
    Height := ConsumeIdent(FStream^, [Kw.kAuto]);
    if Height = nil then Height := ConsumeLength(FStream^, FContext, kNonNegative);
    if Height = nil then Exit(False);
  end;
  AddOr(P.kColumnWidth, Width, Kw.kAuto);
  AddOr(P.kColumnCount, Count, Kw.kAuto);
  AddOr(P.kColumnHeight, Height, Kw.kAuto);
  AddWord(P.kColumnWrap, Kw.kAuto);
  Result := True;
end;

{ container: name / type. }
function TReader.Container: Boolean;
var Name, Kind: TCSSValue;
begin
  Name := ParseLonghand(P.kContainerName);
  if Name = nil then Exit(False);
  Kind := nil;
  if Slash then
  begin
    Kind := ParseLonghand(P.kContainerType);
    if Kind = nil then Exit(False);
  end;
  Add(P.kContainerName, Name);
  AddOr(P.kContainerType, Kind, Kw.kNormal);
  Result := True;
end;

{ flex: grow shrink basis. The one word none is 0 0 auto. If the basis is missing it is 0, and not the auto that the
  property itself begins with. That is what the standard asks for, and what surprises most people about flex: 1. }
function TReader.Flex: Boolean;
var Grow, Shrink, Basis, Number: TCSSValue; State: TCSSParserTokenStream.TState;

  function Literal(Value: Double; UnitType: TUnitType = TUnitType.kNumber): TCSSValue;
  begin
    Result := TCSSNumericLiteralValue.Create(Value, UnitType);
  end;

  { what is not good is not read }
  function OnePart: Boolean;
  begin
    FStream.EnsureLookAhead;
    State := FStream.Save;
    Number := ConsumeNumber(FStream^, FContext, kNonNegative);
    if Number <> nil then
    begin
      Result := True;
      if Grow = nil then Grow := Number
      else if Shrink = nil then Shrink := Number
      else if (Basis = nil) and (Number is TCSSNumericLiteralValue) and
        (TCSSNumericLiteralValue(Number).DoubleValue = 0) then Basis := Literal(0, TUnitType.kPixels)
      else
      begin
        FStream.Restore(State);
        Result := False;
      end;
      Exit;
    end;
    if Basis <> nil then Exit(False);
    Basis := ConsumeIdent(FStream^, [Kw.kAuto, Kw.kContent, Kw.kMinContent, Kw.kMaxContent, Kw.kFitContent,
      Kw.kStretch]);
    if Basis = nil then Basis := ConsumeLengthOrPercent(FStream^, FContext, kNonNegative);
    Result := Basis <> nil;
    { a number after it would be another one }
    if Result and (Grow <> nil) and (Shrink = nil) then Shrink := Literal(1);
  end;

begin
  Grow := nil;
  Shrink := nil;
  Basis := nil;
  if ConsumeIdent(FStream^, [Kw.kNone]) <> nil then
  begin
    Grow := Literal(0);
    Shrink := Grow;
    Basis := Word(Kw.kAuto);
  end
  else
  begin
    while OnePart do ;
    if (Grow = nil) and (Basis = nil) then Exit(False);
    if Grow = nil then Grow := Literal(1);
    if Shrink = nil then Shrink := Literal(1);
    if Basis = nil then Basis := Literal(0, TUnitType.kPercentage);
  end;
  Add(P.kFlexGrow, Grow);
  Add(P.kFlexShrink, Shrink);
  Add(P.kFlexBasis, Basis);
  Result := True;
end;

{ the end of a line that has a name is where that name ends }
function EndOfLine(Start: TCSSValue): TCSSValue;
begin
  if Start is TCSSCustomIdentValue then Result := Start else Result := Word(Kw.kAuto);
end;

{ grid-row and grid-column: start / end. }
function TReader.GridLines: Boolean;
var Start, Finish: TCSSValue;
begin
  Start := ConsumeGridLine(FStream^, FContext);
  if Start = nil then Exit(False);
  if Slash then
  begin
    Finish := ConsumeGridLine(FStream^, FContext);
    if Finish = nil then Exit(False);
  end
  else Finish := EndOfLine(Start);
  Add(Part(0), Start);
  Add(Part(1), Finish);
  Result := True;
end;

{ grid-area: row start / column start / row end / column end. }
function TReader.GridArea: Boolean;
const
  Lines: array[0..3] of TCSSPropertyID = (P.kGridRowStart, P.kGridColumnStart, P.kGridRowEnd, P.kGridColumnEnd);
var Values: array[0..3] of TCSSValue; I: LongInt;
begin
  FillChar(Values, SizeOf(Values), 0);
  for I := 0 to 3 do
  begin
    if (I > 0) and not Slash then Break;
    Values[I] := ConsumeGridLine(FStream^, FContext);
    if Values[I] = nil then Exit(False);
  end;
  if Values[1] = nil then Values[1] := EndOfLine(Values[0]);
  if Values[2] = nil then Values[2] := EndOfLine(Values[0]);
  if Values[3] = nil then Values[3] := EndOfLine(Values[1]);
  for I := 0 to 3 do Add(Lines[I], Values[I]);
  Result := True;
end;

{ Three ways to write it: rows / columns, a picture of the areas made of strings, or none. They are tried one after the
  other, each from the same place in the text. }
function TReader.GridTemplateParts(out Rows, Columns, Areas: TCSSValue): Boolean;
var State: TCSSParserTokenStream.TState;

  { [name] "a b" 10px [name] / columns }
  function WithAreas: Boolean;
  var RowList, Names: TCSSValueList; Size: TCSSValue; Named: TNamedGridAreas; RowCount, ColumnCount: LongInt;
    HadNames: Boolean;
  begin
    Result := False;
    RowList := TCSSValueList.CreateSpaceSeparated;
    Names := nil;
    Named := nil;
    RowCount := 0;
    ColumnCount := 0;
    repeat
      { Names at the end of one row and at the beginning of the next are names of the same line. }
      HadNames := Names <> nil;
      Names := ConsumeGridLineNames(FStream^, FContext, False, Names);
      if (Names <> nil) and not HadNames then RowList.Append(Names);
      if FStream.Peek.GetType <> kStringToken then Exit;
      if not ParseGridTemplateAreasRow(FStream.ConsumeIncludingWhitespace.Value.ToString, Named, RowCount,
        ColumnCount) then
        Exit;
      Inc(RowCount);
      Size := ConsumeGridTrackSize(FStream^, FContext);
      if Size = nil then Size := Word(Kw.kAuto);
      RowList.Append(Size);
      Names := ConsumeGridLineNames(FStream^, FContext, False);
      if Names <> nil then RowList.Append(Names);
    until AtEndOrImportant or AtDelimiter(FStream.Peek^, '/');
    if Slash then
    begin
      Columns := ConsumeGridTrackList(FStream^, FContext, TTrackListType.kGridTemplateNoRepeat);
      if (Columns = nil) or not AtEndOrImportant then Exit;
    end
    else Columns := Word(Kw.kNone);
    Rows := RowList;
    Areas := TCSSGridTemplateAreasValue.Create(Named, RowCount, ColumnCount);
    Result := True;
  end;

begin
  Result := True;
  FStream.EnsureLookAhead;
  State := FStream.Save;
  Areas := Word(Kw.kNone);
  Rows := ConsumeGridTemplatesRowsOrColumns(FStream^, FContext);
  if (Rows <> nil) and Slash then
  begin
    Columns := ConsumeGridTemplatesRowsOrColumns(FStream^, FContext);
    if Columns <> nil then Exit;
  end;
  FStream.Restore(State);
  if WithAreas then Exit;
  FStream.Restore(State);
  Rows := ConsumeIdent(FStream^, [Kw.kNone]);
  Columns := Rows;
  Areas := Rows;
  Result := Rows <> nil;
end;

{ grid-template sets three longhands. }
function TReader.GridTemplate: Boolean;
var Rows, Columns, Areas: TCSSValue;
begin
  Result := GridTemplateParts(Rows, Columns, Areas);
  if not Result then Exit;
  Add(P.kGridTemplateRows, Rows);
  Add(P.kGridTemplateColumns, Columns);
  Add(P.kGridTemplateAreas, Areas);
end;

{ grid is either what grid-template takes, or the word auto-flow in the place of the rows or of the columns, which then
  come by themselves. }
function TReader.Grid: Boolean;
var State: TCSSParserTokenStream.TState; Rows, Columns, Areas, AutoRows, AutoColumns, Flow: TCSSValue; IsTemplate:
  Boolean;

  { "auto-flow dense" in one order or the other }
  function AutoFlow(Direction: TCSSValueID): Boolean;
  var Dense, DirectionWord: TCSSValue;
  begin
    Dense := ConsumeIdent(FStream^, [Kw.kDense]);
    if ConsumeIdent(FStream^, [Kw.kAutoFlow]) = nil then Exit(False);
    if Dense = nil then Dense := ConsumeIdent(FStream^, [Kw.kDense]);
    DirectionWord := nil;
    if (Direction = Kw.kColumn) or (Dense = nil) then DirectionWord := Word(Direction);
    Flow := TCSSValueList.SpaceSeparatedOf([DirectionWord, Dense]);
    Result := True;
  end;

begin
  FStream.EnsureLookAhead;
  State := FStream.Save;
  Flow := InitialValueOf(P.kGridAutoFlow);
  AutoRows := InitialValueOf(P.kGridAutoRows);
  AutoColumns := InitialValueOf(P.kGridAutoColumns);
  IsTemplate := GridTemplateParts(Rows, Columns, Areas) and AtEndOrImportant;
  if not IsTemplate then
  begin
    FStream.Restore(State);
    Areas := Word(Kw.kNone);
    if PeekedIdentMatches(FStream^, [Kw.kDense, Kw.kAutoFlow]) then
    begin
      if not AutoFlow(Kw.kRow) then Exit(False);
      if not Slash then
      begin
        AutoRows := ConsumeGridTrackList(FStream^, FContext, TTrackListType.kGridAuto);
        if (AutoRows = nil) or not Slash then Exit(False);
      end;
      Rows := Word(Kw.kNone);
      Columns := ConsumeGridTemplatesRowsOrColumns(FStream^, FContext);
      if Columns = nil then Exit(False);
    end
    else
    begin
      Rows := ConsumeGridTemplatesRowsOrColumns(FStream^, FContext);
      if (Rows = nil) or not Slash or not AutoFlow(Kw.kColumn) then Exit(False);
      AutoColumns := ConsumeGridTrackList(FStream^, FContext, TTrackListType.kGridAuto);
      if AutoColumns = nil then AutoColumns := InitialValueOf(P.kGridAutoColumns);
      Columns := Word(Kw.kNone);
    end;
  end;
  Add(P.kGridTemplateRows, Rows);
  Add(P.kGridTemplateColumns, Columns);
  Add(P.kGridTemplateAreas, Areas);
  Add(P.kGridAutoFlow, Flow, True);
  Add(P.kGridAutoColumns, AutoColumns, True);
  Add(P.kGridAutoRows, AutoRows, True);
  Result := True;
end;

{ --- fonts and text }

{ font: style, variant, weight and width in any order, then size/line-height, then the family. menu and its like are
  fonts of the system, whose parts are not known here. }
function TReader.Font: Boolean;
const
  { what font puts back, without a way to say it }
  PutBack: array[0..11] of TCSSPropertyID = (P.kFontVariantLigatures, P.kFontVariantNumeric, P.kFontVariantEastAsian,
    P.kFontVariantAlternates, P.kFontSizeAdjust, P.kFontLanguageOverride, P.kFontKerning, P.kFontOpticalSizing,
    P.kFontFeatureSettings, P.kFontVariationSettings, P.kFontVariantPosition, P.kFontVariantEmoji);
var Style, Caps, Weight, Stretch, Size, LineHeight, Family: TCSSValue; I: LongInt;
begin
  Result := False;
  if IsValidSystemFont(FStream.Peek.Id) then
  begin
    FProperties.AddExpanded(P.kFont, TCSSPendingSystemFontValue.Create(FStream.ConsumeIncludingWhitespace.Id));
    Exit(True);
  end;
  Style := nil;
  Caps := nil;
  Weight := nil;
  Stretch := nil;
  { normal may stand for any of the four, so it is just passed over. }
  for I := 1 to 4 do
  begin
    if FStream.AtEnd then Break;
    if ConsumeIdent(FStream^, [Kw.kNormal]) <> nil then Continue;
    if (Style = nil) and PeekedIdentMatches(FStream^, [Kw.kItalic, Kw.kOblique]) then
    begin
      Style := ConsumeFontStyle(FStream^, FContext);
      if Style = nil then Exit;
      Continue;
    end;
    if Caps = nil then
    begin
      Caps := ConsumeIdent(FStream^, [Kw.kSmallCaps]);
      if Caps <> nil then Continue;
    end;
    if Weight = nil then
    begin
      Weight := ConsumeFontWeight(FStream^, FContext);
      if Weight <> nil then Continue;
    end;
    if Stretch <> nil then Break;
    Stretch := ConsumeFontStretchKeywordOnly(FStream^, FContext);
    if Stretch = nil then Break;
  end;
  Size := ConsumeFontSize(FStream^, FContext, kUnitlessForbidden);
  if Size = nil then Exit;
  LineHeight := nil;
  if Slash then
  begin
    LineHeight := ConsumeLineHeight(FStream^, FContext);
    if LineHeight = nil then Exit;
  end;
  Family := ConsumeFontFamily(FStream^, FContext);
  if Family = nil then Exit;
  AddOr(P.kFontStyle, Style, Kw.kNormal);
  AddOr(P.kFontVariantCaps, Caps, Kw.kNormal);
  for I := 0 to High(PutBack) do
    case PutBack[I] of
      P.kFontSizeAdjust: AddWord(PutBack[I], Kw.kNone);
      P.kFontKerning, P.kFontOpticalSizing: AddWord(PutBack[I], Kw.kAuto);
    else
      AddWord(PutBack[I], Kw.kNormal);
    end;
  AddOr(P.kFontWeight, Weight, Kw.kNormal);
  AddOr(P.kFontStretch, Stretch, Kw.kNormal);
  Add(P.kFontSize, Size);
  AddOr(P.kLineHeight, LineHeight, Kw.kNormal);
  Add(P.kFontFamily, Family);
  Result := True;
end;

{ Which kinds of letters may be made up when a font lacks them. What is not named may not. }
function TReader.FontSynthesis: Boolean;
const
  Words: array[0..2] of TCSSValueID = (Kw.kWeight, Kw.kStyle, Kw.kSmallCaps);
var Found: array[0..2] of Boolean; I: LongInt; HasFound: Boolean;
begin
  FillChar(Found, SizeOf(Found), 0);
  Result := ConsumeIdent(FStream^, [Kw.kNone]) <> nil;
  if not Result then
    repeat
      HasFound := False;
      for I := 0 to 2 do
        if not Found[I] and (ConsumeIdent(FStream^, [Words[I]]) <> nil) then
        begin
          Found[I] := True;
          HasFound := True;
          Result := True;
        end;
    until not HasFound;
  if Result then
    for I := 0 to 2 do
      if Found[I] then AddWord(Part(I), Kw.kAuto) else AddWord(Part(I), Kw.kNone);
end;

{ all of its words may come in any order }
function TReader.FontVariant: Boolean;
var Ligatures, Numeric, EastAsian, Caps, Position, Emoji: TFontVariantWords; Alternates: TFontVariantAlternates;

  { Reads one more word, whichever kind it is. }
  function One: Boolean;
  begin
    Result := Ligatures.ConsumeOne(FStream^) or Numeric.ConsumeOne(FStream^) or EastAsian.ConsumeOne(FStream^) or
      Alternates.ConsumeOne(FStream^, FContext) or Caps.ConsumeOne(FStream^) or Position.ConsumeOne(FStream^) or
      Emoji.ConsumeOne(FStream^);
  end;

  procedure AddWords(ID: TCSSPropertyID; const Words: TFontVariantWords);
  var Value: TCSSValue;
  begin
    Value := Words.Value;
    AddOr(ID, Value, Kw.kNormal);
  end;

  { one word, not a list }
  procedure AddOne(ID: TCSSPropertyID; const Words: TFontVariantWords);
  begin
    if Words.Value = nil then AddWord(ID, Kw.kNormal) else Add(ID, Words.Value[0]);
  end;

begin
  if PeekedIdentMatches(FStream^, [Kw.kNormal, Kw.kNone]) then
  begin
    Add(P.kFontVariantLigatures, ConsumeIdent(FStream^));
    AddWord(P.kFontVariantCaps, Kw.kNormal);
    AddWord(P.kFontVariantNumeric, Kw.kNormal);
    AddWord(P.kFontVariantEastAsian, Kw.kNormal);
    AddWord(P.kFontVariantAlternates, Kw.kNormal);
    AddWord(P.kFontVariantPosition, Kw.kNormal);
    AddWord(P.kFontVariantEmoji, Kw.kNormal);
    Exit(True);
  end;
  Ligatures.Init(FontVariantLigatureWords, True);
  Numeric.Init(FontVariantNumericWords, True);
  EastAsian.Init(FontVariantEastAsianWords, False);
  Caps.Init([[Kw.kSmallCaps, Kw.kAllSmallCaps, Kw.kPetiteCaps, Kw.kAllPetiteCaps, Kw.kUnicase, Kw.kTitlingCaps]],
    False);
  Position.Init([[Kw.kSub, Kw.kSuper]], False);
  Emoji.Init([[Kw.kText, Kw.kEmoji, Kw.kUnicode]], False);
  Alternates.Init;
  if not One then Exit(False);
  while not FStream.AtEnd and One do ;
  AddWords(P.kFontVariantLigatures, Ligatures);
  AddWords(P.kFontVariantNumeric, Numeric);
  AddWords(P.kFontVariantEastAsian, EastAsian);
  AddOne(P.kFontVariantCaps, Caps);
  AddOr(P.kFontVariantAlternates, Alternates.Value, Kw.kNormal);
  AddOne(P.kFontVariantPosition, Position);
  AddOne(P.kFontVariantEmoji, Emoji);
  Result := True;
end;

{ What is cut off above and below the text, and at which height of the letters. }
function TReader.TextBox: Boolean;
var Trim, Edge: TCSSValue;
begin
  if ConsumeIdent(FStream^, [Kw.kNormal]) <> nil then
  begin
    AddWord(P.kTextBoxTrim, Kw.kNone);
    AddWord(P.kTextBoxEdge, Kw.kAuto);
    Exit(True);
  end;
  Trim := ParseLonghand(P.kTextBoxTrim);
  Edge := ConsumeTextBoxEdge(FStream^);
  if Trim = nil then Trim := ParseLonghand(P.kTextBoxTrim);
  if (Trim = nil) and (Edge = nil) then Exit(False);
  AddOr(P.kTextBoxTrim, Trim, Kw.kTrimBoth);
  AddOr(P.kTextBoxEdge, Edge, Kw.kAuto);
  Result := True;
end;

{ The old words such as nowrap and pre stand for two newer properties. If there is none, the values of those are read. }
function TReader.WhiteSpace: Boolean;
var State: TCSSParserTokenStream.TState; Known: TCSSIdentifierValue; Wrap: TCSSValueID;
begin
  FStream.EnsureLookAhead;
  State := FStream.Save;
  Known := ConsumeIdent(FStream^, [Kw.kBreakSpaces, Kw.kNormal, Kw.kNowrap, Kw.kPre, Kw.kPreLine, Kw.kPreWrap]);
  if (Known = nil) or not AtEndOrImportant then
  begin
    FStream.Restore(State);
    Exit(AnyOrder);
  end;
  Wrap := Kw.kWrap;
  case Known.ValueID of
    Kw.kNormal: AddWord(P.kWhiteSpaceCollapse, Kw.kCollapse);
    Kw.kNowrap:
    begin
      AddWord(P.kWhiteSpaceCollapse, Kw.kCollapse);
      Wrap := Kw.kNowrap;
    end;
    Kw.kPre:
    begin
      AddWord(P.kWhiteSpaceCollapse, Kw.kPreserve);
      Wrap := Kw.kNowrap;
    end;
    Kw.kPreLine: AddWord(P.kWhiteSpaceCollapse, Kw.kPreserveBreaks);
    Kw.kPreWrap: AddWord(P.kWhiteSpaceCollapse, Kw.kPreserve);
    else AddWord(P.kWhiteSpaceCollapse, Kw.kBreakSpaces);
  end;
  AddWord(P.kTextWrapMode, Wrap);
  Result := True;
end;

{ The word none may mean the picture or the sign, which is known only at the end. }
function TReader.ListStyle: Boolean;
var None, Position, Image, Kind: TCSSValue;

  { Reads one part if it has not been there. }
  function Value(var Slot: TCSSValue; ID: TCSSPropertyID): Boolean;
  begin
    if Slot <> nil then Exit(False);
    Slot := ParseLonghand(ID);
    Result := Slot <> nil;
  end;

  procedure AddValue(ID: TCSSPropertyID; Value: TCSSValue);
  begin
    if Value = nil then Value := Initial;
    Add(ID, Value);
  end;

begin
  None := nil;
  Position := nil;
  Image := nil;
  Kind := nil;
  Result := False;
  repeat
    if None = nil then
    begin
      None := ConsumeIdent(FStream^, [Kw.kNone]);
      Result := Result or (None <> nil);
      if None <> nil then Continue;
    end;
    if not (Value(Position, P.kListStylePosition) or Value(Image, P.kListStyleImage) or Value(Kind,
      P.kListStyleType)) then
      Break;
    Result := True;
  until FStream.AtEnd;
  if not Result then Exit;
  { no picture or no sign? What there is not already }
  if None <> nil then
    if Kind = nil then Kind := None
    else if Image = nil then Image := None
    else Exit(False);
  AddValue(P.kListStylePosition, Position);
  AddValue(P.kListStyleImage, Image);
  AddValue(P.kListStyleType, Kind);
end;

{ --- alignment }

{ align-content and then justify-content. If there is one value, it is read twice from the same place. }
function TReader.PlaceContent: Boolean;
var State: TCSSParserTokenStream.TState; IsBaseline: Boolean; Align, Justify: TCSSValue;
begin
  FStream.EnsureLookAhead;
  State := FStream.Save;
  IsBaseline := PeekedIdentMatches(FStream^, [Kw.kFirst, Kw.kLast, Kw.kBaseline]);
  Align := ParseLonghand(P.kAlignContent);
  if Align = nil then Exit(False);
  Justify := ParseLonghand(P.kJustifyContent);
  if Justify = nil then
    { A base line makes no sense along a line, so start is taken. }
    if IsBaseline then Justify := TCSSContentDistributionValue.Create(Kw.kInvalid, Kw.kStart, Kw.kInvalid)
    else
    begin
      FStream.Restore(State);
      Justify := ParseLonghand(P.kJustifyContent);
      if Justify = nil then Exit(False);
    end;
  Add(P.kAlignContent, Align);
  Add(P.kJustifyContent, Justify);
  Result := True;
end;

function TReader.Place: Boolean;
var State: TCSSParserTokenStream.TState; Align, Justify: TCSSValue; Finish: LongInt;
begin
  FStream.EnsureLookAhead;
  State := FStream.Save;
  Align := ParseLonghand(Part(0));
  if Align = nil then Exit(False);
  Justify := ParseLonghand(Part(1));
  if Justify = nil then
  begin
    { one for both, if it is good for both to its end }
    FStream.EnsureLookAhead;
    Finish := FStream.Offset;
    FStream.Restore(State);
    Justify := ParseLonghand(Part(1));
    FStream.EnsureLookAhead;
    if (Justify = nil) or (FStream.Offset <> Finish) then Exit(False);
  end;
  Add(Part(0), Align);
  Add(Part(1), Justify);
  Result := True;
end;

{ --- lines in gaps }

type
  TRuleParts = array[0..2] of TCSSValue;

{ Width, style and colour of the line between two columns, in any order. }
function ConsumeRuleParts(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; out Parts: TRuleParts):
  Boolean;
const Usual: array[0..2] of TCSSValueID = (Kw.kMedium, Kw.kNone, Kw.kCurrentcolor);
var I: LongInt; Value: TCSSValue; Found: Boolean;
begin
  FillChar(Parts, SizeOf(Parts), 0);
  Result := False;
  while not Stream.AtEnd and (Stream.Peek.GetType <> kCommaToken) do
  begin
    Found := False;
    for I := 0 to 2 do
    begin
      case I of
        0: Value := ConsumeRuleWidth(Stream, Context);
        1: Value := ConsumeRuleStyle(Stream, Context);
        else Value := ConsumeRuleColor(Stream, Context);
      end;
      if Value = nil then Continue;
      if Parts[I] <> nil then Exit(False);
      Parts[I] := Value;
      Found := True;
    end;
    if not Found then Break;
    Result := True;
  end;
  for I := 0 to 2 do
    if Parts[I] = nil then Parts[I] := Word(Usual[I]);
end;

type
  TRuleLists = array[0..2] of TCSSValueList;

{ Three empty lists: widths, styles and colours. }
procedure InitRuleLists(out Lists: TRuleLists);
var I: LongInt;
begin
  for I := 0 to 2 do Lists[I] := TCSSValueList.CreateCommaSeparated;
end;

{ repeat(3, 1px solid, 2px dashed), or with auto as often as there is room. auto may be used only once. }
function ConsumeRepeatedRules(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; var SeenAuto: Boolean;
  out Parts: TRuleParts): Boolean;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Repetitions: TCSSPrimitiveValue; Lists: TRuleLists; One:
  TRuleParts; I: LongInt;
begin
  Result := False;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Repetitions := nil;
  if ConsumeIdent(Stream, [Kw.kAuto]) <> nil then
  begin
    if SeenAuto then Exit;
    SeenAuto := True;
  end
  else
  begin
    Repetitions := ConsumeIntegerOrNumberCalc(Stream, Context, TCSSValueRange.kPositiveInteger);
    if Repetitions = nil then Exit;
  end;
  if not ConsumeCommaIncludingWhitespace(Stream) then Exit;
  InitRuleLists(Lists);
  repeat
    if Stream.AtEnd then Break;
    if not ConsumeRuleParts(Stream, Context, One) then Exit;
    for I := 0 to 2 do Lists[I].Append(One[I]);
  until not ConsumeCommaIncludingWhitespace(Stream);
  if (Lists[0].Count = 0) or not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  for I := 0 to 2 do Parts[I] := TCSSRepeatValue.Create(Repetitions, Lists[I]);
  Result := True;
end;

{ Directions: column-rule, row-rule or both }
function TReader.Rules(const Directions: array of TCSSPropertyID): Boolean;
var Lists: TRuleLists; Parts: TRuleParts; SeenAuto: Boolean; I: LongInt; Direction: TCSSPropertyID;
begin
  InitRuleLists(Lists);
  SeenAuto := False;
  repeat
    if FStream.AtEnd then Break;
    if FStream.Peek.FunctionId = Kw.kRepeat then
    begin
      if not ConsumeRepeatedRules(FStream^, FContext, SeenAuto, Parts) then Exit(False);
    end
    else if not ConsumeRuleParts(FStream^, FContext, Parts) then Exit(False);
    for I := 0 to 2 do Lists[I].Append(Parts[I]);
  until not ConsumeCommaIncludingWhitespace(FStream^);
  Result := Lists[0].Count > 0;
  if not Result then Exit;
  for Direction in Directions do
    for I := 0 to 2 do FProperties.Add(LonghandOf(Direction, I), Lists[I], Direction);
end;

{ Where the line is broken at crossings, for both directions. }
function TReader.RuleBreak: Boolean;
var Value: TCSSValue;
begin
  Value := ConsumeIdent(FStream^, [Kw.kNone, Kw.kIntersection, Kw.kNormal]);
  Result := Value <> nil;
  if not Result then Exit;
  Add(P.kColumnRuleBreak, Value);
  Add(P.kRowRuleBreak, Value);
end;

{ By how much one end of the line is drawn in. All ends take the same kind of value. }
function TReader.RuleInsetValue: TCSSValue;
begin
  Result := ParseLonghand(P.kColumnRuleInsetCapStart);
end;

{ "cap-start cap-end / junction-start junction-end" }
function TReader.RuleInset: Boolean;
var Values: array[0..3] of TCSSValue; I, Offset: LongInt;

  { Which of the four values does this longhand get? }
  procedure AddTo(ID: TCSSPropertyID);
  begin
    case ID of
      P.kColumnRuleInsetCapStart, P.kRowRuleInsetCapStart: Add(ID, Values[0]);
      P.kColumnRuleInsetCapEnd, P.kRowRuleInsetCapEnd: Add(ID, Values[1]);
      P.kColumnRuleInsetJunctionStart, P.kRowRuleInsetJunctionStart: Add(ID, Values[2]);
      else Add(ID, Values[3]);
    end;
  end;

  { one or two }
  function Pair: Boolean;
  begin
    Values[Offset] := RuleInsetValue;
    if Values[Offset] = nil then Exit(False);
    Values[Offset + 1] := RuleInsetValue;
    if Values[Offset + 1] = nil then Values[Offset + 1] := Values[Offset];
    Result := True;
  end;

begin
  Offset := 0;
  if not Pair then Exit(False);
  Values[2] := Values[0];
  Values[3] := Values[1];
  Offset := 2;
  if Slash and not Pair then Exit(False);
  if not AtEndOrImportant then Exit(False);
  for I := 0 to LonghandCount(FProp) - 1 do AddTo(Part(I));
  Result := True;
end;

{ of the caps or of the junctions only }
function TReader.RuleInsetPair: Boolean;
var Start, Finish: TCSSValue; I: LongInt;
begin
  Start := RuleInsetValue;
  if Start = nil then Exit(False);
  Finish := Start;
  if not AtEndOrImportant then
  begin
    Finish := RuleInsetValue;
    if Finish = nil then Exit(False);
  end;
  for I := 0 to LonghandCount(FProp) - 1 do
    case Part(I) of
      P.kColumnRuleInsetCapStart, P.kRowRuleInsetCapStart, P.kColumnRuleInsetJunctionStart,
      P.kRowRuleInsetJunctionStart: Add(Part(I), Start);
      else Add(Part(I), Finish);
    end;
  Result := True;
end;

{ --- all }

{ Which way of reading belongs to which shorthand. }
function TReader.Read: Boolean;
begin
  case FProp of
    P.kBorderBlockColor, P.kBorderBlockStyle, P.kBorderBlockWidth, P.kBorderInlineColor, P.kBorderInlineStyle,
    P.kBorderInlineWidth, P.kContainIntrinsicSize, P.kCornerTopShape, P.kCornerRightShape, P.kCornerLeftShape,
    P.kCornerBottomShape, P.kCornerBlockStartShape, P.kCornerBlockEndShape, P.kCornerInlineStartShape,
    P.kCornerInlineEndShape, P.kInsetBlock, P.kInsetInline, P.kInterestDelay, P.kMarginBlock, P.kMarginInline,
    P.kOverflow, P.kOverscrollBehavior, P.kPaddingBlock, P.kPaddingInline, P.kScrollMarginBlock,
    P.kScrollMarginInline, P.kScrollPaddingBlock, P.kScrollPaddingInline, P.kGap: Result := TwoSides;
    P.kBorderBlockEnd, P.kBorderBlockStart, P.kBorderInlineEnd, P.kBorderInlineStart, P.kOutline,
    P.kTextDecoration, P.kTextWrap, P.kTextEmphasis, P.kWebkitTextStroke: Result := AnyOrder;
    P.kBorderBottom, P.kBorderLeft, P.kBorderRight, P.kBorderTop, P.kFlexFlow: Result := AnyOrder(True);
    P.kBorderColor, P.kBorderStyle, P.kBorderWidth, P.kCornerShape, P.kInset, P.kMargin, P.kPadding,
    P.kScrollMargin, P.kScrollPadding: Result := FourSides;
    P.kAnimation: Result := Animation([P.kAnimationDuration, P.kAnimationTimingFunction, P.kAnimationDelay,
    P.kAnimationIterationCount, P.kAnimationDirection, P.kAnimationFillMode, P.kAnimationPlayState,
    P.kAnimationName, P.kAnimationTimeline, P.kAnimationRangeStart, P.kAnimationRangeEnd]);
    P.kTransition: Result := Animation([P.kTransitionBehavior, P.kTransitionDuration, P.kTransitionTimingFunction,
    P.kTransitionDelay, P.kTransitionProperty]);
    P.kBackground, P.kMask: Result := BackgroundOrMask;
    P.kBackgroundPosition, P.kMaskPosition: Result := BackgroundOrMaskPosition;
    P.kBorder: Result := Border(P.kBorderWidth, P.kBorderStyle, P.kBorderColor);
    P.kBorderBlock: Result := Border(P.kBorderBlockWidth, P.kBorderBlockStyle, P.kBorderBlockColor);
    P.kBorderInline: Result := Border(P.kBorderInlineWidth, P.kBorderInlineStyle, P.kBorderInlineColor);
    P.kBorderImage: Result := BorderImage(False);
    P.kWebkitMaskBoxImage: Result := BorderImage(True);
    P.kBorderRadius: Result := BorderRadius;
    P.kBorderSpacing: Result := BorderSpacing;
    P.kPageBreakAfter: Result := PageBreak(P.kBreakAfter, Kw.kPage, True);
    P.kPageBreakBefore: Result := PageBreak(P.kBreakBefore, Kw.kPage, True);
    P.kPageBreakInside, P.kWebkitColumnBreakInside: Result := PageBreak(P.kBreakInside, Kw.kInvalid, False);
    P.kWebkitColumnBreakAfter: Result := PageBreak(P.kBreakAfter, Kw.kColumn, False);
    P.kWebkitColumnBreakBefore: Result := PageBreak(P.kBreakBefore, Kw.kColumn, False);
    P.kColumns: Result := Columns;
    P.kContainer: Result := Container;
    P.kFlex: Result := Flex;
    P.kFont: Result := Font;
    P.kFontSynthesis: Result := FontSynthesis;
    P.kFontVariant: Result := FontVariant;
    P.kGridArea: Result := GridArea;
    P.kGridTemplate: Result := GridTemplate;
    P.kGrid: Result := Grid;
    P.kListStyle: Result := ListStyle;
    P.kPlaceContent: Result := PlaceContent;
    P.kRuleBreak: Result := RuleBreak;
    P.kTextBox: Result := TextBox;
    P.kWhiteSpace: Result := WhiteSpace;
    P.kGridColumn, P.kGridRow: Result := GridLines;
    P.kPlaceItems, P.kPlaceSelf: Result := Place;
    P.kScrollTimeline, P.kViewTimeline: Result := Timeline;
    P.kMarker, P.kRuleColor, P.kRuleWidth, P.kRuleStyle, P.kRuleVisibilityItems, P.kColumnRuleInsetEnd,
    P.kColumnRuleInsetStart, P.kRowRuleInsetEnd, P.kRowRuleInsetStart, P.kRuleInsetEnd, P.kRuleInsetStart: Result
    := SameForAll;
    P.kColumnRule: Result := Rules([P.kColumnRule]);
    P.kRowRule: Result := Rules([P.kRowRule]);
    P.kRule: Result := Rules([P.kColumnRule, P.kRowRule]);
    P.kColumnRuleInset, P.kRowRuleInset, P.kRuleInset: Result := RuleInset;
    P.kColumnRuleInsetCap, P.kRowRuleInsetCap, P.kColumnRuleInsetJunction, P.kRowRuleInsetJunction,
    P.kRuleInsetCap, P.kRuleInsetJunction: Result := RuleInsetPair;
    else Result := False;
  end;
end;

{ The way in: reads the value of the shorthand Prop and adds all its longhands to Properties. False if the value is not
  good. Then what was added must not be used. }
function ParseShorthand(Prop: TCSSPropertyID; var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  UseAlias: Boolean; var Properties: TCSSPropertyValues): Boolean;
var Reader: TReader;
begin
  Reader.FProp := Prop;
  Reader.FUseAlias := UseAlias;
  Reader.FStream := @Stream;
  Reader.FContext := Context;
  Reader.FProperties := @Properties;
  Result := Reader.Read;
end;

end.
