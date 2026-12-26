{ blink.inline_box_state - what stands in a line, and the inlines that are open while it is filled: how high they are,
  and how far vertical-align moves them. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/inline_box_state.*, logical_line_item.* and line_utils.*. Copyright
  2016 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - Items of a line and the data of boxes are objects, so putting them in another order moves only pointers.
  - Nothing for ruby, text-fit, text-emphasis, SVG and dominant-baseline yet. }
unit blink.inline_box_state;
{$mode delphi}{$H+}
{$scopedenums on}

interface

uses
  icu.ubidi, blink.heap, blink.layout_unit, blink.text_direction, blink.writing_mode, blink.computed_style,
  blink.font_metrics, blink.font, blink.shape_result, blink.layout_geometry, blink.layout_object,
  blink.constraint_space,
  blink.layout_result, blink.inline_item, blink.line_info;

const
  kNoBidiLevel = $FF;

type
  { only some fields are used at a time: for a text, a box, something without a place yet, or a place that is kept for
    an inline box }
  TLogicalLineItem = class(TGarbageCollected)
  public
    { a text or a control }
    Item: TInlineItem;
    ShapeResult: TShapeResultView;
    StartOffset, EndOffset: LongInt;
    { if it is not in the text of the block: a hyphen, or an ellipsis }
    IsGeneratedText: Boolean;
    GeneratedText: UnicodeString;
    LayoutResult: TLayoutResult;
    { what an ellipsis stands for }
    LayoutObject: TLayoutObject;
    StyleVariant: TStyleVariant;
    OutOfFlowBox: TLayoutObject;
    ContainerMode: TWritingDirectionMode;
    UnpositionedFloat: TLayoutObject;
    { without margins. From the upper side of the line, at last }
    Rect: TLogicalRect;
    BfcOffset: TBfcOffset;
    { with margins }
    InlineSize: TLayoutUnit;
    MarginLineLeft: TLayoutUnit;
    { from 1; 0 for none }
    BoxDataIndex: LongInt;
    { of an inline box, with itself }
    ChildrenCount: LongInt;
    BidiLevel: UBiDiLevel;
    HasOnlyBidiTrailingSpaces, IsHiddenForPaint: Boolean;
    constructor Create;
    { all fields }
    constructor CreateCopy(Source: TLogicalLineItem);
    constructor CreatePlaceholder(const BlockOffset, BlockSize: TLayoutUnit);
    { to keep its place while the items are put in order }
    constructor CreateBidiLevel(Level: UBiDiLevel);
    constructor CreateBox(AResult: TLayoutResult; const Offset: TLogicalOffset; const AnInlineSize: TLayoutUnit;
      Level: UBiDiLevel);
    constructor CreateText(AnItem: TInlineItem; Shape: TShapeResultView; AStart, AnEnd: LongInt;
      const BlockOffset, AnInlineSize, TextHeight: TLayoutUnit);
    procedure Trace(Visitor: TVisitor); override;
    function Fragment: TPhysicalFragment; inline;
    function IsInitialLetterBox: Boolean;
    function HasInFlowFragment: Boolean;
    function HasInFlowOrFloatingFragment: Boolean; inline;
    function HasFragment: Boolean; inline;
    function IsPlaceholder: Boolean; inline;
    function IsOpaqueToBidiReordering: Boolean;
    function Style: TComputedStyle;
    function FindLayoutObject: TLayoutObject;
  end;

  TLogicalLineItems = class(TGarbageCollected)
  public
    Items: TArray<TLogicalLineItem>;
    procedure Trace(Visitor: TVisitor); override;
    function Count: LongInt; inline;
    procedure Add(Item: TLogicalLineItem);
    { and boxes that go on past Index get longer }
    procedure Insert(Index: LongInt; Item: TLogicalLineItem);
    { nil if there is none }
    function FirstInFlowChild: TLogicalLineItem;
    function LastInFlowChild: TLogicalLineItem;
    function BlockInInlineResult: TLayoutResult;
    procedure MoveInInlineDirection(const Delta: TLayoutUnit; Start, End_: LongInt);
    procedure MoveInBlockDirection(const Delta: TLayoutUnit); overload;
    procedure MoveInBlockDirection(const Delta: TLayoutUnit; Start, End_: LongInt); overload;
  end;

  TVerticalAlign = (kBaseline, kMiddle, kSub, kSuper, kTextTop, kTextBottom, kTop, kBottom, kBaselineMiddle, kLength);

  { items that cannot be moved up or down before the height of the line, or of a box, is known }
  TPendingPositions = record
    FragmentStart, FragmentEnd: LongInt;
    Metrics: TFontHeight;
    Align: TVerticalAlign;
  end;

  { an inline that is open, or the line }
  TInlineBoxState = class(TGarbageCollected)
  public
    { where in the line it begins }
    FragmentStart: LongInt;
    { nil for the line }
    Item: TInlineItem;
    Style: TComputedStyle;
    Font: TFont;
    { of all in it, and of its own text. Up and down from its baseline }
    Metrics, TextMetrics: TFontHeight;
    TextTop, TextHeight: TLayoutUnit;
    { does it begin and end in this line? }
    HasStartEdge, HasEndEdge: Boolean;
    Margins, Borders, Padding: TLineBoxStrut;
    Pending: TArray<TPendingPositions>;
    { line-height: normal takes regard of all fonts }
    IncludeUsedFonts: Boolean;
    { in a text in an svg: how much larger letters are than they say, and what of them stands on the same height as
      those of the parent }
    IsSVG: Boolean;
    ScalingFactor: Single;
    AlignmentType: TFontBaseline;
    NeedsBoxFragment: Boolean;
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    { of that object }
    procedure ResetStyle(AStyle: TComputedStyle; AnObject: TLayoutObject);
    function HasMetrics: Boolean;
    procedure ComputeTextMetrics(AStyle: TComputedStyle; AFont: TFont; Baseline: TFontBaseline);
    { unless it has them }
    procedure EnsureTextMetrics(AStyle: TComputedStyle; AFont: TFont; Baseline: TFontBaseline);
    procedure ResetTextMetrics;
    procedure AccumulateUsedFonts(Shape: TShapeResultView);
    function FindTextTop(Baseline: TFontBaseline): TLayoutUnit;
  end;

  TBoxData = class(TGarbageCollected)
  public
    FragmentStart, FragmentEnd: LongInt;
    Item: TInlineItem;
    Rect: TLogicalRect;
    HasLineLeftEdge, HasLineRightEdge: Boolean;
    Borders, Padding: TLineBoxStrut;
    MarginLineLeft, MarginLineRight: TLayoutUnit;
    MarginBorderPaddingLineLeft, MarginBorderPaddingLineRight: TLayoutUnit;
    { from 1; 0 for none. The second is the next piece, if text in both directions cuts the box }
    ParentIndex, FragmentedIndex: LongInt;
    constructor CreatePart(Source: TBoxData; Start, End_: LongInt);
    procedure Trace(Visitor: TVisitor); override;
    function CreateBoxFragment(Space: TConstraintSpace; Line: TLogicalLineItems; const LineHeight: TLayoutUnit;
      IsOpaque: Boolean = False): TLayoutResult;
  end;

  TInlineLayoutStateStack = class(TGarbageCollected)
  private
    FStack: TArray<TInlineBoxState>;
    FBoxes: TArray<TBoxData>;
    FHasBlockInInline: Boolean;
    procedure EndBoxState(Space: TConstraintSpace; Index: LongInt; Line: TLogicalLineItems; Baseline: TFontBaseline);
    procedure AddBoxFragmentPlaceholder(Box: TInlineBoxState; Line: TLogicalLineItems; Baseline: TFontBaseline);
    procedure AddBoxData(Space: TConstraintSpace; Box: TInlineBoxState; Line: TLogicalLineItems);
    function BaselineShiftInSVG(Index: LongInt): TLayoutUnit;
    function ApplyBaselineShift(Index: LongInt; Line: TLogicalLineItems; Baseline: TFontBaseline): Boolean;
    function MetricsForTopAndBottomAlign(Box: TInlineBoxState; Line: TLogicalLineItems): TFontHeight;
    function UpdateBoxDataFragmentRange(Line: TLogicalLineItems; Index: LongInt; var Parts: TArray<TBoxData>): LongInt;
    procedure UpdateFragmentedBoxDataEdges(Parts: TArray<TBoxData>);
  public
    IsEmptyLine: Boolean;
    procedure Trace(Visitor: TVisitor); override;
    function LineBoxState: TInlineBoxState; inline;
    { these return the box that is open now }
    function OnBeginPlaceItems(Block: TLayoutBlockFlow; Info: TLineInfo; Baseline: TFontBaseline;
      LineHeightQuirk: Boolean; Line: TLogicalLineItems): TInlineBoxState;
    function OnOpenTag(Item: TInlineItem; Piece: TInlineItemResult; Baseline: TFontBaseline; Line: TLogicalLineItems;
      MayNeedBoxFragment: Boolean = True): TInlineBoxState;
    function OnCloseTag(Space: TConstraintSpace; Line: TLogicalLineItems; Box: TInlineBoxState; Baseline:
      TFontBaseline):
      TInlineBoxState;
    procedure OnEndPlaceItems(Space: TConstraintSpace; Line: TLogicalLineItems; Baseline: TFontBaseline);
    procedure OnBlockInInline(const Metrics: TFontHeight; Line: TLogicalLineItems);
    procedure ChildInserted(Index: LongInt);
    { around the ordering of items by the direction of their text }
    procedure PrepareForReorder(Line: TLogicalLineItems);
    procedure UpdateAfterReorder(Line: TLogicalLineItems);
    { gives the width }
    function ComputeInlinePositions(Line: TLogicalLineItems; Position: TLayoutUnit; IgnoreEdges: Boolean): TLayoutUnit;
    procedure ApplyRelativePositioning(Space: TConstraintSpace; Line: TLogicalLineItems);
    procedure CreateBoxFragments(Space: TConstraintSpace; Line: TLogicalLineItems; const LineHeight: TLayoutUnit;
      IsOpaque: Boolean);
  end;

