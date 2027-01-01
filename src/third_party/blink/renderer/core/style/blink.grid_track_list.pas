{ blink.grid_track_list - what the properties of a grid say: its tracks, the names of its lines, its areas, and where
  an item is to go. After Chromium 150's third_party/blink/renderer/core/style/grid_track_size.h, grid_track_list.*,
  computed_grid_track_list.h, computed_grid_template_areas.*, grid_position.h, and the part of
  core/css/resolver/style_builder_converter.cc that is about grids. Copyright (C) 1999 Antti Koivisto. Copyright (C)
  2004-2008 Apple Inc. Copyright (C) 2011, 2013 Google Inc. Copyright (C) 2011 Igalia, S.L. All rights reserved.
  Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see licences/blink-apple.txt.
  What is different here:
  - A style holds these properties as values of CSS. A TGridTemplate is made from them when a grid is laid out.
  - The names of lines are not kept in the order in which they were written; only the text of a style needs that. }
unit blink.grid_track_list;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.hash_map, blink.length, blink.css_value, blink.computed_style, blink.grid_area;

const
  { stands for no line, no repeater and no set; larger than any that there is }
  kNoIndex = High(LongInt);

type
  TGridTrackDirection = (kForColumns, kForRows);

  TGridTrackSizeType = (kLength, kMinMax, kFitContent);

  TGridTrackSize = record
  private
    FMin, FMax, FFitContent: TLength;
    FSizeType: TGridTrackSizeType;
    FIsDefinitionIntrinsic: Boolean;
  public
    constructor Create(const Length: TLength; SizeType: TGridTrackSizeType = TGridTrackSizeType.kLength); overload;
    constructor Create(const Min, Max: TLength); overload;
    class function Automatic: TGridTrackSize; static;
    class operator Equal(const A, B: TGridTrackSize): Boolean;
    procedure Trace(Visitor: TVisitor);
    { a percentage, also in a calculation }
    function HasPercentage: Boolean;
    function IsFitContent: Boolean; inline;
    function HasIntrinsicMin: Boolean;
    function HasIntrinsicMax: Boolean;
    function HasAutoMin: Boolean; inline;
    function HasAutoMax: Boolean; inline;
    function HasMinContentMin: Boolean; inline;
    function HasMaxContentMin: Boolean; inline;
    function HasMinOrMaxContentMin: Boolean;
    function HasMaxContentOrAutoMax: Boolean;
    function HasFixedMin: Boolean;
    function HasFixedMax: Boolean;
    function HasFlexMin: Boolean; inline;
    function HasFlexMax: Boolean; inline;
    { it has one size, whatever is in it }
    function IsDefinite: Boolean;
    property Min: TLength read FMin;
    property Max: TLength read FMax;
    property FitContent: TLength read FFitContent;
    property SizeType: TGridTrackSizeType read FSizeType;
    { both limits come from the content }
    property IsDefinitionIntrinsic: Boolean read FIsDefinitionIntrinsic;
  end;
  TGridTrackSizes = array of TGridTrackSize;

  TGridRepeatType = (kNoRepeat, kAutoFill, kAutoFit, kInteger);

  TGridTrackRepeater = record
    RepeatIndex, RepeatSize, RepeatCount: LongInt;
    RepeatType: TGridRepeatType;
  end;

  TGridTrackList = class(TGarbageCollected)
  private
    FRepeaters: array of TGridTrackRepeater;
    FSizes: TGridTrackSizes;
    FAutoRepeater: LongInt;
    FTrackCount, FTrackCountBeforeAutoRepeat, FNonAutoRepeatLineCount: LongInt;
    FIsSubgridded, FHasIntrinsicSizedRepeater: Boolean;
    function GetRepeatType(Index: LongInt): TGridRepeatType;
  public
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    { False if there is nothing to add, or if there is an automatic one already }
    function AddRepeater(const Sizes: TGridTrackSizes; RepeatType: TGridRepeatType = TGridRepeatType.kNoRepeat;
      RepeatCount: LongInt = 1; LineCount: LongInt = 1): Boolean;
    function RepeaterCount: LongInt;
    { Automatic: for repeat(auto-fill) and repeat(auto-fit) }
    function RepeatCount(Index, Automatic: LongInt): LongInt;
    function RepeatSize(Index: LongInt): LongInt;
    function RepeatTrackSize(Index, N: LongInt): TGridTrackSize;
    function HasAutoRepeater: Boolean;
    { the tracks of one repetition of the automatic one }
    function AutoRepeatTrackCount: LongInt;
    property RepeatType[Index: LongInt]: TGridRepeatType read GetRepeatType;
    property TrackCountWithoutAutoRepeat: LongInt read FTrackCount;
    property TrackCountBeforeAutoRepeat: LongInt read FTrackCountBeforeAutoRepeat;
    property AutoRepeaterIndex: LongInt read FAutoRepeater;
    { something in the automatic repeater is as large as its content }
    property HasIntrinsicSizedRepeater: Boolean read FHasIntrinsicSizedRepeater;
    property IsSubgridded: Boolean read FIsSubgridded write FIsSubgridded;
    { how many lines a subgrid gives names to, without the automatic repeater }
    property NonAutoRepeatLineCount: LongInt read FNonAutoRepeatLineCount write FNonAutoRepeatLineCount;
  end;

  TGridLines = TArray<LongInt>;

  TNamedGridLines = class(TGarbageCollected)
  private type
    TLinesByName = THashMap<UnicodeString, TGridLines>;
  private
    FLines: TLinesByName;
    function GetCount: LongInt;
  public
    procedure Add(const Name: UnicodeString; Line: LongInt);
    procedure SetLines(const Name: UnicodeString; const Lines: TGridLines);
    { nil if there is no such name }
    function Find(const Name: UnicodeString): TGridLines;
    function Contains(const Name: UnicodeString): Boolean;
    function Names: TArray<UnicodeString>;
    function Copy: TNamedGridLines;
    property Count: LongInt read GetCount;
  end;

  { grid-template-columns or grid-template-rows }
  TComputedGridTrackList = class(TGarbageCollected)
  public
    Tracks: TGridTrackList;
    NamedLines, AutoRepeatNamedLines: TNamedGridLines;
    AutoRepeatInsertionPoint: LongInt;
    constructor Create;
    procedure Trace(Visitor: TVisitor); override;
    function IsSubgridded: Boolean;
  end;

  TGridTemplateAreas = class(TGarbageCollected)
  public
    Areas: TNamedGridAreas;
    { name-start and name-end of each area }
    ColumnLines, RowLines: TNamedGridLines;
    ColumnCount, RowCount: LongInt;
    procedure Trace(Visitor: TVisitor); override;
  end;

  TGridTemplate = class(TGarbageCollected)
  private
    FStyle: TComputedStyle;
    FTemplate: array [TGridTrackDirection] of TComputedGridTrackList;
    FAutomatic: array [TGridTrackDirection] of TGridTrackList;
    FAreas: TGridTemplateAreas;
    function GetTemplateTracks(Direction: TGridTrackDirection): TComputedGridTrackList;
    function GetAutoTracks(Direction: TGridTrackDirection): TGridTrackList;
  public
    constructor Create(Style: TComputedStyle);
    procedure Trace(Visitor: TVisitor); override;
    property Style: TComputedStyle read FStyle;
    property TemplateTracks[Direction: TGridTrackDirection]: TComputedGridTrackList read GetTemplateTracks;
    property AutoTracks[Direction: TGridTrackDirection]: TGridTrackList read GetAutoTracks;
    { nil if there are none }
    property Areas: TGridTemplateAreas read FAreas;
  end;

  TGridPositionType = (kAuto, kExplicit, kSpan, kNamedArea);

  TGridPosition = record
    PositionType: TGridPositionType;
    { the number of the line, or how many are spanned }
    Number: LongInt;
    LineName: UnicodeString;
    function IsAuto: Boolean; inline;
    function IsSpan: Boolean; inline;
    procedure SetAuto;
    procedure SetSpan(Count: LongInt; const Name: UnicodeString = '');
    function DependsOnOpposite: Boolean;
  end;

