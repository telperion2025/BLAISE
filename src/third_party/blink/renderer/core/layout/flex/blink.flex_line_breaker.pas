{ blink.flex_line_breaker - the items of a flex container: in which line each one is, and how it grows or shrinks to
  fill it. After Chromium 150's third_party/blink/renderer/core/layout/flex/flex_item.h, flex_line_breaker.*,
  line_flexer.* and flex_child_iterator.*. Copyright 2017-2025 The Chromium Authors. Pascal version copyright (c) 2026
  Andrew Christison. BSD licence, see LICENSE. }
unit blink.flex_line_breaker;
{$mode delphi}{$H+}{$implicitexceptions off}{$excessprecision off}
{$scopedenums on}

interface

uses
  blink.layout_unit, blink.optional, blink.writing_mode, blink.layout_geometry, blink.layout_object,
  blink.constraint_space, blink.style_alignment, blink.baseline_utils;

type
  { while a line is flexed: got too small, got too large, or has its final size }
  TFlexerState = (kNone, kMinViolation, kMaxViolation, kFrozen);

  { sizes are along the main axis, which is the one of the lines }
  TFlexItem = record
    { the item itself, and what the style says of growing }
    Box: TLayoutBox;
    FlexGrow, FlexShrink: Single;
    { flex-basis, and the same within the limits. Without borders and paddings }
    BaseContentSize, HypotheticalContentSize: TLayoutUnit;
    { min-width and max-width, or the same for the height }
    MinMaxSizes: TMinMaxSizes;
    BorderPadding: TLayoutUnit;
    { only for the width of a container with columns side by side }
    MaxContentContribution: TOptionalUnit;
    { on the four sides of the page. Those that are auto are 0 }
    InitialMargins: TPhysicalBoxStrut;
    AutoMarginCount: LongInt;
    Alignment: TItemPosition;
    BaselineMode: TWritingDirectionMode;
    BaselineGroup: TBaselineGroup;
    { the last one tells which sides are along the main axis }
    IsInitialBlockSizeIndefinite, IsUsedFlexBasisIndefinite, IsHorizontalFlow: Boolean;

    { what the item gets of the free space }
    FreeSpaceFraction: Double;
    { final or not }
    State: TFlexerState;
    FlexedContentSize: TLayoutUnit;

    { borders, paddings and margins are in these }
    function HypotheticalMarginBoxSize: TLayoutUnit;
    function BaseMarginBoxSize: TLayoutUnit;
    function FlexedBorderBoxSize: TLayoutUnit;
    function FlexedMarginBoxSize: TLayoutUnit;
    function MainAxisMargins: TLayoutUnit;
    function CrossAxisMargins: TLayoutUnit;
  end;
  TFlexItems = TArray<TFlexItem>;

  { how many items a line takes, and how long they are together }
  TInitialFlexLine = record
    Count: LongInt;
    SumHypotheticalSize: TLayoutUnit;
  end;

  TFlexLineBreakerResult = record
    Lines: TArray<TInitialFlexLine>;
    { of the longest line }
    MaxSumHypotheticalSize: TLayoutUnit;
  end;

{ those of a flex container in the order that they ask for }
function FlexChildren(Container: TLayoutBox): TArray<TLayoutBox>;

{ BalanceMinLineCount: 0 if lines take as many items as fit, otherwise lines become about as long as each other }
function BreakFlexItemsIntoLines(const Items: TFlexItems; const LineBreakSize, Gap: TLayoutUnit; IsMultiLine: Boolean;
  BalanceMinLineCount: LongInt): TFlexLineBreakerResult;

{ sets FlexedContentSize for the items of one line }
procedure FlexLine(var Items: TFlexItems; Start, Count: LongInt; const InnerSize, SumHypotheticalSize,
  Gap: TLayoutUnit);

implementation

uses Math, blink.layout_style;

{ --- TFlexItem --- }

{ the size before flexing, and the one after it, with and without margins }
function TFlexItem.HypotheticalMarginBoxSize: TLayoutUnit;
begin
  Result := HypotheticalContentSize + BorderPadding + MainAxisMargins;
end;

function TFlexItem.BaseMarginBoxSize: TLayoutUnit;
begin
  Result := BaseContentSize + BorderPadding + MainAxisMargins;
end;

function TFlexItem.FlexedBorderBoxSize: TLayoutUnit;
begin
  Result := FlexedContentSize + BorderPadding;
end;