{ half above and half below }
function CalculateLeadingSpace(const LineHeight: TLayoutUnit; const Current: TFontHeight): TFontHeight;
function VerticalAlignOf(Style: TComputedStyle): TVerticalAlign;

implementation

uses
  blink.optional, blink.length, blink.length_functions, blink.css_value, blink.css_value_keywords,
  blink.simple_font_data, blink.layout_style, blink.length_utils, blink.fragment_builder, blink.svg_layout;

type
  Kw = TCSSValueID;

function CalculateLeadingSpace(const LineHeight: TLayoutUnit; const Current: TFontHeight): TFontHeight;
var
  Above: TLayoutUnit;
begin
  Above := LayoutUnit(((LineHeight - Current.LineHeight) / 2).Floor);
  Result := TFontHeight.Create(Above, LineHeight - Current.LineHeight - Above);
end;

function VerticalAlignOf(Style: TComputedStyle): TVerticalAlign;
var
  Value: TCSSValue;
begin
  Value := Style.VerticalAlign;
  if not (Value is TCSSIdentifierValue) then
    Exit(TVerticalAlign.kLength);
  case TCSSIdentifierValue(Value).ValueID of
    Kw.kMiddle: Result := TVerticalAlign.kMiddle;
    Kw.kSub: Result := TVerticalAlign.kSub;
    Kw.kSuper: Result := TVerticalAlign.kSuper;
    Kw.kTextTop: Result := TVerticalAlign.kTextTop;
    Kw.kTextBottom: Result := TVerticalAlign.kTextBottom;
    Kw.kTop: Result := TVerticalAlign.kTop;
    Kw.kBottom: Result := TVerticalAlign.kBottom;
    Kw.kWebkitBaselineMiddle: Result := TVerticalAlign.kBaselineMiddle;
  else
    Result := TVerticalAlign.kBaseline;
  end;
end;

{ TLogicalLineItem }

constructor TLogicalLineItem.Create;
begin
  inherited Create;
  BidiLevel := kNoBidiLevel;
  ContainerMode := TWritingDirectionMode.Create(TWritingMode.kHorizontalTb, TTextDirection.kLtr);
end;

constructor TLogicalLineItem.CreateCopy(Source: TLogicalLineItem);
begin
  inherited Create;
  Item := Source.Item;
  ShapeResult := Source.ShapeResult;
  StartOffset := Source.StartOffset;
  EndOffset := Source.EndOffset;
  IsGeneratedText := Source.IsGeneratedText;
  GeneratedText := Source.GeneratedText;
  LayoutResult := Source.LayoutResult;
  LayoutObject := Source.LayoutObject;
  StyleVariant := Source.StyleVariant;
  OutOfFlowBox := Source.OutOfFlowBox;
  ContainerMode := Source.ContainerMode;
  UnpositionedFloat := Source.UnpositionedFloat;
  Rect := Source.Rect;
  BfcOffset := Source.BfcOffset;
  InlineSize := Source.InlineSize;
  MarginLineLeft := Source.MarginLineLeft;
  BoxDataIndex := Source.BoxDataIndex;
  ChildrenCount := Source.ChildrenCount;
  BidiLevel := Source.BidiLevel;
  HasOnlyBidiTrailingSpaces := Source.HasOnlyBidiTrailingSpaces;
  IsHiddenForPaint := Source.IsHiddenForPaint;
end;

constructor TLogicalLineItem.CreatePlaceholder(const BlockOffset, BlockSize: TLayoutUnit);
begin
  Create;
  Rect.Offset.BlockOffset := BlockOffset;
  Rect.Size.BlockSize := BlockSize;
