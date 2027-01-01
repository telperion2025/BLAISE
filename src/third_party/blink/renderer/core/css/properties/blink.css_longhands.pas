{ blink.css_longhands - reads the value of a single property. After Chromium
  150's
  third_party/blink/renderer/core/css/properties/longhands/longhands_custom.cc
  and css/properties/css_parsing_utils.cc. Copyright 2016-2024 The Chromium
  Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see
  LICENSE.

  What is different here:
  - There is no class for each property, but one function with a case.
  - Not here yet: animations that go with scrolling, position-area and
    position-try, offset-path and d. }
unit blink.css_longhands;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_property_names, blink.css_tokenizer, blink.css_parser_context, blink.css_value;

{ nil if it is wrong. What is left in the stream is for the caller to look at, and so are initial, inherit and their
  like. Shorthand: the property that is being read, if this one is a part of it. UseAlias:
    it was written under its old
  name }
function ParseLonghand(Prop: TCSSPropertyID; var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Shorthand: TCSSPropertyID = TCSSPropertyID.kInvalid; UseAlias: Boolean = False): TCSSValue;

implementation

uses blink.css_value_keywords, blink.css_unit_type, blink.css_parser_mode, blink.css_primitive_value,
  blink.css_parsing_utils,
  blink.css_parsing_utils_images, blink.css_parsing_utils_layout, blink.css_parsing_utils_text,
  blink.css_parsing_utils_effects, blink.css_parsing_utils_paths, blink.css_basic_shape_values,
  blink.css_parser_fast_paths;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

const
  kAll = TCSSValueRange.kAll;
  kNonNegative = TCSSValueRange.kNonNegative;
  kUnitlessAllowed = TUnitlessQuirk.kAllow;
  kUnitlessForbidden = TUnitlessQuirk.kForbid;

{ --- functions for one property or two }

{ one name with -- }
function ConsumeName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeDashedIdent(Stream);
end;

{ A name of the page's own. none has a meaning already. }
function ConsumeNameExceptNone(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeCustomIdent(Stream, [Kw.kNone]);
end;

{ The next functions read one entry of a list. They are functions of their own because the reader of lists is handed
  one. }
function ConsumeTransitionBehavior(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal, Kw.kAllowDiscrete]);
end;

function ConsumeAnimationComposition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kReplace, Kw.kAdd, Kw.kAccumulate]);
end;

function ConsumeAnimationDirection(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal, Kw.kAlternate, Kw.kReverse, Kw.kAlternateReverse]);
end;

function ConsumeAnimationFillMode(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone, Kw.kForwards, Kw.kBackwards, Kw.kBoth]);
end;

function ConsumeAnimationPlayState(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kRunning, Kw.kPaused]);
end;

{ background-position-x and its like. }
function ConsumeHorizontalPosition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeBackgroundPositionLonghand(Stream, Context, Kw.kLeft, Kw.kRight);
end;

function ConsumeVerticalPosition(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeBackgroundPositionLonghand(Stream, Context, Kw.kTop, Kw.kBottom);
end;

{ not, and and or have a meaning in the condition of @container. }
function ConsumeContainerNamePart(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  if AtIdent(Stream.Peek^, 'not') or AtIdent(Stream.Peek^, 'and') or AtIdent(Stream.Peek^, 'or') then Exit(nil);
  Result := ConsumeCustomIdent(Stream, [Kw.kNone]);
end;

{ Which looks the page is made for: light, dark, or names that may come in the future. only says that the browser must
  not make it dark by itself. }
function ConsumeColorScheme(var Stream: TCSSParserTokenStream): TCSSValue;
var Schemes: TCSSValueList; Only, Scheme: TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result <> nil then Exit;
  Only := nil;
  Schemes := TCSSValueList.CreateSpaceSeparated;
  repeat
    if Stream.Peek.Id = Kw.kNormal then Exit;
    if Stream.Peek.Id = Kw.kOnly then
    begin
      { at the beginning or at the end }
      if Only <> nil then Exit;
      Only := ConsumeIdent(Stream);
      if Schemes.Count > 0 then Break;
      Continue;
    end;
    Scheme := ConsumeIdent(Stream, [Kw.kDark, Kw.kLight]);
    if Scheme = nil then Scheme := ConsumeCustomIdent(Stream);
    if Scheme = nil then Break;
    Schemes.Append(Scheme);
  until Stream.AtEnd;
  if Schemes.Count = 0 then Exit;
  if Only <> nil then Schemes.Append(Only);
  Result := Schemes;
end;

{ What of an element has no effect outside of it. }
function ConsumeContain(var Stream: TCSSParserTokenStream): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  Result := ConsumeIdent(Stream, [Kw.kStrict, Kw.kContent]);
  if Result <> nil then Exit(TCSSValueList.SpaceSeparatedOf([Result]));
  Result := ConsumeWordsInAnyOrder(Stream, [[Kw.kSize, Kw.kInlineSize], [Kw.kLayout], [Kw.kStyle], [Kw.kPaint]]);
end;

{ Whether items go on in a new line, and balance, which makes the lines about equally full. }
function ConsumeFlexWrap(var Stream: TCSSParserTokenStream): TCSSValue;
var Words: TCSSValueList;
begin
  Result := ConsumeIdent(Stream, [Kw.kNowrap]);
  if Result <> nil then Exit;
  Words := ConsumeWordsInAnyOrder(Stream, [[Kw.kWrap, Kw.kWrapReverse], [Kw.kBalance]]);
  if Words = nil then Exit;
  { balance alone wraps }
  if Words.Count = 1 then Result := Words[0]
  else if TCSSIdentifierValue(Words[0]).ValueID = Kw.kWrap then Result := Words[1]
  else Result := Words;
end;

{ which is written over the other, as far as it is not the usual order }
function ConsumePaintOrder(var Stream: TCSSParserTokenStream): TCSSValue;
var Words: TCSSValueList; First, Second: TCSSValueID;

  function Word(Index: SizeInt): TCSSValueID;
  begin
    if Index < Words.Count then Result := TCSSIdentifierValue(Words[Index]).ValueID else Result := Kw.kInvalid;
  end;

begin
  Result := ConsumeIdent(Stream, [Kw.kNormal]);
  if Result <> nil then Exit;
  Words := ConsumeWordsInAnyOrder(Stream, [[Kw.kFill], [Kw.kStroke], [Kw.kMarkers]], True);
  if Words = nil then Exit;
  First := Word(0);
  Second := Word(1);
  if (Second <> Kw.kInvalid) and
    ((First <> Kw.kMarkers) and (Second = Kw.kMarkers) or (First = Kw.kMarkers) and (Second = Kw.kStroke)) then
    Result := TCSSValueList.SpaceSeparatedOf([Words[0], Words[1]])
  else Result := TCSSValueList.SpaceSeparatedOf([Words[0]]);
end;

{ When something that is fastened to an anchor disappears. }
function ConsumePositionVisibility(var Stream: TCSSParserTokenStream): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAlways]);
  if Result = nil then Result := ConsumeWordsInAnyOrder(Stream, [[Kw.kAnchorsVisible], [Kw.kNoOverflow]]);
