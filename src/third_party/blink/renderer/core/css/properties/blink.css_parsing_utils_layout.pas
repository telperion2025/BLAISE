{ blink.css_parsing_utils_layout - reads the values of properties for where
  boxes go: alignment, sizes and grids. After Chromium 150's
  third_party/blink/renderer/core/css/properties/css_parsing_utils.h and .cc.
  Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - anchor() and anchor-size() are not read yet.
  - Grid lanes, which are an experiment, are left out. }
unit blink.css_parsing_utils_layout;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.css_value_keywords, blink.css_tokenizer, blink.css_parser_context, blink.css_value,
  blink.css_primitive_value,
  blink.css_parsing_utils, blink.css_property_names, blink.grid_area;

{ --- alignment }
type
  { words that are good beside start, end, center and their like }
  TPositionWord = (kSelfStartOrEnd, kAnchorCenter, kLeftOrRight);
  TPositionWords = set of TPositionWord;

{ of align-self and its kind }
function ConsumeSelfPositionOverflowPosition(var Stream: TCSSParserTokenStream; More: TPositionWords): TCSSValue;
{ of align-content and justify-content }
function ConsumeContentDistributionOverflowPosition(var Stream: TCSSParserTokenStream; LeftOrRight: Boolean):
  TCSSValue;
function ConsumeJustifyItems(var Stream: TCSSParserTokenStream): TCSSValue;

{ --- sizes }
function ConsumeMarginOrOffset(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless:
  TUnitlessQuirk): TCSSValue;
function ConsumeWidthOrHeight(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless:
  TUnitlessQuirk): TCSSValue;
function ConsumeMaxWidthOrHeight(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless:
  TUnitlessQuirk): TCSSValue;
