{ blink.css_grid_values - what only the properties of grids have. After Chromium
  150's third_party/blink/renderer/core/css/css_bracketed_value_list.*,
  css_grid_auto_repeat_value.*, css_grid_integer_repeat_value.* and
  css_grid_template_areas_value.*. Copyright (C) 2011, 2013 Google Inc. All
  rights reserved. Pascal version copyright (c) 2026 Andrew Christison. BSD
  licence, see licences/blink-apple.txt. }
unit blink.css_grid_values;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.css_value_keywords, blink.css_length_resolver, blink.css_value, blink.css_primitive_value,
  blink.grid_area;

type
  { the names of a line, in [ ] }
  TCSSBracketedValueList = class(TCSSValueList)
  public
    constructor Create;
    function CssText: UnicodeString; override;
  end;

  { repeat(auto-fill, ...) and repeat(auto-fit, ...) }
  TCSSGridAutoRepeatValue = class(TCSSValueList)
  private
    FAutoRepeatID: TCSSValueID;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(AutoRepeatID: TCSSValueID);
    function CssText: UnicodeString; override;
    property AutoRepeatID: TCSSValueID read FAutoRepeatID;
  end;

  { repeat(3, ...) }
  TCSSGridIntegerRepeatValue = class(TCSSValueList)
  private
    FRepetitions: TCSSPrimitiveValue;
    FLimit: LongInt;
    function Clamp(Repetitions: Double): LongInt;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { Limit: no more than that }
    constructor Create(Repetitions: TCSSPrimitiveValue; Limit: LongInt = kGridMaxTracks);
    procedure Trace(Visitor: TVisitor); override;
    function CssText: UnicodeString; override;
    { -1 if that takes an element }
    function GetRepetitionsIfKnown: LongInt;
    function ComputeRepetitions(Resolver: TCSSLengthResolver): LongInt;
    property Repetitions: TCSSPrimitiveValue read FRepetitions;
  end;

  TCSSGridTemplateAreasValue = class(TCSSValue)
  private
    FAreas: TNamedGridAreas;
    FRowCount, FColumnCount: LongInt;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(const Areas: TNamedGridAreas; RowCount, ColumnCount: LongInt);
    function CssText: UnicodeString; override;
    property Areas: TNamedGridAreas read FAreas;
    property RowCount: LongInt read FRowCount;
    property ColumnCount: LongInt read FColumnCount;
  end;

implementation

{ TCSSBracketedValueList }

constructor TCSSBracketedValueList.Create;
begin
  inherited Create(TCSSValueListSeparator.kSpace);
end;

{ The names of a line of the grid. }
function TCSSBracketedValueList.CssText: UnicodeString;
begin
  Result := '[' + inherited CssText + ']';
end;

{ TCSSGridAutoRepeatValue }

constructor TCSSGridAutoRepeatValue.Create(AutoRepeatID: TCSSValueID);
begin
  inherited Create(TCSSValueListSeparator.kSpace);
  FAutoRepeatID := AutoRepeatID;
end;

procedure TCSSGridAutoRepeatValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FAutoRepeatID := TCSSGridAutoRepeatValue(Source).FAutoRepeatID;
end;

function TCSSGridAutoRepeatValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and (FAutoRepeatID = TCSSGridAutoRepeatValue(Other).FAutoRepeatID);
end;

{ repeat(auto-fill, ...) or repeat(auto-fit, ...): as often as fits. }
function TCSSGridAutoRepeatValue.CssText: UnicodeString;
begin
  Result := 'repeat(' + UnicodeString(kCSSValueNames[FAutoRepeatID]) + ', ' + inherited CssText + ')';
end;

{ TCSSGridIntegerRepeatValue }

{ Limit guards against repeat(1000000000, 1px). }
constructor TCSSGridIntegerRepeatValue.Create(Repetitions: TCSSPrimitiveValue; Limit: LongInt);
begin
  inherited Create(TCSSValueListSeparator.kSpace);
  FRepetitions := Repetitions;
  FLimit := Limit;
end;

procedure TCSSGridIntegerRepeatValue.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FRepetitions);
end;

procedure TCSSGridIntegerRepeatValue.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
begin
  inherited TakeFrom(Source, Map);
  FLimit := TCSSGridIntegerRepeatValue(Source).FLimit;
  FRepetitions := TCSSPrimitiveValue(Map.Map(TCSSGridIntegerRepeatValue(Source).FRepetitions));
end;

function TCSSGridIntegerRepeatValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := inherited Equals_(Other) and FRepetitions.SameAs(TCSSGridIntegerRepeatValue(Other).FRepetitions);
end;

function TCSSGridIntegerRepeatValue.CssText: UnicodeString;
begin
  Result := 'repeat(' + FRepetitions.CssText + ', ' + inherited CssText + ')';
end;

function TCSSGridIntegerRepeatValue.Clamp(Repetitions: Double): LongInt;
begin
  if Repetitions >= FLimit then Result := FLimit
  else if Repetitions > 0 then Result := Trunc(Repetitions)
  else Result := 0;
end;

{ Minus one if it depends on something, as sibling-count() does. }
function TCSSGridIntegerRepeatValue.GetRepetitionsIfKnown: LongInt;
var Value: Double;
begin
  if FRepetitions.GetValueIfKnown(Value) then Result := Clamp(Value) else Result := -1;
end;

function TCSSGridIntegerRepeatValue.ComputeRepetitions(Resolver: TCSSLengthResolver): LongInt;
begin
  Result := Clamp(FRepetitions.ComputeInteger(Resolver));
end;

{ TCSSGridTemplateAreasValue }

constructor TCSSGridTemplateAreasValue.Create(const Areas: TNamedGridAreas; RowCount, ColumnCount: LongInt);
begin
  inherited Create;
  Assert((RowCount > 0) and (ColumnCount > 0));
  FAreas := Areas;
  FRowCount := RowCount;
  FColumnCount := ColumnCount;
end;

function TCSSGridTemplateAreasValue.Equals_(Other: TCSSValue): Boolean;
begin
  { the text says it all }
  Result := CssText = Other.CssText;
end;

{ One string for each row, with a point where there is no area. }
function TCSSGridTemplateAreasValue.CssText: UnicodeString;

  function NameAt(Row, Column: LongInt): UnicodeString;
  var A: TNamedGridArea;
  begin
    for A in FAreas do
      if (Row >= A.Area.Rows.StartLine) and (Row < A.Area.Rows.EndLine) and (Column >= A.Area.Columns.StartLine) and
        (Column < A.Area.Columns.EndLine) then
        Exit(A.Name);
    Result := '.';
  end;

var Row, Column: LongInt;
begin
  Result := '';
  for Row := 0 to FRowCount - 1 do
  begin
    if Row > 0 then Result := Result + ' ';
    Result := Result + '"';
    for Column := 0 to FColumnCount - 1 do
    begin
      if Column > 0 then Result := Result + ' ';
      Result := Result + NameAt(Row, Column);
    end;
    Result := Result + '"';
  end;
end;

end.