end;

{ Where the points that stand for the pages of a scroller are, and whether they behave as tabs or as links. }
function ConsumeScrollMarkerGroup(var Stream: TCSSParserTokenStream): TCSSValue;
var Position: TCSSIdentifierValue; Kind: TCSSValue;
begin
  Position := ConsumeIdent(Stream, [Kw.kNone, Kw.kAfter, Kw.kBefore]);
  if (Position = nil) or (Position.ValueID = Kw.kNone) or Stream.AtEnd then Exit(Position);
  Kind := ConsumeIdent(Stream, [Kw.kTabs, Kw.kLinks]);
  if Kind = nil then Exit(nil);
  Result := TCSSValuePair.Create(Position, Kind, TIdenticalValuesPolicy.kKeepIdenticalValues);
end;

{ Always two colours: the part that moves, and what it moves on. }
function ConsumeScrollbarColor(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Thumb, Track: TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result <> nil then Exit;
  Thumb := ConsumeColor(Stream, Context);
  if Thumb = nil then Exit;
  Track := ConsumeColor(Stream, Context);
  if Track <> nil then Result := TCSSValueList.SpaceSeparatedOf([Thumb, Track]);
end;

{ Whether there is room for a scrollbar even when there is none. }
function ConsumeScrollbarGutter(var Stream: TCSSParserTokenStream): TCSSValue;
var Words: TCSSValueList;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result <> nil then Exit;
  Words := ConsumeWordsInAnyOrder(Stream, [[Kw.kStable], [Kw.kBothEdges]]);
  if Words = nil then Exit;
  if Words.Count = 2 then Result := Words
  else if TCSSIdentifierValue(Words[0]).ValueID = Kw.kStable then Result := Words[0];
end;

{ One word for each direction, or one for both. }
function ConsumeScrollSnapAlign(var Stream: TCSSParserTokenStream): TCSSValue;
var Second: TCSSValue;

  function Word: TCSSValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kNone, Kw.kStart, Kw.kEnd, Kw.kCenter]);
  end;

begin
  Result := Word;
  if Result = nil then Exit;
  Second := Word;
  if Second <> nil then Result := TCSSValuePair.Create(Result, Second, TIdenticalValuesPolicy.kDropIdenticalValues);
end;

{ Along which direction scrolling stops at the items, and whether it must. }
function ConsumeScrollSnapType(var Stream: TCSSParserTokenStream): TCSSValue;
var Strictness: TCSSIdentifierValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  Result := ConsumeIdent(Stream, [Kw.kX, Kw.kY, Kw.kBlock, Kw.kInline, Kw.kBoth]);
  if Result = nil then Exit;
  { proximity is the usual one }
  Strictness := ConsumeIdent(Stream, [Kw.kProximity, Kw.kMandatory]);
  if (Strictness <> nil) and (Strictness.ValueID = Kw.kMandatory) then
    Result := TCSSValuePair.Create(Result, Strictness, TIdenticalValuesPolicy.kDropIdenticalValues);
end;

function ConsumeDash(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
end;

{ with commas or without }
function ConsumeStrokeDasharray(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Dashes: TCSSValueList; Dash: TCSSValue; AfterComma: Boolean;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  Dashes := TCSSValueList.CreateCommaSeparated;
  AfterComma := True;
  repeat
    Dash := ConsumeDash(Stream, Context);
    if Dash = nil then Break;
    Dashes.Append(Dash);
    AfterComma := ConsumeCommaIncludingWhitespace(Stream);
  until False;
  if not AfterComma then Result := Dashes;
end;

{ What a finger may do without the page being asked. }
function ConsumeTouchAction(var Stream: TCSSParserTokenStream): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto, Kw.kNone, Kw.kManipulation]);
  if Result <> nil then Result := TCSSValueList.SpaceSeparatedOf([Result])
  else
    Result := ConsumeWordsInAnyOrder(Stream, [[Kw.kPanX, Kw.kPanRight, Kw.kPanLeft],
      [Kw.kPanY, Kw.kPanDown, Kw.kPanUp], [Kw.kPinchZoom]]);
