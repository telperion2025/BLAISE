{ grid_track_collection_unittest - after Chromium 150's
  third_party/blink/renderer/core/layout/grid/grid_track_collection_test.cc. Copyright 2020 The Chromium Authors. Pascal
  version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.

  The original compares each range and each set by itself. Here all of them are compared as one text: a range is
  "first line+number of tracks", with c if it is collapsed and i if it is implicit; a set is "size*number of tracks". }
unit grid_track_collection_unittest;

{$mode delphi}{$H+}

interface

procedure RegisterTests;

implementation

uses
  SysUtils, blaise.testing, blink.length, blink.layout_unit, blink.grid_track_list, blink.grid_track_collection;

{ ranges of given sizes, one after the other }
type
  TTestCollection = class(TGridTrackCollectionBase)
  private
    FStartLines, FTrackCounts: TArray<LongInt>;
  public
    constructor Create(const Sizes: array of LongInt);
    function RangeCount: LongInt; override;
    function RangeStartLine(Index: LongInt): LongInt; override;
    function RangeTrackCount(Index: LongInt): LongInt; override;
  end;

constructor TTestCollection.Create(const Sizes: array of LongInt);
var
  I, Line: LongInt;
begin
  inherited Create;
  SetLength(FStartLines, Length(Sizes));
  SetLength(FTrackCounts, Length(Sizes));
  Line := 0;
  for I := 0 to High(Sizes) do
  begin
    FStartLines[I] := Line;
    FTrackCounts[I] := Sizes[I];
    Inc(Line, Sizes[I]);
  end;
end;

function TTestCollection.RangeCount: LongInt;
begin
  Result := Length(FStartLines);
end;

function TTestCollection.RangeStartLine(Index: LongInt): LongInt;
begin
  Result := FStartLines[Index];
end;

function TTestCollection.RangeTrackCount(Index: LongInt): LongInt;
begin
  Result := FTrackCounts[Index];
end;

{ --- texts --- }

{ fr is a part of what is left over }
function LengthText(const Value: TLength): string;
begin
  if Value.IsFixed then
    Result := Round(Value.Pixels).ToString
  else if Value.IsPercent then
    Result := Round(Value.Percent).ToString + '%'
  else if Value.IsFlex then
    Result := Round(Value.Flex).ToString + 'fr'
  else if Value.IsMinContent then
    Result := 'min'
  else if Value.IsMaxContent then
    Result := 'max'
  else if Value.IsAuto then
    Result := 'auto'
  else
    Result := '?';
end;

{ the least and the most, once if they are the same }
function SizeText(const Size: TGridTrackSize): string;
begin
  Result := LengthText(Size.Min);
  if LengthText(Size.Max) <> Result then
    Result := Result + '/' + LengthText(Size.Max);
end;

{ each as described at the top }
function RangesText(const Ranges: TGridRanges): string;
var
  I: SizeInt;
begin
  Result := '';
  for I := 0 to High(Ranges) do
  begin
    Result := Result + ' ' + Ranges[I].StartLine.ToString + '+' + Ranges[I].TrackCount.ToString;
    if Ranges[I].IsCollapsed then
      Result := Result + 'c';
    if Ranges[I].IsImplicit then
      Result := Result + 'i';
  end;
  Result := Trim(Result);
end;

{ the sets of one range }
function SetsText(Tracks: TGridSizingTrackCollection; Range: LongInt): string;
var
  I: LongInt;
begin
  Result := '';
  for I := Tracks.RangeBeginSetIndex(Range) to Tracks.RangeBeginSetIndex(Range) + Tracks.RangeSetCount(Range) - 1 do
    Result := Result + ' ' + SizeText(Tracks.GetSetAt(I).TrackSize) + '*' + Tracks.GetSetAt(I).TrackCount.ToString;
  Result := Trim(Result);
end;

{ --- track lists --- }

{ so many tracks whose size follows from what is in them }
function Automatic(Count: LongInt): TGridTrackSizes;
var
  I: LongInt;
begin
  Result := nil;
  SetLength(Result, Count);
  for I := 0 to Count - 1 do
    Result[I] := TGridTrackSize.Automatic;
end;