function OtherDirection(Direction: TGridTrackDirection): TGridTrackDirection; inline;

function ConvertGridTrackSize(Value: TCSSValue): TGridTrackSize;
{ of grid-template-columns and grid-template-rows }
function ConvertGridTrackList(Value: TCSSValue): TComputedGridTrackList;
{ of grid-auto-columns and grid-auto-rows }
function ConvertGridAutoTracks(Value: TCSSValue): TGridTrackList;
function ConvertGridPosition(Value: TCSSValue): TGridPosition;

function GridTrackStart(Style: TComputedStyle; Direction: TGridTrackDirection): TGridPosition;
function GridTrackEnd(Style: TComputedStyle; Direction: TGridTrackDirection): TGridPosition;

{ the words of grid-auto-flow }
function IsGridAutoFlowColumn(Style: TComputedStyle): Boolean;
function IsGridAutoFlowDense(Style: TComputedStyle): Boolean;

{ name-start and name-end, for the lines of one direction }
function ImplicitNamedLinesOfAreas(const Areas: TNamedGridAreas; Direction: TGridTrackDirection): TNamedGridLines;

{ those that are there twice are left once }
procedure SortLines(var Lines: TGridLines; RemoveDuplicates: Boolean = False);

implementation

uses
  Math, blink.css_value_keywords, blink.css_primitive_value, blink.css_grid_values, blink.layout_style;

