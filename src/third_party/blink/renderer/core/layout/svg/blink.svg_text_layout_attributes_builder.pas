{ blink.svg_text_layout_attributes_builder - finds out what x, y, dx, dy, rotate and textLength of a text in an svg and
  of what is in it say of each character. After Chromium 150's third_party/blink/renderer/core/layout/svg/
  svg_text_layout_attributes_builder.*, and FindSvgTextChunks in core/layout/inline/inline_node.cc.
  Copyright 2016-2020 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - Which character of a text object one of the whole text came from is found out by comparing them. }
unit blink.svg_text_layout_attributes_builder;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses blink.layout_object, blink.inline_item, blink.svg_text_data;

{ Text and Items are those of the block. Where in Text the character of each of the Characters is goes to Offsets }
function BuildSVGTextAttributes(Block: TLayoutBlockFlow; const Text: UnicodeString; const Items: TInlineItems;
  out Offsets: TArray<LongInt>): TSVGInlineNodeData;
{ which texts have to be parted since a chunk begins within them }
procedure FindSVGTextChunks(Data: TSVGInlineNodeData; const Text: UnicodeString; const Items: TInlineItems;
  const Offsets: TArray<LongInt>);
{ textLength, or 0 if there is none that can be used }
function TextLengthOf(AnObject: TLayoutObject): Single;
{ does lengthAdjust ask for wider letters? }
function AdjustsGlyphs(AnObject: TLayoutObject): Boolean;
{ the text element that AnObject is in, or it itself }
function SVGTextRootOf(AnObject: TLayoutObject): TLayoutObject;

implementation

uses
  gfx.geometry, blink.css_primitive_value, blink.css_unit_type, blink.dom, blink.qualified_name, blink.svg_length,
  blink.svg_layout, blink.svg_parser_utilities, blink.layout_style;

type
  { a list of numbers in an attribute }
  TSingles = TArray<Single>;

  { of an element }
  TAttributes = record
    X, Y, DX, DY, Rotate: TSingles;
    IsInTextPath: Boolean;
    { how many characters are behind }
    Consumed: LongInt;
  end;

  { an element with textLength that has not ended yet }
  TOpenTextLength = record
    LayoutObject: TLayoutObject;
    Start: LongInt;
  end;

function SVGTextRootOf(AnObject: TLayoutObject): TLayoutObject;
begin
  Result := AnObject;
  { letters and inlines are in one, and nothing else is }
  while (Result <> nil) and not Result.IsSVGText do
    Result := Result.Parent;
end;

function HasTag(AnObject: TLayoutObject; Tag: TSVGTag): Boolean;
begin
  Result := (AnObject <> nil) and (AnObject.Element <> nil) and (AnObject.Element.TagQName.Impl.SVGTag = Tag);
end;

{ up to the first that is wrong }
function LengthsOf(AnObject: TLayoutObject; Attr: TSVGAttr; Mode: TSVGLengthMode; const Viewport: TSizeF): TSingles;
var
  Text: UnicodeString;
  I, Start: SizeInt;
begin
  Result := nil;
  Text := SVGAttribute(AnObject.Element, Attr);
  { spaces before the first }
  I := 1;
  while (I <= Length(Text)) and IsSVGSpace(Text[I]) do
    Inc(I);
  while I <= Length(Text) do
  begin
    { one number, up to a space or a comma }
    Start := I;
    while (I <= Length(Text)) and (Text[I] <> ',') and not IsSVGSpace(Text[I]) do
      Inc(I);
    { what comes after something wrong does not count }
    if (I = Start) or (ParseSVGLength(Copy(Text, Start, I - Start), nil) = nil) then
      Exit;
    { as many pixels }
    Insert(SVGAttributeLength(AnObject, AnObject.Element, Copy(Text, Start, I - Start), nil, Mode, Viewport), Result,
      Length(Result));
    while (I <= Length(Text)) and IsSVGSpace(Text[I]) do
      Inc(I);
    { a comma, with spaces on both sides }
    if (I > Length(Text)) or (Text[I] <> ',') then
      Continue;
    Inc(I);
    while (I <= Length(Text)) and IsSVGSpace(Text[I]) do
      Inc(I);
  end;
end;