{ a track of each size }
function Sizes(const Lengths: array of TLength): TGridTrackSizes;
var
  I: SizeInt;
begin
  Result := nil;
  SetLength(Result, Length(Lengths));
  for I := 0 to High(Lengths) do
    Result[I] := TGridTrackSize.Create(Lengths[I]);
end;

function Fixed(Value: LongInt): TLength;
begin
  Result := TLength.FromPixels(Value);
end;

{ which range does a line belong to? }
procedure TestRangeIndexFromGridLine;
var
  Tracks: TTestCollection;
begin
  Tracks := TTestCollection.Create([3, 10, 5]);
  EXPECT_EQ(0, Tracks.RangeIndexFromGridLine(0));
  EXPECT_EQ(1, Tracks.RangeIndexFromGridLine(4));
  EXPECT_EQ(2, Tracks.RangeIndexFromGridLine(15));
  { a very long range is no problem }
  Tracks := TTestCollection.Create([3000000, 7, 10]);
  EXPECT_EQ(0, Tracks.RangeIndexFromGridLine(600));
  EXPECT_EQ(1, Tracks.RangeIndexFromGridLine(3000000));
  EXPECT_EQ(1, Tracks.RangeIndexFromGridLine(3000004));
  Tracks := TTestCollection.Create([10, 10, 10, 10, 20, 20, 20, 100]);
  EXPECT_EQ(0, Tracks.RangeIndexFromGridLine(0));
  EXPECT_EQ(3, Tracks.RangeIndexFromGridLine(35));
  EXPECT_EQ(4, Tracks.RangeIndexFromGridLine(40));
  EXPECT_EQ(5, Tracks.RangeIndexFromGridLine(79));
  EXPECT_EQ(7, Tracks.RangeIndexFromGridLine(105));
end;

{ the list as the page writes it, with repeated parts }
procedure TestGridTrackList;
var
  List: TGridTrackList;
begin
  List := TGridTrackList.Create;
  EXPECT_EQ(0, List.RepeaterCount);
  EXPECT_FALSE(List.HasAutoRepeater);

  { two tracks, four times }
  EXPECT_TRUE(List.AddRepeater(Automatic(2), TGridRepeatType.kInteger, 4));
  EXPECT_EQ(1, List.RepeaterCount);
  EXPECT_EQ(8, List.TrackCountWithoutAutoRepeat);
  EXPECT_EQ(4, List.RepeatCount(0, 4));
  EXPECT_EQ(2, List.RepeatSize(0));
  EXPECT_FALSE(List.HasAutoRepeater);

  { nothing, or none of it }
  EXPECT_FALSE(List.AddRepeater(Automatic(0), TGridRepeatType.kAutoFit));
  EXPECT_FALSE(List.AddRepeater(Automatic(3), TGridRepeatType.kNoRepeat, 0));
  EXPECT_EQ(1, List.RepeaterCount);

  { as many as there can be }
  EXPECT_TRUE(List.AddRepeater(Automatic(1), TGridRepeatType.kInteger, kNoIndex - 20));
  EXPECT_EQ(2, List.RepeaterCount);
  EXPECT_EQ(kNoIndex - 12, List.TrackCountWithoutAutoRepeat);
  EXPECT_EQ(kNoIndex - 20, List.RepeatCount(1, 4));
  EXPECT_EQ(1, List.RepeatSize(1));
  EXPECT_FALSE(List.HasAutoRepeater);

  { too many }
  EXPECT_FALSE(List.AddRepeater(Automatic(5), TGridRepeatType.kInteger, 7));
  EXPECT_FALSE(List.AddRepeater(Automatic(7), TGridRepeatType.kInteger, 5));
  EXPECT_FALSE(List.AddRepeater(Automatic(31), TGridRepeatType.kAutoFill));
  EXPECT_EQ(2, List.RepeaterCount);

  { as often as there is room }
  EXPECT_TRUE(List.AddRepeater(Automatic(3), TGridRepeatType.kAutoFit));
  EXPECT_EQ(3, List.RepeaterCount);
  EXPECT_EQ(kNoIndex - 12, List.TrackCountWithoutAutoRepeat);
  EXPECT_EQ(4, List.RepeatCount(2, 4));
  EXPECT_EQ(3, List.RepeatSize(2));
  EXPECT_TRUE(List.HasAutoRepeater);

  { only one of them may be automatic }
  EXPECT_FALSE(List.AddRepeater(Automatic(3), TGridRepeatType.kAutoFill));
  EXPECT_EQ(3, List.RepeaterCount);
