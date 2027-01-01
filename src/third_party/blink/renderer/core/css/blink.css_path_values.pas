{ blink.css_path_values - path() and shape(). After Chromium 150's
  third_party/blink/renderer/core/css/css_path_value.*, css_shape_value.* and style/style_shape.h.
  Copyright 2013-2025 The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE. }
unit blink.css_path_values;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.css_value_keywords, blink.css_value, blink.svg_path;

type
  TCSSPathValue = class(TCSSValue)
  private
    FSegments: TSVGPathSegments;
    FIsEvenOdd, FIsComputed: Boolean;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { IsComputed: it is written with all points from the origin }
    constructor Create(const Segments: TSVGPathSegments; IsEvenOdd: Boolean = False; IsComputed: Boolean = False);
    function CssText: UnicodeString; override;
    property Segments: TSVGPathSegments read FSegments;
    property IsEvenOdd: Boolean read FIsEvenOdd;
  end;

  { such as "curve by 10px 20% with 1px 2px from end". A part that a command has not is nil }
  TCSSShapeCommand = class(TCSSCompoundValue)
  private
    FCommand: TSVGPathSegType;
    FOrigins: array[0..1] of TCSSValueID;
    FIsLarge, FIsClockwise: Boolean;
  protected
    procedure TakeFrom(Source: TCSSValue; Map: TCSSValueMap); override;
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    { EndPoint is a pair, but for hline and vline }
    constructor Create(Command: TSVGPathSegType; EndPoint: TCSSValue);
    constructor CreateCurve(Command: TSVGPathSegType; EndPoint, Control1, Control2: TCSSValue;
      Origin1, Origin2: TCSSValueID);
    { Radius is one length for both directions, or a pair }
    constructor CreateArc(Command: TSVGPathSegType; EndPoint, Radius, Angle: TCSSValue; IsLarge, IsClockwise: Boolean);
    { the same with other parts }
    function WithParts(EndPoint, Control1, Control2, Radius, Angle: TCSSValue): TCSSShapeCommand;
    function CssText: UnicodeString; override;
    property Command: TSVGPathSegType read FCommand;
    property EndPoint: TCSSValue index 0 read GetPart;
    { of a smooth curve and one with one control point only the first is there }
    property Control1: TCSSValue index 1 read GetPart;
    property Control2: TCSSValue index 2 read GetPart;
    { start, end or origin }
    property Origin1: TCSSValueID read FOrigins[0];
    property Origin2: TCSSValueID read FOrigins[1];
    property Radius: TCSSValue index 3 read GetPart;
    property Angle: TCSSValue index 4 read GetPart;
    property IsLarge: Boolean read FIsLarge;
    property IsClockwise: Boolean read FIsClockwise;
  end;

  { its values are the commands }
  TCSSShapeValue = class(TCSSValue)
  private
    FOrigin: TCSSValue;
    FCommands: TArray<TCSSShapeCommand>;
    FIsEvenOdd: Boolean;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(IsEvenOdd: Boolean; Origin: TCSSValue; const Commands: TArray<TCSSShapeCommand>);
    function Mapped(Map: TCSSValueMap): TCSSValue; override;
    procedure Trace(Visitor: TVisitor); override;
    function HasRandomFunctions: Boolean; override;
    function CssText: UnicodeString; override;
    property Origin: TCSSValue read FOrigin;
    property Commands: TArray<TCSSShapeCommand> read FCommands;
    property IsEvenOdd: Boolean read FIsEvenOdd;
  end;

implementation

uses blink.css_primitive_value;

type
  T = TSVGPathSegType;

{ TCSSPathValue }

constructor TCSSPathValue.Create(const Segments: TSVGPathSegments; IsEvenOdd, IsComputed: Boolean);
begin
  inherited Create;
  FSegments := Segments;
  FIsEvenOdd := IsEvenOdd;
  FIsComputed := IsComputed;
end;

function TCSSPathValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := (FIsEvenOdd = TCSSPathValue(Other).FIsEvenOdd) and SameSegments(FSegments, TCSSPathValue(Other).FSegments);
end;

{ A computed value is written with all its points absolute. }
function TCSSPathValue.CssText: UnicodeString;
begin
  Result := 'path(';
  if FIsEvenOdd then
    Result := Result + 'evenodd, ';
  if FIsComputed then
    Result := Result + '"' + TextOfPath(AbsoluteSegments(FSegments)) + '")'
  else
    Result := Result + '"' + TextOfPath(FSegments) + '")';
end;

{ TCSSShapeCommand }

{ The parts are kept in one list, so that comparing, mapping and tracing are done once by the base class. }
constructor TCSSShapeCommand.Create(Command: TSVGPathSegType; EndPoint: TCSSValue);
begin
  CreateOf([EndPoint, nil, nil, nil, nil]);
  FCommand := Command;
end;

constructor TCSSShapeCommand.CreateCurve(Command: TSVGPathSegType; EndPoint, Control1, Control2: TCSSValue;
  Origin1, Origin2: TCSSValueID);
begin
  CreateOf([EndPoint, Control1, Control2, nil, nil]);
  FCommand := Command;
  FOrigins[0] := Origin1;
  FOrigins[1] := Origin2;
end;

constructor TCSSShapeCommand.CreateArc(Command: TSVGPathSegType; EndPoint, Radius, Angle: TCSSValue;
  IsLarge, IsClockwise: Boolean);
begin
  CreateOf([EndPoint, nil, nil, Radius, Angle]);
  FCommand := Command;
  FIsLarge := IsLarge;
  FIsClockwise := IsClockwise;
