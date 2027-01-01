{ blink.logical_line_builder - from the items that a line has to where they stand up and down, in the order in which
  they are seen. After Chromium 150's third_party/blink/renderer/core/layout/inline/logical_line_builder.*. Copyright
  2024 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Nothing for ruby, text-fit, text-combine-upright and SVG yet. }
unit blink.logical_line_builder;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  blink.text_direction, blink.font_metrics, blink.layout_object, blink.constraint_space, blink.layout_result,
  blink.inline_item, blink.line_info, blink.inline_box_state;

type
  { the layout of the line does that, as margins and floats are involved }
  TPlaceBlockInInline = procedure(Piece: TInlineItemResult; Line: TLogicalLineItems) of object;

  TLogicalLineBuilder = class
  private
    FBlock: TLayoutBlockFlow;
    FData: TInlineNodeData;
    FSpace: TConstraintSpace;
    FStates: TInlineLayoutStateStack;
    FBaseline: TFontBaseline;
    { lines without text have no height there }
    FQuirksMode: Boolean;
    { puts one item after the other in the line }
    procedure HandleItems(Info: TLineInfo; Line: TLogicalLineItems; Box: TInlineBoxState);
    { the box that is open after it }
    function HandleOpenTag(Piece: TInlineItemResult; Line: TLogicalLineItems): TInlineBoxState;
    procedure PlaceText(Piece: TInlineItemResult; Line: TLogicalLineItems; Box: TInlineBoxState);
    procedure PlaceControl(Piece: TInlineItemResult; Line: TLogicalLineItems; Box: TInlineBoxState);
    { it is opened and closed at once }
    function PlaceAtomicInline(Piece: TInlineItemResult; Line: TLogicalLineItems): TInlineBoxState;
    { only its place in the text is kept }
    procedure PlaceOutOfFlow(Piece: TInlineItemResult; Line: TLogicalLineItems);
    procedure PlaceFloat(Piece: TInlineItemResult; Line: TLogicalLineItems);
    { puts the items in the order in which they are seen }
    procedure BidiReorder(BaseDirection: TTextDirection; Line: TLogicalLineItems);
  public
    { what the line has, so that others need not look }
    HasOutOfFlow, HasFloats, HasRelative: Boolean;
    { nil if there is none }
    InitialLetter: TInlineItemResult;
    OnBlockInInline: TPlaceBlockInInline;
    constructor Create(Block: TLayoutBlockFlow; Data: TInlineNodeData; Space: TConstraintSpace;
      States: TInlineLayoutStateStack);
    { opens the inlines that go on from the line before }
    procedure RebuildBoxStates(Info: TLineInfo; EndItemIndex: LongInt);
    procedure CreateLine(Info: TLineInfo; Line: TLogicalLineItems);
  end;

implementation

uses
  icu.ubidi, blink.heap, blink.layout_unit, blink.writing_mode, blink.layout_geometry, blink.computed_style,
  blink.computed_style_constants, blink.layout_style, blink.shape_result, blink.dom, blink.line_breaker;

constructor TLogicalLineBuilder.Create(Block: TLayoutBlockFlow; Data: TInlineNodeData; Space: TConstraintSpace;
  States: TInlineLayoutStateStack);
begin
  FBlock := Block;
  FData := Data;
  FSpace := Space;
  FStates := States;
  { all heights are counted from this line in the font }
  FBaseline := Block.Style.GetFontBaseline;
  FQuirksMode := not Block.View.Document.InNoQuirksMode;
end;

procedure TLogicalLineBuilder.RebuildBoxStates(Info: TLineInfo; EndItemIndex: LongInt);
var
  Item: TInlineItem;
  Piece: TInlineItemResult;
  Line: TLogicalLineItems;
begin
  { nothing is drawn: this line is thrown away }
  Line := TLogicalLineItems.Create;
  FStates.OnBeginPlaceItems(FBlock, Info, FBaseline, FQuirksMode, Line);
  { all that are open before the place where this line begins }
  for Item in Info.ItemsData.OpenTagItems(EndItemIndex) do
  begin
    Piece := TInlineItemResult.Create(Item, Item.Index, Item.StartOffset, Item.EndOffset);
    ComputeOpenTagResult(Item, FSpace, Piece);
    HandleOpenTag(Piece, Line);
  end;
end;

procedure TLogicalLineBuilder.CreateLine(Info: TLineInfo; Line: TLogicalLineItems);
var
  Box: TInlineBoxState;
