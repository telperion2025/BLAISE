{ blink.dom_geometry - points, rectangles, quads and matrices for scripts. After Chromium 150's
  third_party/blink/renderer/core/geometry/dom_point*.*, dom_rect*.*, dom_quad.* and dom_matrix*.*. Copyright 2014-2016
  The Chromium Authors. Pascal version copyright (c) 2026 telperion2025. BSD licence, see LICENSE. What is different
    here:
  - A matrix has the numbers of gfx::Transform and never a shorter form. }
unit blink.dom_geometry;

{$mode delphi}{$H+}{$implicitexceptions off}{$modeswitch nestedprocvars}

interface

uses
  gfx.geometry, gfx.transform, blink.heap, blink.script_wrappable, blink.v8_binding;

type
  TDOMPoint = class(TScriptWrappable)
  public
    X, Y, Z, W: Double;
    IsReadOnly: Boolean;
    constructor Create(AX, AY: Double; AZ: Double = 0; AW: Double = 1);
    function IdlInterface: LongInt; override;
  end;

  TDOMRect = class(TScriptWrappable)
  public
    X, Y, Width, Height: Double;
    IsReadOnly: Boolean;
    constructor Create(AX, AY, AWidth, AHeight: Double); overload;
    constructor Create(const R: TRectF); overload;
    function IdlInterface: LongInt; override;
    function Left: Double;
    function Top: Double;
    function Right: Double;
    function Bottom: Double;
  end;

  TDOMRectList = class(TScriptWrappable)
  public
    Rects: array of TDOMRect;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TDOMQuad = class(TScriptWrappable)
  public
    Points: array[0..3] of TDOMPoint;
    procedure Trace(Visitor: TVisitor); override;
    function IdlInterface: LongInt; override;
  end;

  TDOMMatrix = class(TScriptWrappable)
  public
    Matrix: TTransform;
    Is2D, IsReadOnly: Boolean;
    constructor Create(const M: TTransform; AIs2D: Boolean);
    function IdlInterface: LongInt; override;
  end;

{ of a list of functions as in CSS. False if it is wrong }
function TransformOfText(const Text: UnicodeString; out M: TTransform; out Is2D: Boolean): Boolean;
{ of a DOMMatrixInit or DOMMatrix2DInit. nil if it threw }
function MatrixOf(C: TCall; V: PIdlValue): TDOMMatrix;

procedure RegisterGeometry;

implementation

uses
  Math, v8.objects, v8.execution, v8.contexts, v8.js_objects, v8.object_, v8.roots, v8.string_,
    blink.idl,
  blink.css_parser_context, blink.css_parser_mode, blink.css_property_names, blink.css_value, blink.css_primitive_value,
  blink.css_value_text, blink.style_transform;

{ --- objects --- }

constructor TDOMPoint.Create(AX, AY, AZ, AW: Double);
begin
  inherited Create;
  X := AX;
  Y := AY;
  Z := AZ;
  W := AW;
end;

function TDOMPoint.IdlInterface: LongInt;
begin
  if IsReadOnly then Result := iDOMPointReadOnly else Result := iDOMPoint;
end;

constructor TDOMRect.Create(AX, AY, AWidth, AHeight: Double);
begin
  inherited Create;
  X := AX;
  Y := AY;
  Width := AWidth;
  Height := AHeight;
end;

constructor TDOMRect.Create(const R: TRectF);
begin
  Create(R.X, R.Y, R.Width, R.Height);
end;

function TDOMRect.IdlInterface: LongInt;
begin
  if IsReadOnly then Result := iDOMRectReadOnly else Result := iDOMRect;
end;

{ NaN if one of them is }
function Least(A, B: Double): Double;
begin
  if IsNan(A) or IsNan(B) then Result := NaN else Result := Min(A, B);
end;

function Largest(A, B: Double): Double;
begin
  if IsNan(A) or IsNan(B) then Result := NaN else Result := Max(A, B);
end;

function TDOMRect.Left: Double;
begin
  Result := Least(X, X + Width);
end;

function TDOMRect.Top: Double;
begin
  Result := Least(Y, Y + Height);
end;

function TDOMRect.Right: Double;
begin
  Result := Largest(X, X + Width);
end;

function TDOMRect.Bottom: Double;
begin
  Result := Largest(Y, Y + Height);
end;

procedure TDOMRectList.Trace(Visitor: TVisitor);
var
  I: SizeInt;
