{ blink.inline_item - all that stands in the lines of a block, in one row: pieces of text, beginnings and ends of
  inlines, boxes. After Chromium 150's third_party/blink/renderer/core/layout/inline/inline_item.*,
  inline_items_data.*, inline_node_data.h and inline_item_text_index.h. Copyright 2016 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Nothing for ruby, text in SVG, and upright digits in vertical text yet.
  - Pieces of one script are kept for all of the text, and not with the items. }
unit blink.inline_item;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  icu.ubidi, blink.heap, blink.text_direction, blink.computed_style, blink.layout_object, blink.constraint_space,
  blink.layout_result, blink.run_segmenter, blink.shape_result, blink.font, blink.svg_text_data;

type
  { kControl: a line feed, tab or place where a line may end. The markers of lists that are before the content have a
    kind
    of their own }
  TInlineItemType = (kText, kControl, kAtomicInline, kBlockInInline, kOpenTag, kCloseTag, kFloating,
    kOutOfFlowPositioned, kInitialLetterBox, kListMarker, kBidiControl);
  { what comes of a space after it. kCollapsed: it had a space at the end that does not count }
  TCollapseType = (kNotCollapsible, kOpaqueToCollapsing, kCollapsible, kCollapsed);

  { a piece of the row }
  TInlineItem = class(TGarbageCollected)
  private
    { set once, when it is made }
    FItemType: TInlineItemType;
    FBidiLevel: UBiDiLevel;
    { of the text in it }
    function GetDirection: TTextDirection; inline;
    procedure SetBidiLevel(Value: UBiDiLevel);
  public
    { from 0, of the text of all lines }
    StartOffset, EndOffset: LongInt;
    LayoutObject: TLayoutObject;
    { only of text }
    ShapeResult: TShapeResult;
    { its place among all items }
    Index: LongInt;
    { a line feed, a tab, or usual text }
    TextType: TTextItemType;
    { the style of the first line, or the usual one }
    StyleVariant: TStyleVariant;
    { are there spaces at its end that go away with the next ones? }
    EndCollapseType: TCollapseType;
    { the space there was a line feed }
    IsEndCollapsibleNewline: Boolean;
    { without it the line would be as high }
    IsEmptyItem: Boolean;
    { it does not make a line, as a float }
    IsBlockLevel: Boolean;
    { only a place to end the line, that is not in the document }
    IsGeneratedForLineBreak: Boolean;
    constructor Create(AType: TInlineItemType; AStart, AnEnd: LongInt; Box: TLayoutObject);
    { shares the letters with the other one }
    constructor CreateCopy(Source: TInlineItem);
    procedure Trace(Visitor: TVisitor); override;
    { in characters }
    function Length: LongInt; inline;
    { for the first line that of ::first-line }
    function Style: TComputedStyle;
    { of letters in an svg it is as large as they are on the screen }
    function Font: TFont;
    { a line feed that counts }
    function IsForcedLineBreak: Boolean; inline;
    { it is taken out of the text }
    function IsFloatingOrOutOfFlow: Boolean; inline;
    { to letters on both sides it is as if it were not there }
    function IsOpaqueForTextProcessing: Boolean;
    { only one space, that may go away }
    function IsCollapsibleSpaceOnly: Boolean;
    { an <img> or the like }
    function IsImage: Boolean;
    { an inline that is drawn or moves others }
    function ShouldCreateBoxFragment: Boolean;
    { this forgets the letters }
    procedure SetOffset(AStart, AnEnd: LongInt);
    property ItemType: TInlineItemType read FItemType;
    property BidiLevel: UBiDiLevel read FBidiLevel write SetBidiLevel;
    property Direction: TTextDirection read GetDirection;
  end;
  TInlineItems = TArray<TInlineItem>;

  { the text of a block and what stands in it }
  TInlineItemsData = class(TGarbageCollected)
  public
    Text: UnicodeString;
    Items: TInlineItems;
    { pieces of the text in one script }
    Segments: TRunSegmenterRanges;
    procedure Trace(Visitor: TVisitor); override;
    { gives every item its place in the list }
    procedure UpdateIndex;
    { inlines that are open before the item at EndIndex, the outermost first }
    function OpenTagItems(EndIndex: LongInt): TInlineItems;
  end;

  { of a block with lines }
  TInlineNodeData = class(TInlineItemsData)
  public
    { is there any text from right to left? }
    IsBidiEnabled: Boolean;
    { the direction of the paragraph }
    BaseDirection: TTextDirection;
    { so that the search for them can be left out }
    HasFloats, HasOutOfFlow, HasInitialLetterBox: Boolean;
    { only floats and such: no lines }
    IsBlockLevel: Boolean;
    { text-wrap: balance and pretty make no sense }
    IsBisectLineBreakDisabled, IsScoreLineBreakDisabled: Boolean;
    { with the style of ::first-line. nil if there is none }
    FirstLineData: TInlineItemsData;
    { of a text in an svg }
    SVG: TSVGInlineNodeData;
    { the data of the first line is reached from here }
    procedure Trace(Visitor: TVisitor); override;
    { what is right for that line }
    function DataFor(IsFirstLine: Boolean): TInlineItemsData;
  end;

