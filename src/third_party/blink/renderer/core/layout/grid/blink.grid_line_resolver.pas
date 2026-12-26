{ blink.grid_line_resolver - from grid-column-start and the like to lines of the grid, by number and by name. After
  Chromium 150's third_party/blink/renderer/core/layout/grid/grid_line_resolver.* and grid_named_line_collection.*.
  Copyright 2022 The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. }
unit blink.grid_line_resolver;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses
  blink.heap, blink.computed_style, blink.grid_area, blink.grid_track_list;

type
  TGridLineResolver = class(TGarbageCollected)
  private
    FTemplate: TGridTemplate;
    FAutoRepetitions: array [TGridTrackDirection] of LongInt;
    { kNoIndex where the grid has tracks of its own }
    FSubgridSpanSize: array [TGridTrackDirection] of LongInt;
    { with those of the grid around it }
    FMergedExplicit, FMergedImplicit: array [TGridTrackDirection] of TNamedGridLines;
    FMergedAreas: TNamedGridAreas;
    FHasMergedAreas: Boolean;
    procedure MergeLines(Direction, DirectionInParent: TGridTrackDirection; Parent: TGridLineResolver;
      const Span: TGridSpan; IsOpposite: Boolean);
    procedure MergeAreas(const ParentAreas: TNamedGridAreas; const SubgridArea: TGridArea; IsParallel: Boolean);
    function IsSubgridded(Direction: TGridTrackDirection): Boolean;
    function ResolveNamedPosition(const Position: TGridPosition; Direction: TGridTrackDirection): LongInt;
    function ResolvePosition(const Position: TGridPosition; Direction: TGridTrackDirection; IsStart: Boolean): LongInt;
    function ResolveAgainstOpposite(OppositeLine: LongInt; const Position: TGridPosition;
      Direction: TGridTrackDirection; IsStart: Boolean): TGridSpan;
  public
    constructor Create(Template: TGridTemplate; ColumnAutoRepetitions, RowAutoRepetitions: LongInt);
    { SubgridArea: indefinite in the direction in which it has tracks of its own }
    constructor CreateForSubgrid(Template: TGridTemplate; Parent: TGridLineResolver; const SubgridArea: TGridArea;
      ColumnAutoRepetitions, RowAutoRepetitions: LongInt);
    procedure Trace(Visitor: TVisitor); override;
    function IsSame(Other: TGridLineResolver): Boolean;
    function ExplicitGridTrackCount(Direction: TGridTrackDirection): LongInt;
    function AutoRepetitions(Direction: TGridTrackDirection): LongInt;
    function AutoRepeatTrackCount(Direction: TGridTrackDirection): LongInt;
    function SubgridSpanSize(Direction: TGridTrackDirection): LongInt;
    function HasStandaloneAxis(Direction: TGridTrackDirection): Boolean;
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
    FNamed, FAutoRepeatNamed, FImplicit: TGridLines;
    FIsStandalone: Boolean;
    FInsertionPoint, FLastLine, FAutoRepeatTotalTracks, FAutoRepeatListLength: LongInt;
    function HasExplicitLines: Boolean;
    function HasCollapsedAutoRepeat: Boolean;
    function FirstExplicitPosition: LongInt;
  public
    constructor Create(Resolver: TGridLineResolver; const Name: UnicodeString; Direction: TGridTrackDirection);
    function HasLines: Boolean;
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
  FLastLine := Resolver.ExplicitGridTrackCount(Direction);
  FAutoRepeatTotalTracks := Resolver.AutoRepeatTrackCount(Direction);
  FIsStandalone := not Tracks.IsSubgridded;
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
  if Line > FLastLine then
    Exit(False);
  if HasCollapsedAutoRepeat and (Line >= FInsertionPoint) then
    Inc(Line);
  if IsIn(FImplicit, Line) then
    Exit(True);
  if (FAutoRepeatListLength = 0) or HasCollapsedAutoRepeat or (Line < FInsertionPoint) then
    Exit(IsIn(FNamed, Line));
  if Line > FInsertionPoint + FAutoRepeatTotalTracks then
    Exit(IsIn(FNamed, Line - (FAutoRepeatTotalTracks - 1)));
  if FAutoRepeatTotalTracks = 0 then
    Exit(False);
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
  if (FIsStandalone and (FAutoRepeatListLength = 0)) or ((FNamed <> nil) and (FNamed[0] <= FInsertionPoint)) then
    Exit(FNamed[0]);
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
  Style := Template.Style;
  ParentStyle := Parent.FTemplate.Style;
  IsOpposite := Style.GetDirection <> ParentStyle.GetDirection;
  IsParallel := IsParallelWritingMode(Style.GetWritingMode, ParentStyle.GetWritingMode);
  for Direction := Low(Direction) to High(Direction) do
  begin
    FMergedExplicit[Direction] := Template.TemplateTracks[Direction].NamedLines.Copy;
    Span := SubgridArea.Span(Direction = TGridTrackDirection.kForColumns);
    if not Span.IsTranslatedDefinite then
      Continue;
    FSubgridSpanSize[Direction] := Span.SpanSize;
    if IsParallel then
      InParent := Direction
    else
      InParent := OtherDirection(Direction);
    MergeLines(Direction, InParent, Parent, Span, IsOpposite);
  end;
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
  Areas := Parent.NamedAreas;
  if Areas <> nil then
  begin
    FHasMergedAreas := True;
    MergeAreas(Areas, SubgridArea, IsParallel);
  end;
  if FHasMergedAreas then
    for Direction := Low(Direction) to High(Direction) do
      if FSubgridSpanSize[Direction] <> kNoIndex then
        FMergedImplicit[Direction] := ImplicitNamedLinesOfAreas(FMergedAreas, Direction);