function TFlexItem.FlexedMarginBoxSize: TLayoutUnit;
begin
  Result := FlexedContentSize + BorderPadding + MainAxisMargins;
end;

function TFlexItem.MainAxisMargins: TLayoutUnit;
begin
  if IsHorizontalFlow then
    Result := InitialMargins.HorizontalSum
  else
    Result := InitialMargins.VerticalSum;
end;

function TFlexItem.CrossAxisMargins: TLayoutUnit;
begin
  if IsHorizontalFlow then
    Result := InitialMargins.VerticalSum
  else
    Result := InitialMargins.HorizontalSum;
end;

function FlexChildren(Container: TLayoutBox): TArray<TLayoutBox>;
var
  Child: TLayoutObject;
  Orders: TArray<LongInt>;
  Count, Place, Order: LongInt;
  IsWebkitBox: Boolean;
begin
  Result := nil;
  Orders := nil;
  { -webkit-box has its own property for it }
  IsWebkitBox := Container.Style.IsDeprecatedFlexbox;
  Count := 0;
  Child := Container.FirstChild;
  while Child <> nil do
  begin
    if IsWebkitBox then
      Order := Child.Style.WebkitBoxOrdinalGroup
    else
      Order := Child.Style.Order;
    { those of the same order stay as they are }
    Place := Count;
    while (Place > 0) and (Orders[Place - 1] > Order) do
      Dec(Place);
    Insert(TLayoutBox(Child), Result, Place);
    Insert(Order, Orders, Place);
    Inc(Count);
    Child := Child.NextSibling;
  end;
end;

{ --- lines --- }

type
  { sizes in 64ths of a pixel, and squares of them. Those that are too large for it stay at its maximum }
  TScoreUnit = QWord;
  TScores = TArray<TScoreUnit>;

  TScoreData = record
    { no better score than this one was looked for }
    Limit, BestScore: TScoreUnit;
    { where the line before that ends, and with which item the search goes on }
    BestBreak, Start, InitialStart: LongInt;
  end;

  TBalancer = record
    Gap, LineBreakSize: TScoreUnit;
    { up to each item, and with a gap after each }
    Sums: TScores;
    Data: TArray<TScoreData>;
    { how long all items before it are }
    function SumBefore(Index: LongInt): TScoreUnit;
    { from the first to the last item, without the gap at the end }
    function LengthOf(First, Last: LongInt): TScoreUnit;
    { the best that can be done with all items up to Last }
    function Score(Last: LongInt; Limit: TScoreUnit): TScoreUnit;
    { for a given length of the lines }
    function GreedyLineCount(Size: TScoreUnit): LongInt;
    function ApplyMinLineCount(MinLineCount: LongInt): LongInt;
  end;

const
  { no line is so bad, or none was found }
  kInfinity = High(QWord);
  kNoBreak = -1;

{ sums, differences and squares that stop at the limits instead of going round }
function ClampedAdd(A, B: TScoreUnit): TScoreUnit;
begin
  if A > kInfinity - B then
    Result := kInfinity
  else
    Result := A + B;
end;

function ClampedSubtract(A, B: TScoreUnit): TScoreUnit;
begin
  if A < B then
    Result := 0
  else
    Result := A - B;
end;

function ClampedSquare(A: TScoreUnit): TScoreUnit;
begin
  if A > High(LongWord) then
    Result := kInfinity
  else
    Result := A * A;
end;

function TBalancer.SumBefore(Index: LongInt): TScoreUnit;
begin
  if Index = 0 then
    Result := 0
  else
    Result := Sums[Index - 1];
end;

function TBalancer.LengthOf(First, Last: LongInt): TScoreUnit;
begin
  Result := ClampedSubtract(ClampedSubtract(Sums[Last], SumBefore(First)), Gap);
end;

{ how uneven lines are at best if one of them ends with that item. A line counts with the square of what is empty in
  it }
function TBalancer.Score(Last: LongInt; Limit: TScoreUnit): TScoreUnit;
var
  Best, LineScore, NewLimit, Total, Width: TScoreUnit;
  BestBreak, First: LongInt;