function DirectionFromLevel(Level: UBiDiLevel): TTextDirection; inline;
{ nothing if it is empty }
procedure AddRange(var Ranges: TRunSegmenterRanges; const Range: TRunSegmenterRange);
{ those from Start to End_ }
function SegmentsWithin(const Segments: TRunSegmenterRanges; Start, End_: LongInt): TRunSegmenterRanges;

implementation

uses blink.length, blink.writing_mode, blink.layout_geometry, blink.layout_style;

function DirectionFromLevel(Level: UBiDiLevel): TTextDirection;
begin
  { odd levels run from right to left }
  if Odd(Level) then
    Result := TTextDirection.kRtl
  else
    Result := TTextDirection.kLtr;
end;

procedure AddRange(var Ranges: TRunSegmenterRanges; const Range: TRunSegmenterRange);
begin
  if Range.Start < Range.End_ then
    Insert(Range, Ranges, Length(Ranges));
end;

function SegmentsWithin(const Segments: TRunSegmenterRanges; Start, End_: LongInt): TRunSegmenterRanges;
var
  I: SizeInt;
  Range: TRunSegmenterRange;
begin
  Result := nil;
  { the pieces at both ends are cut }
  for I := 0 to High(Segments) do
  begin
    Range := Segments[I];
    if Range.Start < Start then
      Range.Start := Start;
    if Range.End_ > End_ then
      Range.End_ := End_;
    AddRange(Result, Range);
  end;
end;

{ in quirks mode margins do not make a line where there is none }
function IsInlineBoxSideEmpty(Item: TInlineItem; Side: TLogicalDirection): Boolean;
var
  Style: TComputedStyle;
  Borders: TBoxStrut;