end;

procedure TGridLineResolver.MergeLines(Direction, DirectionInParent: TGridTrackDirection; Parent: TGridLineResolver;
  const Span: TGridSpan; IsOpposite: Boolean);
var
  Map: TNamedGridLines;

  procedure AddLine(var Lines: TGridLines; Line: LongInt);
  begin
    if not Span.Contains(Line) then
      Exit;
    if IsOpposite then
      Line := Span.EndLine - Line
    else
      Line := Line - Span.StartLine;
    Insert(Line, Lines, Length(Lines));
  end;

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
    for Name in Tracks.AutoRepeatNamedLines.Names do
    begin
      Merged := nil;
      Lines := Tracks.AutoRepeatNamedLines.Find(Name);
      for K := 0 to High(Lines) do
      begin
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
  HasColumns := SubgridArea.Columns.IsTranslatedDefinite;
  HasRows := SubgridArea.Rows.IsTranslatedDefinite;
  for I := 0 to High(ParentAreas) do
  begin
    Item := ParentAreas[I];
    if not IsParallel then
      Item.Area.Transpose;
    if not (HasRows and SubgridArea.Rows.Intersects(Item.Area.Rows)) and
      not (HasColumns and SubgridArea.Columns.Intersects(Item.Area.Columns)) then
      Continue;
    if HasRows then
      MoveIntoSubgrid(Item.Area.Rows, SubgridArea.Rows);
    if HasColumns then
      MoveIntoSubgrid(Item.Area.Columns, SubgridArea.Columns);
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
  if FSubgridSpanSize[Direction] <> kNoIndex then
    Exit(FSubgridSpanSize[Direction]);
  Result := FTemplate.TemplateTracks[Direction].Tracks.TrackCountWithoutAutoRepeat + AutoRepeatTrackCount(Direction);
  if FTemplate.Areas <> nil then
    if Direction = TGridTrackDirection.kForColumns then
      Result := Max(Result, FTemplate.Areas.ColumnCount)
    else
      Result := Max(Result, FTemplate.Areas.RowCount);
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
  if (Result = nil) and (FTemplate.Areas <> nil) then
    if Direction = TGridTrackDirection.kForColumns then
      Result := FTemplate.Areas.ColumnLines
    else
      Result := FTemplate.Areas.RowLines;
end;

function TGridLineResolver.ExplicitNamedLines(Direction: TGridTrackDirection): TNamedGridLines;
begin
  Result := FMergedExplicit[Direction];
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
    Exit(Max(Result, LastLine + 1) + Count - 1);
  while Count > 0 do
  begin
    if (Result > LastLine) or Lines.Contains(Result) then
      Dec(Count);
    Inc(Result);
  end;
  Dec(Result);
end;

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
  if Position.PositionType = TGridPositionType.kExplicit then
  begin
    Assert(Position.Number <> 0);
    if Position.LineName <> '' then
      Result := ResolveNamedPosition(Position, Direction)
    else if Position.Number > 0 then
      Result := Position.Number - 1
    else
      Result := ExplicitGridTrackCount(Direction) + Position.Number + 1;
    Exit;
  end;
  Assert(Position.PositionType = TGridPositionType.kNamedArea);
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
  if Position.IsAuto then
    Count := 1
  else
    Count := Position.Number;
  if Position.IsSpan and (Position.LineName <> '') then
  begin
    LastLine := ExplicitGridTrackCount(Direction);
    Lines := TNamedLineCollection.Create(Self, Position.LineName, Direction);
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
  if Initial.DependsOnOpposite then
    Exit(ResolveAgainstOpposite(ResolvePosition(Final, Direction, False), Initial, Direction, True));
  StartLine := ResolvePosition(Initial, Direction, True);
  if Final.DependsOnOpposite then
    Exit(ResolveAgainstOpposite(StartLine, Final, Direction, False));
  EndLine := ResolvePosition(Final, Direction, False);
  if EndLine < StartLine then
    Result := TGridSpan.UntranslatedDefinite(EndLine, StartLine)
  else if EndLine = StartLine then
    Result := TGridSpan.UntranslatedDefinite(StartLine, StartLine + 1)
  else
    Result := TGridSpan.UntranslatedDefinite(StartLine, EndLine);
end;

end.