begin
  { boxes that are opened need to know it }
  FStates.IsEmptyLine := Info.IsEmptyLine;
  Box := FStates.OnBeginPlaceItems(FBlock, Info, FBaseline, FQuirksMode, Line);
  { in quirks mode a line is only as high as what is in it, but not in a list }
  if FQuirksMode and Info.LineStyle.IsDisplayListItem_ then
    Box.ComputeTextMetrics(Info.LineStyle, Box.Font, FBaseline);
  HandleItems(Info, Line, Box);
  { now heights are known, and vertical-align can be done }
  FStates.OnEndPlaceItems(FSpace, Line, FBaseline);
  { from here on the items are in the order of the screen }
  if FData.IsBidiEnabled then
  begin
    { the boxes no longer have their items beside each other }
    FStates.PrepareForReorder(Line);
    BidiReorder(Info.BaseDirection, Line);
    FStates.UpdateAfterReorder(Line);
  end;
end;

procedure TLogicalLineBuilder.HandleItems(Info: TLineInfo; Line: TLogicalLineItems; Box: TInlineBoxState);
var
  Piece: TInlineItemResult;
begin
  for Piece in Info.Results do
    case Piece.Item.ItemType of
      { each item changes the line, and some the box that is open }
      TInlineItemType.kText: PlaceText(Piece, Line, Box);
      TInlineItemType.kControl: PlaceControl(Piece, Line, Box);
      TInlineItemType.kOpenTag: Box := HandleOpenTag(Piece, Line);
      TInlineItemType.kCloseTag:
        begin
          { an inline with a border makes the line as high as its font }
          if FQuirksMode and not Piece.Item.IsEmptyItem then
            Box.EnsureTextMetrics(Piece.Item.Style, Box.Font, FBaseline);
          Box := FStates.OnCloseTag(FSpace, Line, Box, FBaseline);
        end;
      TInlineItemType.kAtomicInline: Box := PlaceAtomicInline(Piece, Line);
      TInlineItemType.kBlockInInline: OnBlockInInline(Piece, Line);
      TInlineItemType.kListMarker:
        { a marker makes a line in a list }
        if FQuirksMode then
          FStates.LineBoxState.EnsureTextMetrics(Piece.Item.Style, Piece.Item.Style.Font, FBaseline);
      TInlineItemType.kOutOfFlowPositioned: PlaceOutOfFlow(Piece, Line);
      TInlineItemType.kFloating: PlaceFloat(Piece, Line);
      { it only has a level }
      TInlineItemType.kBidiControl: Line.Add(TLogicalLineItem.CreateBidiLevel(Piece.Item.BidiLevel));
      TInlineItemType.kInitialLetterBox:
        begin
          { where it goes is said when the line has its place }
          InitialLetter := Piece;
          Line.Add(TLogicalLineItem.CreateBox(Piece.LayoutResult,
            TLogicalOffset.Create(Piece.Margins.InlineStart, LayoutUnit(0)), Piece.InlineSize, Piece.Item.BidiLevel));
        end;
    end;
end;

function TLogicalLineBuilder.HandleOpenTag(Piece: TInlineItemResult; Line: TLogicalLineItems): TInlineBoxState;
begin
  Result := FStates.OnOpenTag(Piece.Item, Piece, FBaseline, Line);
  { in quirks mode an inline with nothing in it does not make the line higher }
  if not FQuirksMode or not Piece.Item.IsEmptyItem then
    Result.ComputeTextMetrics(Piece.Item.Style, Result.Font, FBaseline);
end;

procedure TLogicalLineBuilder.PlaceText(Piece: TInlineItemResult; Line: TLogicalLineItems; Box: TInlineBoxState);
var
  Item: TLogicalLineItem;
  HyphenSize: TLayoutUnit;
begin
  { nothing to be seen }
  if Piece.Length = 0 then
    Exit;
  if FQuirksMode then
    Box.EnsureTextMetrics(Piece.Item.Style, Box.Font, FBaseline);
  { letters from other fonts may need more height }
  if Box.IncludeUsedFonts then
    Box.AccumulateUsedFonts(Piece.ShapeResult);
  HyphenSize := LayoutUnit(0);
  { the hyphen is an item of its own }
  if Piece.IsHyphenated then
    HyphenSize := Piece.HyphenInlineSize;
  Item := TLogicalLineItem.CreateText(Piece.Item, Piece.ShapeResult, Piece.StartOffset, Piece.EndOffset, Box.TextTop,
    Piece.InlineSize - HyphenSize, Box.TextHeight);
  Item.HasOnlyBidiTrailingSpaces := Piece.HasOnlyBidiTrailingSpaces;
  Line.Add(Item);
  if not Piece.IsHyphenated then
    Exit;
  { it stands right after the text }
  Item := TLogicalLineItem.CreateText(Piece.Item, TShapeResultView.Create(Piece.Hyphen), 0, Length(Piece.HyphenText),
    Box.TextTop, HyphenSize, Box.TextHeight);
  Item.IsGeneratedText := True;
  Item.GeneratedText := Piece.HyphenText;
  Line.Add(Item);
end;

