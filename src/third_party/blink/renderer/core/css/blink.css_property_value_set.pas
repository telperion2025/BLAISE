{ blink.css_property_value_set - the declarations of one rule, or of one style
  attribute. After Chromium 150's
  third_party/blink/renderer/core/css/css_property_value_set.* and
  FilterProperties of css/parser/css_parser_impl.cc. (C) 1999-2003 Lars Knoll,
  Copyright (C) 2004-2014 Apple Inc., Copyright (C) 2013 Intel Corporation.
  Pascal version copyright (c) 2026 telperion2025. LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - One class, which does not change. The other one, for scripts, comes with
    the scripts, as does the text of a whole set. }
unit blink.css_property_value_set;

{$mode delphi}{$H+}{$scopedenums on}

interface

uses blink.heap, blink.atomic_string, blink.css_parser_mode, blink.css_property_names, blink.css_value,
  blink.css_property_value;

type
  TCSSPropertyValueSet = class(TGarbageCollected)
  private
    FItems: array of TCSSPropertyValue;
    FMode: TCSSParserMode;
    function GetItem(Index: SizeInt): TCSSPropertyValue; inline;
    function GetCount: SizeInt; inline;
  public
    { those from First on. Of two for the same property the one that counts stays: the last, or the last with
      !important. Such are at the end }
    constructor Create(const Properties: TCSSPropertyValues; Mode: TCSSParserMode; First: SizeInt = 0);
    procedure Trace(Visitor: TVisitor); override;
    { -1 if there is none. ID is not kVariable }
    function FindPropertyIndex(ID: TCSSPropertyID): SizeInt; overload;
    { of a property that the page made }
    function FindPropertyIndex(const CustomName: TAtomicString): SizeInt; overload;
    { nil if there is none }
    function GetPropertyCSSValue(ID: TCSSPropertyID): TCSSValue;
    property Count: SizeInt read GetCount;
    property Items[Index: SizeInt]: TCSSPropertyValue read GetItem; default;
    property Mode: TCSSParserMode read FMode;
  end;

implementation

uses blink.hash_map;

type
  TCustomNames = THashSet<TAtomicString>;

constructor TCSSPropertyValueSet.Create(const Properties: TCSSPropertyValues; Mode: TCSSParserMode; First: SizeInt);
var
  Count, I, Next: SizeInt;
  WantImportant: Boolean;
  Property_: TCSSPropertyValue;
  Seen: array[TCSSPropertyID] of Boolean;
  SeenCustom: TCustomNames;
begin
  FMode := Mode;
  Count := Properties.Count - First;
  { most rules are so short that nothing can be there twice; then the order stays }
  if (Mode <> kHTMLQuirksMode) and ((Count < 2) or
    ((Count = 2) and (Properties[First].ID <> Properties[First + 1].ID))) then
  begin
    SetLength(FItems, Count);
    for I := 0 to Count - 1 do FItems[I] := Properties[First + I];
    Exit;
  end;
  FillChar(Seen, SizeOf(Seen), 0);
  SetLength(FItems, Count);
  { from the last to the first }
  Next := Count;
  for WantImportant := True downto False do
    for I := Properties.Count - 1 downto First do
    begin
      if Properties[I].IsImportant <> WantImportant then Continue;
      Property_ := Properties[I];
      if Property_.ID = TCSSPropertyID.kVariable then
      begin
        if not SeenCustom.Insert(Property_.CustomName) then Continue;
      end
      else
      begin
        if Seen[Property_.ID] then Continue;
        Seen[Property_.ID] := True;
      end;
      Dec(Next);
      FItems[Next] := Property_;
    end;
  if Next > 0 then FItems := Copy(FItems, Next, Count - Next);
end;

procedure TCSSPropertyValueSet.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  for I := 0 to High(FItems) do Visitor.Trace(FItems[I].Value);
end;

function TCSSPropertyValueSet.GetItem(Index: SizeInt): TCSSPropertyValue;
begin
  Result := FItems[Index];
end;

function TCSSPropertyValueSet.GetCount: SizeInt;
begin
  Result := Length(FItems);
end;

function TCSSPropertyValueSet.FindPropertyIndex(ID: TCSSPropertyID): SizeInt;
begin
  Result := High(FItems);
  while (Result >= 0) and (FItems[Result].ID <> ID) do Dec(Result);
end;

function TCSSPropertyValueSet.FindPropertyIndex(const CustomName: TAtomicString): SizeInt;
begin
  Result := High(FItems);
  while (Result >= 0) and ((FItems[Result].ID <> TCSSPropertyID.kVariable) or
    (FItems[Result].CustomName <> CustomName)) do Dec(Result);
end;

function TCSSPropertyValueSet.GetPropertyCSSValue(ID: TCSSPropertyID): TCSSValue;
var Index: SizeInt;
begin
  Index := FindPropertyIndex(ID);
  if Index < 0 then Result := nil else Result := FItems[Index].Value;
end;

end.