end;

{ the automatic part is repeated three times, so there are nine tracks }
procedure TestGridRangeBuilder;
var
  Explicit_: TGridTrackList;
  Builder: TGridRangeBuilder;
begin
  Explicit_ := TGridTrackList.Create;
  EXPECT_TRUE(Explicit_.AddRepeater(Automatic(2), TGridRepeatType.kInteger, 4));
  EXPECT_TRUE(Explicit_.AddRepeater(Automatic(3), TGridRepeatType.kAutoFill));
  Builder := TGridRangeBuilder.Create(Explicit_, TGridTrackList.Create, 3);
  EXPECT_EQ('0+8 8+9', RangesText(Builder.FinalizeRanges));
  Builder.Free;
end;

{ with auto-fit, tracks that nobody uses are collapsed }
procedure TestGridRangeBuilderCollapsed;
var
  Explicit_: TGridTrackList;
  Builder: TGridRangeBuilder;
begin
  Explicit_ := TGridTrackList.Create;
  EXPECT_TRUE(Explicit_.AddRepeater(Automatic(2), TGridRepeatType.kInteger, 4));
  EXPECT_TRUE(Explicit_.AddRepeater(Automatic(3), TGridRepeatType.kAutoFit));
  EXPECT_TRUE(Explicit_.AddRepeater(Automatic(3), TGridRepeatType.kInteger, 7));
  Builder := TGridRangeBuilder.Create(Explicit_, TGridTrackList.Create, 3);
  EXPECT_EQ('0+8 8+9c 17+21', RangesText(Builder.FinalizeRanges));
  Builder.Free;
end;

{ items that reach beyond the described tracks }
procedure TestGridRangeBuilderImplicit;
var
  Explicit_, Implicit_: TGridTrackList;
  Builder: TGridRangeBuilder;
  Start1, End1, Start2, End2: LongInt;
begin
  Explicit_ := TGridTrackList.Create;
  EXPECT_TRUE(Explicit_.AddRepeater(Automatic(2), TGridRepeatType.kInteger, 4));
  EXPECT_TRUE(Explicit_.AddRepeater(Automatic(3), TGridRepeatType.kInteger, 3));
  EXPECT_TRUE(Explicit_.AddRepeater(Automatic(3), TGridRepeatType.kInteger, 7));
  Implicit_ := TGridTrackList.Create;
  EXPECT_TRUE(Implicit_.AddRepeater(Automatic(8), TGridRepeatType.kInteger, 2));
  Builder := TGridRangeBuilder.Create(Explicit_, Implicit_, 3);
  { an item from line 3 over 40 tracks: the ranges are cut at its ends }
  Builder.EnsureTrackCoverage(3, 40, @Start1, @End1);
  { the same again changes nothing }
  Builder.EnsureTrackCoverage(3, 40, @Start2, @End2);
  EXPECT_EQ('0+3 3+5 8+9 17+21 38+5i', RangesText(Builder.FinalizeRanges));
  { the first and the last range of the item }
  EXPECT_EQ(1, Start1);
  EXPECT_EQ(4, End1);
  EXPECT_EQ(1, Start2);
  EXPECT_EQ(4, End2);
  Builder.Free;
end;

{ what cannot be known is made automatic when the set is made }
procedure TestGridSetTrackSizeNormalization;

  { with a size that is known, and with one that is not }
  procedure Expect(const Definition, Definite, Indefinite: TGridTrackSize);
  begin
    EXPECT_TRUE(TGridSet.Create(1, Definition, False).TrackSize = Definite, SizeText(Definition));
    EXPECT_TRUE(TGridSet.Create(1, Definition, True).TrackSize = Indefinite, SizeText(Definition));
  end;

  function Size(const Min, Max: TLength): TGridTrackSize;
  begin
    Result := TGridTrackSize.Create(Min, Max);
  end;

