{ blink.line_info - what is in one line: the items, and how far each of them goes. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/line_info.*, inline_item_result.* and hyphen_result.*. Copyright 2016
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Nothing for ruby and text-fit yet. }
unit blink.line_info;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.text_direction, blink.css_value_keywords, blink.computed_style,
  blink.shape_result,
  blink.layout_geometry, blink.exclusion_space, blink.layout_object, blink.layout_result, blink.floats_utils,
  blink.inline_item;

type
  { an item, or a part of a text, in a line }
  TInlineItemResult = class(TGarbageCollected)
  public
    Item: TInlineItem;
    { its place in the items of the block }
    ItemIndex: LongInt;
    { the part of the text that is in this line }
    StartOffset, EndOffset: LongInt;
    { with margins }
    InlineSize: TLayoutUnit;
    { from text-align: justify }
    SpacingBefore: TLayoutUnit;
    { nil for items without text, and in the search for the smallest width }
    ShapeResult: TShapeResultView;
    { nil if there is none. It may be there without being used, see IsHyphenated }
    Hyphen: TShapeResult;
    { what is drawn, as the style may say }
    HyphenText: UnicodeString;
    { of an atomic inline }
    LayoutResult: TLayoutResult;
    { of a float that has its place }
    HasPositionedFloat: Boolean;
    PositionedFloat: TPositionedFloat;
    { what room there was, if the line must go back before it }
    ExclusionSpaceBeforeFloat: TExclusionSpace;
    { of atomic inlines, and of open tags }
    Margins, Borders, Padding: TLineBoxStrut;

    { can the line end within it or after it? }
    MayBreakInside, CanBreakAfter: Boolean;
    { spaces that hang over, and spaces that take the direction of the block }
    HasOnlyPreWrapTrailingSpaces, HasOnlyBidiTrailingSpaces: Boolean;
    { overflow-wrap: words may be cut if they are too long }
    BreakAnywhereIfOverflow: Boolean;
    { something up to here makes this a line }
    ShouldCreateLineBox: Boolean;
    { floats up to here go below this line }
    HasUnpositionedFloats: Boolean;
    { the hyphen is seen }
    IsHyphenated: Boolean;
    constructor Create(AnItem: TInlineItem; Index, Start, End_: LongInt);
    { all fields }
    procedure Assign(Other: TInlineItemResult);
    procedure Trace(Visitor: TVisitor); override;
    function Length: LongInt; inline;
    { its beginning and end as places in the items }
    function Start: TInlineItemTextIndex; inline;
    function End_: TInlineItemTextIndex; inline;
    function IsEmptyText: Boolean;
    { the hyphen must be there before its width is asked for }
    procedure ShapeHyphen;
    function HyphenInlineSize: TLayoutUnit;
  end;
  TInlineItemResults = TArray<TInlineItemResult>;

  { all that is known of a line before anything has a place }
  TLineInfo = class(TGarbageCollected)
  private
    FNeedsAccurateEndPosition: Boolean;
    { with and without the spaces that hang over }
    FWidth, FHangWidth: TLayoutUnit;
    FAllowHang: Boolean;
    { text-align, or text-align-last }
    function TextAlignFor(LastLine: Boolean): TCSSValueID;
    function ComputeNeedsAccurateEndPosition: Boolean;
    { EndOffset: the text before these spaces }
    function ComputeTrailingSpaceWidth(out EndOffset: LongInt): TLayoutUnit;
    function GetWidth: TLayoutUnit;
  public
    ItemsData: TInlineItemsData;
    { that of ::first-line in the first one }
    LineStyle: TComputedStyle;
    Results: TInlineItemResults;
    { the left upper side of the line }
    BfcOffset: TBfcOffset;
    { where the next line begins. nil after the last one }
    BreakToken: TInlineBreakToken;
    { of the block that is alone in this line }
    BlockInInlineResult: TLayoutResult;
    { how much room there was, and text-indent }
    AvailableWidth, TextIndent: TLayoutUnit;
    { for initial-letter: how far the text is below the top, or the letter above it }
    InitialLetterBlockStartAdjustment, InitialLetterBoxBlockSize: TLayoutUnit;
    Start: TInlineItemTextIndex;
    { the first item that is not in the line }
    EndItemIndex: LongInt;
    { text-align: justify looks only at the text before it }
    EndOffsetForJustify: LongInt;
    { left, right, center, justify, start or end }
    TextAlign: TCSSValueID;
    BaseDirection: TTextDirection;
    IsFirstFormattedLine, IsStartOfParagraph, UseFirstLineStyle, IsLastLine, HasForcedBreak: Boolean;
    { there is nothing in it that makes it a line }
    IsEmptyLine: Boolean;
    { such as an item of a list, that has a height all the same }
    HasLineEvenIfEmpty: Boolean;
    { one block, and nothing else }
    IsBlockInInline: Boolean;
    { it is longer than its room }
    HasOverflow: Boolean;
    { with white-space: pre-wrap }
    HasTrailingSpaces: Boolean;
    { all but IsFirstFormattedLine }
    procedure Reset;
    procedure Trace(Visitor: TVisitor); override;
    procedure SetLineStyle(Block: TLayoutBlockFlow; Data: TInlineItemsData; AUseFirstLineStyle: Boolean);
    procedure SetWidth(const AnAvailableWidth, AWidth: TLayoutUnit);
    { and how far spaces at the end hang over }
    procedure UpdateTextAlign;
    { for text-align, without what hangs over }
    function WidthForAlignment: TLayoutUnit;
    { of all items }
    function ComputeWidth: TLayoutUnit;
    { a <br> comes after it, or nothing }
    function IsEndParagraph: Boolean;
    function IsHyphenated: Boolean;
    { it could not be laid out at this place }
    function HasUnsuccessfulBlockInInline: Boolean;
    { of the text in it }
    function StartOffset: LongInt; inline;
    { of text and boxes, and not of floats and tags }
    function InflowStartOffset: LongInt;
    function InflowEndOffset(SkipForcedBreak: Boolean = False): LongInt;
    function End_: TInlineItemTextIndex;
    { where the text of the next line begins }
    function EndTextOffset: LongInt;
    property Width: TLayoutUnit read GetWidth;
    property HangWidth: TLayoutUnit read FHangWidth;
    { text at the end is drawn on its own, so its width must be exact }
    property NeedsAccurateEndPosition: Boolean read FNeedsAccurateEndPosition;
  end;