type
  Kw = TCSSValueID;

function OtherDirection(Direction: TGridTrackDirection): TGridTrackDirection;
begin
  if Direction = TGridTrackDirection.kForColumns then
    Result := TGridTrackDirection.kForRows
  else
    Result := TGridTrackDirection.kForColumns;
end;

procedure SortLines(var Lines: TGridLines; RemoveDuplicates: Boolean);
var
  I, Place, Line, Count: LongInt;
begin
  for I := 1 to High(Lines) do
  begin
    Line := Lines[I];
    Place := I;
    while (Place > 0) and (Lines[Place - 1] > Line) do
    begin
      Lines[Place] := Lines[Place - 1];
      Dec(Place);
    end;
    Lines[Place] := Line;
  end;
  if not RemoveDuplicates then
    Exit;
  Count := 0;
  for I := 0 to High(Lines) do
    if (Count = 0) or (Lines[Count - 1] <> Lines[I]) then
    begin
      Lines[Count] := Lines[I];
      Inc(Count);
    end;
  SetLength(Lines, Count);
end;

{ --- TGridTrackSize --- }

{ Does the size depend on what is in the track? }
function IsIntrinsic(const Length: TLength): Boolean;
begin
  Result := Length.IsAuto or Length.IsMinContent or Length.IsMaxContent;
end;

constructor TGridTrackSize.Create(const Length: TLength; SizeType: TGridTrackSizeType);
begin
  Assert(SizeType <> TGridTrackSizeType.kMinMax);
  FSizeType := SizeType;
  if SizeType = TGridTrackSizeType.kFitContent then
  begin
    FMin := TLength.Create(TLengthType.kAuto);
    FMax := FMin;
    FFitContent := Length;
    FIsDefinitionIntrinsic := True;
  end
  else
  begin
    FMin := Length;
    FMax := Length;
    FFitContent := TLength.FromPixels(0);
    FIsDefinitionIntrinsic := IsIntrinsic(Length);
  end;
end;

constructor TGridTrackSize.Create(const Min, Max: TLength);
begin
  FSizeType := TGridTrackSizeType.kMinMax;
  FMin := Min;
  FMax := Max;
  FFitContent := TLength.FromPixels(0);
  FIsDefinitionIntrinsic := IsIntrinsic(Min) and IsIntrinsic(Max);
end;

class function TGridTrackSize.Automatic: TGridTrackSize;
begin
  Result := TGridTrackSize.Create(TLength.Create(TLengthType.kAuto), TLength.Create(TLengthType.kAuto));
end;

class operator TGridTrackSize.Equal(const A, B: TGridTrackSize): Boolean;
begin
  Result := (A.FSizeType = B.FSizeType) and (A.FMin = B.FMin) and (A.FMax = B.FMax) and
    (A.FFitContent = B.FFitContent);
end;

procedure TGridTrackSize.Trace(Visitor: TVisitor);
begin
  FMin.Trace(Visitor);
  FMax.Trace(Visitor);
  FFitContent.Trace(Visitor);
end;

{ Then the size has to be computed again when that of the grid is known. }
function TGridTrackSize.HasPercentage: Boolean;
begin
  if IsFitContent then
    Result := FFitContent.MayHavePercentDependence
  else
    Result := FMin.MayHavePercentDependence or FMax.MayHavePercentDependence;
end;