end;

constructor TLogicalLineItem.CreateBidiLevel(Level: UBiDiLevel);
begin
  Create;
  BidiLevel := Level;
end;

constructor TLogicalLineItem.CreateBox(AResult: TLayoutResult; const Offset: TLogicalOffset;
  const AnInlineSize: TLayoutUnit; Level: UBiDiLevel);
begin
  Create;
  LayoutResult := AResult;
  Rect.Offset := Offset;
  InlineSize := AnInlineSize;
  BidiLevel := Level;
end;

constructor TLogicalLineItem.CreateText(AnItem: TInlineItem; Shape: TShapeResultView; AStart, AnEnd: LongInt;
  const BlockOffset, AnInlineSize, TextHeight: TLayoutUnit);
begin
  Create;
  Item := AnItem;
  ShapeResult := Shape;
  StartOffset := AStart;
  EndOffset := AnEnd;
  Rect.Offset.BlockOffset := BlockOffset;
  Rect.Size.BlockSize := TextHeight;
  InlineSize := AnInlineSize;
  BidiLevel := AnItem.BidiLevel;
end;

procedure TLogicalLineItem.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Item);
  Visitor.Trace(ShapeResult);
  Visitor.Trace(LayoutResult);
  Visitor.Trace(LayoutObject);
  Visitor.Trace(OutOfFlowBox);
  Visitor.Trace(UnpositionedFloat);
end;

function TLogicalLineItem.Fragment: TPhysicalFragment;
begin
  if LayoutResult <> nil then
    Result := LayoutResult.Fragment
  else
    Result := nil;
end;

function TLogicalLineItem.IsInitialLetterBox: Boolean;
begin
  Result := (LayoutResult <> nil) and LayoutResult.Fragment.LayoutObject.IsLayoutBlockFlow and
    TLayoutBlockFlow(LayoutResult.Fragment.LayoutObject).IsInitialLetterBox;
end;

function TLogicalLineItem.HasInFlowFragment: Boolean;
begin
  Result := (Item <> nil) or ((LayoutResult <> nil) and not LayoutResult.Fragment.IsFloating);
end;

function TLogicalLineItem.HasInFlowOrFloatingFragment: Boolean;
begin
  Result := (Item <> nil) or (LayoutResult <> nil) or (LayoutObject <> nil);
end;

function TLogicalLineItem.HasFragment: Boolean;
begin
  Result := HasInFlowOrFloatingFragment or (OutOfFlowBox <> nil);
end;

function TLogicalLineItem.IsPlaceholder: Boolean;
begin
  Result := not HasFragment and (BidiLevel = kNoBidiLevel);
end;

function TLogicalLineItem.IsOpaqueToBidiReordering: Boolean;
begin
  Result := IsPlaceholder or ((LayoutResult <> nil) and LayoutResult.Fragment.LayoutObject.IsLayoutInline);
end;

function TLogicalLineItem.Style: TComputedStyle;
begin
  if LayoutResult <> nil then
    Result := LayoutResult.Fragment.Style
  else if Item <> nil then
    Result := Item.Style
  else
    Result := nil;
end;

function TLogicalLineItem.FindLayoutObject: TLayoutObject;
begin
  if Item <> nil then
    Result := Item.LayoutObject
  else if LayoutResult <> nil then
    Result := LayoutResult.Fragment.LayoutObject
  else
    Result := nil;
end;

{ TLogicalLineItems }

procedure TLogicalLineItems.Trace(Visitor: TVisitor);
var
  Item: TLogicalLineItem;
begin
  for Item in Items do
    Visitor.Trace(Item);
end;

function TLogicalLineItems.Count: LongInt;
begin
  Result := Length(Items);
end;

procedure TLogicalLineItems.Add(Item: TLogicalLineItem);
begin
  System.Insert(Item, Items, Length(Items));
end;

procedure TLogicalLineItems.Insert(Index: LongInt; Item: TLogicalLineItem);
var
  I: LongInt;
begin
  for I := 0 to Index - 1 do
    if (Items[I].ChildrenCount > 0) and (I + Items[I].ChildrenCount > Index) then
      Inc(Items[I].ChildrenCount);
  System.Insert(Item, Items, Index);
end;

function TLogicalLineItems.FirstInFlowChild: TLogicalLineItem;
var
  Item: TLogicalLineItem;
begin
  for Item in Items do
    if Item.HasInFlowFragment then
      Exit(Item);
  Result := nil;
end;

function TLogicalLineItems.LastInFlowChild: TLogicalLineItem;
var
  I: LongInt;
begin
  for I := High(Items) downto 0 do
    if Items[I].HasInFlowFragment then
      Exit(Items[I]);
  Result := nil;
end;

function TLogicalLineItems.BlockInInlineResult: TLayoutResult;
var
  Item: TLogicalLineItem;
begin
  for Item in Items do
    if (Item.LayoutResult <> nil) and Item.LayoutResult.Fragment.IsBlockInInline then
      Exit(Item.LayoutResult);
  Result := nil;
end;

procedure TLogicalLineItems.MoveInInlineDirection(const Delta: TLayoutUnit; Start, End_: LongInt);
var
  I: LongInt;
begin
  for I := Start to End_ - 1 do
    with Items[I].Rect.Offset do
      InlineOffset := InlineOffset + Delta;
end;

procedure TLogicalLineItems.MoveInBlockDirection(const Delta: TLayoutUnit);
begin
  MoveInBlockDirection(Delta, 0, Count);
end;

procedure TLogicalLineItems.MoveInBlockDirection(const Delta: TLayoutUnit; Start, End_: LongInt);
var
  I: LongInt;
begin
  for I := Start to End_ - 1 do
    with Items[I].Rect.Offset do
      BlockOffset := BlockOffset + Delta;
end;

{ TInlineBoxState }

constructor TInlineBoxState.Create;
begin
  inherited Create;
  Metrics := TFontHeight.Empty;
  TextMetrics := TFontHeight.Empty;
end;

procedure TInlineBoxState.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Item);
  Visitor.Trace(Style);
  Visitor.Trace(Font);
end;

procedure TInlineBoxState.ResetStyle(AStyle: TComputedStyle; AnObject: TLayoutObject);
begin
  Style := AStyle;
  Font := AnObject.FontOf(AStyle);
  IsSVG := (AnObject.SVG <> nil) and AnObject.SVG.IsText;
  if not IsSVG then
    Exit;
  ScalingFactor := AnObject.SVG.ScalingFactor;
  case AStyle.AlignmentBaseline of
    Kw.kBeforeEdge, Kw.kTextBeforeEdge: AlignmentType := kTextOverBaseline;
    Kw.kMiddle: AlignmentType := kXMiddleBaseline;
    Kw.kCentral: AlignmentType := kCentralBaseline;
    Kw.kAfterEdge, Kw.kTextAfterEdge: AlignmentType := kTextUnderBaseline;
    Kw.kIdeographic: AlignmentType := kIdeographicUnderBaseline;
    Kw.kAlphabetic: AlignmentType := kAlphabeticBaseline;
    Kw.kHanging: AlignmentType := kHangingBaseline;
    Kw.kMathematical: AlignmentType := kMathBaseline;
  else
    AlignmentType := AStyle.GetFontBaseline;
  end;