implementation

uses blink.character, blink.harfbuzz_shaper, blink.layout_style;

type
  Kw = TCSSValueID;

{ TInlineItemResult }

constructor TInlineItemResult.Create(AnItem: TInlineItem; Index, Start, End_: LongInt);
begin
  Item := AnItem;
  ItemIndex := Index;
  StartOffset := Start;
  EndOffset := End_;
end;

procedure TInlineItemResult.Assign(Other: TInlineItemResult);
begin
  Item := Other.Item;
  ItemIndex := Other.ItemIndex;
  StartOffset := Other.StartOffset;
  EndOffset := Other.EndOffset;
  InlineSize := Other.InlineSize;
  SpacingBefore := Other.SpacingBefore;
  ShapeResult := Other.ShapeResult;
  Hyphen := Other.Hyphen;
  HyphenText := Other.HyphenText;
  LayoutResult := Other.LayoutResult;
  HasPositionedFloat := Other.HasPositionedFloat;
  PositionedFloat := Other.PositionedFloat;
  ExclusionSpaceBeforeFloat := Other.ExclusionSpaceBeforeFloat;
  Margins := Other.Margins;
  Borders := Other.Borders;
  Padding := Other.Padding;
  MayBreakInside := Other.MayBreakInside;
  CanBreakAfter := Other.CanBreakAfter;
  HasOnlyPreWrapTrailingSpaces := Other.HasOnlyPreWrapTrailingSpaces;
  HasOnlyBidiTrailingSpaces := Other.HasOnlyBidiTrailingSpaces;
  BreakAnywhereIfOverflow := Other.BreakAnywhereIfOverflow;
  ShouldCreateLineBox := Other.ShouldCreateLineBox;
  HasUnpositionedFloats := Other.HasUnpositionedFloats;
  IsHyphenated := Other.IsHyphenated;