begin
  inherited Trace(Visitor);
  for I := 0 to High(Rects) do Visitor.Trace(Rects[I]);
end;

function TDOMRectList.IdlInterface: LongInt;
begin
  Result := iDOMRectList;
end;

procedure TDOMQuad.Trace(Visitor: TVisitor);
var
  I: LongInt;
begin
  inherited Trace(Visitor);
  for I := 0 to 3 do Visitor.Trace(Points[I]);
end;

function TDOMQuad.IdlInterface: LongInt;
begin
  Result := iDOMQuad;
end;

constructor TDOMMatrix.Create(const M: TTransform; AIs2D: Boolean);
begin
  inherited Create;
  Matrix := M;
  Is2D := AIs2D;
end;

function TDOMMatrix.IdlInterface: LongInt;
begin
  if IsReadOnly then Result := iDOMMatrixReadOnly else Result := iDOMMatrix;
end;

{ --- text --- }

function TransformOfText(const Text: UnicodeString; out M: TTransform; out Is2D: Boolean): Boolean;

  function IsAbsolute(Value: TCSSValue): Boolean;
  var
    I: LongInt;
  begin
    Result := True;
    if Value is TCSSValueList then
    begin
      for I := 0 to TCSSValueList(Value).Count - 1 do
        if not IsAbsolute(TCSSValueList(Value)[I]) then Exit(False);
    end
    else if Value is TCSSPrimitiveValue then
      Result := TCSSPrimitiveValue(Value).IsComputationallyIndependent and not TCSSPrimitiveValue(Value).IsPercentage;
  end;

var
  Value: TCSSValue;
begin
  M := TTransform.Translation(0, 0);
  Is2D := True;
  if Text = '' then Exit(True);
  Value := ParseValueText(TCSSPropertyID.kTransform, Text,
    TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode));
  if (Value = nil) or (Value is TCSSWideKeywordValue) or not IsAbsolute(Value) then Exit(False);
  ApplyTransformValue(Value, 1, TSizeF.Create(0, 0), M);
  Is2D := Pos('3d', Value.CssText) = 0;
  if Is2D then Is2D := M.Is2dTransform;
  Result := True;
end;

{ --- points and rectangles --- }

procedure SetJson(Obj: TTagged; Name: PAnsiChar; Value: Double);
begin
  SetField(Obj, Name, NewNumber(Value));
end;

function PointOf(V: PIdlValue): TDOMPoint;
begin
  Result := TDOMPoint.Create(V.FieldNumber('x'), V.FieldNumber('y'), V.FieldNumber('z'), V.FieldNumber('w'));
end;

procedure NewPoint(C: TCall);
var
  P: TDOMPoint;
begin
  P := TDOMPoint.Create(C.Number(0), C.Number(1), C.Number(2), C.Number(3));
  P.IsReadOnly := C.Interface_ = iDOMPointReadOnly;
  C.Return(P);
end;

procedure PointFromPoint(C: TCall);
var
  P: TDOMPoint;
begin
  P := PointOf(C.Args[0]);
  P.IsReadOnly := C.Interface_ = iDOMPointReadOnly;
  C.Return(P);
end;

function Coordinate(P: TDOMPoint; Name: AnsiChar): PDouble;
begin
  case Name of
    'x': Result := @P.X;
    'y': Result := @P.Y;
    'z': Result := @P.Z;
  else
    Result := @P.W;
  end;
end;

procedure GetCoordinate(C: TCall);
begin
  C.ReturnNumber(Coordinate(TDOMPoint(C.This), C.Member.Name[0])^);
end;

procedure SetCoordinate(C: TCall);
begin
  Coordinate(TDOMPoint(C.This), C.Member.Name[0])^ := C.Number(0);
end;

function PointJson(P: TDOMPoint): TTagged;
begin
  Result := NewPlainObject;
  SetJson(Result, 'x', P.X);
  SetJson(Result, 'y', P.Y);
  SetJson(Result, 'z', P.Z);
  SetJson(Result, 'w', P.W);
end;

procedure PointToJson(C: TCall);
begin
  C.ReturnValue(PointJson(TDOMPoint(C.This)));
end;

function Mapped(const M: TTransform; P: TDOMPoint): TDOMPoint;

  function Row(Index: LongInt): Double;
  begin
    Result := P.X * M.RC[Index, 0] + P.Y * M.RC[Index, 1] + P.Z * M.RC[Index, 2] + P.W * M.RC[Index, 3];
  end;