procedure TLogicalLineBuilder.PlaceControl(Piece: TInlineItemResult; Line: TLogicalLineItems; Box: TInlineBoxState);
begin
  { a place to end the line, that was put in }
  if Piece.Item.IsGeneratedForLineBreak or (Piece.Length = 0) then
    Exit;
  if FQuirksMode and not Box.HasMetrics then
    Box.EnsureTextMetrics(Piece.Item.Style, Box.Font, FBaseline);
  Line.Add(TLogicalLineItem.CreateText(Piece.Item, Piece.ShapeResult, Piece.StartOffset, Piece.EndOffset, Box.TextTop,
    Piece.InlineSize, Box.TextHeight));
end;

function TLogicalLineBuilder.PlaceAtomicInline(Piece: TInlineItemResult; Line: TLogicalLineItems): TInlineBoxState;
var
  Metrics: TFontHeight;
begin
  { like an inline with only the box in it, for vertical-align }
  Result := FStates.OnOpenTag(Piece.Item, Piece, FBaseline, Line, False);
  Metrics := Piece.LayoutResult.Box.BaselineMetrics(FSpace.Mode, Piece.Margins, FBaseline);
  Result.Metrics.Unite(Metrics);
  { its upper margin edge is above the baseline by its ascent }
  Line.Add(TLogicalLineItem.CreateBox(Piece.LayoutResult, TLogicalOffset.Create(Piece.Margins.InlineStart +
    Piece.SpacingBefore, Piece.Margins.LineOver - Metrics.Ascent), Piece.InlineSize, Piece.Item.BidiLevel));
  HasRelative := HasRelative or Piece.Item.Style.IsRelative;
  Result := FStates.OnCloseTag(FSpace, Line, Result, FBaseline);
end;

procedure TLogicalLineBuilder.PlaceOutOfFlow(Piece: TInlineItemResult; Line: TLogicalLineItems);
{ its place is that of the item, whatever its size }
var
  Item: TLogicalLineItem;
begin
  Item := TLogicalLineItem.CreateBidiLevel(Piece.Item.BidiLevel);
  Item.OutOfFlowBox := Piece.Item.LayoutObject;
  { an inline box takes the direction of the text around it }
  if IsDisplayInlineType(Piece.Item.LayoutObject.Style.OriginalDisplay) then
    Item.ContainerMode := TWritingDirectionMode.Create(FSpace.Mode.WritingMode, Piece.Item.Direction)
  else
    Item.ContainerMode := FSpace.Mode;
  Line.Add(Item);
  HasOutOfFlow := True;
end;

procedure TLogicalLineBuilder.PlaceFloat(Piece: TInlineItemResult; Line: TLogicalLineItems);
var
  Item: TLogicalLineItem;
begin
  Item := TLogicalLineItem.CreateBidiLevel(Piece.Item.BidiLevel);
  { it is beside the line already }
  if Piece.HasPositionedFloat then
  begin
    Item.LayoutResult := Piece.PositionedFloat.LayoutResult;
    Item.BfcOffset := Piece.PositionedFloat.BfcOffset;
  end
  else
    { below the line, when that has its height }
    Item.UnpositionedFloat := Piece.Item.LayoutObject;
  Line.Add(Item);
  HasFloats := True;
  HasRelative := HasRelative or Piece.Item.Style.IsRelative;
end;

procedure TLogicalLineBuilder.BidiReorder(BaseDirection: TTextDirection; Line: TLogicalLineItems);
const
  { for items without a direction of their own }
  kOpaqueLevel = kNoBidiLevel;
var
  Levels: TArray<UBiDiLevel>;
  Order: TArray<SizeInt>;
  Items: TArray<TLogicalLineItem>;
  BaseLevel, Last: UBiDiLevel;
  I: LongInt;
begin
  if Line.Count = 0 then
    Exit;
  { 0 for left to right and 1 for right to left }
  BaseLevel := Ord(BaseDirection = TTextDirection.kRtl);
  Levels := nil;
  SetLength(Levels, Line.Count);
  for I := 0 to High(Levels) do
    if Line.Items[I].IsOpaqueToBidiReordering then
      Levels[I] := kOpaqueLevel
    { spaces at the end stand on the side where the block ends }
    else if Line.Items[I].HasOnlyBidiTrailingSpaces then
      Levels[I] := BaseLevel
    else
      Levels[I] := Line.Items[I].BidiLevel;
  { places go with what comes after them }
  Last := BaseLevel;
  for I := High(Levels) downto 0 do
    if Levels[I] = kOpaqueLevel then
      Levels[I] := Last
    else
      Last := Levels[I];
  { the Unicode rules: runs of a higher level are turned round }
  Order := ubidi_reorderVisual(Levels);
  Items := nil;
  SetLength(Items, Line.Count);
  for I := 0 to High(Items) do
    Items[I] := Line.Items[Order[I]];
  Line.Items := Items;
end;

end.