begin
  Best := kInfinity;
  BestBreak := kNoBreak;
  First := Data[Last].InitialStart;
  { the answer is known, or a search was given up because it could not get better than Limit }
  if Data[Last].Limit = kInfinity then
  begin
    if Data[Last].BestScore <> kInfinity then
      Exit(Data[Last].BestScore);
  end
  { no better than what was asked for before }
  else if Limit <= Data[Last].Limit then
    Exit(Data[Last].BestScore)
  else
  begin
    { go on where it was given up }
    Best := Data[Last].BestScore;
    BestBreak := Data[Last].BestBreak;
    First := Data[Last].Start;
  end;

  { tries all items that this line could begin with, and adds the best for the lines before it }
  while First <= Last do
  begin
    Width := LengthOf(First, Last);
    LineScore := 0;
    { a line that is too long is a single item, and counts as full }
    if Width <= LineBreakSize then
      LineScore := ClampedSquare(LineBreakSize - Width);
    { lines only get emptier from here on }
    if LineScore > Best then
      Break;
    { nothing better than what the caller has. Keeps the place to go on from }
    if LineScore > Limit then
    begin
      Data[Last].BestScore := Best;
      Data[Last].BestBreak := BestBreak;
      Data[Last].Limit := Limit;
      Data[Last].Start := First;
      Exit(Best);
    end;
    NewLimit := kInfinity;
    { the lines before may only be so bad }
    if Best <> kInfinity then
      NewLimit := Best - LineScore;
    Total := LineScore;
    if First > 0 then
      Total := ClampedAdd(Total, Score(First - 1, NewLimit));
    { of two that are as good the later break is taken }
    if Total <= Best then
    begin
      Best := Total;
      BestBreak := First - 1;
    end;
    Inc(First);
  end;
  { all has been looked at, so this is final }
  Data[Last].BestScore := Best;
  Data[Last].BestBreak := BestBreak;
  Data[Last].Limit := kInfinity;
  Data[Last].Start := kNoBreak;
  Result := Best;
end;

{ how many there are if each takes as many items as fit }
function TBalancer.GreedyLineCount(Size: TScoreUnit): LongInt;
var
  At, Next, Count, Low_, Middle: LongInt;
  Previous, Target: TScoreUnit;
begin
  Count := Length(Sums);
  At := 0;
  Previous := 0;
  Result := 1;
  repeat
    { how far this line may reach }
    Target := ClampedAdd(ClampedAdd(Previous, Size), Gap);
    { the first that is past the target }
    Low_ := At;
    Next := Count;
    while Low_ < Next do
    begin
      Middle := (Low_ + Next) div 2;
      if Sums[Middle] > Target then
        Next := Middle
      else
        Low_ := Middle + 1;
    end;
    { the rest fits }
    if Next = Count then
      Break;
    { an item that is too long for a line has one for itself }
    if Ord(Result = 1) + Next - At <= 1 then
      At := Next
    else
      At := Next - 1;
    Previous := Sums[At];
    if At + 1 < Count then
      Inc(Result);
  until False;
end;

{ makes lines shorter until there are enough of them }
function TBalancer.ApplyMinLineCount(MinLineCount: LongInt): LongInt;
var
  Low_, High_, Middle, Previous, Width: TScoreUnit;
  Fits: TArray<LongInt>;
  HasContent: Boolean;
  I, J: LongInt;
begin
  { the search for the least length that still gives no more than that many lines }
  Low_ := 0;
  High_ := ClampedSubtract(Sums[High(Sums)], Gap);
  if LineBreakSize < High_ then
    High_ := LineBreakSize;
  while Low_ < High_ do
  begin
    Middle := Low_ + (High_ - Low_) div 2;
    if GreedyLineCount(Middle) > MinLineCount then
      Low_ := Middle + 1
    else
      High_ := Middle;
  end;
  LineBreakSize := High_;
  Result := GreedyLineCount(LineBreakSize);
  { enough of them }
  if Result >= MinLineCount then
    Exit;

  { where a line is exactly full, one 64th of a pixel more makes another line }
  Fits := nil;
  Previous := 0;
  HasContent := False;
  for I := 0 to High(Sums) do
  begin
    Width := ClampedSubtract(ClampedSubtract(Sums[I], Previous), Gap);
    if Width = LineBreakSize then
      Insert(I, Fits, Length(Fits));
    if Width > LineBreakSize then
    begin
      Previous := Sums[I];
      if HasContent then
        Previous := Sums[I - 1];
      HasContent := False;
    end
    else
      HasContent := True;
  end;
  { begins with the last, as the lines at the end are to be the short ones }
  for I := High(Fits) downto 0 do
  begin
    for J := Fits[I] to High(Sums) do
      Inc(Sums[J]);
    Result := GreedyLineCount(LineBreakSize);
    if Result >= MinLineCount then
      Break;
  end;
end;