begin
  { the side is that of the inline's own text direction }
  Style := Item.Style;
  Borders := ToLogicalStrut(Style.UsedBorderWidths, Style.GetWritingDirection);
  if Side = TLogicalDirection.kInlineStart then
    Result := Borders.InlineStart.IsZero
  else
    Result := Borders.InlineEnd.IsZero;
  Result := Result and Style.LogicalPadding(Side).IsZero and
    (Style.MarginsFor(Style.GetWritingDirection, Side).IsZero or
    not Item.LayoutObject.View.Document.InNoQuirksMode);
end;

{ TInlineItem }

constructor TInlineItem.Create(AType: TInlineItemType; AStart, AnEnd: LongInt; Box: TLayoutObject);
begin
  FItemType := AType;
  StartOffset := AStart;
  EndOffset := AnEnd;
  LayoutObject := Box;
  { whether it makes a line although there is no text in it }
  case AType of
    TInlineItemType.kOpenTag: IsEmptyItem := IsInlineBoxSideEmpty(Self, TLogicalDirection.kInlineStart);
    TInlineItemType.kCloseTag: IsEmptyItem := IsInlineBoxSideEmpty(Self, TLogicalDirection.kInlineEnd);
    TInlineItemType.kFloating, TInlineItemType.kOutOfFlowPositioned:
      begin
        { taken out of the flow }
        IsBlockLevel := True;
        IsEmptyItem := True;
      end;
    { these are not seen }
    TInlineItemType.kListMarker, TInlineItemType.kBidiControl: IsEmptyItem := True;
  end;
end;

constructor TInlineItem.CreateCopy(Source: TInlineItem);
begin
  FItemType := Source.FItemType;
  FBidiLevel := Source.FBidiLevel;
  StartOffset := Source.StartOffset;
  EndOffset := Source.EndOffset;
  LayoutObject := Source.LayoutObject;
  ShapeResult := Source.ShapeResult;
  Index := Source.Index;
  TextType := Source.TextType;
  StyleVariant := Source.StyleVariant;
  EndCollapseType := Source.EndCollapseType;
  IsEndCollapsibleNewline := Source.IsEndCollapsibleNewline;
  IsEmptyItem := Source.IsEmptyItem;
  IsBlockLevel := Source.IsBlockLevel;
  IsGeneratedForLineBreak := Source.IsGeneratedForLineBreak;
end;

procedure TInlineItem.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(LayoutObject);
  Visitor.Trace(ShapeResult);
end;

function TInlineItem.Length: LongInt;
begin
  Result := EndOffset - StartOffset;
end;

function TInlineItem.GetDirection: TTextDirection;
begin
  Result := DirectionFromLevel(FBidiLevel);
end;

procedure TInlineItem.SetBidiLevel(Value: UBiDiLevel);
begin
  { letters are shaped for one direction, so they must be shaped again }
  if Odd(Value) <> Odd(FBidiLevel) then
    ShapeResult := nil;
  FBidiLevel := Value;
end;

function TInlineItem.Style: TComputedStyle;
begin
  { always asked of the object, as its style may change }
  Result := LayoutObject.StyleFor(StyleVariant = TStyleVariant.kFirstLine);
end;

function TInlineItem.Font: TFont;
begin
  { in an svg the object has a font of its own }
  Result := LayoutObject.FontOf(Style);
end;

function TInlineItem.IsForcedLineBreak: Boolean;
begin
  Result := TextType = TTextItemType.kForcedLineBreak;
end;

function TInlineItem.IsFloatingOrOutOfFlow: Boolean;
begin
  Result := FItemType in [TInlineItemType.kFloating, TInlineItemType.kOutOfFlowPositioned];
end;

function TInlineItem.IsOpaqueForTextProcessing: Boolean;
begin
  Result := (Length = 0) or IsFloatingOrOutOfFlow;
end;

function TInlineItem.IsCollapsibleSpaceOnly: Boolean;
begin
  Result := (FItemType = TInlineItemType.kText) and (EndCollapseType = TCollapseType.kCollapsible) and (Length = 1);
end;

function TInlineItem.IsImage: Boolean;
begin
  Result := LayoutObject is TLayoutImage;
end;

function TInlineItem.ShouldCreateBoxFragment: Boolean;
begin
  Result := (FItemType in [TInlineItemType.kOpenTag, TInlineItemType.kCloseTag]) and
    TLayoutInline(LayoutObject).ShouldCreateBoxFragment;
end;

{ the letters no longer belong to this text }
procedure TInlineItem.SetOffset(AStart, AnEnd: LongInt);
begin
  StartOffset := AStart;
  EndOffset := AnEnd;
  ShapeResult := nil;
end;

{ TInlineItemsData }

procedure TInlineItemsData.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  for I := 0 to High(Items) do
    Visitor.Trace(Items[I]);
end;

procedure TInlineItemsData.UpdateIndex;
var
  I: SizeInt;
begin
  for I := 0 to High(Items) do
    Items[I].Index := I;
end;

function TInlineItemsData.OpenTagItems(EndIndex: LongInt): TInlineItems;
var
  I: SizeInt;
begin
  Result := nil;
  { a stack: a tag that ends takes the last one away }
  for I := 0 to EndIndex - 1 do
    case Items[I].ItemType of
      TInlineItemType.kOpenTag: Insert(Items[I], Result, System.Length(Result));
      TInlineItemType.kCloseTag: SetLength(Result, System.Length(Result) - 1);
    end;
end;

{ TInlineNodeData }

procedure TInlineNodeData.Trace(Visitor: TVisitor);
begin
  inherited;
  Visitor.Trace(FirstLineData);
  Visitor.Trace(SVG);
end;

function TInlineNodeData.DataFor(IsFirstLine: Boolean): TInlineItemsData;
begin
  { without ::first-line there is only one }
  if IsFirstLine and (FirstLineData <> nil) then
    Result := FirstLineData
  else
    Result := Self;
end;

end.
