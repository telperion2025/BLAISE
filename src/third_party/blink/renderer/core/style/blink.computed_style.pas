{ blink.computed_style - what CSS comes to for one element: a value for each
  property. After Chromium 150's third_party/blink/renderer/core/style/
  computed_style.*, computed_style_base_constants.h, style_variables.*,
  style_inherited_variables.* and style_non_inherited_variables.*. (C) 2000-2003
  Lars Knoll, Antti Koivisto and Dirk Mueller, (C) 2003-2013 Apple Inc., (C) 2006
  Graham Dennis. Pascal version copyright (c) 2026 Andrew Christison. LGPL 2 or
  later, see licences/lgpl-2.txt.

  What is different here:
  - Of most properties the computed value stays a TCSSValue, with its lengths
    in pixels (without zoom) and its addresses and calculations worked out.
    What layout asks for often is a word, a TLength or a number, with zoom.
    What draws or lays out takes the others apart itself. Blink has a class of
    its own for each kind.
  - So initial, inherit and unset need no code for each property: they copy.
  - There is nothing for links that were visited and for forced colours. }
unit blink.computed_style;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}{$pointermath on}

interface

uses
  blink.heap, blink.hash_map, blink.vector, blink.atomic_string, blink.color, blink.length, blink.css_value_keywords,
  blink.css_property_names, blink.computed_style_constants, blink.css_value, blink.css_unparsed_values, blink.font;

type
  { the words of display in all the ways that they may go together }
  TDisplay = (
    kInline, kBlock, kListItem, kInlineBlock, kTable, kInlineTable, kTableRowGroup, kTableHeaderGroup,
    kTableFooterGroup, kTableRow, kTableColumnGroup, kTableColumn, kTableCell, kTableCaption, kWebkitBox,
    kWebkitInlineBox, kFlex, kInlineFlex, kGrid, kInlineGrid, kContents, kFlowRoot, kNone, kMath, kBlockMath,
    kInlineListItem, kFlowRootListItem, kInlineFlowRootListItem, kRuby, kBlockRuby, kRubyText);

  { how a control is drawn. The first two are no controls of the system }
  TAppearance = (
    kNoAppearance, kBaseSelect, kPushButton, kSquareButton, kButton, kCheckbox, kRadio, kListbox, kMenulist,
    kMenulistButton, kMeter, kProgressBar, kSliderHorizontal, kSliderVertical, kSearchField, kTextArea, kTextField,
    kInnerSpinButton, kSliderThumbHorizontal, kSliderThumbVertical, kSearchFieldCancelButton,
    { its rules say how it looks, but for borders }
    kMediaControl);

  { on which edge a line puts something that has no baseline }
  TBaselineEdge = (kMarginBox, kBorderBox, kContentBox);

  { one underline or other line, from the element that has it to all within }
  TAppliedTextDecoration = record
    { such as underline }
    Line: TCSSValue;
    Style: TCSSValueID;
    Color: TColor;
    { with pixels of the page, and Zoom of the screen for each }
    Thickness: TCSSValue;
    Zoom: Single;
    UnderlineOffset: TLength;
  end;

  TAppliedTextDecorations = class(TGarbageCollected)
  public
    Items: TVector<TAppliedTextDecoration>;
    procedure Trace(Visitor: TVisitor); override;
  end;

{$I blink.computed_style_groups.inc}

