{ blink.inline_node - the lines of a block, seen from outside: what is in them, how wide they want to be, and one
  after the other. After Chromium 150's third_party/blink/renderer/core/layout/inline/inline_node.* and
  inline_child_layout_context.*. Copyright 2016 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025.
  BSD licence, see LICENSE.

  What is different here:
  - What is in the lines is collected in blink.inline_items_builder. }
unit blink.inline_node;
{$mode delphi}{$H+}
{$scopedenums on}

interface

uses
  blink.heap, blink.writing_mode, blink.layout_geometry, blink.layout_object, blink.constraint_space,
  blink.layout_result, blink.fragment_builder, blink.length_utils, blink.inline_item, blink.inline_box_state,
  blink.fragment_items_builder;

type
  { from line to line }
  TInlineChildLayoutContext = class(TGarbageCollected)
  private
    { the inlines that were open at the end of a line, and which line that was }
    FStates: TInlineLayoutStateStack;
    FStatesData: TInlineItemsData;
    FStatesIndex: LongInt;
  public
    Data: TInlineNodeData;
    ItemsBuilder: TFragmentItemsBuilder;
    procedure Trace(Visitor: TVisitor); override;
    procedure KeepBoxStates(States: TInlineLayoutStateStack; ItemsData: TInlineItemsData; ItemIndex: LongInt);
    { nil if they are not those before that item }
    function TakeBoxStates(ItemsData: TInlineItemsData; ItemIndex: LongInt): TInlineLayoutStateStack;
  end;

{ what is in its lines. The first call makes it }
function InlineNodeDataOf(Box: TLayoutBlockFlow): TInlineNodeData;
{ is there nothing but floats and boxes with position: absolute? Then it has no lines }
function IsInlineNodeBlockLevel(Box: TLayoutBlockFlow): Boolean;
{ the next line. BreakToken: where the last one ended, or nil }
function LayoutInlineNode(Box: TLayoutBlockFlow; Space: TConstraintSpace; BreakToken: TInlineBreakToken;
  Context: TInlineChildLayoutContext): TLayoutResult;
function ComputeInlineMinMaxSizes(Box: TLayoutBlockFlow; ContainerMode: TWritingMode; Space: TConstraintSpace;
  const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
function CreateInlineChildLayoutContext(Box: TLayoutBlockFlow; Builder: TBoxFragmentBuilder): TInlineChildLayoutContext;

implementation

uses
  blink.layout_unit, blink.text_direction, blink.exclusion_space, blink.layout_style, blink.font,
  blink.shape_result_spacing,
  blink.inline_items_builder, blink.line_info, blink.line_breaker, blink.initial_letter_utils,
  blink.inline_layout_algorithm;

{ TInlineChildLayoutContext }

procedure TInlineChildLayoutContext.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Data);
  Visitor.Trace(ItemsBuilder);
  Visitor.Trace(FStates);
  Visitor.Trace(FStatesData);
end;

procedure TInlineChildLayoutContext.KeepBoxStates(States: TInlineLayoutStateStack; ItemsData: TInlineItemsData;
  ItemIndex: LongInt);
begin
  FStates := States;
  FStatesData := ItemsData;
  FStatesIndex := ItemIndex;
end;

function TInlineChildLayoutContext.TakeBoxStates(ItemsData: TInlineItemsData; ItemIndex: LongInt):
  TInlineLayoutStateStack;
begin
  Result := nil;
  if (FStatesData = ItemsData) and (FStatesIndex = ItemIndex) then
    Result := FStates;
  { they change with the next line }
  FStates := nil;
  FStatesData := nil;
end;

function InlineNodeDataOf(Box: TLayoutBlockFlow): TInlineNodeData;
begin
  if Box.InlineData = nil then
    Box.InlineData := PrepareInlineNode(Box);
  Result := Box.InlineData as TInlineNodeData;
end;

function IsInlineNodeBlockLevel(Box: TLayoutBlockFlow): Boolean;
begin
  Result := InlineNodeDataOf(Box).IsBlockLevel;
end;

function LayoutInlineNode(Box: TLayoutBlockFlow; Space: TConstraintSpace; BreakToken: TInlineBreakToken;
  Context: TInlineChildLayoutContext): TLayoutResult;
var
  Algorithm: TInlineLayoutAlgorithm;
begin
  Algorithm := TInlineLayoutAlgorithm.Create(Box, Space, BreakToken, Context);
  Result := Algorithm.Layout;
  Algorithm.Free;
end;

function CreateInlineChildLayoutContext(Box: TLayoutBlockFlow; Builder: TBoxFragmentBuilder): TInlineChildLayoutContext;
begin
  Result := TInlineChildLayoutContext.Create;
  Result.Data := InlineNodeDataOf(Box);
  Result.ItemsBuilder := TFragmentItemsBuilder.Create(Result.Data, Builder.Mode);
end;

{ --- the smallest and the largest width --- }