function NumbersOf(AnObject: TLayoutObject; Attr: TSVGAttr): TSingles;
var
  Cursor: TSVGCursor;
  Number: Single;
begin
  Result := nil;
  Cursor.Init(SVGAttribute(AnObject.Element, Attr));
  while not Cursor.AtEnd do
  begin
    if not Cursor.ParseNumber(Number) then
      Exit;
    Insert(Number, Result, Length(Result));
  end;
end;

function AttributesOf(AnObject: TLayoutObject; IsInTextPath: Boolean): TAttributes;
var
  Viewport: TSizeF;
begin
  { percentages are of the svg that the text is in }
  Viewport := ViewportOf(AnObject);
  Result.X := LengthsOf(AnObject, kSVGXAttr, TSVGLengthMode.kWidth, Viewport);
  Result.Y := LengthsOf(AnObject, kSVGYAttr, TSVGLengthMode.kHeight, Viewport);
  Result.DX := LengthsOf(AnObject, kSVGDXAttr, TSVGLengthMode.kWidth, Viewport);
  Result.DY := LengthsOf(AnObject, kSVGDYAttr, TSVGLengthMode.kHeight, Viewport);
  Result.Rotate := NumbersOf(AnObject, kSVGRotateAttr);
  Result.IsInTextPath := IsInTextPath;
  Result.Consumed := 0;
end;

function TextLengthOf(AnObject: TLayoutObject): Single;
var
  Text: UnicodeString;
begin
  Result := 0;
  { only these may have it }
  if not (HasTag(AnObject, kSVGTextTag) or HasTag(AnObject, kSVGTSpanTag) or HasTag(AnObject, kSVGTextPathTag)) then
    Exit;
  Text := SVGAttribute(AnObject.Element, kSVGTextLengthAttr);
  if (Text <> '') and (ParseSVGLength(Text, nil) <> nil) then
    Result := SVGAttributeLength(AnObject, AnObject.Element, Text, nil, TSVGLengthMode.kWidth, ViewportOf(AnObject));
  { less than nothing is wrong }
  if Result < 0 then
    Result := 0;
end;

function AdjustsGlyphs(AnObject: TLayoutObject): Boolean;
begin
  Result := SVGAttribute(AnObject.Element, kSVGLengthAdjustAttr) = 'spacingAndGlyphs';
end;

function BuildSVGTextAttributes(Block: TLayoutBlockFlow; const Text: UnicodeString; const Items: TInlineItems;
  out Offsets: TArray<LongInt>): TSVGInlineNodeData;
type
  TWhich = TSVGCharacterValue;