function TGridTrackSize.IsFitContent: Boolean;
begin
  Result := FSizeType = TGridTrackSizeType.kFitContent;
end;

function TGridTrackSize.HasIntrinsicMin: Boolean;
begin
  Result := IsFitContent or IsIntrinsic(FMin);
end;

function TGridTrackSize.HasIntrinsicMax: Boolean;
begin
  Result := IsFitContent or IsIntrinsic(FMax);
end;

function TGridTrackSize.HasAutoMin: Boolean;
begin
  Result := FMin.IsAuto;
end;

function TGridTrackSize.HasAutoMax: Boolean;
begin
  Result := FMax.IsAuto;
end;

function TGridTrackSize.HasMinContentMin: Boolean;
begin
  Result := FMin.IsMinContent;
end;

function TGridTrackSize.HasMaxContentMin: Boolean;
begin
  Result := FMin.IsMaxContent;
end;

function TGridTrackSize.HasMinOrMaxContentMin: Boolean;
begin
  Result := FMin.IsMinContent or FMin.IsMaxContent;
end;

function TGridTrackSize.HasMaxContentOrAutoMax: Boolean;
begin
  Result := FMax.IsMaxContent or FMax.IsAuto;
end;

function TGridTrackSize.HasFixedMin: Boolean;
begin
  Result := FMin.HasOnlyFixedAndPercent;
end;

function TGridTrackSize.HasFixedMax: Boolean;
begin
  Result := FMax.HasOnlyFixedAndPercent;
end;

function TGridTrackSize.HasFlexMin: Boolean;
begin
  Result := FMin.IsFlex;
end;

function TGridTrackSize.HasFlexMax: Boolean;
begin
  Result := FMax.IsFlex;
end;

function TGridTrackSize.IsDefinite: Boolean;
begin
  Result := HasFixedMin and HasFixedMax and (FMin = FMax);
end;

{ --- TGridTrackList --- }

constructor TGridTrackList.Create;
begin
  inherited Create;
  FAutoRepeater := kNoIndex;
end;

procedure TGridTrackList.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  for I := 0 to High(FSizes) do
    FSizes[I].Trace(Visitor);
end;

{ Adds tracks that are repeated so and so many times. Several tracks without repeat() count as one repeater that is
  there once. False if it does not fit. }
function TGridTrackList.AddRepeater(const Sizes: TGridTrackSizes; RepeatType: TGridRepeatType;
  RepeatCount, LineCount: LongInt): Boolean;
var
  Repeater: TGridTrackRepeater;
  Available, I: LongInt;
begin
  Assert(not FIsSubgridded or (Length(Sizes) = 0));
  if not FIsSubgridded and ((RepeatCount = 0) or (Length(Sizes) = 0)) then
    Exit(False);
  Repeater.RepeatIndex := Length(FSizes);
  Repeater.RepeatCount := RepeatCount;
  Repeater.RepeatType := RepeatType;
  if FIsSubgridded then
    Repeater.RepeatSize := LineCount
  else
    Repeater.RepeatSize := Length(Sizes);
  Available := kNoIndex - 1 - FTrackCount;
  { How often repeat(auto-fill, ...) goes into the grid is not known before its layout. There can only be one. }
  if RepeatType in [TGridRepeatType.kNoRepeat, TGridRepeatType.kInteger] then
  begin
    if Repeater.RepeatSize > Available div Max(RepeatCount, 1) then
      Exit(False);
    if not FIsSubgridded then
      Inc(FTrackCount, Repeater.RepeatSize * RepeatCount);
  end
  else
  begin
    FTrackCountBeforeAutoRepeat := FTrackCount;
    FHasIntrinsicSizedRepeater := False;
    for I := 0 to High(Sizes) do
      FHasIntrinsicSizedRepeater := FHasIntrinsicSizedRepeater or Sizes[I].IsDefinitionIntrinsic;
    if HasAutoRepeater or (Repeater.RepeatSize > Available) then
      Exit(False);
    FAutoRepeater := Length(FRepeaters);
  end;
  Insert(Repeater, FRepeaters, Length(FRepeaters));
  FSizes := Concat(FSizes, Sizes);
  Result := True;
end;

function TGridTrackList.GetRepeatType(Index: LongInt): TGridRepeatType;
begin
  Result := FRepeaters[Index].RepeatType;
end;