type
  TStyleFieldKind = (kNoField, kKeyword, kLength, kNumber, kInteger, kValue);

  { where a property is }
  TStyleField = record
    Kind: TStyleFieldKind;
    Group: TStyleGroupID;
    Offset: LongInt;
    { as in a style sheet }
    Initial: PWideChar;
  end;
  PStyleField = ^TStyleField;

  { the fields of a group, which all styles share that do not differ in it }
  TStyleGroup = class(TGarbageCollected)
  private
    FGroup: TStyleGroupID;
  public
    { all zeros at first }
    Data: Pointer;
    constructor Create(Group: TStyleGroupID);
    destructor Destroy; override;
    function Clone: TStyleGroup;
    procedure Trace(Visitor: TVisitor); override;
  end;

  { of properties that the page makes. Value is nil unless there is an @property }
  TStyleVariable = record
    Data: TCSSVariableData;
    Value: TCSSValue;
  end;

  { does not change any more once another has it as its root }
  TStyleVariables = class(TGarbageCollected)
  public type
    TMap = THashMap<TAtomicString, TStyleVariable>;
  private
    FRoot: TStyleVariables;
    FMap: TMap;
  public
    { with all that Source has, which may be nil }
    constructor Create(Source: TStyleVariables);
    procedure Trace(Visitor: TVisitor); override;
    { False if there is none. Data is nil if it has no value on purpose }
    function Find(const Name: TAtomicString; out Variable: TStyleVariable): Boolean;
    { those that only this one has, and then those of the root }
    property Map: TMap read FMap;
    property Root: TStyleVariables read FRoot;
  end;

  TComputedStyle = class(TGarbageCollected)
  private
    FGroups: array[TStyleGroupID] of TStyleGroup;
    { those that no other style has }
    FOwned: set of TStyleGroupID;
    FInheritedVariables, FNonInheritedVariables: TStyleVariables;
    FOwnsVariables: Boolean;
    FFont: TFont;
    function ForWriting(Group: TStyleGroupID): Pointer; inline;
    procedure Own(Group: TStyleGroupID);
  public
    { every field is zero, which is the initial value of few }
    constructor Create;
    { what is inherited is from Parent, and all else from Initial }
    constructor CreateInheriting(Parent, Initial: TComputedStyle);
    constructor Copy(Source: TComputedStyle);
    procedure Trace(Visitor: TVisitor); override;
    { of a property that has a field: takes its value from another style }
    procedure CopyField(ID: TCSSPropertyID; Source: TComputedStyle);
    { are they the same for the property? }
    function HasSameField(ID: TCSSPropertyID; Other: TComputedStyle): Boolean;
    { are they the same in all of it? }
    function SharesGroup(Group: TStyleGroupID; Other: TComputedStyle): Boolean;
    { z-index where it counts, else 0 }
    function EffectiveZIndex: LongInt;
    { the field, if it is of that kind }
    function Keyword(ID: TCSSPropertyID): TCSSValueID;
    function Length(ID: TCSSPropertyID): TLength;
    function Number(ID: TCSSPropertyID): Single;
    function Integer(ID: TCSSPropertyID): LongInt;
    function Value(ID: TCSSPropertyID): TCSSValue;
    procedure SetKeyword(ID: TCSSPropertyID; Word: TCSSValueID);
    procedure SetLength(ID: TCSSPropertyID; const Value: TLength);
    procedure SetNumber(ID: TCSSPropertyID; Value: Single);
    procedure SetInteger(ID: TCSSPropertyID; Value: LongInt);
    procedure SetValue(ID: TCSSPropertyID; Value: TCSSValue);
    procedure SetVariable(const Name: TAtomicString; const Variable: TStyleVariable; IsInherited: Boolean);
    { False if the element does not have it. Then the initial value counts }
    function FindVariable(const Name: TAtomicString; out Variable: TStyleVariable): Boolean; overload;
    function FindVariable(const Name: TAtomicString; IsInherited: Boolean; out Variable: TStyleVariable): Boolean;
      overload;
    { nil if there are none }
    property InheritedVariables: TStyleVariables read FInheritedVariables;
    property NonInheritedVariables: TStyleVariables read FNonInheritedVariables;
    { made of all the properties that say something of it }
    property Font: TFont read FFont write FFont;

    { do lines go from left to right, or from right to left? }
    function IsHorizontalWritingMode: Boolean;
    function IsLeftToRight: Boolean;
    { the first line, or that of the block, is on the right }
    function IsFlippedBlocksWritingMode: Boolean;
    function IsFlippedLinesWritingMode: Boolean;
    function HasOutOfFlowPosition: Boolean;
    function HasInFlowPosition: Boolean;
    function IsFloating: Boolean;
    function IsOutlineVisible: Boolean;
    function SpecifiesColumns: Boolean;

  public
{$I blink.computed_style_accessors.inc}
  end;

function FieldOf(ID: TCSSPropertyID): PStyleField; inline;

{ block becomes inline-block and so on: what is around the box }
function IsDisplayInlineType(Display: TDisplay): Boolean;
function IsDisplayBlockContainer(Display: TDisplay): Boolean;
function IsDisplayFlexibleBox(Display: TDisplay): Boolean;
function IsDisplayGridBox(Display: TDisplay): Boolean;
function IsDisplayTableType(Display: TDisplay): Boolean;
function IsDisplayListItem(Display: TDisplay): Boolean;

implementation

{ A table made by a tool from Chromium's list of properties. For each it tells in which group and where the value lies,
  and of what kind it is. }
{$I blink.computed_style_fields.inc}

function FieldOf(ID: TCSSPropertyID): PStyleField;
begin
  Result := @kStyleFields[ID];
end;

