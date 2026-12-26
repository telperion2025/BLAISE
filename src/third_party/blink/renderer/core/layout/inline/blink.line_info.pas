{ blink.line_info - what is in one line: the items, and how far each of them goes. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/line_info.*, inline_item_result.* and hyphen_result.*. Copyright 2016
  The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - Nothing for ruby and text-fit yet. }
unit blink.line_info;
{$mode delphi}{$H+}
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
    ItemIndex: LongInt;
    StartOffset, EndOffset: LongInt;
    { with margins }
    InlineSize: TLayoutUnit;
    { from text-align: justify }
    SpacingBefore: TLayoutUnit;
    { nil for items without text, and in the search for the smallest width }
    ShapeResult: TShapeResultView;
    { nil if there is none. It may be there without being used, see IsHyphenated }
    Hyphen: TShapeResult;
    HyphenText: UnicodeString;
    { of an atomic inline }
    LayoutResult: TLayoutResult;
    { of a float that has its place }
    HasPositionedFloat: Boolean;
    PositionedFloat: TPositionedFloat;
    ExclusionSpaceBeforeFloat: TExclusionSpace;
    { of atomic inlines, and of open tags }
    Margins, Borders, Padding: TLineBoxStrut;

    MayBreakInside, CanBreakAfter: Boolean;
    HasOnlyPreWrapTrailingSpaces, HasOnlyBidiTrailingSpaces: Boolean;
    BreakAnywhereIfOverflow: Boolean;
    { something up to here makes this a line }
    ShouldCreateLineBox: Boolean;
    { floats up to here go below this line }
    HasUnpositionedFloats: Boolean;
    IsHyphenated: Boolean;
    constructor Create(AnItem: TInlineItem; Index, Start, End_: LongInt);
    { all fields }
    procedure Assign(Other: TInlineItemResult);
    procedure Trace(Visitor: TVisitor); override;
    function Length: LongInt; inline;
    function Start: TInlineItemTextIndex; inline;
    function End_: TInlineItemTextIndex; inline;
    function IsEmptyText: Boolean;
    procedure ShapeHyphen;
    function HyphenInlineSize: TLayoutUnit;
  end;
  TInlineItemResults = TArray<TInlineItemResult>;

  TLineInfo = class(TGarbageCollected)
  private
    FNeedsAccurateEndPosition: Boolean;
    FWidth, FHangWidth: TLayoutUnit;
    FAllowHang: Boolean;
    function TextAlignFor(LastLine: Boolean): TCSSValueID;
    function ComputeNeedsAccurateEndPosition: Boolean;
    function ComputeTrailingSpaceWidth(out EndOffset: LongInt): TLayoutUnit;
    function GetWidth: TLayoutUnit;
  public
    ItemsData: TInlineItemsData;
    { that of ::first-line in the first one }
    LineStyle: TComputedStyle;
    Results: TInlineItemResults;
    BfcOffset: TBfcOffset;
    { where the next line begins. nil after the last one }
    BreakToken: TInlineBreakToken;
    BlockInInlineResult: TLayoutResult;
    AvailableWidth, TextIndent: TLayoutUnit;
    { for initial-letter: how far the text is below the top, or the letter above it }
    InitialLetterBlockStartAdjustment, InitialLetterBoxBlockSize: TLayoutUnit;
    Start: TInlineItemTextIndex;
    EndItemIndex: LongInt;
    EndOffsetForJustify: LongInt;
    TextAlign: TCSSValueID;
    BaseDirection: TTextDirection;
    IsFirstFormattedLine, IsStartOfParagraph, UseFirstLineStyle, IsLastLine, HasForcedBreak: Boolean;
    { there is nothing in it that makes it a line }
    IsEmptyLine: Boolean;
    HasLineEvenIfEmpty: Boolean;
    IsBlockInInline: Boolean;
    HasOverflow: Boolean;
    HasTrailingSpaces: Boolean;
    { all but IsFirstFormattedLine }
    procedure Reset;
    procedure Trace(Visitor: TVisitor); override;
    procedure SetLineStyle(Block: TLayoutBlockFlow; Data: TInlineItemsData; AUseFirstLineStyle: Boolean);
    procedure SetWidth(const AnAvailableWidth, AWidth: TLayoutUnit);
    { and how far spaces at the end hang over }
    procedure UpdateTextAlign;
    function WidthForAlignment: TLayoutUnit;
    { of all items }
    function ComputeWidth: TLayoutUnit;
    function IsEndParagraph: Boolean;
    function IsHyphenated: Boolean;
    function HasUnsuccessfulBlockInInline: Boolean;
    { of the text in it }
    function StartOffset: LongInt; inline;
    function InflowStartOffset: LongInt;
    function InflowEndOffset(SkipForcedBreak: Boolean = False): LongInt;
    function End_: TInlineItemTextIndex;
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
  Hyphen := THarfBuzzShaper.Create(HyphenText).Shape(Item.Style.Font, Item.Style.GetDirection);
end;

