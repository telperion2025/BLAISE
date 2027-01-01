{ blink.inline_items_builder - makes one text of all that is in the lines of a block, without the spaces that do not
  count, finds out what of it runs from right to left, and shapes it. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/inline_items_builder.*, inline_item_segment.*, text_auto_space.*, and
  that part of inline_node.cc. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison.
  BSD licence, see LICENSE.

  What is different here:
  - Nothing is taken over from an earlier layout. The glyphs of texts that were shaped not long ago are found again in
    blink.shape_cache instead. There is no way back from the text to the document.
  - Nothing for ruby and upright digits in vertical text yet. }
unit blink.inline_items_builder;
{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses blink.layout_object, blink.inline_item;

{ collects, orders and shapes the text of the block }
function PrepareInlineNode(Block: TLayoutBlockFlow): TInlineNodeData;

implementation

uses
  base.strings.string_view, icu.uchar, icu.uscript, icu.ubidi, blink.layout_unit, blink.css_value,
  blink.css_value_keywords, blink.computed_style_constants, blink.computed_style, blink.layout_style,
  blink.text_direction, blink.writing_mode, blink.layout_geometry, blink.character, blink.font, blink.font_description,
  blink.font_metrics, blink.run_segmenter, blink.harfbuzz_shaper, blink.shape_cache, blink.shape_result,
  blink.shape_result_spacing,
  blink.qualified_name, blink.dom, blink.constraint_space, blink.layout_result, blink.style_color, blink.length,
  blink.list_marker, blink.svg_text_data, blink.svg_text_layout_attributes_builder;

type
  Kw = TCSSValueID;

const
  { the characters that Unicode has for direction }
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
  { stands for a box in the text }
  kObjectReplacement = #$FFFC;

type
  TBidiContext = record
    { nil for the block }
    Node: TLayoutObject;
    { the characters that begin and end it }
    Enter, Exit_: WideChar;
  end;

  { an inline that is still open }
  TBoxInfo = record
    { where it is in the list, to see if anything comes after it }
    Item: TInlineItem;
    ItemIndex: SizeInt;
    TextMetrics: TFontHeight;
  end;

  TInlineItemsBuilder = class
  { only alive while the row is made }
  private
    FBlock: TLayoutBlockFlow;
    { of a text in an svg, if parts of it are placed by themselves }
    FChunks: TArray<TSVGTextChunkOffsets>;
    FItems: TInlineItems;
    { the lists may be longer than what is used }
    FCount: SizeInt;
    FText: UnicodeString;
    FLength: LongInt;
    { the inlines that are open now }
    FBoxes: TArray<TBoxInfo>;
    FBidiContext: TArray<TBidiContext>;
    { what the finished data will say }
    FHasBidiControls, FHasFloats, FHasOutOfFlow, FHasInitialLetterBox, FIsBlockLevel, FHasPlainText,
      FIsBisectDisabled, FIsScoreDisabled: Boolean;
    procedure AddText(const Text: UnicodeString); overload;
    procedure AddText(C: WideChar); overload;
    { makes an item for the text from Start on }
    function AddItem(ItemType: TInlineItemType; Start: LongInt; Box: TLayoutObject): TInlineItem;
    { the last one that is not looked through, such as a tag }
    function LastItemToCollapseWith: TInlineItem;
    { is a space from a line feed to be left out here? }
    function ShouldRemoveNewline(SpaceIndex: LongInt; const Text: UnicodeString; After: SizeInt): Boolean;
    { their places in the text change by that many }
    procedure ShiftItemsAfter(Item: TInlineItem; Delta: LongInt);
    { the one space at the end of that item goes away }
    procedure RemoveTrailingSpace(Item: TInlineItem);
    { if the last item has one }
    procedure RemoveTrailingSpaceIfExists;
    { a line that ended took a space that is needed after all }
    procedure RestoreTrailingSpaceIfRemoved;

    { the kinds of text that white-space tells apart }
    procedure AppendTextItem(const Text: UnicodeString; Box: TLayoutObject;
      ItemType: TInlineItemType = TInlineItemType.kText);
    procedure AppendEmptyTextItem(Box: TLayoutObject);
    { one character that is an item by itself }
    function AppendCharacter(ItemType: TInlineItemType; C: WideChar; Box: TLayoutObject): TInlineItem;
    { the next space looks through these }
    function AppendOpaque(ItemType: TInlineItemType; C: WideChar; Box: TLayoutObject): TInlineItem; overload;
    procedure AppendOpaque(ItemType: TInlineItemType; Box: TLayoutObject); overload;
    function AppendBreakOpportunity(Box: TLayoutObject): TInlineItem;
    { one that is not in the document }
    procedure AppendGeneratedBreakOpportunity(Box: TLayoutObject);
    procedure AppendForcedBreak(Box: TLayoutObject);
    procedure AppendForcedBreakCollapseWhitespace(Box: TLayoutObject);
    { many spaces become one }
    procedure AppendCollapseWhitespace(const Text: UnicodeString; Box: TLayoutObject);
    { but line feeds stay }
    procedure AppendPreserveNewline(const Text: UnicodeString; Box: TLayoutObject);
    { all stays }
    procedure AppendPreserveWhitespace(const Text: UnicodeString; Box: TLayoutObject);
    procedure InsertBreakAfterLeadingSpaces(const Text: UnicodeString; Box: TLayoutObject; var Start: SizeInt);

    { what is in the block }
    procedure AppendText(Box: TLayoutText);
    { parts that are placed by themselves in an svg }
    function AppendTextChunks(Box: TLayoutText): Boolean;
    procedure ExitAndEnterSVGTextChunk(Box: TLayoutText);
    { a box in the line, such as inline-block }
    procedure AppendAtomicInline(Box: TLayoutObject);
    { a block in an inline: it gets a line of its own }
    procedure AppendBlockInInline(Box: TLayoutObject);
    { the direction changes within the text }
    procedure EnterBidiContext(Node: TLayoutObject; Enter, Exit_: WideChar); overload;
    procedure EnterBidiContext(Node: TLayoutObject; Style: TComputedStyle; LtrEnter, RtlEnter, Exit_: WideChar);
      overload;
    { all that this one began }
    procedure ExitBidiContexts(Node: TLayoutObject);
    procedure EnterBlock;
    procedure ExitBlock;
    procedure EnterInline(Node: TLayoutInline);
    procedure ExitInline(Node: TLayoutObject);
    { goes through all children }
    procedure Collect;
  public
    constructor Create(Block: TLayoutBlockFlow; const Chunks: TArray<TSVGTextChunkOffsets> = nil);
    function Build: TInlineNodeData;
  end;

{ these get an item of their own }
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
  { until something is found that makes a line }
  FIsBlockLevel := True;
end;

{ FText may be longer than FLength }
procedure TInlineItemsBuilder.AddText(const Text: UnicodeString);
begin
  { more room than needed, for the next pieces }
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
  { from the end back }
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

{ their letters are lost, but they have none yet }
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
  { a box does not end with a space }
  if Item.ItemType <> TInlineItemType.kText then
    Exit;
  Delete(FText, Item.EndOffset, 1);
  Dec(FLength);
  Dec(Item.EndOffset);
  { remembered, in case it must come back }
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
  { back at the same place }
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
  { white space stays as it is in the document }
  Start := FLength;
  AddText(Text);
  AddItem(ItemType, Start, Box);
  { there is text, so there will be a line }
  FIsBlockLevel := False;
end;

procedure TInlineItemsBuilder.AppendEmptyTextItem(Box: TLayoutObject);
var
  Item: TInlineItem;
begin
  { nothing is left of the text, but its object needs an item }
  Item := AddItem(TInlineItemType.kText, FLength, Box);
  Item.EndCollapseType := TCollapseType.kOpaqueToCollapsing;
  Item.IsEmptyItem := True;
  Item.IsBlockLevel := True;
end;

function TInlineItemsBuilder.AppendCharacter(ItemType: TInlineItemType; C: WideChar; Box: TLayoutObject): TInlineItem;
begin
  AddText(C);
  Result := AddItem(ItemType, FLength - 1, Box);
  { one item that counts is enough for a line }
  FIsBlockLevel := FIsBlockLevel and Result.IsBlockLevel;
end;

function TInlineItemsBuilder.AppendOpaque(ItemType: TInlineItemType; C: WideChar; Box: TLayoutObject): TInlineItem;
begin
  Result := AppendCharacter(ItemType, C, Box);
  Result.EndCollapseType := TCollapseType.kOpaqueToCollapsing;
end;

{ a tag, a float or the like has no character in the text }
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
  { the line may end here, but nothing is seen }
  Result.TextType := TTextItemType.kFlowControl;
end;

procedure TInlineItemsBuilder.AppendGeneratedBreakOpportunity(Box: TLayoutObject);
begin
  { text in an svg does not break }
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
  { spaces after it go away }
  Item.EndCollapseType := TCollapseType.kCollapsible;
  for I := 0 to High(FBidiContext) do
    AppendOpaque(TInlineItemType.kBidiControl, FBidiContext[I].Enter, Box);
  { text-wrap: balance does not work with it }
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
  { what is at the end of the text decides about the next one }
  EndCollapse := TCollapseType.kNotCollapsible;
  HasNewline := False;
  I := 1;
  Item := LastItemToCollapseWith;
  { spaces at the beginning depend on what came before }
  if IsCollapsibleSpace(Text[1]) then
  begin
    HasNewline := MoveToEndOfSpaces(Text, I);
    { a <br> has a line feed as its text }
    if HasNewline and (Length(Text) = 1) and Box.IsBR then
    begin
      AppendForcedBreakCollapseWhitespace(Box);
      Exit;
    end;
    { a space is put in only if there is none before }
    InsertsSpace := False;
    if Item <> nil then
      if Item.EndCollapseType = TCollapseType.kNotCollapsible then
        InsertsSpace := True
      { it has one at its end already }
      else if (HasNewline or Item.IsEndCollapsibleNewline) and (Item.ItemType = TInlineItemType.kText) and
        ShouldRemoveNewline(Item.EndOffset - 1, Text, I) then
      begin
        { beside U+200B the space of before goes away too }
        RemoveTrailingSpace(Item);
        HasNewline := False;
      end
      { after text that cannot break the line may end before this one }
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
    { it was nothing but spaces }
    if I > Length(Text) then
      EndCollapse := TCollapseType.kCollapsible;
  end
  { it begins with a letter }
  else
  begin
    { a line feed at the end of the item before may be nothing after all }
    if (Item <> nil) and (Item.EndCollapseType = TCollapseType.kCollapsible) and Item.IsEndCollapsibleNewline and
      ShouldRemoveNewline(Item.EndOffset - 1, Text, 1) then
      RemoveTrailingSpace(Item);
    Start := FLength;
  end;

  { words, with one space between each two }
  while I <= Length(Text) do
  begin
    WordStart := I;
    while (I <= Length(Text)) and not IsCollapsibleSpace(Text[I]) do
      Inc(I);
    { the word itself }
    AddText(Copy(Text, WordStart, I - WordStart));
    EndCollapse := TCollapseType.kNotCollapsible;
    if I > Length(Text) then
      Break;
    { all spaces after it }
    HasNewline := MoveToEndOfSpaces(Text, I);
    if HasNewline and ShouldRemoveNewline(FLength, Text, I) then
      HasNewline := False
    else
    begin
      AddText(' ');
      EndCollapse := TCollapseType.kCollapsible;
    end;
  end;

  { nothing came of it }
  if FLength = Start then
  begin
    AppendEmptyTextItem(Box);
    Exit;
  end;
  Item := AddItem(TInlineItemType.kText, Start, Box);
  { the next text goes on from there }
  Item.EndCollapseType := EndCollapse;
  Item.IsEndCollapsibleNewline := HasNewline;
  FIsBlockLevel := False;
end;

{ a line feed ends the line, and the text between is as usual }
procedure TInlineItemsBuilder.AppendPreserveNewline(const Text: UnicodeString; Box: TLayoutObject);
var
  Start, I: SizeInt;
begin
  Start := 1;
  while Start <= Length(Text) do
  begin
    { the line ends here }
    if Text[Start] = #10 then
    begin
      AppendForcedBreakCollapseWhitespace(Box);
      Inc(Start);
      Continue;
    end;
    { up to the next one }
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
  { only if spaces stay and lines may break }
  if Box.Style.ShouldCollapseWhiteSpaces or not Box.Style.ShouldWrapLine or (Start > Length(Text)) or
    (Text[Start] <> ' ') then
    Exit;
  { it must be the beginning of a line }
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
  { the spaces are an item, and then a line may end }
  AppendTextItem(Copy(Text, Start, I - Start), Box);
  AppendGeneratedBreakOpportunity(Box);
  Start := I;
end;

procedure TInlineItemsBuilder.AppendPreserveWhitespace(const Text: UnicodeString; Box: TLayoutObject);
var
  Start, Control: SizeInt;

  { the next character that is an item by itself }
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
    { the text up to it }
    if Control <> Start then
    begin
      AppendTextItem(Copy(Text, Start, Control - Start), Box);
      Start := Control;
      Continue;
    end;
    { now such a character }
    case Text[Start] of
      { a line feed always ends the line }
      #10:
        begin
          AppendForcedBreak(Box);
          Inc(Start);
          InsertBreakAfterLeadingSpaces(Text, Box, Start);
        end;
      { tabs beside each other are one item }
      #9:
        begin
          Control := Start;
          while (Control <= Length(Text)) and (Text[Control] = #9) do
            Inc(Control);
          AppendTextItem(Copy(Text, Start, Control - Start), Box, TInlineItemType.kControl);
          FItems[FCount - 1].TextType := TTextItemType.kFlowControl;
          Start := Control;
          { the width of a tab depends on where it is in the line }
          FIsScoreDisabled := True;
        end;
      kZeroWidthNonJoiner:
        begin
          { it begins a piece of its own, but is part of the text }
          Control := FindControl(Start + 1);
          Continue;
        end;
    else
      { other control characters }
      AppendCharacter(TInlineItemType.kControl, Text[Start], Box).TextType := TTextItemType.kFlowControl;
      Inc(Start);
    end;
    Control := FindControl(Start);
  end;
end;

{ --- children --- }

procedure TInlineItemsBuilder.AppendText(Box: TLayoutText);
begin
  { <wbr> }
  if Box is TLayoutWordBreak then
  begin
    AppendBreakOpportunity(Box);
    Exit;
  end;
  { it has an item all the same, so that it has a place }
  if Box.Text = '' then
  begin
    AppendEmptyTextItem(Box);
    Exit;
  end;
  { the text needs its space back, before it is known if one goes away }
  RestoreTrailingSpaceIfRemoved;
  { in an svg some letters begin a new piece }
  if (FChunks <> nil) and AppendTextChunks(Box) then
    Exit;
  { white-space decides }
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
  { from inside to outside }
  for I := High(FBidiContext) downto 0 do
    AppendOpaque(TInlineItemType.kBidiControl, FBidiContext[I].Exit_, Box);
  for I := 0 to High(FBidiContext) do
    AppendOpaque(TInlineItemType.kBidiControl, FBidiContext[I].Enter, Box);
end;

{ False if it is in one piece }
function TInlineItemsBuilder.AppendTextChunks(Box: TLayoutText): Boolean;
var
  I, Start, Offset: SizeInt;

  { the text up to Finish, by the same rules as above }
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
  { most texts are in one piece }
  I := High(FChunks);
  while (I >= 0) and (FChunks[I].LayoutObject <> Box) do
    Dec(I);
  if I < 0 then
    Exit(False);
  Start := 0;
  { each offset begins a new piece }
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
  { it counts as one character }
  AppendCharacter(TInlineItemType.kAtomicInline, kObjectReplacement, Box);
  { the inline around it must be drawn to have a height }
  if FBoxes <> nil then
    TLayoutInline(FBoxes[High(FBoxes)].Item.LayoutObject).ShouldCreateBoxFragment := True;
end;

procedure TInlineItemsBuilder.AppendBlockInInline(Box: TLayoutObject);
begin
  { spaces at the end of the line before are nothing }
  RemoveTrailingSpaceIfExists;
  AppendCharacter(TInlineItemType.kBlockInInline, kObjectReplacement, Box).EndCollapseType :=
    TCollapseType.kCollapsible;
  { so that the inline knows what is in it }
  if Box.Parent is TLayoutInline then
    TLayoutInline(Box.Parent).ShouldCreateBoxFragment := True;
  FIsBisectDisabled := True;
end;

{ --- the direction of text --- }

procedure TInlineItemsBuilder.EnterBidiContext(Node: TLayoutObject; Enter, Exit_: WideChar);
var
  Context: TBidiContext;
begin
  { the characters are in the text, so that the Unicode rules see them }
  AppendOpaque(TInlineItemType.kBidiControl, Enter, nil);
  Context.Node := Node;
  Context.Enter := Enter;
  Context.Exit_ := Exit_;
  { kept to end them, and to begin them anew after a line feed }
  Insert(Context, FBidiContext, Length(FBidiContext));
  FHasBidiControls := True;
end;

procedure TInlineItemsBuilder.EnterBidiContext(Node: TLayoutObject; Style: TComputedStyle; LtrEnter, RtlEnter,
  Exit_: WideChar);
begin
  { which of the two characters begins it }
  if Style.GetDirection = TTextDirection.kLtr then
    EnterBidiContext(Node, LtrEnter, Exit_)
  else
    EnterBidiContext(Node, RtlEnter, Exit_);
end;

procedure TInlineItemsBuilder.ExitBidiContexts(Node: TLayoutObject);
begin
  { one object may have begun two }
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
  { the direction of the block itself, as its style wants }
  Style := FBlock.Style;
  if (FChunks <> nil) and (Style.WebkitRtlOrdering <> Kw.kVisual) then
    EnterBidiContext(nil, Style, kLeftToRightIsolate, kRightToLeftIsolate, kPopDirectionalIsolate);
  { text that is in the order of the screen already }
  if Style.WebkitRtlOrdering = Kw.kVisual then
    EnterBidiContext(nil, Style, kLeftToRightOverride, kRightToLeftOverride, kPopDirectionalFormatting)
  else
    { the values of unicode-bidi }
    case Style.UnicodeBidi of
      Kw.kBidiOverride, Kw.kIsolateOverride:
        EnterBidiContext(nil, Style, kLeftToRightOverride, kRightToLeftOverride, kPopDirectionalFormatting);
      { each paragraph finds its own direction }
      Kw.kPlaintext:
        begin
          FHasBidiControls := True;
          FHasPlainText := True;
        end;
    else
      { right to left needs ordering, even without such letters }
      if Style.GetDirection = TTextDirection.kRtl then
        FHasBidiControls := True;
    end;
  { a list item without content is as high as a line }
  if Style.IsDisplayListItem_ and not IsWordValue(Style.ListStyleType, Kw.kNone) then
    FIsBlockLevel := False;
end;

procedure TInlineItemsBuilder.ExitBlock;
begin
  { what the block began }
  ExitBidiContexts(nil);
  { a space at the end of a block is nothing }
  RemoveTrailingSpaceIfExists;
end;

{ it has something that can be seen or moves others }
function NeedsBoxByItself(Style: TComputedStyle): Boolean;
begin
  Result := Style.HasBoxDecorationBackground or Style.MayHavePadding or Style.MayHaveMargin or Style.HasOutline;
end;

function InitialShouldCreateBoxFragment(Node: TLayoutInline): Boolean;
var
  Style: TComputedStyle;
begin
  { most inlines are not drawn, which keeps lines small }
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
  { the direction of this inline }
  Style := Node.Style;
  if Style.WebkitRtlOrdering <> Kw.kVisual then
    case Style.UnicodeBidi of
      { unicode-bidi, as with <bdi> and <bdo> }
      Kw.kEmbed:
        EnterBidiContext(Node, Style, kLeftToRightEmbedding, kRightToLeftEmbedding, kPopDirectionalFormatting);
      Kw.kBidiOverride:
        EnterBidiContext(Node, Style, kLeftToRightOverride, kRightToLeftOverride, kPopDirectionalFormatting);
      Kw.kIsolate: EnterBidiContext(Node, Style, kLeftToRightIsolate, kRightToLeftIsolate, kPopDirectionalIsolate);
      { its own first letter decides }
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
  { the tag that begins it }
  AppendOpaque(TInlineItemType.kOpenTag, Node);

  Info.Item := FItems[FCount - 1];
  Info.ItemIndex := FCount - 1;
  Info.TextMetrics := Default(TFontHeight);
  if Style.Font.PrimaryFont <> nil then
    Info.TextMetrics := Style.Font.PrimaryFont.FontMetrics.GetFontHeight;
  { the one around it is needed if this one can stand higher or lower }
  if FBoxes <> nil then
  begin
    Parent := @FBoxes[High(FBoxes)];
    { another font or alignment, or margins }
    if Style.MayHaveMargin or not IsWordValue(Style.VerticalAlign, Kw.kBaseline) or
      (Parent.TextMetrics <> Info.TextMetrics) then
      TLayoutInline(Parent.Item.LayoutObject).ShouldCreateBoxFragment := True;
  end;
  { open from now on }
  Insert(Info, FBoxes, Length(FBoxes));
end;

procedure TInlineItemsBuilder.ExitInline(Node: TLayoutObject);
var
  Info: TBoxInfo;
  I: SizeInt;
begin
  { the last that was opened }
  Info := FBoxes[High(FBoxes)];
  SetLength(FBoxes, High(FBoxes));
  { it is not drawn so far }
  if not TLayoutInline(Node).ShouldCreateBoxFragment then
  begin
    { one with nothing in it has a place all the same }
    I := FCount - 1;
    while (I > Info.ItemIndex) and (FItems[I].IsEmptyItem or FItems[I].IsCollapsibleSpaceOnly) do
      Dec(I);
    { an <area> never has a place }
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
  { in the order of the document, without calling itself }
  EnterBlock;
  Node := FBlock.FirstChild;
  while Node <> nil do
  begin
    if Node.IsText then
    begin
      { without a font there is no text }
      if Node.Style.Font.PrimaryFont <> nil then
      begin
        AppendText(TLayoutText(Node));
        { a marker of a list that is drawn and not written }
        if SymbolNameOf(Node) <> '' then
          FItems[FCount - 1].TextType := TTextItemType.kSymbolMarker;
      end;
    end
    { out of the flow, but its place in the text matters }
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
    { a box in the line }
    else if Node.IsAtomicInline then
    begin
      { beside the line, as with list-style-position: outside }
      if Node.IsOutsideListMarker then
        AppendOpaque(TInlineItemType.kListMarker, Node)
      { the first letter, when it is made large }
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
    { an inline: go into it }
    else if Node.IsLayoutInline then
    begin
      TLayoutInline(Node).ShouldCreateBoxFragment := InitialShouldCreateBoxFragment(TLayoutInline(Node));
      EnterInline(TLayoutInline(Node));
      { first its children, and its end after them }
      if Node.FirstChild <> nil then
      begin
        Node := Node.FirstChild;
        Continue;
      end;
      ExitInline(Node);
    end
    { all else is a block among the text }
    else
      AppendBlockInInline(Node);

    { up again, and each inline ends }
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
  { all is in the lists of the builder now }
  Collect;
  Result := TInlineNodeData.Create;
  { cut to what is used }
  SetLength(FText, FLength);
  SetLength(FItems, FCount);
  Result.Text := FText;
  Result.Items := FItems;
  { left to right only is the usual case, and much quicker }
  Result.IsBidiEnabled := FHasBidiControls or MaybeBidiRtl(SV(FText));
  { what was seen on the way }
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
  { the item may be in two levels, and is then cut }
  Item, Copy: TInlineItem;

  { floats use up one of those that count }
  procedure SetLevel;
  begin
    Item.BidiLevel := Level;
    if (OutOfFlowCount > 0) and Item.IsFloatingOrOutOfFlow then
      Dec(OutOfFlowCount);
  end;

begin
  { all items of the run }
  repeat
    Item := Data.Items[Index];
    SetLevel;
    Inc(Index);
  until Item.EndOffset >= EndOffset;
  { it goes on in the next run }
  if Item.EndOffset > EndOffset then
  begin
    Copy := TInlineItem.CreateCopy(Item);
    Item.SetOffset(Item.StartOffset, EndOffset);
    Copy.SetOffset(EndOffset, Copy.EndOffset);
    Insert(Copy, Data.Items, Index);
    Exit(Index);
  end;
  { tags that end, and floats, belong to the run before them }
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
  { the ordering after the Unicode rules }
  Data.BaseDirection := TTextDirection.kLtr;
  if not Data.IsBidiEnabled then
    Exit;
  { the first letter decides, or the style }
  if Block.Style.UnicodeBidi = Kw.kPlaintext then
    Level := UBIDI_DEFAULT_LTR
  else
    { 0 for left to right and 1 for right to left }
    Level := Ord(Block.Style.GetDirection = TTextDirection.kRtl);
  Bidi := TUBiDi.Create;
  try
    Bidi.SetPara(SV(Data.Text), Level);
    Data.BaseDirection := DirectionFromLevel(Bidi.ParaLevel);
    { nothing to do: all runs from left to right }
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
      { the text once more, with a character for each float }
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
      { the levels are asked again, for the longer text }
      Bidi.SetPara(SV(Text), Level);
    end;

    Passed := 0;
    ItemIndex := 0;
    Start := 0;
    { run after run, in the order of the text }
    while Start < Bidi.Length do
    begin
      Bidi.GetLogicalRun(Start, Limit, Level);
      InRun := 0;
      { the places of the characters that were put in are taken off again }
      while (Passed < Length(OutOfFlow)) and (Limit > OutOfFlow[Passed]) do
      begin
        Inc(Passed);
        Inc(InRun);
      end;
      { all items of this run get the level }
      ItemIndex := SetBidiLevel(Data, ItemIndex, Limit - Passed, Level, InRun);
      Start := Limit;
    end;
  finally
    Bidi.Free;
  end;
end;

{ Latin text needs no search for scripts }
function HasNonLatinCharacters(const Text: UnicodeString): Boolean;
var
  I: SizeInt;
begin
  { the character that stands for boxes does not count }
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
  { one piece for all, which is the usual case }
  if not HasNonLatinCharacters(Data.Text) and not Data.IsBidiEnabled then
  begin
    AddRange(Data.Segments, TRunSegmenterRange.Create(0, Length(Data.Text), USCRIPT_LATIN));
    Exit;
  end;
  { each piece of one script is shaped with its own rules }
  Segmenter := TRunSegmenter.Create(SV(Data.Text), kFontHorizontal);
  while Segmenter.Consume(Range) do
    AddRange(Data.Segments, Range);
end;

{ in vertical text some letters stand upright, and others lie on their side }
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
    { only text with text-orientation: mixed has both }
    if (Item.ItemType <> TInlineItemType.kText) or (Item.Length = 0) or
      (Item.Style.Font.Description.Orientation <> kFontVerticalMixed) then
    begin
      Insert(SegmentsWithin(Data.Segments, Item.StartOffset, Item.EndOffset), Result_, Length(Result_));
      Continue;
    end;
    Iterator := TOrientationIterator.Create(SV(Copy(Data.Text, Item.StartOffset + 1, Item.Length)));
    Start := 0;
    { pieces of one script are cut again where the letters turn }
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

{ margins, borders and paddings part letters, so they are not joined over them }
function ShouldBreakShapingAtBox(Item: TInlineItem; Side: TLogicalDirection): Boolean;
var
  Style: TComputedStyle;
  Borders: TBoxStrut;
begin
  Style := Item.Style;
  Borders := ToLogicalStrut(Style.UsedBorderWidths, Style.GetWritingDirection);
  Result := not Style.LogicalPadding(Side).IsZero or
    not Style.MarginsFor(Style.GetWritingDirection, Side).IsZero or
    { as does another height }
    not IsWordValue(Style.VerticalAlign, Kw.kBaseline);
  if Side = TLogicalDirection.kInlineStart then
    Result := Result or not Borders.InlineStart.IsZero
  else
    Result := Result or not Borders.InlineEnd.IsZero;
end;

{ --- room between Chinese or Japanese and other letters --- }

procedure ApplyTextAutoSpace(Block: TLayoutBlockFlow; Data: TInlineItemsData);
var
  { of the character before, and this one }
  LastType, CharType: TEastAsianSpacingType;
  IsChinese: Boolean;
  Position, Next, ItemIndex: LongInt;
  C: LongInt;
  { before these characters of the item at ItemIndex }
  Offsets: TArray<TOffsetWithSpacing>;

  { some characters are narrow in Chinese text only }
  function Resolve(Value: TEastAsianSpacingType): TEastAsianSpacingType;
  begin
    if Value <> TEastAsianSpacingType.kConditional then
      Result := Value
    else if IsChinese then
      Result := TEastAsianSpacingType.kNarrow
    else
      Result := TEastAsianSpacingType.kOther;
  end;

  { text-autospace is off, or there is nothing to space }
  function IsDisabled(Item: TInlineItem): Boolean;
  begin
    Result := (Item.LayoutObject = nil) or (Item.ShapeResult = nil) or (Item.Style.TextAutospace <> Kw.kNormal) or
      (Item.Style.Font.Description.Orientation = kFontVerticalUpright);
  end;

  { gives the item its spaces }
  procedure Apply(Item: TInlineItem);
  var
    I: SizeInt;
  begin
    if Offsets = nil then
      Exit;
    for I := 0 to High(Offsets) do
      Offsets[I].Spacing := Item.Font.TextAutoSpaceInlineSize;
    { other items may share these letters, so a copy is changed }
    Item.ShapeResult := TShapeResult.CreateCopy(Item.ShapeResult);
    Item.ShapeResult.ApplyTextAutoSpacing(Offsets);
    Offsets := nil;
  end;

  { kept until the end of the item is reached }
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
    { within the item }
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
    { on to the item that this character is in }
    while Offset >= Data.Items[ItemIndex].EndOffset do
    begin
      if Data.Items[ItemIndex].Length > 0 then
        IsLastDisabled := IsDisabled(Data.Items[ItemIndex]);
      Inc(ItemIndex);
    end;
    Result := not IsDisabled(Data.Items[ItemIndex]);
    { the item does not want a space }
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
  { the language of the block decides about some signs }
  IsChinese := (Block.Style.Font.Description.Locale <> nil) and
    Block.Style.Font.Description.Locale.IsMacrolanguageChinese;
  Offsets := nil;
  ItemIndex := 0;
  LastType := TEastAsianSpacingType.kOther;
  Position := 0;
  { character for character, with those beyond U+FFFF in two halves }
  while Position < Length(Data.Text) do
  begin
    C := Ord(Data.Text[Position + 1]);
    Next := Position + 1;
    if (C and $FC00 = $D800) and (Next < Length(Data.Text)) and (Ord(Data.Text[Next + 1]) and $FC00 = $DC00) then
    begin
      C := $10000 + (C - $D800) shl 10 + (Ord(Data.Text[Next + 1]) - $DC00);
      Inc(Next);
    end;
    { marks belong to the letter before them }
    if not IsGcMark(C) then
    begin
      CharType := GetEastAsianSpacingType(C);
      { wide beside narrow, or the other way round }
      if (CharType = TEastAsianSpacingType.kWide) or (LastType = TEastAsianSpacingType.kWide) then
      begin
        CharType := Resolve(CharType);
        if (((LastType = TEastAsianSpacingType.kWide) and (CharType = TEastAsianSpacingType.kNarrow)) or
          ((CharType = TEastAsianSpacingType.kWide) and (Resolve(LastType) = TEastAsianSpacingType.kNarrow))) and
          { not here: go on after this item }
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
  { what is left for the last item }
  if Offsets <> nil then
    Apply(Data.Items[ItemIndex]);
end;

{ letters of all items: text in the same font is shaped together, so that they join }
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
  { item after item }
  while Index < Length(Data.Items) do
  begin
    Start := Data.Items[Index];
    { only text has letters }
    if (Start.ItemType <> TInlineItemType.kText) or (Start.Length = 0) then
    begin
      Inc(Index);
      { after a line feed a new paragraph begins }
      if not Start.IsOpaqueForTextProcessing then
        IsNextStartOfParagraph := Start.IsForcedLineBreak;
      Continue;
    end;
    Font := Start.Font;
    { punctuation at the beginning of a line may lose its empty half }
    Options := TShapeOptions.None;
    Options.IsLineStart := IsNextStartOfParagraph;
    Options.HanKerningStart := IsNextStartOfParagraph and
      (Font.Description.TextSpacingTrim = TTextSpacingTrim.kTrimStart) and
      MaybeHanKerningOpen(Ord(Data.Text[Start.StartOffset + 1]));
    IsNextStartOfParagraph := False;
    { a marker that is drawn is a gap of that width }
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
    { how far can it go? }
    while EndIndex < Length(Data.Items) do
    begin
      Item := Data.Items[EndIndex];
      if Item.ItemType = TInlineItemType.kText then
      begin
        if Item.Length > 0 then
        begin
          { another direction or font, or a character that parts them }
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
      { an inline that begins with nothing at its side does not part letters }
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
      { a box or a float does }
      else
        Break;
      Inc(EndIndex);
    end;

    { all of it at once }
    Shaped := ShapeOrFind(Shaper, Data.Text, Font, Start.Direction, Start.StartOffset, EndOffset,
      SegmentsWithin(Data.Segments, Start.StartOffset, EndOffset), Options);
    { letter-spacing and word-spacing }
    if Spacing.SetSpacing(Font.Description^) then
      Shaped.ApplySpacing(Spacing);
    { only one item: it takes all }
    if EndOffset = Start.EndOffset then
    begin
      Start.ShapeResult := Shaped;
      Inc(Index);
      Continue;
    end;
    { now EndOffset counts the texts, each of which gets its part }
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
    { the letters are handed out }
    Shaped.CopyRanges(Ranges);
  end;
  ApplyTextAutoSpace(Block, Data);
end;

{ the first line may have another font or other letters }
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
  { no page without such a rule needs this }
  if not Block.View.UsesFirstLineRules then
    Exit;
  FirstStyle := Block.FirstLineStyle;
  if FirstStyle = Block.Style then
    Exit;
  { the same items, with the other style }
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
  { capital letters may be more or fewer characters }
  if not IsWordValue(FirstStyle.TextTransform, Kw.kNone) or not IsWordValue(Block.Style.TextTransform, Kw.kNone) then
  begin
    First.Text := '';
    SetLength(Places, Length(Data.Text) + 1);
    { the text is put together again, item by item }
    for I := 0 to High(First.Items) do
    begin
      Item := First.Items[I];
      Start := Length(First.Text);
      Previous := ' ';
      { the letter before matters for capitalize }
      if Start > 0 then
        Previous := First.Text[Start];
      if Item.ItemType = TInlineItemType.kText then
        First.Text := First.Text + TLayoutText.TransformText(FirstStyle, Copy(Data.Text, Item.StartOffset + 1,
          Item.Length), Previous)
      else
        First.Text := First.Text + Copy(Data.Text, Item.StartOffset + 1, Item.Length);
      { places in the old text are led to places in the new one }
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
    { the pieces of one script move too }
    for I := 0 to High(First.Segments) do
    begin
      First.Segments[I].Start := Places[First.Segments[I].Start];
      First.Segments[I].End_ := Places[First.Segments[I].End_];
    end;
    NeedsReshape := NeedsReshape or (First.Text <> Data.Text);
  end;
  First.UpdateIndex;
  { only if the letters differ }
  if NeedsReshape then
    ShapeText(Block, First);
  Data.FirstLineData := First;
  Data.IsScoreLineBreakDisabled := True;
end;

function PrepareInlineNode(Block: TLayoutBlockFlow): TInlineNodeData;
var
  Builder: TInlineItemsBuilder;
  SVG: TSVGInlineNodeData;
  { filled by the search for svg attributes }
  Offsets: TArray<LongInt>;

  { collects the items, once or twice }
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
  { text in an svg is collected first to see where its pieces are }
  if Block.IsSVGText then
  begin
    SVG := BuildSVGTextAttributes(Block, Result.Text, Result.Items, Offsets);
    { one letter need not be put in order }
    if (Block.FirstChild <> nil) and not (Block.FirstChild.IsText and (Block.FirstChild.NextSibling = nil) and
      (Length(TLayoutText(Block.FirstChild).Text) <= 1)) then
      FindSVGTextChunks(SVG, Result.Text, Result.Items, Offsets);
    { and then again with the pieces apart }
    if SVG.ChunkOffsets <> nil then
      Build(SVG.ChunkOffsets);
    Result.SVG := SVG;
  end;
  { the order matters: each step cuts the items or pieces further }
  SegmentBidiRuns(Block, Result);
  SegmentScriptRuns(Result);
  { upright letters are only in vertical lines }
  if not IsHorizontalWritingMode(Block.Style.GetWritingMode) then
    SegmentFontOrientation(Result);
  Result.UpdateIndex;
  { at last the letters, for the usual lines and for the first }
  ShapeText(Block, Result);
  ShapeTextForFirstLine(Block, Result);
end;

end.