end;

procedure TInlineItemResult.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Item);
  Visitor.Trace(ShapeResult);
  Visitor.Trace(Hyphen);
  Visitor.Trace(LayoutResult);
  Visitor.Trace(PositionedFloat.LayoutResult);
  ExclusionSpaceBeforeFloat.Trace(Visitor);
end;

function TInlineItemResult.Length: LongInt;
begin
  Result := EndOffset - StartOffset;
end;

function TInlineItemResult.Start: TInlineItemTextIndex;
begin
  { a pair of item and character }
  Result := TInlineItemTextIndex.Create(ItemIndex, StartOffset);
end;

function TInlineItemResult.End_: TInlineItemTextIndex;
begin
  Result := TInlineItemTextIndex.Create(ItemIndex, EndOffset);
end;

function TInlineItemResult.IsEmptyText: Boolean;
begin
  Result := (Length = 0) and (Item.ItemType = TInlineItemType.kText);
end;

procedure TInlineItemResult.ShapeHyphen;
begin
  HyphenText := Item.Style.HyphenString;
  { shaped by itself, as it is not in the text }
  Hyphen := THarfBuzzShaper.Create(HyphenText).Shape(Item.Style.Font, Item.Style.GetDirection);
end;

function TInlineItemResult.HyphenInlineSize: TLayoutUnit;
begin
  { it never makes the line shorter }
  Result := Hyphen.SnappedWidth.ClampNegativeToZero;
end;

{ TLineInfo }

{ one object is used for many lines }
procedure TLineInfo.Reset;
begin
  ItemsData := nil;
  LineStyle := nil;
  Results := nil;
  BfcOffset := Default(TBfcOffset);
  BreakToken := nil;
  BlockInInlineResult := nil;
  AvailableWidth := LayoutUnit(0);
  FWidth := LayoutUnit(0);
  FHangWidth := LayoutUnit(0);
  TextIndent := LayoutUnit(0);
  InitialLetterBlockStartAdjustment := LayoutUnit(0);
  InitialLetterBoxBlockSize := LayoutUnit(0);
  Start := TInlineItemTextIndex.Create(0, 0);
  EndItemIndex := 0;
  EndOffsetForJustify := 0;
  TextAlign := Kw.kLeft;
  BaseDirection := TTextDirection.kLtr;
  UseFirstLineStyle := False;
  IsLastLine := False;
  HasForcedBreak := False;
  IsEmptyLine := False;
  HasLineEvenIfEmpty := False;
  IsBlockInInline := False;
  HasOverflow := False;
  HasTrailingSpaces := False;
  FNeedsAccurateEndPosition := False;
  FAllowHang := False;
  IsStartOfParagraph := False;
end;

procedure TLineInfo.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  Visitor.Trace(ItemsData);
  Visitor.Trace(LineStyle);
  Visitor.Trace(BreakToken);
  Visitor.Trace(BlockInInlineResult);
  for I := 0 to High(Results) do
    Visitor.Trace(Results[I]);
end;

procedure TLineInfo.SetLineStyle(Block: TLayoutBlockFlow; Data: TInlineItemsData; AUseFirstLineStyle: Boolean);
begin
  UseFirstLineStyle := AUseFirstLineStyle;
  ItemsData := Data;
  LineStyle := Block.StyleFor(AUseFirstLineStyle);
  { asked often, so it is found out only once }
  FNeedsAccurateEndPosition := ComputeNeedsAccurateEndPosition;
end;

procedure TLineInfo.SetWidth(const AnAvailableWidth, AWidth: TLayoutUnit);
begin
  AvailableWidth := AnAvailableWidth;
  FWidth := AWidth;
end;

function TLineInfo.GetWidth: TLayoutUnit;
begin
  { a negative margin may lead below nothing }
  Result := FWidth.ClampNegativeToZero;
end;