end;

function TInlineBoxState.HasMetrics: Boolean;
begin
  Result := not Metrics.IsEmpty or (Pending <> nil);
end;

procedure TInlineBoxState.ComputeTextMetrics(AStyle: TComputedStyle; AFont: TFont; Baseline: TFontBaseline);
begin
  if IsSVG and (AStyle.CssDominantBaseline <> Kw.kInvalid) and (AStyle.CssDominantBaseline <> Kw.kAuto) then
    Baseline := AStyle.GetFontBaseline;
  if (AFont.PrimaryFont <> nil) and IsSVG then
    TextMetrics := AFont.PrimaryFont.FontMetrics.GetFloatFontHeight(Baseline)
  else if AFont.PrimaryFont <> nil then
    TextMetrics := AFont.PrimaryFont.FontMetrics.GetFontHeight(Baseline)
  else
    TextMetrics := Default(TFontHeight);
  TextTop := -TextMetrics.Ascent;
  TextHeight := TextMetrics.LineHeight;
  TextMetrics.AddLeading(CalculateLeadingSpace(AStyle.ComputedLineHeight(AFont), TextMetrics));
  Metrics.Unite(TextMetrics);
  IncludeUsedFonts := AStyle.LineHeight.IsAuto;
end;

procedure TInlineBoxState.EnsureTextMetrics(AStyle: TComputedStyle; AFont: TFont; Baseline: TFontBaseline);
begin
  if TextMetrics.IsEmpty then
    ComputeTextMetrics(AStyle, AFont, Baseline);
end;

procedure TInlineBoxState.ResetTextMetrics;
begin
  Metrics := TFontHeight.Empty;
  TextMetrics := Metrics;
  TextTop := Default(TLayoutUnit);
  TextHeight := TextTop;
end;

procedure TInlineBoxState.AccumulateUsedFonts(Shape: TShapeResultView);
var
  Baseline: TFontBaseline;
  Data: TSimpleFontData;
  Used: TFontHeight;
begin
  Baseline := Style.GetFontBaseline;
  for Data in Shape.UsedFonts do
  begin
    Used := Data.FontMetrics.GetFontHeight(Baseline);
    Used.AddLeading(CalculateLeadingSpace(Data.FontMetrics.FixedLineSpacing, Used));
    Metrics.Unite(Used);
  end;
end;

function TInlineBoxState.FindTextTop(Baseline: TFontBaseline): TLayoutUnit;
begin
  if not TextMetrics.IsEmpty then
    Result := TextTop
  else if Font.PrimaryFont <> nil then
    Result := -Font.PrimaryFont.FontMetrics.FixedAscent(Baseline)
  else
    Result := Default(TLayoutUnit);
end;

{ TBoxData }

constructor TBoxData.CreatePart(Source: TBoxData; Start, End_: LongInt);
begin
  inherited Create;
  FragmentStart := Start;
  FragmentEnd := End_;
  Item := Source.Item;
  Rect := Source.Rect;
end;

procedure TBoxData.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Item);
end;

function TBoxData.CreateBoxFragment(Space: TConstraintSpace; Line: TLogicalLineItems; const LineHeight: TLayoutUnit;
  IsOpaque: Boolean): TLayoutResult;
var
  Style, ChildStyle: TComputedStyle;
  Builder: TBoxFragmentBuilder;
  Geometry: TFragmentGeometry;
  Mode: TWritingMode;
  Child: TLogicalLineItem;
  I: LongInt;
begin
  Style := Item.Style;
  Mode := Style.GetWritingMode;
  Geometry := Default(TFragmentGeometry);
  Geometry.BorderBoxSize := TLogicalSize.Create(Rect.Size.InlineSize.ClampNegativeToZero, Rect.Size.BlockSize);
  Geometry.Border := Borders.ToBoxStrut(IsFlippedLinesWritingMode(Mode));
  Geometry.Padding := Padding.ToBoxStrut(IsFlippedLinesWritingMode(Mode));
  Builder := TBoxFragmentBuilder.CreateForInline(Item.LayoutObject, Style, Space,
    TWritingDirectionMode.Create(Mode, TTextDirection.kLtr));
  Builder.SetGeometry(Geometry);
  Builder.BoxType := TBoxType.kInlineBox;
  Builder.StyleVariant := Item.StyleVariant;
  Builder.IsOpaque := IsOpaque;
  Builder.SidesToInclude.InlineStart := HasLineLeftEdge and not IsOpaque;
  Builder.SidesToInclude.InlineEnd := HasLineRightEdge and not IsOpaque;
  Builder.SidesToInclude.BlockStart := not IsOpaque;
  Builder.SidesToInclude.BlockEnd := not IsOpaque;

  I := FragmentStart;
  while I < FragmentEnd do
  begin
    Child := Line.Items[I];
    if Child.ChildrenCount > 0 then
      Inc(I, Child.ChildrenCount)
    else
      Inc(I);
    if Child.OutOfFlowBox <> nil then
    begin
      Builder.AddOofInlineCandidate(TLayoutBox(Child.OutOfFlowBox), Child.Rect.Offset - Rect.Offset,
        Child.ContainerMode, LineHeight);
      Child.OutOfFlowBox := nil;
    end
    else if Child.LayoutResult <> nil then
    begin
      ChildStyle := Child.Fragment.Style;
      Builder.PropagateFrom(Child.Fragment,
        Child.Rect.Offset - Rect.Offset - ComputeRelativeOffsetForInline(Space, ChildStyle),
        ComputeRelativeOffsetForOofInInline(Space, ChildStyle), nil);
    end;
  end;
  Builder.MoveOofCandidatesToDescendants;
  Result := Builder.ToInlineBoxFragment;
end;

{ TInlineLayoutStateStack }

procedure TInlineLayoutStateStack.Trace(Visitor: TVisitor);
var
  State: TInlineBoxState;
  Box: TBoxData;
begin
  for State in FStack do
    Visitor.Trace(State);
  for Box in FBoxes do
    Visitor.Trace(Box);
end;

function TInlineLayoutStateStack.LineBoxState: TInlineBoxState;
begin
  Result := FStack[0];
end;

function TInlineLayoutStateStack.OnBeginPlaceItems(Block: TLayoutBlockFlow; Info: TLineInfo; Baseline: TFontBaseline;
  LineHeightQuirk: Boolean; Line: TLogicalLineItems): TInlineBoxState;
var
  Box, Usual: TInlineBoxState;