{ Does it stand in a line? }
function IsDisplayInlineType(Display: TDisplay): Boolean;
begin
  Result := Display in [TDisplay.kInline, TDisplay.kInlineBlock, TDisplay.kInlineTable, TDisplay.kWebkitInlineBox,
    TDisplay.kInlineFlex, TDisplay.kInlineGrid, TDisplay.kMath, TDisplay.kInlineListItem,
    TDisplay.kInlineFlowRootListItem, TDisplay.kRuby];
end;

{ Can it hold blocks or lines, rather than arrange its children in some other way? }
function IsDisplayBlockContainer(Display: TDisplay): Boolean;
begin
  Result := Display in [TDisplay.kBlock, TDisplay.kListItem, TDisplay.kInlineBlock, TDisplay.kFlowRoot,
    TDisplay.kTableCell, TDisplay.kTableCaption, TDisplay.kFlowRootListItem, TDisplay.kInlineFlowRootListItem];
end;

function IsDisplayFlexibleBox(Display: TDisplay): Boolean;
begin
  Result := Display in [TDisplay.kFlex, TDisplay.kInlineFlex];
end;

function IsDisplayGridBox(Display: TDisplay): Boolean;
begin
  Result := Display in [TDisplay.kGrid, TDisplay.kInlineGrid];
end;

function IsDisplayTableType(Display: TDisplay): Boolean;
begin
  Result := Display in [TDisplay.kTable..TDisplay.kTableCaption];
end;

function IsDisplayListItem(Display: TDisplay): Boolean;
begin
  Result := Display in [TDisplay.kListItem, TDisplay.kInlineListItem, TDisplay.kFlowRootListItem,
    TDisplay.kInlineFlowRootListItem];
end;

{ --- TAppliedTextDecorations }

procedure TAppliedTextDecorations.Trace(Visitor: TVisitor);
var I: SizeInt;
begin
  for I := 0 to Items.Size - 1 do
  begin
    Visitor.Trace(Items.Peek(I).Line);
    Visitor.Trace(Items.Peek(I).Thickness);
    Items.Peek(I).UnderlineOffset.Trace(Visitor);
  end;
end;

{ --- TStyleGroup }

{ Properties that are often set together lie in one group. Styles share a group until one of them changes it. }
constructor TStyleGroup.Create(Group: TStyleGroupID);
begin
  FGroup := Group;
  Data := AllocMem(kGroupSizes[Group]);
end;

destructor TStyleGroup.Destroy;
begin
  FreeMem(Data);
  inherited Destroy;
end;

function TStyleGroup.Clone: TStyleGroup;
begin
  Result := TStyleGroup.Create(FGroup);
  Move(Data^, Result.Data^, kGroupSizes[FGroup]);
end;

{ In each group the lengths come first and the pointers after them, so the collector finds them without a list. }
procedure TStyleGroup.Trace(Visitor: TVisitor);
var
  Lengths: PLength;
  Pointers: ^TGarbageCollected;
  I: LongInt;
begin
  Lengths := Data;
  for I := 0 to kGroupLengths[FGroup] - 1 do Lengths[I].Trace(Visitor);
  Pointers := Pointer(@Lengths[kGroupLengths[FGroup]]);
  for I := 0 to kGroupPointers[FGroup] - 1 do Visitor.Trace(Pointers[I]);
end;

{ --- TStyleVariables }

constructor TStyleVariables.Create(Source: TStyleVariables);
begin
  if Source = nil then Exit;
  { many have those of the root and few of their own }
  if Source.FRoot = nil then FRoot := Source
  else
  begin
    FRoot := Source.FRoot;
    FMap := Source.FMap;
  end;
end;

procedure TStyleVariables.Trace(Visitor: TVisitor);
var Entry: TMap.PEntry;
begin
  Visitor.Trace(FRoot);
  for Entry in FMap do
  begin
    Visitor.Trace(Entry.Value.Data);
    Visitor.Trace(Entry.Value.Value);
  end;
end;

{ Those of the root element are looked up last. Most pages set their variables there. }
function TStyleVariables.Find(const Name: TAtomicString; out Variable: TStyleVariable): Boolean;
var Entry: TMap.PEntry;
begin
  Entry := FMap.Find(Name);
  if (Entry = nil) and (FRoot <> nil) then Entry := FRoot.FMap.Find(Name);
  Result := Entry <> nil;
  if Result then Variable := Entry.Value else Variable := Default(TStyleVariable);
end;

{ --- TComputedStyle }

constructor TComputedStyle.Create;
var Group: TStyleGroupID;
begin
  for Group := Low(Group) to High(Group) do FGroups[Group] := TStyleGroup.Create(Group);
  FOwned := [Low(TStyleGroupID)..High(TStyleGroupID)];
end;

{ What is inherited comes from the parent, everything else is as at the beginning. Nothing is copied: from now on the
  other two must copy too before they write. }
