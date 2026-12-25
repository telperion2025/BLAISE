{ blink.grid_area - where something is in a grid: which lines it begins and ends
  at. After Chromium 150's third_party/blink/renderer/core/style/grid_area.h.
  Copyright (C) 2013 Google Inc. All rights reserved. Pascal version copyright
  (c) 2026 telperion2025. BSD licence, see licences/blink-apple.txt. }
unit blink.grid_area;

{$mode delphi}{$H+}{$scopedenums on}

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
    function Intersects(const Other: TGridSpan): Boolean;
    { lines before the first are counted }
    procedure Translate(Offset: LongInt);
    property StartLine: LongInt read FStartLine;
    property EndLine: LongInt read FEndLine;
  end;

  TGridArea = record
    Columns, Rows: TGridSpan;
    constructor Create(const ARows, AColumns: TGridSpan);
    class operator Equal(const A, B: TGridArea): Boolean;
  end;

  TNamedGridArea = record
    Name: UnicodeString;
    Area: TGridArea;
  end;

  { in the order in which they first come }
  TNamedGridAreas = array of TNamedGridArea;

implementation

function MakeSpan(StartLine, EndLine: LongInt; SpanType: TGridSpanType): TGridSpan;

  function Clamp(Line: LongInt): LongInt;
  begin
    if Line > kGridMaxTracks then Result := kGridMaxTracks
    else if Line < -kGridMaxTracks then Result := -kGridMaxTracks
    else Result := Line;
  end;

begin
  Assert(StartLine < EndLine);
  Result.FType := SpanType;
  Result.FStartLine := Clamp(StartLine);
  Result.FEndLine := Clamp(EndLine);
end;

class function TGridSpan.UntranslatedDefinite(StartLine, EndLine: LongInt): TGridSpan;
begin
  Result := MakeSpan(StartLine, EndLine, TGridSpanType.kUntranslatedDefinite);
end;

class function TGridSpan.TranslatedDefinite(StartLine, EndLine: LongInt): TGridSpan;
begin
  Assert(StartLine >= 0);
  Result := MakeSpan(StartLine, EndLine, TGridSpanType.kTranslatedDefinite);
end;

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

function TGridSpan.Intersects(const Other: TGridSpan): Boolean;
begin
  Assert(IsTranslatedDefinite and Other.IsTranslatedDefinite);
  Result := (FStartLine < Other.FEndLine) and (Other.FStartLine < FEndLine);
end;

procedure TGridSpan.Translate(Offset: LongInt);
begin
  Assert(IsUntranslatedDefinite);
  Self := TranslatedDefinite(FStartLine + Offset, FEndLine + Offset);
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

end.