begin
  Result := TDOMPoint.Create(Row(0), Row(1), Row(2), Row(3));
end;

procedure TransformPointByMatrix(C: TCall);
var
  M: TDOMMatrix;
begin
  M := MatrixOf(C, C.Args[0]);
  if M <> nil then C.Return(Mapped(M.Matrix, TDOMPoint(C.This)));
end;

procedure NewRect(C: TCall);
var
  R: TDOMRect;
begin
  R := TDOMRect.Create(C.Number(0), C.Number(1), C.Number(2), C.Number(3));
  R.IsReadOnly := C.Interface_ = iDOMRectReadOnly;
  C.Return(R);
end;

function RectOf(V: PIdlValue): TDOMRect;
begin
  Result := TDOMRect.Create(V.FieldNumber('x'), V.FieldNumber('y'), V.FieldNumber('width'), V.FieldNumber('height'));
end;

procedure RectFromRect(C: TCall);
var
  R: TDOMRect;
begin
  R := RectOf(C.Args[0]);
  R.IsReadOnly := C.Interface_ = iDOMRectReadOnly;
  C.Return(R);
end;

{ x, y, width, height, top, right, bottom, left }
function SideOf(C: TCall): LongInt;
begin
  if C.Member.Code >= DOMRect_x then Result := C.Member.Code - DOMRect_x
  else Result := C.Member.Code - DOMRectReadOnly_x;
end;

procedure GetSideOfRect(C: TCall);
var
  R: TDOMRect;
begin
  R := TDOMRect(C.This);
  case SideOf(C) of
    0: C.ReturnNumber(R.X);
    1: C.ReturnNumber(R.Y);
    2: C.ReturnNumber(R.Width);
    3: C.ReturnNumber(R.Height);
    7: C.ReturnNumber(R.Left);
    4: C.ReturnNumber(R.Top);
    5: C.ReturnNumber(R.Right);
    6: C.ReturnNumber(R.Bottom);
  end;
end;

procedure SetSideOfRect(C: TCall);
var
  R: TDOMRect;
begin
  R := TDOMRect(C.This);
  case SideOf(C) of
    0: R.X := C.Number(0);
    1: R.Y := C.Number(0);
    2: R.Width := C.Number(0);
    3: R.Height := C.Number(0);
  end;
end;

procedure RectToJson(C: TCall);
var
  R: TDOMRect;
  Json: TTagged;
begin
  R := TDOMRect(C.This);
  Json := NewPlainObject;
  SetJson(Json, 'x', R.X);
  SetJson(Json, 'y', R.Y);
  SetJson(Json, 'width', R.Width);
  SetJson(Json, 'height', R.Height);
  SetJson(Json, 'top', R.Top);
  SetJson(Json, 'right', R.Right);
  SetJson(Json, 'bottom', R.Bottom);
  SetJson(Json, 'left', R.Left);
  C.ReturnValue(Json);
end;

function CountRects(Obj: TScriptWrappable): LongWord;
begin
  Result := Length(TDOMRectList(Obj).Rects);
end;

procedure RectsLength(C: TCall);
begin
  C.ReturnInt(CountRects(C.This));
end;

procedure RectsItem(C: TCall);
begin
  if C.Int(0) < Length(TDOMRectList(C.This).Rects) then C.Return(TDOMRectList(C.This).Rects[C.Int(0)])
  else C.ReturnNull;
end;

{ --- quads --- }

procedure NewQuad(C: TCall);
var
  Q: TDOMQuad;
  I: LongInt;
begin
  Q := TDOMQuad.Create;
  for I := 0 to 3 do Q.Points[I] := PointOf(C.Args[I]);
  C.Return(Q);
end;

procedure QuadFromRect(C: TCall);
var
  Q: TDOMQuad;
  R: TDOMRect;
begin
  Q := TDOMQuad.Create;
  R := RectOf(C.Args[0]);
  Q.Points[0] := TDOMPoint.Create(R.X, R.Y);
  Q.Points[1] := TDOMPoint.Create(R.X + R.Width, R.Y);
  Q.Points[2] := TDOMPoint.Create(R.X + R.Width, R.Y + R.Height);
  Q.Points[3] := TDOMPoint.Create(R.X, R.Y + R.Height);
  C.Return(Q);
end;

procedure QuadFromQuad(C: TCall);
const
  kNames: array[0..3] of PAnsiChar = ('p1', 'p2', 'p3', 'p4');
var
  Q: TDOMQuad;
  I: LongInt;