var
  Auto, Min, Max: TLength;
begin
  Auto := TLength.Create(TLengthType.kAuto);
  Min := TLength.Create(TLengthType.kMinContent);
  Max := TLength.Create(TLengthType.kMaxContent);
  Expect(TGridTrackSize.Create(Auto), Size(Auto, Auto), Size(Auto, Auto));
  { percent of what is not known }
  Expect(TGridTrackSize.Create(TLength.FromPercent(10)), Size(TLength.FromPercent(10), TLength.FromPercent(10)),
    Size(Auto, Auto));
  Expect(Size(Fixed(50), TLength.FromPercent(20)), Size(Fixed(50), TLength.FromPercent(20)), Size(Fixed(50), Auto));
  Expect(TGridTrackSize.Create(Min), Size(Min, Min), Size(Min, Min));
  Expect(TGridTrackSize.Create(Max), Size(Max, Max), Size(Max, Max));
  { a flexible track has no smallest size }
  Expect(Size(TLength.FromFlex(1), TLength.FromFlex(3)), Size(Auto, TLength.FromFlex(3)),
    Size(Auto, TLength.FromFlex(3)));
  { at most 40%, or as much as is in it }
  Expect(TGridTrackSize.Create(TLength.FromPercent(40), TGridTrackSizeType.kFitContent),
    TGridTrackSize.Create(TLength.FromPercent(40), TGridTrackSizeType.kFitContent), Size(Auto, Max));
end;

{ the sets of all ranges of Builder }
function BuildSets(Builder: TGridRangeBuilder; Explicit_, Implicit_: TGridTrackList; out Ranges: TGridRanges):
  TGridSizingTrackCollection;
begin
  Ranges := Builder.FinalizeRanges;
  Result := TGridSizingTrackCollection.Create(Ranges);
  Result.BuildSets(Explicit_, Implicit_, LayoutUnit(0), LayoutUnit(0));
end;

{ many repeated parts with all tracks different, so each is a set of its own }
procedure TestGridSizingTrackCollectionSetIterator;
const
  kSetCounts: array [0 .. 5] of LongInt = (2, 5, 3, 11, 13, 7);
var
  Explicit_, Implicit_: TGridTrackList;
  TrackSizes: TGridTrackSizes;
  Builder: TGridRangeBuilder;
  Tracks: TGridSizingTrackCollection;
  Ranges: TGridRanges;
  I, J, Count: LongInt;
  Expected: string;
begin
  Explicit_ := TGridTrackList.Create;
  Implicit_ := TGridTrackList.Create;
  Count := 0;
  for I := 0 to High(kSetCounts) do
  begin
    TrackSizes := nil;
    SetLength(TrackSizes, kSetCounts[I]);
    for J := 0 to High(TrackSizes) do
    begin
      { each with another number, so that they can be told apart }
      TrackSizes[J] := TGridTrackSize.Create(TLength.FromFlex(Count));
      Inc(Count);
    end;
    EXPECT_TRUE(Explicit_.AddRepeater(TrackSizes));
  end;
  Builder := TGridRangeBuilder.Create(Explicit_, Implicit_, 0);
  Tracks := BuildSets(Builder, Explicit_, Implicit_, Ranges);
  EXPECT_EQ('0+2 2+5 7+3 10+11 21+13 34+7', RangesText(Ranges));
  EXPECT_EQ(Count, Tracks.SetCount);
  Count := 0;
  for I := 0 to High(Ranges) do
  begin
    Expected := '';
    for J := 1 to kSetCounts[I] do
    begin
      Expected := Expected + ' auto/' + Count.ToString + 'fr*1';
      Inc(Count);
    end;
    EXPECT_EQ(Trim(Expected), SetsText(Tracks, I));
  end;
  Builder.Free;
end;

{ sets for tracks that the page describes }
procedure TestGridSizingTrackCollectionExplicitTracks;
var
  Explicit_, Implicit_: TGridTrackList;
  Builder: TGridRangeBuilder;
  Tracks: TGridSizingTrackCollection;
  Ranges: TGridRanges;
  Starts, Ends: array [0 .. 3] of LongInt;