function TLineInfo.TextAlignFor(LastLine: Boolean): TCSSValueID;
begin
  Result := LineStyle.TextAlign;
  { text-align: justify is not for the last line }
  if not LastLine then
    Exit;
  if LineStyle.TextAlignLast <> Kw.kAuto then
    Result := LineStyle.TextAlignLast
  { it begins where text begins }
  else if Result = Kw.kJustify then
    Result := Kw.kStart;
end;

function TLineInfo.ComputeNeedsAccurateEndPosition: Boolean;
begin
  { only text that begins at its own side has an end that nobody aligns }
  case TextAlignFor(False) of
    Kw.kStart: ;
    Kw.kLeft, Kw.kWebkitLeft:
      if BaseDirection = TTextDirection.kRtl then
        Exit(True);
    Kw.kRight, Kw.kWebkitRight:
      if BaseDirection = TTextDirection.kLtr then
        Exit(True);
  else
    Exit(True);
  end;
  { the last line may be different }
  case LineStyle.TextAlignLast of
    Kw.kStart, Kw.kAuto: Result := False;
    Kw.kLeft: Result := BaseDirection = TTextDirection.kRtl;
    Kw.kRight: Result := BaseDirection = TTextDirection.kLtr;
  else
    Result := True;
  end;
end;

function TLineInfo.StartOffset: LongInt;
begin
  Result := Start.TextOffset;
end;

function IsInflow(Item: TInlineItem): Boolean; inline;
begin
  Result := Item.ItemType in [TInlineItemType.kText, TInlineItemType.kControl, TInlineItemType.kAtomicInline];
end;

function TLineInfo.InflowStartOffset: LongInt;
var
  I: SizeInt;
begin
  { the first with text }
  for I := 0 to High(Results) do
    if IsInflow(Results[I].Item) and (Results[I].Item.Length > 0) then
      Exit(Results[I].StartOffset);
  { there is none }
  Result := EndTextOffset;
end;

function TLineInfo.InflowEndOffset(SkipForcedBreak: Boolean): LongInt;
var
  I: SizeInt;
  Item: TInlineItem;
