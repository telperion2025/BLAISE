{ blink.line_breaker - finds out how much goes into the next line. After Chromium 150's
  third_party/blink/renderer/core/layout/inline/line_breaker.*, leading_floats.h and line_break_point.h. Copyright
  2016 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE.

  What is different here:
  - Nothing for ruby, text in SVG, upright digits in vertical text and columns or pages yet.
  - There are no dictionaries for hyphens: auto and keep-all do what manual and normal do for phrases and words. }
unit blink.line_breaker;
{$mode delphi}{$H+}{$modeswitch nestedprocvars}
{$scopedenums on}

interface

uses
  icu.ubidi, blink.layout_unit, blink.optional, blink.text_direction, blink.computed_style, blink.layout_locale,
  blink.font, blink.font_description, blink.text_break_iterator, blink.run_segmenter, blink.harfbuzz_shaper,
  blink.shape_result,
  blink.shape_result_spacing, blink.shaping_line_breaker, blink.layout_geometry, blink.exclusion_space,
  blink.layout_object, blink.constraint_space, blink.layout_result, blink.floats_utils, blink.inline_item,
  blink.line_info, blink.svg_text_data;

type
  { lines as they are, or only their smallest and largest width }
  TLineBreakerMode = (kContent, kMinContent, kMaxContent);

  { a float before all text of a block }
  TLeadingFloat = record
    ItemIndex: LongInt;
    PositionedFloat: TPositionedFloat;
  end;
  TLeadingFloats = record
    Floats: TArray<TLeadingFloat>;
    { all items before it are done }
    HandledIndex: LongInt;
  end;

  { where a line is to end }
  TLineBreakPoint = record
    { the next line begins at Offset. End_ is without spaces }
    Offset, End_: TInlineItemTextIndex;
    IsHyphenated: Boolean;
    LineWidth: TLayoutUnit;
    function IsNone: Boolean; inline;
  end;

  PExclusionSpace = ^TExclusionSpace;
  { for each item }
  PSizeCache = ^TArray<TLayoutUnit>;

  TLineBreaker = class
  private type
    TState = (kDone,
      { the line is too long, and there is no place to end it before here }
      kOverflow,
      { only what may hang over the end can still follow }
      kTrailing, kContinue);
    TWhitespaceState = (kLeading, kNone, kUnknown, kCollapsible, kCollapsed, kPreserved);
    TBreakResult = (kSuccess, kOverflow, kBreakAt);
  private
    FState: TState;
    FCurrent: TInlineItemTextIndex;
    FBreakAt: TLineBreakPoint;
    FTrailingWhitespace: TWhitespaceState;
    { the end of what is in the line now }
    FPosition: TLayoutUnit;
    FAppliedTextIndent: TLayoutUnit;
    FAvailableWidth, FOverrideAvailableWidth, FEllipsisWidth: TLayoutUnit;
    FOpportunity: TLineLayoutOpportunity;
    FBlock: TLayoutBlockFlow;
    FNodeData: TInlineNodeData;
    FData: TInlineItemsData;
    FMode: TLineBreakerMode;
    FText: UnicodeString;
    FSpace: TConstraintSpace;
    FExclusionSpace: PExclusionSpace;
    FBreakToken: TInlineBreakToken;
    FBaseDirection: TTextDirection;
    FCurrentStyle: TComputedStyle;
    FIterator: TLazyLineBreakIterator;
    FShaper: THarfBuzzShaper;
    FSpacing: TShapeResultSpacing;
    { of the item that ends with a hyphen, or -1 }
    FHyphenIndex: LongInt;
    FHasAnyHyphens: Boolean;
    { an item that ends with a space that is to go, and how it is without that. The latter is nil if nothing remains }
    FTrailingSpaceItem: TInlineItemResult;
    FTrailingSpaceShape: TShapeResultView;
    FLeadingFloats: TLeadingFloats;
    FLeadingFloatsIndex: LongInt;
    FMaxSizeCache: PSizeCache;
    FDependsOnBlockConstraints: PBoolean;
    { box-decoration-break: clone }
    FClonedCount: LongInt;
    FClonedInitialSize, FClonedEndSize: TLayoutUnit;
    FHasCloned: Boolean;

    FIsFirstFormattedLine, FUseFirstLineStyle: Boolean;
    FAutoWrap, FDisallowAutoWrap: Boolean;
    { of a text in an svg: does the place of any character but the first matter? How many characters are behind, and
      what is said of them }
    FNeedsSVGSegments: Boolean;
    FSVGOffset: LongInt;
    FSVGIterator: TSVGCharacterDataIterator;
    FBreakAnywhereIfOverflow, FOverrideBreakAnywhere, FDisablePhrase: Boolean;
    FForceNonEmptyIfLastLine: Boolean;
    FIsForcedBreak, FPreviousLineHadForcedBreak: Boolean;
    FStickyImagesQuirk: Boolean;
    FDisableScore, FDisableBisect: Boolean;

    function AvailableWidthToFit: TLayoutUnit; inline;
    function RemainingAvailableWidth: TLayoutUnit; inline;
    function CanFitOnLine: Boolean; inline;
    function HasHyphen: Boolean; inline;
    procedure UpdateAvailableWidth;
    procedure ComputeBaseDirection;
    procedure RecalcClonedBoxDecorations;
    procedure SetCurrentStyle(Style: TComputedStyle);
    procedure SetCurrentStyleForce(Style: TComputedStyle);
    function ComputeCurrentStyle(ResultIndex: LongInt; Line: TLineInfo): TComputedStyle;

    function AddItem(Item: TInlineItem; EndOffset: LongInt; Line: TLineInfo): TInlineItemResult; overload;
    function AddItem(Item: TInlineItem; Line: TLineInfo): TInlineItemResult; overload;
    procedure AddEmptyItem(Item: TInlineItem; Line: TLineInfo);
    procedure MoveToNextOf(Item: TInlineItem); overload;
    procedure MoveToNextOf(Piece: TInlineItemResult); overload;

    function AddHyphen(Line: TLineInfo; Index: LongInt): TLayoutUnit;
    function RemoveHyphen(Line: TLineInfo): TLayoutUnit;
    procedure RestoreLastHyphen(Line: TLineInfo);

    procedure PrepareNextLine(Line: TLineInfo);
    procedure BreakLine(Line: TLineInfo);
    function CreateBreakToken(Line: TLineInfo): TInlineBreakToken;

    function CanBreakAfterAtomicInline(Item: TInlineItem): Boolean;
    function AtomicInlineItemAfter(Item: TInlineItem): TInlineItem;
    function IgnorableBidiControlLength(Item: TInlineItem): LongInt;
    function CanBreakAfter(Item: TInlineItem): Boolean;
    procedure ComputeCanBreakAfter(Piece: TInlineItemResult);

    function ShapeText(Item: TInlineItem; Start, End_: LongInt; const Options: TShapeOptions): TShapeResult;
    function ShouldCreateNewSVGSegment: Boolean;
    procedure SplitTextIntoSegments(Item: TInlineItem; Line: TLineInfo);
    procedure HandleText(Item: TInlineItem; Shape: TShapeResult; Line: TLineInfo);
    procedure HandleEmptyText(Item: TInlineItem; Line: TLineInfo);
    function BreakText(Index: LongInt; Item: TInlineItem; Shape: TShapeResult; AvailableWidth,
      AvailableWidthWithHyphens: TLayoutUnit; Line: TLineInfo): TBreakResult;
    function BreakTextAt(Index: LongInt; Breaker: TShapingLineBreaker; Line: TLineInfo): Boolean;
    function BreakTextAtPreviousOpportunity(Piece: TInlineItemResult): Boolean;
    function HandleTextForFastMinContent(Piece: TInlineItemResult; Item: TInlineItem; Shape: TShapeResult;
      Line: TLineInfo): Boolean;

    function NeedsAccurateEndPosition(Line: TLineInfo; Item: TInlineItem): Boolean;
    function TruncateLineEndResult(Line: TLineInfo; Piece: TInlineItemResult; EndOffset: LongInt): TShapeResultView;
    procedure HandleTrailingSpaces(Item: TInlineItem; Shape: TShapeResult; Line: TLineInfo);
    procedure RewindTrailingOpenTags(Line: TLineInfo);
    procedure RemoveTrailingCollapsibleSpace(Line: TLineInfo);
    function TrailingCollapsibleSpaceWidth(Line: TLineInfo): TLayoutUnit;
    procedure ComputeTrailingCollapsibleSpace(Line: TLineInfo);
    procedure SplitTrailingBidiPreservedSpace(Line: TLineInfo);

    procedure HandleForcedLineBreak(Item: TInlineItem; Line: TLineInfo);
    procedure HandleControlItem(Item: TInlineItem; Line: TLineInfo);
    procedure HandleBidiControlItem(Item: TInlineItem; Line: TLineInfo);
    procedure HandleAtomicInline(Item: TInlineItem; Line: TLineInfo);
    procedure ComputeMinMaxSizeForBlockChild(Item: TInlineItem; Piece: TInlineItemResult);
    procedure HandleBlockInInline(Item: TInlineItem; Line: TLineInfo);
    procedure HandleOutOfFlow(Item: TInlineItem; Line: TLineInfo);
    procedure HandleOpenTag(Item: TInlineItem; Line: TLineInfo);
    procedure HandleCloseTag(Item: TInlineItem; Line: TLineInfo);

    function ShouldPushFloatAfterLine(var Unpositioned: TUnpositionedFloat; Line: TLineInfo): Boolean;
    procedure HandleFloat(Item: TInlineItem; Line: TLineInfo);
    procedure UpdateLineOpportunity;
    procedure RewindFloats(NewEnd: LongInt; Line: TLineInfo);

    function HandleOverflowIfNeeded(Line: TLineInfo): Boolean;
    procedure HandleOverflow(Line: TLineInfo);
    procedure RetryAfterOverflow(Line: TLineInfo);
    procedure RewindOverflow(NewEnd: LongInt; Line: TLineInfo);
    procedure Rewind(NewEnd: LongInt; Line: TLineInfo);
  public
    constructor Create(Block: TLayoutBlockFlow; Data: TInlineNodeData; Mode: TLineBreakerMode; Space: TConstraintSpace;
      const Opportunity: TLineLayoutOpportunity; const LeadingFloats: TLeadingFloats; BreakToken: TInlineBreakToken;
      ExclusionSpace: PExclusionSpace);
    destructor Destroy; override;
    procedure NextLine(Line: TLineInfo);
    function IsFinished: Boolean;
    procedure SetLineOpportunity(const Value: TLineLayoutOpportunity);
    { only for the next line }
    procedure OverrideAvailableWidth(const Value: TLayoutUnit);
    procedure SetBreakAt(const Value: TLineBreakPoint);
    { room for it at the end }
    procedure SetLineClampEllipsisWidth(const Value: TLayoutUnit);
    { in the search for the smallest width the largest ones of boxes are kept for the search for the largest }
    procedure SetIntrinsicSizeOutputs(MaxSizeCache: PSizeCache; DependsOnBlockConstraints: PBoolean);
    { is there a place where this line may end earlier? }
    function CanBreakInside(Line: TLineInfo): Boolean; overload;
    function CanBreakInside(Piece: TInlineItemResult): Boolean; overload;
    property ItemsData: TInlineItemsData read FData;
    property HasClonedBoxDecorations: Boolean read FHasCloned;
    { balancing or evening out the lines makes no sense }
    property ShouldDisableScoreLineBreak: Boolean read FDisableScore;
    property ShouldDisableBisectLineBreak: Boolean read FDisableBisect;
  end;

{ borders, padding and margins. False if there are none }
function ComputeOpenTagResult(Item: TInlineItem; Space: TConstraintSpace; Piece: TInlineItemResult): Boolean;
{ the smallest and the largest width of an atomic inline or a float, without margins }
function ContentContributionOf(Child: TLayoutBox; Block: TLayoutBlockFlow; Space: TConstraintSpace):
  TMinMaxSizesResult;
{ tabs in the lines are as wide as spaces of it }
function FontForTab(Block: TLayoutBox): TFont;