begin
  FHasBlockInInline := False;
  if FStack = nil then
    FStack := [TInlineBoxState.Create]
  else
    { those that are still open from the line before }
    for Box in FStack do
    begin
      Box.FragmentStart := Line.Count;
      if Box.NeedsBoxFragment then
        AddBoxFragmentPlaceholder(Box, Line, Baseline);
      if LineHeightQuirk then
        Box.ResetTextMetrics
      else
        Box.Metrics := Box.TextMetrics;
      if Box.HasStartEdge then
        Box.HasStartEdge := Box.NeedsBoxFragment and (Box.Style.BoxDecorationBreak = Kw.kClone);
    end;

  { the first line may have another style }
  if LineBoxState.Style <> Info.LineStyle then
  begin
    LineBoxState.ResetStyle(Info.LineStyle, Block);
    if not LineHeightQuirk then
    begin
      LineBoxState.ComputeTextMetrics(Info.LineStyle, LineBoxState.Font, Baseline);
      if Info.UseFirstLineStyle and (Info.LineStyle <> Block.Style) and
        (Block.Style.ComputedLineHeight > Info.LineStyle.ComputedLineHeight) then
      begin
        Usual := TInlineBoxState.Create;
        Usual.ResetStyle(Block.Style, Block);
        Usual.ComputeTextMetrics(Block.Style, Block.Style.Font, Baseline);
        LineBoxState.TextMetrics := Usual.TextMetrics;
        LineBoxState.Metrics := Usual.Metrics;
      end;
    end;
  end;
  Result := FStack[High(FStack)];
end;

function TInlineLayoutStateStack.OnOpenTag(Item: TInlineItem; Piece: TInlineItemResult; Baseline: TFontBaseline;
  Line: TLogicalLineItems; MayNeedBoxFragment: Boolean): TInlineBoxState;
begin
  Result := TInlineBoxState.Create;
  System.Insert(Result, FStack, Length(FStack));
  Result.FragmentStart := Line.Count;
  Result.ResetStyle(Item.Style, Item.LayoutObject);
  Result.Item := Item;
  Result.HasStartEdge := True;
  Result.Margins := Piece.Margins;
  Result.Borders := Piece.Borders;
  Result.Padding := Piece.Padding;
  if MayNeedBoxFragment and Item.ShouldCreateBoxFragment then
  begin
    Result.NeedsBoxFragment := True;
    AddBoxFragmentPlaceholder(Result, Line, Baseline);
  end;
end;

function TInlineLayoutStateStack.OnCloseTag(Space: TConstraintSpace; Line: TLogicalLineItems; Box: TInlineBoxState;
  Baseline: TFontBaseline): TInlineBoxState;
begin
  Box.HasEndEdge := True;
  EndBoxState(Space, High(FStack), Line, Baseline);
  SetLength(FStack, Length(FStack) - 1);
  Result := FStack[High(FStack)];
end;

procedure TInlineLayoutStateStack.OnEndPlaceItems(Space: TConstraintSpace; Line: TLogicalLineItems;
  Baseline: TFontBaseline);
var
  I: LongInt;
  Box: TBoxData;
begin
  for I := High(FStack) downto 0 do
  begin
    if FStack[I].NeedsBoxFragment and (FStack[I].Style.BoxDecorationBreak = Kw.kClone) then
      FStack[I].HasEndEdge := True;
    EndBoxState(Space, I, Line, Baseline);
  end;
  { now the places have been moved up or down }
  for Box in FBoxes do
    Box.Rect.Offset := Line.Items[Box.FragmentStart].Rect.Offset;
end;

procedure TInlineLayoutStateStack.EndBoxState(Space: TConstraintSpace; Index: LongInt; Line: TLogicalLineItems;
  Baseline: TFontBaseline);
var
  Box: TInlineBoxState;
  IsPending: Boolean;
begin
  Box := FStack[Index];
  if Box.NeedsBoxFragment then
    AddBoxData(Space, Box, Line);
  IsPending := ApplyBaselineShift(Index, Line, Baseline);
  if (Index > 0) and not IsPending then
    FStack[Index - 1].Metrics.Unite(Box.Metrics);
end;

procedure TInlineLayoutStateStack.OnBlockInInline(const Metrics: TFontHeight; Line: TLogicalLineItems);
var
  Box: TInlineBoxState;
  Item: TLogicalLineItem;
begin
  FHasBlockInInline := True;
  for Box in FStack do
    Box.Metrics := Metrics;
  for Item in Line.Items do
  begin
    Item.Rect.Offset.BlockOffset := LayoutUnit(0);
    Item.Rect.Size.BlockSize := Metrics.LineHeight;
  end;
end;

procedure TInlineLayoutStateStack.AddBoxFragmentPlaceholder(Box: TInlineBoxState; Line: TLogicalLineItems;
  Baseline: TFontBaseline);
var
  Offset, Size: TLayoutUnit;
  Height: TFontHeight;
begin
  Offset := LayoutUnit(0);
  Size := Offset;
  if not IsEmptyLine then
  begin
    { as high as its font, whatever is in it }
    Height := Default(TFontHeight);
    if Box.Font.PrimaryFont <> nil then
      Height := Box.Font.PrimaryFont.FontMetrics.GetFontHeight(Baseline);
    Offset := -Height.Ascent - (Box.Borders.LineOver + Box.Padding.LineOver);
    Size := Height.LineHeight + Box.Borders.BlockSum + Box.Padding.BlockSum;
  end;
  Line.Add(TLogicalLineItem.CreatePlaceholder(Offset, Size));
end;

procedure TInlineLayoutStateStack.AddBoxData(Space: TConstraintSpace; Box: TInlineBoxState; Line: TLogicalLineItems);
var
  Data: TBoxData;
  Placeholder: TLogicalLineItem;
  HasEdge: Boolean;
  Swapped, Advance: TLayoutUnit;
