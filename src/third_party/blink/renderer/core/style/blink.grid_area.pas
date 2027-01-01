{ blink.grid_area - where something is in a grid: which lines it begins and ends
  at. After Chromium 150's third_party/blink/renderer/core/style/grid_area.h.
  Copyright (C) 2013 Google Inc. All rights reserved. Pascal version copyright
  (c) 2026 Andrew Christison. BSD licence, see licences/blink-apple.txt. }
unit blink.grid_area;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

const
  { more lines than this there are not }
  kGridMaxTracks = 10000000;

type
  TGridSpanType = (
    { from the lines of the grid that was asked for, so it may be negative }
    kUntranslatedDefinite,
    { from the first line that there is }
    kTranslatedDefinite,
    { only how many tracks it takes }
    kIndefinite);

  TGridSpan = record
  private
    FType: TGridSpanType;
    FStartLine, FEndLine: LongInt;
  public
    class function UntranslatedDefinite(StartLine, EndLine: LongInt): TGridSpan; static;
    class function TranslatedDefinite(StartLine, EndLine: LongInt): TGridSpan; static;
    class function Indefinite(SpanSize: LongInt = 1): TGridSpan; static;
    class operator Equal(const A, B: TGridSpan): Boolean;
    function SpanSize: LongInt;
    function IsUntranslatedDefinite: Boolean; inline;
    function IsTranslatedDefinite: Boolean; inline;
    function IsIndefinite: Boolean; inline;
    { the lines at both ends are in it }
    function Contains(Line: LongInt): Boolean;
    function Intersects(const Other: TGridSpan): Boolean;
    { lines before the first are counted }
    procedure Translate(Offset: LongInt);
    procedure Intersect(Start, End_: LongInt);
    property StartLine: LongInt read FStartLine;
    property EndLine: LongInt read FEndLine;
  end;

  TGridArea = record
    Columns, Rows: TGridSpan;
    constructor Create(const ARows, AColumns: TGridSpan);
    class operator Equal(const A, B: TGridArea): Boolean;
    function Span(OfColumns: Boolean): TGridSpan; inline;
    procedure SetSpan(const Value: TGridSpan; OfColumns: Boolean);
    procedure Transpose;
  end;

  TNamedGridArea = record
    Name: UnicodeString;
    Area: TGridArea;
  end;

  { in the order in which they first come }
  TNamedGridAreas = array of TNamedGridArea;

implementation

uses Math;

{ Keeps the lines within the limits, and a span has at least one track. }
function MakeSpan(StartLine, EndLine: LongInt; SpanType: TGridSpanType): TGridSpan;
begin
  Result.FType := SpanType;
  if SpanType = TGridSpanType.kIndefinite then
  begin
    Result.FStartLine := 0;
    Result.FEndLine := EnsureRange(EndLine, 1, kGridMaxTracks);
  end
  else
  begin
    Result.FStartLine := EnsureRange(StartLine, -kGridMaxTracks, kGridMaxTracks - 1);
    Result.FEndLine := EnsureRange(EndLine, Result.FStartLine + 1, kGridMaxTracks);
  end;
end;

{ Lines that can be below 0, for tracks that were added before the first one. An item gets its place before it is known
  how many of those there are. }
class function TGridSpan.UntranslatedDefinite(StartLine, EndLine: LongInt): TGridSpan;
begin
  Result := MakeSpan(StartLine, EndLine, TGridSpanType.kUntranslatedDefinite);
end;

{ Lines that are counted from the first one there is. }
class function TGridSpan.TranslatedDefinite(StartLine, EndLine: LongInt): TGridSpan;
begin
  Result := MakeSpan(StartLine, EndLine, TGridSpanType.kTranslatedDefinite);
end;

{ Only the number of tracks is known. }
class function TGridSpan.Indefinite(SpanSize: LongInt): TGridSpan;
begin
  Result := MakeSpan(0, SpanSize, TGridSpanType.kIndefinite);
end;

class operator TGridSpan.Equal(const A, B: TGridSpan): Boolean;
begin
  Result := (A.FType = B.FType) and (A.FStartLine = B.FStartLine) and (A.FEndLine = B.FEndLine);
end;

function TGridSpan.SpanSize: LongInt;
begin
  Result := FEndLine - FStartLine;
end;

function TGridSpan.IsUntranslatedDefinite: Boolean;
begin
  Result := FType = TGridSpanType.kUntranslatedDefinite;
end;

function TGridSpan.IsTranslatedDefinite: Boolean;
begin
  Result := FType = TGridSpanType.kTranslatedDefinite;
end;

function TGridSpan.IsIndefinite: Boolean;
begin
  Result := FType = TGridSpanType.kIndefinite;
end;

function TGridSpan.Contains(Line: LongInt): Boolean;
begin
  Assert(IsTranslatedDefinite);
  Result := (Line >= FStartLine) and (Line <= FEndLine);
end;

function TGridSpan.Intersects(const Other: TGridSpan): Boolean;
begin
  Assert(IsTranslatedDefinite and Other.IsTranslatedDefinite);
  { those that end where this one begins count as well }
  Result := (FStartLine < Other.FEndLine) and (FEndLine >= Other.FStartLine);
end;

procedure TGridSpan.Translate(Offset: LongInt);
begin
  Assert(not IsIndefinite);
  Self := TranslatedDefinite(FStartLine + Offset, FEndLine + Offset);
end;

procedure TGridSpan.Intersect(Start, End_: LongInt);
begin
  Assert(not IsIndefinite);
  Self := TranslatedDefinite(Max(FStartLine, Start), Min(FEndLine, End_));
end;

constructor TGridArea.Create(const ARows, AColumns: TGridSpan);
begin
  Rows := ARows;
  Columns := AColumns;
end;

class operator TGridArea.Equal(const A, B: TGridArea): Boolean;
begin
  Result := (A.Rows = B.Rows) and (A.Columns = B.Columns);
end;

function TGridArea.Span(OfColumns: Boolean): TGridSpan;
begin
  if OfColumns then
    Result := Columns
  else
    Result := Rows;
end;

procedure TGridArea.SetSpan(const Value: TGridSpan; OfColumns: Boolean);
begin
  if OfColumns then
    Columns := Value
  else
    Rows := Value;
end;

{ For when the rows are treated as if they were columns. }
procedure TGridArea.Transpose;
var
  Kept: TGridSpan;
begin
  Kept := Columns;
  Columns := Rows;
  Rows := Kept;
end;

end.