implementation

uses
  base.strings.string_view, icu.uchar, icu.brkiter, blink.character, blink.length, blink.length_functions,
  blink.writing_mode,
  blink.css_value_keywords, blink.computed_style_constants, blink.layout_style, blink.simple_font_data,
  blink.hyphenation, blink.dom, blink.length_utils, blink.block_node, blink.svg_text_layout_attributes_builder;

type
  Kw = TCSSValueID;

  { it shapes with the settings of the line breaker }
  TItemShapingLineBreaker = class(TShapingLineBreaker)
  private
    FOwner: TLineBreaker;
    FItem: TInlineItem;
  protected
    function Shape(Start, End_: LongInt; const Options: TShapeOptions): TShapeResult; override;
  end;

function TItemShapingLineBreaker.Shape(Start, End_: LongInt; const Options: TShapeOptions): TShapeResult;
begin
  Result := FOwner.ShapeText(FItem, Start, End_, Options);
end;

function TLineBreakPoint.IsNone: Boolean;
begin
  Result := Offset.TextOffset = 0;
end;

{ --- helpers --- }

function FontForTab(Block: TLayoutBox): TFont;
begin
  if (Block.PseudoId = kPseudoIdFirstLetter) and (Block.Parent <> nil) then
    Result := Block.Parent.Style.Font
  else
    Result := Block.Style.Font;
end;