type
  { floats go beside a line if there is room without end }
  TFloatsMaxSize = record
  private type
    TFloat = record
      FloatType: TFloatType;
      ClearType: TClearType;
      Size: TLayoutUnit;
    end;
  private
    FSize: TLayoutUnit;
    FFloats: TArray<TFloat>;
  public
    procedure AddFloat(Box, Container: TLayoutBox; const Size: TLayoutUnit);
    { and forgets the floats }
    function MaxSizeWithLine(const LineSize, MaxSize: TLayoutUnit): TLayoutUnit;
  end;

procedure TFloatsMaxSize.AddFloat(Box, Container: TLayoutBox; const Size: TLayoutUnit);
var
  Float: TFloat;
begin
  Float.FloatType := Box.Style.FloatType(Container.Style.GetDirection);
  Float.ClearType := Box.Style.ClearType(Container.Style.GetDirection);
  Float.Size := Size;
  System.Insert(Float, FFloats, Length(FFloats));
end;

function TFloatsMaxSize.MaxSizeWithLine(const LineSize, MaxSize: TLayoutUnit): TLayoutUnit;
var
  Float: TFloat;
  Previous: TFloatType;
begin
  if FFloats = nil then
    Exit(MaxUnit(MaxSize, LineSize));
  Result := MaxSize;
  Previous := TFloatType.kNone;
  for Float in FFloats do
  begin
    if ((Previous = TFloatType.kLeft) and (Float.ClearType in [TClearType.kBoth, TClearType.kLeft])) or
      ((Previous = TFloatType.kRight) and (Float.ClearType in [TClearType.kBoth, TClearType.kRight])) then
    begin
      Result := MaxUnit(Result, LineSize + FSize);
      FSize := LayoutUnit(0);
    end;
    FSize := FSize + Float.Size.ClampNegativeToZero;
    Previous := Float.FloatType;
  end;
  Result := MaxUnit(Result, LineSize + FSize);
  FSize := LayoutUnit(0);
  FFloats := nil;
end;

type
  { the largest width from the lines that are made for the smallest one: then they are broken only once }
  TMaxSizeFromMinSize = record
  private
    FBlock: TLayoutBlockFlow;
    FData: TInlineItemsData;
    FPosition, FMaxSize: TLayoutUnit;
    FNextItem: LongInt;
    FIsAfterBreak: Boolean;
    procedure AddTextUntil(EndIndex: LongInt);
    procedure AddTabs(Item: TInlineItem; Count: LongInt);
  public
    procedure AddLine(Info: TLineInfo; const Cache: TArray<TLayoutUnit>; var Floats: TFloatsMaxSize);
    function Finish(var Floats: TFloatsMaxSize): TLayoutUnit;
  end;

procedure TMaxSizeFromMinSize.AddTextUntil(EndIndex: LongInt);
begin
  while FNextItem < EndIndex do
  begin
    with FData.Items[FNextItem] do
      if (ItemType = TInlineItemType.kText) and (Length > 0) then
        FPosition := FPosition + ShapeResult.SnappedWidth.ClampNegativeToZero;
    Inc(FNextItem);
  end;
end;

procedure TMaxSizeFromMinSize.AddTabs(Item: TInlineItem; Count: LongInt);
var
  Font: TFont;
  Advance: TInlineLayoutUnit;
begin
  AddTextUntil(Item.Index);
  Font := FontForTab(FBlock);
  Advance := TextRunUnitFromFloatRound(Font.TabWidth(Font.PrimaryFont, Item.Style.GetTabSize, FPosition.ToFloat));
  if Count > 1 then
    Inc(Advance, TInlineLayoutUnit(TextRunUnitFromFloatRound(Font.TabWidth(Font.PrimaryFont,
      Item.Style.GetTabSize))) * (Count - 1));
  FPosition := FPosition + InlineUnitToLayoutUnitCeil(Advance).ClampNegativeToZero;
end;

procedure TMaxSizeFromMinSize.AddLine(Info: TLineInfo; const Cache: TArray<TLayoutUnit>; var Floats: TFloatsMaxSize);
var
  Piece: TInlineItemResult;
