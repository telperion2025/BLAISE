{ blink.svg_text_layout_attributes_builder - finds out what x, y, dx, dy, rotate and textLength of a text in an svg and
  of what is in it say of each character. After Chromium 150's third_party/blink/renderer/core/layout/svg/
  svg_text_layout_attributes_builder.*, and FindSvgTextChunks in core/layout/inline/inline_node.cc.
  Copyright 2016-2020 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - Which character of a text object one of the whole text came from is found out by comparing them. }
unit blink.svg_text_layout_attributes_builder;

{$mode delphi}{$H+}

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
  TSingles = TArray<Single>;

  { of an element }
  TAttributes = record
    X, Y, DX, DY, Rotate: TSingles;
    IsInTextPath: Boolean;
    { how many characters are behind }
    Consumed: LongInt;
  end;

  TOpenTextLength = record
    LayoutObject: TLayoutObject;
    Start: LongInt;
  end;

function SVGTextRootOf(AnObject: TLayoutObject): TLayoutObject;
begin
  Result := AnObject;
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
  I := 1;
  while (I <= Length(Text)) and IsSVGSpace(Text[I]) do
    Inc(I);
  while I <= Length(Text) do
  begin
    Start := I;
    while (I <= Length(Text)) and (Text[I] <> ',') and not IsSVGSpace(Text[I]) do
      Inc(I);
    if (I = Start) or (ParseSVGLength(Copy(Text, Start, I - Start), nil) = nil) then
      Exit;
    Insert(SVGAttributeLength(AnObject, AnObject.Element, Copy(Text, Start, I - Start), nil, Mode, Viewport), Result,
      Length(Result));
    while (I <= Length(Text)) and IsSVGSpace(Text[I]) do
      Inc(I);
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
  if not (HasTag(AnObject, kSVGTextTag) or HasTag(AnObject, kSVGTSpanTag) or HasTag(AnObject, kSVGTextPathTag)) then
    Exit;
  Text := SVGAttribute(AnObject.Element, kSVGTextLengthAttr);
  if (Text <> '') and (ParseSVGLength(Text, nil) <> nil) then
    Result := SVGAttributeLength(AnObject, AnObject.Element, Text, nil, TSVGLengthMode.kWidth, ViewportOf(AnObject));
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
  Stack: TArray<TAttributes>;
  Open: TArray<TOpenTextLength>;
  IsFirst, IsInTextPath, IsFirstInTextPath, IsHorizontal: Boolean;
  PathStart, Index: LongInt;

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
    for I := High(Stack) downto 0 do
    begin
      List := ListOf(Stack[I], Which);
      if Stack[I].Consumed < Length(List) then
        Value := List[Stack[I].Consumed]
      else if (Which = TWhich.kRotate) and (List <> nil) then
        Value := List[High(List)]
      else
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
    if not Stack[High(Stack)].IsInTextPath then
    begin
      Data := Default(TSVGCharacterData);
      Take(TWhich.kX, Data, Data.X);
      Take(TWhich.kY, Data, Data.Y);
      Exit(Data.Has <> []);
    end;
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
    Data.IsAnchoredChunk := IsFirstInTextPath or StartsAnchoredChunk;
    Take(TWhich.kX, Data, Data.X);
    Take(TWhich.kY, Data, Data.Y);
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
    Take(TWhich.kDX, Data, Data.DX);
    Take(TWhich.kDY, Data, Data.DY);
    Take(TWhich.kRotate, Data, Data.Rotate);
    if (Data.Has <> []) or Data.IsAnchoredChunk then
    begin
      Entry.Index := Index;
      Entry.Data := Data;
      Insert(Entry, Result.Characters, Length(Result.Characters));
      Insert(Offset, Offsets, Length(Offsets));
    end;
    Inc(Index);
    for I := 0 to High(Stack) do
      Inc(Stack[I].Consumed);
  end;

var
  Item: TInlineItem;
  AnObject: TLayoutObject;
  I: LongInt;
begin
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
  Stack[0] := AttributesOf(Block, False);
  OpenTextLength(Block);
  for Item in Items do
  begin
    AnObject := Item.LayoutObject;
    case Item.ItemType of
      TInlineItemType.kOpenTag:
        begin
          if HasTag(AnObject, kSVGTSpanTag) then
            Insert(AttributesOf(AnObject, IsInTextPath), Stack, Length(Stack))
          else if HasTag(AnObject, kSVGTextPathTag) then
          begin
            IsFirstInTextPath := True;
            IsInTextPath := True;
            PathStart := Index;
          end;
          OpenTextLength(AnObject);
        end;
      TInlineItemType.kCloseTag:
        begin
          if HasTag(AnObject, kSVGTSpanTag) then
            SetLength(Stack, High(Stack))
          else if HasTag(AnObject, kSVGTextPathTag) then
          begin
            IsInTextPath := False;
            IsFirstInTextPath := False;
            if Index <> PathStart then
              Add(Result.TextPathRanges, AnObject, PathStart);
          end;
          if (Open <> nil) and (Open[High(Open)].LayoutObject = AnObject) then
          begin
            if Open[High(Open)].Start <> Index then
              Add(Result.TextLengthRanges, AnObject, Open[High(Open)].Start);
            SetLength(Open, High(Open));
          end;
        end;
      TInlineItemType.kText:
        begin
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
    Source := TLayoutText(AnObject).Text;
    Result := 0;
    I := ItemIndex;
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
    if not Data.Characters[I].Data.IsAnchoredChunk or (Data.Characters[I].Index = 0) then
      Continue;
    while (Items[ItemIndex].ItemType <> TInlineItemType.kText) or (Items[ItemIndex].EndOffset <= Offsets[I]) do
      Inc(ItemIndex);
    Last := nil;
    if Data.ChunkOffsets <> nil then
      Last := @Data.ChunkOffsets[High(Data.ChunkOffsets)];
    if (Last = nil) or (Last.LayoutObject <> Items[ItemIndex].LayoutObject) then
    begin
      Chunk.LayoutObject := Items[ItemIndex].LayoutObject;
      Chunk.Offsets := nil;
      Insert(Chunk, Data.ChunkOffsets, Length(Data.ChunkOffsets));
      Last := @Data.ChunkOffsets[High(Data.ChunkOffsets)];
    end;
    Insert(SourceOffset(ItemIndex, Offsets[I]), Last.Offsets, Length(Last.Offsets));
  end;
end;

end.