var
  { the elements that are open, with what they say }
  Stack: TArray<TAttributes>;
  Open: TArray<TOpenTextLength>;
  IsFirst, IsInTextPath, IsFirstInTextPath, IsHorizontal: Boolean;
  PathStart, Index: LongInt;

  { the numbers for one of the values }
  function ListOf(const A: TAttributes; Which: TWhich): TSingles;
  begin
    case Which of
      TWhich.kX: Result := A.X;
      TWhich.kY: Result := A.Y;
      TWhich.kDX: Result := A.DX;
      TWhich.kDY: Result := A.DY;
    else
      Result := A.Rotate;
    end;
  end;

  { of the innermost element that says something }
  procedure Take(Which: TWhich; var Data: TSVGCharacterData; var Value: Single);
  var
    I: LongInt;
    List: TSingles;
  begin
    { from inside to outside }
    for I := High(Stack) downto 0 do
    begin
      List := ListOf(Stack[I], Which);
      if Stack[I].Consumed < Length(List) then
        Value := List[Stack[I].Consumed]
      { the last number of rotate is for all further characters }
      else if (Which = TWhich.kRotate) and (List <> nil) then
        Value := List[High(List)]
      else
        { the list is used up, so the element around it is asked }
        Continue;
      Include(Data.Has, Which);
      Exit;
    end;
  end;

  function StartsAnchoredChunk: Boolean;
  var
    I: LongInt;
    Data: TSVGCharacterData;
  begin
    { usually any x or y does it }
    if not Stack[High(Stack)].IsInTextPath then
    begin
      Data := Default(TSVGCharacterData);
      Take(TWhich.kX, Data, Data.X);
      Take(TWhich.kY, Data, Data.Y);
      Exit(Data.Has <> []);
    end;
    { on a path only the one along the line does, and only from what is in the path }
    for I := High(Stack) downto 0 do
    begin
      if not Stack[I].IsInTextPath then
        Exit(False);
      if IsHorizontal and (Stack[I].Consumed < Length(Stack[I].X)) or
        not IsHorizontal and (Stack[I].Consumed < Length(Stack[I].Y)) then
        Exit(True);
    end;
    Result := False;
  end;

  procedure OpenTextLength(AnObject: TLayoutObject);
  var
    Length_: TOpenTextLength;
  begin
    { there is none }
    if TextLengthOf(AnObject) = 0 then
      Exit;
    Length_.LayoutObject := AnObject;
    Length_.Start := Index;
    Insert(Length_, Open, Length(Open));
  end;

  { up to the last character }
  procedure Add(var Ranges: TSVGTextContentRanges; AnObject: TLayoutObject; Start: LongInt);
  var
    Range: TSVGTextContentRange;
  begin
    Range.LayoutObject := AnObject;
    Range.First := Start;
    { the last character, which is behind already }
    Range.Last := Index - 1;
    Insert(Range, Ranges, Length(Ranges));
  end;

  procedure AddCharacter(Offset: LongInt);
  var
    Entry: TIndexedSVGCharacterData;
    Data: TSVGCharacterData;
    I: LongInt;
  begin
    Data := Default(TSVGCharacterData);
    { only x and y are needed for that }
    Data.IsAnchoredChunk := IsFirstInTextPath or StartsAnchoredChunk;
    Take(TWhich.kX, Data, Data.X);
    Take(TWhich.kY, Data, Data.Y);
    { the path says how far it is beside the line }
    if IsInTextPath then
      if IsHorizontal then
        Exclude(Data.Has, TWhich.kY)
      else
        Exclude(Data.Has, TWhich.kX);
    { the first one is at 0 if nothing else is said }
    if IsFirstInTextPath or IsFirst then
      if IsHorizontal and not (TWhich.kX in Data.Has) then
      begin
        Include(Data.Has, TWhich.kX);
        Data.X := 0;
      end
      else if not IsHorizontal and not (TWhich.kY in Data.Has) then
      begin
        Include(Data.Has, TWhich.kY);
        Data.Y := 0;
      end;
    IsFirstInTextPath := False;
    IsFirst := False;
    { these do not begin anything }
    Take(TWhich.kDX, Data, Data.DX);
    Take(TWhich.kDY, Data, Data.DY);
    Take(TWhich.kRotate, Data, Data.Rotate);
    { most characters have nothing said of them }
    if (Data.Has <> []) or Data.IsAnchoredChunk then
    begin
      Entry.Index := Index;
      Entry.Data := Data;
      Insert(Entry, Result.Characters, Length(Result.Characters));
      Insert(Offset, Offsets, Length(Offsets));
    end;
    { all open elements have one character less to give }
    Inc(Index);
    for I := 0 to High(Stack) do
      Inc(Stack[I].Consumed);
  end;

var
  Item: TInlineItem;
  AnObject: TLayoutObject;
  I: LongInt;
