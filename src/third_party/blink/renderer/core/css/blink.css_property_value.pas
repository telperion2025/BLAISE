{ blink.css_property_value - a property with its value, as in a style sheet.
  After Chromium 150's
  third_party/blink/renderer/core/css/css_property_value.h,
  css_pending_system_font_value.* and css_initial_value.*. Copyright (C)
  1999-2003 Lars Knoll, Copyright (C) 2004-2012 Apple Inc. Pascal version
  copyright (c) 2026 Andrew Christison. LGPL 2 or later, see licences/lgpl-2.txt.

  What is different here:
  - A value that came from a shorthand has the name of that shorthand, not its
    place in a list of them. }
unit blink.css_property_value;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.heap, blink.atomic_string, blink.css_value_keywords, blink.css_property_names, blink.css_value;

type
  TCSSPropertyValue = record
    ID: TCSSPropertyID;
    { kInvalid if it was written by itself }
    Shorthand: TCSSPropertyID;
    IsImportant: Boolean;
    { set by a shorthand that does not mention it }
    IsImplicit: Boolean;
    { of a property that the page made; then ID is kVariable }
    CustomName: TAtomicString;
    Value: TCSSValue;
  end;

  { those of one rule }
  TCSSPropertyValues = record
  private
    FItems: array of TCSSPropertyValue;
    FCount: SizeInt;
    function GetItem(Index: SizeInt): TCSSPropertyValue; inline;
  public
    procedure Clear;
    procedure Add(ID: TCSSPropertyID; Value: TCSSValue; Shorthand: TCSSPropertyID = TCSSPropertyID.kInvalid;
      IsImplicit: Boolean = False);
    procedure AddCustom(const Name: TAtomicString; Value: TCSSValue; IsImportant: Boolean);
    { Value for each property that Shorthand sets }
    procedure AddExpanded(Shorthand: TCSSPropertyID; Value: TCSSValue);
    { those from First on become so }
    procedure SetImportant(First: SizeInt);
    { those from NewCount on are taken away }
    procedure Shrink(NewCount: SizeInt);
    property Count: SizeInt read FCount;
    property Items[Index: SizeInt]: TCSSPropertyValue read GetItem; default;
  end;

  { of the parts of `font: menu` and its like, until the system is asked for that font }
  TCSSPendingSystemFontValue = class(TCSSValue)
  private
    FSystemFontID: TCSSValueID;
  protected
    function Equals_(Other: TCSSValue): Boolean; override;
  public
    constructor Create(SystemFontID: TCSSValueID);
    { nothing }
    function CssText: UnicodeString; override;
    property SystemFontID: TCSSValueID read FSystemFontID;
  end;

implementation

{ TCSSPropertyValues }

function TCSSPropertyValues.GetItem(Index: SizeInt): TCSSPropertyValue;
begin
  Result := FItems[Index];
end;

procedure TCSSPropertyValues.Clear;
begin
  FItems := nil;
  FCount := 0;
end;

{ One declaration at the end of the list. Shorthand says what it was part of when written, kInvalid if it stood alone. }
procedure TCSSPropertyValues.Add(ID: TCSSPropertyID; Value: TCSSValue; Shorthand: TCSSPropertyID; IsImplicit:
  Boolean);
begin
  if FCount = Length(FItems) then SetLength(FItems, FCount * 2 + 8);
  FItems[FCount] := Default(TCSSPropertyValue);
  FItems[FCount].ID := ID;
  FItems[FCount].Value := Value;
  FItems[FCount].Shorthand := Shorthand;
  FItems[FCount].IsImplicit := IsImplicit;
  Inc(FCount);
end;

{ A declaration of a variable, --name: value. }
procedure TCSSPropertyValues.AddCustom(const Name: TAtomicString; Value: TCSSValue; IsImportant: Boolean);
begin
  Add(TCSSPropertyID.kVariable, Value);
  FItems[FCount - 1].CustomName := Name;
  FItems[FCount - 1].IsImportant := IsImportant;
end;

{ The same value for every property that the shorthand stands for, as with "margin: inherit". }
procedure TCSSPropertyValues.AddExpanded(Shorthand: TCSSPropertyID; Value: TCSSValue);
var I: LongInt;
begin
  for I := 0 to LonghandCount(Shorthand) - 1 do Add(LonghandOf(Shorthand, I), Value, Shorthand);
end;

{ For all from First on: "!important" is only met after the values were read. }
procedure TCSSPropertyValues.SetImportant(First: SizeInt);
var I: SizeInt;
begin
  for I := First to FCount - 1 do FItems[I].IsImportant := True;
end;

{ Takes back what was added when the rest of the declaration turned out to be wrong. }
procedure TCSSPropertyValues.Shrink(NewCount: SizeInt);
begin
  FCount := NewCount;
end;

{ TCSSPendingSystemFontValue }

constructor TCSSPendingSystemFontValue.Create(SystemFontID: TCSSValueID);
begin
  inherited Create;
  FSystemFontID := SystemFontID;
end;

function TCSSPendingSystemFontValue.Equals_(Other: TCSSValue): Boolean;
begin
  Result := FSystemFontID = TCSSPendingSystemFontValue(Other).FSystemFontID;
end;

function TCSSPendingSystemFontValue.CssText: UnicodeString;
begin
  Result := '';
end;

end.