{ how many items each line has }
function BalancedCounts(const Items: TFlexItems; const LineBreakSize, Gap: TLayoutUnit; MinLineCount: LongInt):
  TArray<LongInt>;
var
  Balancer: TBalancer;
  Sum: TScoreUnit;
  I, First, Index, Previous: LongInt;
begin
  { there cannot be more lines than items }
  MinLineCount := Min(MinLineCount, Length(Items));
  { in 64ths of a pixel, so that no rounding is in the way }
  Balancer.Gap := Gap.RawValue;
  Balancer.LineBreakSize := LineBreakSize.RawValue;
  SetLength(Balancer.Sums, Length(Items));
  Sum := 0;
  for I := 0 to High(Items) do
  begin
    Sum := Sum + TScoreUnit((Items[I].HypotheticalMarginBoxSize.ClampNegativeToZero + Gap).RawValue);
    Balancer.Sums[I] := Sum;
  end;
  if Balancer.GreedyLineCount(Balancer.LineBreakSize) < MinLineCount then
    Balancer.ApplyMinLineCount(MinLineCount);

  SetLength(Balancer.Data, Length(Items));
  { for each item: the first one that could be in a line with it }
  First := 0;
  for I := 0 to High(Items) do
  begin
    while (First < I) and (Balancer.LengthOf(First, I) > Balancer.LineBreakSize) do
      Inc(First);
    Balancer.Data[I].Limit := kInfinity;
    Balancer.Data[I].BestScore := kInfinity;
    Balancer.Data[I].BestBreak := kNoBreak;
    Balancer.Data[I].Start := kNoBreak;
    Balancer.Data[I].InitialStart := First;
    if (First = I) and (Balancer.LengthOf(First, I) > Balancer.LineBreakSize) then
      Inc(First);
  end;
  Balancer.Score(High(Items), kInfinity);

  { goes back from the last line to the first }
  Result := nil;
  Previous := High(Items);
  repeat
    Index := Balancer.Data[Previous].BestBreak;
    if Index = kNoBreak then
      Break;
    Insert(Previous - Index, Result, 0);
    Previous := Index;
  until False;
  Insert(Previous + 1, Result, 0);
end;

function BreakFlexItemsIntoLines(const Items: TFlexItems; const LineBreakSize, Gap: TLayoutUnit; IsMultiLine: Boolean;
  BalanceMinLineCount: LongInt): TFlexLineBreakerResult;
var
  Counts: TArray<LongInt>;
  Line: TInitialFlexLine;
  Size: TLayoutUnit;
  I: LongInt;
begin
  Result.Lines := nil;
  Result.MaxSumHypotheticalSize := LayoutUnit(0);
  Counts := nil;
  { the counts are found first if lines are to be balanced }
  if (BalanceMinLineCount > 0) and (Items <> nil) then
    Counts := BalancedCounts(Items, LineBreakSize, Gap, BalanceMinLineCount);
  I := 0;
  while I <= High(Items) do
  begin
    Line.Count := 0;
    Line.SumHypotheticalSize := LayoutUnit(0);
    while I <= High(Items) do
    begin
      Size := Items[I].HypotheticalMarginBoxSize;
      { each line takes as many as was found }
      if Counts <> nil then
      begin
        if Line.Count = Counts[Length(Result.Lines)] then
          Break;
      end
      { full. One item is always taken }
      else if IsMultiLine and (Line.Count > 0) and (Line.SumHypotheticalSize + Size > LineBreakSize) then
        Break;
      Line.SumHypotheticalSize := Line.SumHypotheticalSize + (Size + Gap);
      Inc(Line.Count);
      Inc(I);
    end;
    { no gap after the last }
    Line.SumHypotheticalSize := Line.SumHypotheticalSize - Gap;
    Result.MaxSumHypotheticalSize := MaxUnit(Result.MaxSumHypotheticalSize, Line.SumHypotheticalSize);
    Insert(Line, Result.Lines, Length(Result.Lines));
  end;
end;

{ --- growing and shrinking --- }

procedure FlexLine(var Items: TFlexItems; Start, Count: LongInt; const InnerSize, SumHypotheticalSize,
  Gap: TLayoutUnit);