end;

{ What is not itself a value. }
procedure TCSSShapeCommand.TakeFrom(Source: TCSSValue; Map: TCSSValueMap);
var
  Other: TCSSShapeCommand;
begin
  Other := TCSSShapeCommand(Source);
  FCommand := Other.FCommand;
  FOrigins := Other.FOrigins;
  FIsLarge := Other.FIsLarge;
  FIsClockwise := Other.FIsClockwise;
end;

function TCSSShapeCommand.WithParts(EndPoint, Control1, Control2, Radius, Angle: TCSSValue): TCSSShapeCommand;
begin
  Result := TCSSShapeCommand.CreateOf([EndPoint, Control1, Control2, Radius, Angle]);
  Result.TakeFrom(Self, nil);
end;

function TCSSShapeCommand.Equals_(Other: TCSSValue): Boolean;
var
  O: TCSSShapeCommand;
begin
  O := TCSSShapeCommand(Other);
  Result := inherited Equals_(Other) and (FCommand = O.FCommand) and (FOrigins[0] = O.FOrigins[0])
    and (FOrigins[1] = O.FOrigins[1]) and (FIsLarge = O.FIsLarge) and (FIsClockwise = O.FIsClockwise);
end;

{ Such as "line to 10px 20px" or "arc by 1em 1em of 5px cw". }
function TCSSShapeCommand.CssText: UnicodeString;
const
  kNames: array[T.kMoveToAbs..T.kCurveToQuadraticSmoothRel] of string[6] = ('move', 'move', 'line', 'line', 'curve',
    'curve', 'curve', 'curve', 'arc', 'arc', 'hline', 'hline', 'vline',
    'vline', 'smooth', 'smooth', 'smooth', 'smooth');
  kWays: array[Boolean] of string[4] = (' to ', ' by ');

  function ControlText(Point: TCSSValue; Origin: TCSSValueID): UnicodeString;
  const
    { What a control point is measured from if nothing is said. The odd commands are the relative ones. }
    kUsual: array[Boolean] of TCSSValueID = (TCSSValueID.kOrigin, TCSSValueID.kStart);
  begin
    Result := Point.CssText;
    if Origin <> kUsual[Odd(Ord(FCommand))] then
      Result := Result + ' from ' + GetCSSValueName(Origin);
  end;

begin
  if FCommand = T.kClosePath then
    Exit('close');
  Result := UnicodeString(kNames[FCommand]) + UnicodeString(kWays[Odd(Ord(FCommand))]) + EndPoint.CssText;
  if Control1 <> nil then
    Result := Result + ' with ' + ControlText(Control1, Origin1);
  if Control2 <> nil then
    Result := Result + ' / ' + ControlText(Control2, Origin2);
  if Radius = nil then
    Exit;
  Result := Result + ' of ' + Radius.CssText;
  if FIsClockwise then
    Result := Result + ' cw';
  if FIsLarge then
    Result := Result + ' large';
  if not (Angle is TCSSNumericLiteralValue) or (TCSSNumericLiteralValue(Angle).DoubleValue <> 0) then
    Result := Result + ' rotate ' + Angle.CssText;
end;

{ TCSSShapeValue }

constructor TCSSShapeValue.Create(IsEvenOdd: Boolean; Origin: TCSSValue; const Commands: TArray<TCSSShapeCommand>);
begin
  inherited Create;
  FIsEvenOdd := IsEvenOdd;
  FOrigin := Origin;
  FCommands := Commands;
end;

{ The same object if nothing changed. }
function TCSSShapeValue.Mapped(Map: TCSSValueMap): TCSSValue;
var
  Commands: TArray<TCSSShapeCommand>;
  I: SizeInt;
begin
  Commands := nil;
  SetLength(Commands, Length(FCommands));
  for I := 0 to High(Commands) do
    Commands[I] := TCSSShapeCommand(Map.Map(FCommands[I]));
  Result := TCSSShapeValue.Create(FIsEvenOdd, Map.Map(FOrigin), Commands);
  if Equals_(Result) then
    Result := Self;
end;

procedure TCSSShapeValue.Trace(Visitor: TVisitor);
var
  Command: TCSSShapeCommand;
begin
  Visitor.Trace(FOrigin);
  for Command in FCommands do
    Visitor.Trace(Command);
end;

function TCSSShapeValue.HasRandomFunctions: Boolean;
var
  Command: TCSSShapeCommand;
begin
  Result := FOrigin.HasRandomFunctions;
  for Command in FCommands do
    Result := Result or Command.HasRandomFunctions;
end;

function TCSSShapeValue.Equals_(Other: TCSSValue): Boolean;
var
  O: TCSSShapeValue;
  I: SizeInt;
begin
  O := TCSSShapeValue(Other);
  if (FIsEvenOdd <> O.FIsEvenOdd) or (Length(FCommands) <> Length(O.FCommands)) or not FOrigin.SameAs(O.FOrigin) then
    Exit(False);
  for I := 0 to High(FCommands) do
    if not FCommands[I].SameAs(O.FCommands[I]) then
      Exit(False);
  Result := True;
end;

{ All commands, separated by commas. }
function TCSSShapeValue.CssText: UnicodeString;
var
  Command: TCSSShapeCommand;
begin
  Result := 'shape(';
  if FIsEvenOdd then
    Result := Result + 'evenodd ';
  Result := Result + 'from ' + FOrigin.CssText;
  for Command in FCommands do
    Result := Result + ', ' + Command.CssText;
  Result := Result + ')';
end;

end.