begin
  { goes through the text once }
  Result := TSVGInlineNodeData.Create;
  Offsets := nil;
  Open := nil;
  Index := 0;
  PathStart := 0;
  IsFirst := True;
  IsInTextPath := False;
  IsFirstInTextPath := False;
  IsHorizontal := Block.Style.IsHorizontalWritingMode;
  SetLength(Stack, 1);
  { what the text itself says comes first }
  Stack[0] := AttributesOf(Block, False);
  OpenTextLength(Block);
  for Item in Items do
  begin
    AnObject := Item.LayoutObject;
    { only tags and letters matter }
    case Item.ItemType of
      TInlineItemType.kOpenTag:
        begin
          if HasTag(AnObject, kSVGTSpanTag) then
            { its numbers hold until it ends }
            Insert(AttributesOf(AnObject, IsInTextPath), Stack, Length(Stack))
          else if HasTag(AnObject, kSVGTextPathTag) then
          begin
            IsFirstInTextPath := True;
            IsInTextPath := True;
            { all from here on is on the path }
            PathStart := Index;
          end;
          OpenTextLength(AnObject);
        end;
      TInlineItemType.kCloseTag:
        begin
          if HasTag(AnObject, kSVGTSpanTag) then
            { its numbers are gone }
            SetLength(Stack, High(Stack))
          else if HasTag(AnObject, kSVGTextPathTag) then
          begin
            IsInTextPath := False;
            IsFirstInTextPath := False;
            { there is something in it }
            if Index <> PathStart then
              Add(Result.TextPathRanges, AnObject, PathStart);
          end;
          { its textLength ends here }
          if (Open <> nil) and (Open[High(Open)].LayoutObject = AnObject) then
          begin
            if Open[High(Open)].Start <> Index then
              Add(Result.TextLengthRanges, AnObject, Open[High(Open)].Start);
            SetLength(Open, High(Open));
          end;
        end;
      TInlineItemType.kText:
        begin
          { one after the other, but two halves are one character }
          I := Item.StartOffset;
          while I < Item.EndOffset do
          begin
            AddCharacter(I);
            if (Ord(Text[I + 1]) and $FC00 = $D800) and (I + 1 < Item.EndOffset) and
              (Ord(Text[I + 2]) and $FC00 = $DC00) then
              Inc(I);
            Inc(I);
          end;
        end;
    end;
  end;
  { that of the text itself is the last }
  if (Open <> nil) and (Index > 0) then
    Add(Result.TextLengthRanges, Block, 0);
end;

procedure FindSVGTextChunks(Data: TSVGInlineNodeData; const Text: UnicodeString; const Items: TInlineItems;
  const Offsets: TArray<LongInt>);

  { which character of its object that at Offset is }
  function SourceOffset(ItemIndex, Offset: LongInt): LongInt;
  var
    Source: UnicodeString;
    AnObject: TLayoutObject;
    I, J: LongInt;
  begin
    AnObject := Items[ItemIndex].LayoutObject;
    { the text as it is in the document }
    Source := TLayoutText(AnObject).Text;
    Result := 0;
    I := ItemIndex;
    { back to the first item of the object, across characters that were put in }
    while (I > 0) and ((Items[I - 1].LayoutObject = AnObject) or (Items[I - 1].LayoutObject = nil)) do
      Dec(I);
    while I <= ItemIndex do
    begin
      if (Items[I].LayoutObject = AnObject) and (Items[I].ItemType = TInlineItemType.kText) then
        for J := Items[I].StartOffset to Items[I].EndOffset - 1 do
        begin
          { all but the first of some spaces were left out }
          while (Result < Length(Source)) and (Source[Result + 1] <> Text[J + 1]) do
            Inc(Result);
          if J = Offset then
            Exit;
          Inc(Result);
        end;
      Inc(I);
    end;
  end;

var
  I, ItemIndex: LongInt;
  Last: ^TSVGTextChunkOffsets;
  Chunk: TSVGTextChunkOffsets;
begin
  Data.ChunkOffsets := nil;
  ItemIndex := 0;
  for I := 0 to High(Data.Characters) do
  begin
    { the first one begins a chunk anyway }
    if not Data.Characters[I].Data.IsAnchoredChunk or (Data.Characters[I].Index = 0) then
      Continue;
    { on to the item that it is in }
    while (Items[ItemIndex].ItemType <> TInlineItemType.kText) or (Items[ItemIndex].EndOffset <= Offsets[I]) do
      Inc(ItemIndex);
    Last := nil;
    if Data.ChunkOffsets <> nil then
      Last := @Data.ChunkOffsets[High(Data.ChunkOffsets)];
    { the first place in this object }
    if (Last = nil) or (Last.LayoutObject <> Items[ItemIndex].LayoutObject) then
    begin
      Chunk.LayoutObject := Items[ItemIndex].LayoutObject;
      Chunk.Offsets := nil;
      Insert(Chunk, Data.ChunkOffsets, Length(Data.ChunkOffsets));
      Last := @Data.ChunkOffsets[High(Data.ChunkOffsets)];
    end;
    { counted in the text of the object, and not of the block }
    Insert(SourceOffset(ItemIndex, Offsets[I]), Last.Offsets, Length(Last.Offsets));
  end;
end;

end.