function ConsumeAspectRatio(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ of contain-intrinsic-width and its kind }
function ConsumeIntrinsicSizeLonghand(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeColumnLength(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeOverflowClipMargin(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ size, in @page }
function ConsumePageSizeProperty(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeDisplay(var Stream: TCSSParserTokenStream): TCSSValue;

{ --- grids }
type
  TTrackListType = (kGridAuto, kGridTemplate, kGridTemplateNoRepeat, kGridTemplateSubgrid);

{ grid-row-start and its kind }
function ConsumeGridLine(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeGridTrackSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
{ the names between brackets are added to LineNames if that is not nil. nil if there are none }
function ConsumeGridLineNames(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsSubgrid: Boolean;
  LineNames: TCSSValueList = nil): TCSSValueList;
function ConsumeGridTrackList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; TrackListType:
  TTrackListType): TCSSValue;
function ConsumeGridTemplatesRowsOrColumns(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
function ConsumeGridAutoFlow(var Stream: TCSSParserTokenStream): TCSSValue;
{ one string of grid-template-areas }
function ParseGridTemplateAreasRow(const Text: UnicodeString; var Areas: TNamedGridAreas; Row: LongInt;
  var ColumnCount: LongInt): Boolean;
function ConsumeGridTemplateAreas(var Stream: TCSSParserTokenStream): TCSSValue;

implementation

uses blink.css_unit_type, blink.css_parser_mode, blink.css_values, blink.css_grid_values, blink.css_markup,
  blink.string_functions, blink.length;

type
  Kw = TCSSValueID;

const
  kNonNegative = TCSSValueRange.kNonNegative;

{ --- alignment }

{ Is the word one of the places that an item can be aligned to? More names those that only some properties know. }
function IsPosition(ID: TCSSValueID; More: TPositionWords): Boolean;
begin
  case ID of
    Kw.kStart, Kw.kEnd, Kw.kCenter, Kw.kFlexStart, Kw.kFlexEnd: Result := True;
    Kw.kSelfStart, Kw.kSelfEnd: Result := TPositionWord.kSelfStartOrEnd in More;
    Kw.kAnchorCenter: Result := TPositionWord.kAnchorCenter in More;
    Kw.kLeft, Kw.kRight: Result := TPositionWord.kLeftOrRight in More;
    else Result := False;
  end;
end;

{ For align-self and its like: a word, a baseline, or a place with safe or unsafe before it. safe means that what is too
  large is aligned to the start, so that nothing of it is cut off. }
function ConsumeSelfPositionOverflowPosition(var Stream: TCSSParserTokenStream; More: TPositionWords): TCSSValue;
var First, Second: TCSSIdentifierValue;
begin
  if PeekedIdentMatches(Stream, [Kw.kAuto, Kw.kNormal, Kw.kStretch]) then Exit(ConsumeIdent(Stream));
  First := ConsumeIdent(Stream, [Kw.kFirst, Kw.kLast]);
  Second := ConsumeIdent(Stream, [Kw.kBaseline]);
  if Second <> nil then
  begin
    { the first baseline is the usual one }
    if (First = nil) or (First.ValueID = Kw.kFirst) then Exit(Second);
    Exit(TCSSValuePair.Create(First, Second, TIdenticalValuesPolicy.kDropIdenticalValues));
  end;
  First := ConsumeIdent(Stream, [Kw.kUnsafe, Kw.kSafe]);
  if not IsPosition(Stream.Peek.Id, More) then Exit(nil);
  Result := ConsumeIdent(Stream);
  if First <> nil then
    Result := TCSSValuePair.Create(First, Result, TIdenticalValuesPolicy.kDropIdenticalValues);
end;

{ For align-content and justify-content, which can also spread the room between the lines or items. }
function ConsumeContentDistributionOverflowPosition(var Stream: TCSSParserTokenStream; LeftOrRight: Boolean):
  TCSSValue;
var State: TCSSParserTokenStream.TState; Overflow: TCSSIdentifierValue; OverflowID: TCSSValueID; More: TPositionWords;

  function Position(ID: TCSSValueID): TCSSValue;
  begin
    Result := TCSSContentDistributionValue.Create(Kw.kInvalid, ID, OverflowID);
  end;

begin
  OverflowID := Kw.kInvalid;
  if ConsumeIdent(Stream, [Kw.kNormal]) <> nil then Exit(Position(Kw.kNormal));
  ConsumeIdent(Stream, [Kw.kFirst]);
  if ConsumeIdent(Stream, [Kw.kBaseline]) <> nil then Exit(Position(Kw.kBaseline));
  if PeekedIdentMatches(Stream, [Kw.kSpaceBetween, Kw.kSpaceAround, Kw.kSpaceEvenly, Kw.kStretch]) then
    Exit(TCSSContentDistributionValue.Create(Stream.ConsumeIncludingWhitespace.Id, Kw.kInvalid, Kw.kInvalid));
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Overflow := ConsumeIdent(Stream, [Kw.kUnsafe, Kw.kSafe]);
  if Overflow <> nil then OverflowID := Overflow.ValueID;
  More := [];
  if LeftOrRight then More := [TPositionWord.kLeftOrRight];
  if IsPosition(Stream.Peek.Id, More) then Exit(Position(Stream.ConsumeIncludingWhitespace.Id));
  Stream.Restore(State);
  Result := nil;
end;

{ legacy is there for <center>: it is inherited together with the word beside it. }
function ConsumeJustifyItems(var Stream: TCSSParserTokenStream): TCSSValue;
var State: TCSSParserTokenStream.TState; Legacy, Position: TCSSValue;
begin
  if Stream.Peek.Id = Kw.kAuto then Exit(nil);
  Stream.EnsureLookAhead;
  State := Stream.Save;
  Legacy := ConsumeIdent(Stream, [Kw.kLegacy]);
  Position := ConsumeIdent(Stream, [Kw.kCenter, Kw.kLeft, Kw.kRight]);
  if Legacy = nil then Legacy := ConsumeIdent(Stream, [Kw.kLegacy]);
  if Legacy <> nil then
  begin
    if Position = nil then Exit(Legacy);
    Exit(TCSSValuePair.Create(Legacy, Position, TIdenticalValuesPolicy.kDropIdenticalValues));
  end;
  Stream.Restore(State);
  Result := ConsumeSelfPositionOverflowPosition(Stream, [TPositionWord.kSelfStartOrEnd, TPositionWord.kLeftOrRight]);
end;

{ --- sizes }

{ Margins, and top, left and so on. They may be negative. }
function ConsumeMarginOrOffset(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless:
  TUnitlessQuirk): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result = nil then Result := ConsumeLengthOrPercent(Stream, Context, TCSSValueRange.kAll, Unitless);
end;

{ Words for sizes that follow from the content or the room around, with their old names. Special is auto or none. }
function ConsumeSizeWord(var Stream: TCSSParserTokenStream; Special: TCSSValueID): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Special, Kw.kWebkitMinContent, Kw.kWebkitMaxContent, Kw.kWebkitFillAvailable,
    Kw.kWebkitFitContent, Kw.kMinContent, Kw.kMaxContent, Kw.kFitContent, Kw.kStretch]);
end;

{ For width, height and their smallest values. }
function ConsumeWidthOrHeight(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless:
  TUnitlessQuirk): TCSSValue;
begin
  Result := ConsumeSizeWord(Stream, Kw.kAuto);
  if Result = nil then
    Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative, Unitless, TAllowCalcSize.kAllowWithAuto);
end;

{ Here none, and not auto, stands for no limit. }
function ConsumeMaxWidthOrHeight(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; Unitless:
  TUnitlessQuirk): TCSSValue;
begin
  Result := ConsumeSizeWord(Stream, Kw.kNone);
  if Result = nil then
    Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative, Unitless, TAllowCalcSize.kAllowWithoutAuto);
