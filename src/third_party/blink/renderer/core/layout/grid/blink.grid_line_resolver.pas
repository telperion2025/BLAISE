{ blink.grid_line_resolver - from grid-column-start and the like to lines of the grid, by number and by name. After
  Chromium 150's third_party/blink/renderer/core/layout/grid/grid_line_resolver.* and grid_named_line_collection.*.
  Copyright 2022 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.grid_line_resolver;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.computed_style, blink.grid_area, blink.grid_track_list;

type
  TGridLineResolver = class(TGarbageCollected)
  private
    { what the style says of tracks and areas }
    FTemplate: TGridTemplate;
    { of repeat(auto-fill) in both directions }
    FAutoRepetitions: array [TGridTrackDirection] of LongInt;
    { kNoIndex where the grid has tracks of its own }
    FSubgridSpanSize: array [TGridTrackDirection] of LongInt;
    { with those of the grid around it }
    FMergedExplicit, FMergedImplicit: array [TGridTrackDirection] of TNamedGridLines;
    { those of the parent as far as they are in the subgrid, and its own }
    FMergedAreas: TNamedGridAreas;
    FHasMergedAreas: Boolean;
    { adds the names of lines that the parent has }
    procedure MergeLines(Direction, DirectionInParent: TGridTrackDirection; Parent: TGridLineResolver;
      const Span: TGridSpan; IsOpposite: Boolean);
    procedure MergeAreas(const ParentAreas: TNamedGridAreas; const SubgridArea: TGridArea; IsParallel: Boolean);
    function IsSubgridded(Direction: TGridTrackDirection): Boolean;
    { a name with a number, such as foo 2 }
    function ResolveNamedPosition(const Position: TGridPosition; Direction: TGridTrackDirection): LongInt;
    { any line that does not depend on the other side }
    function ResolvePosition(const Position: TGridPosition; Direction: TGridTrackDirection; IsStart: Boolean): LongInt;
    { auto or span: so many lines from the other side }
    function ResolveAgainstOpposite(OppositeLine: LongInt; const Position: TGridPosition;
      Direction: TGridTrackDirection; IsStart: Boolean): TGridSpan;
  public
    constructor Create(Template: TGridTemplate; ColumnAutoRepetitions, RowAutoRepetitions: LongInt);
    { SubgridArea: indefinite in the direction in which it has tracks of its own }
    constructor CreateForSubgrid(Template: TGridTemplate; Parent: TGridLineResolver; const SubgridArea: TGridArea;
      ColumnAutoRepetitions, RowAutoRepetitions: LongInt);
    procedure Trace(Visitor: TVisitor); override;
    { do both give the same lines? }
    function IsSame(Other: TGridLineResolver): Boolean;
    { tracks from the template and the areas }
    function ExplicitGridTrackCount(Direction: TGridTrackDirection): LongInt;
    { how often the repetition is there, and how many tracks that makes }
    function AutoRepetitions(Direction: TGridTrackDirection): LongInt;
    function AutoRepeatTrackCount(Direction: TGridTrackDirection): LongInt;
    function SubgridSpanSize(Direction: TGridTrackDirection): LongInt;
    function HasStandaloneAxis(Direction: TGridTrackDirection): Boolean;
    { from grid-column and grid-row, with no line below 0 made good yet }
    function ResolveGridPositionsFromStyle(ItemStyle: TComputedStyle; Direction: TGridTrackDirection): TGridSpan;
    { nil if there are none }
    function ImplicitNamedLines(Direction: TGridTrackDirection): TNamedGridLines;
    function ExplicitNamedLines(Direction: TGridTrackDirection): TNamedGridLines;
    function NamedAreas: TNamedGridAreas;
    property Template: TGridTemplate read FTemplate;
  end;

implementation

uses
  Math, blink.writing_mode, blink.layout_style;

type
  { the lines of one name }
  TNamedLineCollection = record
  private
    { those written in the template, those in its automatic repetition, and those of areas }
    FNamed, FAutoRepeatNamed, FImplicit: TGridLines;
    FIsStandalone: Boolean;
    { where the repetition is, and how long }
    FInsertionPoint, FLastLine, FAutoRepeatTotalTracks, FAutoRepeatListLength: LongInt;
    { written by the page, and not from an area }
    function HasExplicitLines: Boolean;
    { a subgrid without room for its automatic repetition }
    function HasCollapsedAutoRepeat: Boolean;
    function FirstExplicitPosition: LongInt;
  public
    constructor Create(Resolver: TGridLineResolver; const Name: UnicodeString; Direction: TGridTrackDirection);
    function HasLines: Boolean;
    { has that line the name? }
    function Contains(Line: LongInt): Boolean;
    function FirstPosition: LongInt;
  end;

constructor TNamedLineCollection.Create(Resolver: TGridLineResolver; const Name: UnicodeString;
  Direction: TGridTrackDirection);
var
  Tracks: TComputedGridTrackList;
  Implicit: TNamedGridLines;
begin
  Tracks := Resolver.Template.TemplateTracks[Direction];
  FNamed := nil;
  FAutoRepeatNamed := nil;
  FImplicit := nil;
  { the last line of the template }
  FLastLine := Resolver.ExplicitGridTrackCount(Direction);
  FAutoRepeatTotalTracks := Resolver.AutoRepeatTrackCount(Direction);
  FIsStandalone := not Tracks.IsSubgridded;
  { in a subgrid only its merged names count }
  if FIsStandalone or Resolver.IsSubgridded(Direction) then
  begin
    FNamed := Resolver.ExplicitNamedLines(Direction).Find(Name);
    FAutoRepeatNamed := Tracks.AutoRepeatNamedLines.Find(Name);
  end;
  Implicit := Resolver.ImplicitNamedLines(Direction);
  if Implicit <> nil then
    FImplicit := Implicit.Find(Name);
  FInsertionPoint := Tracks.AutoRepeatInsertionPoint;
  FAutoRepeatListLength := Tracks.Tracks.AutoRepeatTrackCount;
  { the template is one line longer than what is there }
  if HasCollapsedAutoRepeat then
    Inc(FLastLine);
end;

function TNamedLineCollection.HasExplicitLines: Boolean;
begin
  Result := (FNamed <> nil) or (FAutoRepeatNamed <> nil);
end;

function TNamedLineCollection.HasCollapsedAutoRepeat: Boolean;
begin
  Result := not FIsStandalone and (FAutoRepeatListLength > 0) and (FAutoRepeatTotalTracks = 0);
end;

function TNamedLineCollection.HasLines: Boolean;
begin
  Result := HasExplicitLines or (FImplicit <> nil);
end;

function TNamedLineCollection.Contains(Line: LongInt): Boolean;

  function IsIn(const Lines: TGridLines; Wanted: LongInt): Boolean;
  var
    I: SizeInt;
  begin
    for I := 0 to High(Lines) do
      if Lines[I] = Wanted then
        Exit(True);
    Result := False;
  end;

var
  InRepetition: LongInt;
begin
  Assert(HasLines);
  { lines after the last have no name here }
  if Line > FLastLine then
    Exit(False);
  if HasCollapsedAutoRepeat and (Line >= FInsertionPoint) then
    Inc(Line);
  { areas give lines as they are }
  if IsIn(FImplicit, Line) then
    Exit(True);
  { before the repetition, the number in the template is right }
  if (FAutoRepeatListLength = 0) or HasCollapsedAutoRepeat or (Line < FInsertionPoint) then
    Exit(IsIn(FNamed, Line));
  { after it, the lines are further on than in the template }
  if Line > FInsertionPoint + FAutoRepeatTotalTracks then
    Exit(IsIn(FNamed, Line - (FAutoRepeatTotalTracks - 1)));
  if FAutoRepeatTotalTracks = 0 then
    Exit(False);
  { at both ends of the repetition two lists of names meet }
  if Line = FInsertionPoint then
    Exit(IsIn(FNamed, Line) or IsIn(FAutoRepeatNamed, 0));
  if Line = FInsertionPoint + FAutoRepeatTotalTracks then
    Exit(IsIn(FAutoRepeatNamed, FAutoRepeatListLength) or IsIn(FNamed, FInsertionPoint + 1));
  InRepetition := (Line - FInsertionPoint) mod FAutoRepeatListLength;
  { the end of one repetition is the beginning of the next }
  Result := ((InRepetition = 0) and IsIn(FAutoRepeatNamed, FAutoRepeatListLength)) or
    IsIn(FAutoRepeatNamed, InRepetition);
end;

function TNamedLineCollection.FirstExplicitPosition: LongInt;
begin
  Assert(HasExplicitLines);
  { a line before the repetition is the first }
  if (FIsStandalone and (FAutoRepeatListLength = 0)) or ((FNamed <> nil) and (FNamed[0] <= FInsertionPoint)) then
    Exit(FNamed[0]);
  { then one within it }
  if FAutoRepeatNamed <> nil then
    Exit(FAutoRepeatNamed[0] + FInsertionPoint);
  Result := FNamed[0] + Max(FAutoRepeatTotalTracks - 1, 0);
end;

function TNamedLineCollection.FirstPosition: LongInt;
begin
  if FImplicit = nil then
    Exit(FirstExplicitPosition);
  Result := FImplicit[0];
  if HasExplicitLines then
    Result := Min(Result, FirstExplicitPosition);
end;

{ --- TGridLineResolver --- }

constructor TGridLineResolver.Create(Template: TGridTemplate; ColumnAutoRepetitions, RowAutoRepetitions: LongInt);
begin
  inherited Create;
  { kNoIndex: not a subgrid }
  FTemplate := Template;
  FAutoRepetitions[TGridTrackDirection.kForColumns] := ColumnAutoRepetitions;
  FAutoRepetitions[TGridTrackDirection.kForRows] := RowAutoRepetitions;
  FSubgridSpanSize[TGridTrackDirection.kForColumns] := kNoIndex;
  FSubgridSpanSize[TGridTrackDirection.kForRows] := kNoIndex;
end;

constructor TGridLineResolver.CreateForSubgrid(Template: TGridTemplate; Parent: TGridLineResolver;
  const SubgridArea: TGridArea; ColumnAutoRepetitions, RowAutoRepetitions: LongInt);
var
  Direction, InParent: TGridTrackDirection;
  Style, ParentStyle: TComputedStyle;
  Span: TGridSpan;
  Areas: TNamedGridAreas;
  IsOpposite, IsParallel: Boolean;
  I: SizeInt;
begin
  Create(Template, ColumnAutoRepetitions, RowAutoRepetitions);
  { a subgrid may run another way than its parent }
  Style := Template.Style;
  ParentStyle := Parent.FTemplate.Style;
  IsOpposite := Style.GetDirection <> ParentStyle.GetDirection;
  IsParallel := IsParallelWritingMode(Style.GetWritingMode, ParentStyle.GetWritingMode);
  for Direction := Low(Direction) to High(Direction) do
  begin
    { begins with its own names }
    FMergedExplicit[Direction] := Template.TemplateTracks[Direction].NamedLines.Copy;
    Span := SubgridArea.Span(Direction = TGridTrackDirection.kForColumns);
    { it has its own tracks here }
    if not Span.IsTranslatedDefinite then
      Continue;
    FSubgridSpanSize[Direction] := Span.SpanSize;
    { its columns may be rows of the parent }
    if IsParallel then
      InParent := Direction
    else
      InParent := OtherDirection(Direction);
    MergeLines(Direction, InParent, Parent, Span, IsOpposite);
  end;
  { its own areas, cut off at its edges }
  if Template.Areas <> nil then
  begin
    FHasMergedAreas := True;
    FMergedAreas := Copy(Template.Areas.Areas);
    for I := 0 to High(FMergedAreas) do
    begin
      if SubgridArea.Columns.IsTranslatedDefinite then
        FMergedAreas[I].Area.Columns.Intersect(0, SubgridArea.Columns.SpanSize);
      if SubgridArea.Rows.IsTranslatedDefinite then
        FMergedAreas[I].Area.Rows.Intersect(0, SubgridArea.Rows.SpanSize);
    end;
  end;
  { then those of the parent }
  Areas := Parent.NamedAreas;
  if Areas <> nil then
  begin
    FHasMergedAreas := True;
    MergeAreas(Areas, SubgridArea, IsParallel);
  end;
  { areas give names to the lines around them }
  if FHasMergedAreas then
    for Direction := Low(Direction) to High(Direction) do
      if FSubgridSpanSize[Direction] <> kNoIndex then
        FMergedImplicit[Direction] := ImplicitNamedLinesOfAreas(FMergedAreas, Direction);
end;

procedure TGridLineResolver.MergeLines(Direction, DirectionInParent: TGridTrackDirection; Parent: TGridLineResolver;
  const Span: TGridSpan; IsOpposite: Boolean);
var
  Map: TNamedGridLines;

  { from the number in the parent to that in the subgrid }
  procedure AddLine(var Lines: TGridLines; Line: LongInt);
  begin
    if not Span.Contains(Line) then
      Exit;
    { counted from the other end }
    if IsOpposite then
      Line := Span.EndLine - Line
    else
      Line := Line - Span.StartLine;
    Insert(Line, Lines, Length(Lines));
  end;

  { all names of the parent }
  procedure MergeWithParent(Lines: TNamedGridLines);
  var
    Name: UnicodeString;
    OfParent, Merged: TGridLines;
    I: SizeInt;
  begin
    for Name in Lines.Names do
    begin
      Merged := nil;
      OfParent := Lines.Find(Name);
      for I := 0 to High(OfParent) do
        AddLine(Merged, OfParent[I]);
      { a name that both have is on all those lines }
      if Map.Contains(Name) then
      begin
        Merged := Concat(Merged, Map.Find(Name));
        SortLines(Merged, True);
      end;
      if Merged <> nil then
        Map.SetLines(Name, Merged);
    end;
  end;

  { the names in the automatic repetition of the parent, once for each repetition }
  procedure ExpandAutoRepeat(Tracks: TComputedGridTrackList; Repetitions: LongInt; IsNested: Boolean);
  var
    Name: UnicodeString;
    Lines, Merged: TGridLines;
    TrackCount, TotalTracks, I, J: LongInt;
    K: SizeInt;
  begin
    TrackCount := Tracks.Tracks.AutoRepeatTrackCount;
    TotalTracks := TrackCount * Repetitions;
    if TotalTracks = 0 then
      Exit;
    { lines after the repetition move on. In a nested one that is done already }
    if not IsNested then
      for Name in Map.Names do
      begin
        Merged := nil;
        Lines := Map.Find(Name);
        for K := 0 to High(Lines) do
          if (Lines[K] >= Tracks.AutoRepeatInsertionPoint) and Span.Contains(Lines[K] + TotalTracks) then
            Insert(Lines[K] + TotalTracks, Merged, Length(Merged));
        Map.SetLines(Name, Merged);
      end;
    { the names within the repetition itself }
    for Name in Tracks.AutoRepeatNamedLines.Names do
    begin
      Merged := nil;
      Lines := Tracks.AutoRepeatNamedLines.Find(Name);
      for K := 0 to High(Lines) do
      begin
        { once for each time }
        for I := 0 to Repetitions - 1 do
          for J := 0 to TrackCount - 1 do
            AddLine(Merged, Tracks.AutoRepeatInsertionPoint + Lines[K] + I + J);
        if Map.Contains(Name) then
        begin
          Merged := Concat(Merged, Map.Find(Name));
          SortLines(Merged);
        end;
        if Merged <> nil then
          Map.SetLines(Name, Copy(Merged));
      end;
    end;
  end;

begin
  Map := FMergedExplicit[Direction];
  MergeWithParent(Parent.ExplicitNamedLines(DirectionInParent));
  ExpandAutoRepeat(Parent.FTemplate.TemplateTracks[DirectionInParent], Parent.FAutoRepetitions[DirectionInParent],
    Parent.IsSubgridded(DirectionInParent));
end;

procedure TGridLineResolver.MergeAreas(const ParentAreas: TNamedGridAreas; const SubgridArea: TGridArea;
  IsParallel: Boolean);

  { as in Chromium, the smaller of the two ends }
  procedure MergeSpan(var Span: TGridSpan; const Existing: TGridSpan);
  begin
    Span := TGridSpan.TranslatedDefinite(Min(Span.StartLine, Existing.StartLine), Span.EndLine);
    Span := TGridSpan.TranslatedDefinite(Span.StartLine, Min(Span.EndLine, Existing.EndLine));
  end;

  procedure MoveIntoSubgrid(var Span: TGridSpan; const Subgrid: TGridSpan);
  begin
    Span.Intersect(Subgrid.StartLine, Subgrid.EndLine);
    Span.Translate(-Subgrid.StartLine);
  end;

var
  Item: TNamedGridArea;
  I, Place: SizeInt;
  HasColumns, HasRows: Boolean;
begin
  { only in the directions in which the lines come from the parent }
  HasColumns := SubgridArea.Columns.IsTranslatedDefinite;
  HasRows := SubgridArea.Rows.IsTranslatedDefinite;
  for I := 0 to High(ParentAreas) do
  begin
    Item := ParentAreas[I];
    { as the subgrid sees it }
    if not IsParallel then
      Item.Area.Transpose;
    { it has nothing to do with this subgrid }
    if not (HasRows and SubgridArea.Rows.Intersects(Item.Area.Rows)) and
      not (HasColumns and SubgridArea.Columns.Intersects(Item.Area.Columns)) then
      Continue;
    if HasRows then
      MoveIntoSubgrid(Item.Area.Rows, SubgridArea.Rows);
    if HasColumns then
      MoveIntoSubgrid(Item.Area.Columns, SubgridArea.Columns);
    { is there one with that name? }
    Place := 0;
    while (Place < Length(FMergedAreas)) and (FMergedAreas[Place].Name <> Item.Name) do
      Inc(Place);
    if Place = Length(FMergedAreas) then
      Insert(Item, FMergedAreas, Place)
    else
    begin
      if HasRows then
        MergeSpan(Item.Area.Rows, FMergedAreas[Place].Area.Rows);
      if HasColumns then
        MergeSpan(Item.Area.Columns, FMergedAreas[Place].Area.Columns);
      FMergedAreas[Place] := Item;
    end;
  end;
end;

procedure TGridLineResolver.Trace(Visitor: TVisitor);
var
  Direction: TGridTrackDirection;
begin
  Visitor.Trace(FTemplate);
  for Direction := Low(Direction) to High(Direction) do
  begin
    Visitor.Trace(FMergedExplicit[Direction]);
    Visitor.Trace(FMergedImplicit[Direction]);
  end;
end;

{ the template need not be compared, as a new one makes all be forgotten }
function TGridLineResolver.IsSame(Other: TGridLineResolver): Boolean;
var
  Direction: TGridTrackDirection;
begin
  Result := True;
  for Direction := Low(Direction) to High(Direction) do
    Result := Result and (FAutoRepetitions[Direction] = Other.FAutoRepetitions[Direction]) and
      (FSubgridSpanSize[Direction] = Other.FSubgridSpanSize[Direction]);
end;

function TGridLineResolver.IsSubgridded(Direction: TGridTrackDirection): Boolean;
begin
  Result := FMergedExplicit[Direction] <> nil;
end;

function TGridLineResolver.ExplicitGridTrackCount(Direction: TGridTrackDirection): LongInt;
begin
  { a subgrid has as many as it spans }
  if FSubgridSpanSize[Direction] <> kNoIndex then
    Exit(FSubgridSpanSize[Direction]);
  { the template, or the areas if they are more }
  Result := FTemplate.TemplateTracks[Direction].Tracks.TrackCountWithoutAutoRepeat + AutoRepeatTrackCount(Direction);
  if FTemplate.Areas <> nil then
    if Direction = TGridTrackDirection.kForColumns then
      Result := Max(Result, FTemplate.Areas.ColumnCount)
    else
      Result := Max(Result, FTemplate.Areas.RowCount);
  { more would only be a way to use up memory }
  Result := Min(Result, kGridMaxTracks);
end;

function TGridLineResolver.AutoRepetitions(Direction: TGridTrackDirection): LongInt;
begin
  Result := FAutoRepetitions[Direction];
end;

function TGridLineResolver.AutoRepeatTrackCount(Direction: TGridTrackDirection): LongInt;
begin
  Result := FAutoRepetitions[Direction] * FTemplate.TemplateTracks[Direction].Tracks.AutoRepeatTrackCount;
end;

function TGridLineResolver.SubgridSpanSize(Direction: TGridTrackDirection): LongInt;
begin
  Result := FSubgridSpanSize[Direction];
end;

function TGridLineResolver.HasStandaloneAxis(Direction: TGridTrackDirection): Boolean;
begin
  Result := FSubgridSpanSize[Direction] = kNoIndex;
end;

function TGridLineResolver.ImplicitNamedLines(Direction: TGridTrackDirection): TNamedGridLines;
begin
  Result := FMergedImplicit[Direction];
  { without areas of a parent those of the template }
  if (Result = nil) and (FTemplate.Areas <> nil) then
    if Direction = TGridTrackDirection.kForColumns then
      Result := FTemplate.Areas.ColumnLines
    else
      Result := FTemplate.Areas.RowLines;
end;

function TGridLineResolver.ExplicitNamedLines(Direction: TGridTrackDirection): TNamedGridLines;
begin
  Result := FMergedExplicit[Direction];
  { not merged: straight from the template }
  if Result = nil then
    Result := FTemplate.TemplateTracks[Direction].NamedLines;
end;

function TGridLineResolver.NamedAreas: TNamedGridAreas;
begin
  if FHasMergedAreas then
    Result := FMergedAreas
  else if FTemplate.Areas <> nil then
    Result := FTemplate.Areas.Areas
  else
    Result := nil;
end;

{ the Count-th line from Start on; after the last one all lines have the name }
function LookAhead(Start, Count, LastLine: LongInt; const Lines: TNamedLineCollection): LongInt;
begin
  Assert(Count > 0);
  Result := Max(Start, 0);
  if not Lines.HasLines then
    { all lines that have the name are after the last one }
    Exit(Max(Result, LastLine + 1) + Count - 1);
  while Count > 0 do
  begin
    { lines after the last count as if they had it }
    if (Result > LastLine) or Lines.Contains(Result) then
      Dec(Count);
    Inc(Result);
  end;
  Dec(Result);
end;

{ the same backwards, where all before the first have the name }
function LookBack(End_, Count, LastLine: LongInt; const Lines: TNamedLineCollection): LongInt;
begin
  Assert(Count > 0);
  Result := Min(End_, LastLine);
  if not Lines.HasLines then
    Exit(Min(Result, -1) - Count + 1);
  while Count > 0 do
  begin
    if (Result < 0) or Lines.Contains(Result) then
      Dec(Count);
    Dec(Result);
  end;
  Inc(Result);
end;

function TGridLineResolver.ResolveNamedPosition(const Position: TGridPosition; Direction: TGridTrackDirection):
  LongInt;
var
  Lines: TNamedLineCollection;
  LastLine: LongInt;
begin
  Lines := TNamedLineCollection.Create(Self, Position.LineName, Direction);
  LastLine := ExplicitGridTrackCount(Direction);
  { positive numbers from the start, negative ones from the end }
  if Position.Number > 0 then
    Result := LookAhead(0, Position.Number, LastLine, Lines)
  else
    Result := LookBack(LastLine, -Position.Number, LastLine, Lines);
end;

function TGridLineResolver.ResolvePosition(const Position: TGridPosition; Direction: TGridTrackDirection;
  IsStart: Boolean): LongInt;
var
  Lines: TNamedLineCollection;
  Side: UnicodeString;
begin
  { a number, with or without a name }
  if Position.PositionType = TGridPositionType.kExplicit then
  begin
    Assert(Position.Number <> 0);
    if Position.LineName <> '' then
      Result := ResolveNamedPosition(Position, Direction)
    else if Position.Number > 0 then
      { lines are counted from 1 in CSS, and from 0 here }
      Result := Position.Number - 1
    else
      { -1 is the last line }
      Result := ExplicitGridTrackCount(Direction) + Position.Number + 1;
    Exit;
  end;
  Assert(Position.PositionType = TGridPositionType.kNamedArea);
  { foo on its own is the area foo: its side, or a line with just that name }
  if IsStart then
    Side := '-start'
  else
    Side := '-end';
  Lines := TNamedLineCollection.Create(Self, Position.LineName + Side, Direction);
  if not Lines.HasLines then
    Lines := TNamedLineCollection.Create(Self, Position.LineName, Direction);
  if Lines.HasLines then
    Result := Lines.FirstPosition
  else
    { all lines that are not there have the name }
    Result := ExplicitGridTrackCount(Direction) + 1;
end;

function TGridLineResolver.ResolveAgainstOpposite(OppositeLine: LongInt; const Position: TGridPosition;
  Direction: TGridTrackDirection; IsStart: Boolean): TGridSpan;
var
  Lines: TNamedLineCollection;
  Count, LastLine: LongInt;
begin
  { auto is one track }
  if Position.IsAuto then
    Count := 1
  else
    Count := Position.Number;
  { span with a name: until the name has come so often }
  if Position.IsSpan and (Position.LineName <> '') then
  begin
    LastLine := ExplicitGridTrackCount(Direction);
    Lines := TNamedLineCollection.Create(Self, Position.LineName, Direction);
    { the search begins at the next line, so there is at least one track }
    if IsStart then
      Result := TGridSpan.UntranslatedDefinite(LookBack(OppositeLine - 1, Count, LastLine, Lines), OppositeLine)
    else
      Result := TGridSpan.UntranslatedDefinite(OppositeLine, LookAhead(OppositeLine + 1, Count, LastLine, Lines));
  end
  else if IsStart then
    Result := TGridSpan.UntranslatedDefinite(OppositeLine - Count, OppositeLine)
  else
    Result := TGridSpan.UntranslatedDefinite(OppositeLine, OppositeLine + Count);
end;

function TGridLineResolver.ResolveGridPositionsFromStyle(ItemStyle: TComputedStyle; Direction: TGridTrackDirection):
  TGridSpan;
var
  Initial, Final: TGridPosition;
  StartLine, EndLine: LongInt;
begin
  Initial := GridTrackStart(ItemStyle, Direction);
  Final := GridTrackEnd(ItemStyle, Direction);
  { two spans: the one of the end is of no effect }
  if Initial.IsSpan and Final.IsSpan then
    Final.SetAuto;
  { nothing to look for a name from }
  if Initial.IsAuto and Final.IsSpan and (Final.LineName <> '') then
    Final.SetSpan(1);
  if Final.IsAuto and Initial.IsSpan and (Initial.LineName <> '') then
    Initial.SetSpan(1);

  { neither side has a line: it is placed later }
  if Initial.DependsOnOpposite and Final.DependsOnOpposite then
  begin
    if Initial.IsSpan then
      Result := TGridSpan.Indefinite(Initial.Number)
    else if Final.IsSpan then
      Result := TGridSpan.Indefinite(Final.Number)
    else
      Result := TGridSpan.Indefinite(1);
    Exit;
  end;
  { one side is known, the other is counted from it }
  if Initial.DependsOnOpposite then
    Exit(ResolveAgainstOpposite(ResolvePosition(Final, Direction, False), Initial, Direction, True));
  StartLine := ResolvePosition(Initial, Direction, True);
  if Final.DependsOnOpposite then
    Exit(ResolveAgainstOpposite(StartLine, Final, Direction, False));
  EndLine := ResolvePosition(Final, Direction, False);
  { the two ends in the wrong order are swapped }
  if EndLine < StartLine then
    Result := TGridSpan.UntranslatedDefinite(EndLine, StartLine)
  else if EndLine = StartLine then
    { the end at the start is as if it were not there }
    Result := TGridSpan.UntranslatedDefinite(StartLine, StartLine + 1)
  else
    Result := TGridSpan.UntranslatedDefinite(StartLine, EndLine);
end;

end.