begin
  Placeholder := Line.Items[Box.FragmentStart];
  Data := TBoxData.Create;
  Data.FragmentStart := Box.FragmentStart;
  Data.FragmentEnd := Line.Count;
  Data.Item := Box.Item;
  Data.Rect.Size := Placeholder.Rect.Size;
  Data.Borders := Box.Borders;
  Data.Padding := Box.Padding;
  if Box.HasStartEdge then
  begin
    Data.HasLineLeftEdge := True;
    Data.MarginLineLeft := Box.Margins.InlineStart;
    Data.MarginBorderPaddingLineLeft := Box.Margins.InlineStart + Box.Borders.InlineStart + Box.Padding.InlineStart;
  end
  else
  begin
    Data.Borders.InlineStart := LayoutUnit(0);
    Data.Padding.InlineStart := LayoutUnit(0);
  end;
  if Box.HasEndEdge then
  begin
    Data.HasLineRightEdge := True;
    Data.MarginLineRight := Box.Margins.InlineEnd;
    Data.MarginBorderPaddingLineRight := Box.Margins.InlineEnd + Box.Borders.InlineEnd + Box.Padding.InlineEnd;
  end
  else
  begin
    Data.Borders.InlineEnd := LayoutUnit(0);
    Data.Padding.InlineEnd := LayoutUnit(0);
  end;
  if Box.Style.GetDirection = TTextDirection.kRtl then
  begin
    HasEdge := Data.HasLineLeftEdge;
    Data.HasLineLeftEdge := Data.HasLineRightEdge;
    Data.HasLineRightEdge := HasEdge;
    Swapped := Data.MarginLineLeft;
    Data.MarginLineLeft := Data.MarginLineRight;
    Data.MarginLineRight := Swapped;
    Swapped := Data.MarginBorderPaddingLineLeft;
    Data.MarginBorderPaddingLineLeft := Data.MarginBorderPaddingLineRight;
    Data.MarginBorderPaddingLineRight := Swapped;
  end;

  if Data.FragmentEnd > Data.FragmentStart + 1 then
  begin
    System.Insert(Data, FBoxes, Length(FBoxes));
    Exit;
  end;
  { nothing is in it: then it is an item like others }
  Placeholder.Rect.Offset.InlineOffset := Placeholder.Rect.Offset.InlineOffset + Data.MarginLineLeft;
  Placeholder.Rect.Offset := Placeholder.Rect.Offset + ComputeRelativeOffsetForInline(Space, Data.Item.Style);
  Advance := Data.MarginBorderPaddingLineLeft + Data.MarginBorderPaddingLineRight;
  Data.Rect.Size.InlineSize := Advance - Data.MarginLineLeft - Data.MarginLineRight;
  Placeholder.LayoutResult := Data.CreateBoxFragment(Space, Line, LayoutUnit(0));
  Placeholder.InlineSize := Advance;
end;

procedure TInlineLayoutStateStack.ChildInserted(Index: LongInt);
var
  State: TInlineBoxState;
  Box: TBoxData;
begin
  for State in FStack do
    if State.FragmentStart >= Index then
      Inc(State.FragmentStart);
  for Box in FBoxes do
  begin
    if Box.FragmentStart >= Index then
      Inc(Box.FragmentStart);
    if Box.FragmentEnd >= Index then
      Inc(Box.FragmentEnd);
  end;
end;

{ --- text in both directions }

procedure TInlineLayoutStateStack.PrepareForReorder(Line: TLogicalLineItems);
var
  Index, Inner, I: LongInt;
begin
  { inner boxes come before those around them }
  for Index := 1 to Length(FBoxes) do
    for I := FBoxes[Index - 1].FragmentStart to FBoxes[Index - 1].FragmentEnd - 1 do
    begin
      Inner := Line.Items[I].BoxDataIndex;
      if Inner = 0 then
      begin
        Line.Items[I].BoxDataIndex := Index;
        Continue;
      end;
      while Inner <> Index do
      begin
        if FBoxes[Inner - 1].ParentIndex = 0 then
        begin
          FBoxes[Inner - 1].ParentIndex := Index;
          Break;
        end;
        Inner := FBoxes[Inner - 1].ParentIndex;
      end;
    end;
end;

procedure TInlineLayoutStateStack.UpdateAfterReorder(Line: TLogicalLineItems);
var
  Box: TBoxData;
  Parts: TArray<TBoxData>;
  Index: LongInt;
begin
  if FBoxes = nil then
    Exit;
  for Box in FBoxes do
  begin
    Box.FragmentStart := 0;
    Box.FragmentEnd := 0;
  end;
  Parts := nil;
  Index := 0;
  while Index < Line.Count do
    Index := UpdateBoxDataFragmentRange(Line, Index, Parts);
  if Parts <> nil then
    UpdateFragmentedBoxDataEdges(Parts);
end;

function TInlineLayoutStateStack.UpdateBoxDataFragmentRange(Line: TLogicalLineItems; Index: LongInt;
  var Parts: TArray<TBoxData>): LongInt;
var
  BoxIndex, Start: LongInt;
  Item: TLogicalLineItem;
  Box, Part: TBoxData;
begin
  while Index < Line.Count do
  begin
    BoxIndex := Line.Items[Index].BoxDataIndex;
    if BoxIndex = 0 then
    begin
      Inc(Index);
      Continue;
    end;
    Box := FBoxes[BoxIndex - 1];
    { next time the item stands for the box around this one }
    Line.Items[Index].BoxDataIndex := Box.ParentIndex;
    Start := Index;
    Inc(Index);
    while Index < Line.Count do
    begin
      Item := Line.Items[Index];
      while (Item.BoxDataIndex > 0) and (Item.BoxDataIndex < BoxIndex) do
        UpdateBoxDataFragmentRange(Line, Index, Parts);
      if Item.BoxDataIndex <> BoxIndex then
        Break;
      Item.BoxDataIndex := Box.ParentIndex;
      Inc(Index);
    end;
    if Box.FragmentEnd = 0 then
    begin
      Box.FragmentStart := Start;
      Box.FragmentEnd := Index;
    end
    else
    begin
      Part := TBoxData.CreatePart(Box, Start, Index);
      Part.FragmentedIndex := BoxIndex;
      System.Insert(Part, Parts, Length(Parts));
    end;
    if Box.ParentIndex > 0 then
      Exit(Start);
    Exit(Index);
  end;
  Result := Index;
end;

procedure TInlineLayoutStateStack.UpdateFragmentedBoxDataEdges(Parts: TArray<TBoxData>);
var
  I, J, At: LongInt;
  Part, Box, Last: TBoxData;
begin
  for I := 1 to High(Parts) do
  begin
    Part := Parts[I];
    J := I;
    while (J > 0) and ((Parts[J - 1].FragmentedIndex > Part.FragmentedIndex) or
      ((Parts[J - 1].FragmentedIndex = Part.FragmentedIndex) and (Parts[J - 1].FragmentStart > Part.FragmentStart))) do
    begin
      Parts[J] := Parts[J - 1];
      Dec(J);
    end;
    Parts[J] := Part;
  end;

  for I := High(Parts) downto 0 do
  begin
    Part := Parts[I];
    At := Part.FragmentedIndex;
    Part.FragmentedIndex := 0;
    System.Insert(Part, FBoxes, At);
    for Box in FBoxes do
      if Box.FragmentedIndex >= At then
        Inc(Box.FragmentedIndex);
    if FBoxes[At - 1].FragmentedIndex = 0 then
      FBoxes[At - 1].FragmentedIndex := At;
  end;
  { the right edge belongs to the last piece }
  for Box in FBoxes do
    if (Box.FragmentedIndex > 0) and Box.HasLineRightEdge then
    begin
      Last := FBoxes[Box.FragmentedIndex];
      Last.HasLineRightEdge := True;
      Last.MarginLineRight := Box.MarginLineRight;
      Last.MarginBorderPaddingLineRight := Box.MarginBorderPaddingLineRight;
      Last.Padding.InlineEnd := Box.Padding.InlineEnd;
      Box.HasLineRightEdge := False;
      Box.MarginLineRight := LayoutUnit(0);
      Box.MarginBorderPaddingLineRight := LayoutUnit(0);
      Box.Padding.InlineEnd := LayoutUnit(0);
    end;
