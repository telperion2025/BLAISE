{ blink.inline_items_builder - makes one text of all that is in the lines of a block, without the spaces that do not
  count, finds out what of it runs from right to left, and shapes it. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/inline_items_builder.*, inline_item_segment.*, text_auto_space.*, and
  that part of inline_node.cc. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see LICENSE.

  What is different here:
  - Nothing is used again from an earlier layout, and there is no way back from the text to the document.
  - Nothing for ruby and upright digits in vertical text yet. }
unit blink.inline_items_builder;
{$mode delphi}{$H+}{$modeswitch nestedprocvars}

interface

uses blink.layout_object, blink.inline_item;

function PrepareInlineNode(Block: TLayoutBlockFlow): TInlineNodeData;

implementation

uses
  base.strings.string_view, icu.uchar, icu.uscript, icu.ubidi, blink.layout_unit, blink.css_value,
  blink.css_value_keywords, blink.computed_style_constants, blink.computed_style, blink.layout_style,
  blink.text_direction, blink.writing_mode, blink.layout_geometry, blink.character, blink.font, blink.font_description,
  blink.font_metrics, blink.run_segmenter, blink.harfbuzz_shaper, blink.shape_result, blink.shape_result_spacing,
  blink.qualified_name, blink.dom, blink.constraint_space, blink.layout_result, blink.style_color, blink.length,
  blink.list_marker, blink.svg_text_data, blink.svg_text_layout_attributes_builder;

type
  Kw = TCSSValueID;

const
  kZeroWidthSpace = #$200B;
  kZeroWidthNonJoiner = #$200C;
  kLeftToRightEmbedding = #$202A;
  kRightToLeftEmbedding = #$202B;
  kPopDirectionalFormatting = #$202C;
  kLeftToRightOverride = #$202D;
  kRightToLeftOverride = #$202E;
  kLeftToRightIsolate = #$2066;
  kRightToLeftIsolate = #$2067;
  kFirstStrongIsolate = #$2068;
  kPopDirectionalIsolate = #$2069;
  kObjectReplacement = #$FFFC;

type
  TBidiContext = record
    { nil for the block }
    Node: TLayoutObject;
    Enter, Exit_: WideChar;
  end;

  { an inline that is still open }
  TBoxInfo = record
    Item: TInlineItem;
    ItemIndex: SizeInt;
    TextMetrics: TFontHeight;
  end;

  TInlineItemsBuilder = class
  private
    FBlock: TLayoutBlockFlow;
    { of a text in an svg, if parts of it are placed by themselves }
    FChunks: TArray<TSVGTextChunkOffsets>;
    FItems: TInlineItems;
    FCount: SizeInt;
    FText: UnicodeString;
    FLength: LongInt;
    FBoxes: TArray<TBoxInfo>;
    FBidiContext: TArray<TBidiContext>;
    FHasBidiControls, FHasFloats, FHasOutOfFlow, FHasInitialLetterBox, FIsBlockLevel, FHasPlainText,
      FIsBisectDisabled, FIsScoreDisabled: Boolean;
    procedure AddText(const Text: UnicodeString); overload;
    procedure AddText(C: WideChar); overload;
    function AddItem(ItemType: TInlineItemType; Start: LongInt; Box: TLayoutObject): TInlineItem;
    function LastItemToCollapseWith: TInlineItem;
    function ShouldRemoveNewline(SpaceIndex: LongInt; const Text: UnicodeString; After: SizeInt): Boolean;
    procedure ShiftItemsAfter(Item: TInlineItem; Delta: LongInt);
    procedure RemoveTrailingSpace(Item: TInlineItem);
    procedure RemoveTrailingSpaceIfExists;
    procedure RestoreTrailingSpaceIfRemoved;

    procedure AppendTextItem(const Text: UnicodeString; Box: TLayoutObject;
      ItemType: TInlineItemType = TInlineItemType.kText);
    procedure AppendEmptyTextItem(Box: TLayoutObject);
    function AppendCharacter(ItemType: TInlineItemType; C: WideChar; Box: TLayoutObject): TInlineItem;
    function AppendOpaque(ItemType: TInlineItemType; C: WideChar; Box: TLayoutObject): TInlineItem; overload;
    procedure AppendOpaque(ItemType: TInlineItemType; Box: TLayoutObject); overload;
    function AppendBreakOpportunity(Box: TLayoutObject): TInlineItem;
    procedure AppendGeneratedBreakOpportunity(Box: TLayoutObject);
    procedure AppendForcedBreak(Box: TLayoutObject);
    procedure AppendForcedBreakCollapseWhitespace(Box: TLayoutObject);
    procedure AppendCollapseWhitespace(const Text: UnicodeString; Box: TLayoutObject);
    procedure AppendPreserveNewline(const Text: UnicodeString; Box: TLayoutObject);
    procedure AppendPreserveWhitespace(const Text: UnicodeString; Box: TLayoutObject);
    procedure InsertBreakAfterLeadingSpaces(const Text: UnicodeString; Box: TLayoutObject; var Start: SizeInt);

    procedure AppendText(Box: TLayoutText);
    function AppendTextChunks(Box: TLayoutText): Boolean;
    procedure ExitAndEnterSVGTextChunk(Box: TLayoutText);
    procedure AppendAtomicInline(Box: TLayoutObject);
    procedure AppendBlockInInline(Box: TLayoutObject);
    procedure EnterBidiContext(Node: TLayoutObject; Enter, Exit_: WideChar); overload;
    procedure EnterBidiContext(Node: TLayoutObject; Style: TComputedStyle; LtrEnter, RtlEnter, Exit_: WideChar);
      overload;
    procedure ExitBidiContexts(Node: TLayoutObject);
    procedure EnterBlock;
    procedure ExitBlock;
    procedure EnterInline(Node: TLayoutInline);
    procedure ExitInline(Node: TLayoutObject);
    procedure Collect;
  public
    constructor Create(Block: TLayoutBlockFlow; const Chunks: TArray<TSVGTextChunkOffsets> = nil);
    function Build: TInlineNodeData;
  end;

