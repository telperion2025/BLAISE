{ blink.css_parsing_utils_effects - reads the values of properties for borders,
  backgrounds, masks, shadows, filters, transforms and animations. After
  Chromium 150's
  third_party/blink/renderer/core/css/properties/css_parsing_utils.h and .cc.
  Copyright 2016-2024 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Where a property is read otherwise under an old name, such as -webkit-
    mask-clip, the function has a parameter UseAlias.
  - path(), shape() and ray() are not read yet, nor the functions of
    animation-timeline. }
unit blink.css_parsing_utils_effects;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_tokenizer, blink.css_parser_context, blink.css_value,
  blink.css_primitive_value,
  blink.css_parsing_utils;

{ --- borders }
function ConsumeBorderRadiusCorner(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeCornerShape(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeBorderImageRepeat(var Stream: TCSSParserTokenStream): TCSSValue;
{ DefaultFill: as if there was the word fill }
function ConsumeBorderImageSlice(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; DefaultFill:
  Boolean): TCSSValue;
function ConsumeBorderImageWidth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeBorderImageOutset(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

type TBorderImageParts = record
  { nil for what is not there }
  Source, Slice, Width, Outset, Repeat_: TCSSValue;
end;

function ConsumeBorderImageComponents(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; DefaultFill:
  Boolean; out Parts: TBorderImageParts): Boolean;
function ConsumeWebkitBorderImage(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeReflect(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeRuleColor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeRuleStyle(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeRuleWidth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ column-rule-width and its kind: values of which some may be within repeat() }
function ConsumeRuleColors(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeRuleStyles(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeRuleWidths(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

{ --- backgrounds and masks. These are for one layer each }
function ConsumeBackgroundAttachment(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeBackgroundBlendMode(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeBackgroundBox(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ "border" and its kind too }
function ConsumePrefixedBackgroundBox(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumePrefixedBackgroundBoxOrText(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeBackgroundClip(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ under its old name it knows no border-area }
function ConsumePrefixedBackgroundClip(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeBackgroundSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ one length is for both directions }
function ConsumeWebkitBackgroundSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeRepeatStyle(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeCoordBox(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeCoordBoxOrNoClip(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeMaskComposite(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumePrefixedMaskComposite(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeMaskMode(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

{ --- shapes }
function ConsumeClip(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeClipPath(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeShapeOutside(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeBorderShape(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

{ --- shadows, filters and transforms }
function ConsumeBoxShadow(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeTextShadow(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeFilterFunctionList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ one of its functions }
function ConsumeTransform(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; UseAlias: Boolean):
  TCSSValue;
function ConsumeTransformList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; UseAlias: Boolean):
  TCSSValue;
function ConsumePerspective(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; UseAlias: Boolean):
  TCSSValue;
function ConsumeTransformOrigin(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeTranslate(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeRotate(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeScale(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeOffsetRotate(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

{ --- colours and pictures }
function ConsumeSVGPaint(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeDynamicRangeLimit(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeCursor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;

{ --- animations. These are for one of them each }
function ConsumeAnimationTimingFunction(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeAnimationIterationCount(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeAnimationName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeAnimationDuration(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeAnimationDelay(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeTransitionDuration(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeTransitionProperty(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ of view-timeline }
function ConsumeTimelineInset(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ none must be alone }
function IsValidPropertyList(List: TCSSValueList): Boolean;

implementation

uses Math, blink.string_view, blink.atomic_string, blink.math_functions, blink.css_unit_type, blink.css_parser_mode,
  blink.css_property_names,
  blink.css_values, blink.css_image_values, blink.css_parsing_utils_images, blink.css_parser_fast_paths;

type
  Kw = TCSSValueID;

const
  kAll = TCSSValueRange.kAll;
  kNonNegative = TCSSValueRange.kNonNegative;

{ A number that did not stand in the text. }
function Literal(Number: Double; UnitType: TUnitType = TUnitType.kNumber): TCSSNumericLiteralValue;
begin
  Result := TCSSNumericLiteralValue.Create(Number, UnitType);
end;

{ Is it this number? A calc() never is. }
function IsLiteral(Value: TCSSValue; Number: Double): Boolean;
begin
  Result := (Value is TCSSNumericLiteralValue) and (TCSSNumericLiteralValue(Value).DoubleValue = Number);
end;

{ Is it 0, whatever the unit? }
function IsKnownZero(Value: TCSSPrimitiveValue): Boolean;
var Number: Double;
begin
  Result := (Value <> nil) and Value.GetValueIfKnown(Number) and (Number = 0);
end;

{ Two values that are both written, even if they are the same. }
function KeepingPair(First, Second: TCSSValue): TCSSValue;
begin
  Result := TCSSValuePair.Create(First, Second, TIdenticalValuesPolicy.kKeepIdenticalValues);
end;

{ Two values of which the second is not written if it is the same. }
function DroppingPair(First, Second: TCSSValue): TCSSValue;
begin
  Result := TCSSValuePair.Create(First, Second, TIdenticalValuesPolicy.kDropIdenticalValues);
end;

{ --- borders }

{ One corner: the horizontal and the vertical radius. }
function ConsumeBorderRadiusCorner(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Second: TCSSValue;
begin
  Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
  if Result = nil then Exit;
  Second := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
  if Second = nil then Second := Result;
  Result := DroppingPair(Result, Second);
end;

{ How a corner with a radius looks. All the words are cases of superellipse(), and the infinite ones have straight
  edges. }
function ConsumeCornerShape(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Param: TCSSPrimitiveValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kBevel, Kw.kNotch, Kw.kRound, Kw.kScoop, Kw.kSquircle, Kw.kSquare]);
  if (Result <> nil) or (Stream.Peek.FunctionId <> Kw.kSuperellipse) then Exit;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  if ConsumeIdent(Stream, [Kw.kMinusInfinity]) <> nil then Param := Literal(NegInfinity)
  else if ConsumeIdent(Stream, [Kw.kInfinity]) <> nil then Param := Literal(Infinity)
  else Param := ConsumeNumber(Stream, Context, kAll);
  if (Param = nil) or not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := TCSSSuperellipseValue.Create(Param);
end;

{ What is done along the horizontal and along the vertical edges. }
function ConsumeBorderImageRepeat(var Stream: TCSSParserTokenStream): TCSSValue;
var Second: TCSSValue;

  function Word: TCSSValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kStretch, Kw.kRepeat, Kw.kSpace, Kw.kRound]);
  end;

begin
  Result := Word;
  if Result = nil then Exit;
  Second := Word;
  if Second = nil then Second := Result;
  Result := DroppingPair(Result, Second);
end;

{ up to four of what Consume reads, one for each side }
function ConsumeSides(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Consume: TConsumeFunction):
  TCSSQuadValue;
var Sides: array[0..3] of TCSSValue; I: LongInt;
begin
  FillChar(Sides, SizeOf(Sides), 0);
  for I := 0 to 3 do
  begin
    Sides[I] := Consume(Stream, Context);
    if Sides[I] = nil then Break;
  end;
  if Sides[0] = nil then Exit(nil);
  Complete4Sides(Sides);
  Result := TCSSQuadValue.Create(Sides[0], Sides[1], Sides[2], Sides[3]);
end;

{ In this order nothing can be mistaken, as a percentage is a kind of token of its own. }
function ConsumePercentOrNumber(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumePercent(Stream, Context, kNonNegative);
  if Result = nil then Result := ConsumeNumber(Stream, Context, kNonNegative);
end;

{ Where the picture is cut into nine parts. fill may stand before or after the numbers. }
function ConsumeBorderImageSlice(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; DefaultFill:
  Boolean): TCSSValue;
var Fill: Boolean; Slices: TCSSQuadValue;
begin
  Fill := ConsumeIdent(Stream, [Kw.kFill]) <> nil;
  Slices := ConsumeSides(Stream, Context, @ConsumePercentOrNumber);
  if Slices = nil then Exit(nil);
  if ConsumeIdent(Stream, [Kw.kFill]) <> nil then
  begin
    if Fill then Exit(nil);
    Fill := True;
  end;
  Result := TCSSBorderImageSliceValue.Create(Slices, Fill or DefaultFill);
end;

{ A number counts times the width of the border. }
function ConsumeBorderImageWidthSide(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeNumber(Stream, Context, kNonNegative);
  if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context.WithMode(kHTMLStandardMode), kNonNegative);
  if Result = nil then Result := ConsumeIdent(Stream, [Kw.kAuto]);
end;

function ConsumeBorderImageWidth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeSides(Stream, Context, @ConsumeBorderImageWidthSide);
end;

{ By how much the picture stands out over the border. }
function ConsumeBorderImageOutsetSide(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeNumber(Stream, Context, kNonNegative);
  if Result = nil then Result := ConsumeLength(Stream, Context.WithMode(kHTMLStandardMode), kNonNegative);
end;

function ConsumeBorderImageOutset(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeSides(Stream, Context, @ConsumeBorderImageOutsetSide);
end;

{ All parts of a border image in any order. What was not there stays nil. }
function ConsumeBorderImageComponents(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; DefaultFill:
  Boolean; out Parts: TBorderImageParts): Boolean;
var State: TCSSParserTokenStream.TState;

  { "30 / 10px / 2". False if there is a / with nothing after it }
  function SliceWidthOutset: Boolean;
  begin
    Parts.Slice := ConsumeBorderImageSlice(Stream, Context, DefaultFill);
    if Parts.Slice = nil then Exit(False);
    Result := True;
    if not ConsumeSlashIncludingWhitespace(Stream) then Exit;
    Parts.Width := ConsumeBorderImageWidth(Stream, Context);
    if ConsumeSlashIncludingWhitespace(Stream) then
    begin
      Parts.Outset := ConsumeBorderImageOutset(Stream, Context);
      Result := Parts.Outset <> nil;
    end
    else Result := Parts.Width <> nil;
  end;

begin
  Parts := Default(TBorderImageParts);
  repeat
    if Parts.Source = nil then
    begin
      Parts.Source := ConsumeImageOrNone(Stream, Context);
      if Parts.Source <> nil then Continue;
    end;
    if Parts.Repeat_ = nil then
    begin
      Parts.Repeat_ := ConsumeBorderImageRepeat(Stream);
      if Parts.Repeat_ <> nil then Continue;
    end;
    if Parts.Slice <> nil then Break;
    Stream.EnsureLookAhead;
    State := Stream.Save;
    if not SliceWidthOutset then
    begin
      Stream.Restore(State);
      Break;
    end;
  until Stream.AtEnd;
  Result := (Parts.Source <> nil) or (Parts.Repeat_ <> nil) or (Parts.Slice <> nil);
end;

{ The older property is one value with all parts in it, not a shorthand. }
function ConsumeWebkitBorderImage(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Parts: TBorderImageParts; Sizes: TCSSValueList;

  procedure AddSize(Value: TCSSValue);
  begin
    if Value = nil then Exit;
    if Sizes = nil then Sizes := TCSSValueList.CreateSlashSeparated;
    Sizes.Append(Value);
  end;

begin
  if not ConsumeBorderImageComponents(Stream, Context, True, Parts) then Exit(nil);
  Sizes := nil;
  AddSize(Parts.Slice);
  AddSize(Parts.Width);
  AddSize(Parts.Outset);
  Result := TCSSValueList.SpaceSeparatedOf([Parts.Source, Sizes, Parts.Repeat_]);
end;

{ -webkit-box-reflect: below 10px url(mask.png). }
function ConsumeReflect(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Direction: TCSSIdentifierValue; Offset: TCSSPrimitiveValue; Mask: TCSSValue;
begin
  Direction := ConsumeIdent(Stream, [Kw.kAbove, Kw.kBelow, Kw.kLeft, Kw.kRight]);
  if Direction = nil then Exit(nil);
  Mask := nil;
  Offset := ConsumeLengthOrPercent(Stream, Context, kAll);
  if Offset = nil then Offset := Literal(0, TUnitType.kPixels) else Mask := ConsumeWebkitBorderImage(Stream, Context);
  Result := TCSSReflectValue.Create(Direction, Offset, Mask);
end;

{ repeat(3, red, blue) in the lines between columns. }
function ConsumeRuleRepeat(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Consume: TConsumeFunction):
  TCSSRepeatValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Repetitions: TCSSPrimitiveValue; Values: TCSSValueList;
begin
  Result := nil;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Repetitions := nil;
  if ConsumeIdent(Stream, [Kw.kAuto]) = nil then
  begin
    Repetitions := ConsumeIntegerOrNumberCalc(Stream, Context, TCSSValueRange.kPositiveInteger);
    if Repetitions = nil then Exit;
  end;
  if not ConsumeCommaIncludingWhitespace(Stream) then Exit;
  Values := ConsumeCommaSeparatedList(Consume, Stream, Context);
  if (Values = nil) or not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := TCSSRepeatValue.Create(Repetitions, Values);
end;

{ One value for each gap, with repeat() for several. auto fills up what is left, and so it may be there once only. }
function ConsumeRuleList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Consume: TConsumeFunction):
  TCSSValue;
var Values: TCSSValueList; Value: TCSSValue; SeenAuto: Boolean;
begin
  Result := nil;
  SeenAuto := False;
  Values := TCSSValueList.CreateCommaSeparated;
  repeat
    if Stream.Peek.FunctionId = Kw.kRepeat then
    begin
      Value := ConsumeRuleRepeat(Stream, Context, Consume);
      if Value = nil then Exit;
      if TCSSRepeatValue(Value).Repetitions = nil then
      begin
        if SeenAuto then Exit;
        SeenAuto := True;
      end;
    end
    else Value := Consume(Stream, Context);
    if Value = nil then Break;
    Values.Append(Value);
  until not ConsumeCommaIncludingWhitespace(Stream);
  if Values.Count > 0 then Result := Values;
end;

function ConsumeRuleColor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeColor(Stream, Context);
end;

function ConsumeRuleStyle(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  if IsBorderStyleValue(Stream.Peek.Id) then Result := ConsumeIdent(Stream) else Result := nil;
end;

function ConsumeRuleWidth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeLineWidth(Stream, Context, TUnitlessQuirk.kForbid);
end;

function ConsumeRuleColors(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeRuleList(Stream, Context, @ConsumeRuleColor);
end;

function ConsumeRuleStyles(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeRuleList(Stream, Context, @ConsumeRuleStyle);
end;

function ConsumeRuleWidths(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeRuleList(Stream, Context, @ConsumeRuleWidth);
end;

{ --- backgrounds and masks }

function ConsumeBackgroundAttachment(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kScroll, Kw.kFixed, Kw.kLocal]);
end;

{ The modes from multiply to luminosity follow each other in the list of words, as in the original. }
function ConsumeBackgroundBlendMode(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal, Kw.kOverlay]);
  if Result = nil then Result := ConsumeIdentRange(Stream, Kw.kMultiply, Kw.kLuminosity);
end;

function ConsumeBackgroundBox(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kBorderBox, Kw.kPaddingBox, Kw.kContentBox]);
end;

{ The older words border, padding and content are known here too. }
function ConsumePrefixedBackgroundBox(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdentRange(Stream, Kw.kBorder, Kw.kPaddingBox);
end;

function ConsumePrefixedBackgroundBoxOrText(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumePrefixedBackgroundBox(Stream, Context);
  if Result = nil then Result := ConsumeIdent(Stream, [Kw.kText]);
end;

{ text cuts the background to the form of the letters. }
function ConsumeBackgroundClip(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Words: TCSSValueList;
begin
  Result := ConsumeBackgroundBox(Stream, Context);
  if Result <> nil then Exit;
  Words := ConsumeWordsInAnyOrder(Stream, [[Kw.kBorderArea], [Kw.kText]]);
  if Words = nil then Exit;
  if Words.Count = 1 then Result := Words[0] else Result := DroppingPair(Words[0], Words[1]);
end;

function ConsumePrefixedBackgroundClip(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeBackgroundBox(Stream, Context);
  if Result = nil then Result := ConsumeIdent(Stream, [Kw.kText]);
end;

{ OneIsForBoth: in the older property a single value counts for both directions, and in the newer one the other
  direction is auto. }
function BackgroundSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; OneIsForBoth: Boolean):
  TCSSValue;
var Vertical: TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kContain, Kw.kCover]);
  if Result <> nil then Exit;
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
  if Result = nil then Exit;
  Vertical := nil;
  if Stream.AtEnd then
  begin
    if OneIsForBoth then Vertical := Result;
  end
  else if ConsumeIdent(Stream, [Kw.kAuto]) = nil then Vertical := ConsumeLengthOrPercent(Stream, Context,
    kNonNegative);
  if Vertical <> nil then Result := KeepingPair(Result, Vertical);
end;

function ConsumeBackgroundSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := BackgroundSize(Stream, Context, False);
end;

function ConsumeWebkitBackgroundSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := BackgroundSize(Stream, Context, True);
end;

{ repeat-x is short for repeat no-repeat. }
function ConsumeRepeatStyle(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var First, Second: TCSSIdentifierValue;

  function Word: TCSSIdentifierValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kRepeat, Kw.kNoRepeat, Kw.kRound, Kw.kSpace]);
  end;

begin
  First := ConsumeIdent(Stream, [Kw.kRepeatX, Kw.kRepeatY]);
  Second := nil;
  if First = nil then
  begin
    First := Word;
    if First = nil then Exit(nil);
    Second := Word;
  end;
  if Second = nil then Result := TCSSRepeatStyleValue.Create(First.ValueID)
  else Result := TCSSRepeatStyleValue.Create(First.ValueID, Second.ValueID);
end;

function ConsumeCoordBox(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kContentBox, Kw.kPaddingBox, Kw.kBorderBox, Kw.kFillBox, Kw.kStrokeBox,
    Kw.kViewBox]);
end;

function ConsumeCoordBoxOrNoClip(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNoClip]);
  if Result = nil then Result := ConsumeCoordBox(Stream, Context);
end;

function ConsumeMaskComposite(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAdd, Kw.kSubtract, Kw.kIntersect, Kw.kExclude]);
end;

function ConsumePrefixedMaskComposite(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdentRange(Stream, Kw.kClear, Kw.kPlusLighter);
end;

function ConsumeMaskMode(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAlpha, Kw.kLuminance, Kw.kMatchSource]);
end;

{ --- shapes }

{ The old clip: rect(), whose commas may be missing. }
function ConsumeClip(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Sides: array[0..3] of TCSSValue; I: LongInt; HasCommas:
  Boolean;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if (Result <> nil) or (Stream.Peek.FunctionId <> Kw.kRect) then Exit;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  HasCommas := False;
  for I := 0 to 3 do
  begin
    { all or none }
    if I = 1 then HasCommas := ConsumeCommaIncludingWhitespace(Stream)
    else if (I > 1) and HasCommas and not ConsumeCommaIncludingWhitespace(Stream) then Exit;
    Sides[I] := ConsumeIdent(Stream, [Kw.kAuto]);
    if Sides[I] = nil then Sides[I] := ConsumeLength(Stream, Context, kAll, TUnitlessQuirk.kAllow);
    if Sides[I] = nil then Exit;
  end;
  if not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := TCSSQuadValue.Create(Sides[0], Sides[1], Sides[2], Sides[3], True);
end;

function ConsumeGeometryBox(var Stream: TCSSParserTokenStream): TCSSIdentifierValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kBorderBox, Kw.kPaddingBox, Kw.kContentBox, Kw.kMarginBox, Kw.kFillBox,
    Kw.kStrokeBox, Kw.kViewBox]);
end;

{ the box is left out if it is Usual and there is a shape }
function ShapeAndBox(Shape: TCSSValue; Box: TCSSIdentifierValue; Usual: TCSSValueID): TCSSValue;
begin
  if (Shape = nil) and (Box = nil) then Exit(nil);
  if (Shape <> nil) and (Box <> nil) and (Box.ValueID = Usual) then Box := nil;
  Result := TCSSValueList.SpaceSeparatedOf([Shape, Box]);
end;

{ A shape, a box that it is measured by, or an address of a <clipPath>. }
function ConsumeClipPath(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Box: TCSSIdentifierValue; Shape: TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result = nil then Result := ConsumeUrl(Stream, Context);
  if Result <> nil then Exit;
  Box := ConsumeGeometryBox(Stream);
  Shape := ConsumeBasicShape(Stream, Context);
  if (Shape <> nil) and (Box = nil) then Box := ConsumeGeometryBox(Stream);
  Result := ShapeAndBox(Shape, Box, Kw.kBorderBox);
end;

{ What text flows around: a shape, a box, or what is not transparent in a picture. }
function ConsumeShapeOutside(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Box: TCSSIdentifierValue; Shape: TCSSValue;

  function ShapeBox: TCSSIdentifierValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kContentBox, Kw.kPaddingBox, Kw.kBorderBox, Kw.kMarginBox]);
  end;

begin
  Result := ConsumeImageOrNone(Stream, Context);
  if Result <> nil then Exit;
  Box := ShapeBox;
  Shape := ConsumeBasicShape(Stream, Context);
  if (Shape <> nil) and (Box = nil) then Box := ShapeBox;
  Result := ShapeAndBox(Shape, Box, Kw.kMarginBox);
end;

{ One shape for the line in its middle, or two for its outer and inner edge. }
function ConsumeBorderShape(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Inner: TCSSValue;

  function ShapeWithBox: TCSSValue;
  var Box: TCSSValue;
  begin
    Result := ConsumeBasicShape(Stream, Context);
    if Result = nil then Exit;
    Box := ConsumeIdent(Stream, [Kw.kHalfBorderBox]);
    if Box = nil then Box := ConsumeGeometryBox(Stream);
    if Box <> nil then Result := KeepingPair(Result, Box);
  end;

begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  Result := ShapeWithBox;
  if Result = nil then Exit;
  Inner := ShapeWithBox;
  if (Inner = nil) or (Result is TCSSValuePair) and TCSSValue.Same(Inner, Result) then Exit;
  Result := TCSSValueList.SpaceSeparatedOf([Result, Inner]);
end;

{ --- shadows, filters and transforms }

{ A shadow of a box or of text. The colour, and for a box the word inset, may stand before or after the lengths. }
function Shadow(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsBox: Boolean): TCSSValue;
var Color: TCSSValue; Inset: TCSSIdentifierValue; X, Y, Blur, Spread: TCSSPrimitiveValue;

  { False if the word is not good here }
  function ColorAndInset: Boolean;
  begin
    if Color = nil then Color := ConsumeColor(Stream, Context);
    if Stream.Peek.Id = Kw.kInset then
    begin
      if not IsBox or (Inset <> nil) then Exit(False);
      Inset := ConsumeIdent(Stream);
      if Color = nil then Color := ConsumeColor(Stream, Context);
    end;
    Result := True;
  end;

begin
  Result := nil;
  Color := nil;
  Inset := nil;
  if not ColorAndInset then Exit;
  X := ConsumeLength(Stream, Context, kAll);
  if X = nil then Exit;
  Y := ConsumeLength(Stream, Context, kAll);
  if Y = nil then Exit;
  Blur := ConsumeLength(Stream, Context, kNonNegative);
  Spread := nil;
  if IsBox and (Blur <> nil) then Spread := ConsumeLength(Stream, Context, kAll);
  if not ColorAndInset then Exit;
  Result := TCSSShadowValue.Create(X, Y, Blur, Spread, Inset, Color);
end;

function ConsumeOneBoxShadow(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := Shadow(Stream, Context, True);
end;

function ConsumeOneTextShadow(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := Shadow(Stream, Context, False);
end;

function ConsumeBoxShadow(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result = nil then Result := ConsumeCommaSeparatedList(@ConsumeOneBoxShadow, Stream, Context);
end;

function ConsumeTextShadow(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result = nil then Result := ConsumeCommaSeparatedList(@ConsumeOneTextShadow, Stream, Context);
end;

{ blur(), brightness() and the others. Without an argument each has its usual strength. }
function ConsumeFilterFunction(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TBlockGuard; ID: TCSSValueID; Value: TCSSValue; Filter: TCSSFunctionValue; Highest:
  Double;
begin
  Result := nil;
  ID := Stream.Peek.FunctionId;
  if (ID < Kw.kInvert) or (ID > Kw.kDropShadow) then Exit;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Value := nil;
  Filter := TCSSFunctionValue.Create(ID);
  if (ID = Kw.kDropShadow) or not Stream.AtEnd then
  begin
    case ID of
      Kw.kDropShadow: Value := Shadow(Stream, Context, False);
      Kw.kHueRotate: Value := ConsumeAngle(Stream, Context, True);
      Kw.kBlur: Value := ConsumeLength(Stream, Context.WithMode(kHTMLStandardMode), kNonNegative);
      else Value := ConsumePercentOrNumber(Stream, Context);
    end;
    if (Value = nil) or not Stream.AtEnd then Exit;
    { More than all of it is not possible with these four. }
    if IdentMatches(ID, [Kw.kGrayscale, Kw.kInvert, Kw.kOpacity, Kw.kSepia]) and (
      Value is TCSSNumericLiteralValue) then
      with TCSSNumericLiteralValue(Value) do
      begin
        if IsPercentage then Highest := 100 else Highest := 1;
        if DoubleValue > Highest then Value := Literal(Highest, UnitType);
      end;
    Filter.Append(Value);
  end;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := Filter;
end;

{ A function, or the address of a <filter>. }
function ConsumeFilter(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var State: TCSSParserTokenStream.TState;
begin
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Result := ConsumeUrl(Stream, Context);
  if Result = nil then Result := ConsumeFilterFunction(Stream, Context);
  if Result = nil then Stream.Restore(State);
end;

function ConsumeFilterFunctionList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result = nil then Result := ConsumeSpaceSeparatedList(@ConsumeFilter, Stream, Context);
end;

{ UseAlias: the property with the prefix takes a number without a unit as pixels. }
function ConsumePerspective(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; UseAlias: Boolean):
  TCSSValue;
var Number: TCSSPrimitiveValue; Known: Double;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result = nil then Result := ConsumeLength(Stream, Context, kNonNegative);
  if (Result <> nil) or not UseAlias then Exit;
  Number := ConsumeNumber(Stream, Context, kNonNegative);
  if (Number <> nil) and Number.GetValueIfKnown(Known) then Result := Literal(Known, TUnitType.kPixels);
end;

{ One function of transform. The table below says how many arguments of which kind each takes, and LastKind is for the
  last one, which sometimes differs. }
function ConsumeTransform(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; UseAlias: Boolean):
  TCSSValue;
type
  TArgument = (kNumber, kNumberOrPercent, kAngle, kLength, kLengthOrPercent, kPerspective);
var
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;
  Transform: TCSSFunctionValue;
  Lowest, Highest, Index: LongInt;
  Kind, LastKind: TArgument;
  Value: TCSSValue;

  procedure Expect(ALowest, AHighest: LongInt; AKind, ALastKind: TArgument);
  begin
    Lowest := ALowest;
    Highest := AHighest;
    Kind := AKind;
    LastKind := ALastKind;
  end;

  function Argument(Kind: TArgument): TCSSValue;
  begin
    case Kind of
      TArgument.kNumber: Result := ConsumeNumber(Stream, Context, kAll);
      TArgument.kNumberOrPercent: Result := ConsumeNumberOrPercent(Stream, Context, kAll);
      TArgument.kAngle: Result := ConsumeAngle(Stream, Context, True);
      TArgument.kLength: Result := ConsumeLength(Stream, Context, kAll);
      TArgument.kLengthOrPercent: Result := ConsumeLengthOrPercent(Stream, Context, kAll);
      else Result := ConsumePerspective(Stream, Context, UseAlias);
    end;
  end;

begin
  Result := nil;
  if Stream.Peek.GetType <> kFunctionToken then Exit;
  Transform := TCSSFunctionValue.Create(Stream.Peek.FunctionId);
  case Transform.FunctionType of
    Kw.kRotate, Kw.kRotateX, Kw.kRotateY, Kw.kRotateZ, Kw.kSkewX, Kw.kSkewY:
      Expect(1, 1, TArgument.kAngle, TArgument.kAngle);
    Kw.kSkew: Expect(1, 2, TArgument.kAngle, TArgument.kAngle);
    Kw.kScaleX, Kw.kScaleY, Kw.kScaleZ: Expect(1, 1, TArgument.kNumberOrPercent, TArgument.kNumberOrPercent);
    Kw.kScale: Expect(1, 2, TArgument.kNumberOrPercent, TArgument.kNumberOrPercent);
    Kw.kScale3d: Expect(3, 3, TArgument.kNumberOrPercent, TArgument.kNumberOrPercent);
    Kw.kTranslateX, Kw.kTranslateY: Expect(1, 1, TArgument.kLengthOrPercent, TArgument.kLengthOrPercent);
    Kw.kTranslate: Expect(1, 2, TArgument.kLengthOrPercent, TArgument.kLengthOrPercent);
    Kw.kTranslateZ: Expect(1, 1, TArgument.kLength, TArgument.kLength);
    Kw.kTranslate3d: Expect(3, 3, TArgument.kLengthOrPercent, TArgument.kLength);
    Kw.kMatrix: Expect(6, 6, TArgument.kNumber, TArgument.kNumber);
    Kw.kMatrix3d: Expect(16, 16, TArgument.kNumber, TArgument.kNumber);
    Kw.kRotate3d: Expect(4, 4, TArgument.kNumber, TArgument.kAngle);
    Kw.kPerspective: Expect(1, 1, TArgument.kPerspective, TArgument.kPerspective);
    else Exit;
  end;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  for Index := 1 to Highest do
  begin
    if (Index > 1) and not ConsumeCommaIncludingWhitespace(Stream) then
    begin
      if Index <= Lowest then Exit;
      Break;
    end;
    if Index = Highest then Value := Argument(LastKind) else Value := Argument(Kind);
    if Value = nil then Exit;
    Transform.Append(Value);
  end;
  if not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := Transform;
end;

{ none, or functions one after the other. }
function ConsumeTransformList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; UseAlias: Boolean):
  TCSSValue;
var List: TCSSValueList; Transform: TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  List := TCSSValueList.CreateSpaceSeparated;
  repeat
    Transform := ConsumeTransform(Stream, Context, UseAlias);
    if Transform = nil then Break;
    List.Append(Transform);
  until Stream.AtEnd;
  if List.Count > 0 then Result := List;
end;

{ Two values in the plane and a length in depth. }
function ConsumeTransformOrigin(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Position: TCSSPosition; Z: TCSSValue;
begin
  if not ConsumeOneOrTwoValuedPosition(Stream, Context, Position) then Exit(nil);
  Z := ConsumeLength(Stream, Context, kAll);
  Result := TCSSValueList.SpaceSeparatedOf([Position.X, Position.Y, Z]);
end;

{ The property translate, which is not the function of that name. }
function ConsumeTranslate(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var X, Y, Z: TCSSPrimitiveValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  X := ConsumeLengthOrPercent(Stream, Context, kAll);
  if X = nil then Exit;
  Z := nil;
  Y := ConsumeLengthOrPercent(Stream, Context, kAll);
  if Y <> nil then
  begin
    Z := ConsumeLength(Stream, Context, kAll);
    { what is 0 at the end is left out }
    if IsKnownZero(Z) then Z := nil;
    if (Z = nil) and IsKnownZero(Y) and not Y.HasPercentage then Y := nil;
  end;
  Result := TCSSValueList.SpaceSeparatedOf([X, Y, Z]);
end;

{ A letter or three numbers, which are a direction in space. }
function ConsumeAxis(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSAxisValue;
var Word: TCSSIdentifierValue; X, Y, Z: TCSSPrimitiveValue;
begin
  Word := ConsumeIdent(Stream, [Kw.kX, Kw.kY, Kw.kZ]);
  if Word <> nil then Exit(TCSSAxisValue.Create(Word.ValueID));
  X := ConsumeNumber(Stream, Context, kAll);
  Y := ConsumeNumber(Stream, Context, kAll);
  Z := ConsumeNumber(Stream, Context, kAll);
  if (X = nil) or (Y = nil) or (Z = nil) then Exit(nil);
  Result := TCSSAxisValue.Create(X, Y, Z);
end;

{ "0 -2 0" is y the other way round. kInvalid if it is nothing like that }
function NegativeAxis(Axis: TCSSAxisValue): TCSSValueID;
const Names: array[0..2] of TCSSValueID = (Kw.kX, Kw.kY, Kw.kZ);
var I: LongInt; Number: Double;
begin
  Result := Kw.kInvalid;
  for I := 0 to 2 do
  begin
    if not (Axis[I] is TCSSNumericLiteralValue) then Exit(Kw.kInvalid);
    Number := TCSSNumericLiteralValue(Axis[I]).DoubleValue;
    if Number = 0 then Continue;
    if (Number > 0) or (Result <> Kw.kInvalid) then Exit(Kw.kInvalid);
    Result := Names[I];
  end;
end;

{ rotate: an angle, with an axis before or after it. }
function ConsumeRotate(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Angle: TCSSPrimitiveValue; Axis: TCSSAxisValue; Negative: TCSSValueID;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  Angle := ConsumeAngle(Stream, Context);
  Axis := ConsumeAxis(Stream, Context);
  if (Angle = nil) and (Axis <> nil) then Angle := ConsumeAngle(Stream, Context);
  if Angle = nil then Exit;
  if Axis <> nil then
  begin
    Negative := NegativeAxis(Axis);
    if Negative <> Kw.kInvalid then
    begin
      Axis := TCSSAxisValue.Create(Negative);
      if Angle is TCSSNumericLiteralValue then
        Angle := Literal(-TCSSNumericLiteralValue(Angle).DoubleValue, TCSSNumericLiteralValue(Angle).UnitType)
      else Angle := Angle.MultipliedBy(-1);
    end;
    { as in the plane }
    if Axis.AxisName = Kw.kZ then Axis := nil;
  end;
  Result := TCSSValueList.SpaceSeparatedOf([Axis, Angle]);
end;

{  }
function ConsumeScale(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var X, Y, Z: TCSSPrimitiveValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  X := ConsumeNumberOrPercent(Stream, Context, kAll);
  if X = nil then Exit;
  Z := nil;
  Y := ConsumeNumberOrPercent(Stream, Context, kAll);
  if Y <> nil then
  begin
    Z := ConsumeNumberOrPercent(Stream, Context, kAll);
    { Not scaled in depth is the same as nothing said about it, and equal values in the plane are written once. }
    if IsLiteral(Z, 1) then Z := nil;
    if (Z = nil) and (X is TCSSNumericLiteralValue) and
      IsLiteral(Y, TCSSNumericLiteralValue(X).DoubleValue) then Y := nil;
  end;
  Result := TCSSValueList.SpaceSeparatedOf([X, Y, Z]);
end;

{ Whether something that moves along a path turns with it, and by how much more. }
function ConsumeOffsetRotate(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Angle, Word: TCSSValue;
begin
  Angle := ConsumeAngle(Stream, Context);
  Word := ConsumeIdent(Stream, [Kw.kAuto, Kw.kReverse]);
  if (Angle = nil) and (Word = nil) then Exit(nil);
  if Angle = nil then Angle := ConsumeAngle(Stream, Context);
  Result := TCSSValueList.SpaceSeparatedOf([Word, Angle]);
end;

{ --- colours and pictures }

{ What a form is filled with: a colour, or a gradient by its address with a colour in case it is not found. }
function ConsumeSVGPaint(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Url, Second: TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone, Kw.kContextFill, Kw.kContextStroke]);
  if Result <> nil then Exit;
  Url := ConsumeUrl(Stream, Context);
  if Url = nil then Exit(ConsumeColor(Stream, Context));
  { for when there is nothing at the address }
  Second := ConsumeIdent(Stream, [Kw.kNone]);
  if Second = nil then Second := ConsumeColor(Stream, Context);
  if Second = nil then Result := Url else Result := TCSSValueList.SpaceSeparatedOf([Url, Second]);
end;

{ How bright pictures with a high range may shine. The function mixes several of these limits. }
function ConsumeDynamicRangeLimit(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TBlockGuard; Mix: TCSSFunctionValue; Limit: TCSSValue; Percentage:
  TCSSPrimitiveValue; AllAreZero: Boolean;
begin
  Result := ConsumeIdent(Stream, [Kw.kStandard, Kw.kNoLimit, Kw.kConstrained]);
  if (Result <> nil) or (Stream.Peek.FunctionId <> Kw.kDynamicRangeLimitMix) then Exit;
  Mix := TCSSFunctionValue.Create(Kw.kDynamicRangeLimitMix);
  AllAreZero := True;
  Guard.Enter(Stream);
  repeat
    Stream.ConsumeWhitespace;
    Limit := ConsumeDynamicRangeLimit(Stream, Context);
    if Limit = nil then Exit;
    Percentage := ConsumePercent(Stream, Context, kNonNegative);
    if Percentage = nil then Exit;
    if (Percentage is TCSSNumericLiteralValue) and (TCSSNumericLiteralValue(Percentage).DoubleValue > 100) then Exit;
    AllAreZero := AllAreZero and IsLiteral(Percentage, 0);
    Mix.Append(TCSSValueList.SpaceSeparatedOf([Limit, Percentage]));
  until not ConsumeCommaIncludingWhitespace(Stream);
  if not Stream.AtEnd or AllAreZero then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := Mix;
end;

{ Pictures, each with the point that clicks, and at the end a word. hand is an old word that quirks mode knows. }
function ConsumeCursor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var List: TCSSValueList; Image: TCSSValue; Word: TCSSIdentifierValue; X, Y: TCSSPrimitiveValue; HotSpotX, HotSpotY:
  Double; ID: TCSSValueID;
begin
  Result := nil;
  List := nil;
  repeat
    Image := ConsumeImage(Stream, Context, [TImageKind.kImageSet]);
    if Image = nil then Break;
    HotSpotX := -1;
    HotSpotY := -1;
    X := ConsumeNumber(Stream, Context, kAll);
    if X <> nil then
    begin
      Y := ConsumeNumber(Stream, Context, kAll);
      if (Y = nil) or not X.GetValueIfKnown(HotSpotX) or not Y.GetValueIfKnown(HotSpotY) then Exit;
    end;
    if List = nil then List := TCSSValueList.CreateCommaSeparated;
    List.Append(TCSSCursorImageValue.Create(Image, X <> nil, ClampToInteger(HotSpotX), ClampToInteger(HotSpotY)));
    if not ConsumeCommaIncludingWhitespace(Stream) then Exit;
  until False;
  { a word is needed after the pictures }
  ID := Stream.Peek.Id;
  if ID = Kw.kHand then
  begin
    if Context.Mode <> kHTMLQuirksMode then Exit;
    Stream.ConsumeIncludingWhitespace;
    Word := TCSSIdentifierValue.CreateNew(Kw.kPointer, True);
  end
  else if (ID >= Kw.kAuto) and (ID <= Kw.kWebkitZoomOut) or (ID = Kw.kCopy) or (ID = Kw.kNone) then
    Word := ConsumeIdent(Stream)
  else Exit;
  if List = nil then Exit(Word);
  List.Append(Word);
  Result := List;
end;

{ --- animations }

{ linear(). Points without a place are spread evenly between those with one }
function ConsumeLinear(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
type
  TPoint = record
    Point: TLinearEasingPoint;
    HasInput: Boolean;
  end;
var
  Guard: TCSSParserTokenStream.TRestoringBlockGuard;
  Points: array of TPoint;
  Finished: array of TLinearEasingPoint;
  Largest, Number: Double;
  Inputs: array[0..1] of Double;
  InputCount, StopCount, I, Next: LongInt;
  HasNumber, IsLast: Boolean;

  { One entry between commas: a number, and up to two percentages before or after it. }
  function OneStop: Boolean;
  var Value: TCSSPrimitiveValue;
  begin
    HasNumber := False;
    InputCount := 0;
    while not Stream.AtEnd and (Stream.Peek.GetType <> kCommaToken) do
    begin
      Value := ConsumeNumber(Stream, Context, kAll);
      if (Value <> nil) and not HasNumber then
      begin
        if not Value.IsNumber or not Value.GetValueIfKnown(Number) then Exit(False);
        HasNumber := True;
        Continue;
      end;
      { a second number is passed over, if a percentage follows }
      if InputCount > 0 then Exit(False);
      while InputCount < 2 do
      begin
        Value := ConsumePercent(Stream, Context, kAll);
        if Value = nil then Break;
        if not Value.IsPercentage or not Value.GetValueIfKnown(Inputs[InputCount]) then Exit(False);
        Inc(InputCount);
      end;
      if InputCount = 0 then Exit(False);
    end;
    Result := HasNumber;
  end;

  { HasInput: is it known where this point is? }
  procedure Add(HasInput: Boolean; Input: Double);
  var New: TPoint;
  begin
    if HasInput then
    begin
      { they never go back }
      Largest := Max(Largest, Input);
      Input := Largest;
    end;
    New.Point.Input := Input;
    New.Point.Output := Number;
    New.HasInput := HasInput;
    Insert(New, Points, Length(Points));
  end;

begin
  Result := nil;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Points := nil;
  Largest := -kMaxDouble;
  StopCount := 0;
  repeat
    if not OneStop then Exit;
    IsLast := Stream.AtEnd;
    for I := 0 to InputCount - 1 do Add(True, Inputs[I]);
    if InputCount = 0 then
    begin
      if StopCount = 0 then Add(True, 0)
      else if IsLast then Add(True, 100)
      else Add(False, 0);
    end;
    Inc(StopCount);
  until not ConsumeCommaIncludingWhitespace(Stream);
  if (StopCount < 2) or not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  { Now the points that have no place get one. The last point always has one, so the search for the next ends. }
  SetLength(Finished, Length(Points));
  Finished[0] := Points[0].Point;
  Next := 0;
  for I := 1 to High(Points) do
  begin
    Finished[I] := Points[I].Point;
    if Points[I].HasInput then Continue;
    if I > Next then
    begin
      Next := I + 1;
      while not Points[Next].HasInput do Inc(Next);
    end;
    Finished[I].Input := Finished[I - 1].Input + (Points[Next].Point.Input - Finished[I - 1].Input) / (Next - (
      I - 1));
  end;
  Result := TCSSLinearTimingFunctionValue.Create(Finished);
end;

{ steps(4, jump-end). }
function ConsumeSteps(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Steps: TCSSPrimitiveValue; Position: TStepPosition; Known:
  Double;
begin
  Result := nil;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Steps := ConsumePositiveInteger(Stream, Context);
  if Steps = nil then Exit;
  Position := TStepPosition.kEnd;
  if ConsumeCommaIncludingWhitespace(Stream) then
  begin
    case Stream.Peek.Id of
      Kw.kStart: Position := TStepPosition.kStart;
      Kw.kEnd: Position := TStepPosition.kEnd;
      Kw.kJumpBoth: Position := TStepPosition.kJumpBoth;
      Kw.kJumpEnd: Position := TStepPosition.kJumpEnd;
      Kw.kJumpNone: Position := TStepPosition.kJumpNone;
      Kw.kJumpStart: Position := TStepPosition.kJumpStart;
      else Exit;
    end;
    Stream.ConsumeIncludingWhitespace;
  end;
  { With a single step and no jump at either end nothing would ever move. }
  if (Position = TStepPosition.kJumpNone) and Steps.GetValueIfKnown(Known) and (Known < 2) then Exit;
  if not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := TCSSStepsTimingFunctionValue.Create(Steps, Position);
end;

{  }
function ConsumeCubicBezier(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Numbers: array[0..3] of Double; Value: TCSSPrimitiveValue; I:
  LongInt;
begin
  Result := nil;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  for I := 0 to 3 do
  begin
    if (I > 0) and not ConsumeCommaIncludingWhitespace(Stream) then Exit;
    Value := ConsumeNumber(Stream, Context, kAll);
    if (Value = nil) or not Value.GetValueIfKnown(Numbers[I]) then Exit;
    { The first and third number are times. Outside of 0 to 1 the curve would go back in time. }
    if not Odd(I) and ((Numbers[I] < 0) or (Numbers[I] > 1)) then Exit;
  end;
  if not Guard.Release then Exit;
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := TCSSCubicBezierTimingFunctionValue.Create(Numbers[0], Numbers[1], Numbers[2], Numbers[3]);
end;

function ConsumeAnimationTimingFunction(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kEase, Kw.kLinear, Kw.kEaseIn, Kw.kEaseOut, Kw.kEaseInOut, Kw.kStepStart,
    Kw.kStepEnd]);
  if Result <> nil then Exit;
  case Stream.Peek.FunctionId of
    Kw.kLinear: Result := ConsumeLinear(Stream, Context);
    Kw.kSteps: Result := ConsumeSteps(Stream, Context);
    Kw.kCubicBezier: Result := ConsumeCubicBezier(Stream, Context);
  end;
end;

function ConsumeAnimationIterationCount(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kInfinite]);
  if Result = nil then Result := ConsumeNumber(Stream, Context, kNonNegative);
end;

{ A name of @keyframes, with or without quotes. In quotes it may be a word that is reserved otherwise, and then it stays
  a string. }
function ConsumeAnimationName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Name: TCSSStringValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  if Stream.Peek.GetType <> kStringToken then Exit(ConsumeCustomIdent(Stream));
  Name := ConsumeString(Stream);
  if Name.Value = '' then Exit;
  if IsCustomIdent(CssValueKeywordID(TStringView.Create(Name.Value)), [Kw.kNone]) then
    Result := TCSSCustomIdentValue.Create(TAtomicString.Create(Name.Value))
  else Result := Name;
end;

function ConsumeAnimationDuration(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result = nil then Result := ConsumeTime(Stream, Context, kNonNegative);
end;

function ConsumeAnimationDelay(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeTime(Stream, Context, kAll);
end;

function ConsumeTransitionDuration(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeTime(Stream, Context, kNonNegative);
end;

{ A property by its name, or any other name, which does nothing but is kept. }
function ConsumeTransitionProperty(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var ID: TCSSPropertyID;
begin
  if Stream.Peek.GetType <> kIdentToken then Exit(nil);
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  ID := Stream.Peek.ParseAsUnresolvedCSSPropertyID;
  if (ID = TCSSPropertyID.kInvalid) or (ID = TCSSPropertyID.kVariable) or
    (TCSSPropertyFlag.kDescriptorOnly in PropertyData(ResolveCSSPropertyID(ID)).Flags) then
    Exit(ConsumeCustomIdent(Stream));
  Stream.ConsumeIncludingWhitespace;
  Result := TCSSCustomIdentValue.Create(ID);
end;

{ How much is cut off at the start and at the end. }
function ConsumeTimelineInset(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Second: TCSSValue;

  function Side: TCSSValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kAuto]);
    if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context, kAll);
  end;

begin
  Result := Side;
  if Result = nil then Exit;
  Second := Side;
  if Second = nil then Second := Result;
  Result := TCSSValuePair.Create(Result, Second, TIdenticalValuesPolicy.kDropIdenticalValues);
end;

{ none is good only alone. }
function IsValidPropertyList(List: TCSSValueList): Boolean;
var I: SizeInt;
begin
  if List.Count > 1 then
    for I := 0 to List.Count - 1 do
      if (List[I] is TCSSIdentifierValue) and (TCSSIdentifierValue(List[I]).ValueID = Kw.kNone) then Exit(False);
  Result := True;
end;

end.