begin
  Q := TDOMQuad.Create;
  for I := 0 to 3 do
    if C.Args[0].Field(kNames[I]) <> nil then Q.Points[I] := PointOf(C.Args[0].Field(kNames[I]))
    else Q.Points[I] := TDOMPoint.Create(0, 0);
  C.Return(Q);
end;

procedure GetPointOfQuad(C: TCall);
begin
  C.Return(TDOMQuad(C.This).Points[Ord(C.Member.Name[1]) - Ord('1')]);
end;

procedure GetBounds(C: TCall);
var
  P: TDOMPoint;
  Left, Top, Right, Bottom: Double;
  I: LongInt;
begin
  P := TDOMQuad(C.This).Points[0];
  Left := P.X;
  Right := P.X;
  Top := P.Y;
  Bottom := P.Y;
  for I := 1 to 3 do
  begin
    P := TDOMQuad(C.This).Points[I];
    Left := Least(Left, P.X);
    Right := Largest(Right, P.X);
    Top := Least(Top, P.Y);
    Bottom := Largest(Bottom, P.Y);
  end;
  C.Return(TDOMRect.Create(Left, Top, Right - Left, Bottom - Top));
end;

procedure QuadToJson(C: TCall);
const
  kNames: array[0..3] of PAnsiChar = ('p1', 'p2', 'p3', 'p4');
var
  Json: TTagged;
  I: LongInt;
begin
  Json := NewPlainObject;
  for I := 0 to 3 do SetField(Json, kNames[I], PointJson(TDOMQuad(C.This).Points[I]));
  C.ReturnValue(Json);
end;

{ --- matrices --- }

type
  TPlace = record
    Row, Col: LongInt;
  end;

const
  { of a to f }
  kShortPlaces: array['a'..'f'] of TPlace = ((Row: 0; Col: 0), (Row: 1; Col: 0), (Row: 0; Col: 1), (Row: 1; Col: 1),
    (Row: 0; Col: 3), (Row: 1; Col: 3));

function PlaceOf(Name: PAnsiChar): TPlace;
begin
  if Name[1] = #0 then Exit(kShortPlaces[Name[0]]);
  Result.Col := Ord(Name[1]) - Ord('1');
  Result.Row := Ord(Name[2]) - Ord('1');
end;

{ -0 counts as 0 }
function IsFlat(const M: TTransform): Boolean;
begin
  Result := (M.RC[2, 0] = 0) and (M.RC[3, 0] = 0) and (M.RC[2, 1] = 0) and (M.RC[3, 1] = 0) and (M.RC[0, 2] = 0) and
    (M.RC[1, 2] = 0) and (M.RC[3, 2] = 0) and (M.RC[2, 3] = 0) and (M.RC[2, 2] = 1) and (M.RC[3, 3] = 1);
end;

{ of a dictionary. nil if it threw }
function MatrixOf(C: TCall; V: PIdlValue): TDOMMatrix;
const
  kPairs: array[0..5, 0..1] of PAnsiChar = (('a', 'm11'), ('b', 'm12'), ('c', 'm21'), ('d', 'm22'), ('e', 'm41'),
    ('f', 'm42'));
  kOthers: array[0..9] of PAnsiChar = ('m13', 'm14', 'm23', 'm24', 'm31', 'm32', 'm33', 'm34', 'm43', 'm44');
var
  M: TTransform;
  I: LongInt;
  Short, Long: PIdlValue;
  Place: TPlace;
begin
  Result := nil;
  M := TTransform.Translation(0, 0);
  for I := 0 to 5 do
  begin
    Short := V.Field(kPairs[I, 0]);
    Long := V.Field(kPairs[I, 1]);
    if (Short <> nil) and (Long <> nil) and (Short.Number <> Long.Number) and
      not (IsNan(Short.Number) and IsNan(Long.Number)) then
    begin
      C.ThrowType('Property mismatch on matrix initialization.');
      Exit;
    end;
    if Long = nil then Long := Short;
    Place := PlaceOf(kPairs[I, 1]);
    if Long <> nil then M.RC[Place.Row, Place.Col] := Long.Number;
  end;
  for I := 0 to High(kOthers) do
  begin
    Long := V.Field(kOthers[I]);
    Place := PlaceOf(kOthers[I]);
    if Long <> nil then M.RC[Place.Row, Place.Col] := Long.Number;
  end;
  if (V.Field('is2D') <> nil) and V.FieldFlag('is2D') and not IsFlat(M) then
  begin
    C.ThrowType('The is2D member is set to true but the input matrix is a 3d matrix.');
    Exit;
  end;
  Result := TDOMMatrix.Create(M, IsFlat(M) and ((V.Field('is2D') = nil) or V.FieldFlag('is2D')));
