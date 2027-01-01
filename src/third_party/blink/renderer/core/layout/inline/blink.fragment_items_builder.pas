{ blink.fragment_items_builder - what is in the lines of a block, one after the other, for drawing. After Chromium
  150's third_party/blink/renderer/core/layout/inline/fragment_items_builder.* and fragment_item.*. Copyright 2019 The
  Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.fragment_items_builder;
{$mode delphi}{$H+}{$implicitexceptions off}
{$scopedenums on}

interface

uses
  blink.heap, blink.layout_unit, blink.writing_mode, blink.layout_geometry, blink.layout_result, blink.fragment_builder,
  blink.inline_item, blink.inline_box_state;

type
  TFragmentItemsBuilder = class(TFragmentItemsBuilderBase)
  private type
    { of a line that is laid out but not part of the block yet }
    TWaitingLine = record
      Line: TPhysicalLineBoxFragment;
      Items: TLogicalLineItems;
    end;
  private
    { the texts and items that the lines were made from }
    FData: TInlineNodeData;
    FMode: TWritingDirectionMode;
    FWaiting: TArray<TWaitingLine>;
    { items in a line count from its left upper corner, others from that of the block }
    FItems: TArray<TFragmentItem>;
    FOffsets: TArray<TLogicalOffset>;
    FCount: LongInt;
    { from the first ToFragmentItems on }
    FResult: TFragmentItems;
    function Find(Line: TPhysicalLineBoxFragment): LongInt;
    { puts an item at the end of the list }
    procedure Append(Item: TFragmentItem; const Offset: TLogicalOffset);
    procedure AppendItems(Line: TLogicalLineItems; Start, End_: LongInt);
    { at last all places are turned into left and top, which needs the size of the block }
    procedure ConvertToPhysical(const OuterSize: TPhysicalSize);
  public
    constructor Create(Data: TInlineNodeData; const Mode: TWritingDirectionMode);
    procedure Trace(Visitor: TVisitor); override;
    { until AddLine }
    procedure KeepLineItems(Line: TPhysicalLineBoxFragment; Items: TLogicalLineItems);
    procedure AddLine(Line: TPhysicalLineBoxFragment; const Offset: TLogicalOffset); override;
    procedure AddListMarker(Marker: TPhysicalBoxFragment; const Offset: TLogicalOffset); override;
    procedure MoveChildrenInDirection(const Offset: TLayoutUnit; AlongBlocks: Boolean); override;
    function BlockInInline(Line: TPhysicalLineBoxFragment): TLayoutResult; override;
    function ToFragmentItems(const OuterSize: TPhysicalSize): TFragmentItems; override;
    { are there no lines at all? }
    function IsEmpty: Boolean; inline;
  end;

implementation

uses
  blink.text_direction, blink.svg_text_layout_algorithm;

constructor TFragmentItemsBuilder.Create(Data: TInlineNodeData; const Mode: TWritingDirectionMode);
begin
  inherited Create;
  FData := Data;
  FMode := Mode;
end;

procedure TFragmentItemsBuilder.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  Visitor.Trace(FData);
  Visitor.Trace(FResult);
  { the lines that still wait must stay alive too }
  for I := 0 to High(FWaiting) do
  begin
    Visitor.Trace(FWaiting[I].Line);
    Visitor.Trace(FWaiting[I].Items);
  end;
  for I := 0 to FCount - 1 do
    Visitor.Trace(FItems[I]);
end;

function TFragmentItemsBuilder.IsEmpty: Boolean;
begin
  Result := FCount = 0;
end;

{ -1 if the line does not wait here }
function TFragmentItemsBuilder.Find(Line: TPhysicalLineBoxFragment): LongInt;
begin
  Result := High(FWaiting);
  while (Result >= 0) and (FWaiting[Result].Line <> Line) do
    Dec(Result);
end;

procedure TFragmentItemsBuilder.KeepLineItems(Line: TPhysicalLineBoxFragment; Items: TLogicalLineItems);
var
  Waiting: TWaitingLine;
begin
  Waiting.Line := Line;
  Waiting.Items := Items;
  System.Insert(Waiting, FWaiting, Length(FWaiting));
end;

procedure TFragmentItemsBuilder.Append(Item: TFragmentItem; const Offset: TLogicalOffset);
begin
  { the lists grow in larger and larger steps, so that adding is cheap }
  if FCount = Length(FItems) then
  begin
    SetLength(FItems, FCount * 2 + 8);
    SetLength(FOffsets, Length(FItems));
  end;
  FItems[FCount] := Item;
  FOffsets[FCount] := Offset;
  Inc(FCount);
end;

procedure TFragmentItemsBuilder.AddLine(Line: TPhysicalLineBoxFragment; const Offset: TLogicalOffset);
var
  Index, Start: LongInt;
  Item: TFragmentItem;
begin
  { the line itself comes first in the list, and then all that is in it }
  Index := Find(Line);
  Item := TFragmentItem.Create;
  Item.ItemType := TFragmentItemType.kLine;
  Item.LayoutObject := Line.LayoutObject;
  Item.StyleVariant := Line.StyleVariant;
  Item.Rect.Size := Line.Size;
  Item.IsHiddenForPaint := Line.IsHiddenForPaint;
  Item.Line := Line;
  { the level says from which side the line is read }
  if Line.BaseDirection = TTextDirection.kRtl then
    Item.BidiLevel := 1;
  Start := FCount;
  Append(Item, Offset);
  AppendItems(FWaiting[Index].Items, 0, FWaiting[Index].Items.Count);
  { so whoever draws can jump over a whole line }
  Item.DescendantsCount := FCount - Start;
  Delete(FWaiting, Index, 1);
end;

{ those from Start to End_, with what is in each of them }
procedure TFragmentItemsBuilder.AppendItems(Line: TLogicalLineItems; Start, End_: LongInt);
var
  I, BoxStart: LongInt;
  Source: TLogicalLineItem;
  Item: TFragmentItem;
  Size: TLogicalSize;
begin
  I := Start;
  while I < End_ do
  begin
    Source := Line.Items[I];
    if not Source.HasInFlowOrFloatingFragment then
    begin
      { a place that was kept for nothing }
      Inc(I);
      Continue;
    end;
    Item := TFragmentItem.Create;
    Item.LayoutObject := Source.FindLayoutObject;
    Item.IsHiddenForPaint := Source.IsHiddenForPaint;
    { a box has no level when the order was never changed }
    if Source.BidiLevel <> kNoBidiLevel then
      Item.BidiLevel := Source.BidiLevel;
    Item.DescendantsCount := 1;
    { a box with a layout of its own, or an inline that is drawn }
    if (Source.Item = nil) and (Source.LayoutResult <> nil) then
    begin
      Item.ItemType := TFragmentItemType.kBox;
      Item.Box := Source.LayoutResult.Box;
      Item.StyleVariant := Item.Box.StyleVariant;
      Item.IsHiddenForPaint := Item.IsHiddenForPaint or Item.Box.IsHiddenForPaint;
      Item.Rect.Size := Item.Box.Size;
    end
    else
    begin
      Item.ItemType := TFragmentItemType.kText;
      { text of the document }
      if Source.Item <> nil then
      begin
        Item.TextType := Source.Item.TextType;
        Item.StyleVariant := Source.Item.StyleVariant;
      end
      else
      begin
        { an ellipsis: it belongs to an object, but not to an item }
        Item.LayoutObject := Source.LayoutObject;
        Item.StyleVariant := Source.StyleVariant;
      end;
      { a hyphen or an ellipsis carries its own text }
      Item.IsGeneratedText := Source.IsGeneratedText;
      Item.GeneratedText := Source.GeneratedText;
      Item.StartOffset := Source.StartOffset;
      Item.EndOffset := Source.EndOffset;
      Item.ShapeResult := Source.ShapeResult;
      { the size turns with the writing mode }
      Size := TLogicalSize.Create(Source.InlineSize, Source.Rect.Size.BlockSize);
      Item.Rect.Size := Size.ToPhysical(FMode.WritingMode);
    end;
    BoxStart := FCount;
    Append(Item, Source.Rect.Offset);
    { a box with content: its children follow at once, and count as part of it }
    if Source.ChildrenCount > 1 then
    begin
      AppendItems(Line, I + 1, I + Source.ChildrenCount);
      Item.DescendantsCount := FCount - BoxStart;
      Inc(I, Source.ChildrenCount);
    end
    else
      Inc(I);
  end;
end;

{ a marker that stands outside of the lines, in a list item without a line of its own }
procedure TFragmentItemsBuilder.AddListMarker(Marker: TPhysicalBoxFragment; const Offset: TLogicalOffset);
var
  Item: TFragmentItem;
begin
  Item := TFragmentItem.Create;
  Item.ItemType := TFragmentItemType.kBox;
  Item.LayoutObject := Marker.LayoutObject;
  Item.StyleVariant := Marker.StyleVariant;
  Item.IsHiddenForPaint := Marker.IsHiddenForPaint;
  Item.Box := Marker;
  Item.Rect.Size := Marker.Size;
  Item.DescendantsCount := 1;
  Append(Item, Offset);
end;

procedure TFragmentItemsBuilder.MoveChildrenInDirection(const Offset: TLayoutUnit; AlongBlocks: Boolean);
var
  I: LongInt;
begin
  { only items that count from the block itself are moved: those in a line go with it }
  I := 0;
  while I < FCount do
  begin
    if AlongBlocks then
      FOffsets[I].BlockOffset := FOffsets[I].BlockOffset + Offset
    else
      FOffsets[I].InlineOffset := FOffsets[I].InlineOffset + Offset;
    Inc(I, FItems[I].DescendantsCount);
  end;
end;

function TFragmentItemsBuilder.BlockInInline(Line: TPhysicalLineBoxFragment): TLayoutResult;
begin
  Result := FWaiting[Find(Line)].Items.BlockInInlineResult;
end;

procedure TFragmentItemsBuilder.ConvertToPhysical(const OuterSize: TPhysicalSize);
var
  Converter, LineConverter: TWritingModeConverter;
  I, LineEnd: LongInt;
  Item: TFragmentItem;
  LineOffset: TPhysicalOffset;
begin
  Converter := TWritingModeConverter.Create(FMode, OuterSize);
  LineConverter := Converter;
  LineOffset := Default(TPhysicalOffset);
  LineEnd := 0;
  { one pass is enough, because the line always comes before its items }
  for I := 0 to FCount - 1 do
  begin
    Item := FItems[I];
    { in a line: from the corner of the line, and then by where the line is }
    if I < LineEnd then
    begin
      Item.Rect.Offset := LineConverter.ToPhysical(FOffsets[I], Item.Rect.Size) + LineOffset;
      Continue;
    end;
    Item.Rect.Offset := Converter.ToPhysical(FOffsets[I], Item.Rect.Size);
    if Item.ItemType <> TFragmentItemType.kLine then
      Continue;
    { all items up to here belong to that line }
    LineEnd := I + Item.DescendantsCount;
    LineOffset := Item.Rect.Offset;
    { in a line everything runs from left to right already }
    LineConverter := TWritingModeConverter.Create(TWritingDirectionMode.Create(ToLineWritingMode(FMode.WritingMode),
      TTextDirection.kLtr), Item.Rect.Size);
  end;
end;

function TFragmentItemsBuilder.ToFragmentItems(const OuterSize: TPhysicalSize): TFragmentItems;
begin
  { a second call gives the same list }
  if (FCount = 0) or (FResult <> nil) then
    Exit(FResult);
  ConvertToPhysical(OuterSize);
  { the letters of a text in an svg have places of their own }
  if FData.SVG <> nil then
    PlaceSVGText(FData, FMode.WritingMode, FItems, FOffsets, FCount);
  Result := TFragmentItems.Create;
  FResult := Result;
  Result.Items := Copy(FItems, 0, FCount);
  Result.TextContent := FData.Text;
  { the first line may have other letters, as with text-transform in ::first-line }
  if FData.FirstLineData <> nil then
    Result.FirstLineTextContent := FData.FirstLineData.Text
  else
    Result.FirstLineTextContent := FData.Text;
end;

end.