begin
  Explicit_ := TGridTrackList.Create;
  Implicit_ := TGridTrackList.Create;
  EXPECT_TRUE(Explicit_.AddRepeater(Sizes([Fixed(1), Fixed(2), Fixed(3)]), TGridRepeatType.kInteger, 3));
  EXPECT_TRUE(Explicit_.AddRepeater(Sizes([Fixed(4), Fixed(5)]), TGridRepeatType.kAutoFit));
  Builder := TGridRangeBuilder.Create(Explicit_, Implicit_, 5);
  { where items lie }
  Builder.EnsureTrackCoverage(2, 4, @Starts[0], @Ends[0]);
  Builder.EnsureTrackCoverage(12, 4, @Starts[1], @Ends[1]);
  Builder.EnsureTrackCoverage(17, 3, @Starts[2], @Ends[2]);
  Builder.EnsureTrackCoverage(22, 5, @Starts[3], @Ends[3]);
  Tracks := BuildSets(Builder, Explicit_, Implicit_, Ranges);
  { the ranges of the four items }
  EXPECT_EQ(1, Starts[0]);
  EXPECT_EQ(1, Ends[0]);
  EXPECT_EQ(4, Starts[1]);
  EXPECT_EQ(4, Ends[1]);
  EXPECT_EQ(6, Starts[2]);
  EXPECT_EQ(7, Ends[2]);
  EXPECT_EQ(9, Starts[3]);
  EXPECT_EQ(9, Ends[3]);
  { collapsed tracks and those that nobody described are ranges of their own }
  EXPECT_EQ('0+2 2+4 6+3 9+3c 12+4 16+1c 17+2 19+1i 20+2i 22+5i', RangesText(Ranges));
  { tracks of the same size are one set, even if they are not side by side }
  EXPECT_EQ('1*1 2*1', SetsText(Tracks, 0));
  EXPECT_EQ('3*2 1*1 2*1', SetsText(Tracks, 1));
  EXPECT_EQ('1*1 2*1 3*1', SetsText(Tracks, 2));
  { what is collapsed has no sets }
  EXPECT_EQ('', SetsText(Tracks, 3));
  EXPECT_EQ('5*2 4*2', SetsText(Tracks, 4));
  EXPECT_EQ('', SetsText(Tracks, 5));
  EXPECT_EQ('4*1 5*1', SetsText(Tracks, 6));
  EXPECT_EQ('auto*1', SetsText(Tracks, 7));
  EXPECT_EQ('auto*2', SetsText(Tracks, 8));
  EXPECT_EQ('auto*5', SetsText(Tracks, 9));
  Builder.Free;
end;

{ the pattern for tracks that nobody described is repeated }
procedure TestGridSizingTrackCollectionImplicitTracks;
var
  Explicit_, Implicit_: TGridTrackList;
  Builder: TGridRangeBuilder;
  Tracks: TGridSizingTrackCollection;
  Ranges: TGridRanges;
  Start1, End1, Start2, End2: LongInt;
begin
  Explicit_ := TGridTrackList.Create;
  EXPECT_TRUE(Explicit_.AddRepeater(Sizes([Fixed(1), Fixed(2), Fixed(3), Fixed(4)])));
  Implicit_ := TGridTrackList.Create;
  EXPECT_TRUE(Implicit_.AddRepeater(Sizes([Fixed(5), Fixed(6), Fixed(7)])));
  Builder := TGridRangeBuilder.Create(Explicit_, Implicit_, 0);
  Builder.EnsureTrackCoverage(2, 13, @Start1, @End1);
  Builder.EnsureTrackCoverage(23, 2, @Start2, @End2);
  Tracks := BuildSets(Builder, Explicit_, Implicit_, Ranges);
  EXPECT_EQ(1, Start1);
  EXPECT_EQ(2, End1);
  EXPECT_EQ(4, Start2);
  EXPECT_EQ(4, End2);
  EXPECT_EQ('0+2 2+2 4+11i 15+8i 23+2i', RangesText(Ranges));
  EXPECT_EQ('1*1 2*1', SetsText(Tracks, 0));
  EXPECT_EQ('3*1 4*1', SetsText(Tracks, 1));
  { it starts with the first of the three, and goes on where the last range ended }
  EXPECT_EQ('5*4 6*4 7*3', SetsText(Tracks, 2));
  EXPECT_EQ('7*3 5*3 6*2', SetsText(Tracks, 3));
  EXPECT_EQ('6*1 7*1', SetsText(Tracks, 4));
  Builder.Free;