end;

{ --- places along the line }

function TInlineLayoutStateStack.ComputeInlinePositions(Line: TLogicalLineItems; Position: TLayoutUnit;
  IgnoreEdges: Boolean): TLayoutUnit;
type
  TEdges = record
    Left, Right: TLayoutUnit;
  end;
var
  Item, First, Last: TLogicalLineItem;
  Box: TBoxData;
  Edges: TArray<TEdges>;
  Left, Right: TLayoutUnit;
begin
  for Item in Line.Items do
  begin
    Item.MarginLineLeft := Item.Rect.Offset.InlineOffset;
    Item.Rect.Offset.InlineOffset := Item.Rect.Offset.InlineOffset + Position;
    if Item.HasFragment then
      Position := Position + Item.InlineSize;
  end;
  if FBoxes = nil then
    Exit(Position);

  if not IgnoreEdges then
    for Box in FBoxes do
    begin
      if not Box.MarginBorderPaddingLineLeft.IsZero then
      begin
        Line.MoveInInlineDirection(Box.MarginBorderPaddingLineLeft, Box.FragmentStart, Line.Count);
        Position := Position + Box.MarginBorderPaddingLineLeft;
      end;
      if not Box.MarginBorderPaddingLineRight.IsZero then
      begin
        Line.MoveInInlineDirection(Box.MarginBorderPaddingLineRight, Box.FragmentEnd, Line.Count);
        Position := Position + Box.MarginBorderPaddingLineRight;
      end;
    end;

  { of boxes that begin or end at the same item }
  Edges := nil;
  SetLength(Edges, Line.Count);
  for Box in FBoxes do
  begin
    First := Line.Items[Box.FragmentStart];
    Last := Line.Items[Box.FragmentEnd - 1];
    Left := First.Rect.Offset.InlineOffset - First.MarginLineLeft;
    Right := Last.Rect.Offset.InlineOffset - Last.MarginLineLeft + Last.InlineSize;
    if not IgnoreEdges then
    begin
      Edges[Box.FragmentStart].Left := Edges[Box.FragmentStart].Left + Box.MarginBorderPaddingLineLeft;
      Edges[Box.FragmentEnd - 1].Right := Edges[Box.FragmentEnd - 1].Right + Box.MarginBorderPaddingLineRight;
      Left := Left + Box.MarginLineLeft;
      Right := Right - Box.MarginLineRight;
    end;
    Left := Left - Edges[Box.FragmentStart].Left;
    Right := Right + Edges[Box.FragmentEnd - 1].Right;
    Box.Rect.Offset.InlineOffset := Left;
    Box.Rect.Size.InlineSize := Right - Left;
  end;
  Result := Position;
end;

procedure TInlineLayoutStateStack.ApplyRelativePositioning(Space: TConstraintSpace; Line: TLogicalLineItems);
var
  Moved: TArray<TLogicalOffset>;
  Box: TBoxData;
  Offset: TLogicalOffset;
  I: LongInt;
begin
  if FBoxes = nil then
    Exit;
  Moved := nil;
  SetLength(Moved, Line.Count);
  for Box in FBoxes do
  begin
    Offset := ComputeRelativeOffsetForInline(Space, Box.Item.Style);
    for I := Box.FragmentStart to Box.FragmentEnd - 1 do
    begin
      Line.Items[I].Rect.Offset := Line.Items[I].Rect.Offset + Offset;
      Moved[I] := Moved[I] + Offset;
    end;
  end;
  for Box in FBoxes do
    Box.Rect.Offset := Box.Rect.Offset + Moved[Box.FragmentStart];
end;

procedure TInlineLayoutStateStack.CreateBoxFragments(Space: TConstraintSpace; Line: TLogicalLineItems;
  const LineHeight: TLayoutUnit; IsOpaque: Boolean);
var
  Box: TBoxData;
  Item: TLogicalLineItem;
  Fragment: TLayoutResult;
  Start, End_: LongInt;
begin
  for Box in FBoxes do
  begin
    Start := Box.FragmentStart;
    End_ := Box.FragmentEnd;
    Fragment := Box.CreateBoxFragment(Space, Line, LineHeight, IsOpaque);
    Item := Line.Items[Start];
    if Item.IsPlaceholder then
    begin
      Item.LayoutResult := Fragment;
      Item.Rect := Box.Rect;
      Item.ChildrenCount := End_ - Start;
      Continue;
    end;
    { a further piece of a box has no place of its own yet }
    Item := TLogicalLineItem.Create;
    Item.LayoutResult := Fragment;
    Item.Rect := Box.Rect;
    Item.ChildrenCount := End_ - Start + 1;
    Item.BidiLevel := 0;
    Line.Insert(Start, Item);
    ChildInserted(Start + 1);
  end;
  FBoxes := nil;
end;

{ --- vertical-align }

{ how far down an element of a text in an svg goes, for baseline-shift and alignment-baseline }
function TInlineLayoutStateStack.BaselineShiftInSVG(Index: LongInt): TLayoutUnit;

  function Alignment(Box: TInlineBoxState): TLayoutUnit;
  begin
    Result := LayoutUnit(0);
    if Box.Font.PrimaryFont <> nil then
      Result := Box.Font.PrimaryFont.FontMetrics.FixedAscent(Box.Style.GetFontBaseline) -
        Box.Font.PrimaryFont.FontMetrics.FixedAscent(Box.AlignmentType);
  end;

var
  Box: TInlineBoxState;
  Value: TCSSValue;
  FontSize: Single;
begin
  Box := FStack[Index];
  Value := Box.Style.BaselineShift;
  Result := LayoutUnit(0);
  if IsWordValue(Value, Kw.kSub) or IsWordValue(Value, Kw.kSuper) then
  begin
    if Box.Font.PrimaryFont <> nil then
      Result := LayoutUnit(Single(Box.Font.PrimaryFont.FontMetrics.FloatHeight / 2));
    if IsWordValue(Value, Kw.kSuper) and (Box.Font.PrimaryFont <> nil) then
      Result := LayoutUnit(Single(-Box.Font.PrimaryFont.FontMetrics.FloatHeight / 2));
  end
  else if not (Value is TCSSIdentifierValue) then
  begin
    FontSize := Box.Font.Description.ComputedPixelSize / Box.ScalingFactor;
    Result := LayoutUnit(Single(-SVGLengthOf(Value, Box.Style, FontSize) * Box.ScalingFactor));
  end;
  Result := Result + Alignment(Box);
  if Index > 0 then
    Result := Result - Alignment(FStack[Index - 1]);