end;

{ A property that is about to change, by name, or one of two other things. }
function ConsumeWillChangePart(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  if Stream.Peek.GetType <> kIdentToken then Exit(nil);
  Result := ConsumeIdent(Stream, [Kw.kContents, Kw.kScrollPosition]);
  if (Result <> nil) or (Stream.Peek.ParseAsUnresolvedCSSPropertyID = P.kWillChange) then Exit;
  Result := ConsumeCustomIdent(Stream, [Kw.kNone, Kw.kAll, Kw.kAuto]);
end;

function ConsumeTimelineAxis(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kBlock, Kw.kInline, Kw.kX, Kw.kY]);
end;

function ConsumeTimelineName(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result = nil then Result := ConsumeDashedIdent(Stream);
end;

{ --- all }

{ Which way of reading belongs to which longhand. A value that does not fit gives nil. Shorthand: the shorthand that is
  being read, or kInvalid. UseAlias: the property was written with an old name, which may allow other values. }
function ParseLonghand(Prop: TCSSPropertyID; var Stream: TCSSParserTokenStream; Context: TCSSParserContext;
  Shorthand: TCSSPropertyID; UseAlias: Boolean): TCSSValue;

  { One or more, with commas between them. }
  function List(Consume: TConsumeFunction): TCSSValue;
  begin
    Result := ConsumeCommaSeparatedList(Consume, Stream, Context);
  end;

  function ListOrNone(Consume: TConsumeFunction): TCSSValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kNone]);
    if Result = nil then Result := List(Consume);
  end;

  { was there one of these words? }
  function WordOr(const IDs: array of TCSSValueID; out Word: TCSSValue): Boolean;
  begin
    Word := ConsumeIdent(Stream, IDs);
    Result := Word <> nil;
  end;

  { One of these words, or a colour. }
  function ColorOr(const IDs: array of TCSSValueID): TCSSValue;
  begin
    if not WordOr(IDs, Result) then Result := ConsumeColor(Stream, Context);
  end;

  { One of these words, or a length or percentage. }
  function SizeOr(const IDs: array of TCSSValueID; Range: TCSSValueRange): TCSSValue;
  begin
    if not WordOr(IDs, Result) then Result := ConsumeLengthOrPercent(Stream, Context, Range);
  end;

  { where a number is a length, as in the attributes of SVG }
  function SVGLength(Range: TCSSValueRange): TCSSValue;
  begin
    Result := ConsumeLengthOrPercent(Stream, Context.WithMode(kSVGAttributeMode), Range);
  end;

  { in old pages, but not in all shorthands }
  function IsQuirky(Own: TCSSPropertyID): Boolean;
  begin
    Result := (Context.Mode = kHTMLQuirksMode) and ((Shorthand = P.kInvalid) or (Shorthand = Own));
  end;

  { In old pages a number without a unit counts as pixels. }
  function LineWidth(Quirky: Boolean): TCSSValue;
  begin
    if Quirky then Result := ConsumeLineWidth(Stream, Context, kUnitlessAllowed)
    else Result := ConsumeLineWidth(Stream, Context, kUnitlessForbidden);
  end;