end;

{ which ranges hold tracks that depend on their content, or that are flexible }
procedure TestGridSizingTrackCollectionIntrinsicAndFlexTracks;
const
  kHasFlexible: array [0 .. 4] of Boolean = (False, True, True, False, False);
  kHasIntrinsic: array [0 .. 4] of Boolean = (True, True, True, False, True);
var
  Explicit_, Implicit_: TGridTrackList;
  Builder: TGridRangeBuilder;
  Tracks: TGridSizingTrackCollection;
  Ranges: TGridRanges;
  I, Start1, End1, Start2, End2: LongInt;
begin
  Explicit_ := TGridTrackList.Create;
  Implicit_ := TGridTrackList.Create;
  EXPECT_TRUE(Explicit_.AddRepeater(Sizes([TLength.Create(TLengthType.kMinContent), TLength.FromFlex(1), Fixed(2),
    Fixed(3)]), TGridRepeatType.kInteger, 2));
  Builder := TGridRangeBuilder.Create(Explicit_, Implicit_, 0);
  Builder.EnsureTrackCoverage(1, 2, @Start1, @End1);
  Builder.EnsureTrackCoverage(7, 4, @Start2, @End2);
  Tracks := BuildSets(Builder, Explicit_, Implicit_, Ranges);
  EXPECT_EQ(1, Start1);
  EXPECT_EQ(1, End1);
  EXPECT_EQ(3, Start2);
  EXPECT_EQ(4, End2);
  EXPECT_EQ('0+1 1+2 3+4 7+1 8+3i', RangesText(Ranges));
  EXPECT_EQ('min*1', SetsText(Tracks, 0));
  EXPECT_EQ('auto/1fr*1 2*1', SetsText(Tracks, 1));
  EXPECT_EQ('3*1 min*1 auto/1fr*1 2*1', SetsText(Tracks, 2));
  EXPECT_EQ('3*1', SetsText(Tracks, 3));
  EXPECT_EQ('auto*3', SetsText(Tracks, 4));
  for I := 0 to High(kHasFlexible) do
  begin
    EXPECT_EQ(kHasFlexible[I], TTrackSpanProperty.kHasFlexibleTrack in Tracks.RangeProperties(I));
    EXPECT_EQ(kHasIntrinsic[I], TTrackSpanProperty.kHasIntrinsicTrack in Tracks.RangeProperties(I));
  end;
  Builder.Free;
end;

procedure RegisterTests;
begin
  TEST('GridTrackCollectionTest', 'TestRangeIndexFromGridLine', TestRangeIndexFromGridLine);
  TEST('GridTrackCollectionTest', 'TestGridTrackList', TestGridTrackList);
  TEST('GridTrackCollectionTest', 'TestGridRangeBuilder', TestGridRangeBuilder);
  TEST('GridTrackCollectionTest', 'TestGridRangeBuilderCollapsed', TestGridRangeBuilderCollapsed);
  TEST('GridTrackCollectionTest', 'TestGridRangeBuilderImplicit', TestGridRangeBuilderImplicit);
  TEST('GridTrackCollectionTest', 'TestGridSetTrackSizeNormalization', TestGridSetTrackSizeNormalization);
  TEST('GridTrackCollectionTest', 'TestGridSizingTrackCollectionSetIterator',
    TestGridSizingTrackCollectionSetIterator);
  TEST('GridTrackCollectionTest', 'TestGridSizingTrackCollectionExplicitTracks',
    TestGridSizingTrackCollectionExplicitTracks);
  TEST('GridTrackCollectionTest', 'TestGridSizingTrackCollectionImplicitTracks',
    TestGridSizingTrackCollectionImplicitTracks);
  TEST('GridTrackCollectionTest', 'TestGridSizingTrackCollectionIntrinsicAndFlexTracks',
    TestGridSizingTrackCollectionIntrinsicAndFlexTracks);
end;

end.