end;

{ of 6 or 16 }
function MatrixOfNumbers(C: TCall; const Numbers: array of Double): TDOMMatrix;
begin
  case Length(Numbers) of
    6: Result := TDOMMatrix.Create(TTransform.Affine(Numbers[0], Numbers[1], Numbers[2], Numbers[3], Numbers[4],
        Numbers[5]), True);
    16: Result := TDOMMatrix.Create(TTransform.ColMajor(Numbers), False);
  else
    C.ThrowType('The sequence must contain 6 elements for a 2D matrix or 16 elements for a 3D matrix.');
    Result := nil;
  end;
end;

procedure ReturnMatrix(C: TCall; M: TDOMMatrix);
begin
  if M = nil then Exit;
  M.IsReadOnly := C.Interface_ = iDOMMatrixReadOnly;
  C.Return(M);
end;

procedure NewMatrix(C: TCall);
var
  Numbers: array of Double;
  M: TTransform;
  Is2D: Boolean;
  I: SizeInt;
begin
  if not C.Has(0) then
  begin
    ReturnMatrix(C, TDOMMatrix.Create(TTransform.Translation(0, 0), True));
    Exit;
  end;
  if C.Args[0].Kind = TIdlKind.kDOMString then
  begin
    if TransformOfText(C.Text(0), M, Is2D) then ReturnMatrix(C, TDOMMatrix.Create(M, Is2D))
    else C.Throw(TDOMExceptionCode.kSyntaxError, 'Failed to parse ''' + C.Text(0) + '''.');
    Exit;
  end;
  SetLength(Numbers, Length(C.Args[0].Items));
  for I := 0 to High(Numbers) do Numbers[I] := C.Args[0].Items[I].Number;
  ReturnMatrix(C, MatrixOfNumbers(C, Numbers));
end;

procedure MatrixFromMatrix(C: TCall);
begin
  ReturnMatrix(C, MatrixOf(C, C.Args[0]));
end;

procedure MatrixFromArray(C: TCall);
var
  Bytes: RawByteString;
  Numbers: array of Double;
  I: SizeInt;
begin
  Bytes := BytesOf(C.Value(0));
  if Pos('32', C.Member.Name) > 0 then
  begin
    SetLength(Numbers, Length(Bytes) div 4);
    for I := 0 to High(Numbers) do Numbers[I] := PSingle(@Bytes[1])[I];
  end
  else
  begin
    SetLength(Numbers, Length(Bytes) div 8);
    for I := 0 to High(Numbers) do Numbers[I] := PDouble(@Bytes[1])[I];
  end;
  ReturnMatrix(C, MatrixOfNumbers(C, Numbers));
end;

procedure GetCell(C: TCall);
begin
  with PlaceOf(C.Member.Name) do C.ReturnNumber(TDOMMatrix(C.This).Matrix.RC[Row, Col]);
end;

procedure SetCell(C: TCall);
var
  M: TDOMMatrix;
  Place: TPlace;
begin
  M := TDOMMatrix(C.This);
  Place := PlaceOf(C.Member.Name);
  M.Matrix.RC[Place.Row, Place.Col] := C.Number(0);
  if (Place.Row in [2, 3]) or (Place.Col = 2) then
    if Place.Row = Place.Col then M.Is2D := M.Is2D and (C.Number(0) = 1)
    else M.Is2D := M.Is2D and (C.Number(0) = 0);
end;

procedure GetIs2D(C: TCall); begin C.ReturnFlag(TDOMMatrix(C.This).Is2D); end;
procedure GetIsIdentity(C: TCall); begin C.ReturnFlag(TDOMMatrix(C.This).Matrix.IsIdentity); end;

procedure Move(M: TDOMMatrix; X, Y, Z: Double);
begin
  if (X = 0) and (Y = 0) and (Z = 0) then Exit;
  if Z <> 0 then M.Is2D := False;
  M.Matrix.PreConcat(TTransform.ColMajor([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, X, Y, Z, 1]));
end;

procedure Stretch(M: TDOMMatrix; X, Y, Z, FromX, FromY, FromZ: Double);
begin
  if (Z <> 1) or (FromZ <> 0) then M.Is2D := False;
  if (X = 1) and (Y = 1) and (Z = 1) then Exit;
  Move(M, FromX, FromY, FromZ);
  M.Matrix.PreConcat(TTransform.ColMajor([X, 0, 0, 0, 0, Y, 0, 0, 0, 0, Z, 0, 0, 0, 0, 1]));
  Move(M, -FromX, -FromY, -FromZ);
end;

{ the matrix itself, or a copy that may be changed }
function Target(C: TCall): TDOMMatrix;
begin
  Result := TDOMMatrix(C.This);
  if Pos('Self', C.Member.Name) = 0 then Result := TDOMMatrix.Create(Result.Matrix, Result.Is2D);
end;

procedure Translate(C: TCall);
var
  M: TDOMMatrix;
begin
  M := Target(C);
  Move(M, C.Number(0), C.Number(1), C.Number(2));
  C.Return(M);
end;

procedure Scale(C: TCall);
var
  M: TDOMMatrix;
  Y: Double;
begin
  M := Target(C);
  if C.Has(1) then Y := C.Number(1) else Y := C.Number(0);
  Stretch(M, C.Number(0), Y, C.Number(2), C.Number(3), C.Number(4), C.Number(5));
  C.Return(M);
end;

procedure ScaleNonUniform(C: TCall);
var
  M: TDOMMatrix;
begin
  M := Target(C);
  Stretch(M, C.Number(0), C.Number(1), 1, 0, 0, 0);
  C.Return(M);
end;

procedure Scale3d(C: TCall);
var
  M: TDOMMatrix;
begin
  M := Target(C);
  Stretch(M, C.Number(0), C.Number(0), C.Number(0), C.Number(1), C.Number(2), C.Number(3));
  C.Return(M);
end;

procedure Rotate(C: TCall);
var
  M: TDOMMatrix;
  X, Y, Z: Double;
begin
  M := Target(C);
  X := C.Number(0);
  Y := 0;
  Z := 0;
  if C.Has(1) then
  begin
    Y := C.Number(1);
    if C.Has(2) then Z := C.Number(2);
  end
  else
  begin
    Z := X;
    X := 0;
  end;
  if Z <> 0 then M.Matrix.RotateAboutZAxis(Z);
  if Y <> 0 then M.Matrix.RotateAboutYAxis(Y);
  if X <> 0 then M.Matrix.RotateAboutXAxis(X);
  if (X <> 0) or (Y <> 0) then M.Is2D := False;
  C.Return(M);
end;

procedure RotateFromVector(C: TCall);
var
  M: TDOMMatrix;
begin
  M := Target(C);
  M.Matrix.RotateAboutZAxis(RadToDeg(ArcTan2(C.Number(1), C.Number(0))));
  C.Return(M);
end;

procedure RotateAxisAngle(C: TCall);
var
  M: TDOMMatrix;
begin
  M := Target(C);
  M.Matrix.RotateAbout(C.Number(0), C.Number(1), C.Number(2), C.Number(3));
  if (C.Number(0) <> 0) or (C.Number(1) <> 0) then M.Is2D := False;
  C.Return(M);
end;

procedure SkewX(C: TCall);
var
  M: TDOMMatrix;
begin
  M := Target(C);
  M.Matrix.Skew(C.Number(0), 0);
  C.Return(M);
end;

procedure SkewY(C: TCall);
var
  M: TDOMMatrix;
begin
  M := Target(C);
  M.Matrix.Skew(0, C.Number(0));
  C.Return(M);
end;

procedure Multiply(C: TCall);
var
  M, Other: TDOMMatrix;
begin
  M := Target(C);
  Other := MatrixOf(C, C.Args[0]);
  if Other = nil then Exit;
  if not Other.Is2D then M.Is2D := False;
  if C.Member.Name = 'preMultiplySelf' then M.Matrix := Other.Matrix * M.Matrix
  else M.Matrix := M.Matrix * Other.Matrix;
  C.Return(M);
end;

procedure Flip(C: TCall);
var
  M: TDOMMatrix;
  I, Col: LongInt;
begin
  M := Target(C);
  Col := Ord(C.Member.Name = 'flipY');
  for I := 0 to 3 do M.Matrix.RC[I, Col] := -M.Matrix.RC[I, Col];
  C.Return(M);
end;

procedure Invert(C: TCall);
var
  M: TDOMMatrix;
  Inverse: TTransform;
  Row, Col: LongInt;
begin
  M := Target(C);
  if M.Matrix.GetInverse(Inverse) then M.Matrix := Inverse
  else
  begin
    for Row := 0 to 3 do
      for Col := 0 to 3 do M.Matrix.RC[Row, Col] := NaN;
    M.Is2D := False;
  end;
  C.Return(M);
end;

procedure TransformPoint(C: TCall);
begin
  C.Return(Mapped(TDOMMatrix(C.This).Matrix, PointOf(C.Args[0])));
end;

procedure ToFloatArray(C: TCall);
var
  M: TTransform;
  Bytes: RawByteString;
  Is32: Boolean;
  I: LongInt;
  Buffer: TTagged;
begin
  M := TDOMMatrix(C.This).Matrix;
  Is32 := Pos('32', C.Member.Name) > 0;
  SetLength(Bytes, 128 shr Ord(Is32));
  for I := 0 to 15 do
    if Is32 then PSingle(@Bytes[1])[I] := M.RC[I mod 4, I div 4] else PDouble(@Bytes[1])[I] := M.RC[I mod 4, I div 4];
  Buffer := NewBuffer(Bytes);
  if Is32 then C.ReturnValue(Construct(Native(TNativeSlot.sFloat32Array), [Buffer]))
  else C.ReturnValue(Construct(Native(TNativeSlot.sFloat64Array), [Buffer]));
end;

procedure MatrixText(C: TCall);
var
  M: TDOMMatrix;
  Text: UnicodeString;
  I: LongInt;

  procedure Add(Value: Double);
  begin
    if IsNan(Value) or IsInfinite(Value) then
    begin
      if not C.HasThrown then
        C.Throw(TDOMExceptionCode.kInvalidStateError,
          'DOMMatrix cannot be serialized with NaN or Infinity values.');
      Exit;
    end;
    if Text[Length(Text)] <> '(' then Text := Text + ', ';
    Text := Text + ToUnicodeString(NumberToString(NewNumber(Value)));
  end;

begin
  M := TDOMMatrix(C.This);
  if M.Is2D then
  begin
    Text := 'matrix(';
    for I := 0 to 5 do Add(M.Matrix.RC[I and 1, (I div 2) + Ord(I >= 4)]);
  end
  else
  begin
    Text := 'matrix3d(';
    for I := 0 to 15 do Add(M.Matrix.RC[I mod 4, I div 4]);
  end;
  if not C.HasThrown then C.ReturnText(Text + ')');
end;

procedure MatrixToJson(C: TCall);
const
  kNames: array[0..21] of PAnsiChar = ('a', 'b', 'c', 'd', 'e', 'f', 'm11', 'm12', 'm13', 'm14', 'm21', 'm22', 'm23',
    'm24', 'm31', 'm32', 'm33', 'm34', 'm41', 'm42', 'm43', 'm44');
var
  Json: TTagged;
  M: TDOMMatrix;
  I: LongInt;
begin
  M := TDOMMatrix(C.This);
  Json := NewPlainObject;
  for I := 0 to High(kNames) do
    with PlaceOf(kNames[I]) do SetJson(Json, kNames[I], M.Matrix.RC[Row, Col]);
  if M.Is2D then SetField(Json, 'is2D', TrueValue) else SetField(Json, 'is2D', FalseValue);
  if M.Matrix.IsIdentity then SetField(Json, 'isIdentity', TrueValue) else SetField(Json, 'isIdentity', FalseValue);
  C.ReturnValue(Json);
end;

procedure SetMatrixValue(C: TCall);
var
  M: TTransform;
  Is2D: Boolean;
begin
  if not TransformOfText(C.Text(0), M, Is2D) then
  begin
    C.Throw(TDOMExceptionCode.kSyntaxError, 'Failed to parse ''' + C.Text(0) + '''.');
    Exit;
  end;
  TDOMMatrix(C.This).Matrix := M;
  TDOMMatrix(C.This).Is2D := Is2D;
  C.Return(C.This);
end;

procedure RegisterGeometry;
var
  Code: LongInt;
  S: PSpecialHandlers;
begin
  Method(DOMPointReadOnly_constructor, NewPoint);
  Method(DOMPoint_constructor, NewPoint);
  Method(DOMPointReadOnly_fromPoint, PointFromPoint);
  Method(DOMPoint_fromPoint, PointFromPoint);
  Method(DOMPointReadOnly_matrixTransform, TransformPointByMatrix);
  Method(DOMPointReadOnly_toJSON, PointToJson);
  for Code in [0..3] do
  begin
    Getter(DOMPointReadOnly_x + Code, GetCoordinate);
    Attribute(DOMPoint_x + Code, GetCoordinate, SetCoordinate);
    Attribute(DOMRect_x + Code, GetSideOfRect, SetSideOfRect);
    Getter(DOMQuad_p1 + Code, GetPointOfQuad);
  end;
  Method(DOMRectReadOnly_constructor, NewRect);
  Method(DOMRect_constructor, NewRect);
  Method(DOMRectReadOnly_fromRect, RectFromRect);
  Method(DOMRect_fromRect, RectFromRect);
  Method(DOMRectReadOnly_toJSON, RectToJson);
  for Code := DOMRectReadOnly_x to DOMRectReadOnly_left do Getter(Code, GetSideOfRect);
  Getter(DOMRectList_length, RectsLength);
  Method(DOMRectList_item, RectsItem);
  S := SpecialHandlers(iDOMRectList);
  S.Length := CountRects;
  S.Item := RectsItem;

  Method(DOMQuad_constructor, NewQuad);
  Method(DOMQuad_fromRect, QuadFromRect);
  Method(DOMQuad_fromQuad, QuadFromQuad);
  Method(DOMQuad_getBounds, GetBounds);
  Method(DOMQuad_toJSON, QuadToJson);

  Method(DOMMatrixReadOnly_constructor, NewMatrix);
  Method(DOMMatrix_constructor, NewMatrix);
  Method(DOMMatrixReadOnly_fromMatrix, MatrixFromMatrix);
  Method(DOMMatrix_fromMatrix, MatrixFromMatrix);
  Method(DOMMatrixReadOnly_fromFloat32Array, MatrixFromArray);
  Method(DOMMatrixReadOnly_fromFloat64Array, MatrixFromArray);
  Method(DOMMatrix_fromFloat32Array, MatrixFromArray);
  Method(DOMMatrix_fromFloat64Array, MatrixFromArray);
  for Code := 0 to 21 do
  begin
    Getter(DOMMatrixReadOnly_a + Code, GetCell);
    Attribute(DOMMatrix_a + Code, GetCell, SetCell);
  end;
  Getter(DOMMatrixReadOnly_is2D, GetIs2D);
  Getter(DOMMatrixReadOnly_isIdentity, GetIsIdentity);
  Method(DOMMatrixReadOnly_translate, Translate);
  Method(DOMMatrix_translateSelf, Translate);
  Method(DOMMatrixReadOnly_scale, Scale);
  Method(DOMMatrix_scaleSelf, Scale);
  Method(DOMMatrixReadOnly_scaleNonUniform, ScaleNonUniform);
  Method(DOMMatrixReadOnly_scale3d, Scale3d);
  Method(DOMMatrix_scale3dSelf, Scale3d);
  Method(DOMMatrixReadOnly_rotate, Rotate);
  Method(DOMMatrix_rotateSelf, Rotate);
  Method(DOMMatrixReadOnly_rotateFromVector, RotateFromVector);
  Method(DOMMatrix_rotateFromVectorSelf, RotateFromVector);
  Method(DOMMatrixReadOnly_rotateAxisAngle, RotateAxisAngle);
  Method(DOMMatrix_rotateAxisAngleSelf, RotateAxisAngle);
  Method(DOMMatrixReadOnly_skewX, SkewX);
  Method(DOMMatrix_skewXSelf, SkewX);
  Method(DOMMatrixReadOnly_skewY, SkewY);
  Method(DOMMatrix_skewYSelf, SkewY);
  Method(DOMMatrixReadOnly_multiply, Multiply);
  Method(DOMMatrix_multiplySelf, Multiply);
  Method(DOMMatrix_preMultiplySelf, Multiply);
  Method(DOMMatrixReadOnly_flipX, Flip);
  Method(DOMMatrixReadOnly_flipY, Flip);
  Method(DOMMatrixReadOnly_inverse, Invert);
  Method(DOMMatrix_invertSelf, Invert);
  Method(DOMMatrixReadOnly_transformPoint, TransformPoint);
  Method(DOMMatrixReadOnly_toFloat32Array, ToFloatArray);
  Method(DOMMatrixReadOnly_toFloat64Array, ToFloatArray);
  Method(DOMMatrixReadOnly_toString, MatrixText);
  Method(DOMMatrixReadOnly_toJSON, MatrixToJson);
  Method(DOMMatrix_setMatrixValue, SetMatrixValue);
end;

end.
