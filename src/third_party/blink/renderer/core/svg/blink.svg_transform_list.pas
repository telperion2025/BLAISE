{ blink.svg_transform_list - the attributes transform, gradientTransform and patternTransform. After Chromium 150's
  third_party/blink/renderer/core/svg/: svg_transform_list.* and svg_transform.*. Copyright (C) 2004, 2005, 2008
  Nikolas Zimmermann, 2004-2006 Rob Buis, 2007 Eric Seidel, 2008 Apple Inc. All rights reserved. Copyright (C) Research
  In Motion Limited 2012. All rights reserved. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - There is no list of objects for scripts: the text becomes the value of the property transform at once. }
unit blink.svg_transform_list;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$excessprecision off}{$pointermath on}

interface

uses
  blink.css_value;

{ none if there is nothing in it, or anything wrong }
function ParseSVGTransformList(const Text: UnicodeString): TCSSValue;

implementation

uses
  blink.css_primitive_value, blink.css_unit_type, blink.css_value_keywords, blink.svg_parser_utilities;

type
  Kw = TCSSValueID;

const
  kMaxArguments = 6;

type
  TFunctionSort = record
    Name: UnicodeString;
    ID: TCSSValueID;
    { there have to be as many as the first says, or as many as both say }
    Required, Optional: LongInt;
  end;
  TArguments = array[0..kMaxArguments - 1] of Single;

const
  kFunctions: array[0..5] of TFunctionSort = (
    (Name: 'skewX'; ID: Kw.kSkewX; Required: 1; Optional: 0),
    (Name: 'skewY'; ID: Kw.kSkewY; Required: 1; Optional: 0),
    (Name: 'scale'; ID: Kw.kScale; Required: 1; Optional: 1),
    (Name: 'translate'; ID: Kw.kTranslate; Required: 1; Optional: 1),
    (Name: 'rotate'; ID: Kw.kRotate; Required: 1; Optional: 2),
    (Name: 'matrix'; ID: Kw.kMatrix; Required: 6; Optional: 0));

{ Makes a function of CSS from one of the attribute, so that both go the same way from here. }
function FunctionValue(ID: TCSSValueID; const Arguments: TArguments; Count: LongInt): TCSSFunctionValue;
var
  Value: TCSSFunctionValue;

  procedure Add(Number: Single; UnitType: TUnitType);
  begin
    Value.Append(TCSSNumericLiteralValue.Create(Number, UnitType));
  end;

var
  I: LongInt;
begin
  Value := TCSSFunctionValue.Create(ID);
  case ID of
    Kw.kSkewX, Kw.kSkewY:
      Add(Arguments[0], TUnitType.kDegrees);
    Kw.kScale:
      begin
        Add(Arguments[0], TUnitType.kNumber);
        { One number is for both directions. }
        Add(Arguments[Count - 1], TUnitType.kNumber);
      end;
    Kw.kTranslate:
      begin
        Add(Arguments[0], TUnitType.kUserUnits);
        { 0 if there is only one }
        Add(Arguments[1], TUnitType.kUserUnits);
      end;
    Kw.kRotate:
      begin
        Add(Arguments[0], TUnitType.kDegrees);
        if (Arguments[1] <> 0) or (Arguments[2] <> 0) then
        begin
          Add(Arguments[1], TUnitType.kUserUnits);
          Add(Arguments[2], TUnitType.kUserUnits);
        end;
      end;
  else
    for I := 0 to kMaxArguments - 1 do
      Add(Arguments[I], TUnitType.kNumber);
  end;
  Result := Value;
end;

{ Numbers, with a space, a comma or both between them. A comma at the end is an error. }
function ParseArguments(var Cursor: TSVGCursor; const Sort: TFunctionSort; out Arguments: TArguments;
  out Count: LongInt): Boolean;
var
  Most: LongInt;
  CommaIsLast: Boolean;
begin
  Arguments := Default(TArguments);
  Count := 0;
  Most := Sort.Required + Sort.Optional;
  CommaIsLast := False;
  while Cursor.ParseNumber(Arguments[Count], TSVGWhitespaceMode.kAllowLeading) do
  begin
    Inc(Count);
    CommaIsLast := False;
    if Count = Most then
      Break;
    if Cursor.SkipSpaces and (Cursor.Current^ = ',') then
    begin
      Inc(Cursor.Current);
      CommaIsLast := True;
    end;
  end;
  Result := ((Count = Sort.Required) or (Count = Most)) and not CommaIsLast;
end;

{ The value of a "transform" attribute. With any error there is no transform at all. }
function ParseSVGTransformList(const Text: UnicodeString): TCSSValue;
var
  Cursor: TSVGCursor;
  List: TCSSValueList;
  Arguments: TArguments;
  Count, I: LongInt;
  CommaIsLast: Boolean;
begin
  Result := TCSSIdentifierValue.Create(Kw.kNone);
  List := TCSSValueList.CreateSpaceSeparated;
  Cursor.Init(Text);
  CommaIsLast := False;
  while Cursor.SkipSpaces do
  begin
    I := 0;
    while (I <= High(kFunctions)) and not Cursor.SkipToken(kFunctions[I].Name) do
      Inc(I);
    if I > High(kFunctions) then
      Exit;
    if not Cursor.SkipSpaces or (Cursor.Current^ <> '(') then
      Exit;
    Inc(Cursor.Current);
    if not ParseArguments(Cursor, kFunctions[I], Arguments, Count) then
      Exit;
    if not Cursor.SkipSpaces or (Cursor.Current^ <> ')') then
      Exit;
    Inc(Cursor.Current);
    List.Append(FunctionValue(kFunctions[I].ID, Arguments, Count));
    CommaIsLast := Cursor.SkipSpaces and (Cursor.Current^ = ',');
    if CommaIsLast then
      Inc(Cursor.Current);
  end;
  if (List.Count > 0) and not CommaIsLast then
    Result := List;
end;

end.