function TGridTrackList.RepeaterCount: LongInt;
begin
  Result := Length(FRepeaters);
end;

{ Automatic is how often the automatic one is there, which only the layout knows. }
function TGridTrackList.RepeatCount(Index, Automatic: LongInt): LongInt;
begin
  if Index = FAutoRepeater then
    Result := Automatic
  else
    Result := FRepeaters[Index].RepeatCount;
end;

function TGridTrackList.RepeatSize(Index: LongInt): LongInt;
begin
  Result := FRepeaters[Index].RepeatSize;
end;

function TGridTrackList.RepeatTrackSize(Index, N: LongInt): TGridTrackSize;
begin
  Assert(not FIsSubgridded and (N < RepeatSize(Index)));
  Result := FSizes[FRepeaters[Index].RepeatIndex + N];
end;

function TGridTrackList.HasAutoRepeater: Boolean;
begin
  Result := FAutoRepeater <> kNoIndex;
end;

function TGridTrackList.AutoRepeatTrackCount: LongInt;
begin
  if HasAutoRepeater then
    Result := FRepeaters[FAutoRepeater].RepeatSize
  else
    Result := 0;
end;

{ --- TNamedGridLines --- }

function TNamedGridLines.GetCount: LongInt;
begin
  Result := FLines.Size;
end;

{ A name can belong to several lines. }
procedure TNamedGridLines.Add(const Name: UnicodeString; Line: LongInt);
var
  Lines: TGridLines;
begin
  Lines := Find(Name);
  Insert(Line, Lines, Length(Lines));
  FLines.Set_(Name, Lines);
end;

procedure TNamedGridLines.SetLines(const Name: UnicodeString; const Lines: TGridLines);
begin
  FLines.Set_(Name, Lines);
end;

function TNamedGridLines.Find(const Name: UnicodeString): TGridLines;
begin
  Result := FLines.At(Name);
end;

function TNamedGridLines.Contains(const Name: UnicodeString): Boolean;
begin
  Result := FLines.Contains(Name);
end;

function TNamedGridLines.Names: TArray<UnicodeString>;
var
  Entry: TLinesByName.PEntry;
begin
  Result := nil;
  for Entry in FLines do
    Insert(Entry^.Key, Result, Length(Result));
end;

function TNamedGridLines.Copy: TNamedGridLines;
var
  Entry: TLinesByName.PEntry;
begin
  Result := TNamedGridLines.Create;
  for Entry in FLines do
    Result.FLines.Set_(Entry^.Key, Entry^.Value);
end;

{ --- TComputedGridTrackList --- }

constructor TComputedGridTrackList.Create;
begin
  inherited Create;
  Tracks := TGridTrackList.Create;
  NamedLines := TNamedGridLines.Create;
  AutoRepeatNamedLines := TNamedGridLines.Create;
end;

procedure TComputedGridTrackList.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(Tracks);
  Visitor.Trace(NamedLines);
  Visitor.Trace(AutoRepeatNamedLines);
end;

function TComputedGridTrackList.IsSubgridded: Boolean;
begin
  Result := Tracks.IsSubgridded;
end;

{ --- TGridTemplateAreas --- }

procedure TGridTemplateAreas.Trace(Visitor: TVisitor);
begin
  Visitor.Trace(ColumnLines);
  Visitor.Trace(RowLines);
end;

{ An area called "main" also gives names to the lines around it: main-start and main-end. }
function ImplicitNamedLinesOfAreas(const Areas: TNamedGridAreas; Direction: TGridTrackDirection): TNamedGridLines;

  procedure AddLine(const Name: UnicodeString; Line: LongInt);
  var
    Lines: TGridLines;
  begin
    Result.Add(Name, Line);
    Lines := Result.Find(Name);
    SortLines(Lines);
    Result.SetLines(Name, Lines);
  end;

var
  I: SizeInt;
  Span: TGridSpan;
begin
  Result := TNamedGridLines.Create;
  for I := 0 to High(Areas) do
  begin
    Span := Areas[I].Area.Span(Direction = TGridTrackDirection.kForColumns);
    AddLine(Areas[I].Name + '-start', Span.StartLine);
    AddLine(Areas[I].Name + '-end', Span.EndLine);
  end;
end;

{ --- from values --- }