begin
  { from the end back }
  for I := High(Results) downto 0 do
  begin
    Item := Results[I].Item;
    { a line feed, and empty text beside it, is no content }
    if SkipForcedBreak and (((Item.ItemType = TInlineItemType.kControl) and
      (ItemsData.Text[Item.StartOffset + 1] = #10)) or
      ((Item.ItemType = TInlineItemType.kText) and (Item.Length = 0))) then
      Continue;
    if IsInflow(Item) then
      Exit(Results[I].EndOffset);
  end;
  Result := StartOffset;
end;

function TLineInfo.End_: TInlineItemTextIndex;
begin
  { the next line knows where it begins }
  if BreakToken <> nil then
    Exit(BreakToken.Start);
  if (EndItemIndex > 0) and (EndItemIndex < Length(ItemsData.Items)) then
    Exit(TInlineItemTextIndex.Create(EndItemIndex, ItemsData.Items[EndItemIndex].StartOffset));
  { there is nothing after it }
  Result := TInlineItemTextIndex.Create(Length(ItemsData.Items), Length(ItemsData.Text));
end;

function TLineInfo.EndTextOffset: LongInt;
begin
  Result := End_.TextOffset;
end;

function TLineInfo.IsEndParagraph: Boolean;
begin
  Result := (BreakToken = nil) or HasForcedBreak;
end;

function TLineInfo.IsHyphenated: Boolean;
var
  I: SizeInt;
begin
  { the last text decides }
  for I := High(Results) downto 0 do
    if Results[I].Length > 0 then
      Exit(Results[I].IsHyphenated);
  Result := False;
end;

function TLineInfo.HasUnsuccessfulBlockInInline: Boolean;
begin
  Result := (BlockInInlineResult <> nil) and (BlockInInlineResult.Status <> TLayoutStatus.kSuccess);
end;

procedure TLineInfo.UpdateTextAlign;
begin
  { the last line of a paragraph has its own rule }
  TextAlign := TextAlignFor(IsLastLine);
  FAllowHang := True;
  { these spaces may hang over }
  if HasTrailingSpaces then
  begin
    FHangWidth := ComputeTrailingSpaceWidth(EndOffsetForJustify);
    Exit;
  end;
  FHangWidth := LayoutUnit(0);
  { up to the end of the text }
  if TextAlign = Kw.kJustify then
    EndOffsetForJustify := InflowEndOffset;
end;

function TLineInfo.WidthForAlignment: TLayoutUnit;
begin
  Result := FWidth;
  { what hangs over does not push the text }
  if FAllowHang then
    Result := Result - FHangWidth;
end;

function IsHangingSpace(C: WideChar): Boolean; inline;
begin
  { one that hangs over the end }
  Result := (C = ' ') or IsOtherSpaceSeparator(Ord(C));
end;

function TLineInfo.ComputeTrailingSpaceWidth(out EndOffset: LongInt): TLayoutUnit;
var
  I: SizeInt;
  Piece: TInlineItemResult;
  Item: TInlineItem;
  ItemWidth, Hang: TLayoutUnit;
  WillContinue, Preserves: Boolean;
  Shaped: TShapeResult;
  EndPosition: Single;
begin
  Result := LayoutUnit(0);
  { back from the end, as long as there are only spaces }
  for I := High(Results) downto 0 do
  begin
    Piece := Results[I];
    Item := Piece.Item;
    if Item.EndCollapseType = TCollapseType.kOpaqueToCollapsing then
      Continue;
    ItemWidth := LayoutUnit(0);
    WillContinue := False;
    EndOffset := Piece.EndOffset;
    { all of it is space }
    if (Item.ItemType = TInlineItemType.kControl) or Piece.HasOnlyPreWrapTrailingSpaces then
    begin
      ItemWidth := Piece.InlineSize;
      WillContinue := True;
    end
    else if Item.ItemType = TInlineItemType.kText then
    begin
      if Piece.Length = 0 then
        Continue;
      { the text ends with spaces }
      if IsHangingSpace(ItemsData.Text[EndOffset]) then
      begin
        while (EndOffset > Piece.StartOffset) and IsHangingSpace(ItemsData.Text[EndOffset]) do
          Dec(EndOffset);
        { nothing else is in it }
        if EndOffset = Piece.StartOffset then
        begin
          ItemWidth := Piece.InlineSize;
          WillContinue := True;
        end
        else
        begin
          { the width of only the spaces }
          Shaped := Piece.ShapeResult.CreateShapeResult;
          EndPosition := Shaped.PositionForOffset(EndOffset - Shaped.StartIndex);
          if BaseDirection = TTextDirection.kRtl then
            ItemWidth := LayoutUnit(EndPosition)
          else
            ItemWidth := LayoutUnit(Shaped.Width - EndPosition);
        end;
      end;
    end;
    { white-space decides what they do }
    if not ItemWidth.IsZero then
    begin
      Preserves := False;
      { they would go away anyway }
      if Item.Style.ShouldCollapseWhiteSpaces then
        Result := Result + ItemWidth
      { pre-wrap }
      else if (Item.Style.WhiteSpaceCollapse = Kw.kPreserve) and Item.Style.ShouldWrapLine then
      begin
        { before a forced break only what is outside hangs }
        if Result.IsZero and (HasForcedBreak or IsLastLine) then
        begin
          Hang := MinUnit(ItemWidth, FWidth - Result - AvailableWidth).ClampNegativeToZero;
          { the rest has room in the line, so it counts as text }
          if Hang <> ItemWidth then
            WillContinue := False;
          Result := Result + Hang;
        end
        else
          Result := Result + ItemWidth;
      end
      { white-space: pre or break-spaces: they do not hang }
      else
        Preserves := True;
      if Preserves and WillContinue then
      begin
        EndOffset := Item.EndOffset;
        WillContinue := False;
      end;
    end;
    { a letter comes before them }
    if not WillContinue then
      Exit;
  end;
  { the line is only spaces }
  EndOffset := StartOffset;
end;

function TLineInfo.ComputeWidth: TLayoutUnit;
var
  I: SizeInt;
begin
  { all is added up again }
  Result := TextIndent;
  for I := 0 to High(Results) do
    Result := Result + Results[I].InlineSize;
end;

end.