constructor TComputedStyle.CreateInheriting(Parent, Initial: TComputedStyle);
var Group: TStyleGroupID;
begin
  for Group := Low(Group) to High(Group) do
    if Group >= TStyleGroupID.kInherited then FGroups[Group] := Parent.FGroups[Group]
    else FGroups[Group] := Initial.FGroups[Group];
  Parent.FOwned := [];
  Initial.FOwned := [];
  Parent.FOwnsVariables := False;
  FInheritedVariables := Parent.FInheritedVariables;
  FFont := Parent.FFont;
end;

constructor TComputedStyle.Copy(Source: TComputedStyle);
begin
  FGroups := Source.FGroups;
  Source.FOwned := [];
  Source.FOwnsVariables := False;
  FInheritedVariables := Source.FInheritedVariables;
  FNonInheritedVariables := Source.FNonInheritedVariables;
  FFont := Source.FFont;
end;

procedure TComputedStyle.Trace(Visitor: TVisitor);
var Group: TStyleGroupID;
begin
  for Group := Low(Group) to High(Group) do Visitor.Trace(FGroups[Group]);
  Visitor.Trace(FInheritedVariables);
  Visitor.Trace(FNonInheritedVariables);
  Visitor.Trace(FFont);
end;

{ Makes a copy of a group for itself. }
procedure TComputedStyle.Own(Group: TStyleGroupID);
begin
  FGroups[Group] := FGroups[Group].Clone;
  Include(FOwned, Group);
end;

function TComputedStyle.ForWriting(Group: TStyleGroupID): Pointer;
begin
  if not (Group in FOwned) then Own(Group);
  Result := FGroups[Group].Data;
end;

{ z-index counts only for elements that are positioned, or lie in a flex or grid container. }
function TComputedStyle.EffectiveZIndex: LongInt;
begin
  Result := 0;
  if AllowsZIndex then
    Result := ZIndex;
end;

{ Are the values in this group the same in both? }
function TComputedStyle.SharesGroup(Group: TStyleGroupID; Other: TComputedStyle): Boolean;
begin
  Result := (FGroups[Group] = Other.FGroups[Group]) or
    (CompareByte(FGroups[Group].Data^, Other.FGroups[Group].Data^, kGroupSizes[Group]) = 0);
end;

{ These five read a property. There is one for each kind of value. }
function TComputedStyle.Keyword(ID: TCSSPropertyID): TCSSValueID;
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kKeyword);
  with kStyleFields[ID] do Result := PCSSValueID(FGroups[Group].Data + Offset)^;
end;

function TComputedStyle.Length(ID: TCSSPropertyID): TLength;
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kLength);
  with kStyleFields[ID] do Result := PLength(FGroups[Group].Data + Offset)^;
end;

function TComputedStyle.Number(ID: TCSSPropertyID): Single;
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kNumber);
  with kStyleFields[ID] do Result := PSingle(FGroups[Group].Data + Offset)^;
end;

function TComputedStyle.Integer(ID: TCSSPropertyID): LongInt;
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kInteger);
  with kStyleFields[ID] do Result := PLongInt(FGroups[Group].Data + Offset)^;
end;

function TComputedStyle.Value(ID: TCSSPropertyID): TCSSValue;
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kValue);
  with kStyleFields[ID] do Result := TCSSValue(PPointer(FGroups[Group].Data + Offset)^);
end;

{ These five write one. }
procedure TComputedStyle.SetKeyword(ID: TCSSPropertyID; Word: TCSSValueID);
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kKeyword);
  with kStyleFields[ID] do PCSSValueID(ForWriting(Group) + Offset)^ := Word;
end;

procedure TComputedStyle.SetLength(ID: TCSSPropertyID; const Value: TLength);
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kLength);
  with kStyleFields[ID] do PLength(ForWriting(Group) + Offset)^ := Value;
end;

procedure TComputedStyle.SetNumber(ID: TCSSPropertyID; Value: Single);
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kNumber);
  with kStyleFields[ID] do PSingle(ForWriting(Group) + Offset)^ := Value;
end;

procedure TComputedStyle.SetInteger(ID: TCSSPropertyID; Value: LongInt);
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kInteger);
  with kStyleFields[ID] do PLongInt(ForWriting(Group) + Offset)^ := Value;
end;

procedure TComputedStyle.SetValue(ID: TCSSPropertyID; Value: TCSSValue);
begin
  Assert(kStyleFields[ID].Kind = TStyleFieldKind.kValue);
  with kStyleFields[ID] do PPointer(ForWriting(Group) + Offset)^ := Value;
end;