function ConvertGridTrackBreadth(Value: TCSSValue): TLength;
begin
  if (Value is TCSSPrimitiveValue) and TCSSPrimitiveValue(Value).IsFlex then
    Result := TLength.FromFlex(TCSSPrimitiveValue(Value).ComputeValueInCanonicalUnit(nil))
  else if IsWordValue(Value, Kw.kMinContent) then
    Result := TLength.Create(TLengthType.kMinContent)
  else if IsWordValue(Value, Kw.kMaxContent) then
    Result := TLength.Create(TLengthType.kMaxContent)
  else if IsWordValue(Value, Kw.kAuto) then
    Result := TLength.Create(TLengthType.kAuto)
  else
    Result := ComputedLength(Value);
end;

{ One size, fit-content(...) or minmax(a, b). }
function ConvertGridTrackSize(Value: TCSSValue): TGridTrackSize;
var
  Arguments: TCSSFunctionValue;
begin
  if not (Value is TCSSFunctionValue) then
    Exit(TGridTrackSize.Create(ConvertGridTrackBreadth(Value)));
  Arguments := TCSSFunctionValue(Value);
  if Arguments.FunctionType = Kw.kFitContent then
    Result := TGridTrackSize.Create(ConvertGridTrackBreadth(Arguments[0]), TGridTrackSizeType.kFitContent)
  else
    Result := TGridTrackSize.Create(ConvertGridTrackBreadth(Arguments[0]), ConvertGridTrackBreadth(Arguments[1]));
end;

{ grid-auto-columns or grid-auto-rows: the sizes of tracks that the page did not name. }
function ConvertGridAutoTracks(Value: TCSSValue): TGridTrackList;
var
  Sizes: TGridTrackSizes;
  I: SizeInt;
begin
  Result := TGridTrackList.Create;
  Sizes := nil;
  { a function is a list too }
  if (Value is TCSSValueList) and not (Value is TCSSFunctionValue) then
    for I := 0 to TCSSValueList(Value).Count - 1 do
      Insert(ConvertGridTrackSize(TCSSValueList(Value)[I]), Sizes, Length(Sizes))
  else
    Insert(ConvertGridTrackSize(Value), Sizes, 0);
  Result.AddRepeater(Sizes);
end;

{ grid-template-columns or grid-template-rows. Line counts the lines while the list is read, so that names find their
  number. }
function ConvertGridTrackList(Value: TCSSValue): TComputedGridTrackList;
var
  List: TComputedGridTrackList;
  Line: LongInt;

  procedure AddNames(Names: TCSSValue; Index: LongInt; Lines: TNamedGridLines);
  var
    I: SizeInt;
  begin
    for I := 0 to TCSSValueList(Names).Count - 1 do
      Lines.Add((TCSSValueList(Names)[I] as TCSSCustomIdentValue).Value.Text, Index);
  end;

  { how many sets of names it was }
  function AddLineNamesOrTrack(Item: TCSSValue): LongInt;
  begin
    Result := 0;
    if Item is TCSSBracketedValueList then
    begin
      Result := 1;
      AddNames(Item, Line, List.NamedLines);
      if List.IsSubgridded then
      begin
        Inc(Line);
        List.Tracks.NonAutoRepeatLineCount := List.Tracks.NonAutoRepeatLineCount + 1;
      end;
    end
    else
      Inc(Line);
  end;

  { repeat(auto-fill, ...). The names in it are kept apart, since how often they come is not known yet. }
  procedure AddAutoRepeat(Item: TCSSGridAutoRepeatValue);
  var
    Sizes: TGridTrackSizes;
    I: SizeInt;
    Index: LongInt;
    RepeatType: TGridRepeatType;
  begin
    Sizes := nil;
    Index := 0;
    for I := 0 to Item.Count - 1 do
      if Item[I] is TCSSBracketedValueList then
      begin
        AddNames(Item[I], Index, List.AutoRepeatNamedLines);
        if List.IsSubgridded then
          Inc(Index);
      end
      else
      begin
        Inc(Index);
        Insert(ConvertGridTrackSize(Item[I]), Sizes, Length(Sizes));
      end;
    if Item.AutoRepeatID = Kw.kAutoFill then
      RepeatType := TGridRepeatType.kAutoFill
    else
      RepeatType := TGridRepeatType.kAutoFit;
    List.Tracks.AddRepeater(Sizes, RepeatType, 1, Index);
    List.AutoRepeatInsertionPoint := Line;
    Inc(Line);
  end;

  { repeat(3, ...). The names are added for each repetition, the sizes only once. }
  procedure AddIntegerRepeat(Item: TCSSGridIntegerRepeatValue);
  var
    Sizes: TGridTrackSizes;
    I: SizeInt;
    Repetition, Count, NameCount, Found: LongInt;
  begin
    { the resolver has worked out the number }
    Count := Item.GetRepetitionsIfKnown;
    Assert(Count >= 0);
    NameCount := 0;
    for Repetition := 1 to Count do
      for I := 0 to Item.Count - 1 do
      begin
        Found := AddLineNamesOrTrack(Item[I]);
        if Repetition = 1 then
          Inc(NameCount, Found);
      end;
    Sizes := nil;
    if List.IsSubgridded then
      List.Tracks.AddRepeater(nil, TGridRepeatType.kInteger, Count, NameCount)
    else
    begin
      for I := 0 to Item.Count - 1 do
        if not (Item[I] is TCSSBracketedValueList) then
          Insert(ConvertGridTrackSize(Item[I]), Sizes, Length(Sizes));
      List.Tracks.AddRepeater(Sizes, TGridRepeatType.kInteger, Count);
    end;
  end;

  procedure AddItem(Item: TCSSValue);
  var
    Sizes: TGridTrackSizes;
  begin
    if Item is TCSSGridAutoRepeatValue then
      AddAutoRepeat(TCSSGridAutoRepeatValue(Item))
    else if Item is TCSSGridIntegerRepeatValue then
      AddIntegerRepeat(TCSSGridIntegerRepeatValue(Item))
    else
    begin
      AddLineNamesOrTrack(Item);
      if Item is TCSSBracketedValueList then
      begin
        if List.IsSubgridded then
          List.Tracks.AddRepeater(nil);
      end
      else
      begin
        Sizes := nil;
        Insert(ConvertGridTrackSize(Item), Sizes, 0);
        List.Tracks.AddRepeater(Sizes);
      end;
    end;
  end;