function TInlineItemResult.HyphenInlineSize: TLayoutUnit;
begin
  Result := Hyphen.SnappedWidth.ClampNegativeToZero;
end;

{ TLineInfo }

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
  FNeedsAccurateEndPosition := ComputeNeedsAccurateEndPosition;
end;

procedure TLineInfo.SetWidth(const AnAvailableWidth, AWidth: TLayoutUnit);
begin
  AvailableWidth := AnAvailableWidth;
  FWidth := AWidth;
end;

function TLineInfo.GetWidth: TLayoutUnit;
begin
  Result := FWidth.ClampNegativeToZero;
end;

function TLineInfo.TextAlignFor(LastLine: Boolean): TCSSValueID;
begin
  Result := LineStyle.TextAlign;
  if not LastLine then
    Exit;
  if LineStyle.TextAlignLast <> Kw.kAuto then
    Result := LineStyle.TextAlignLast
  else if Result = Kw.kJustify then
    Result := Kw.kStart;
end;

function TLineInfo.ComputeNeedsAccurateEndPosition: Boolean;
begin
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
  for I := 0 to High(Results) do
    if IsInflow(Results[I].Item) and (Results[I].Item.Length > 0) then
      Exit(Results[I].StartOffset);
  Result := EndTextOffset;
end;

function TLineInfo.InflowEndOffset(SkipForcedBreak: Boolean): LongInt;
var
  I: SizeInt;
  Item: TInlineItem;
begin
  for I := High(Results) downto 0 do
  begin
    Item := Results[I].Item;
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
  if BreakToken <> nil then
    Exit(BreakToken.Start);
  if (EndItemIndex > 0) and (EndItemIndex < Length(ItemsData.Items)) then
    Exit(TInlineItemTextIndex.Create(EndItemIndex, ItemsData.Items[EndItemIndex].StartOffset));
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
  TextAlign := TextAlignFor(IsLastLine);
  FAllowHang := True;
  if HasTrailingSpaces then
  begin
    FHangWidth := ComputeTrailingSpaceWidth(EndOffsetForJustify);
    Exit;
  end;
  FHangWidth := LayoutUnit(0);
  if TextAlign = Kw.kJustify then
    EndOffsetForJustify := InflowEndOffset;
end;

function TLineInfo.WidthForAlignment: TLayoutUnit;
begin
  Result := FWidth;
  if FAllowHang then
    Result := Result - FHangWidth;
end;

function IsHangingSpace(C: WideChar): Boolean; inline;
begin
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
  for I := High(Results) downto 0 do
  begin
    Piece := Results[I];
    Item := Piece.Item;
    if Item.EndCollapseType = TCollapseType.kOpaqueToCollapsing then
      Continue;
    ItemWidth := LayoutUnit(0);
    WillContinue := False;
    EndOffset := Piece.EndOffset;
    if (Item.ItemType = TInlineItemType.kControl) or Piece.HasOnlyPreWrapTrailingSpaces then
    begin
      ItemWidth := Piece.InlineSize;
      WillContinue := True;
    end
    else if Item.ItemType = TInlineItemType.kText then
    begin
      if Piece.Length = 0 then
        Continue;
      if IsHangingSpace(ItemsData.Text[EndOffset]) then
      begin
        while (EndOffset > Piece.StartOffset) and IsHangingSpace(ItemsData.Text[EndOffset]) do
          Dec(EndOffset);
        if EndOffset = Piece.StartOffset then
        begin
          ItemWidth := Piece.InlineSize;
          WillContinue := True;
        end
        else
        begin
          Shaped := Piece.ShapeResult.CreateShapeResult;
          EndPosition := Shaped.PositionForOffset(EndOffset - Shaped.StartIndex);
          if BaseDirection = TTextDirection.kRtl then
            ItemWidth := LayoutUnit(EndPosition)
          else
            ItemWidth := LayoutUnit(Shaped.Width - EndPosition);
        end;
      end;
    end;
    if not ItemWidth.IsZero then
    begin
      Preserves := False;
      if Item.Style.ShouldCollapseWhiteSpaces then
        Result := Result + ItemWidth
      else if (Item.Style.WhiteSpaceCollapse = Kw.kPreserve) and Item.Style.ShouldWrapLine then
      begin
        { before a forced break only what is outside hangs }
        if Result.IsZero and (HasForcedBreak or IsLastLine) then
        begin
          Hang := MinUnit(ItemWidth, FWidth - Result - AvailableWidth).ClampNegativeToZero;
          if Hang <> ItemWidth then
            WillContinue := False;
          Result := Result + Hang;
        end
        else
          Result := Result + ItemWidth;
      end
      else
        Preserves := True;
      if Preserves and WillContinue then
      begin
        EndOffset := Item.EndOffset;
        WillContinue := False;
      end;
    end;
    if not WillContinue then
      Exit;
  end;
  EndOffset := StartOffset;
end;

function TLineInfo.ComputeWidth: TLayoutUnit;
var
  I: SizeInt;
begin
  Result := TextIndent;
  for I := 0 to High(Results) do
    Result := Result + Results[I].InlineSize;
end;

end.