begin
  Result := nil;
  { Properties that have nothing but words need no case of their own. A table knows their words. }
  if IsHandledByKeywordFastPath(Prop) then
  begin
    if IsValidKeywordPropertyAndValue(Prop, Stream.Peek.Id, Context.Mode) then Result := ConsumeIdent(Stream);
    Exit;
  end;
  case Prop of
    P.kAlignContent:
      Result := ConsumeContentDistributionOverflowPosition(Stream, False);
    P.kJustifyContent:
      if not PeekedIdentMatches(Stream, [Kw.kFirst, Kw.kLast, Kw.kBaseline]) then
        Result := ConsumeContentDistributionOverflowPosition(Stream, True);
    P.kAlignItems:
      if Stream.Peek.Id <> Kw.kAuto then
        Result := ConsumeSelfPositionOverflowPosition(Stream, [TPositionWord.kSelfStartOrEnd]);
    P.kAlignSelf:
      Result := ConsumeSelfPositionOverflowPosition(Stream, [TPositionWord.kSelfStartOrEnd,
        TPositionWord.kAnchorCenter]);
    P.kJustifySelf:
      Result := ConsumeSelfPositionOverflowPosition(Stream, [TPositionWord.kSelfStartOrEnd,
        TPositionWord.kAnchorCenter, TPositionWord.kLeftOrRight]);
    P.kJustifyItems:
      Result := ConsumeJustifyItems(Stream);
    P.kAspectRatio:
      Result := ConsumeAspectRatio(Stream, Context);
    P.kDisplay:
      Result := ConsumeDisplay(Stream);
    P.kWidth, P.kHeight, P.kMinWidth, P.kMinHeight:
      Result := ConsumeWidthOrHeight(Stream, Context, kUnitlessAllowed);
    P.kInlineSize, P.kBlockSize, P.kMinInlineSize, P.kMinBlockSize:
      Result := ConsumeWidthOrHeight(Stream, Context, kUnitlessForbidden);
    P.kMaxWidth, P.kMaxHeight:
      Result := ConsumeMaxWidthOrHeight(Stream, Context, kUnitlessAllowed);
    P.kMaxInlineSize, P.kMaxBlockSize:
      Result := ConsumeMaxWidthOrHeight(Stream, Context, kUnitlessForbidden);
    { With inset the unit cannot be left out, as that shorthand is newer than the quirks. }
    P.kTop, P.kRight, P.kBottom, P.kLeft:
      if Shorthand = P.kInvalid then Result := ConsumeMarginOrOffset(Stream, Context, kUnitlessAllowed)
      else Result := ConsumeMarginOrOffset(Stream, Context, kUnitlessForbidden);
    P.kMarginTop, P.kMarginRight, P.kMarginBottom, P.kMarginLeft:
      Result := ConsumeMarginOrOffset(Stream, Context, kUnitlessAllowed);
    P.kInsetBlockEnd, P.kInsetBlockStart, P.kInsetInlineEnd, P.kInsetInlineStart, P.kMarginBlockEnd,
    P.kMarginBlockStart, P.kMarginInlineEnd, P.kMarginInlineStart:
      Result := ConsumeMarginOrOffset(Stream, Context, kUnitlessForbidden);
    P.kPaddingTop, P.kPaddingRight, P.kPaddingBottom, P.kPaddingLeft:
      Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative, kUnitlessAllowed);
    P.kPaddingBlockEnd, P.kPaddingBlockStart, P.kPaddingInlineEnd, P.kPaddingInlineStart, P.kShapeMargin:
      Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
    P.kOffsetDistance:
      Result := ConsumeLengthOrPercent(Stream, Context, kAll);
    P.kOutlineOffset, P.kWebkitTransformOriginZ, P.kScrollMarginBlockEnd, P.kScrollMarginBlockStart,
    P.kScrollMarginBottom, P.kScrollMarginInlineEnd, P.kScrollMarginInlineStart, P.kScrollMarginLeft,
    P.kScrollMarginRight, P.kScrollMarginTop:
      Result := ConsumeLength(Stream, Context, kAll);
    P.kInternalFontSizeDelta:
      Result := ConsumeLength(Stream, Context, kAll, kUnitlessAllowed);
    P.kWebkitBorderHorizontalSpacing, P.kWebkitBorderVerticalSpacing:
      Result := ConsumeLength(Stream, Context, kNonNegative);
    P.kScrollPaddingBlockEnd, P.kScrollPaddingBlockStart, P.kScrollPaddingBottom, P.kScrollPaddingInlineEnd,
    P.kScrollPaddingInlineStart, P.kScrollPaddingLeft, P.kScrollPaddingRight, P.kScrollPaddingTop:
      if not WordOr([Kw.kAuto], Result) then
        Result := ConsumeLengthOrPercent(Stream, Context.WithMode(kHTMLStandardMode), kNonNegative);
    P.kContainIntrinsicWidth, P.kContainIntrinsicHeight, P.kContainIntrinsicBlockSize,
    P.kContainIntrinsicInlineSize:
      Result := ConsumeIntrinsicSizeLonghand(Stream, Context);
    P.kFlexBasis:
      if not WordOr([Kw.kAuto, Kw.kContent, Kw.kMinContent, Kw.kMaxContent, Kw.kFitContent, Kw.kStretch], Result) then
        Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative, kUnitlessForbidden,
          TAllowCalcSize.kAllowWithAutoAndContent);
    P.kFlexGrow, P.kFlexShrink, P.kStrokeMiterlimit:
      Result := ConsumeNumber(Stream, Context, kNonNegative);
    P.kWebkitBoxFlex:
      Result := ConsumeNumber(Stream, Context, kAll);
    P.kFlexLineCount:
      Result := ConsumeIntegerOrNumberCalc(Stream, Context, TCSSValueRange.kPositiveInteger);
    P.kFlexWrap:
      Result := ConsumeFlexWrap(Stream);
    P.kOrder, P.kReadingOrder:
      Result := ConsumeInteger(Stream, Context);
    P.kOrphans, P.kWidows, P.kWebkitBoxOrdinalGroup:
      Result := ConsumePositiveInteger(Stream, Context);
    P.kZIndex:
      if not WordOr([Kw.kAuto], Result) then Result := ConsumeInteger(Stream, Context, -1e308, False);
    P.kColumnCount:
      if not WordOr([Kw.kAuto], Result) then Result := ConsumePositiveInteger(Stream, Context);
    P.kWebkitLineClamp:
      if not WordOr([Kw.kNone], Result) then Result := ConsumePositiveInteger(Stream, Context);
    P.kColumnWidth, P.kColumnHeight:
      Result := ConsumeColumnLength(Stream, Context);
    P.kRowGap, P.kColumnGap:
      Result := SizeOr([Kw.kNormal], kNonNegative);
    P.kGridAutoColumns, P.kGridAutoRows:
      Result := ConsumeGridTrackList(Stream, Context, TTrackListType.kGridAuto);
    P.kGridTemplateColumns, P.kGridTemplateRows:
      Result := ConsumeGridTemplatesRowsOrColumns(Stream, Context);
    P.kGridTemplateAreas:
      Result := ConsumeGridTemplateAreas(Stream);
    P.kGridAutoFlow:
      Result := ConsumeGridAutoFlow(Stream);
    P.kGridColumnStart, P.kGridColumnEnd, P.kGridRowStart, P.kGridRowEnd:
      Result := ConsumeGridLine(Stream, Context);
    P.kContain:
      Result := ConsumeContain(Stream);
    P.kContainerType:
      if not WordOr([Kw.kNormal], Result) then
        Result := ConsumeWordsInAnyOrder(Stream, [[Kw.kSize, Kw.kInlineSize], [Kw.kScrollState], [Kw.kAnchored]]);
    P.kContainerName:
      if not WordOr([Kw.kNone], Result) then
        Result := ConsumeSpaceSeparatedList(@ConsumeContainerNamePart, Stream, Context);
    P.kOverflowClipMargin:
      Result := ConsumeOverflowClipMargin(Stream, Context);
    P.kSize:
      Result := ConsumePageSizeProperty(Stream, Context);
    P.kPage:
      if not WordOr([Kw.kAuto], Result) then Result := ConsumeCustomIdent(Stream);
    P.kVerticalAlign:
      begin
        Result := ConsumeIdentRange(Stream, Kw.kBaseline, Kw.kWebkitBaselineMiddle);
        if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context, kAll, kUnitlessAllowed);
      end;
    P.kBaselineShift:
      if not WordOr([Kw.kBaseline, Kw.kSub, Kw.kSuper], Result) then Result := SVGLength(kAll);
    P.kObjectPosition, P.kPerspectiveOrigin:
      Result := ConsumePosition(Stream, Context, kUnitlessForbidden);
    P.kOffsetAnchor:
      if not WordOr([Kw.kAuto], Result) then Result := ConsumePosition(Stream, Context, kUnitlessForbidden);
    P.kOffsetPosition:
      if not WordOr([Kw.kAuto, Kw.kNormal], Result) then Result := ConsumePosition(Stream, Context,
        kUnitlessForbidden);
    P.kObjectViewBox:
      if not WordOr([Kw.kNone], Result) then
      begin
        Result := ConsumeBasicShape(Stream, Context);
        if not (Result is TCSSBasicShapeBoxValue) then Result := nil;
      end;
    P.kPositionAnchor:
      if not WordOr([Kw.kNone, Kw.kAuto], Result) then Result := ConsumeDashedIdent(Stream);
    P.kPositionVisibility:
      Result := ConsumePositionVisibility(Stream);
    P.kAnchorName:
      Result := ListOrNone(@ConsumeName);
    P.kAnchorScope, P.kTimelineScope:
      if (Prop = P.kTimelineScope) or not WordOr([Kw.kAll], Result) then Result := ListOrNone(@ConsumeName);
    P.kFontFamily:
      Result := ConsumeFontFamily(Stream, Context);
    P.kFontSize:
      Result := ConsumeFontSize(Stream, Context, kUnitlessAllowed);
    P.kFontSizeAdjust:
      Result := ConsumeFontSizeAdjust(Stream, Context);
    P.kFontStyle:
      Result := ConsumeFontStyle(Stream, Context);
    P.kFontStretch:
      Result := ConsumeFontStretch(Stream, Context);
    P.kFontWeight:
      Result := ConsumeFontWeight(Stream, Context);
    P.kFontPalette:
      Result := ConsumeFontPalette(Stream, Context);
    P.kFontFeatureSettings:
      Result := ConsumeFontFeatureSettings(Stream, Context);
    P.kFontVariationSettings:
      Result := ConsumeFontVariationSettings(Stream, Context);
    P.kFontLanguageOverride:
      Result := ConsumeFontLanguageOverride(Stream);
    P.kFontVariantCaps:
      Result := ConsumeIdent(Stream, [Kw.kNormal, Kw.kSmallCaps, Kw.kAllSmallCaps, Kw.kPetiteCaps, Kw.kAllPetiteCaps,
        Kw.kUnicase, Kw.kTitlingCaps]);
    P.kFontVariantLigatures:
      if not WordOr([Kw.kNormal, Kw.kNone], Result) then Result := ConsumeFontVariantWords(Stream,
        FontVariantLigatureWords, True);
    P.kFontVariantNumeric:
      if not WordOr([Kw.kNormal], Result) then Result := ConsumeFontVariantWords(Stream, FontVariantNumericWords,
        True);
    P.kFontVariantEastAsian:
      if not WordOr([Kw.kNormal], Result) then Result := ConsumeFontVariantWords(Stream, FontVariantEastAsianWords,
        False);
    P.kFontVariantAlternates:
      if not WordOr([Kw.kNormal], Result) then Result := ConsumeFontVariantAlternates(Stream, Context);
    P.kLineHeight:
      Result := ConsumeLineHeight(Stream, Context);
    P.kMathDepth:
      Result := ConsumeMathDepth(Stream, Context);
    P.kLetterSpacing, P.kWordSpacing:
      Result := ConsumeSpacing(Stream, Context);
    P.kTabSize:
      begin
        Result := ConsumeNumber(Stream, Context, kNonNegative);
        if Result = nil then Result := ConsumeLength(Stream, Context, kNonNegative);
      end;
    P.kTextBoxEdge:
      Result := ConsumeTextBoxEdge(Stream);
    P.kTextDecorationLine, P.kWebkitTextDecorationsInEffect:
      Result := ConsumeTextDecorationLine(Stream);
    P.kTextDecorationThickness:
      Result := SizeOr([Kw.kFromFont, Kw.kAuto], kAll);
    P.kTextUnderlineOffset:
      Result := SizeOr([Kw.kAuto], kAll);
    P.kTextUnderlinePosition:
      Result := ConsumeTextUnderlinePosition(Stream);
    P.kTextIndent:
      Result := ConsumeTextIndent(Stream, Context);
    P.kTextJustify:
      begin
        Result := ConsumeIdent(Stream, [Kw.kAuto, Kw.kNone, Kw.kInterWord, Kw.kInterCharacter]);
        if (Result = nil) and (ConsumeIdent(Stream, [Kw.kDistribute]) <> nil) then
          Result := TCSSIdentifierValue.Create(Kw.kInterCharacter);
      end;
    P.kTextOverflow:
      Result := ConsumeIdent(Stream, [Kw.kClip, Kw.kEllipsis]);
    P.kTextSizeAdjust:
      if not WordOr([Kw.kAuto, Kw.kNone], Result) then Result := ConsumePercent(Stream, Context, kNonNegative);
    P.kTextTransform:
      Result := ConsumeTextTransform(Stream);
    P.kTextEmphasisPosition:
      Result := ConsumeTextEmphasisPosition(Stream);
    P.kTextEmphasisStyle:
      Result := ConsumeTextEmphasisStyle(Stream);
    P.kTextFit:
      Result := ConsumeTextFit(Stream, Context);
    P.kHyphenateCharacter, P.kWebkitLocale:
      if not WordOr([Kw.kAuto], Result) then Result := ConsumeString(Stream);
    P.kHyphenateLimitChars:
      Result := ConsumeHyphenateLimitChars(Stream, Context);
    P.kInitialLetter:
      Result := ConsumeInitialLetter(Stream, Context);
    P.kQuotes:
      Result := ConsumeQuotes(Stream);
    P.kRubyPosition:
      Result := ConsumeIdent(Stream, [Kw.kOver, Kw.kUnder]);
    P.kListStyleType:
      begin
        if not WordOr([Kw.kNone], Result) then Result := ConsumeCounterStyleName(Stream, Context);
        if Result = nil then Result := ConsumeString(Stream);
      end;
    P.kContent:
      Result := ConsumeContent(Stream, Context);
    P.kCounterIncrement:
      Result := ConsumeCounters(Stream, Context, 1);
    P.kCounterReset, P.kCounterSet:
      Result := ConsumeCounters(Stream, Context, 0);
    P.kColor, P.kBackgroundColor, P.kInternalVisitedColor, P.kInternalVisitedBackgroundColor,
    P.kInternalForcedColor, P.kInternalForcedBackgroundColor, P.kInternalForcedBorderColor,
    P.kInternalForcedOutlineColor, P.kInternalForcedVisitedColor:
      Result := ConsumeColorMaybeQuirky(Stream, Context);
    P.kBorderTopColor, P.kBorderRightColor, P.kBorderBottomColor, P.kBorderLeftColor,
    P.kInternalVisitedBorderTopColor, P.kInternalVisitedBorderRightColor, P.kInternalVisitedBorderBottomColor,
    P.kInternalVisitedBorderLeftColor, P.kInternalVisitedBorderInlineStartColor,
    P.kInternalVisitedBorderInlineEndColor, P.kInternalVisitedBorderBlockStartColor,
    P.kInternalVisitedBorderBlockEndColor:
      if IsQuirky(P.kBorderColor) then Result := ConsumeColorMaybeQuirky(Stream, Context)
      else Result := ConsumeColor(Stream, Context);
    P.kCaretColor, P.kAccentColor, P.kInternalVisitedCaretColor:
      Result := ColorOr([Kw.kAuto]);
    P.kOutlineColor, P.kInternalVisitedOutlineColor:
      Result := ColorOr([Kw.kWebkitFocusRingColor]);
    P.kFloodColor, P.kLightingColor, P.kStopColor, P.kTextDecorationColor, P.kWebkitTapHighlightColor,
    P.kTextEmphasisColor, P.kWebkitTextFillColor, P.kWebkitTextStrokeColor, P.kBorderInlineStartColor,
    P.kBorderInlineEndColor, P.kBorderBlockStartColor, P.kBorderBlockEndColor,
    P.kInternalVisitedTextDecorationColor, P.kInternalVisitedTextEmphasisColor, P.kInternalVisitedTextFillColor,
    P.kInternalVisitedTextStrokeColor:
      Result := ConsumeColor(Stream, Context);
    P.kColorScheme:
      Result := ConsumeColorScheme(Stream);
    P.kScrollbarColor:
      Result := ConsumeScrollbarColor(Stream, Context);
    P.kFill, P.kStroke, P.kInternalVisitedFill, P.kInternalVisitedStroke:
      Result := ConsumeSVGPaint(Stream, Context);
    P.kOpacity, P.kFillOpacity, P.kFloodOpacity, P.kStopOpacity, P.kStrokeOpacity, P.kShapeImageThreshold:
      Result := ConsumeAlphaValue(Stream, Context);
    P.kDynamicRangeLimit:
      Result := ConsumeDynamicRangeLimit(Stream, Context);
    P.kBorderTopWidth, P.kBorderRightWidth, P.kBorderBottomWidth, P.kBorderLeftWidth:
      Result := LineWidth(IsQuirky(P.kBorderWidth));
    P.kBorderBlockEndWidth, P.kBorderBlockStartWidth, P.kBorderInlineEndWidth, P.kBorderInlineStartWidth,
    P.kOutlineWidth, P.kWebkitTextStrokeWidth:
      Result := LineWidth(False);
    P.kBorderBottomLeftRadius, P.kBorderBottomRightRadius, P.kBorderTopLeftRadius, P.kBorderTopRightRadius,
    P.kBorderStartStartRadius, P.kBorderStartEndRadius, P.kBorderEndStartRadius, P.kBorderEndEndRadius:
      Result := ConsumeBorderRadiusCorner(Stream, Context);
    P.kCornerBottomLeftShape, P.kCornerBottomRightShape, P.kCornerTopLeftShape, P.kCornerTopRightShape,
    P.kCornerStartStartShape, P.kCornerStartEndShape, P.kCornerEndStartShape, P.kCornerEndEndShape:
      Result := ConsumeCornerShape(Stream, Context);
    P.kBorderImageSource, P.kWebkitMaskBoxImageSource, P.kListStyleImage:
      Result := ConsumeImageOrNone(Stream, Context);
    P.kBorderImageRepeat, P.kWebkitMaskBoxImageRepeat:
      Result := ConsumeBorderImageRepeat(Stream);
    P.kBorderImageSlice, P.kWebkitMaskBoxImageSlice:
      Result := ConsumeBorderImageSlice(Stream, Context, False);
    P.kBorderImageWidth, P.kWebkitMaskBoxImageWidth:
      Result := ConsumeBorderImageWidth(Stream, Context);
    P.kBorderImageOutset, P.kWebkitMaskBoxImageOutset:
      Result := ConsumeBorderImageOutset(Stream, Context);
    P.kWebkitBorderImage:
      Result := ConsumeWebkitBorderImage(Stream, Context);
    P.kWebkitBoxReflect:
      Result := ConsumeReflect(Stream, Context);
    P.kColumnRuleColor, P.kRowRuleColor, P.kInternalVisitedColumnRuleColor:
      Result := ConsumeRuleColors(Stream, Context);
    P.kColumnRuleStyle, P.kRowRuleStyle:
      Result := ConsumeRuleStyles(Stream, Context);
    P.kColumnRuleWidth, P.kRowRuleWidth:
      Result := ConsumeRuleWidths(Stream, Context);
    P.kColumnRuleInsetCapEnd, P.kColumnRuleInsetCapStart, P.kColumnRuleInsetJunctionEnd,
    P.kColumnRuleInsetJunctionStart, P.kRowRuleInsetCapEnd, P.kRowRuleInsetCapStart, P.kRowRuleInsetJunctionEnd,
    P.kRowRuleInsetJunctionStart:
      Result := SizeOr([Kw.kOverlapJoin], kAll);
    P.kBorderShape:
      Result := ConsumeBorderShape(Stream, Context);
    P.kBackgroundAttachment:
      Result := List(@ConsumeBackgroundAttachment);
    P.kBackgroundBlendMode:
      Result := List(@ConsumeBackgroundBlendMode);
    P.kBackgroundClip:
      if UseAlias then Result := List(@ConsumePrefixedBackgroundClip) else Result := List(@ConsumeBackgroundClip);
    P.kBackgroundOrigin:
      if UseAlias then Result := List(@ConsumePrefixedBackgroundBox) else Result := List(@ConsumeBackgroundBox);
    P.kBackgroundImage, P.kMaskImage:
      Result := List(@ConsumeImageOrNone);
    P.kBackgroundPositionX, P.kWebkitMaskPositionX:
      Result := List(@ConsumeHorizontalPosition);
    P.kBackgroundPositionY, P.kWebkitMaskPositionY:
      Result := List(@ConsumeVerticalPosition);
    P.kBackgroundRepeat, P.kMaskRepeat:
      Result := List(@ConsumeRepeatStyle);
    P.kBackgroundSize:
      if UseAlias then Result := List(@ConsumeWebkitBackgroundSize) else Result := List(@ConsumeBackgroundSize);
    P.kMaskSize:
      Result := List(@ConsumeBackgroundSize);
    P.kMaskClip:
      if UseAlias then Result := List(@ConsumePrefixedBackgroundBoxOrText) else Result := List(
        @ConsumeCoordBoxOrNoClip);
    P.kMaskOrigin:
      if UseAlias then Result := List(@ConsumePrefixedBackgroundBox) else Result := List(@ConsumeCoordBox);
    P.kMaskComposite:
      if UseAlias then Result := List(@ConsumePrefixedMaskComposite) else Result := List(@ConsumeMaskComposite);
    P.kMaskMode:
      Result := List(@ConsumeMaskMode);
    P.kClip:
      Result := ConsumeClip(Stream, Context);
    P.kD:
      Result := ConsumePathOrNone(Stream);
    P.kClipPath:
      Result := ConsumeClipPath(Stream, Context);
    P.kShapeOutside:
      Result := ConsumeShapeOutside(Stream, Context);
    P.kCx, P.kCy, P.kX, P.kY:
      Result := ConsumeSVGGeometryPropertyLength(Stream, Context, kAll);
    P.kR:
      Result := ConsumeSVGGeometryPropertyLength(Stream, Context, kNonNegative);
    P.kRx, P.kRy:
      if not WordOr([Kw.kAuto], Result) then Result := ConsumeSVGGeometryPropertyLength(Stream, Context,
        kNonNegative);
    P.kMarkerStart, P.kMarkerMid, P.kMarkerEnd:
      if not WordOr([Kw.kNone], Result) then Result := ConsumeUrl(Stream, Context);
    P.kPaintOrder:
      Result := ConsumePaintOrder(Stream);
    P.kStrokeDasharray:
      Result := ConsumeStrokeDasharray(Stream, Context.WithMode(kSVGAttributeMode));
    P.kStrokeDashoffset:
      Result := SVGLength(kAll);
    P.kStrokeWidth:
      Result := SVGLength(kNonNegative);
    P.kBoxShadow:
      Result := ConsumeBoxShadow(Stream, Context);
    P.kTextShadow:
      Result := ConsumeTextShadow(Stream, Context);
    P.kFilter, P.kBackdropFilter:
      Result := ConsumeFilterFunctionList(Stream, Context);
    P.kTransform:
      Result := ConsumeTransformList(Stream, Context, UseAlias);
    P.kPerspective:
      Result := ConsumePerspective(Stream, Context, UseAlias);
    P.kTransformOrigin:
      Result := ConsumeTransformOrigin(Stream, Context);
    P.kWebkitPerspectiveOriginX, P.kWebkitTransformOriginX:
      Result := ConsumePositionLonghand(Stream, Context, Kw.kLeft, Kw.kRight);
    P.kWebkitPerspectiveOriginY, P.kWebkitTransformOriginY:
      Result := ConsumePositionLonghand(Stream, Context, Kw.kTop, Kw.kBottom);
    P.kTranslate:
      Result := ConsumeTranslate(Stream, Context);
    P.kRotate:
      Result := ConsumeRotate(Stream, Context);
    P.kScale:
      Result := ConsumeScale(Stream, Context);
    P.kOffsetRotate:
      Result := ConsumeOffsetRotate(Stream, Context);
    P.kCursor:
      Result := ConsumeCursor(Stream, Context);
    P.kImageOrientation:
      Result := ConsumeIdent(Stream, [Kw.kFromImage, Kw.kNone]);
    P.kAnimationComposition:
      Result := List(@ConsumeAnimationComposition);
    P.kAnimationDelay, P.kTransitionDelay:
      Result := List(@ConsumeAnimationDelay);
    P.kAnimationDirection:
      Result := List(@ConsumeAnimationDirection);
    P.kAnimationDuration:
      Result := List(@ConsumeAnimationDuration);
    P.kAnimationFillMode:
      Result := List(@ConsumeAnimationFillMode);
    P.kAnimationIterationCount:
      Result := List(@ConsumeAnimationIterationCount);
    P.kAnimationName:
      Result := List(@ConsumeAnimationName);
    P.kAnimationPlayState:
      Result := List(@ConsumeAnimationPlayState);
    P.kAnimationTimingFunction, P.kTransitionTimingFunction:
      Result := List(@ConsumeAnimationTimingFunction);
    P.kTransitionDuration:
      Result := List(@ConsumeTransitionDuration);
    P.kTransitionBehavior:
      Result := List(@ConsumeTransitionBehavior);
    P.kTransitionProperty:
      begin
        Result := List(@ConsumeTransitionProperty);
        if (Result <> nil) and not IsValidPropertyList(TCSSValueList(Result)) then Result := nil;
      end;
    P.kScrollTimelineAxis, P.kViewTimelineAxis:
      Result := List(@ConsumeTimelineAxis);
    P.kScrollTimelineName, P.kViewTimelineName:
      Result := List(@ConsumeTimelineName);
    P.kViewTimelineInset:
      Result := List(@ConsumeTimelineInset);
    P.kViewTransitionName:
      if (Stream.Peek.Id <> Kw.kAuto) and not WordOr([Kw.kNone, Kw.kMatchElement], Result) then
        Result := ConsumeCustomIdent(Stream);
    P.kViewTransitionClass:
      if not WordOr([Kw.kNone], Result) then
        Result := ConsumeSpaceSeparatedList(@ConsumeNameExceptNone, Stream, Context);
    P.kViewTransitionGroup:
      if not WordOr([Kw.kNormal, Kw.kNearest, Kw.kContain], Result) then Result := ConsumeCustomIdent(Stream);
    P.kScrollMarkerGroup:
      Result := ConsumeScrollMarkerGroup(Stream);
    P.kScrollbarGutter:
      Result := ConsumeScrollbarGutter(Stream);
    P.kScrollSnapAlign:
      Result := ConsumeScrollSnapAlign(Stream);
    P.kScrollSnapType:
      Result := ConsumeScrollSnapType(Stream);
    P.kTouchAction:
      Result := ConsumeTouchAction(Stream);
    P.kWillChange:
      if not WordOr([Kw.kAuto], Result) then Result := List(@ConsumeWillChangePart);
    P.kInterestDelayStart, P.kInterestDelayEnd:
      if not WordOr([Kw.kNormal], Result) then Result := ConsumeTime(Stream, Context, kNonNegative);
    P.kZoom:
      if Stream.Peek.GetType = kIdentToken then Result := ConsumeIdent(Stream, [Kw.kNormal])
      else
      begin
        Result := ConsumePercent(Stream, Context, kNonNegative);
        if Result = nil then Result := ConsumeNumber(Stream, Context, kNonNegative);
      end;
    P.kAppearance:
      if IsValidKeywordPropertyAndValue(Prop, Stream.Peek.Id, Context.Mode) then Result := ConsumeIdent(Stream);
    P.kInternalAlignContentBlock:
      Result := ConsumeIdent(Stream, [Kw.kCenter, Kw.kNormal]);
    P.kInternalEmptyLineHeight:
      Result := ConsumeIdent(Stream, [Kw.kFabricated, Kw.kNone]);
  end;
end;

end.