var
  Items: TCSSValueList;
  I, First: SizeInt;
begin
  List := TComputedGridTrackList.Create;
  Result := List;
  if Value is TCSSIdentifierValue then
  begin
    { none, or only the word subgrid }
    List.Tracks.IsSubgridded := IsWordValue(Value, Kw.kSubgrid);
    Exit;
  end;
  Items := Value as TCSSValueList;
  Line := 0;
  First := 0;
  if (Items.Count > 0) and IsWordValue(Items[0], Kw.kSubgrid) then
  begin
    List.Tracks.IsSubgridded := True;
    First := 1;
  end;
  for I := First to Items.Count - 1 do
    AddItem(Items[I]);
end;

{ grid-template-areas, or nil if there are none. }
function ConvertGridAreas(Value: TCSSValue): TGridTemplateAreas;
var
  Areas: TCSSGridTemplateAreasValue;
begin
  if not (Value is TCSSGridTemplateAreasValue) then
    Exit(nil);
  Areas := TCSSGridTemplateAreasValue(Value);
  Result := TGridTemplateAreas.Create;
  Result.Areas := Areas.Areas;
  Result.ColumnCount := Areas.ColumnCount;
  Result.RowCount := Areas.RowCount;
  Result.ColumnLines := ImplicitNamedLinesOfAreas(Areas.Areas, TGridTrackDirection.kForColumns);
  Result.RowLines := ImplicitNamedLinesOfAreas(Areas.Areas, TGridTrackDirection.kForRows);
end;

{ --- TGridTemplate --- }

constructor TGridTemplate.Create(Style: TComputedStyle);
begin
  inherited Create;
  FStyle := Style;
  FTemplate[TGridTrackDirection.kForColumns] := ConvertGridTrackList(Style.GridTemplateColumns);
  FTemplate[TGridTrackDirection.kForRows] := ConvertGridTrackList(Style.GridTemplateRows);
  FAutomatic[TGridTrackDirection.kForColumns] := ConvertGridAutoTracks(Style.GridAutoColumns);
  FAutomatic[TGridTrackDirection.kForRows] := ConvertGridAutoTracks(Style.GridAutoRows);
  FAreas := ConvertGridAreas(Style.GridTemplateAreas);
end;

