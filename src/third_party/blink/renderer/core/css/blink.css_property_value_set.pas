{ blink.css_property_value_set - the declarations of one rule, or of one style
  attribute. After Chromium 150's
  third_party/blink/renderer/core/css/css_property_value_set.* and
  FilterProperties of css/parser/css_parser_impl.cc. (C) 1999-2003 Lars Knoll,
  Copyright (C) 2004-2014 Apple Inc., Copyright (C) 2013 Intel Corporation.
  Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or later, see
  licences/lgpl-2.txt.

  What is different here:
  - One class for both kinds: those that stay as they are, and those that scripts change. The text of a whole set
    is made elsewhere. }
unit blink.css_property_value_set;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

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
    procedure Delete_(Index: SizeInt);
    function InsertionPoint(ID: TCSSPropertyID): SizeInt;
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
    { the same in another object, which may be changed }
    function Copy_: TCSSPropertyValueSet;
    { in the place of what was there for the same property, else at the end. False if it was there already }
    function SetLonghand(const Property_: TCSSPropertyValue): Boolean;
    { also of a shorthand. False if there was nothing to take away }
    function Remove(ID: TCSSPropertyID): Boolean; overload;
    function Remove(const CustomName: TAtomicString): Boolean; overload;
    property Count: SizeInt read GetCount;
    property Items[Index: SizeInt]: TCSSPropertyValue read GetItem; default;
    property Mode: TCSSParserMode read FMode;
  end;

implementation

uses blink.hash_map;

type
  TCustomNames = THashSet<TAtomicString>;

{ What stands between the braces of a rule. Of "color: red; color: blue" only blue is kept, so that whoever reads the
  set later need not think about it. }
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
  { FItems is filled from its end. So first come, seen from the end, those with !important, then the others; and
    whatever has been seen already is an older one that does not count. }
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
  { Some were dropped, so there is a gap at the beginning. }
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

{ From the end, as Blink does. Rules are short, so a table would not be quicker. }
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

{ For cloneNode() and for style attributes that a script is about to change while others still use the same set. }
function TCSSPropertyValueSet.Copy_: TCSSPropertyValueSet;
var
  None: TCSSPropertyValues;
begin
  None.Clear;
  Result := TCSSPropertyValueSet.Create(None, FMode);
  Result.FItems := Copy(FItems);
end;

const
  kPhysicalSides = [TLogicalPropertySide.kBottom, TLogicalPropertySide.kBottomLeft, TLogicalPropertySide.kBottomRight,
    TLogicalPropertySide.kHorizontal, TLogicalPropertySide.kLeft, TLogicalPropertySide.kRight,
    TLogicalPropertySide.kTop, TLogicalPropertySide.kTopLeft, TLogicalPropertySide.kTopRight,
    TLogicalPropertySide.kVertical];

{ Takes one out, and the ones behind it move up. }
procedure TCSSPropertyValueSet.Delete_(Index: SizeInt);
begin
  Delete(FItems, Index, 1);
end;

{ The property "all" stands for every other one, except direction, unicode-bidi and those that the page made. }
function IsAffectedByAll(ID: TCSSPropertyID): Boolean;
begin
  Result := (ID <> TCSSPropertyID.kVariable) and (TCSSPropertyFlag.kAffectedByAll in PropertyData(ID).Flags);
end;

{ -1 for the end. A property that is there already goes to the end if one after it may mean the same side of the box,
  such as margin-left and margin-inline-start }
function TCSSPropertyValueSet.InsertionPoint(ID: TCSSPropertyID): SizeInt;
var
  I: SizeInt;
  Data, Other: PCSSPropertyData;
begin
  Result := FindPropertyIndex(ID);
  if Result < 0 then Exit;
  Data := PropertyData(ID);
  if Data.Group = TLogicalPropertyGroup.kNone then Exit;
  for I := Count - 1 downto Result + 1 do
  begin
    if FItems[I].ID = TCSSPropertyID.kVariable then Continue;
    Other := PropertyData(FItems[I].ID);
    if (Other.Group = Data.Group) and ((Other.Side in kPhysicalSides) <> (Data.Side in kPhysicalSides)) then
    begin
      Delete_(Result);
      Exit(-1);
    end;
  end;
end;

{ For element.style.color = "red". True means that something has changed and that styles have to be worked out again;
  saying the same thing twice costs nothing. }
function TCSSPropertyValueSet.SetLonghand(const Property_: TCSSPropertyValue): Boolean;
var
  I: SizeInt;
begin
  if Property_.ID = TCSSPropertyID.kVariable then I := FindPropertyIndex(Property_.CustomName)
  else
  begin
    if Property_.ID = TCSSPropertyID.kAll then
      for I := Count - 1 downto 0 do
        if IsAffectedByAll(FItems[I].ID) then Delete_(I);
    I := InsertionPoint(Property_.ID);
  end;
  if I < 0 then
  begin
    I := Count;
    SetLength(FItems, I + 1);
  end
  else if (FItems[I].IsImportant = Property_.IsImportant) and (FItems[I].Shorthand = Property_.Shorthand) and
    (FItems[I].IsImplicit = Property_.IsImplicit) and TCSSValue.Same(FItems[I].Value, Property_.Value) then
    Exit(False);
  FItems[I] := Property_;
  Result := True;
end;

{ removeProperty(): of a shorthand, such as margin, all its parts are taken away. }
function TCSSPropertyValueSet.Remove(ID: TCSSPropertyID): Boolean;
var
  I, J: SizeInt;
begin
  Result := False;
  for I := Count - 1 downto 0 do
  begin
    if (FItems[I].ID = ID) or ((ID = TCSSPropertyID.kAll) and IsAffectedByAll(FItems[I].ID)) then
    begin
      Delete_(I);
      Result := True;
      Continue;
    end;
    for J := 0 to LonghandCount(ID) - 1 do
      if LonghandOf(ID, J) = FItems[I].ID then
      begin
        Delete_(I);
        Result := True;
        Break;
      end;
  end;
end;

function TCSSPropertyValueSet.Remove(const CustomName: TAtomicString): Boolean;
var
  I: SizeInt;
begin
  I := FindPropertyIndex(CustomName);
  Result := I >= 0;
  if Result then Delete_(I);
end;

end.
