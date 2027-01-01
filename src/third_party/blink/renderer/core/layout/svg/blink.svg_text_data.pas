{ blink.svg_text_data - what is known of the letters of a text in an svg, before and after they have their places.
  After Chromium 150's third_party/blink/renderer/core/layout/svg/svg_character_data.h, svg_inline_node_data.h,
  resolved_text_layout_attributes_iterator.h, and the text fragment data in core/layout/inline/fragment_item.h.
  Copyright 2020-2021 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  What is different here:
  - What is not said is not in Has; there it is a number that is none. }
unit blink.svg_text_data;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses gfx.geometry, blink.heap;

type
  { what can be said for a single character }
  TSVGCharacterValue = (kX, kY, kDX, kDY, kRotate);

  { of one character }
  TSVGCharacterData = record
    Has: set of TSVGCharacterValue;
    X, Y, DX, DY, Rotate: Single;
    { text-anchor counts from it on }
    IsAnchoredChunk: Boolean;
  end;

  { Index counts the characters that have a place, from 0 }
  TIndexedSVGCharacterData = record
    Index: LongInt;
    Data: TSVGCharacterData;
  end;

  { the characters of an element }
  TSVGTextContentRange = record
    { first and last character, with both }
    LayoutObject: TGarbageCollected;
    First, Last: LongInt;
  end;
  TSVGTextContentRanges = TArray<TSVGTextContentRange>;

  { where a text is parted, since a chunk begins there: characters of it, from 0 }
  TSVGTextChunkOffsets = record
    LayoutObject: TGarbageCollected;
    Offsets: TArray<LongInt>;
  end;

  { of a whole text element }
  TSVGInlineNodeData = class(TGarbageCollected)
  public
    { only those of which something is said }
    Characters: TArray<TIndexedSVGCharacterData>;
    { with textLength, and in a textPath }
    TextLengthRanges, TextPathRanges: TSVGTextContentRanges;
    ChunkOffsets: TArray<TSVGTextChunkOffsets>;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { to go through Characters }
  TSVGCharacterDataIterator = record
  private
    FData: TSVGInlineNodeData;
    FIndex: LongInt;
  public
    { from the first character on }
    procedure Init(Data: TSVGInlineNodeData);
    { Index is never less than the last time }
    function AdvanceTo(Index: LongInt): TSVGCharacterData;
  end;

  { of a piece of text that has its place. All but Angle is in the size that the text is shaped in }
  TSVGTextFragment = class(TGarbageCollected)
  public
    { where it is, without being turned }
    Rect: TRectF;
    { how much wider the letters are, how they are turned, and how far they are beside the path }
    LengthAdjustScale, Angle, BaselineShift: Single;
    IsInTextPath: Boolean;
  end;

implementation

procedure TraceRanges(Visitor: TVisitor; const Ranges: TSVGTextContentRanges);
var
  I: SizeInt;
begin
  for I := 0 to High(Ranges) do
    { the objects must stay alive }
    Visitor.Trace(Ranges[I].LayoutObject);
end;

procedure TSVGInlineNodeData.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  TraceRanges(Visitor, TextLengthRanges);
  TraceRanges(Visitor, TextPathRanges);
  for I := 0 to High(ChunkOffsets) do
    Visitor.Trace(ChunkOffsets[I].LayoutObject);
end;

procedure TSVGCharacterDataIterator.Init(Data: TSVGInlineNodeData);
begin
  FData := Data;
  FIndex := 0;
end;

function TSVGCharacterDataIterator.AdvanceTo(Index: LongInt): TSVGCharacterData;
begin
  { the list is sorted by the character, so one way through is enough }
  while (FIndex < Length(FData.Characters)) and (FData.Characters[FIndex].Index < Index) do
    Inc(FIndex);
  if (FIndex < Length(FData.Characters)) and (FData.Characters[FIndex].Index = Index) then
    Result := FData.Characters[FIndex].Data
  else
    { nothing is said of it }
    Result := Default(TSVGCharacterData);
end;

end.