end;

{ True if it can only be placed later }
function TInlineLayoutStateStack.ApplyBaselineShift(Index: LongInt; Line: TLogicalLineItems; Baseline: TFontBaseline):
  Boolean;
var
  Box, Parent: TInlineBoxState;
  Shift, FontSize, Height: TLayoutUnit;
  I, End_, Ancestor: LongInt;
  HasTopOrBottom: Boolean;
  Max: TFontHeight;
  Align: TVerticalAlign;
  Length_: TLength;

  procedure MoveChild(var Child: TPendingPositions);
  begin
    Child.Metrics.Move(Shift);
    Box.Metrics.Unite(Child.Metrics);
    Line.MoveInBlockDirection(Shift, Child.FragmentStart, Child.FragmentEnd);
  end;

  procedure MakePending(Target: TInlineBoxState);
  var
    Positions: TPendingPositions;
  begin
    Positions.FragmentStart := Box.FragmentStart;
    Positions.FragmentEnd := End_;
    Positions.Metrics := Box.Metrics;
    Positions.Align := Align;
    System.Insert(Positions, Target.Pending, Length(Target.Pending));
  end;

begin
  Result := False;
  if FHasBlockInInline then
    Exit;
  Box := FStack[Index];

  { what waited for the height of this one }
  if Box.Pending <> nil then
  begin
    HasTopOrBottom := False;
    for I := 0 to High(Box.Pending) do
    begin
      if Box.Pending[I].Metrics.IsEmpty then
        Box.Pending[I].Metrics := Default(TFontHeight);
      Shift := LayoutUnit(0);
      case Box.Pending[I].Align of
        TVerticalAlign.kTextTop:
          Shift := Box.Pending[I].Metrics.Ascent + Box.FindTextTop(Baseline);
        TVerticalAlign.kTextBottom:
          if Box.Font.PrimaryFont <> nil then
            Shift := Box.Font.PrimaryFont.FontMetrics.FixedDescent(Baseline) - Box.Pending[I].Metrics.Descent;
      else
        HasTopOrBottom := True;
        Continue;
      end;
      MoveChild(Box.Pending[I]);
    end;
    if HasTopOrBottom then
    begin
      Max := MetricsForTopAndBottomAlign(Box, Line);
      for I := 0 to High(Box.Pending) do
      begin
        case Box.Pending[I].Align of
          TVerticalAlign.kTop: Shift := Box.Pending[I].Metrics.Ascent - Max.Ascent;
          TVerticalAlign.kBottom: Shift := Max.Descent - Box.Pending[I].Metrics.Descent;
        else
          Continue;
        end;
        MoveChild(Box.Pending[I]);
      end;
    end;
    Box.Pending := nil;
  end;

  Align := VerticalAlignOf(Box.Style);
  End_ := Line.Count;
  if Box.IsSVG then
  begin
    if Box.FragmentStart = End_ then
      Exit;
    Shift := BaselineShiftInSVG(Index);
    if not Box.Metrics.IsEmpty then
      Box.Metrics.Move(Shift);
    Line.MoveInBlockDirection(Shift, Box.FragmentStart, End_);
    Exit;
  end;
  if (Align = TVerticalAlign.kBaseline) or (Box.FragmentStart = End_) or (Index = 0) then
    Exit;

  Parent := FStack[Index - 1];
  case Align of
    TVerticalAlign.kSub, TVerticalAlign.kSuper:
      begin
        FontSize := TLayoutUnit.FromFloatRound(Parent.Style.Font.Description.ComputedSize);
        if Align = TVerticalAlign.kSub then
          Shift := FontSize / 5 + LayoutUnit(1)
        else
          Shift := -(FontSize / 3 + LayoutUnit(1));
      end;
    TVerticalAlign.kLength:
      begin
        Length_ := ComputedLength(Box.Style.VerticalAlign, Box.Style.EffectiveZoom);
        if Length_.HasPercent then
          Height := Box.Style.ComputedLineHeight
        else
          Height := Box.TextMetrics.LineHeight;
        Shift := -ValueForLength(Length_, Height);
      end;
    TVerticalAlign.kMiddle, TVerticalAlign.kBaselineMiddle:
      begin
        Shift := (Box.Metrics.Ascent - Box.Metrics.Descent) / 2;
        if (Align = TVerticalAlign.kMiddle) and (Parent.Style.Font.PrimaryFont <> nil) then
          Shift := Shift - TLayoutUnit.FromFloatRound(Parent.Style.Font.PrimaryFont.FontMetrics.XHeight / 2);
      end;
    TVerticalAlign.kTop, TVerticalAlign.kBottom:
      begin
        Ancestor := Index - 1;
        while (Ancestor > 0) and not (VerticalAlignOf(FStack[Ancestor].Style) in [TVerticalAlign.kTop,
          TVerticalAlign.kBottom]) do
          Dec(Ancestor);
        MakePending(FStack[Ancestor]);
        Exit(True);
      end;
  else
    MakePending(Parent);
    Exit(True);
  end;
  if not Box.Metrics.IsEmpty then
    Box.Metrics.Move(Shift);
  Line.MoveInBlockDirection(Shift, Box.FragmentStart, End_);
end;

function TInlineLayoutStateStack.MetricsForTopAndBottomAlign(Box: TInlineBoxState; Line: TLogicalLineItems):
  TFontHeight;
var
  Metrics, Part: TFontHeight;
  Data: TBoxData;
  Ascent: TLayoutUnit;
  Child: TPendingPositions;
begin
  { boxes that are closed count although they are not in Box.Metrics yet }
  Metrics := Box.Metrics;
  for Data in FBoxes do
  begin
    if VerticalAlignOf(Data.Item.Style) in [TVerticalAlign.kTop, TVerticalAlign.kBottom] then
      Continue;
    Ascent := -Line.Items[Data.FragmentStart].Rect.Offset.BlockOffset;
    Part := TFontHeight.Create(Ascent - Data.Padding.LineOver,
      Data.Rect.Size.BlockSize - Ascent - Data.Padding.LineUnder);
    Part.AddLeading(CalculateLeadingSpace(Data.Item.Style.ComputedLineHeight, Part));
    Metrics.Unite(Part);
  end;
  if Metrics.IsEmpty then
    Metrics := Default(TFontHeight);

  Result := Metrics;
  for Child in Box.Pending do
    if (Child.Align in [TVerticalAlign.kTop, TVerticalAlign.kBottom]) and
      (Child.Metrics.LineHeight > Result.LineHeight) then
      if Child.Align = TVerticalAlign.kTop then
        Result := TFontHeight.Create(Metrics.Ascent, Child.Metrics.LineHeight - Metrics.Ascent)
      else
        Result := TFontHeight.Create(Child.Metrics.LineHeight - Metrics.Descent, Metrics.Descent);
end;

end.