function IsBreakableSpace(C: WideChar): Boolean; inline;
begin
  Result := (C = ' ') or (C = #9);
end;

function IsBreakableSpaceOrOtherSeparator(C: WideChar): Boolean; inline;
begin
  Result := IsBreakableSpace(C) or IsOtherSpaceSeparator(Ord(C));
end;

function IsAllBreakableSpaces(const Text: UnicodeString; Start, End_: LongInt): Boolean;
var
  I: LongInt;
begin
  for I := Start + 1 to End_ do
    if not IsBreakableSpace(Text[I]) then
      Exit(False);
  Result := True;
end;

function IsBidiTrailingSpace(C: WideChar): Boolean; inline;
begin
  Result := u_charDirection(Ord(C)) = TCharDirection.WhiteSpaceNeutral;
end;

function CanBreakAfterLast(Line: TLineInfo): Boolean; inline;
begin
  Result := (Line.Results <> nil) and Line.Results[High(Line.Results)].CanBreakAfter;
end;

function LastCreatesLineBox(Line: TLineInfo): Boolean; inline;
begin
  Result := (Line.Results <> nil) and Line.Results[High(Line.Results)].ShouldCreateLineBox;
end;

function LastHasUnpositionedFloats(Line: TLineInfo): Boolean; inline;
begin
  Result := (Line.Results <> nil) and Line.Results[High(Line.Results)].HasUnpositionedFloats;
end;

function ComputeInlineEndSize(Space: TConstraintSpace; Style: TComputedStyle): TLayoutUnit;
begin
  Result := ComputeMarginsForSelf(Space, Style).InlineEnd + ComputeBordersForInline(Style).InlineEnd +
    ComputePadding(Space, Style).InlineEnd;
end;

function ComputeOpenTagResult(Item: TInlineItem; Space: TConstraintSpace; Piece: TInlineItemResult): Boolean;
var
  Style: TComputedStyle;
  IsFlipped: Boolean;
begin
  Style := Item.Style;
  Result := Item.ShouldCreateBoxFragment and (Item.LayoutObject.SVG = nil) and
    (Style.HasBorder or Style.MayHavePadding or Style.MayHaveMargin);
  if not Result then
    Exit;
  IsFlipped := IsFlippedLinesWritingMode(Style.GetWritingMode);
  Piece.Borders := TLineBoxStrut.Create(ComputeBordersForInline(Style), IsFlipped);
  Piece.Padding := TLineBoxStrut.Create(ComputePadding(Space, Style), IsFlipped);
  Piece.Margins := TLineBoxStrut.Create(ComputeMarginsForSelf(Space, Style), IsFlipped);
  Piece.InlineSize := Piece.Margins.InlineStart + Piece.Borders.InlineStart + Piece.Padding.InlineStart;
end;

{ of the inlines that end after the float }
function ComputeFloatAncestorInlineEndSize(Space: TConstraintSpace; const Items: TInlineItems; Index: LongInt):
  TLayoutUnit;
begin
  Result := LayoutUnit(0);
  while Index < Length(Items) do
  begin
    if Items[Index].ItemType = TInlineItemType.kCloseTag then
      Result := Result + ComputeInlineEndSize(Space, Items[Index].Style)
    else if (Items[Index].ItemType = TInlineItemType.kOpenTag) or not Items[Index].IsEmptyItem then
      Exit;
    Inc(Index);
  end;
end;

{ --- TLineBreaker --- }

constructor TLineBreaker.Create(Block: TLayoutBlockFlow; Data: TInlineNodeData; Mode: TLineBreakerMode;
  Space: TConstraintSpace; const Opportunity: TLineLayoutOpportunity; const LeadingFloats: TLeadingFloats;
  BreakToken: TInlineBreakToken; ExclusionSpace: PExclusionSpace);
var
  I: SizeInt;
begin
  FBlock := Block;
  FNodeData := Data;
  FMode := Mode;
  FSpace := Space;
  FOpportunity := Opportunity;
  FLeadingFloats := LeadingFloats;
  FBreakToken := BreakToken;
  FExclusionSpace := ExclusionSpace;
  FTrailingWhitespace := TWhitespaceState.kUnknown;
  FHyphenIndex := -1;
  FBaseDirection := Data.BaseDirection;
  FIsFirstFormattedLine := ((BreakToken = nil) or not BreakToken.IsPastFirstFormattedLine) and
    Block.CanContainFirstFormattedLine;
  FUseFirstLineStyle := FIsFirstFormattedLine and (Data.FirstLineData <> nil);
  FData := Data.DataFor(FUseFirstLineStyle);
  FText := FData.Text;
  { in quirks mode lines of cells do not end beside images }
  FStickyImagesQuirk := (Mode <> TLineBreakerMode.kContent) and Block.View.Document.InQuirksMode and
    (Block.Style.Display = TDisplay.kTableCell) and Block.Style.LogicalWidth.IsAuto;
  if FStickyImagesQuirk then
    for I := 0 to High(FData.Items) do
      if (FData.Items[I].ItemType = TInlineItemType.kAtomicInline) and FData.Items[I].IsImage then
        FText[FData.Items[I].StartOffset + 1] := #$A0;
  FIterator := TLazyLineBreakIterator.Create(FText);
  FShaper := THarfBuzzShaper.Create(FText);
  FSpacing := TShapeResultSpacing.Create(FText, Data.SVG <> nil);
  FDisallowAutoWrap := Block.IsInitialLetterBox or (Data.SVG <> nil);
  if Data.SVG <> nil then
  begin
    FNeedsSVGSegments := (Data.SVG.TextPathRanges <> nil) or (Data.SVG.TextLengthRanges <> nil) or
      (Length(Data.SVG.Characters) > 1) or (Data.SVG.Characters <> nil) and (Data.SVG.Characters[0].Index > 0);
    FSVGIterator.Init(Data.SVG);
  end;
  UpdateAvailableWidth;
  if (BreakToken = nil) or (BreakToken.Style = nil) then
    Exit;
  FCurrent := BreakToken.Start;
  FIterator.StartOffset := FCurrent.TextOffset;
  FIsForcedBreak := BreakToken.IsForcedBreak;
  SetCurrentStyle(BreakToken.Style);
end;

destructor TLineBreaker.Destroy;
begin
  FIterator.Free;
  inherited;
end;

function TLineBreaker.AvailableWidthToFit: TLayoutUnit;
begin
  Result := FAvailableWidth.AddEpsilon;
end;

function TLineBreaker.RemainingAvailableWidth: TLayoutUnit;
begin
  Result := AvailableWidthToFit - FPosition;
end;

function TLineBreaker.CanFitOnLine: Boolean;
begin
  Result := FPosition <= AvailableWidthToFit;
end;

function TLineBreaker.HasHyphen: Boolean;
begin
  Result := FHyphenIndex >= 0;
end;

procedure TLineBreaker.UpdateAvailableWidth;
begin
  if FOverrideAvailableWidth.IsZero then
    FAvailableWidth := FOpportunity.AvailableInlineSize - FEllipsisWidth
  else if FEllipsisWidth.IsZero then
    FAvailableWidth := FOverrideAvailableWidth
  else
    FAvailableWidth := MinUnit(FOpportunity.AvailableInlineSize - FEllipsisWidth, FOverrideAvailableWidth);
  FAvailableWidth := MinUnit(MaxUnit(FAvailableWidth, FClonedInitialSize), TLayoutUnit.NearlyMax);
end;

procedure TLineBreaker.SetLineOpportunity(const Value: TLineLayoutOpportunity);
begin
  FOpportunity := Value;
  UpdateAvailableWidth;
end;

procedure TLineBreaker.OverrideAvailableWidth(const Value: TLayoutUnit);
begin
  FOverrideAvailableWidth := Value;
  UpdateAvailableWidth;
end;

procedure TLineBreaker.SetBreakAt(const Value: TLineBreakPoint);
begin
  FBreakAt := Value;
  OverrideAvailableWidth(TLayoutUnit.NearlyMax);
end;

procedure TLineBreaker.SetLineClampEllipsisWidth(const Value: TLayoutUnit);
begin
  FEllipsisWidth := Value;
  UpdateAvailableWidth;
end;

procedure TLineBreaker.SetIntrinsicSizeOutputs(MaxSizeCache: PSizeCache; DependsOnBlockConstraints: PBoolean);
begin
  FMaxSizeCache := MaxSizeCache;
  FDependsOnBlockConstraints := DependsOnBlockConstraints;
end;

function TLineBreaker.IsFinished: Boolean;
begin
  Result := FCurrent.ItemIndex >= Length(FData.Items);
end;

{ with unicode-bidi: plaintext each paragraph has a direction of its own }
procedure TLineBreaker.ComputeBaseDirection;
var
  Start, Limit: LongInt;
begin
  if FBlock.Style.UnicodeBidi <> Kw.kPlaintext then
    Exit;
  if FPreviousLineHadForcedBreak then
    Start := FCurrent.TextOffset
  else
  begin
    Start := FCurrent.TextOffset;
    while (Start > 0) and (FText[Start] <> #10) do
      Dec(Start);
    if Start = 0 then
      Exit;
  end;
  Limit := Start;
  while (Limit < Length(FText)) and (FText[Limit + 1] <> #10) do
    Inc(Limit);
  BaseDirectionForString(Copy(FText, Start + 1, Limit - Start), FBaseDirection);
end;

procedure TLineBreaker.RecalcClonedBoxDecorations;
var
  Item: TInlineItem;
  Piece: TInlineItemResult;
begin
  FClonedCount := 0;
  FClonedInitialSize := LayoutUnit(0);
  FClonedEndSize := LayoutUnit(0);
  FHasCloned := False;
  for Item in FData.OpenTagItems(FCurrent.ItemIndex) do
    if Item.Style.BoxDecorationBreak = Kw.kClone then
    begin
      FHasCloned := True;
      FDisableScore := True;
      Inc(FClonedCount);
      Piece := TInlineItemResult.Create(Item, Item.Index, Item.StartOffset, Item.EndOffset);
      ComputeOpenTagResult(Item, FSpace, Piece);
      FClonedInitialSize := FClonedInitialSize + Piece.InlineSize;
      FClonedEndSize := FClonedEndSize + Piece.Margins.InlineEnd + Piece.Borders.InlineEnd + Piece.Padding.InlineEnd;
    end;
  FPosition := FPosition + FClonedInitialSize;
  UpdateAvailableWidth;
end;

procedure TLineBreaker.SetCurrentStyle(Style: TComputedStyle);
begin
  if Style <> FCurrentStyle then
    SetCurrentStyleForce(Style);
end;

procedure TLineBreaker.SetCurrentStyleForce(Style: TComputedStyle);
var
  BreakType: TLineBreakType;
begin
  FCurrentStyle := Style;
  FSpacing.SetSpacing(Style.Font.Description^);
  FAutoWrap := Style.ShouldWrapLine and not FDisallowAutoWrap;
  if not FAutoWrap then
    Exit;
  FIterator.Locale := Style.Font.Description.Locale;
  BreakType := kBreakNormal;
  FBreakAnywhereIfOverflow := False;
  case Style.LineBreak of
    Kw.kNormal: FIterator.Strictness := TLineBreakStrictness.Normal;
    Kw.kStrict: FIterator.Strictness := TLineBreakStrictness.Strict;
    Kw.kLoose: FIterator.Strictness := TLineBreakStrictness.Loose;
  else
    FIterator.Strictness := TLineBreakStrictness.Default;
  end;
  if Style.LineBreak = Kw.kAnywhere then
    BreakType := kBreakCharacter
  else
  begin
    case Style.WordBreak of
      Kw.kBreakAll: BreakType := kBreakAll;
      Kw.kKeepAll: BreakType := kKeepAll;
      Kw.kBreakWord: FBreakAnywhereIfOverflow := FEllipsisWidth.IsZero;
      Kw.kAutoPhrase:
        if not FDisablePhrase then
          BreakType := kPhrase;
    end;
    if not FBreakAnywhereIfOverflow and FEllipsisWidth.IsZero then
      FBreakAnywhereIfOverflow := (Style.OverflowWrap = Kw.kAnywhere) or
        ((Style.OverflowWrap = Kw.kBreakWord) and (FMode = TLineBreakerMode.kContent));
    if FBreakAnywhereIfOverflow then
      if FOverrideBreakAnywhere then
        BreakType := kBreakCharacter
      else if FMode = TLineBreakerMode.kMinContent then
      begin
        FOverrideBreakAnywhere := True;
        BreakType := kBreakCharacter;
      end;
  end;
  FIterator.BreakType := BreakType;
  FIterator.IsSoftHyphenEnabled := (Style.Hyphens <> Kw.kNone) and (BreakType <> kPhrase);
  if Style.ShouldBreakSpaces then
  begin
    FIterator.BreakSpace := kAfterEverySpace;
    FDisableScore := True;
  end
  else
    FIterator.BreakSpace := kAfterSpaceRun;
end;

{ that of the item at ResultIndex, or of what it is in }
function TLineBreaker.ComputeCurrentStyle(ResultIndex: LongInt; Line: TLineInfo): TComputedStyle;
var
  Item: TInlineItem;
begin
  Item := Line.Results[ResultIndex].Item;
  if Item.ItemType in [TInlineItemType.kText, TInlineItemType.kCloseTag] then
    Exit(Item.Style);
  while ResultIndex > 0 do
  begin
    Dec(ResultIndex);
    Item := Line.Results[ResultIndex].Item;
    if Item.ItemType in [TInlineItemType.kText, TInlineItemType.kOpenTag] then
      Exit(Item.Style);
    if Item.ItemType = TInlineItemType.kCloseTag then
      Exit(Item.LayoutObject.Parent.Style);
  end;
  if (FBreakToken <> nil) and (FBreakToken.Style <> nil) then
    Exit(FBreakToken.Style);
  Result := Line.LineStyle;
end;

{ --- items --- }

function TLineBreaker.AddItem(Item: TInlineItem; EndOffset: LongInt; Line: TLineInfo): TInlineItemResult;
begin
  Result := TInlineItemResult.Create(Item, FCurrent.ItemIndex, FCurrent.TextOffset, EndOffset);
  Result.BreakAnywhereIfOverflow := FBreakAnywhereIfOverflow;
  Result.ShouldCreateLineBox := LastCreatesLineBox(Line);
  Result.HasUnpositionedFloats := LastHasUnpositionedFloats(Line);
  Insert(Result, Line.Results, Length(Line.Results));
end;

function TLineBreaker.AddItem(Item: TInlineItem; Line: TLineInfo): TInlineItemResult;
begin
  Result := AddItem(Item, Item.EndOffset, Line);
end;

procedure TLineBreaker.AddEmptyItem(Item: TInlineItem; Line: TLineInfo);
var
  Piece, Last: TInlineItemResult;
begin
  Piece := AddItem(Item, FCurrent.TextOffset, Line);
  if Length(Line.Results) >= 2 then
  begin
    Last := Line.Results[High(Line.Results) - 1];
    if Last.CanBreakAfter then
    begin
      Last.CanBreakAfter := False;
      Piece.CanBreakAfter := True;
    end;
  end;
end;

procedure TLineBreaker.MoveToNextOf(Item: TInlineItem);
begin
  FCurrent.TextOffset := Item.EndOffset;
  Inc(FCurrent.ItemIndex);
end;

procedure TLineBreaker.MoveToNextOf(Piece: TInlineItemResult);
begin
  FCurrent := Piece.End_;
  if FCurrent.TextOffset = Piece.Item.EndOffset then
    Inc(FCurrent.ItemIndex);
end;

{ --- hyphens --- }

function TLineBreaker.AddHyphen(Line: TLineInfo; Index: LongInt): TLayoutUnit;
var
  Piece: TInlineItemResult;
begin
  FHyphenIndex := Index;
  Piece := Line.Results[Index];
  if Piece.Hyphen = nil then
  begin
    Piece.ShapeHyphen;
    FHasAnyHyphens := True;
  end;
  Result := Piece.HyphenInlineSize;
  Piece.InlineSize := Piece.InlineSize + Result;
end;

function TLineBreaker.RemoveHyphen(Line: TLineInfo): TLayoutUnit;
var
  Piece: TInlineItemResult;
begin
  Piece := Line.Results[FHyphenIndex];
  Result := Piece.HyphenInlineSize;
  Piece.InlineSize := Piece.InlineSize - Result;
  FHyphenIndex := -1;
end;

procedure TLineBreaker.RestoreLastHyphen(Line: TLineInfo);
var
  I: SizeInt;
begin
  for I := High(Line.Results) downto 0 do
  begin
    if Line.Results[I].Hyphen <> nil then
    begin
      AddHyphen(Line, I);
      Exit;
    end;
    if Line.Results[I].Item.ItemType in [TInlineItemType.kText, TInlineItemType.kAtomicInline] then
      Exit;
  end;
end;

{ --- a line --- }

procedure TLineBreaker.PrepareNextLine(Line: TLineInfo);
var
  IsFirst: Boolean;
  Indent: TLength;
  Maximum: TLayoutUnit;
begin
  Line.Reset;
  if not FCurrent.IsZero then
  begin
    FPreviousLineHadForcedBreak := FIsForcedBreak;
    FIsForcedBreak := False;
    if (FBreakToken = nil) or (FCurrent <> FBreakToken.Start) then
    begin
      FIsFirstFormattedLine := False;
      FUseFirstLineStyle := False;
    end;
  end;
  Line.Start := FCurrent;
  Line.IsFirstFormattedLine := FIsFirstFormattedLine;
  Line.IsStartOfParagraph := FCurrent.IsZero or FPreviousLineHadForcedBreak;
  Line.SetLineStyle(FBlock, FData, FUseFirstLineStyle);

  Indent := Line.LineStyle.TextIndentLength;
  if not Indent.IsZero then
  begin
    IsFirst := FIsFirstFormattedLine or
      (FPreviousLineHadForcedBreak and Line.LineStyle.HasTextIndentWord(Kw.kEachLine));
    if IsFirst <> Line.LineStyle.HasTextIndentWord(Kw.kHanging) then
    begin
      Maximum := LayoutUnit(0);
      if Indent.HasPercent and (FMode = TLineBreakerMode.kContent) then
        Maximum := FSpace.AvailableSize.InlineSize;
      Line.TextIndent := MinimumValueForLength(Indent, Maximum);
    end;
  end;

  FOverrideBreakAnywhere := False;
  FDisablePhrase := False;
  FDisableScore := False;
  FDisableBisect := False;
  if FCurrentStyle = nil then
    SetCurrentStyle(Line.LineStyle);
  ComputeBaseDirection;
  Line.BaseDirection := FBaseDirection;
  FHyphenIndex := -1;
  FHasAnyHyphens := False;
  FAppliedTextIndent := Line.TextIndent;
  FPosition := FAppliedTextIndent;
  FHasCloned := False;
  if ((FBreakToken <> nil) and FBreakToken.HasClonedBoxDecorations) or (FClonedCount > 0) then
    RecalcClonedBoxDecorations;
end;

procedure TLineBreaker.NextLine(Line: TLineInfo);
var
  CreatesLine: Boolean;
  Available: TLayoutUnit;
begin
  PrepareNextLine(Line);
  BreakLine(Line);
  if HasHyphen then
    Line.Results[FHyphenIndex].IsHyphenated := True;
  RemoveTrailingCollapsibleSpace(Line);
  SplitTrailingBidiPreservedSpace(Line);

  { there are items that do not make a line, such as open tags }
  CreatesLine := LastCreatesLineBox(Line) or (FForceNonEmptyIfLastLine and Line.IsLastLine) or
    (FMode <> TLineBreakerMode.kContent);
  if not FEllipsisWidth.IsZero and (not CreatesLine or Line.IsBlockInInline) then
    FEllipsisWidth := LayoutUnit(0);
  if not FEllipsisWidth.IsZero and not CanFitOnLine then
  begin
    Rewind(0, Line);
    Line.IsLastLine := False;
    FDisableBisect := False;
  end;
  if not CreatesLine then
    if FBlock.HasLineIfEmpty then
      Line.HasLineEvenIfEmpty := True
    else
      Line.IsEmptyLine := True;
  Line.EndItemIndex := FCurrent.ItemIndex;
  Line.HasTrailingSpaces := FTrailingWhitespace = TWhitespaceState.kPreserved;
  if not FOverrideAvailableWidth.IsZero then
  begin
    FOverrideAvailableWidth := LayoutUnit(0);
    UpdateAvailableWidth;
  end;

  Available := FAvailableWidth;
  Line.SetWidth(Available + FEllipsisWidth, FPosition + FClonedEndSize + FEllipsisWidth);
  Line.BfcOffset := TBfcOffset.Create(FOpportunity.LineLeftOffset, FOpportunity.BfcBlockOffset);
  if FMode = TLineBreakerMode.kContent then
  begin
    Line.UpdateTextAlign;
    Line.BreakToken := CreateBreakToken(Line);
  end;
end;

function TLineBreaker.CreateBreakToken(Line: TLineInfo): TInlineBreakToken;
begin
  if IsFinished or Line.HasUnsuccessfulBlockInInline then
    Exit(nil);
  Result := TInlineBreakToken.Create;
  Result.Start := FCurrent;
  Result.Style := FCurrentStyle;
  Result.IsForcedBreak := FIsForcedBreak;
  Result.UseFirstLineStyle := Line.UseFirstLineStyle;
  Result.HasClonedBoxDecorations := FClonedCount > 0;
  Result.IsPastFirstFormattedLine := not FIsFirstFormattedLine or not Line.IsEmptyLine;
end;

procedure TLineBreaker.BreakLine(Line: TLineInfo);
var
  Item: TInlineItem;
begin
  if FMode = TLineBreakerMode.kMinContent then
    FState := TState.kOverflow
  else
    FState := TState.kContinue;
  FTrailingWhitespace := TWhitespaceState.kLeading;
  while FState <> TState.kDone do
  begin
    if IsFinished then
    begin
      if HandleOverflowIfNeeded(Line) and not IsFinished then
        Continue;
      if HasHyphen then
        FPosition := FPosition - RemoveHyphen(Line);
      Line.IsLastLine := True;
      Exit;
    end;
    if not FBreakAt.IsNone and (FCurrent >= FBreakAt.Offset) then
      Exit;
    if (FState = TState.kOverflow) and CanBreakAfterLast(Line) then
      FState := TState.kTrailing;

    Item := FData.Items[FCurrent.ItemIndex];
    { these may come after the end of the text }
    case Item.ItemType of
      TInlineItemType.kText:
        begin
          if Item.Length > 0 then
            HandleText(Item, Item.ShapeResult, Line)
          else
            HandleEmptyText(Item, Line);
          Continue;
        end;
      TInlineItemType.kOpenTag:
        begin
          HandleOpenTag(Item, Line);
          Continue;
        end;
      TInlineItemType.kCloseTag:
        begin
          HandleCloseTag(Item, Line);
          Continue;
        end;
      TInlineItemType.kControl:
        begin
          HandleControlItem(Item, Line);
          Continue;
        end;
      TInlineItemType.kFloating:
        begin
          HandleFloat(Item, Line);
          Continue;
        end;
      TInlineItemType.kBidiControl:
        begin
          HandleBidiControlItem(Item, Line);
          Continue;
        end;
      TInlineItemType.kBlockInInline:
        begin
          HandleBlockInInline(Item, Line);
          Continue;
        end;
    end;
    if FState = TState.kTrailing then
      Exit;
    case Item.ItemType of
      TInlineItemType.kAtomicInline, TInlineItemType.kInitialLetterBox: HandleAtomicInline(Item, Line);
      TInlineItemType.kOutOfFlowPositioned: HandleOutOfFlow(Item, Line);
      TInlineItemType.kListMarker:
        begin
          AddItem(Item, Line);
          FForceNonEmptyIfLastLine := True;
          MoveToNextOf(Item);
        end;
    end;
  end;
end;

{ --- where a line may end --- }

function TLineBreaker.CanBreakAfterAtomicInline(Item: TInlineItem): Boolean;
begin
  if not FAutoWrap then
    Exit(False);
  if Item.EndOffset = Length(FText) then
    Exit(True);
  Result := not (Item.IsImage and FStickyImagesQuirk);
end;

{ nil if something else follows }
function TLineBreaker.AtomicInlineItemAfter(Item: TInlineItem): TInlineItem;
var
  I: LongInt;
begin
  Result := nil;
  if (Item.EndOffset = Length(FText)) or ((FText[Item.EndOffset + 1] <> #$FFFC) and
    not (FStickyImagesQuirk and (FText[Item.EndOffset + 1] = #$A0))) then
    Exit;
  for I := Item.Index + 1 to High(FData.Items) do
  begin
    if FData.Items[I].ItemType = TInlineItemType.kAtomicInline then
      Exit(FData.Items[I]);
    if FData.Items[I].EndOffset > Item.EndOffset then
      Exit;
  end;
end;

function TLineBreaker.IgnorableBidiControlLength(Item: TInlineItem): LongInt;
begin
  { these exist only beside ruby }
  Result := 0;
end;

function TLineBreaker.CanBreakAfter(Item: TInlineItem): Boolean;
var
  Next: TInlineItem;
begin
  Result := FIterator.IsBreakable(Item.EndOffset);
  if Item.ItemType <> TInlineItemType.kText then
    Exit;
  Next := AtomicInlineItemAfter(Item);
  if (Next <> nil) and (FText[Next.StartOffset + 1] <> #$A0) then
    Result := True;
end;

procedure TLineBreaker.ComputeCanBreakAfter(Piece: TInlineItemResult);
begin
  Piece.CanBreakAfter := FAutoWrap and FIterator.IsBreakable(Piece.EndOffset);
end;

function TLineBreaker.CanBreakInside(Line: TLineInfo): Boolean;
var
  I, J: SizeInt;
begin
  for I := 0 to High(Line.Results) - 1 do
    if Line.Results[I].CanBreakAfter then
    begin
      for J := I + 1 to High(Line.Results) do
        if not Line.Results[J].Item.IsFloatingOrOutOfFlow then
          Exit(True);
      Break;
    end;
  for I := 0 to High(Line.Results) do
    if (Line.Results[I].Item.ItemType = TInlineItemType.kText) and Line.Results[I].MayBreakInside and
      CanBreakInside(Line.Results[I]) then
      Exit(True);
  Result := False;
end;

function TLineBreaker.CanBreakInside(Piece: TInlineItemResult): Boolean;
begin
  SetCurrentStyle(Piece.Item.Style);
  if not FAutoWrap then
    Exit(False);
  if Piece.StartOffset < FIterator.StartOffset then
    FIterator.StartOffset := Piece.StartOffset;
  Result := FIterator.NextBreakOpportunity(Piece.StartOffset + 1) < Piece.EndOffset;
end;

{ --- text --- }

function TLineBreaker.ShapeText(Item: TInlineItem; Start, End_: LongInt; const Options: TShapeOptions): TShapeResult;
begin
  Result := FShaper.Shape(Item.Font, Item.Direction, Start, End_, SegmentsWithin(FData.Segments, Start, End_),
    Options);
  if FSpacing.HasSpacing then
    Result.ApplySpacing(FSpacing);
end;

procedure TLineBreaker.HandleEmptyText(Item: TInlineItem; Line: TLineInfo);
begin
  AddEmptyItem(Item, Line);
  MoveToNextOf(Item);
end;

{ in an svg a new piece begins with the next character if something is said of that }
function TLineBreaker.ShouldCreateNewSVGSegment: Boolean;

  function IsWithin(const Range: TSVGTextContentRange): Boolean;
  begin
    Result := (Range.First <= FSVGOffset) and (FSVGOffset <= Range.Last);
  end;

var
  Range: TSVGTextContentRange;
begin
  for Range in FNodeData.SVG.TextPathRanges do
    if IsWithin(Range) then
      Exit(True);
  for Range in FNodeData.SVG.TextLengthRanges do
    if IsWithin(Range) and not AdjustsGlyphs(TLayoutObject(Range.LayoutObject)) then
      Exit(True);
  Result := FSVGIterator.AdvanceTo(FSVGOffset).Has <> [];
end;

procedure TLineBreaker.SplitTextIntoSegments(Item: TInlineItem; Line: TLineInfo);
var
  Shape: TShapeResult;
  Indexes: TArray<LongInt>;

  procedure Collect(CharacterIndex: LongInt; Glyph: TGlyph; const Offset: TGlyphOffset; TotalAdvance: Single;
    IsHorizontal: Boolean; Rotation: TCanvasRotationInVertical; FontData: TSimpleFontData);
  begin
    if Shape.Direction = TTextDirection.kRtl then
      Insert(CharacterIndex, Indexes, 0)
    else
      Insert(CharacterIndex, Indexes, Length(Indexes));
  end;

  { it is narrower than nothing if letter-spacing says so }
  procedure Add(AView: TShapeResultView; EndOffset: LongInt);
  var
    Piece: TInlineItemResult;
  begin
    Piece := AddItem(Item, EndOffset, Line);
    Piece.ShouldCreateLineBox := True;
    Piece.ShapeResult := AView;
    Piece.InlineSize := AView.SnappedWidth;
    FCurrent.TextOffset := EndOffset;
    FPosition := FPosition + Piece.InlineSize;
  end;

var
  I, Start, Finish: LongInt;
  ShouldSplit: Boolean;
begin
  Shape := Item.ShapeResult;
  if FNeedsSVGSegments then
    Shape.ForEachGlyph(0, Collect);
  if Indexes = nil then
    Add(TShapeResultView.Create(Shape), Item.EndOffset);
  Start := FCurrent.TextOffset;
  for I := 0 to High(Indexes) do
  begin
    if I < High(Indexes) then
      Finish := Indexes[I + 1]
    else
      Finish := Shape.EndIndex;
    ShouldSplit := I = High(Indexes);
    while Start < Finish do
    begin
      Inc(FSVGOffset);
      ShouldSplit := ShouldSplit or ShouldCreateNewSVGSegment;
      if (Ord(FText[Start + 1]) and $FC00 = $D800) and (Start + 1 < Length(FText)) and
        (Ord(FText[Start + 2]) and $FC00 = $DC00) then
        Inc(Start);
      Inc(Start);
    end;
    if ShouldSplit then
      Add(TShapeResultView.Create(Shape, FCurrent.TextOffset, Finish), Finish);
  end;
  FTrailingWhitespace := TWhitespaceState.kUnknown;
  MoveToNextOf(Item);
end;

procedure TLineBreaker.HandleText(Item: TInlineItem; Shape: TShapeResult; Line: TLineInfo);
var
  Piece: TInlineItemResult;
  Available: TLayoutUnit;
  Outcome: TBreakResult;
  Index: LongInt;
begin
  if FState = TState.kTrailing then
  begin
    HandleTrailingSpaces(Item, Shape, Line);
    Exit;
  end;
  { a space at the beginning of a line does not count }
  if (FTrailingWhitespace = TWhitespaceState.kLeading) and Item.Style.ShouldCollapseWhiteSpaces and
    (FText[FCurrent.TextOffset + 1] = ' ') then
  begin
    Inc(FCurrent.TextOffset);
    if FCurrent.TextOffset = Item.EndOffset then
    begin
      HandleEmptyText(Item, Line);
      Exit;
    end;
  end;
  if (FState = TState.kContinue) and not CanFitOnLine then
  begin
    if FAutoWrap and IsBreakableSpace(FText[FCurrent.TextOffset + 1]) then
    begin
      HandleTrailingSpaces(Item, Shape, Line);
      if FState <> TState.kDone then
      begin
        FState := TState.kContinue;
        Exit;
      end;
    end;
    HandleOverflow(Line);
    Exit;
  end;
  if HasHyphen then
    FPosition := FPosition - RemoveHyphen(Line);

  if FNodeData.SVG <> nil then
  begin
    SplitTextIntoSegments(Item, Line);
    Exit;
  end;
  Piece := AddItem(Item, Line);
  Piece.ShouldCreateLineBox := True;
  Index := High(Line.Results);
  if not FAutoWrap then
  begin
    if Piece.StartOffset = Item.StartOffset then
      Piece.ShapeResult := TShapeResultView.Create(Shape)
    else
      Piece.ShapeResult := TShapeResultView.Create(Shape, Piece.StartOffset, Piece.EndOffset);
    Piece.InlineSize := Piece.ShapeResult.SnappedWidth.ClampNegativeToZero;
    FTrailingWhitespace := TWhitespaceState.kUnknown;
    FPosition := FPosition + Piece.InlineSize;
    MoveToNextOf(Item);
    Exit;
  end;

  if (FMode = TLineBreakerMode.kMinContent) and HandleTextForFastMinContent(Piece, Item, Shape, Line) then
    Exit;
  Available := RemainingAvailableWidth;
  Outcome := BreakText(Index, Item, Shape, Available, Available, Line);
  FPosition := FPosition + Piece.InlineSize;
  MoveToNextOf(Piece);
  if Outcome <> TBreakResult.kOverflow then
  begin
    if Piece.EndOffset < Item.EndOffset then
      HandleTrailingSpaces(Item, Shape, Line)
    else if Outcome = TBreakResult.kBreakAt then
      FState := TState.kTrailing;
    Exit;
  end;
  if Piece.ShapeResult = nil then
  begin
    HandleOverflow(Line);
    Exit;
  end;
  if Piece.HasOnlyPreWrapTrailingSpaces then
  begin
    FState := TState.kTrailing;
    if Item.Style.ShouldPreserveWhiteSpaces and IsBreakableSpace(FText[Piece.EndOffset]) then
      Rewind(Index, Line);
    Exit;
  end;
  if FState = TState.kOverflow then
  begin
    if Piece.CanBreakAfter then
      FState := TState.kTrailing;
    Exit;
  end;
  if not IsAllBreakableSpaces(FText, Piece.StartOffset, Piece.EndOffset) then
    HandleOverflow(Line);
end;

function TLineBreaker.BreakText(Index: LongInt; Item: TInlineItem; Shape: TShapeResult; AvailableWidth,
  AvailableWidthWithHyphens: TLayoutUnit; Line: TLineInfo): TBreakResult;
var
  Breaker: TItemShapingLineBreaker;
  Piece: TInlineItemResult;
  View: TShapeResultView;
  Outcome: TShapeLineResult;
  Width, HyphenSize, ForHyphen: TLayoutUnit;
begin
  Piece := Line.Results[Index];
  Breaker := TItemShapingLineBreaker.Create(Shape, FIterator, nil, Item.Style.Font);
  try
    Breaker.FOwner := Self;
    Breaker.FItem := Item;
    Breaker.TextSpacingTrim := Item.Style.Font.Description.TextSpacingTrim;
    Breaker.LineStart := Line.StartOffset;
    Breaker.IsAfterForcedBreak := FPreviousLineHadForcedBreak;
    Breaker.DontReshapeEndIfAtSpace := not NeedsAccurateEndPosition(Line, Item);
    if not FBreakAt.IsNone then
    begin
      if BreakTextAt(Index, Breaker, Line) then
        Exit(TBreakResult.kBreakAt);
      Exit(TBreakResult.kSuccess);
    end;
    { then it is tried again with other places to end it }
    Breaker.NoResultIfOverflow := FBreakAnywhereIfOverflow and not FOverrideBreakAnywhere;
    while True do
    begin
      View := Breaker.ShapeLine(Piece.StartOffset, AvailableWidth.ClampNegativeToZero, Outcome);
      if View = nil then
      begin
        Piece.InlineSize := AvailableWidthWithHyphens + LayoutUnit(1);
        Piece.EndOffset := Item.EndOffset;
        Exit(TBreakResult.kOverflow);
      end;
      Width := View.SnappedWidth.ClampNegativeToZero;
      Piece.InlineSize := Width;
      if Outcome.IsHyphenated then
      begin
        HyphenSize := AddHyphen(Line, Index);
        if not Outcome.IsOverflow and (Width <= AvailableWidth) then
        begin
          ForHyphen := AvailableWidthWithHyphens - Width;
          if (ForHyphen >= 0) and (HyphenSize > ForHyphen) then
          begin
            AvailableWidth := AvailableWidth - HyphenSize;
            RemoveHyphen(Line);
            Continue;
          end;
        end;
        Width := Piece.InlineSize;
      end;
      Piece.EndOffset := Outcome.BreakOffset;
      Piece.HasOnlyPreWrapTrailingSpaces := Outcome.HasTrailingSpaces;
      Piece.HasOnlyBidiTrailingSpaces := Outcome.HasTrailingSpaces;
      Piece.ShapeResult := View;
      Break;
    end;
  finally
    Breaker.Free;
  end;
  if Piece.EndOffset < Item.EndOffset then
  begin
    Piece.CanBreakAfter := True;
    if FIterator.BreakType = kBreakCharacter then
      FTrailingWhitespace := TWhitespaceState.kUnknown
    else
      FTrailingWhitespace := TWhitespaceState.kNone;
  end
  else
  begin
    Piece.CanBreakAfter := CanBreakAfter(Item);
    FTrailingWhitespace := TWhitespaceState.kUnknown;
  end;
  Piece.MayBreakInside := not Outcome.IsOverflow;
  if Width <= AvailableWidthWithHyphens then
    Result := TBreakResult.kSuccess
  else
    Result := TBreakResult.kOverflow;
end;

{ True if the line ends in this text }
function TLineBreaker.BreakTextAt(Index: LongInt; Breaker: TShapingLineBreaker; Line: TLineInfo): Boolean;
var
  Piece: TInlineItemResult;
begin
  Piece := Line.Results[Index];
  Result := FCurrent.ItemIndex >= FBreakAt.End_.ItemIndex;
  if Result then
    Piece.EndOffset := FBreakAt.End_.TextOffset;
  if Piece.Length > 0 then
  begin
    Piece.ShapeResult := Breaker.ShapeLineAt(Piece.StartOffset, Piece.EndOffset);
    Piece.InlineSize := Piece.ShapeResult.SnappedWidth.ClampNegativeToZero;
    if FBreakAt.IsHyphenated then
      AddHyphen(Line, Index);
  end;
  Piece.CanBreakAfter := True;
  FTrailingWhitespace := TWhitespaceState.kNone;
end;

function TLineBreaker.BreakTextAtPreviousOpportunity(Piece: TInlineItemResult): Boolean;
var
  Opportunity: LongInt;
begin
  Opportunity := FIterator.PreviousBreakOpportunity(Piece.EndOffset - 1, Piece.StartOffset);
  if Opportunity <= Piece.StartOffset then
    Exit(False);
  Piece.EndOffset := Opportunity;
  Piece.ShapeResult := TShapeResultView.Create(Piece.Item.ShapeResult, Piece.StartOffset, Piece.EndOffset);
  Piece.InlineSize := Piece.ShapeResult.SnappedWidth.ClampNegativeToZero;
  Piece.CanBreakAfter := True;
  if FTrailingSpaceItem = Piece then
    FTrailingSpaceItem := nil;
  Result := True;
end;

{ the widest word, without making a line of each of them. False if that is not possible }
function TLineBreaker.HandleTextForFastMinContent(Piece: TInlineItemResult; Item: TInlineItem; Shape: TShapeResult;
  Line: TLineInfo): Boolean;
var
  Start, End_, NextBreak, RunEnd, SavedStart: LongInt;
  CanBreak, BreaksSpaces: Boolean;
  Widest, Width: TLayoutUnit;
begin
  Start := Piece.StartOffset;
  End_ := Item.EndOffset;
  if not Line.TextIndent.IsZero then
  begin
    if Line.TextIndent < 0 then
      Exit(False);
    End_ := Start + 1;
  end
  else if FPosition < 0 then
    Exit(False)
  else if not FPosition.IsZero then
    { something is before it in this line }
    End_ := Start + 1;

  Shape.EnsurePositionData;
  SavedStart := FIterator.StartOffset;
  BreaksSpaces := Item.Style.ShouldBreakSpaces;
  NextBreak := 0;
  RunEnd := 0;
  CanBreak := False;
  Widest := LayoutUnit(0);
  while Start < End_ do
  begin
    FIterator.StartOffset := Start;
    NextBreak := Item.EndOffset + 1;
    if NextBreak > Length(FText) then
      NextBreak := Length(FText);
    NextBreak := FIterator.NextBreakOpportunity(Start + 1, NextBreak);
    if NextBreak > Item.EndOffset then
    begin
      if (Start = Piece.StartOffset) or (FText[NextBreak] = #10) then
      begin
        NextBreak := Item.EndOffset;
        CanBreak := False;
      end
      else
      begin
        { the last word goes on in the next item }
        NextBreak := Start;
        Break;
      end;
    end
    else
      CanBreak := True;
    RunEnd := NextBreak;
    if not BreaksSpaces then
      while (RunEnd > Start) and IsBreakableSpace(FText[RunEnd]) do
        Dec(RunEnd);
    if RunEnd > Start then
    begin
      Width := Shape.CachedWidth(Start, RunEnd);
      if CanBreak and (FText[RunEnd] = #$AD) then
      begin
        if Piece.Hyphen = nil then
          Piece.ShapeHyphen;
        Width := Width + Piece.HyphenInlineSize;
      end;
      Widest := MaxUnit(Widest, Width);
    end;
    Start := NextBreak;
  end;
  FIterator.StartOffset := SavedStart;

  if RunEnd = NextBreak then
    FTrailingWhitespace := TWhitespaceState.kNone
  else if Item.Style.ShouldCollapseWhiteSpaces then
    FTrailingWhitespace := TWhitespaceState.kCollapsed
  else
    FTrailingWhitespace := TWhitespaceState.kPreserved;
  if Item.Style.ShouldCollapseWhiteSpaces then
    Piece.EndOffset := RunEnd
  else
    Piece.EndOffset := NextBreak;
  Piece.InlineSize := Widest;
  FPosition := FPosition + Widest;
  Piece.CanBreakAfter := CanBreak;
  if CanBreak then
    FState := TState.kTrailing
  else
    FState := TState.kOverflow;
  if NextBreak >= Item.EndOffset then
    MoveToNextOf(Item)
  else
    FCurrent.TextOffset := NextBreak;
  Result := True;
end;

{ --- spaces at the end --- }

function TLineBreaker.NeedsAccurateEndPosition(Line: TLineInfo; Item: TInlineItem): Boolean;
begin
  Result := Line.NeedsAccurateEndPosition or Item.Style.HasBoxDecorationBackground or
    (Item.Style.TextDecorations <> nil);
end;

function TLineBreaker.TruncateLineEndResult(Line: TLineInfo; Piece: TInlineItemResult; EndOffset: LongInt):
  TShapeResultView;
var
  Safe: LongInt;
  End_: TShapeResult;
begin
  if NeedsAccurateEndPosition(Line, Piece.Item) then
  begin
    Safe := Piece.ShapeResult.PreviousSafeToBreakOffset(EndOffset);
    if (Safe <> EndOffset) and (Safe > Piece.StartOffset) then
    begin
      End_ := ShapeText(Piece.Item, Safe, EndOffset, TShapeOptions.None);
      Exit(TShapeResultView.Create([TShapeResultSegment.Create(Piece.ShapeResult, Piece.StartOffset, Safe),
        TShapeResultSegment.Create(End_, 0, EndOffset)]));
    end;
  end;
  Result := TShapeResultView.Create(Piece.ShapeResult, Piece.StartOffset, EndOffset);
end;

procedure TLineBreaker.HandleTrailingSpaces(Item: TInlineItem; Shape: TShapeResult; Line: TLineInfo);
var
  Piece: TInlineItemResult;
  End_: LongInt;
begin
  if not FAutoWrap then
  begin
    FState := TState.kDone;
    Exit;
  end;
  if Item.Style.ShouldCollapseWhiteSpaces and not IsOtherSpaceSeparator(Ord(FText[FCurrent.TextOffset + 1])) then
  begin
    if FText[FCurrent.TextOffset + 1] <> ' ' then
    begin
      if (FCurrent.TextOffset > 0) and IsBreakableSpace(FText[FCurrent.TextOffset]) then
        FTrailingWhitespace := TWhitespaceState.kCollapsible;
      FState := TState.kDone;
      Exit;
    end;
    Inc(FCurrent.TextOffset);
    if FTrailingWhitespace <> TWhitespaceState.kPreserved then
      FTrailingWhitespace := TWhitespaceState.kCollapsed;
    { there may be another space in the next item }
    Line.Results[High(Line.Results)].CanBreakAfter := True;
  end
  else if not Item.Style.ShouldBreakSpaces then
  begin
    End_ := FCurrent.TextOffset;
    while (End_ < Item.EndOffset) and IsBreakableSpaceOrOtherSeparator(FText[End_ + 1]) do
      Inc(End_);
    if End_ = FCurrent.TextOffset then
    begin
      if IsBreakableSpaceOrOtherSeparator(FText[End_]) then
        FTrailingWhitespace := TWhitespaceState.kPreserved;
      FState := TState.kDone;
      Exit;
    end;
    Piece := AddItem(Item, End_, Line);
    Piece.ShouldCreateLineBox := True;
    Piece.HasOnlyPreWrapTrailingSpaces := True;
    Piece.HasOnlyBidiTrailingSpaces := True;
    Piece.ShapeResult := TShapeResultView.Create(Shape);
    if (Piece.StartOffset <> Item.StartOffset) or (Piece.EndOffset <> Item.EndOffset) then
      Piece.ShapeResult := TruncateLineEndResult(Line, Piece, Piece.EndOffset);
    Piece.InlineSize := Piece.ShapeResult.SnappedWidth;
    if (FMode = TLineBreakerMode.kMinContent) or not FEllipsisWidth.IsZero then
      Piece.InlineSize := LayoutUnit(0);
    FPosition := FPosition + Piece.InlineSize;
    Piece.CanBreakAfter := (End_ < Length(FText)) and not IsBreakableSpaceOrOtherSeparator(FText[End_ + 1]);
    FCurrent.TextOffset := End_;
    FTrailingWhitespace := TWhitespaceState.kPreserved;
  end;

  if FCurrent.TextOffset < Item.EndOffset then
  begin
    FState := TState.kDone;
    Exit;
  end;
  if (Line.Results = nil) or (Line.Results[High(Line.Results)].Item <> Item) then
    AddEmptyItem(Item, Line);
  Inc(FCurrent.ItemIndex);
  FState := TState.kTrailing;
end;

{ they belong to the next line }
procedure TLineBreaker.RewindTrailingOpenTags(Line: TLineInfo);
var
  Last: SizeInt;
  Target: TInlineItemTextIndex;
begin
  Last := High(Line.Results);
  while (Last >= 0) and (Line.Results[Last].Item.ItemType = TInlineItemType.kOpenTag) do
    Dec(Last);
  if (Last < 0) or (Last = High(Line.Results)) then
    Exit;
  Target := Line.Results[Last + 1].Start;
  Rewind(Last + 1, Line);
  FCurrent := Target;
end;

procedure TLineBreaker.RemoveTrailingCollapsibleSpace(Line: TLineInfo);
var
  Piece: TInlineItemResult;
  WasSaturated: Boolean;
begin
  if not FIsForcedBreak then
    RewindTrailingOpenTags(Line);
  ComputeTrailingCollapsibleSpace(Line);
  if FTrailingSpaceItem = nil then
    Exit;
  Piece := FTrailingSpaceItem;
  WasSaturated := FPosition = TLayoutUnit.Max;
  FPosition := FPosition - Piece.InlineSize;
  if FTrailingSpaceShape <> nil then
  begin
    Dec(Piece.EndOffset);
    Piece.ShapeResult := FTrailingSpaceShape;
    Piece.InlineSize := Piece.ShapeResult.SnappedWidth;
    FPosition := FPosition + Piece.InlineSize;
  end
  else
  begin
    Piece.EndOffset := Piece.StartOffset;
    Piece.ShapeResult := nil;
    Piece.InlineSize := LayoutUnit(0);
  end;
  if WasSaturated then
    FPosition := Line.ComputeWidth;
  FTrailingSpaceItem := nil;
  FTrailingWhitespace := TWhitespaceState.kCollapsed;
end;

function TLineBreaker.TrailingCollapsibleSpaceWidth(Line: TLineInfo): TLayoutUnit;
begin
  ComputeTrailingCollapsibleSpace(Line);
  if FTrailingSpaceItem = nil then
    Exit(LayoutUnit(0));
  Result := FTrailingSpaceItem.InlineSize;
  if FTrailingSpaceShape <> nil then
    Result := Result - FTrailingSpaceShape.SnappedWidth;
end;

procedure TLineBreaker.ComputeTrailingCollapsibleSpace(Line: TLineInfo);
var
  I: SizeInt;
  Piece: TInlineItemResult;
  Item: TInlineItem;
begin
  if not (FTrailingWhitespace in [TWhitespaceState.kUnknown, TWhitespaceState.kCollapsible]) then
  begin
    FTrailingSpaceItem := nil;
    Exit;
  end;
  FTrailingWhitespace := TWhitespaceState.kNone;
  for I := High(Line.Results) downto 0 do
  begin
    Piece := Line.Results[I];
    Item := Piece.Item;
    if (Item.EndCollapseType = TCollapseType.kOpaqueToCollapsing) or
      ((Item.ItemType = TInlineItemType.kText) and (Piece.Length = 0)) or Item.IsForcedLineBreak then
      Continue;
    if Item.ItemType = TInlineItemType.kControl then
      FTrailingWhitespace := TWhitespaceState.kPreserved
    else if Item.ItemType = TInlineItemType.kText then
    begin
      if IsOtherSpaceSeparator(Ord(FText[Piece.EndOffset])) then
        FTrailingWhitespace := TWhitespaceState.kPreserved
      else if IsBreakableSpace(FText[Piece.EndOffset]) then
        if Item.Style.ShouldPreserveWhiteSpaces then
          FTrailingWhitespace := TWhitespaceState.kPreserved
        else if Piece.ShapeResult <> nil then
        begin
          if FTrailingSpaceItem <> Piece then
          begin
            FTrailingSpaceItem := Piece;
            FTrailingSpaceShape := nil;
            if Piece.EndOffset - 1 > Piece.StartOffset then
              FTrailingSpaceShape := TruncateLineEndResult(Line, Piece, Piece.EndOffset - 1);
          end;
          FTrailingWhitespace := TWhitespaceState.kCollapsible;
          Exit;
        end;
    end;
    Break;
  end;
  FTrailingSpaceItem := nil;
end;

{ spaces at the end that are not removed run in the direction of the block, so they become an item of their own }
procedure TLineBreaker.SplitTrailingBidiPreservedSpace(Line: TLineInfo);
var
  I: SizeInt;
  End_: LongInt;
  Piece, Spaces: TInlineItemResult;
  Item: TInlineItem;
  Source: TShapeResultView;
  Width: TLayoutUnit;
begin
  if (FTrailingWhitespace in [TWhitespaceState.kLeading, TWhitespaceState.kNone]) or not FNodeData.IsBidiEnabled or
    (FMode = TLineBreakerMode.kMinContent) then
    Exit;
  for I := High(Line.Results) downto 0 do
  begin
    Piece := Line.Results[I];
    Item := Piece.Item;
    if Piece.HasOnlyBidiTrailingSpaces or (Item.EndCollapseType = TCollapseType.kOpaqueToCollapsing) or
      Item.IsForcedLineBreak then
      Continue;
    if not (Item.ItemType in [TInlineItemType.kText, TInlineItemType.kControl]) then
      Exit;
    End_ := Piece.EndOffset;
    while (End_ > Piece.StartOffset) and (IsBreakableSpace(FText[End_]) or IsBidiTrailingSpace(FText[End_])) do
      Dec(End_);
    if End_ = Piece.StartOffset then
    begin
      Piece.HasOnlyBidiTrailingSpaces := True;
      Continue;
    end;
    if (End_ <> Piece.EndOffset) and (Item.BidiLevel <> Ord(FBaseDirection)) then
    begin
      Source := Piece.ShapeResult;
      Width := Piece.InlineSize;
      Spaces := TInlineItemResult.Create(Item, Piece.ItemIndex, End_, Piece.EndOffset);
      Piece.EndOffset := End_;
      Piece.ShapeResult := TShapeResultView.Create(Source, Piece.StartOffset, End_);
      Piece.InlineSize := Piece.ShapeResult.SnappedWidth;
      Spaces.BreakAnywhereIfOverflow := Piece.BreakAnywhereIfOverflow;
      Spaces.ShouldCreateLineBox := Piece.ShouldCreateLineBox;
      Spaces.HasUnpositionedFloats := Piece.HasUnpositionedFloats;
      Spaces.HasOnlyBidiTrailingSpaces := True;
      Spaces.ShapeResult := TShapeResultView.Create(Source, End_, Spaces.EndOffset);
      Spaces.InlineSize := Width - Piece.InlineSize;
      Insert(Spaces, Line.Results, I + 1);
    end;
    Exit;
  end;
end;

{ --- other items --- }

{ Item: nil before a block }
procedure TLineBreaker.HandleForcedLineBreak(Item: TInlineItem; Line: TLineInfo);
var
  Piece: TInlineItemResult;
  Next: TInlineItem;
begin
  if HandleOverflowIfNeeded(Line) then
    Exit;
  if Item <> nil then
  begin
    Piece := AddItem(Item, Line);
    Piece.ShouldCreateLineBox := True;
    Piece.HasOnlyPreWrapTrailingSpaces := True;
    Piece.HasOnlyBidiTrailingSpaces := True;
    Piece.CanBreakAfter := True;
    MoveToNextOf(Item);
    { what ends here belongs to this line }
    while not IsFinished do
    begin
      Next := FData.Items[FCurrent.ItemIndex];
      if Next.ItemType = TInlineItemType.kCloseTag then
        HandleCloseTag(Next, Line)
      else if (Next.ItemType = TInlineItemType.kText) and (Next.Length = 0) then
        HandleEmptyText(Next, Line)
      else
        Break;
    end;
  end;
  if HasHyphen then
    FPosition := FPosition - RemoveHyphen(Line);
  FIsForcedBreak := True;
  Line.HasForcedBreak := True;
  Line.IsLastLine := True;
  FState := TState.kDone;
end;

procedure TLineBreaker.HandleControlItem(Item: TInlineItem; Line: TLineInfo);
var
  Piece: TInlineItemResult;
  Font: TFont;
begin
  if Item.IsForcedLineBreak then
  begin
    HandleForcedLineBreak(Item, Line);
    Exit;
  end;
  case FText[Item.StartOffset + 1] of
    #9:
      begin
        if Item.Style.Font.PrimaryFont = nil then
        begin
          HandleEmptyText(Item, Line);
          Exit;
        end;
        Font := FontForTab(FBlock);
        HandleText(Item, TShapeResult.CreateForTabulationCharacters(Font, Item.Direction, Item.Style.GetTabSize,
          FPosition.ToFloat, Item.StartOffset, Item.Length), Line);
        Exit;
      end;
    #$200B:
      begin
        Piece := AddItem(Item, Line);
        if not Item.IsGeneratedForLineBreak then
          Piece.ShouldCreateLineBox := True;
        Piece.CanBreakAfter := True;
      end;
    #13, #12:
      begin
        HandleEmptyText(Item, Line);
        Exit;
      end;
  end;
  MoveToNextOf(Item);
end;

procedure TLineBreaker.HandleBidiControlItem(Item: TInlineItem; Line: TLineInfo);
var
  Piece, Last: TInlineItemResult;
begin
  if (FText[Item.StartOffset + 1] = #$2069) or (FText[Item.StartOffset + 1] = #$202C) then
  begin
    { the end of one: a line ends only after it }
    Piece := AddItem(Item, Line);
    if Length(Line.Results) >= 2 then
    begin
      Last := Line.Results[High(Line.Results) - 1];
      if Last.CanBreakAfter then
      begin
        Piece.CanBreakAfter := True;
        Last.CanBreakAfter := False;
      end
      else
        ComputeCanBreakAfter(Piece);
    end;
  end
  else if (FState = TState.kTrailing) and CanBreakAfterLast(Line) then
    { as in Chromium it is in no line at all }
    FState := TState.kDone
  else
    AddItem(Item, Line);
  MoveToNextOf(Item);
end;

{ letters of initial-letter have no room beside them }
procedure ApplyInlineKerning(Box: TPhysicalBoxFragment; BaseDirection: TTextDirection; Piece: TInlineItemResult);
var
  I: SizeInt;
  Item: TFragmentItem;
  Ink: TLayoutUnit;
  Left, Right: TLayoutUnit;
begin
  if not Box.Border.IsZero or not Box.Padding.IsZero or (Box.Items = nil) or
    not (IsHorizontalWritingMode(Box.Style.GetWritingMode) or (Box.Style.TextOrientation = Kw.kSideways)) then
    Exit;
  Left := LayoutUnit(0);
  Right := LayoutUnit(0);
  for I := 0 to High(Box.Items.Items) do
  begin
    Item := Box.Items.Items[I];
    if (Item.ItemType <> TFragmentItemType.kText) or (Item.ShapeResult = nil) or
      (Item.TextType = TTextItemType.kFlowControl) then
      Continue;
    Ink := TLayoutUnit.FromFloatFloor(Item.ShapeResult.ComputeInkBounds.X);
    Left := MinUnit(Left, Ink);
    Ink := Item.ShapeResult.SnappedWidth - TLayoutUnit.FromFloatCeil(Item.ShapeResult.ComputeInkBounds.Right);
    Right := MinUnit(Right, Ink);
  end;
  if BaseDirection = TTextDirection.kLtr then
    Piece.Margins.InlineStart := Piece.Margins.InlineStart + Left
  else
    Piece.Margins.InlineEnd := Piece.Margins.InlineEnd + Right;
end;

procedure TLineBreaker.HandleAtomicInline(Item: TInlineItem; Line: TLineInfo);
var
  Remaining: TLayoutUnit;
  IgnoresOverflow: Boolean;
  Index: LongInt;
  Piece: TInlineItemResult;
  Algorithm: TBaselineAlgorithmType;
  Mode: TWritingDirectionMode;
begin
  Remaining := RemainingAvailableWidth;
  IgnoresOverflow := False;
  if (FState = TState.kContinue) and (Remaining < 0) then
  begin
    Index := FCurrent.ItemIndex;
    HandleOverflow(Line);
    if not Line.HasOverflow or (Index <> FCurrent.ItemIndex) then
      Exit;
    { a negative margin may make it fit }
    IgnoresOverflow := True;
  end;
  Piece := AddItem(Item, Line);
  Mode := TWritingDirectionMode.Create(FSpace.Mode.WritingMode, TTextDirection.kLtr);
  if not FSpace.IsAnonymous then
    Piece.Margins := TLineBoxStrut.Create(ComputeMarginsFor(FSpace, Item.Style, Mode),
      IsFlippedLinesWritingMode(Mode.WritingMode));
  if IgnoresOverflow then
  begin
    if Piece.Margins.InlineSum >= Remaining then
    begin
      SetLength(Line.Results, High(Line.Results));
      Exit;
    end;
    FState := TState.kContinue;
    Line.HasOverflow := False;
  end;
  if HasHyphen then
    FPosition := FPosition - RemoveHyphen(Line);

  if (FMode = TLineBreakerMode.kContent) or (Item.ItemType = TInlineItemType.kInitialLetterBox) then
  begin
    if Item.Style.BaselineSource = Kw.kAuto then
      Algorithm := TBaselineAlgorithmType.kInlineBlock
    else
      Algorithm := TBaselineAlgorithmType.kDefault;
    Piece.LayoutResult := LayoutAtomicInline(TLayoutBox(Item.LayoutObject), FSpace, FBlock.Style, False, Algorithm);
    if Item.ItemType = TInlineItemType.kInitialLetterBox then
      ApplyInlineKerning(Piece.LayoutResult.Box, FBaseDirection, Piece);
    Piece.InlineSize := Piece.LayoutResult.Fragment.LogicalSize(FSpace.Mode).InlineSize + Piece.Margins.InlineSum;
  end
  else
    ComputeMinMaxSizeForBlockChild(Item, Piece);
  Piece.ShouldCreateLineBox := True;
  Piece.CanBreakAfter := CanBreakAfterAtomicInline(Item);
  FPosition := FPosition + Piece.InlineSize;
  FTrailingWhitespace := TWhitespaceState.kNone;
  MoveToNextOf(Item);
end;

function ContentContributionOf(Child: TLayoutBox; Block: TLayoutBlockFlow; Space: TConstraintSpace):
  TMinMaxSizesResult;
var
  ChildSpace: TConstraintSpace;
  PercentageBlockSize: TLayoutUnit;
begin
  ChildSpace := TConstraintSpace.Create(Space.Mode.WritingMode, Child.Style.GetWritingDirection, True);
  SetOrthogonalFallbackInlineSizeIfNeeded(Block.Style, Child, ChildSpace);
  ChildSpace.SetAvailableSize(TLogicalSize.Create(kIndefiniteSize, Space.AvailableSize.BlockSize));
  if Child.IsReplaced then
    PercentageBlockSize := Space.ReplacedChildPercentageResolutionBlockSize
  else
    PercentageBlockSize := Space.PercentageSize.BlockSize;
  ChildSpace.SetPercentageSize(TLogicalSize.Create(kIndefiniteSize, PercentageBlockSize));
  Result := ComputeMinAndMaxContentContribution(Block.Style, Child, ChildSpace, Default(TMinMaxSizesFloatInput));
end;

procedure TLineBreaker.ComputeMinMaxSizeForBlockChild(Item: TInlineItem; Piece: TInlineItemResult);
var
  Sizes: TMinMaxSizesResult;
begin
  if (FMode = TLineBreakerMode.kMaxContent) and (FMaxSizeCache <> nil) and (FMaxSizeCache^ <> nil) then
  begin
    Piece.InlineSize := FMaxSizeCache^[Item.Index];
    Exit;
  end;
  Sizes := ContentContributionOf(TLayoutBox(Item.LayoutObject), FBlock, FSpace);
  if FMode = TLineBreakerMode.kMinContent then
  begin
    Piece.InlineSize := Sizes.Sizes.MinSize + Piece.Margins.InlineSum;
    if FDependsOnBlockConstraints <> nil then
      FDependsOnBlockConstraints^ := FDependsOnBlockConstraints^ or Sizes.DependsOnBlockConstraints;
    if FMaxSizeCache <> nil then
    begin
      if FMaxSizeCache^ = nil then
        SetLength(FMaxSizeCache^, Length(FData.Items));
      FMaxSizeCache^[Item.Index] := Sizes.Sizes.MaxSize + Piece.Margins.InlineSum;
    end;
  end
  else
    Piece.InlineSize := Sizes.Sizes.MaxSize + Piece.Margins.InlineSum;
end;

{ a block is alone in its line }
procedure TLineBreaker.HandleBlockInInline(Item: TInlineItem; Line: TLineInfo);
var
  Piece: TInlineItemResult;
  Outcome: TLayoutResult;
begin
  if Line.Results <> nil then
  begin
    FForceNonEmptyIfLastLine := False;
    HandleForcedLineBreak(nil, Line);
    Exit;
  end;
  Piece := AddItem(Item, Line);
  if FMode = TLineBreakerMode.kContent then
  begin
    Outcome := LayoutBlockNode(TLayoutBox(Item.LayoutObject), FSpace);
    Line.BlockInInlineResult := Outcome;
    if Outcome.Status <> TLayoutStatus.kSuccess then
    begin
      FState := TState.kDone;
      Exit;
    end;
    Piece.InlineSize := Outcome.Fragment.LogicalSize(FSpace.Mode).InlineSize;
    Piece.ShouldCreateLineBox := not Outcome.IsSelfCollapsing;
    Piece.LayoutResult := Outcome;
  end
  else
    ComputeMinMaxSizeForBlockChild(Item, Piece);
  FPosition := FPosition + Piece.InlineSize;
  Line.IsBlockInInline := True;
  Line.HasForcedBreak := True;
  FIsForcedBreak := True;
  FTrailingWhitespace := TWhitespaceState.kNone;
  MoveToNextOf(Item);
  FState := TState.kDone;
end;

procedure TLineBreaker.HandleOutOfFlow(Item: TInlineItem; Line: TLineInfo);
var
  Piece, Last: TInlineItemResult;
begin
  Piece := AddItem(Item, Line);
  if Length(Line.Results) >= 2 then
  begin
    Last := Line.Results[High(Line.Results) - 1];
    if Last.IsEmptyText and not Last.CanBreakAfter then
      ComputeCanBreakAfter(Piece)
    else
      Piece.CanBreakAfter := Last.CanBreakAfter;
  end;
  MoveToNextOf(Item);
end;

procedure TLineBreaker.HandleOpenTag(Item: TInlineItem; Line: TLineInfo);
var
  Piece: TInlineItemResult;
  WasAutoWrap: Boolean;
begin
  Piece := AddItem(Item, Line);
  if ComputeOpenTagResult(Item, FSpace, Piece) then
  begin
    { a negative margin may make room }
    if (Piece.InlineSize < 0) and (FState = TState.kTrailing) and (FPosition > AvailableWidthToFit) and
      (FPosition + Piece.InlineSize <= AvailableWidthToFit) then
      FState := TState.kContinue;
    FPosition := FPosition + Piece.InlineSize;
    if not Item.IsEmptyItem then
      Piece.ShouldCreateLineBox := True;
  end;
  if Item.Style.BoxDecorationBreak = Kw.kClone then
  begin
    FHasCloned := True;
    FDisableScore := True;
    Inc(FClonedCount);
    FClonedEndSize := FClonedEndSize + Piece.Margins.InlineEnd + Piece.Borders.InlineEnd + Piece.Padding.InlineEnd;
  end;
  WasAutoWrap := FAutoWrap;
  SetCurrentStyle(Item.Style);
  MoveToNextOf(Item);
  if not WasAutoWrap and FAutoWrap and (Length(Line.Results) >= 2) and
    (FData.Items[FCurrent.ItemIndex - 1].ItemType = TInlineItemType.kText) then
    ComputeCanBreakAfter(Line.Results[High(Line.Results) - 1]);
end;

procedure TLineBreaker.HandleCloseTag(Item: TInlineItem; Line: TLineInfo);
var
  Piece, Last: TInlineItemResult;
  WasAutoWrap: Boolean;

  function CharacterBefore: WideChar;
  begin
    Result := #0;
    if Piece.EndOffset > 0 then
      Result := FText[Piece.EndOffset];
  end;

  function CharacterAfter: WideChar;
  begin
    Result := #0;
    if Piece.EndOffset < Length(FText) then
      Result := FText[Piece.EndOffset + 1];
  end;

begin
  Piece := AddItem(Item, Line);
  if FNodeData.SVG = nil then
    Piece.InlineSize := ComputeInlineEndSize(FSpace, Item.Style);
  FPosition := FPosition + Piece.InlineSize;
  if not Item.IsEmptyItem then
    Piece.ShouldCreateLineBox := True;
  if Item.Style.BoxDecorationBreak = Kw.kClone then
  begin
    Dec(FClonedCount);
    FClonedEndSize := FClonedEndSize - Piece.InlineSize;
  end;
  WasAutoWrap := FAutoWrap;
  SetCurrentStyle(Item.LayoutObject.Parent.Style);
  MoveToNextOf(Item);
  if Length(Line.Results) < 2 then
    Exit;
  { a line that could end before it ends after it }
  Last := Line.Results[High(Line.Results) - 1];
  if Last.CanBreakAfter then
  begin
    Piece.CanBreakAfter := True;
    Last.CanBreakAfter := False;
  end
  else if WasAutoWrap then
    Piece.CanBreakAfter := IsBreakableSpace(CharacterAfter) and
      (not FCurrentStyle.ShouldBreakOnlyAfterWhiteSpace or IsBreakableSpace(CharacterBefore))
  else if FAutoWrap and not IsBreakableSpace(CharacterBefore) then
    ComputeCanBreakAfter(Piece);
end;

{ --- floats --- }

function TLineBreaker.ShouldPushFloatAfterLine(var Unpositioned: TUnpositionedFloat; Line: TLineInfo): Boolean;
var
  Used, Available, BlockOffset: TLayoutUnit;
  Fits: Boolean;
begin
  Used := FPosition + ComputeMarginBoxInlineSize(Unpositioned) +
    ComputeFloatAncestorInlineEndSize(FSpace, FData.Items, FCurrent.ItemIndex);
  Available := FOpportunity.AvailableFloatInlineSize.AddEpsilon;
  Fits := (Used <= Available) or (Used - TrailingCollapsibleSpaceWidth(Line) <= Available);
  BlockOffset := Unpositioned.OriginBfcOffset.BlockOffset;
  Result := not Fits or (FExclusionSpace.LastFloatBlockStart > BlockOffset) or
    (FExclusionSpace.ClearanceOffset(Unpositioned.Box.Style.ClearType(FSpace.Mode.Direction)) > BlockOffset);
end;

procedure TLineBreaker.HandleFloat(Item: TInlineItem; Line: TLineInfo);
var
  Piece: TInlineItemResult;
  Index: LongInt;
  Unpositioned: TUnpositionedFloat;
  GoesBelow: Boolean;
begin
  Piece := AddItem(Item, Line);
  Index := FCurrent.ItemIndex;
  if not Piece.ShouldCreateLineBox then
    Piece.CanBreakAfter := FAutoWrap;
  MoveToNextOf(Item);
  if FMode <> TLineBreakerMode.kContent then
    Exit;
  if (Index < FLeadingFloats.HandledIndex) and (FLeadingFloats.Floats <> nil) then
  begin
    Piece.HasPositionedFloat := True;
    Piece.PositionedFloat := FLeadingFloats.Floats[FLeadingFloatsIndex].PositionedFloat;
    Inc(FLeadingFloatsIndex);
    Piece.ExclusionSpaceBeforeFloat := FExclusionSpace^;
    Exit;
  end;
  Unpositioned := Default(TUnpositionedFloat);
  Unpositioned.Box := TLayoutBox(Item.LayoutObject);
  Unpositioned.AvailableSize := FSpace.AvailableSize;
  if Unpositioned.Box.IsReplaced then
    Unpositioned.PercentageSize := FSpace.ReplacedChildPercentageSize
  else
    Unpositioned.PercentageSize := FSpace.PercentageSize;
  Unpositioned.OriginBfcOffset := TBfcOffset.Create(FSpace.BfcOffset.LineOffset, FOpportunity.BfcBlockOffset);
  Unpositioned.ParentSpace := FSpace;
  Unpositioned.ParentStyle := FBlock.Style;
  GoesBelow := ShouldPushFloatAfterLine(Unpositioned, Line);
  if LastHasUnpositionedFloats(Line) or GoesBelow then
  begin
    Piece.HasUnpositionedFloats := True;
    Exit;
  end;
  Piece.ExclusionSpaceBeforeFloat := FExclusionSpace^;
  Piece.HasPositionedFloat := True;
  Piece.PositionedFloat := PositionFloat(Unpositioned, FExclusionSpace^);
  UpdateLineOpportunity;
end;

procedure TLineBreaker.UpdateLineOpportunity;
begin
  FOpportunity := FExclusionSpace.FindLayoutOpportunity(TBfcOffset.Create(FSpace.BfcOffset.LineOffset,
    FOpportunity.BfcBlockOffset), FSpace.AvailableSize.InlineSize).ComputeLineLayoutOpportunity(
    FSpace.BfcOffset.LineOffset, FSpace.AvailableSize.InlineSize, FOpportunity.LineBlockSize, LayoutUnit(0));
  UpdateAvailableWidth;
end;

procedure TLineBreaker.RewindFloats(NewEnd: LongInt; Line: TLineInfo);
var
  I, J: SizeInt;
begin
  for I := NewEnd to High(Line.Results) do
    if Line.Results[I].HasPositionedFloat then
    begin
      if Line.Results[I].ItemIndex < FLeadingFloats.HandledIndex then
        for J := 0 to High(FLeadingFloats.Floats) do
          if FLeadingFloats.Floats[J].ItemIndex = Line.Results[I].ItemIndex then
          begin
            FLeadingFloatsIndex := J;
            Break;
          end;
      FExclusionSpace^ := Line.Results[I].ExclusionSpaceBeforeFloat;
      UpdateLineOpportunity;
      Exit;
    end;
end;

{ --- a line that is too long --- }

function TLineBreaker.HandleOverflowIfNeeded(Line: TLineInfo): Boolean;
begin
  Result := (FState = TState.kContinue) and not CanFitOnLine;
  if Result then
    HandleOverflow(Line);
end;

{ goes back to the last place where the line may end and is not too long }
procedure TLineBreaker.HandleOverflow(Line: TLineInfo);
var
  Available, ToRewind, ItemAvailable, MinAvailable: TLayoutUnit;
  HyphenBefore, BreakBefore, I: LongInt;
  BreaksAnywhere: Boolean;
  Piece, Before: TInlineItemResult;
  Item: TInlineItem;
  WasStyle: TComputedStyle;
begin
  Available := AvailableWidthToFit;
  HyphenBefore := FHyphenIndex;
  if HasHyphen then
    FPosition := FPosition - RemoveHyphen(Line);
  ToRewind := FPosition - Available;
  BreakBefore := 0;
  BreaksAnywhere := FBreakAnywhereIfOverflow;
  for I := High(Line.Results) downto 0 do
  begin
    Piece := Line.Results[I];
    BreaksAnywhere := BreaksAnywhere or Piece.BreakAnywhereIfOverflow;
    if (I < High(Line.Results)) and Piece.CanBreakAfter then
    begin
      if ToRewind <= 0 then
      begin
        FPosition := Available + ToRewind;
        RewindOverflow(I + 1, Line);
        Exit;
      end;
      BreakBefore := I + 1;
    end;
    ToRewind := ToRewind - Piece.InlineSize;
    if ToRewind > 0 then
      Continue;
    Item := Piece.Item;
    if (Item.ItemType <> TInlineItemType.kText) or (Piece.Length = 0) or not (ToRewind < 0) or
      not Piece.MayBreakInside then
      Continue;
    { there is a place in this text }
    ItemAvailable := -ToRewind;
    MinAvailable := Piece.InlineSize - LayoutUnit(1);
    if MinAvailable <= 0 then
    begin
      if BreakTextAtPreviousOpportunity(Piece) then
      begin
        RewindOverflow(I + 1, Line);
        Exit;
      end;
      Continue;
    end;
    WasStyle := FCurrentStyle;
    SetCurrentStyle(Item.Style);
    Before := TInlineItemResult.Create(nil, 0, 0, 0);
    Before.Assign(Piece);
    BreakText(I, Item, Item.ShapeResult, MinUnit(ItemAvailable, MinAvailable), ItemAvailable, Line);
    if Piece.CanBreakAfter and (Piece.InlineSize <= ItemAvailable) and (Piece.EndOffset < Before.EndOffset) then
    begin
      if I = High(Line.Results) then
      begin
        FPosition := Available + ToRewind + Piece.InlineSize;
        FCurrent := Piece.End_;
        HandleTrailingSpaces(Item, Item.ShapeResult, Line);
        Exit;
      end;
      FState := TState.kTrailing;
      Rewind(I + 1, Line);
      Exit;
    end;
    if HasHyphen then
      RemoveHyphen(Line);
    Piece.Assign(Before);
    SetCurrentStyle(WasStyle);
  end;

  { without the indent it may fit below the floats }
  if not FAppliedTextIndent.IsZero and (ToRewind > 0) and FIsFirstFormattedLine and (FLeadingFloats.Floats <> nil) then
  begin
    FPosition := FPosition - FAppliedTextIndent;
    ToRewind := ToRewind - FAppliedTextIndent;
    FAppliedTextIndent := LayoutUnit(0);
    if ToRewind <= 0 then
    begin
      FState := TState.kDone;
      Exit;
    end;
  end;
  if (FIterator.BreakType = kPhrase) and not FDisablePhrase and (FMode = TLineBreakerMode.kContent) then
  begin
    FDisablePhrase := True;
    RetryAfterOverflow(Line);
    Exit;
  end;
  if not FOverrideBreakAnywhere and BreaksAnywhere then
  begin
    FOverrideBreakAnywhere := True;
    RetryAfterOverflow(Line);
    Exit;
  end;

  Line.HasOverflow := True;
  FDisableScore := True;
  FDisableBisect := True;
  if HyphenBefore >= 0 then
    FPosition := FPosition + AddHyphen(Line, HyphenBefore);
  if BreakBefore > 0 then
    RewindOverflow(BreakBefore, Line)
  else if CanBreakAfterLast(Line) then
    FState := TState.kTrailing
  else
    FState := TState.kOverflow;
end;

procedure TLineBreaker.RetryAfterOverflow(Line: TLineInfo);
begin
  FDisableScore := True;
  FDisableBisect := True;
  FState := TState.kContinue;
  if Line.Results <> nil then
  begin
    SetCurrentStyleForce(ComputeCurrentStyle(0, Line));
    Rewind(0, Line);
  end
  else
    SetCurrentStyleForce(FCurrentStyle);
end;

{ what comes after NewEnd and may hang over the end stays in the line }
procedure TLineBreaker.RewindOverflow(NewEnd: LongInt; Line: TLineInfo);
var
  Index, OpenTags: LongInt;
  Piece: TInlineItemResult;
  Item: TInlineItem;
begin
  OpenTags := 0;
  Index := NewEnd;
  while Index < Length(Line.Results) do
  begin
    Piece := Line.Results[Index];
    Item := Piece.Item;
    Inc(Index);
    case Item.ItemType of
      TInlineItemType.kText:
        begin
          if Piece.Length = 0 then
            Continue;
          if ((Piece.ShapeResult <> nil) or (FBreakAnywhereIfOverflow and not FOverrideBreakAnywhere)) and
            Item.Style.ShouldWrapLine and not Item.Style.ShouldBreakSpaces and
            IsBreakableSpace(FText[Piece.StartOffset + 1]) then
          begin
            if (Piece.ShapeResult <> nil) and
              IsAllBreakableSpaces(FText, Piece.StartOffset + 1, Piece.EndOffset) then
              Continue;
            FState := TState.kTrailing;
            Rewind(Index - 1, Line);
            Exit;
          end;
        end;
      TInlineItemType.kControl:
        if Item.Style.ShouldWrapLine and not Item.Style.ShouldBreakSpaces then
          Continue;
      TInlineItemType.kOpenTag:
        begin
          if OpenTags = 0 then
            NewEnd := Index - 1;
          Inc(OpenTags);
          Continue;
        end;
      TInlineItemType.kCloseTag:
        begin
          if OpenTags > 0 then
            Dec(OpenTags);
          Continue;
        end;
      TInlineItemType.kAtomicInline, TInlineItemType.kOutOfFlowPositioned, TInlineItemType.kInitialLetterBox,
        TInlineItemType.kListMarker: ;
    else
      Continue;
    end;
    if OpenTags > 0 then
      Index := NewEnd
    else
      Dec(Index);
    FState := TState.kDone;
    Rewind(Index, Line);
    Exit;
  end;
  if OpenTags > 0 then
  begin
    FState := TState.kDone;
    Rewind(NewEnd, Line);
    Exit;
  end;
  FTrailingWhitespace := TWhitespaceState.kUnknown;
  FPosition := Line.ComputeWidth;
  FState := TState.kDone;
  if IsFinished then
    Line.IsLastLine := True;
end;

procedure TLineBreaker.Rewind(NewEnd: LongInt; Line: TLineInfo);
var
  Style: TComputedStyle;
begin
  RewindFloats(NewEnd, Line);
  if NewEnd > 0 then
  begin
    MoveToNextOf(Line.Results[NewEnd - 1]);
    FTrailingWhitespace := TWhitespaceState.kUnknown;
    while not IsFinished and (FData.Items[FCurrent.ItemIndex].ItemType = TInlineItemType.kText) and
      (FData.Items[FCurrent.ItemIndex].Length = 0) do
      HandleEmptyText(FData.Items[FCurrent.ItemIndex], Line);
  end
  else
  begin
    FCurrent := Line.Start;
    FTrailingWhitespace := TWhitespaceState.kLeading;
  end;
  if NewEnd < Length(Line.Results) then
  begin
    Style := ComputeCurrentStyle(NewEnd, Line);
    SetCurrentStyle(Style);
  end;
  SetLength(Line.Results, NewEnd);
  FTrailingSpaceItem := nil;
  if FHyphenIndex >= NewEnd then
    FHyphenIndex := -1;
  if not HasHyphen and FHasAnyHyphens then
    RestoreLastHyphen(Line);
  FPosition := Line.ComputeWidth;
  if FHasCloned then
    RecalcClonedBoxDecorations;
end;

end.