procedure TGridTemplate.Trace(Visitor: TVisitor);
var
  Direction: TGridTrackDirection;
begin
  Visitor.Trace(FStyle);
  for Direction := Low(Direction) to High(Direction) do
  begin
    Visitor.Trace(FTemplate[Direction]);
    Visitor.Trace(FAutomatic[Direction]);
  end;
  Visitor.Trace(FAreas);
end;

function TGridTemplate.GetTemplateTracks(Direction: TGridTrackDirection): TComputedGridTrackList;
begin
  Result := FTemplate[Direction];
end;

function TGridTemplate.GetAutoTracks(Direction: TGridTrackDirection): TGridTrackList;
begin
  Result := FAutomatic[Direction];
end;

{ --- TGridPosition --- }

function TGridPosition.IsAuto: Boolean;
begin
  Result := PositionType = TGridPositionType.kAuto;
end;

function TGridPosition.IsSpan: Boolean;
begin
  Result := PositionType = TGridPositionType.kSpan;
end;

procedure TGridPosition.SetAuto;
begin
  PositionType := TGridPositionType.kAuto;
  Number := 0;
end;

procedure TGridPosition.SetSpan(Count: LongInt; const Name: UnicodeString);
begin
  PositionType := TGridPositionType.kSpan;
  Number := Count;
  LineName := Name;
end;

{ Whether the other side has to be known first. }
function TGridPosition.DependsOnOpposite: Boolean;
begin
  Result := IsAuto or IsSpan;
end;

{ One of grid-column-start and its like: auto, a name, a number with or without a name, or a span. }
function ConvertGridPosition(Value: TCSSValue): TGridPosition;
var
  Items: TCSSValueList;
  I: SizeInt;
  Given: LongInt;
begin
  Result := Default(TGridPosition);
  if Value is TCSSCustomIdentValue then
  begin
    Result.PositionType := TGridPositionType.kNamedArea;
    Result.LineName := TCSSCustomIdentValue(Value).Value.Text;
    Exit;
  end;
  if Value is TCSSIdentifierValue then
    Exit;
  Items := Value as TCSSValueList;
  Result.PositionType := TGridPositionType.kExplicit;
  Result.Number := 1;
  I := 0;
  if IsWordValue(Items[0], Kw.kSpan) then
  begin
    Result.PositionType := TGridPositionType.kSpan;
    I := 1;
  end;
  if (I < Items.Count) and (Items[I] is TCSSPrimitiveValue) then
  begin
    Given := TCSSPrimitiveValue(Items[I]).ComputeInteger(nil);
    if Result.IsSpan then
      Result.Number := EnsureRange(Given, 1, kGridMaxTracks)
    else if Given <> 0 then
      Result.Number := EnsureRange(Given, -kGridMaxTracks, kGridMaxTracks);
    Inc(I);
  end;
  if I < Items.Count then
    Result.LineName := (Items[I] as TCSSCustomIdentValue).Value.Text;
end;

function GridTrackStart(Style: TComputedStyle; Direction: TGridTrackDirection): TGridPosition;
begin
  if Direction = TGridTrackDirection.kForColumns then
    Result := ConvertGridPosition(Style.GridColumnStart)
  else
    Result := ConvertGridPosition(Style.GridRowStart);
end;

function GridTrackEnd(Style: TComputedStyle; Direction: TGridTrackDirection): TGridPosition;
begin
  if Direction = TGridTrackDirection.kForColumns then
    Result := ConvertGridPosition(Style.GridColumnEnd)
  else
    Result := ConvertGridPosition(Style.GridRowEnd);
end;

function HasFlowWord(Style: TComputedStyle; Word: TCSSValueID): Boolean;
var
  Value: TCSSValue;
  I: SizeInt;
begin
  Value := Style.GridAutoFlow;
  if not (Value is TCSSValueList) then
    Exit(IsWordValue(Value, Word));
  Result := False;
  for I := 0 to TCSSValueList(Value).Count - 1 do
    Result := Result or IsWordValue(TCSSValueList(Value)[I], Word);
end;

function IsGridAutoFlowColumn(Style: TComputedStyle): Boolean;
begin
  Result := HasFlowWord(Style, Kw.kColumn);
end;

function IsGridAutoFlowDense(Style: TComputedStyle): Boolean;
begin
  Result := HasFlowWord(Style, Kw.kDense);
end;

end.