var
  IsGrowing: Boolean;
  TotalFactor: Double;
  FreeSpace, InitialFreeSpace: TLayoutUnit;

  { depends on whether there is too much room or too little }
  function FactorOf(const Item: TFlexItem): Single;
  begin
    if IsGrowing then
      Result := Item.FlexGrow
    else
      Result := Item.FlexShrink;
  end;

  { those that Violation says keep their size from now on. kNone is for the beginning: those that cannot grow or
    shrink }
  procedure FreezeItems(Violation: TFlexerState);
  var
    I: LongInt;
    Freezes: Boolean;
    Factor, Weighted, TotalWeighted: Double;
  begin
    TotalFactor := 0;
    TotalWeighted := 0;
    FreeSpace := InnerSize;
    for I := Start to Start + Count - 1 do
    begin
      if Items[I].State = TFlexerState.kFrozen then
        { those that have their size stay so }
        Freezes := True
      else if Violation <> TFlexerState.kNone then
        Freezes := Items[I].State = Violation
      else if FactorOf(Items[I]) = 0 then
        Freezes := True
      { a size that goes against the direction is final at once }
      else if IsGrowing then
        Freezes := Items[I].BaseContentSize > Items[I].HypotheticalContentSize
      else
        Freezes := Items[I].BaseContentSize < Items[I].HypotheticalContentSize;
      { its size is taken from the room }
      if Freezes then
      begin
        Items[I].State := TFlexerState.kFrozen;
        FreeSpace := FreeSpace - (Items[I].FlexedMarginBoxSize + Gap);
        Continue;
      end;

      Items[I].State := TFlexerState.kNone;
      Items[I].FlexedContentSize := Items[I].HypotheticalContentSize;
      { a fraction of what is left for this item and those before it, as the last one is served first }
      Factor := FactorOf(Items[I]);
      TotalFactor := TotalFactor + Factor;
      { by flex-grow alone }
      if IsGrowing then
        Items[I].FreeSpaceFraction := Factor / TotalFactor
      else
      begin
        { when shrinking, large items give more }
        Weighted := Factor * Items[I].BaseContentSize;
        TotalWeighted := TotalWeighted + Weighted;
        if TotalWeighted = 0 then
          Items[I].FreeSpaceFraction := 0
        else
          Items[I].FreeSpaceFraction := Weighted / TotalWeighted;
      end;
      { counts with its size before growing }
      FreeSpace := FreeSpace - (Items[I].BaseMarginBoxSize + Gap);
    end;
    { there is one gap less than items }
    FreeSpace := FreeSpace + Gap;
  end;

  { False once all sizes are found }
  function ResolveFlexibleLengths: Boolean;
  var
    I: LongInt;
    Fractional, Extra, Size, Adjusted, Violation, TotalViolation: TLayoutUnit;
  begin
    Result := False;
    { with factors that are less than 1 together only that part of the room is used }
    if (TotalFactor > 0) and (TotalFactor < 1) then
    begin
      Fractional := LayoutUnit(InitialFreeSpace * TotalFactor);
      if Fractional.Abs < FreeSpace.Abs then
        FreeSpace := Fractional;
    end;
    { nothing to share }
    if IsGrowing and (FreeSpace <= 0) or not IsGrowing and (FreeSpace >= 0) then
      Exit;

    TotalViolation := LayoutUnit(0);
    { from the last to the first, as the fractions are meant }
    for I := Start + Count - 1 downto Start do
    begin
      if Items[I].State = TFlexerState.kFrozen then
        Continue;
      if Items[I].FreeSpaceFraction = 1 then
        Extra := FreeSpace
      else
        Extra := TLayoutUnit.FromDoubleRound(FreeSpace * Items[I].FreeSpaceFraction);
      FreeSpace := FreeSpace - Extra;
      Size := Items[I].BaseContentSize + Extra;
      { the limits may stop it }
      Adjusted := Items[I].MinMaxSizes.ClampSizeToMinAndMax(Size);
      Items[I].FlexedContentSize := Adjusted;
      Violation := Adjusted - Size;
      if Violation < 0 then
        Items[I].State := TFlexerState.kMaxViolation
      else if Violation > 0 then
        Items[I].State := TFlexerState.kMinViolation;
      TotalViolation := TotalViolation + Violation;
    end;
    { no limit was met }
    if TotalViolation.IsZero then
      Exit;
    { items stopped at a limit keep that size, and the others share again }
    if TotalViolation < 0 then
      FreezeItems(TFlexerState.kMaxViolation)
    else
      FreezeItems(TFlexerState.kMinViolation);
    Result := True;
  end;

begin
  { there is room left if the items are shorter than the line }
  IsGrowing := SumHypotheticalSize < InnerSize;
  FreezeItems(TFlexerState.kNone);
  InitialFreeSpace := FreeSpace;
  while ResolveFlexibleLengths do;
end;

end.