const
  kFieldSizes: array[TStyleFieldKind] of LongInt = (0, SizeOf(TCSSValueID), SizeOf(TLength), SizeOf(Single),
    SizeOf(LongInt), SizeOf(Pointer));

{ For "inherit", "initial" and the like: takes a property from another style. }
procedure TComputedStyle.CopyField(ID: TCSSPropertyID; Source: TComputedStyle);
var Field: PStyleField;
begin
  Field := @kStyleFields[ID];
  { then they are the same already }
  if FGroups[Field.Group] = Source.FGroups[Field.Group] then Exit;
  Move((Source.FGroups[Field.Group].Data + Field.Offset)^, (ForWriting(Field.Group) + Field.Offset)^,
    kFieldSizes[Field.Kind]);
end;

function TComputedStyle.HasSameField(ID: TCSSPropertyID; Other: TComputedStyle): Boolean;
begin
  case kStyleFields[ID].Kind of
    TStyleFieldKind.kKeyword: Result := Keyword(ID) = Other.Keyword(ID);
    TStyleFieldKind.kLength: Result := Length(ID) = Other.Length(ID);
    TStyleFieldKind.kNumber: Result := Number(ID) = Other.Number(ID);
    TStyleFieldKind.kInteger: Result := Integer(ID) = Other.Integer(ID);
    TStyleFieldKind.kValue: Result := TCSSValue.Same(Value(ID), Other.Value(ID));
  else Result := True;
  end;
end;

{ Sets a custom property such as --color. }
procedure TComputedStyle.SetVariable(const Name: TAtomicString; const Variable: TStyleVariable; IsInherited:
  Boolean);
begin
  if not IsInherited then
  begin
    if FNonInheritedVariables = nil then FNonInheritedVariables := TStyleVariables.Create(nil);
    FNonInheritedVariables.FMap.Set_(Name, Variable);
    Exit;
  end;
  if not FOwnsVariables then FInheritedVariables := TStyleVariables.Create(FInheritedVariables);
  FOwnsVariables := True;
  FInheritedVariables.FMap.Set_(Name, Variable);
end;

function TComputedStyle.FindVariable(const Name: TAtomicString; IsInherited: Boolean; out Variable: TStyleVariable):
  Boolean;
var Variables: TStyleVariables;
begin
  if IsInherited then Variables := FInheritedVariables else Variables := FNonInheritedVariables;
  if Variables <> nil then Exit(Variables.Find(Name, Variable));
  Variable := Default(TStyleVariable);
  Result := False;
end;

function TComputedStyle.FindVariable(const Name: TAtomicString; out Variable: TStyleVariable): Boolean;
begin
  Result := FindVariable(Name, False, Variable) or FindVariable(Name, True, Variable);
end;

function TComputedStyle.IsHorizontalWritingMode: Boolean;
begin
  Result := WritingMode = TCSSValueID.kHorizontalTb;
end;

function TComputedStyle.IsLeftToRight: Boolean;
begin
  Result := Direction = TCSSValueID.kLtr;
end;

{ Do the lines go from right to left? }
function TComputedStyle.IsFlippedBlocksWritingMode: Boolean;
begin
  case WritingMode of
    TCSSValueID.kVerticalRl, TCSSValueID.kSidewaysRl: Result := True;
  else Result := False;
  end;
end;

function TComputedStyle.IsFlippedLinesWritingMode: Boolean;
begin
  Result := WritingMode = TCSSValueID.kVerticalLr;
end;

{ Then the other boxes are laid out as if it were not there. }
function TComputedStyle.HasOutOfFlowPosition: Boolean;
begin
  Result := (Position = TCSSValueID.kAbsolute) or (Position = TCSSValueID.kFixed);
end;

function TComputedStyle.HasInFlowPosition: Boolean;
begin
  Result := (Position = TCSSValueID.kRelative) or (Position = TCSSValueID.kSticky);
end;

function TComputedStyle.IsFloating: Boolean;
begin
  Result := Floating <> TCSSValueID.kNone;
end;

function TComputedStyle.IsOutlineVisible: Boolean;
begin
  Result := (OutlineWidth > 0) and (OutlineStyle <> TCSSValueID.kNone) and (OutlineStyle <> TCSSValueID.kHidden);
end;

function TComputedStyle.SpecifiesColumns: Boolean;

  function IsAuto(Value: TCSSValue): Boolean;
  begin
    Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = TCSSValueID.kAuto);
  end;

begin
  Result := not IsAuto(ColumnCount) or not IsAuto(ColumnWidth) or not IsAuto(ColumnHeight);
end;

{$I blink.computed_style_accessors_impl.inc}

end.