begin
  if FIsAfterBreak then
  begin
    FPosition := FPosition + Info.TextIndent;
    FIsAfterBreak := False;
  end;
  for Piece in Info.Results do
    case Piece.Item.ItemType of
      TInlineItemType.kText: ;
      TInlineItemType.kAtomicInline, TInlineItemType.kBlockInInline:
        if Cache <> nil then
          FPosition := FPosition + Cache[Piece.Item.Index];
    else
      if (Piece.Item.ItemType = TInlineItemType.kControl) and (FData.Text[Piece.Item.StartOffset + 1] = #9) then
        AddTabs(Piece.Item, Piece.Length)
      else
        FPosition := FPosition + Piece.InlineSize;
    end;
  if not Info.HasForcedBreak then
    Exit;
  AddTextUntil(Info.EndItemIndex);
  FMaxSize := Floats.MaxSizeWithLine(FPosition.ClampNegativeToZero, FMaxSize);
  FPosition := LayoutUnit(0);
  FIsAfterBreak := True;
end;

function TMaxSizeFromMinSize.Finish(var Floats: TFloatsMaxSize): TLayoutUnit;
begin
  AddTextUntil(Length(FData.Items));
  Result := Floats.MaxSizeWithLine(FPosition.ClampNegativeToZero, FMaxSize);
end;

{ HasMaxSize: the largest width came out as well }
function ComputeContentSize(Box: TLayoutBlockFlow; Space: TConstraintSpace; const FloatInput: TMinMaxSizesFloatInput;
  Mode: TLineBreakerMode; var Cache: TArray<TLayoutUnit>; out HasMaxSize: Boolean; out MaxSize: TLayoutUnit;
  DependsOnBlockConstraints: PBoolean): TLayoutUnit;
var
  Breaker: TLineBreaker;
  Available, Margins: TLayoutUnit;
  Exclusions: TExclusionSpace;
  Info: TLineInfo;
  Floats: TFloatsMaxSize;
  FromMin: TMaxSizeFromMinSize;
  Piece: TInlineItemResult;
  Child: TLayoutBox;
  Sizes: TMinMaxSizesResult;
begin
  HasMaxSize := Mode = TLineBreakerMode.kMinContent;
  MaxSize := LayoutUnit(0);
  Available := LayoutUnit(0);
  if Mode = TLineBreakerMode.kMaxContent then
    Available := TLayoutUnit.Max;
  Exclusions := Default(TExclusionSpace);
  Result := LayoutUnit(0);
  Breaker := TLineBreaker.Create(Box, InlineNodeDataOf(Box), Mode, Space, TLineLayoutOpportunity.Create(Available),
    Default(TLeadingFloats), nil, @Exclusions);
  Breaker.SetIntrinsicSizeOutputs(@Cache, DependsOnBlockConstraints);
  Info := TLineInfo.Create;

  if Box.IsInitialLetterBox then
  begin
    HasMaxSize := False;
    repeat
      Breaker.NextLine(Info);
      if Info.Results = nil then
        Break;
      Result := MaxUnit(Result, CalculateInitialLetterBoxInlineSize(Info));
    until Breaker.IsFinished;
    Breaker.Free;
    Exit;
  end;

  Floats := Default(TFloatsMaxSize);
  Floats.FSize := FloatInput.FloatLeftInlineSize + FloatInput.FloatRightInlineSize;
  FromMin := Default(TMaxSizeFromMinSize);
  FromMin.FBlock := Box;
  FromMin.FData := Breaker.ItemsData;
  FromMin.FIsAfterBreak := True;
  repeat
    Breaker.NextLine(Info);
    if Info.Results = nil then
      Break;
    for Piece in Info.Results do
      if Piece.Item.ItemType = TInlineItemType.kFloating then
      begin
        Child := TLayoutBox(Piece.Item.LayoutObject);
        Sizes := ContentContributionOf(Child, Box, Space);
        { percentages are nothing here }
        Margins := ComputeMarginsFor(Child.Style, LayoutUnit(0), Space.Mode).InlineSum;
        if DependsOnBlockConstraints <> nil then
          DependsOnBlockConstraints^ := DependsOnBlockConstraints^ or Sizes.DependsOnBlockConstraints;
        if Mode = TLineBreakerMode.kMinContent then
          Result := MaxUnit(Result, Sizes.Sizes.MinSize + Margins);
        Floats.AddFloat(Child, Box, Sizes.Sizes.MaxSize + Margins);
      end;
    if Mode = TLineBreakerMode.kMinContent then
    begin
      Result := MaxUnit(Result, Info.Width);
      HasMaxSize := HasMaxSize and not Breaker.HasClonedBoxDecorations;
      if HasMaxSize then
        FromMin.AddLine(Info, Cache, Floats);
    end
    else
      Result := Floats.MaxSizeWithLine(Info.Width, Result);
  until Breaker.IsFinished;
  if HasMaxSize then
    MaxSize := FromMin.Finish(Floats);
  Breaker.Free;
end;

function ComputeInlineMinMaxSizes(Box: TLayoutBlockFlow; ContainerMode: TWritingMode; Space: TConstraintSpace;
  const FloatInput: TMinMaxSizesFloatInput): TMinMaxSizesResult;
var
  Cache: TArray<TLayoutUnit>;
  HasMaxSize, Unused: Boolean;
  UnusedSize: TLayoutUnit;
begin
  Result := Default(TMinMaxSizesResult);
  Cache := nil;
  Result.Sizes.MinSize := ComputeContentSize(Box, Space, FloatInput, TLineBreakerMode.kMinContent, Cache, HasMaxSize,
    Result.Sizes.MaxSize, @Result.DependsOnBlockConstraints);
  if not HasMaxSize then
    Result.Sizes.MaxSize := ComputeContentSize(Box, Space, FloatInput, TLineBreakerMode.kMaxContent, Cache, Unused,
      UnusedSize, nil);
  Result.Sizes.MaxSize := MaxUnit(Result.Sizes.MinSize, Result.Sizes.MaxSize);
end;

end.