function IsControlItemCharacter(C: WideChar): Boolean; inline;
begin
  Result := (C = #10) or (C = #9) or (C = kZeroWidthNonJoiner) or (C = #13) or (C = #12);
end;

{ I goes from the first space to the character after the last. True if there was a line feed }
function MoveToEndOfSpaces(const Text: UnicodeString; var I: SizeInt): Boolean;
begin
  Result := False;
  while (I <= Length(Text)) and IsCollapsibleSpace(Text[I]) do
  begin
    Result := Result or (Text[I] = #10);
    Inc(I);
  end;
end;

{ TInlineItemsBuilder }

constructor TInlineItemsBuilder.Create(Block: TLayoutBlockFlow; const Chunks: TArray<TSVGTextChunkOffsets>);
begin
  FChunks := Chunks;
  FBlock := Block;
  FIsBlockLevel := True;
end;

{ FText may be longer than FLength }
procedure TInlineItemsBuilder.AddText(const Text: UnicodeString);
begin
  if FLength + Length(Text) > Length(FText) then
    SetLength(FText, (FLength + Length(Text)) * 2);
  if Text <> '' then
    Move(Text[1], FText[FLength + 1], Length(Text) * SizeOf(WideChar));
  Inc(FLength, Length(Text));
end;

procedure TInlineItemsBuilder.AddText(C: WideChar);
begin
  if FLength = Length(FText) then
    SetLength(FText, FLength * 2 + 16);
  Inc(FLength);
  FText[FLength] := C;
end;

{ it ends where the text ends now }
function TInlineItemsBuilder.AddItem(ItemType: TInlineItemType; Start: LongInt; Box: TLayoutObject): TInlineItem;
begin
  Result := TInlineItem.Create(ItemType, Start, FLength, Box);
  if FCount = Length(FItems) then
    SetLength(FItems, FCount * 2 + 8);
  FItems[FCount] := Result;
  Inc(FCount);
end;

function TInlineItemsBuilder.LastItemToCollapseWith: TInlineItem;
var
  I: SizeInt;
begin
  for I := FCount - 1 downto 0 do
    if FItems[I].EndCollapseType <> TCollapseType.kOpaqueToCollapsing then
      Exit(FItems[I]);
  Result := nil;
end;

{ beside U+200B a line feed is nothing. SpaceIndex is where the space is or would be }
function TInlineItemsBuilder.ShouldRemoveNewline(SpaceIndex: LongInt; const Text: UnicodeString; After: SizeInt):
  Boolean;
begin
  Result := ((SpaceIndex > 0) and (FText[SpaceIndex] = kZeroWidthSpace)) or
    ((After <= Length(Text)) and (Text[After] = kZeroWidthSpace));
end;

procedure TInlineItemsBuilder.ShiftItemsAfter(Item: TInlineItem; Delta: LongInt);
var
  I: SizeInt;
begin
  I := FCount - 1;
  while FItems[I] <> Item do
  begin
    FItems[I].SetOffset(FItems[I].StartOffset + Delta, FItems[I].EndOffset + Delta);
    Dec(I);
  end;
end;

procedure TInlineItemsBuilder.RemoveTrailingSpace(Item: TInlineItem);
begin
  if Item.ItemType <> TInlineItemType.kText then
    Exit;
  Delete(FText, Item.EndOffset, 1);
  Dec(FLength);
  Dec(Item.EndOffset);
  Item.EndCollapseType := TCollapseType.kCollapsed;
  ShiftItemsAfter(Item, -1);
end;

procedure TInlineItemsBuilder.RemoveTrailingSpaceIfExists;
var
  Item: TInlineItem;
begin
  Item := LastItemToCollapseWith;
  if (Item <> nil) and (Item.EndCollapseType = TCollapseType.kCollapsible) then
    RemoveTrailingSpace(Item);
end;

procedure TInlineItemsBuilder.RestoreTrailingSpaceIfRemoved;
var
  Item: TInlineItem;
begin
  Item := LastItemToCollapseWith;
  if (Item = nil) or (Item.EndCollapseType <> TCollapseType.kCollapsed) then
    Exit;
  Insert(UnicodeString(' '), FText, Item.EndOffset + 1);
  Inc(FLength);
  Inc(Item.EndOffset);
  Item.EndCollapseType := TCollapseType.kCollapsible;
  ShiftItemsAfter(Item, 1);
end;

{ --- pieces of text --- }

procedure TInlineItemsBuilder.AppendTextItem(const Text: UnicodeString; Box: TLayoutObject; ItemType: TInlineItemType);
var
  Start: LongInt;
begin
  Start := FLength;
  AddText(Text);
  AddItem(ItemType, Start, Box);
  FIsBlockLevel := False;
end;

procedure TInlineItemsBuilder.AppendEmptyTextItem(Box: TLayoutObject);
var
  Item: TInlineItem;
begin
  Item := AddItem(TInlineItemType.kText, FLength, Box);
  Item.EndCollapseType := TCollapseType.kOpaqueToCollapsing;
  Item.IsEmptyItem := True;
  Item.IsBlockLevel := True;
end;

function TInlineItemsBuilder.AppendCharacter(ItemType: TInlineItemType; C: WideChar; Box: TLayoutObject): TInlineItem;
begin
  AddText(C);
  Result := AddItem(ItemType, FLength - 1, Box);
  FIsBlockLevel := FIsBlockLevel and Result.IsBlockLevel;
end;

function TInlineItemsBuilder.AppendOpaque(ItemType: TInlineItemType; C: WideChar; Box: TLayoutObject): TInlineItem;
begin
  Result := AppendCharacter(ItemType, C, Box);
  Result.EndCollapseType := TCollapseType.kOpaqueToCollapsing;
end;

procedure TInlineItemsBuilder.AppendOpaque(ItemType: TInlineItemType; Box: TLayoutObject);
var
  Item: TInlineItem;
begin
  Item := AddItem(ItemType, FLength, Box);
  Item.EndCollapseType := TCollapseType.kOpaqueToCollapsing;
  FIsBlockLevel := FIsBlockLevel and Item.IsBlockLevel;
end;

function TInlineItemsBuilder.AppendBreakOpportunity(Box: TLayoutObject): TInlineItem;
begin
  Result := AppendOpaque(TInlineItemType.kControl, kZeroWidthSpace, Box);
  Result.TextType := TTextItemType.kFlowControl;
end;

procedure TInlineItemsBuilder.AppendGeneratedBreakOpportunity(Box: TLayoutObject);
begin
  if FBlock.IsSVGText then
    Exit;
  AppendBreakOpportunity(Box).IsGeneratedForLineBreak := True;
end;

{ all bidi contexts end before it and begin anew after it }
procedure TInlineItemsBuilder.AppendForcedBreak(Box: TLayoutObject);
var
  I: SizeInt;
  Item: TInlineItem;
begin
  for I := High(FBidiContext) downto 0 do
    AppendOpaque(TInlineItemType.kBidiControl, FBidiContext[I].Exit_, Box);
  Item := AppendCharacter(TInlineItemType.kControl, #10, Box);
  Item.TextType := TTextItemType.kForcedLineBreak;
  Item.EndCollapseType := TCollapseType.kCollapsible;
  for I := 0 to High(FBidiContext) do
    AppendOpaque(TInlineItemType.kBidiControl, FBidiContext[I].Enter, Box);
  FIsBisectDisabled := True;
end;

procedure TInlineItemsBuilder.AppendForcedBreakCollapseWhitespace(Box: TLayoutObject);
begin
  RemoveTrailingSpaceIfExists;
  AppendForcedBreak(Box);
end;

procedure TInlineItemsBuilder.AppendCollapseWhitespace(const Text: UnicodeString; Box: TLayoutObject);
var
  I, WordStart: SizeInt;
  Start: LongInt;
  HasNewline, InsertsSpace: Boolean;
  Item: TInlineItem;
  EndCollapse: TCollapseType;
begin
  EndCollapse := TCollapseType.kNotCollapsible;
  HasNewline := False;
  I := 1;
  Item := LastItemToCollapseWith;
  if IsCollapsibleSpace(Text[1]) then
  begin
    HasNewline := MoveToEndOfSpaces(Text, I);
    if HasNewline and (Length(Text) = 1) and Box.IsBR then
    begin
      AppendForcedBreakCollapseWhitespace(Box);
      Exit;
    end;
    InsertsSpace := False;
    if Item <> nil then
      if Item.EndCollapseType = TCollapseType.kNotCollapsible then
        InsertsSpace := True
      { it has one at its end already }
      else if (HasNewline or Item.IsEndCollapsibleNewline) and (Item.ItemType = TInlineItemType.kText) and
        ShouldRemoveNewline(Item.EndOffset - 1, Text, I) then
      begin
        RemoveTrailingSpace(Item);
        HasNewline := False;
      end
      else if not Item.Style.ShouldWrapLine and Box.Style.ShouldWrapLine and
        ((Item.ItemType <> TInlineItemType.kControl) or (FText[Item.StartOffset + 1] <> #10)) then
        AppendGeneratedBreakOpportunity(Box);
    if HasNewline and ShouldRemoveNewline(FLength, Text, I) then
    begin
      InsertsSpace := False;
      HasNewline := False;
    end;
    Start := FLength;
    if InsertsSpace then
      AddText(' ');
    if I > Length(Text) then
      EndCollapse := TCollapseType.kCollapsible;
  end
  else
  begin
    if (Item <> nil) and (Item.EndCollapseType = TCollapseType.kCollapsible) and Item.IsEndCollapsibleNewline and
      ShouldRemoveNewline(Item.EndOffset - 1, Text, 1) then
      RemoveTrailingSpace(Item);
    Start := FLength;
  end;

  while I <= Length(Text) do
  begin
    WordStart := I;
    while (I <= Length(Text)) and not IsCollapsibleSpace(Text[I]) do
      Inc(I);
    AddText(Copy(Text, WordStart, I - WordStart));
    EndCollapse := TCollapseType.kNotCollapsible;
    if I > Length(Text) then
      Break;
    HasNewline := MoveToEndOfSpaces(Text, I);
    if HasNewline and ShouldRemoveNewline(FLength, Text, I) then
      HasNewline := False
    else
    begin
      AddText(' ');
      EndCollapse := TCollapseType.kCollapsible;
    end;
  end;

  if FLength = Start then
  begin
    AppendEmptyTextItem(Box);
    Exit;
  end;
  Item := AddItem(TInlineItemType.kText, Start, Box);
  Item.EndCollapseType := EndCollapse;
  Item.IsEndCollapsibleNewline := HasNewline;
  FIsBlockLevel := False;
end;

procedure TInlineItemsBuilder.AppendPreserveNewline(const Text: UnicodeString; Box: TLayoutObject);
var
  Start, I: SizeInt;
begin
  Start := 1;
  while Start <= Length(Text) do
  begin
    if Text[Start] = #10 then
    begin
      AppendForcedBreakCollapseWhitespace(Box);
      Inc(Start);
      Continue;
    end;
    I := Start + 1;
    while (I <= Length(Text)) and (Text[I] <> #10) do
      Inc(I);
    AppendCollapseWhitespace(Copy(Text, Start, I - Start), Box);
    Start := I;
  end;
end;

{ with white-space: pre-wrap a line may end after the spaces that it begins with }
procedure TInlineItemsBuilder.InsertBreakAfterLeadingSpaces(const Text: UnicodeString; Box: TLayoutObject;
  var Start: SizeInt);
var
  I: SizeInt;
begin
  if Box.Style.ShouldCollapseWhiteSpaces or not Box.Style.ShouldWrapLine or (Start > Length(Text)) or
    (Text[Start] <> ' ') then
    Exit;
  if Start > 1 then
  begin
    if Text[Start - 1] <> #10 then
      Exit;
  end
  else if (FLength > 0) and (FText[FLength] <> #10) then
    Exit;
  I := Start + 1;
  while (I <= Length(Text)) and (Text[I] = ' ') do
    Inc(I);
  AppendTextItem(Copy(Text, Start, I - Start), Box);
  AppendGeneratedBreakOpportunity(Box);
  Start := I;
end;

procedure TInlineItemsBuilder.AppendPreserveWhitespace(const Text: UnicodeString; Box: TLayoutObject);
var
  Start, Control: SizeInt;

  function FindControl(From: SizeInt): SizeInt;
  begin
    Result := From;
    while (Result <= Length(Text)) and not IsControlItemCharacter(Text[Result]) do
      Inc(Result);
  end;

begin
  Start := 1;
  InsertBreakAfterLeadingSpaces(Text, Box, Start);
  Control := FindControl(Start);
  while Start <= Length(Text) do
  begin
    if Control <> Start then
    begin
      AppendTextItem(Copy(Text, Start, Control - Start), Box);
      Start := Control;
      Continue;
    end;
    case Text[Start] of
      #10:
        begin
          AppendForcedBreak(Box);
          Inc(Start);
          InsertBreakAfterLeadingSpaces(Text, Box, Start);
        end;
      #9:
        begin
          Control := Start;
          while (Control <= Length(Text)) and (Text[Control] = #9) do
            Inc(Control);
          AppendTextItem(Copy(Text, Start, Control - Start), Box, TInlineItemType.kControl);
          FItems[FCount - 1].TextType := TTextItemType.kFlowControl;
          Start := Control;
          FIsScoreDisabled := True;
        end;
      kZeroWidthNonJoiner:
        begin
          { it begins a piece of its own, but is part of the text }
          Control := FindControl(Start + 1);
          Continue;
        end;
    else
      AppendCharacter(TInlineItemType.kControl, Text[Start], Box).TextType := TTextItemType.kFlowControl;
      Inc(Start);
    end;
    Control := FindControl(Start);
  end;
end;

{ --- children --- }

procedure TInlineItemsBuilder.AppendText(Box: TLayoutText);
begin
  if Box is TLayoutWordBreak then
  begin
    AppendBreakOpportunity(Box);
    Exit;
  end;
  if Box.Text = '' then
  begin
    AppendEmptyTextItem(Box);
    Exit;
  end;
  RestoreTrailingSpaceIfRemoved;
  if (FChunks <> nil) and AppendTextChunks(Box) then
    Exit;
  if Box.Style.ShouldPreserveWhiteSpaces then
    AppendPreserveWhitespace(Box.Text, Box)
  else if Box.Style.ShouldPreserveBreaks and (Box.SVG = nil) then
    AppendPreserveNewline(Box.Text, Box)
  else
    AppendCollapseWhitespace(Box.Text, Box);
end;

{ the bidi contexts end where a chunk does and begin anew with the next one }
procedure TInlineItemsBuilder.ExitAndEnterSVGTextChunk(Box: TLayoutText);
var
  I: SizeInt;
begin
  for I := High(FBidiContext) downto 0 do
    AppendOpaque(TInlineItemType.kBidiControl, FBidiContext[I].Exit_, Box);
  for I := 0 to High(FBidiContext) do
    AppendOpaque(TInlineItemType.kBidiControl, FBidiContext[I].Enter, Box);
end;

{ False if it is in one piece }
function TInlineItemsBuilder.AppendTextChunks(Box: TLayoutText): Boolean;
var
  I, Start, Offset: SizeInt;

  procedure Append(Finish: SizeInt);
  begin
    if Finish <= Start then
      Exit;
    if Box.Style.ShouldCollapseWhiteSpaces then
      AppendCollapseWhitespace(Copy(Box.Text, Start + 1, Finish - Start), Box)
    else
      AppendPreserveWhitespace(Copy(Box.Text, Start + 1, Finish - Start), Box);
  end;

begin
  I := High(FChunks);
  while (I >= 0) and (FChunks[I].LayoutObject <> Box) do
    Dec(I);
  if I < 0 then
    Exit(False);
  Start := 0;
  for Offset in FChunks[I].Offsets do
  begin
    Append(Offset);
    ExitAndEnterSVGTextChunk(Box);
    Start := Offset;
  end;
  Append(Length(Box.Text));
  Result := True;
end;

procedure TInlineItemsBuilder.AppendAtomicInline(Box: TLayoutObject);
begin
  RestoreTrailingSpaceIfRemoved;
  AppendCharacter(TInlineItemType.kAtomicInline, kObjectReplacement, Box);
  if FBoxes <> nil then
    TLayoutInline(FBoxes[High(FBoxes)].Item.LayoutObject).ShouldCreateBoxFragment := True;
end;

procedure TInlineItemsBuilder.AppendBlockInInline(Box: TLayoutObject);
begin
  RemoveTrailingSpaceIfExists;
  AppendCharacter(TInlineItemType.kBlockInInline, kObjectReplacement, Box).EndCollapseType :=
    TCollapseType.kCollapsible;
  if Box.Parent is TLayoutInline then
    TLayoutInline(Box.Parent).ShouldCreateBoxFragment := True;
  FIsBisectDisabled := True;
end;

{ --- the direction of text --- }

procedure TInlineItemsBuilder.EnterBidiContext(Node: TLayoutObject; Enter, Exit_: WideChar);
var
  Context: TBidiContext;
begin
  AppendOpaque(TInlineItemType.kBidiControl, Enter, nil);
  Context.Node := Node;
  Context.Enter := Enter;
  Context.Exit_ := Exit_;
  Insert(Context, FBidiContext, Length(FBidiContext));
  FHasBidiControls := True;
end;

procedure TInlineItemsBuilder.EnterBidiContext(Node: TLayoutObject; Style: TComputedStyle; LtrEnter, RtlEnter,
  Exit_: WideChar);
begin
  if Style.GetDirection = TTextDirection.kLtr then
    EnterBidiContext(Node, LtrEnter, Exit_)
  else
    EnterBidiContext(Node, RtlEnter, Exit_);
end;

procedure TInlineItemsBuilder.ExitBidiContexts(Node: TLayoutObject);
begin
  while (FBidiContext <> nil) and (FBidiContext[High(FBidiContext)].Node = Node) do
  begin
    AppendOpaque(TInlineItemType.kBidiControl, FBidiContext[High(FBidiContext)].Exit_, nil);
    SetLength(FBidiContext, High(FBidiContext));
  end;
end;

procedure TInlineItemsBuilder.EnterBlock;
var
  Style: TComputedStyle;
begin
  Style := FBlock.Style;
  if (FChunks <> nil) and (Style.WebkitRtlOrdering <> Kw.kVisual) then
    EnterBidiContext(nil, Style, kLeftToRightIsolate, kRightToLeftIsolate, kPopDirectionalIsolate);
  if Style.WebkitRtlOrdering = Kw.kVisual then
    EnterBidiContext(nil, Style, kLeftToRightOverride, kRightToLeftOverride, kPopDirectionalFormatting)
  else
    case Style.UnicodeBidi of
      Kw.kBidiOverride, Kw.kIsolateOverride:
        EnterBidiContext(nil, Style, kLeftToRightOverride, kRightToLeftOverride, kPopDirectionalFormatting);
      Kw.kPlaintext:
        begin
          FHasBidiControls := True;
          FHasPlainText := True;
        end;
    else
      if Style.GetDirection = TTextDirection.kRtl then
        FHasBidiControls := True;
    end;
  { a list item without content is as high as a line }
  if Style.IsDisplayListItem_ and not IsWordValue(Style.ListStyleType, Kw.kNone) then
    FIsBlockLevel := False;
end;

procedure TInlineItemsBuilder.ExitBlock;
begin
  ExitBidiContexts(nil);
  RemoveTrailingSpaceIfExists;
end;

function NeedsBoxByItself(Style: TComputedStyle): Boolean;
begin
  Result := Style.HasBoxDecorationBackground or Style.MayHavePadding or Style.MayHaveMargin or Style.HasOutline;
end;

function InitialShouldCreateBoxFragment(Node: TLayoutInline): Boolean;
var
  Style: TComputedStyle;
begin
  Style := Node.Style;
  Result := (Node.SVG <> nil) or Node.CanContainAbsolute or NeedsBoxByItself(Style) or (Style.Position <> Kw.kStatic) or
    HasGroupingProperty(Style) or Node.ShouldApplyPaintContainment or
    Node.ShouldApplyLayoutContainment or ((Node.FirstLineStyle <> Style) and NeedsBoxByItself(Node.FirstLineStyle));
end;

procedure TInlineItemsBuilder.EnterInline(Node: TLayoutInline);
var
  Info: TBoxInfo;
  Parent: ^TBoxInfo;
  Style: TComputedStyle;
begin
  Style := Node.Style;
  if Style.WebkitRtlOrdering <> Kw.kVisual then
    case Style.UnicodeBidi of
      Kw.kEmbed:
        EnterBidiContext(Node, Style, kLeftToRightEmbedding, kRightToLeftEmbedding, kPopDirectionalFormatting);
      Kw.kBidiOverride:
        EnterBidiContext(Node, Style, kLeftToRightOverride, kRightToLeftOverride, kPopDirectionalFormatting);
      Kw.kIsolate: EnterBidiContext(Node, Style, kLeftToRightIsolate, kRightToLeftIsolate, kPopDirectionalIsolate);
      Kw.kPlaintext:
        begin
          FHasPlainText := True;
          EnterBidiContext(Node, kFirstStrongIsolate, kPopDirectionalIsolate);
        end;
      Kw.kIsolateOverride:
        begin
          EnterBidiContext(Node, kFirstStrongIsolate, kPopDirectionalIsolate);
          EnterBidiContext(Node, Style, kLeftToRightOverride, kRightToLeftOverride, kPopDirectionalFormatting);
        end;
    end;
  AppendOpaque(TInlineItemType.kOpenTag, Node);

  Info.Item := FItems[FCount - 1];
  Info.ItemIndex := FCount - 1;
  Info.TextMetrics := Default(TFontHeight);
  if Style.Font.PrimaryFont <> nil then
    Info.TextMetrics := Style.Font.PrimaryFont.FontMetrics.GetFontHeight;
  if FBoxes <> nil then
  begin
    Parent := @FBoxes[High(FBoxes)];
    if Style.MayHaveMargin or not IsWordValue(Style.VerticalAlign, Kw.kBaseline) or
      (Parent.TextMetrics <> Info.TextMetrics) then
      TLayoutInline(Parent.Item.LayoutObject).ShouldCreateBoxFragment := True;
  end;
  Insert(Info, FBoxes, Length(FBoxes));
end;

procedure TInlineItemsBuilder.ExitInline(Node: TLayoutObject);
var
  Info: TBoxInfo;
  I: SizeInt;
begin
  Info := FBoxes[High(FBoxes)];
  SetLength(FBoxes, High(FBoxes));
  if not TLayoutInline(Node).ShouldCreateBoxFragment then
  begin
    { one with nothing in it has a place all the same }
    I := FCount - 1;
    while (I > Info.ItemIndex) and (FItems[I].IsEmptyItem or FItems[I].IsCollapsibleSpaceOnly) do
      Dec(I);
    if (I = Info.ItemIndex) and ((Node.Element = nil) or (Node.Element.HTMLTag <> kAreaTag)) then
      TLayoutInline(Node).ShouldCreateBoxFragment := True;
  end;
  AppendOpaque(TInlineItemType.kCloseTag, Node);
  ExitBidiContexts(Node);
end;

procedure TInlineItemsBuilder.Collect;
var
  Node: TLayoutObject;
begin
  EnterBlock;
  Node := FBlock.FirstChild;
  while Node <> nil do
  begin
    if Node.IsText then
    begin
      if Node.Style.Font.PrimaryFont <> nil then
      begin
        AppendText(TLayoutText(Node));
        if SymbolNameOf(Node) <> '' then
          FItems[FCount - 1].TextType := TTextItemType.kSymbolMarker;
      end;
    end
    else if Node.IsFloating then
    begin
      AppendOpaque(TInlineItemType.kFloating, Node);
      FHasFloats := True;
      FIsBisectDisabled := True;
    end
    else if Node.IsOutOfFlow then
    begin
      AppendOpaque(TInlineItemType.kOutOfFlowPositioned, Node);
      FHasOutOfFlow := True;
    end
    else if Node.IsAtomicInline then
    begin
      if Node.IsOutsideListMarker then
        AppendOpaque(TInlineItemType.kListMarker, Node)
      else if Node.IsLayoutBlockFlow and TLayoutBlockFlow(Node).IsInitialLetterBox then
      begin
        AppendOpaque(TInlineItemType.kInitialLetterBox, kObjectReplacement, Node);
        FHasInitialLetterBox := True;
        FIsBisectDisabled := True;
        FIsScoreDisabled := True;
      end
      else
        AppendAtomicInline(Node);
    end
    else if Node.IsLayoutInline then
    begin
      TLayoutInline(Node).ShouldCreateBoxFragment := InitialShouldCreateBoxFragment(TLayoutInline(Node));
      EnterInline(TLayoutInline(Node));
      if Node.FirstChild <> nil then
      begin
        Node := Node.FirstChild;
        Continue;
      end;
      ExitInline(Node);
    end
    else
      AppendBlockInInline(Node);

    while (Node <> nil) and (Node.NextSibling = nil) do
    begin
      Node := Node.Parent;
      if Node = FBlock then
        Node := nil
      else
        ExitInline(Node);
    end;
    if Node <> nil then
      Node := Node.NextSibling;
  end;
  ExitBlock;
end;

function TInlineItemsBuilder.Build: TInlineNodeData;
begin
  Collect;
  Result := TInlineNodeData.Create;
  SetLength(FText, FLength);
  SetLength(FItems, FCount);
  Result.Text := FText;
  Result.Items := FItems;
  Result.IsBidiEnabled := FHasBidiControls or MaybeBidiRtl(SV(FText));
  Result.HasFloats := FHasFloats;
  Result.HasOutOfFlow := FHasOutOfFlow;
  Result.HasInitialLetterBox := FHasInitialLetterBox;
  Result.IsBlockLevel := FIsBlockLevel;
  Result.IsBisectLineBreakDisabled := FIsBisectDisabled;
  Result.IsScoreLineBreakDisabled := FIsScoreDisabled;
end;

{ --- levels, scripts and orientation --- }

{ the items from Index on up to EndOffset get that level. The next one is the result }
function SetBidiLevel(Data: TInlineItemsData; Index: LongInt; EndOffset: LongInt; Level: UBiDiLevel;
  OutOfFlowCount: LongInt): LongInt;
var
  Item, Copy: TInlineItem;

  procedure SetLevel;
  begin
    Item.BidiLevel := Level;
    if (OutOfFlowCount > 0) and Item.IsFloatingOrOutOfFlow then
      Dec(OutOfFlowCount);
  end;

begin
  repeat
    Item := Data.Items[Index];
    SetLevel;
    Inc(Index);
  until Item.EndOffset >= EndOffset;
  if Item.EndOffset > EndOffset then
  begin
    Copy := TInlineItem.CreateCopy(Item);
    Item.SetOffset(Item.StartOffset, EndOffset);
    Copy.SetOffset(EndOffset, Copy.EndOffset);
    Insert(Copy, Data.Items, Index);
    Exit(Index);
  end;
  while Index < Length(Data.Items) do
  begin
    Item := Data.Items[Index];
    if (Item.Length > 0) or ((Item.ItemType <> TInlineItemType.kCloseTag) and (OutOfFlowCount = 0)) then
      Break;
    SetLevel;
    Inc(Index);
  end;
  Result := Index;
end;

procedure SegmentBidiRuns(Block: TLayoutBlockFlow; Data: TInlineNodeData);
var
  Bidi: TUBiDi;
  Text: UnicodeString;
  Level: UBiDiLevel;
  { where floats and such are in Text }
  OutOfFlow: TArray<LongInt>;
  Last, I, ItemIndex, Passed, InRun: LongInt;
  Start, Limit: SizeInt;
begin
  Data.BaseDirection := TTextDirection.kLtr;
  if not Data.IsBidiEnabled then
    Exit;
  if Block.Style.UnicodeBidi = Kw.kPlaintext then
    Level := UBIDI_DEFAULT_LTR
  else
    Level := Ord(Block.Style.GetDirection = TTextDirection.kRtl);
  Bidi := TUBiDi.Create;
  try
    Bidi.SetPara(SV(Data.Text), Level);
    Data.BaseDirection := DirectionFromLevel(Bidi.ParaLevel);
    if (Bidi.Direction <> TBiDiDirection.Mixed) and (Data.BaseDirection = TTextDirection.kLtr) and
      (Bidi.Direction = TBiDiDirection.Ltr) then
    begin
      Data.IsBidiEnabled := False;
      Exit;
    end;

    { these have a level too, although they are not in the text }
    OutOfFlow := nil;
    if Data.HasFloats or Data.HasOutOfFlow then
    begin
      Text := '';
      Last := 0;
      for I := 0 to High(Data.Items) do
        if Data.Items[I].IsFloatingOrOutOfFlow then
        begin
          Text := Text + Copy(Data.Text, Last + 1, Data.Items[I].StartOffset - Last);
          Last := Data.Items[I].StartOffset;
          Insert(Length(Text), OutOfFlow, Length(OutOfFlow));
          Text := Text + kObjectReplacement;
        end;
      Text := Text + Copy(Data.Text, Last + 1, Length(Data.Text));
      Bidi.SetPara(SV(Text), Level);
    end;

    Passed := 0;
    ItemIndex := 0;
    Start := 0;
    while Start < Bidi.Length do
    begin
      Bidi.GetLogicalRun(Start, Limit, Level);
      InRun := 0;
      while (Passed < Length(OutOfFlow)) and (Limit > OutOfFlow[Passed]) do
      begin
        Inc(Passed);
        Inc(InRun);
      end;
      ItemIndex := SetBidiLevel(Data, ItemIndex, Limit - Passed, Level, InRun);
      Start := Limit;
    end;
  finally
    Bidi.Free;
  end;
end;

function HasNonLatinCharacters(const Text: UnicodeString): Boolean;
var
  I: SizeInt;
begin
  for I := 1 to Length(Text) do
    if (Ord(Text[I]) >= $100) and (Text[I] <> kObjectReplacement) then
      Exit(True);
  Result := False;
end;

procedure SegmentScriptRuns(Data: TInlineNodeData);
var
  Segmenter: TRunSegmenter;
  Range: TRunSegmenterRange;
begin
  if Data.Text = '' then
    Exit;
  if not HasNonLatinCharacters(Data.Text) and not Data.IsBidiEnabled then
  begin
    AddRange(Data.Segments, TRunSegmenterRange.Create(0, Length(Data.Text), USCRIPT_LATIN));
    Exit;
  end;
  Segmenter := TRunSegmenter.Create(SV(Data.Text), kFontHorizontal);
  while Segmenter.Consume(Range) do
    AddRange(Data.Segments, Range);
end;

procedure SegmentFontOrientation(Data: TInlineNodeData);
var
  I, J: SizeInt;
  Item: TInlineItem;
  Iterator: TOrientationIterator;
  Start, Limit: LongInt;
  Orientation: TRenderOrientation;
  Result_, Part: TRunSegmenterRanges;
begin
  Result_ := nil;
  for I := 0 to High(Data.Items) do
  begin
    Item := Data.Items[I];
    if (Item.ItemType <> TInlineItemType.kText) or (Item.Length = 0) or
      (Item.Style.Font.Description.Orientation <> kFontVerticalMixed) then
    begin
      Insert(SegmentsWithin(Data.Segments, Item.StartOffset, Item.EndOffset), Result_, Length(Result_));
      Continue;
    end;
    Iterator := TOrientationIterator.Create(SV(Copy(Data.Text, Item.StartOffset + 1, Item.Length)));
    Start := 0;
    while Iterator.Consume(Limit, Orientation) do
    begin
      Part := SegmentsWithin(Data.Segments, Item.StartOffset + Start, Item.StartOffset + Limit);
      for J := 0 to High(Part) do
        Part[J].RenderOrientation := Orientation;
      Insert(Part, Result_, Length(Result_));
      Start := Limit;
    end;
  end;
  Data.Segments := Result_;
end;

{ --- shaping --- }

function ShouldBreakShapingAtBox(Item: TInlineItem; Side: TLogicalDirection): Boolean;
var
  Style: TComputedStyle;
  Borders: TBoxStrut;
begin
  Style := Item.Style;
  Borders := ToLogicalStrut(Style.UsedBorderWidths, Style.GetWritingDirection);
  Result := not Style.LogicalPadding(Side).IsZero or
    not Style.MarginsFor(Style.GetWritingDirection, Side).IsZero or
    not IsWordValue(Style.VerticalAlign, Kw.kBaseline);
  if Side = TLogicalDirection.kInlineStart then
    Result := Result or not Borders.InlineStart.IsZero
  else
    Result := Result or not Borders.InlineEnd.IsZero;
end;

{ --- room between Chinese or Japanese and other letters --- }

procedure ApplyTextAutoSpace(Block: TLayoutBlockFlow; Data: TInlineItemsData);
var
  LastType, CharType: TEastAsianSpacingType;
  IsChinese: Boolean;
  Position, Next, ItemIndex: LongInt;
  C: LongInt;
  { before these characters of the item at ItemIndex }
  Offsets: TArray<TOffsetWithSpacing>;

  function Resolve(Value: TEastAsianSpacingType): TEastAsianSpacingType;
  begin
    if Value <> TEastAsianSpacingType.kConditional then
      Result := Value
    else if IsChinese then
      Result := TEastAsianSpacingType.kNarrow
    else
      Result := TEastAsianSpacingType.kOther;
  end;

  function IsDisabled(Item: TInlineItem): Boolean;
  begin
    Result := (Item.LayoutObject = nil) or (Item.ShapeResult = nil) or (Item.Style.TextAutospace <> Kw.kNormal) or
      (Item.Style.Font.Description.Orientation = kFontVerticalUpright);
  end;

  procedure Apply(Item: TInlineItem);
  var
    I: SizeInt;
  begin
    if Offsets = nil then
      Exit;
    for I := 0 to High(Offsets) do
      Offsets[I].Spacing := Item.Font.TextAutoSpaceInlineSize;
    Item.ShapeResult := TShapeResult.CreateCopy(Item.ShapeResult);
    Item.ShapeResult.ApplyTextAutoSpacing(Offsets);
    Offsets := nil;
  end;

  procedure Add(Offset: LongInt);
  var
    Space: TOffsetWithSpacing;
  begin
    Space.Offset := Offset;
    Space.Spacing := 0;
    Insert(Space, Offsets, Length(Offsets));
  end;

  { False if the item that it is in has none }
  function InsertSpaceBefore(Offset: LongInt): Boolean;
  var
    Last: TInlineItem;
    AtEnd, IsLastDisabled: Boolean;
  begin
    if Offset < Data.Items[ItemIndex].EndOffset then
    begin
      if IsDisabled(Data.Items[ItemIndex]) then
        Exit(False);
      Add(Offset);
      Exit(True);
    end;
    { between two items it belongs to the first, if that runs from left to right }
    Last := Data.Items[ItemIndex];
    AtEnd := (Offset = Last.EndOffset) and (Last.Direction = TTextDirection.kLtr) and (Last.Length > 0) and
      not IsDisabled(Last);
    IsLastDisabled := False;
    while Offset >= Data.Items[ItemIndex].EndOffset do
    begin
      if Data.Items[ItemIndex].Length > 0 then
        IsLastDisabled := IsDisabled(Data.Items[ItemIndex]);
      Inc(ItemIndex);
    end;
    Result := not IsDisabled(Data.Items[ItemIndex]);
    if not Result or (IsLastDisabled and (Offset = Data.Items[ItemIndex].StartOffset)) then
      Apply(Last)
    else if AtEnd then
    begin
      Add(Offset);
      Apply(Last);
    end
    else
    begin
      Apply(Last);
      Add(Offset);
    end;
  end;

begin
  { it needs characters of both kinds }
  Position := 1;
  while (Position <= Length(Data.Text)) and not MayNeedEastAsianSpacing(Ord(Data.Text[Position])) do
    Inc(Position);
  if Position > Length(Data.Text) then
    Exit;
  IsChinese := (Block.Style.Font.Description.Locale <> nil) and
    Block.Style.Font.Description.Locale.IsMacrolanguageChinese;
  Offsets := nil;
  ItemIndex := 0;
  LastType := TEastAsianSpacingType.kOther;
  Position := 0;
  while Position < Length(Data.Text) do
  begin
    C := Ord(Data.Text[Position + 1]);
    Next := Position + 1;
    if (C and $FC00 = $D800) and (Next < Length(Data.Text)) and (Ord(Data.Text[Next + 1]) and $FC00 = $DC00) then
    begin
      C := $10000 + (C - $D800) shl 10 + (Ord(Data.Text[Next + 1]) - $DC00);
      Inc(Next);
    end;
    if not IsGcMark(C) then
    begin
      CharType := GetEastAsianSpacingType(C);
      if (CharType = TEastAsianSpacingType.kWide) or (LastType = TEastAsianSpacingType.kWide) then
      begin
        CharType := Resolve(CharType);
        if (((LastType = TEastAsianSpacingType.kWide) and (CharType = TEastAsianSpacingType.kNarrow)) or
          ((CharType = TEastAsianSpacingType.kWide) and (Resolve(LastType) = TEastAsianSpacingType.kNarrow))) and
          not InsertSpaceBefore(Position) then
        begin
          Position := Data.Items[ItemIndex].EndOffset;
          LastType := TEastAsianSpacingType.kOther;
          Continue;
        end;
      end;
      LastType := CharType;
    end;
    Position := Next;
  end;
  if Offsets <> nil then
    Apply(Data.Items[ItemIndex]);
end;

procedure ShapeText(Block: TLayoutBlockFlow; Data: TInlineItemsData);
var
  Shaper: THarfBuzzShaper;
  Spacing: TShapeResultSpacing;
  Options: TShapeOptions;
  Index, EndIndex, EndOffset: LongInt;
  Start, Item: TInlineItem;
  Font: TFont;
  Shaped: TShapeResult;
  IsNextStartOfParagraph: Boolean;
  Range: TShapeRange;
  Ranges: TArray<TShapeRange>;
begin
  Shaper := THarfBuzzShaper.Create(Data.Text);
  Spacing := TShapeResultSpacing.Create(Data.Text, Block.IsSVGText);
  IsNextStartOfParagraph := True;
  Index := 0;
  while Index < Length(Data.Items) do
  begin
    Start := Data.Items[Index];
    if (Start.ItemType <> TInlineItemType.kText) or (Start.Length = 0) then
    begin
      Inc(Index);
      if not Start.IsOpaqueForTextProcessing then
        IsNextStartOfParagraph := Start.IsForcedLineBreak;
      Continue;
    end;
    Font := Start.Font;
    Options := TShapeOptions.None;
    Options.IsLineStart := IsNextStartOfParagraph;
    Options.HanKerningStart := IsNextStartOfParagraph and
      (Font.Description.TextSpacingTrim = TTextSpacingTrim.kTrimStart) and
      MaybeHanKerningOpen(Ord(Data.Text[Start.StartOffset + 1]));
    IsNextStartOfParagraph := False;
    if Start.TextType = TTextItemType.kSymbolMarker then
    begin
      Start.ShapeResult := TShapeResult.CreateForSpaces(Font, Start.Direction, Start.StartOffset, Start.Length,
        WidthOfSymbol(Start.Style, SymbolNameOf(Start.LayoutObject)).ToFloat);
      Inc(Index);
      Continue;
    end;

    { text that goes on after an inline begins or ends is shaped together }
    Ranges := nil;
    Range.Start := Start.StartOffset;
    Range.End_ := Start.EndOffset;
    Range.Target := nil;
    Insert(Range, Ranges, 0);
    EndOffset := Start.EndOffset;
    EndIndex := Index + 1;
    while EndIndex < Length(Data.Items) do
    begin
      Item := Data.Items[EndIndex];
      if Item.ItemType = TInlineItemType.kText then
      begin
        if Item.Length > 0 then
        begin
          if (Item.TextType = TTextItemType.kSymbolMarker) or (Item.Direction <> Start.Direction) or
            ((Item.Style <> Start.Style) and not Item.Font.IsEqual(Font)) or
            (Data.Text[Item.StartOffset + 1] = kZeroWidthNonJoiner) then
            Break;
          EndOffset := Item.EndOffset;
          Range.Start := Item.StartOffset;
          Range.End_ := Item.EndOffset;
          Insert(Range, Ranges, Length(Ranges));
        end;
      end
      else if Item.ItemType = TInlineItemType.kOpenTag then
      begin
        if ShouldBreakShapingAtBox(Item, TLogicalDirection.kInlineStart) then
          Break;
      end
      else if Item.ItemType = TInlineItemType.kCloseTag then
      begin
        if ShouldBreakShapingAtBox(Item, TLogicalDirection.kInlineEnd) then
          Break;
      end
      else
        Break;
      Inc(EndIndex);
    end;

    Shaped := Shaper.Shape(Font, Start.Direction, Start.StartOffset, EndOffset,
      SegmentsWithin(Data.Segments, Start.StartOffset, EndOffset), Options);
    if Spacing.SetSpacing(Font.Description^) then
      Shaped.ApplySpacing(Spacing);
    if EndOffset = Start.EndOffset then
    begin
      Start.ShapeResult := Shaped;
      Inc(Index);
      Continue;
    end;
    EndOffset := 0;
    while Index < EndIndex do
    begin
      Item := Data.Items[Index];
      Inc(Index);
      if (Item.ItemType <> TInlineItemType.kText) or (Item.Length = 0) then
        Continue;
      Item.ShapeResult := TShapeResult.Create(Item.StartOffset, 0, Shaped.Direction);
      Ranges[EndOffset].Target := Item.ShapeResult;
      Inc(EndOffset);
    end;
    Shaped.CopyRanges(Ranges);
  end;
  ApplyTextAutoSpace(Block, Data);
end;

procedure ShapeTextForFirstLine(Block: TLayoutBlockFlow; Data: TInlineNodeData);
var
  FirstStyle: TComputedStyle;
  First: TInlineItemsData;
  NeedsReshape: Boolean;
  I, J, Start: LongInt;
  Item: TInlineItem;
  Previous: WideChar;
  { where a character of the text is in the new one }
  Places: TArray<LongInt>;
begin
  if not Block.View.UsesFirstLineRules then
    Exit;
  FirstStyle := Block.FirstLineStyle;
  if FirstStyle = Block.Style then
    Exit;
  First := TInlineItemsData.Create;
  NeedsReshape := not FirstStyle.Font.IsEqual(Block.Style.Font);
  First.Text := Data.Text;
  First.Segments := Copy(Data.Segments);
  SetLength(First.Items, Length(Data.Items));
  for I := 0 to High(Data.Items) do
  begin
    First.Items[I] := TInlineItem.CreateCopy(Data.Items[I]);
    First.Items[I].StyleVariant := TStyleVariant.kFirstLine;
  end;
  if not IsWordValue(FirstStyle.TextTransform, Kw.kNone) or not IsWordValue(Block.Style.TextTransform, Kw.kNone) then
  begin
    First.Text := '';
    SetLength(Places, Length(Data.Text) + 1);
    for I := 0 to High(First.Items) do
    begin
      Item := First.Items[I];
      Start := Length(First.Text);
      Previous := ' ';
      if Start > 0 then
        Previous := First.Text[Start];
      if Item.ItemType = TInlineItemType.kText then
        First.Text := First.Text + TLayoutText.TransformText(FirstStyle, Copy(Data.Text, Item.StartOffset + 1,
          Item.Length), Previous)
      else
        First.Text := First.Text + Copy(Data.Text, Item.StartOffset + 1, Item.Length);
      for J := Item.StartOffset to Item.EndOffset do
        if J - Item.StartOffset < Length(First.Text) - Start then
          Places[J] := Start + J - Item.StartOffset
        else
          Places[J] := Length(First.Text);
      Places[Item.EndOffset] := Length(First.Text);
      { it forgets its letters only if it is elsewhere }
      if (Item.StartOffset <> Start) or (Item.EndOffset <> Length(First.Text)) then
        Item.SetOffset(Start, Length(First.Text));
    end;
    for I := 0 to High(First.Segments) do
    begin
      First.Segments[I].Start := Places[First.Segments[I].Start];
      First.Segments[I].End_ := Places[First.Segments[I].End_];
    end;
    NeedsReshape := NeedsReshape or (First.Text <> Data.Text);
  end;
  First.UpdateIndex;
  if NeedsReshape then
    ShapeText(Block, First);
  Data.FirstLineData := First;
  Data.IsScoreLineBreakDisabled := True;
end;

function PrepareInlineNode(Block: TLayoutBlockFlow): TInlineNodeData;
var
  Builder: TInlineItemsBuilder;
  SVG: TSVGInlineNodeData;
  Offsets: TArray<LongInt>;

  procedure Build(const Chunks: TArray<TSVGTextChunkOffsets>);
  begin
    Builder := TInlineItemsBuilder.Create(Block, Chunks);
    try
      Result := Builder.Build;
    finally
      Builder.Free;
    end;
  end;

begin
  Build(nil);
  if Block.IsSVGText then
  begin
    SVG := BuildSVGTextAttributes(Block, Result.Text, Result.Items, Offsets);
    { one letter need not be put in order }
    if (Block.FirstChild <> nil) and not (Block.FirstChild.IsText and (Block.FirstChild.NextSibling = nil) and
      (Length(TLayoutText(Block.FirstChild).Text) <= 1)) then
      FindSVGTextChunks(SVG, Result.Text, Result.Items, Offsets);
    if SVG.ChunkOffsets <> nil then
      Build(SVG.ChunkOffsets);
    Result.SVG := SVG;
  end;
  SegmentBidiRuns(Block, Result);
  SegmentScriptRuns(Result);
  if not IsHorizontalWritingMode(Block.Style.GetWritingMode) then
    SegmentFontOrientation(Result);
  Result.UpdateIndex;
  ShapeText(Block, Result);
  ShapeTextForFirstLine(Block, Result);
end;

end.