end;

{ A ratio such as 16 / 9. With auto a picture keeps its own as soon as it is known. }
function ConsumeAspectRatio(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Auto, Ratio: TCSSValue;
begin
  Auto := ConsumeIdent(Stream, [Kw.kAuto]);
  Ratio := ConsumeRatio(Stream, Context);
  if Ratio = nil then Exit(Auto);
  if Auto = nil then Auto := ConsumeIdent(Stream, [Kw.kAuto]);
  Result := TCSSValueList.SpaceSeparatedOf([Auto, Ratio]);
end;

{ What an element counts as while its content is not looked at. }
function ConsumeIntrinsicSizeLonghand(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Auto: TCSSValue;
begin
  Auto := ConsumeIdent(Stream, [Kw.kAuto]);
  Result := ConsumeLength(Stream, Context, kNonNegative);
  if Result = nil then Result := ConsumeIdent(Stream, [Kw.kNone]);
  if (Result <> nil) and (Auto <> nil) then Result := TCSSValueList.SpaceSeparatedOf([Auto, Result]);
end;

{ A number without a unit is not allowed here even in quirks mode. }
function ConsumeColumnLength(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result = nil then Result := ConsumeLength(Stream, Context.WithMode(kHTMLStandardMode), kNonNegative);
end;

{ How far beyond which box something may still be painted before it is cut off. }
function ConsumeOverflowClipMargin(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Box: TCSSIdentifierValue; Length: TCSSPrimitiveValue; Known: Double;

  function VisualBox: TCSSIdentifierValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kContentBox, Kw.kPaddingBox, Kw.kBorderBox]);
  end;

begin
  if not (Stream.Peek.GetType in [kIdentToken, kDimensionToken]) then Exit(nil);
  Box := VisualBox;
  Length := ConsumeLength(Stream, Context, kNonNegative);
  if Box = nil then Box := VisualBox;
  if (Box = nil) and (Length = nil) then Exit(nil);
  { padding-box is what it is without a word }
  if (Box <> nil) and (Box.ValueID = Kw.kPaddingBox) then
  begin
    Box := nil;
    if Length = nil then Length := TCSSNumericLiteralValue.Create(0, TUnitType.kPixels);
  end
  else if (Box <> nil) and (Length <> nil) and Length.GetValueIfKnown(Known) and (Known = 0) then Length := nil;
  Result := TCSSValueList.SpaceSeparatedOf([Box, Length]);
end;

{ The size of a printed page: lengths, or a size of paper and which way it lies. portrait is the usual way. }
function ConsumePageSizeProperty(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Size, Second: TCSSValue; Orientation: TCSSIdentifierValue;

  function PageSize: TCSSValue;
  begin
    Result := ConsumeIdent(Stream, [Kw.kA3, Kw.kA4, Kw.kA5, Kw.kB4, Kw.kB5, Kw.kJisB5, Kw.kJisB4, Kw.kLedger,
      Kw.kLegal, Kw.kLetter]);
  end;

begin
  if Stream.Peek.Id = Kw.kAuto then Exit(TCSSValueList.SpaceSeparatedOf([ConsumeIdent(Stream)]));
  Size := ConsumeLength(Stream, Context, kNonNegative);
  if Size <> nil then
  begin
    Second := ConsumeLength(Stream, Context, kNonNegative);
    Exit(TCSSValueList.SpaceSeparatedOf([Size, Second]));
  end;
  Size := PageSize;
  Orientation := ConsumeIdent(Stream, [Kw.kPortrait, Kw.kLandscape]);
  if Size = nil then Size := PageSize;
  if (Size = nil) and (Orientation = nil) then Exit(nil);
  if (Size <> nil) and (Orientation <> nil) and (Orientation.ValueID = Kw.kPortrait) then Orientation := nil;
  Result := TCSSValueList.SpaceSeparatedOf([Size, Orientation]);
end;

{ The next three depend on the order of the words in the enumeration, as the original does. This is how the box behaves
  to what is around it. }
function IsDisplayOutside(ID: TCSSValueID): Boolean;
begin
  Result := (ID >= Kw.kInline) and (ID <= Kw.kBlock);
end;

{ How it lays out what is in it. }
function IsDisplayInside(ID: TCSSValueID): Boolean;
begin
  Result := (ID >= Kw.kFlowRoot) and (ID < Kw.kGridLanes) or (ID = Kw.kMath) or (ID = Kw.kRuby);
end;

{ Words that are a whole value. }
function IsDisplayAlone(ID: TCSSValueID): Boolean;
begin
  Result := (ID = Kw.kNone) or (ID = Kw.kContents) or (ID = Kw.kListItem) or IsDisplayOutside(ID) or IsDisplayInside(
    ID) or
    (ID >= Kw.kTableRowGroup) and (ID <= Kw.kRubyText) or
    (ID >= Kw.kInlineBlock) and (ID <= Kw.kWebkitInlineFlex) and (ID <> Kw.kInlineGridLanes);
end;

{ "inline flow-root list-item". What has a short word becomes that }
function DisplayOfWords(First: TCSSValueID; var Stream: TCSSParserTokenStream): TCSSValue;
var Outside, Inside, ID: TCSSValueID; ListItem: Boolean; Count: LongInt; List: TCSSValueList;

  procedure Add(ID: TCSSValueID);
  begin
    if ID <> Kw.kInvalid then List.Append(TCSSIdentifierValue.Create(ID));
  end;

begin
  Result := nil;
  Outside := Kw.kInvalid;
  Inside := Kw.kInvalid;
  ListItem := False;
  ID := First;
  Count := 1;
  repeat
    if (Outside = Kw.kInvalid) and IsDisplayOutside(ID) then Outside := ID
    else if (Inside = Kw.kInvalid) and IsDisplayInside(ID) then Inside := ID
    else if not ListItem and (ID = Kw.kListItem) then ListItem := True
    else Exit;
    if (Count = 3) or (Stream.Peek.Id = Kw.kInvalid) then Break;
    ID := Stream.ConsumeIncludingWhitespace.Id;
    Inc(Count);
  until False;
  if ListItem and not IdentMatches(Inside, [Kw.kInvalid, Kw.kFlow, Kw.kFlowRoot]) then Exit;
  case Inside of
    Kw.kFlow:
      if (Outside <> Kw.kInvalid) or ListItem then Inside := Kw.kInvalid;
    Kw.kFlex, Kw.kFlowRoot, Kw.kGrid, Kw.kTable:
      if (Outside = Kw.kInline) and not ListItem then
      begin
        Outside := Kw.kInvalid;
        case Inside of
          Kw.kFlex: Inside := Kw.kInlineFlex;
          Kw.kFlowRoot: Inside := Kw.kInlineBlock;
          Kw.kGrid: Inside := Kw.kInlineGrid;
          else Inside := Kw.kInlineTable;
        end;
      end
      else if Outside = Kw.kBlock then Outside := Kw.kInvalid;
    Kw.kMath, Kw.kRuby:
      if Outside = Kw.kInline then Outside := Kw.kInvalid;
  end;
  if ListItem and (Outside = Kw.kBlock) then Outside := Kw.kInvalid;
  List := TCSSValueList.CreateSpaceSeparated;
  Add(Outside);
  Add(Inside);
  if ListItem then Add(Kw.kListItem);
  if List.Count = 1 then Result := List[0] else Result := List;
end;

{ The value of display. Most are a single word. }
function ConsumeDisplay(var Stream: TCSSParserTokenStream): TCSSValue;
var ID: TCSSValueID;
begin
  ID := Stream.Peek.Id;
  if ID = Kw.kInvalid then Exit(nil);
  Stream.ConsumeIncludingWhitespace;
  if Stream.Peek.Id <> Kw.kInvalid then Exit(DisplayOfWords(ID, Stream));
  if ID = Kw.kFlow then Result := TCSSIdentifierValue.Create(Kw.kBlock)
  else if IsDisplayAlone(ID) then Result := TCSSIdentifierValue.Create(ID)
  else Result := nil;
end;

{ --- grids }

{ A name that cannot be taken for one of the words used here. }
function ConsumeCustomIdentForGridLine(var Stream: TCSSParserTokenStream): TCSSCustomIdentValue;
begin
  Result := ConsumeCustomIdent(Stream, [Kw.kAuto, Kw.kSpan]);
end;

{ A line of a grid: a number, a name, both, or span with either of them. }
function ConsumeGridLine(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var State: TCSSParserTokenStream.TState; Span, Count: TCSSPrimitiveValue; SpanWord: TCSSValue; Name:
  TCSSCustomIdentValue; Known: Double;

  { In any order, and either may be missing. }
  procedure CountAndName(Minimum: Double);
  begin
    Count := nil;
    Name := nil;
    repeat
      if Count = nil then
      begin
        Count := ConsumeInteger(Stream, Context, Minimum);
        if Count <> nil then Continue;
      end;
      if Name = nil then
      begin
        Name := ConsumeCustomIdentForGridLine(Stream);
        if Name <> nil then Continue;
      end;
      Break;
    until Stream.AtEnd;
  end;

  function IsCount(N: Double): Boolean;
  begin
    Result := (Count <> nil) and Count.GetValueIfKnown(Known) and (Known = N);
  end;

begin
  Result := ConsumeIdent(Stream, [Kw.kAuto]);
  if Result <> nil then Exit;
  Stream.EnsureLookAhead;
  State := Stream.Save;
  SpanWord := ConsumeIdent(Stream, [Kw.kSpan]);
  CountAndName(1);
  if SpanWord = nil then SpanWord := ConsumeIdent(Stream, [Kw.kSpan]);
  if SpanWord <> nil then
  begin
    if (Count = nil) and (Name = nil) then
    begin
      Stream.Restore(State);
      Exit(nil);
    end;
    Span := Count;
    if IsCount(1) and (Name <> nil) then Span := nil;
    Exit(TCSSValueList.SpaceSeparatedOf([SpanWord, Span, Name]));
  end;
  Stream.Restore(State);
  CountAndName(-1e308);
  { Lines count from 1, or from -1 at the other end. There is no line 0. }
  if (Count <> nil) and not IsCount(0) then Exit(TCSSValueList.SpaceSeparatedOf([Count, Name]));
  if Count = nil then Result := Name;
  if Result = nil then Stream.Restore(State);
end;

{ One size of a track. 1fr is a share of the room that is left. }
function ConsumeGridBreadth(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  Result := ConsumeIdent(Stream, [Kw.kAuto, Kw.kMinContent, Kw.kMaxContent]);
  if Result <> nil then Exit;
  if (Stream.Peek.GetType = kDimensionToken) and (Stream.Peek.GetUnitType = TUnitType.kFlex) then
  begin
    if Stream.Peek.NumericValue < 0 then Exit(nil);
    Exit(TCSSNumericLiteralValue.Create(Stream.ConsumeIncludingWhitespace.NumericValue, TUnitType.kFlex));
  end;
  Result := ConsumeLengthOrPercent(Stream, Context, kNonNegative);
end;

{ is it neither a flexible size nor one of the content? }
function IsBreadthFixed(Value: TCSSValue): Boolean;
begin
  if Value is TCSSIdentifierValue then Exit(False);
  if Value is TCSSFunctionValue then Exit(TCSSFunctionValue(Value).FunctionType <> Kw.kFitContent);
  Result := not ((Value is TCSSPrimitiveValue) and TCSSPrimitiveValue(Value).IsFlex);
end;

{ With minmax() one fixed limit is enough to know how often a track fits. }
function IsTrackFixed(Value: TCSSValue): Boolean;
var Limits: TCSSFunctionValue;
begin
  if not (Value is TCSSFunctionValue) then Exit(IsBreadthFixed(Value));
  Limits := TCSSFunctionValue(Value);
  if Limits.FunctionType = Kw.kFitContent then Exit(False);
  Result := IsBreadthFixed(Limits[0]) or IsBreadthFixed(Limits[1]);
end;

{ A size, minmax(least, most) or fit-content(limit). The least cannot be a share. }
function ConsumeGridTrackSize(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; ID: TCSSValueID; First, Second: TCSSValue; Track:
  TCSSFunctionValue;
begin
  ID := Stream.Peek.FunctionId;
  if (ID <> Kw.kMinmax) and (ID <> Kw.kFitContent) then Exit(ConsumeGridBreadth(Stream, Context));
  Result := nil;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Second := nil;
  if ID = Kw.kFitContent then First := ConsumeLengthOrPercent(Stream, Context, kNonNegative, TUnitlessQuirk.kAllow)
  else
  begin
    First := ConsumeGridBreadth(Stream, Context);
    if (First is TCSSPrimitiveValue) and TCSSPrimitiveValue(First).IsFlex or
      not ConsumeCommaIncludingWhitespace(Stream) then Exit;
    Second := ConsumeGridBreadth(Stream, Context);
    if Second = nil then Exit;
  end;
  if (First = nil) or not Guard.Release then Exit;
  Track := TCSSFunctionValue.Create(ID);
  Track.Append(First);
  if Second <> nil then Track.Append(Second);
  Guard.Leave;
  Stream.ConsumeWhitespace;
  Result := Track;
end;

{ Names in square brackets. LineNames: a list to which they are added, or nil for a new one. }
function ConsumeGridLineNames(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsSubgrid: Boolean;
  LineNames: TCSSValueList): TCSSValueList;
var Guard: TCSSParserTokenStream.TRestoringBlockGuard; Name: TCSSValue;
begin
  if Stream.Peek.GetType <> kLeftBracketToken then Exit(nil);
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Result := LineNames;
  if Result = nil then Result := TCSSBracketedValueList.Create;
  repeat
    Name := ConsumeCustomIdentForGridLine(Stream);
    if Name <> nil then Result.Append(Name);
  until Name = nil;
  if not Guard.Release then Exit(nil);
  Guard.Leave;
  Stream.ConsumeWhitespace;
  { no names are as nothing, but a subgrid counts its lines so }
  if not IsSubgrid and (Result.Count = 0) then Result := nil;
end;

{ The same, added to Values if there are any. }
function AppendLineNames(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsSubgrid: Boolean; Values:
  TCSSValueList): Boolean;
var Names: TCSSValueList;
begin
  Names := ConsumeGridLineNames(Stream, Context, IsSubgrid);
  Result := Names <> nil;
  if Result then Values.Append(Names);
end;

{ repeat(). AllFixed becomes False if there is a track whose size depends on what is in it }
function ConsumeTrackRepeat(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; IsSubgrid: Boolean; List:
  TCSSValueList; out IsAuto: Boolean; var AllFixed: Boolean): Boolean;
var Guard: TCSSParserTokenStream.TBlockGuard; Repeated, Finished: TCSSValueList; Repetition: TCSSPrimitiveValue;
  Track: TCSSValue; Count: LongInt; I: SizeInt;
begin
  Result := False;
  Guard.Enter(Stream);
  Stream.ConsumeWhitespace;
  Repetition := nil;
  IsAuto := PeekedIdentMatches(Stream, [Kw.kAutoFill, Kw.kAutoFit]);
  if IsSubgrid and (Stream.Peek.Id = Kw.kAutoFit) then Exit;
  if IsAuto then Repeated := TCSSGridAutoRepeatValue.Create(Stream.ConsumeIncludingWhitespace.Id)
  else
  begin
    Repetition := ConsumePositiveInteger(Stream, Context);
    if Repetition = nil then Exit;
    Repeated := TCSSValueList.CreateSpaceSeparated;
  end;
  if not ConsumeCommaIncludingWhitespace(Stream) then Exit;
  { of tracks, but in a subgrid of names of lines }
  Count := 0;
  if AppendLineNames(Stream, Context, IsSubgrid, Repeated) and IsSubgrid then Count := 1;
  while not Stream.AtEnd do
  begin
    if IsSubgrid then
    begin
      if (Count = 0) or not AppendLineNames(Stream, Context, True, Repeated) then Exit;
    end
    else
    begin
      Track := ConsumeGridTrackSize(Stream, Context);
      if Track = nil then Exit;
      AllFixed := AllFixed and IsTrackFixed(Track);
      Repeated.Append(Track);
      AppendLineNames(Stream, Context, False, Repeated);
    end;
    Inc(Count);
  end;
  if Count = 0 then Exit;
  if IsAuto then List.Append(Repeated)
  else
  begin
    { A page cannot ask for millions of tracks. The number is cut so that all of them stay below a limit. }
    Finished := TCSSGridIntegerRepeatValue.Create(Repetition, kGridMaxTracks div Count);
    for I := 0 to Repeated.Count - 1 do Finished.Append(Repeated[I]);
    List.Append(Finished);
  end;
  Result := True;
end;

{ Sizes of tracks and names of the lines between them. TrackListType says whether names and repeat() are allowed. }
function ConsumeGridTrackList(var Stream: TCSSParserTokenStream; Context: TCSSParserContext; TrackListType:
  TTrackListType): TCSSValue;
var Values: TCSSValueList; Track: TCSSValue; IsSubgrid, NamesAreAllowed, IsAuto, SeenAuto, AllFixed, HasNames:
  Boolean;

  function IsFinished: Boolean;
  begin
    Result := Stream.AtEnd or (Stream.Peek.GetType = kDelimiterToken);
  end;

begin
  Result := nil;
  NamesAreAllowed := TrackListType <> TTrackListType.kGridAuto;
  if not NamesAreAllowed and (Stream.Peek.GetType = kLeftBracketToken) then Exit;
  IsSubgrid := TrackListType = TTrackListType.kGridTemplateSubgrid;
  Values := TCSSValueList.CreateSpaceSeparated;
  if IsSubgrid then
  begin
    if Stream.Peek.Id <> Kw.kSubgrid then Exit;
    Values.Append(ConsumeIdent(Stream));
  end;
  AppendLineNames(Stream, Context, IsSubgrid, Values);
  SeenAuto := False;
  AllFixed := True;
  repeat
    if Stream.Peek.FunctionId = Kw.kRepeat then
    begin
      if (TrackListType in [TTrackListType.kGridAuto, TTrackListType.kGridTemplateNoRepeat]) or
        not ConsumeTrackRepeat(Stream, Context, IsSubgrid, Values, IsAuto, AllFixed) then Exit;
      Stream.ConsumeWhitespace;
      if IsAuto and SeenAuto then Exit;
      SeenAuto := SeenAuto or IsAuto;
    end
    else
    begin
      Track := ConsumeGridTrackSize(Stream, Context);
      if (Track <> nil) = IsSubgrid then Exit;
      if Track <> nil then
      begin
        AllFixed := AllFixed and IsTrackFixed(Track);
        Values.Append(Track);
      end;
    end;
    { how often would it be repeated, if the sizes are not known? }
    if SeenAuto and not AllFixed then Exit;
    if not NamesAreAllowed and (Stream.Peek.GetType = kLeftBracketToken) then Exit;
    HasNames := AppendLineNames(Stream, Context, IsSubgrid, Values);
    if IsSubgrid and not HasNames and (Stream.Peek.FunctionId <> Kw.kRepeat) then
    begin
      if IsFinished then Result := Values;
      Exit;
    end;
  until IsFinished;
  Result := Values;
end;

{ grid-template-rows and grid-template-columns. }
function ConsumeGridTemplatesRowsOrColumns(var Stream: TCSSParserTokenStream; Context: TCSSParserContext): TCSSValue;
begin
  case Stream.Peek.Id of
    Kw.kNone: Result := ConsumeIdent(Stream);
    Kw.kSubgrid: Result := ConsumeGridTrackList(Stream, Context, TTrackListType.kGridTemplateSubgrid);
    else Result := ConsumeGridTrackList(Stream, Context, TTrackListType.kGridTemplate);
  end;
end;

{ In which direction a grid is filled, and whether holes are filled later. row is not kept beside dense. }
function ConsumeGridAutoFlow(var Stream: TCSSParserTokenStream): TCSSValue;
var Direction: TCSSIdentifierValue; Dense: TCSSValue;
begin
  Direction := ConsumeIdent(Stream, [Kw.kRow, Kw.kColumn]);
  Dense := ConsumeIdent(Stream, [Kw.kDense]);
  if Direction = nil then Direction := ConsumeIdent(Stream, [Kw.kRow, Kw.kColumn]);
  if (Direction = nil) and (Dense = nil) then Exit(nil);
  if (Dense <> nil) and (Direction <> nil) and (Direction.ValueID = Kw.kRow) then Direction := nil;
  Result := TCSSValueList.SpaceSeparatedOf([Direction, Dense]);
end;

{ '.' and '...' are cells without a name, and come back as '.' }
function ColumnNames(const Text: UnicodeString; out Names: TArray<UnicodeString>): Boolean;
var Name: UnicodeString; C: WideChar;

  { A name is over: put it into the list. }
  procedure Finish;
  begin
    if Name <> '' then Insert(Name, Names, Length(Names));
    Name := '';
  end;

begin
  Names := nil;
  Name := '';
  for C in Text do
  begin
    if IsHTMLSpace(C) then
    begin
      Finish;
      Continue;
    end;
    if C = '.' then
    begin
      if Name = '.' then Continue;
      Finish;
    end
    else
    begin
      if not IsNameCodePoint(C) then Exit(False);
      if Name = '.' then Finish;
    end;
    Name := Name + C;
  end;
  Finish;
  Result := True;
end;

{ One string of grid-template-areas, which describes one row. Every name must fill a rectangle over all the rows, and
  every row must have as many cells as the first. False if not. }
function ParseGridTemplateAreasRow(const Text: UnicodeString; var Areas: TNamedGridAreas; Row: LongInt;
  var ColumnCount: LongInt): Boolean;
var Names: TArray<UnicodeString>; Column, Next, I: LongInt; New: TNamedGridArea;
begin
  Result := False;
  if not ColumnNames(Text, Names) or (Length(Names) = 0) then Exit;
  if Row = 0 then ColumnCount := Length(Names)
  else if ColumnCount <> Length(Names) then Exit;
  Next := 0;
  while Next < ColumnCount do
  begin
    Column := Next;
    while (Next < ColumnCount) and (Names[Next] = Names[Column]) do Inc(Next);
    if Names[Column] = '.' then Continue;
    I := 0;
    while (I < Length(Areas)) and (Areas[I].Name <> Names[Column]) do Inc(I);
    New.Name := Names[Column];
    New.Area := TGridArea.Create(TGridSpan.TranslatedDefinite(Row, Row + 1), TGridSpan.TranslatedDefinite(Column,
      Next));
    if I = Length(Areas) then Insert(New, Areas, I)
    else
    begin
      { each area is a rectangle }
      if (Areas[I].Area.Rows.EndLine <> Row) or not (Areas[I].Area.Columns = New.Area.Columns) then Exit;
      Areas[I].Area.Rows := TGridSpan.TranslatedDefinite(Areas[I].Area.Rows.StartLine, Row + 1);
    end;
  end;
  Result := True;
end;

{ All rows, one string each. }
function ConsumeGridTemplateAreas(var Stream: TCSSParserTokenStream): TCSSValue;
var Areas: TNamedGridAreas; RowCount, ColumnCount: LongInt;
begin
  Result := ConsumeIdent(Stream, [Kw.kNone]);
  if Result <> nil then Exit;
  Areas := nil;
  RowCount := 0;
  ColumnCount := 0;
  while Stream.Peek.GetType = kStringToken do
  begin
    if not ParseGridTemplateAreasRow(Stream.ConsumeIncludingWhitespace.Value.ToString, Areas, RowCount,
      ColumnCount) then
      Exit(nil);
    Inc(RowCount);
  end;
  if RowCount > 0 then Result := TCSSGridTemplateAreasValue.Create(Areas, RowCount, ColumnCount);
end;

end.
