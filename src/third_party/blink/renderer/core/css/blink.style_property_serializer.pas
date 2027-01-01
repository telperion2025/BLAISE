{ blink.style_property_serializer - the text of declarations, as short as it
  can be: what a shorthand says is written with it. After Chromium 150's
  third_party/blink/renderer/core/css/style_property_serializer.cc,
  css/cssom_utils.cc and the reading part of css/css_property_value_set.cc.
  Copyright (C) 2004-2017 Apple Inc., 2013 Intel Corporation, 2014-2026
  The Chromium Authors. Pascal version copyright (c) 2026 Andrew Christison.
  GNU LGPL 2 or later, see LICENSES.

  What is different here:
  - What `all` stands for is put into the list of declarations at first, if it
    is needed.
  - Not here yet: the insets of lines in gaps, corners in one, grid-lanes and
    the lists of rules for lines in gaps. }
unit blink.style_property_serializer;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses blink.atomic_string, blink.css_property_names, blink.css_property_value_set;

{ all of it }
function StyleText(Properties: TCSSPropertyValueSet): UnicodeString;
{ of one property, also of a shorthand. Empty if there is none, or if the shorthand cannot say it }
function PropertyValueText(Properties: TCSSPropertyValueSet; ID: TCSSPropertyID): UnicodeString; overload;
function PropertyValueText(Properties: TCSSPropertyValueSet; const CustomName: TAtomicString): UnicodeString; overload;
{ of a shorthand it is if all are }
function IsPropertyImportant(Properties: TCSSPropertyValueSet; ID: TCSSPropertyID): Boolean;
{ of a shorthand, from the values of its parts, which must all be there }
function ShorthandText(Properties: TCSSPropertyValueSet; ID: TCSSPropertyID): UnicodeString;

implementation

uses
  SysUtils, blink.css_value_keywords, blink.css_value, blink.css_property_value, blink.css_values,
  blink.css_primitive_value, blink.css_unparsed_values, blink.css_grid_values, blink.css_markup,
  blink.css_shorthands, blink.grid_area;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;
  TNames = array of TCSSPropertyID;

  { Has a copy of the declarations, in which every property can be found at once, and writes them out. There is a
    function for each shorthand that has rules of its own. }
  TSerializer = class
  private
    FItems: array of TCSSPropertyValue;
    { where a property is, else -1 }
    FPlaces: array[TCSSPropertyID] of SizeInt;
    procedure Put(const Item: TCSSPropertyValue);
    function Value(ID: P): TCSSValue;
    function Text(ID: P): UnicodeString;
    function Part(Shorthand: P; Index: LongInt): TCSSValue;

    { False if there is nothing more to do: then Text is what it is }
    function CommonChecks(ID: P; out Text: UnicodeString): Boolean;
    function InOrder(ID: P; const Separator: UnicodeString = ' '): UnicodeString;
    function Two(ID: P): UnicodeString;
    function Four(ID: P): UnicodeString;
    function Common(ID: P; out Text: UnicodeString): Boolean;
    function Layers(ID: P): UnicodeString;
    function Border(Width, Style, Color: P): UnicodeString;
    function Side(ID: P): UnicodeString;
    function BorderImage: UnicodeString;
    function BorderRadius: UnicodeString;
    function Font: UnicodeString;
    function FontVariant: UnicodeString;
    function FontSynthesis: UnicodeString;
    function Offset: UnicodeString;
    function TextDecoration: UnicodeString;
    function Columns(ID: P): UnicodeString;
    function FlexFlow(ID: P): UnicodeString;
    function GridLine(ID: P): UnicodeString;
    function GridArea(ID: P): UnicodeString;
    function GridTemplate(ID: P): UnicodeString;
    function Grid(ID: P): UnicodeString;
    function Timeline(ID: P): UnicodeString;
    function PageBreak(ID: P): UnicodeString;
    function TextBox: UnicodeString;
    function TextSpacing: UnicodeString;
    function TextWrap: UnicodeString;
    function WhiteSpace: UnicodeString;
    function LineClamp(IsWebkit: Boolean): UnicodeString;
    function PositionTry: UnicodeString;
    function Container: UnicodeString;
  public
    constructor Create(Properties: TCSSPropertyValueSet; WithAll: Boolean);
    function Shorthand(ID: P): UnicodeString;
    function AsText: UnicodeString;
  end;

{ Is the value this keyword? }
function IsWord(Value: TCSSValue; ID: TCSSValueID): Boolean;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID = ID);
end;

{ Is it a keyword, but another one? }
function IsWordOtherThan(Value: TCSSValue; ID: TCSSValueID): Boolean;
begin
  Result := (Value is TCSSIdentifierValue) and (TCSSIdentifierValue(Value).ValueID <> ID);
end;

function IsInitial(Value: TCSSValue): Boolean;
begin
  Result := (Value is TCSSWideKeywordValue) and (TCSSWideKeywordValue(Value).Keyword = TCSSWideKeyword.kInitial);
end;

function IsZero(Value: TCSSValue): Boolean;
begin
  Result := (Value is TCSSNumericLiteralValue) and (TCSSNumericLiteralValue(Value).DoubleValue = 0);
end;

{ with a space between them if both are there }
procedure Join(var Text: UnicodeString; const More: UnicodeString; const Separator: UnicodeString = ' ');
begin
  if (Text <> '') and (More <> '') then Text := Text + Separator;
  Text := Text + More;
end;

{ --- which shorthands set a property --- }

var
  { of each property its shorthands, those with the most parts first }
  gShorthands: array[TCSSPropertyID] of TNames;

{ does A come before B? It sets more, or as many and has fewer hyphens, or its name is first }
function Precedes(A, B: TCSSPropertyID): Boolean;

  function Hyphens(const Name: UnicodeString): LongInt;
  var
    Ch: WideChar;
  begin
    Result := 0;
    for Ch in Name do
      if Ch = '-' then Inc(Result);
  end;

var
  NameA, NameB: UnicodeString;
begin
  if LonghandCount(A) <> LonghandCount(B) then Exit(LonghandCount(A) > LonghandCount(B));
  NameA := GetCSSPropertyName(A);
  NameB := GetCSSPropertyName(B);
  if Hyphens(NameA) <> Hyphens(NameB) then Exit(Hyphens(NameA) < Hyphens(NameB));
  Result := NameA < NameB;
end;

{ Done once at the start, for all properties. }
procedure FindShorthands;
var
  ID, Part: TCSSPropertyID;
  I, J: LongInt;
begin
  for ID := kFirstShorthand to kLastCSSProperty do
    for I := 0 to LonghandCount(ID) - 1 do
    begin
      Part := LonghandOf(ID, I);
      J := Length(gShorthands[Part]);
      while (J > 0) and Precedes(ID, gShorthands[Part][J - 1]) do Dec(J);
      Insert(ID, gShorthands[Part], J);
    end;
end;

{ TSerializer }

{ Takes the declarations over. all: value stands for hundreds of properties. If everything after it says the same, it
  can stay as it is; if not, it has to be replaced by all that it stands for, so that the later ones can change some of
  them. }
constructor TSerializer.Create(Properties: TCSSPropertyValueSet; WithAll: Boolean);
var
  I, All: SizeInt;
  ID: TCSSPropertyID;
  Item: TCSSPropertyValue;
  IsExpanded: Boolean;
begin
  inherited Create;
  for ID := Low(TCSSPropertyID) to High(TCSSPropertyID) do FPlaces[ID] := -1;
  All := Properties.FindPropertyIndex(P.kAll);
  { does something after it say otherwise? }
  IsExpanded := False;
  if WithAll and (All >= 0) then
    for I := All + 1 to Properties.Count - 1 do
    begin
      Item := Properties[I];
      if (Item.ID <> P.kVariable) and (TCSSPropertyFlag.kAffectedByAll in PropertyData(Item.ID).Flags) and
        not (Properties[All].IsImportant and not Item.IsImportant) and
        not ((Item.IsImportant = Properties[All].IsImportant) and
        TCSSValue.Same(Item.Value, Properties[All].Value)) then
        IsExpanded := True;
    end;
  { Every property that `all` means gets its value. }
  if IsExpanded then
  begin
    Item := Properties[All];
    for ID := kFirstCSSProperty to TCSSPropertyID(Ord(kFirstShorthand) - 1) do
      if (PropertyData(ID).Flags * [TCSSPropertyFlag.kAffectedByAll, TCSSPropertyFlag.kInternal,
        TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kSurrogate, TCSSPropertyFlag.kDescriptorOnly] =
        [TCSSPropertyFlag.kAffectedByAll]) then
      begin
        Item.ID := ID;
        Put(Item);
      end;
  end;
  { Now the others. What comes before `all` was overridden by it. }
  for I := 0 to Properties.Count - 1 do
  begin
    Item := Properties[I];
    if (All >= 0) and WithAll and (Item.ID <> P.kVariable) then
    begin
      if IsExpanded and (Item.ID = P.kAll) then Continue;
      if (I <> All) and (TCSSPropertyFlag.kAffectedByAll in PropertyData(Item.ID).Flags) and
        ((I < All) or (not IsExpanded)) then
        Continue;
    end;
    Put(Item);
  end;
end;

{ A later declaration takes the place of an earlier one. }
procedure TSerializer.Put(const Item: TCSSPropertyValue);
begin
  if (Item.ID <> P.kVariable) and (FPlaces[Item.ID] >= 0) then
  begin
    FItems[FPlaces[Item.ID]] := Item;
    Exit;
  end;
  FPlaces[Item.ID] := Length(FItems);
  Insert(Item, FItems, Length(FItems));
end;

{ If the property was not declared by itself, `all` may have set it. nil if neither. }
function TSerializer.Value(ID: P): TCSSValue;
begin
  if FPlaces[ID] >= 0 then Result := FItems[FPlaces[ID]].Value
  else if FPlaces[P.kAll] >= 0 then Result := FItems[FPlaces[P.kAll]].Value
  else Result := nil;
end;

function TSerializer.Text(ID: P): UnicodeString;
begin
  Result := Value(ID).CssText;
end;

{ The value of one of the properties that a shorthand sets. }
function TSerializer.Part(Shorthand: P; Index: LongInt): TCSSValue;
begin
  Result := Value(LonghandOf(Shorthand, Index));
end;

{ Shorthands whose functions leave out what is initial. }
function MayHaveInitial(ID: P): Boolean;
const
  { a set cannot hold numbers above 255 }
  kThese: array[0..25] of TCSSPropertyID = (P.kBackground, P.kBorder, P.kBorderTop, P.kBorderRight, P.kBorderBottom,
    P.kBorderLeft, P.kBorderBlockStart, P.kBorderBlockEnd, P.kBorderInlineStart, P.kBorderInlineEnd, P.kBorderBlock,
    P.kBorderInline, P.kOutline, P.kColumnRule, P.kColumns, P.kGridColumn, P.kGridRow, P.kGridArea, P.kGap,
    P.kListStyle, P.kTextDecoration, P.kTextEmphasis, P.kTextWrap, P.kMask, P.kWebkitTextStroke, P.kWhiteSpace);
var
  Each: P;
begin
  for Each in kThese do
    if Each = ID then Exit(True);
  Result := False;
end;

{ What holds for all shorthands. It can only be written if all its parts are there, and if all or none of them are
  important. A keyword such as inherit must stand for all of them or for none. }
function TSerializer.CommonChecks(ID: P; out Text: UnicodeString): Boolean;
var
  I, Place, Count, Important: LongInt;
  First, V: TCSSValue;
  AllSame: Boolean;
begin
  Text := '';
  Count := LonghandCount(ID);
  Important := 0;
  AllSame := True;
  First := nil;
  for I := 0 to Count - 1 do
  begin
    Place := FPlaces[LonghandOf(ID, I)];
    if Place < 0 then Place := FPlaces[P.kAll];
    if Place < 0 then Exit(False);
    if FItems[Place].IsImportant then Inc(Important);
    V := FItems[Place].Value;
    if I = 0 then First := V else if not TCSSValue.Same(V, First) then AllSame := False;
  end;
  if (Important <> 0) and (Important <> Count) then Exit(False);
  if AllSame and (First is TCSSWideKeywordValue) then
  begin
    Text := First.CssText;
    Exit(False);
  end;
  { A shorthand with var() in it cannot be taken apart. All parts hold the whole text then, which is given back. }
  if AllSame and (First is TCSSPendingSubstitutionValue) then
  begin
    if TCSSPendingSubstitutionValue(First).Shorthand = ID then
      Text := TCSSPendingSubstitutionValue(First).Value.CssText;
    Exit(False);
  end;
  for I := 0 to Count - 1 do
  begin
    V := Part(ID, I);
    if (V is TCSSPendingSubstitutionValue) or (V is TCSSUnparsedDeclarationValue) then Exit(False);
    if (V is TCSSWideKeywordValue) and not (IsInitial(V) and MayHaveInitial(ID)) then Exit(False);
  end;
  Result := True;
end;

{ All parts one after the other, in the order in which they are listed. }
function TSerializer.InOrder(ID: P; const Separator: UnicodeString): UnicodeString;
var
  I: LongInt;
  V: TCSSValue;
begin
  Result := '';
  for I := 0 to LonghandCount(ID) - 1 do
  begin
    V := Part(ID, I);
    if not IsInitial(V) then Join(Result, V.CssText, Separator);
  end;
end;

{ Two parts, of which the second is left out if it is the same. }
function TSerializer.Two(ID: P): UnicodeString;
begin
  Result := Part(ID, 0).CssText;
  if not TCSSValue.Same(Part(ID, 0), Part(ID, 1)) then Result := Result + ' ' + Part(ID, 1).CssText;
end;

{ of the four sides or corners; what is the same as that on the other side is left out }
function FourOf(A, B, C, D: TCSSValue): UnicodeString;
var
  ShowB, ShowC, ShowD: Boolean;
begin
  ShowD := not TCSSValue.Same(B, D);
  ShowC := ShowD or not TCSSValue.Same(A, C);
  ShowB := ShowC or not TCSSValue.Same(A, B);
  Result := A.CssText;
  if ShowB then Result := Result + ' ' + B.CssText;
  if ShowC then Result := Result + ' ' + C.CssText;
  if ShowD then Result := Result + ' ' + D.CssText;
end;

function TSerializer.Four(ID: P): UnicodeString;
begin
  Result := FourOf(Part(ID, 0), Part(ID, 1), Part(ID, 2), Part(ID, 3));
end;

{ Are all parts the same? Then Text is what they have in common. }
function TSerializer.Common(ID: P; out Text: UnicodeString): Boolean;
var
  I: LongInt;
begin
  Text := Part(ID, 0).CssText;
  for I := 1 to LonghandCount(ID) - 1 do
    if Part(ID, I).CssText <> Text then Exit(False);
  Result := True;
end;

{ of properties with a list, whose first items belong together and so on }
function TSerializer.Layers(ID: P): UnicodeString;
var
  Count, I, Layer, Size: LongInt;
  Property_: P;
  All, V, MaskX: TCSSValue;
  Line: UnicodeString;
  Omit, HasX, HasY: Boolean;
  Origin, Clip: TCSSValueID;

  { Two boxes that can be one word. With one word both are the same. }
  procedure AddOriginAndClip;
  begin
    if (Origin = Kw.kBorderBox) and (Clip = Kw.kBorderBox) then Exit;
    if Origin = Clip then Join(Line, GetCSSValueName(Origin))
    else if (Origin = Kw.kBorderBox) and (Clip = Kw.kNoClip) then Join(Line, GetCSSValueName(Clip))
    else Join(Line, GetCSSValueName(Origin) + ' ' + GetCSSValueName(Clip));
  end;

begin
  Result := '';
  Size := LonghandCount(ID);
  Count := 1;
  { How many layers there are: as many as the longest list has. }
  for I := 0 to Size - 1 do
    if (Part(ID, I).ClassType = TCSSValueList) and (TCSSValueList(Part(ID, I)).Count > Count) then
      Count := TCSSValueList(Part(ID, I)).Count;
  { Each layer is written on its own, with only what differs from the usual. }
  for Layer := 0 to Count - 1 do
  begin
    Line := '';
    HasX := False;
    HasY := False;
    MaskX := nil;
    Origin := Kw.kBorderBox;
    for I := 0 to Size - 1 do
    begin
      Property_ := LonghandOf(ID, I);
      All := Part(ID, I);
      V := nil;
      if All.ClassType = TCSSValueList then
      begin
        if Layer < TCSSValueList(All).Count then V := TCSSValueList(All)[Layer];
      end
      { There is only one colour, and it belongs to the last layer. }
      else if Property_ = P.kBackgroundColor then
      begin
        if Layer = Count - 1 then V := All;
      end
      else if Layer = 0 then V := All;
      if V = nil then Continue;
      Omit := IsInitial(V);
      { The shorthand cannot say these, so they must be as usual. }
      if Property_ = P.kAnimationTimeline then
      begin
        if not IsWord(V, Kw.kAuto) or (Layer > 0) then Exit('');
        Omit := True;
      end
      else if (Property_ = P.kAnimationRangeStart) or (Property_ = P.kAnimationRangeEnd) then
      begin
        if not IsWord(V, Kw.kNormal) or (Layer > 0) then Exit('');
        Omit := True;
      end
      else if Property_ = P.kTransitionBehavior then Omit := Omit or IsWord(V, Kw.kNormal)
      else if (Property_ = P.kTransitionDelay) or (Property_ = P.kTransitionDuration) then Omit := Omit or IsZero(V)
      else if Property_ = P.kTransitionTimingFunction then Omit := Omit or IsWord(V, Kw.kEase)
      else if Property_ = P.kTransitionProperty then
        Omit := Omit or IsWord(V, Kw.kAll) or ((V is TCSSCustomIdentValue) and
          (TCSSCustomIdentValue(V).PropertyID = P.kAll))
      else if ID = P.kMask then
      begin
        if Property_ = P.kMaskImage then Omit := Omit or IsWord(V, Kw.kNone)
        else if Property_ = P.kMaskOrigin then
        begin
          if V is TCSSIdentifierValue then Origin := TCSSIdentifierValue(V).ValueID;
          Omit := True;
        end
        else if Property_ = P.kMaskClip then
        begin
          Clip := Kw.kBorderBox;
          if V is TCSSIdentifierValue then Clip := TCSSIdentifierValue(V).ValueID;
          AddOriginAndClip;
          Omit := True;
        end
        else if Property_ = P.kMaskComposite then Omit := Omit or IsWord(V, Kw.kAdd)
        else if Property_ = P.kMaskMode then Omit := Omit or IsWord(V, Kw.kMatchSource)
        else if Property_ = P.kMaskRepeat then
          Omit := Omit or ((V is TCSSRepeatStyleValue) and (TCSSRepeatStyleValue(V).X = Kw.kRepeat) and
            (TCSSRepeatStyleValue(V).Y = Kw.kRepeat))
        else if Property_ = P.kMaskSize then Omit := Omit or IsWord(V, Kw.kAuto)
        else if Property_ = P.kWebkitMaskPositionX then
        begin
          Omit := True;
          MaskX := V;
        end
        else if Property_ = P.kWebkitMaskPositionY then
        begin
          Omit := True;
          if (MaskX <> nil) and ((MaskX.CssText <> '0%') or (V.CssText <> '0%')) then
          begin
            HasX := True;
            HasY := True;
            Join(Line, MaskX.CssText + ' ' + V.CssText);
          end;
        end;
      end;
      if Omit then Continue;
      { A size can only stand behind a position, with a slash between them. }
      if (Property_ = P.kBackgroundSize) or (Property_ = P.kMaskSize) then
      begin
        if HasX or HasY then Line := Line + ' / ' else Line := Line + ' 0% 0% / ';
        Line := Line + V.CssText;
      end
      else Join(Line, V.CssText);
      if Property_ = P.kBackgroundPositionX then HasX := True;
      if Property_ = P.kBackgroundPositionY then HasY := True;
    end;
    if Line = '' then
      if ID = P.kMask then Line := 'none'
      else if ID = P.kTransition then Line := 'all';
    Join(Result, Line, ', ');
  end;
end;

{ without what is so anyway }
function BorderText(const Width, Style, Color: UnicodeString): UnicodeString;
begin
  Result := '';
  if Width <> 'medium' then Result := Width;
  if Style <> 'none' then Join(Result, Style);
  if Color <> 'currentcolor' then Join(Result, Color);
end;

{ border also resets the picture of the border. If there is one, the shorthand would lose it and so cannot be used. All
  sides must be the same too. }
function TSerializer.Border(Width, Style, Color: P): UnicodeString;
const
  kImage: array[0..4] of TCSSPropertyID = (P.kBorderImageSource, P.kBorderImageSlice, P.kBorderImageWidth,
    P.kBorderImageOutset, P.kBorderImageRepeat);
var
  Each: P;
  V: TCSSValue;
  W, S, C: UnicodeString;
begin
  for Each in kImage do
  begin
    V := Value(Each);
    if (V <> nil) and not IsInitial(V) and not TCSSValue.Same(V, InitialValueOf(Each)) then Exit('');
  end;
  if not Common(Width, W) or not Common(Style, S) or not Common(Color, C) then Exit('');
  Result := BorderText(W, S, C);
end;

{ The border of one side. }
function TSerializer.Side(ID: P): UnicodeString;
begin
  Result := BorderText(Part(ID, 0).CssText, Part(ID, 1).CssText, Part(ID, 2).CssText);
end;

{ Only the picture, if all else is as usual; otherwise everything. }
function TSerializer.BorderImage: UnicodeString;
const
  ID = P.kBorderImage;
var
  I: LongInt;
  IsPlain: Boolean;
begin
  IsPlain := True;
  for I := 1 to LonghandCount(ID) - 1 do
    if not TCSSValue.Same(Part(ID, I), InitialValueOf(LonghandOf(ID, I))) then IsPlain := False;
  Result := Part(ID, 0).CssText;
  if IsPlain then Exit;
  for I := 1 to LonghandCount(ID) - 1 do
    if I in [2, 3] then Result := Result + ' / ' + Part(ID, I).CssText
    else Result := Result + ' ' + Part(ID, I).CssText;
end;

{ Each corner has two radii. The second ones are written behind a slash if they differ. }
function TSerializer.BorderRadius: UnicodeString;
const
  ID = P.kBorderRadius;
var
  A, B, C, D: TCSSValuePair;
begin
  A := Value(P.kBorderTopLeftRadius) as TCSSValuePair;
  B := Value(P.kBorderTopRightRadius) as TCSSValuePair;
  C := Value(P.kBorderBottomRightRadius) as TCSSValuePair;
  D := Value(P.kBorderBottomLeftRadius) as TCSSValuePair;
  Result := FourOf(A.First, B.First, C.First, D.First);
  if not TCSSValue.Same(A.First, A.Second) or not TCSSValue.Same(B.First, B.Second) or
    not TCSSValue.Same(C.First, C.Second) or not TCSSValue.Same(D.First, D.Second) then
    Result := Result + ' / ' + FourOf(A.Second, B.Second, C.Second, D.Second);
end;

{ the word for a percentage of font-stretch. False if there is none }
function StretchWord(Value: TCSSValue; out Text: UnicodeString): Boolean;
const
  kWidths: array[0..8] of Double = (50, 62.5, 75, 87.5, 100, 112.5, 125, 150, 200);
  kWords: array[0..8] of UnicodeString = ('ultra-condensed', 'extra-condensed', 'condensed', 'semi-condensed',
    'normal', 'semi-expanded', 'expanded', 'extra-expanded', 'ultra-expanded');
var
  I: LongInt;
  Number: Double;
begin
  if Value is TCSSIdentifierValue then
  begin
    Text := Value.CssText;
    Exit(True);
  end;
  if (Value is TCSSPrimitiveValue) and TCSSPrimitiveValue(Value).GetValueIfKnown(Number) then
    for I := 0 to 8 do
      if Number = kWidths[I] then
      begin
        Text := kWords[I];
        Exit(True);
      end;
  Result := False;
end;

{ font can say only some of what it sets. All the rest must be as usual, or there is no text. }
function TSerializer.Font: UnicodeString;
const
  ID = P.kFont;
  { these must be as they are when nothing is said }
  kNormal: array[0..8] of TCSSPropertyID = (P.kFontVariantLigatures, P.kFontVariantNumeric, P.kFontVariantEastAsian,
    P.kFontVariationSettings, P.kFontFeatureSettings, P.kFontVariantAlternates, P.kFontVariantPosition,
    P.kFontVariantEmoji, P.kFontLanguageOverride);
  kAuto: array[0..1] of TCSSPropertyID = (P.kFontKerning, P.kFontOpticalSizing);
var
  Each: P;
  I: LongInt;
  First, V: TCSSValue;
  Stretch: UnicodeString;

  procedure Add(V: TCSSValue);
  begin
    if not IsWord(V, Kw.kNormal) then Join(Result, V.CssText);
  end;

begin
  First := Part(ID, 0);
  { A font of the system, as in font: caption. }
  if First is TCSSPendingSystemFontValue then
  begin
    for I := 1 to LonghandCount(ID) - 1 do
      if not TCSSValue.Same(First, Part(ID, I)) then Exit('');
    Exit(GetCSSValueName(TCSSPendingSystemFontValue(First).SystemFontID));
  end;
  for I := 1 to LonghandCount(ID) - 1 do
    if Part(ID, I) is TCSSPendingSystemFontValue then Exit('');
  for Each in kNormal do
  begin
    V := Value(Each);
    if (V <> nil) and not IsWord(V, Kw.kNormal) then Exit('');
  end;
  for Each in kAuto do
    if IsWordOtherThan(Value(Each), Kw.kAuto) then Exit('');
  V := Value(P.kFontSizeAdjust);
  if (V <> nil) and not IsWord(V, Kw.kNone) then Exit('');
  V := Value(P.kFontVariantCaps);
  if IsWordOtherThan(V, Kw.kNormal) and IsWordOtherThan(V, Kw.kSmallCaps) then Exit('');
  if not StretchWord(Value(P.kFontStretch), Stretch) then Exit('');
  { From here on it can be said. Size and family always have to be there. }
  Result := '';
  Add(Value(P.kFontStyle));
  Add(V);
  Add(Value(P.kFontWeight));
  if Stretch <> 'normal' then Join(Result, Stretch);
  Join(Result, Text(P.kFontSize));
  if not IsWord(Value(P.kLineHeight), Kw.kNormal) then Result := Result + ' / ' + Text(P.kLineHeight);
  Join(Result, Text(P.kFontFamily));
end;

{ "none" is for ligatures only and cannot stand together with others. }
function TSerializer.FontVariant: UnicodeString;
const
  kParts: array[0..5] of TCSSPropertyID = (P.kFontVariantCaps, P.kFontVariantAlternates, P.kFontVariantNumeric,
    P.kFontVariantEastAsian, P.kFontVariantPosition, P.kFontVariantEmoji);
var
  Each: P;
  HasNoLigatures: Boolean;
begin
  Result := '';
  HasNoLigatures := IsWord(Value(P.kFontVariantLigatures), Kw.kNone);
  if not IsWord(Value(P.kFontVariantLigatures), Kw.kNormal) then Result := Text(P.kFontVariantLigatures);
  for Each in kParts do
    if not IsWord(Value(Each), Kw.kNormal) then
    begin
      if HasNoLigatures then Exit('');
      Join(Result, Text(Each));
    end;
  if Result = '' then Result := 'normal';
end;

{ Lists what the browser may make up itself if the font does not have it. }
function TSerializer.FontSynthesis: UnicodeString;
begin
  Result := '';
  if IsWord(Value(P.kFontSynthesisWeight), Kw.kAuto) then Join(Result, 'weight');
  if IsWord(Value(P.kFontSynthesisStyle), Kw.kAuto) then Join(Result, 'style');
  if IsWord(Value(P.kFontSynthesisSmallCaps), Kw.kAuto) then Join(Result, 'small-caps');
  if Result = '' then Result := 'none';
end;

{ The syntax allows distance and rotation only behind a path, and so some parts have to be written although they are as
  usual. }
function TSerializer.Offset: UnicodeString;
var
  Position, Path, Distance, Rotate, Anchor: TCSSValue;
  List: TCSSValueList;
  HasDistance, IsAuto, IsZeroAngle, HasRotate, HasPath: Boolean;
begin
  Position := Value(P.kOffsetPosition);
  Path := Value(P.kOffsetPath);
  Distance := Value(P.kOffsetDistance);
  Rotate := Value(P.kOffsetRotate);
  Anchor := Value(P.kOffsetAnchor);
  HasDistance := not IsZero(Distance);
  IsAuto := IsWord(Rotate, Kw.kAuto);
  IsZeroAngle := False;
  if Rotate is TCSSValueList then
  begin
    List := TCSSValueList(Rotate);
    IsAuto := IsWord(List[0], Kw.kAuto) and ((List.Count = 1) or IsZero(List[1]));
    IsZeroAngle := (List.Count = 1) and IsZero(List[0]);
  end;
  HasRotate := (HasDistance and IsZeroAngle) or not IsAuto;
  HasPath := HasRotate or HasDistance or not IsWord(Path, Kw.kNone);
  Result := '';
  if not HasPath or not IsWord(Position, Kw.kNormal) then Result := Position.CssText;
  if HasPath then Join(Result, Path.CssText);
  if HasDistance then Join(Result, Distance.CssText);
  if HasRotate then Join(Result, Rotate.CssText);
  if not IsWord(Anchor, Kw.kAuto) then Result := Result + ' / ' + Anchor.CssText;
end;

{ What is as usual is left out; if that is everything, "none" remains. }
function TSerializer.TextDecoration: UnicodeString;
const
  ID = P.kTextDecoration;
var
  I: LongInt;
  V: TCSSValue;
  Usual: TCSSValueID;
begin
  Result := '';
  for I := 0 to LonghandCount(ID) - 1 do
  begin
    V := Part(ID, I);
    if LonghandOf(ID, I) = P.kTextDecorationThickness then Usual := Kw.kAuto
    else if LonghandOf(ID, I) = P.kTextDecorationLine then Usual := Kw.kNone
    else if LonghandOf(ID, I) = P.kTextDecorationStyle then Usual := Kw.kSolid
    else Usual := Kw.kCurrentcolor;
    if not IsInitial(V) and not IsWord(V, Usual) then Join(Result, V.CssText);
  end;
  if Result = '' then Result := 'none';
end;

{ The height stands behind a slash. }
function TSerializer.Columns(ID: P): UnicodeString;
var
  I: LongInt;
  V, Height: TCSSValue;
begin
  Result := '';
  Height := nil;
  for I := 0 to LonghandCount(ID) - 1 do
  begin
    V := Part(ID, I);
    if LonghandOf(ID, I) = P.kColumnHeight then Height := V
    else if LonghandOf(ID, I) = P.kColumnWrap then
    begin
      if not IsInitial(V) and not IsWord(V, Kw.kAuto) then Exit('');
    end
    else if not IsInitial(V) and not IsWord(V, Kw.kAuto) then Join(Result, V.CssText);
  end;
  if Result = '' then Result := 'auto';
  if (Height <> nil) and not IsInitial(Height) and not IsWord(Height, Kw.kAuto) then
    Result := Result + ' / ' + Height.CssText;
end;

{ row and nowrap are left out, but one word must remain. }
function TSerializer.FlexFlow(ID: P): UnicodeString;
var
  I: LongInt;
  V: TCSSValue;
begin
  Result := '';
  for I := 0 to LonghandCount(ID) - 1 do
  begin
    V := Part(ID, I);
    if not IsInitial(V) and not TCSSValue.Same(V, InitialValueOf(LonghandOf(ID, I))) then Join(Result, V.CssText);
  end;
  if Result = '' then Result := Part(ID, 0).CssText;
end;

{ must the second line be said, when it would follow from the first one? }
function MustSayLine(First, Second: TCSSValue): Boolean;
begin
  Result := (Second is TCSSValueList) or (not TCSSValue.Same(First, Second) and
    ((First is TCSSCustomIdentValue) or not IsWord(Second, Kw.kAuto)));
end;

{ From the start line to the end line, with a slash. }
function TSerializer.GridLine(ID: P): UnicodeString;
begin
  Result := Part(ID, 0).CssText;
  if MustSayLine(Part(ID, 0), Part(ID, 1)) then Result := Result + ' / ' + Part(ID, 1).CssText;
end;

{ Four lines. What is behind the last one that has to be said is left out. }
function TSerializer.GridArea(ID: P): UnicodeString;
var
  HasColumnStart, HasRowEnd, HasColumnEnd: Boolean;
begin
  HasColumnEnd := MustSayLine(Part(ID, 1), Part(ID, 3));
  HasRowEnd := HasColumnEnd or MustSayLine(Part(ID, 0), Part(ID, 2));
  HasColumnStart := HasRowEnd or MustSayLine(Part(ID, 0), Part(ID, 1));
  Result := Part(ID, 0).CssText;
  if HasColumnStart then Result := Result + ' / ' + Part(ID, 1).CssText;
  if HasRowEnd then Result := Result + ' / ' + Part(ID, 2).CssText;
  if HasColumnEnd then Result := Result + ' / ' + Part(ID, 3).CssText;
end;

{ the names of the areas in one row, with dots where there is none }
function AreaRowText(Areas: TCSSGridTemplateAreasValue; Row: LongInt): UnicodeString;
var
  Column: LongInt;
  Each: TNamedGridArea;
  Name: UnicodeString;
begin
  Result := '';
  for Column := 0 to Areas.ColumnCount - 1 do
  begin
    Name := '.';
    for Each in Areas.Areas do
      if (Row >= Each.Area.Rows.StartLine) and (Row < Each.Area.Rows.EndLine) and
        (Column >= Each.Area.Columns.StartLine) and (Column < Each.Area.Columns.EndLine) then
        Name := UnicodeString(Each.Name);
    Join(Result, Name);
  end;
end;

{ repeat() cannot stand together with drawn areas. }
function HasRepeat(Value: TCSSValue): Boolean;
var
  I: SizeInt;
begin
  if Value is TCSSValueList then
    for I := 0 to TCSSValueList(Value).Count - 1 do
      if (TCSSValueList(Value)[I] is TCSSGridAutoRepeatValue) or
        (TCSSValueList(Value)[I] is TCSSGridIntegerRepeatValue) then
        Exit(True);
  Result := False;
end;

{ Rows and columns; or, if there are named areas, the rows as pictures of the areas with their heights behind them. }
function TSerializer.GridTemplate(ID: P): UnicodeString;
var
  Rows, Columns_, Areas, Each: TCSSValue;
  I: SizeInt;
  Row: LongInt;
begin
  Rows := Value(P.kGridTemplateRows);
  Columns_ := Value(P.kGridTemplateColumns);
  Areas := Value(P.kGridTemplateAreas);
  if not (Areas is TCSSGridTemplateAreasValue) and IsWord(Rows, Kw.kNone) and IsWord(Columns_, Kw.kNone) then
    Exit('none');
  if (Areas is TCSSGridTemplateAreasValue) and IsWord(Rows, Kw.kNone) then Exit('');
  if not (Rows is TCSSValueList) or not (Areas is TCSSGridTemplateAreasValue) then
    Exit(Rows.CssText + ' / ' + Columns_.CssText);
  { From here on with areas: one text for each row. }
  if HasRepeat(Rows) or HasRepeat(Columns_) then Exit('');
  Result := '';
  Row := 0;
  for I := 0 to TCSSValueList(Rows).Count - 1 do
  begin
    Each := TCSSValueList(Rows)[I];
    if Each is TCSSBracketedValueList then
    begin
      Join(Result, Each.CssText);
      Continue;
    end;
    Join(Result, TCSSStringValue.Create(AreaRowText(TCSSGridTemplateAreasValue(Areas), Row)).CssText);
    Inc(Row);
    if not IsWord(Each, Kw.kAuto) then Join(Result, Each.CssText);
  end;
  if Row <> TCSSGridTemplateAreasValue(Areas).RowCount then Exit('');
  if not IsWord(Columns_, Kw.kNone) then Result := Result + ' / ' + Columns_.CssText;
end;

{ Either what grid-template can say, or one direction that is laid out by itself (auto-flow) and the other one given. }
function TSerializer.Grid(ID: P): UnicodeString;
var
  Rows, Columns_, Flow, AutoRows, AutoColumns: TCSSValue;
  HasRows, HasColumns, HasAutoRows, HasAutoColumns, IsUsualFlow: Boolean;
  FlowText: UnicodeString;

  function IsAuto(Value: TCSSValue): Boolean;
  begin
    Result := Value.CssText = 'auto';
  end;

begin
  Rows := Value(P.kGridTemplateRows);
  Columns_ := Value(P.kGridTemplateColumns);
  Flow := Value(P.kGridAutoFlow);
  AutoRows := Value(P.kGridAutoRows);
  AutoColumns := Value(P.kGridAutoColumns);
  HasAutoRows := not IsAuto(AutoRows);
  HasAutoColumns := not IsAuto(AutoColumns);
  IsUsualFlow := Flow.CssText = 'row';
  if (HasAutoRows or HasAutoColumns or not IsUsualFlow) and not IsWord(Value(P.kGridTemplateAreas), Kw.kNone) then
    Exit('');
  HasRows := not IsWord(Rows, Kw.kNone);
  HasColumns := not IsWord(Columns_, Kw.kNone);
  if (HasRows and HasAutoRows) or (HasColumns and HasAutoColumns) or (HasAutoRows and HasAutoColumns) then Exit('');
  if IsUsualFlow and not HasAutoRows and not HasAutoColumns then Exit(GridTemplate(P.kGridTemplate));
  if HasRows and HasColumns then Exit('');
  FlowText := 'auto-flow';
  if Pos('dense', Flow.CssText) > 0 then FlowText := FlowText + ' dense';
  if Pos('column', Flow.CssText) > 0 then
  begin
    Result := Rows.CssText + ' / ' + FlowText;
    if HasAutoColumns then Result := Result + ' ' + AutoColumns.CssText;
  end
  else
  begin
    Result := FlowText;
    if HasAutoRows then Result := Result + ' ' + AutoRows.CssText;
    Result := Result + ' / ' + Columns_.CssText;
  end;
end;

{ of scroll-timeline and view-timeline }
function TSerializer.Timeline(ID: P): UnicodeString;
var
  I: SizeInt;
  Line: UnicodeString;

  function Item(Index: LongInt): TCSSValue;
  begin
    Result := Part(ID, Index);
    if Result is TCSSValueList then Result := TCSSValueList(Result)[I mod TCSSValueList(Result).Count];
  end;

begin
  Result := '';
  if not (Part(ID, 0) is TCSSValueList) then Exit(Part(ID, 0).CssText);
  for I := 0 to TCSSValueList(Part(ID, 0)).Count - 1 do
  begin
    Line := Item(0).CssText;
    if not IsWord(Item(1), Kw.kBlock) then Join(Line, Item(1).CssText);
    if (LonghandCount(ID) > 2) and (Item(2).CssText <> 'auto') then Join(Line, Item(2).CssText);
    Join(Result, Line, ', ');
  end;
end;

{ Only the old words. "page" was called "always". }
function TSerializer.PageBreak(ID: P): UnicodeString;
begin
  Result := Part(ID, 0).CssText;
  if Result = 'page' then Result := 'always'
  else if (Result <> 'auto') and (Result <> 'left') and (Result <> 'right') and (Result <> 'avoid') then Result := '';
end;

{ What to cut off, and where. "trim-both" goes without saying if there is an edge. }
function TSerializer.TextBox: UnicodeString;
var
  Trim_, Edge: TCSSValue;
begin
  Trim_ := Value(P.kTextBoxTrim);
  Edge := Value(P.kTextBoxEdge);
  if IsWord(Edge, Kw.kAuto) then
  begin
    if IsWord(Trim_, Kw.kNone) then Exit('normal');
    Exit(Trim_.CssText);
  end;
  if IsWord(Trim_, Kw.kTrimBoth) then Exit(Edge.CssText);
  Result := Trim_.CssText + ' ' + Edge.CssText;
end;

{ Two pairs have a word of their own. }
function TSerializer.TextSpacing: UnicodeString;
var
  Auto, Trim_: UnicodeString;
begin
  Auto := Text(P.kTextAutospace);
  Trim_ := Text(P.kTextSpacingTrim);
  if (Auto = 'normal') and (Trim_ = 'normal') then Exit('normal');
  if (Auto = 'no-autospace') and (Trim_ = 'space-all') then Exit('none');
  Result := '';
  if Trim_ <> 'normal' then Result := Trim_;
  if Auto <> 'normal' then Join(Result, Auto);
end;

{ "wrap" goes without saying. }
function TSerializer.TextWrap: UnicodeString;
var
  Mode, Style: UnicodeString;
begin
  Mode := Text(P.kTextWrapMode);
  Style := Text(P.kTextWrapStyle);
  if (Style = 'auto') or (Style = 'initial') then Result := Mode
  else if (Mode = 'wrap') or (Mode = 'initial') then Result := Style
  else Result := Mode + ' ' + Style;
  if Result = 'initial' then Result := 'wrap';
end;

{ The old words such as pre and nowrap each stand for two properties. What has no old word is written as those. }
function TSerializer.WhiteSpace: UnicodeString;
var
  Collapse, Mode: UnicodeString;
begin
  Collapse := Text(P.kWhiteSpaceCollapse);
  Mode := Text(P.kTextWrapMode);
  if Collapse = 'initial' then Collapse := 'collapse';
  if Mode = 'initial' then Mode := 'wrap';
  if Mode = 'wrap' then
  begin
    if Collapse = 'collapse' then Result := 'normal'
    else if Collapse = 'preserve' then Result := 'pre-wrap'
    else if Collapse = 'preserve-breaks' then Result := 'pre-line'
    else Result := Collapse;
  end
  else if Collapse = 'collapse' then Result := 'nowrap'
  else if Collapse = 'preserve' then Result := 'pre'
  else Result := Collapse + ' ' + Mode;
end;

{ The new form and the one with -webkit- say different things. Empty if the wanted form cannot say it. }
function TSerializer.LineClamp(IsWebkit: Boolean): UnicodeString;
var
  Lines, Ellipsis, Continue_: TCSSValue;
begin
  Lines := Value(P.kMaxLines);
  Ellipsis := Value(P.kBlockEllipsis);
  Continue_ := Value(P.kContinue);
  if IsWord(Continue_, Kw.kNormal) then
  begin
    if (Lines is TCSSIdentifierValue) and IsWord(Ellipsis, Kw.kNoEllipsis) then Exit('none');
    Exit('');
  end;
  Result := '';
  if not (Lines is TCSSIdentifierValue) or IsWord(Ellipsis, Kw.kEllipsis) then
  begin
    if IsWebkit and not (Lines is TCSSNumericLiteralValue) then Exit('');
    Result := Lines.CssText;
  end
  else if IsWebkit then Exit('');
  if not IsWord(Ellipsis, Kw.kEllipsis) then
  begin
    if IsWebkit then Exit('');
    Join(Result, Ellipsis.CssText);
  end;
  if IsWord(Continue_, Kw.kWebkitLegacy) then
  begin
    if not IsWebkit then Join(Result, Continue_.CssText);
  end
  else if IsWebkit then Exit('');
end;

{ The order is left out if it is as usual. }
function TSerializer.PositionTry: UnicodeString;
begin
  Result := '';
  if not IsWord(Value(P.kPositionTryOrder), Kw.kNormal) then Result := Text(P.kPositionTryOrder);
  Join(Result, Part(P.kPositionTry, 1).CssText);
end;

{ The kind stands behind a slash. }
function TSerializer.Container: UnicodeString;
begin
  Result := Text(P.kContainerName);
  if not IsWord(Value(P.kContainerType), Kw.kNormal) then Result := Result + ' / ' + Text(P.kContainerType);
end;

{ empty if one cannot say it }
function TSerializer.Shorthand(ID: P): UnicodeString;
begin
  if not CommonChecks(ID, Result) then Exit;
  case ID of
    P.kAnimation, P.kBackgroundPosition, P.kBackground, P.kTransition, P.kMaskPosition, P.kMask: Result := Layers(ID);
    P.kBorder: Result := Border(P.kBorderWidth, P.kBorderStyle, P.kBorderColor);
    P.kBorderBlock: Result := Border(P.kBorderBlockWidth, P.kBorderBlockStyle, P.kBorderBlockColor);
    P.kBorderInline: Result := Border(P.kBorderInlineWidth, P.kBorderInlineStyle, P.kBorderInlineColor);
    P.kBorderTop, P.kBorderRight, P.kBorderBottom, P.kBorderLeft: Result := Side(ID);
    P.kBorderImage: Result := BorderImage;
    P.kBorderRadius: Result := BorderRadius;
    P.kBorderBlockStart, P.kBorderBlockEnd, P.kBorderInlineStart, P.kBorderInlineEnd, P.kOutline, P.kFlex,
      P.kListStyle, P.kTextEmphasis, P.kWebkitTextStroke: Result := InOrder(ID);
    P.kColumnRule:
    begin
      Result := Side(ID);
      if Result = '' then Result := 'medium';
    end;
    P.kBorderColor, P.kBorderWidth, P.kBorderStyle, P.kInset, P.kMargin, P.kPadding, P.kScrollPadding,
      P.kScrollMargin: Result := Four(ID);
    P.kColumns: Result := Columns(ID);
    P.kContainer: Result := Container;
    P.kContainIntrinsicSize: if not Common(ID, Result) then Result := InOrder(ID);
    P.kFlexFlow: Result := FlexFlow(ID);
    P.kGrid: Result := Grid(ID);
    P.kGridArea: Result := GridArea(ID);
    P.kGridColumn, P.kGridRow: Result := GridLine(ID);
    P.kGridTemplate: Result := GridTemplate(ID);
    P.kLineClamp: Result := LineClamp(False);
    P.kAlternativeWebkitLineClamp: Result := LineClamp(True);
    P.kFont: Result := Font;
    P.kFontSynthesis: Result := FontSynthesis;
    P.kFontVariant: Result := FontVariant;
    P.kOffset: Result := Offset;
    P.kTextDecoration: Result := TextDecoration;
    P.kTextBox: Result := TextBox;
    P.kTextSpacing: Result := TextSpacing;
    P.kTextWrap: Result := TextWrap;
    P.kMarker: if not Common(ID, Result) then Result := '';
    P.kScrollTimeline, P.kViewTimeline: Result := Timeline(ID);
    P.kPageBreakAfter, P.kPageBreakBefore, P.kPageBreakInside: Result := PageBreak(ID);
    P.kWhiteSpace: Result := WhiteSpace;
    P.kPositionTry: Result := PositionTry;
    P.kBorderSpacing, P.kBorderBlockColor, P.kBorderBlockStyle, P.kBorderBlockWidth, P.kBorderInlineColor,
      P.kBorderInlineStyle, P.kBorderInlineWidth, P.kGap, P.kInterestDelay, P.kInsetBlock, P.kInsetInline,
      P.kPlaceContent, P.kPlaceItems, P.kPlaceSelf, P.kMarginBlock, P.kMarginInline, P.kOverflow,
      P.kOverscrollBehavior, P.kPaddingBlock, P.kPaddingInline, P.kCornerTopShape, P.kCornerRightShape,
      P.kCornerBottomShape, P.kCornerLeftShape, P.kCornerBlockStartShape, P.kCornerBlockEndShape,
      P.kCornerInlineStartShape, P.kCornerInlineEndShape, P.kScrollPaddingBlock, P.kScrollPaddingInline,
      P.kScrollMarginBlock, P.kScrollMarginInline: Result := Two(ID);
    P.kCornerShape: Result := FourOf(Value(P.kCornerTopLeftShape), Value(P.kCornerTopRightShape),
      Value(P.kCornerBottomRightShape), Value(P.kCornerBottomLeftShape));
    else Result := '';
  end;
end;

{ "To serialize a CSS declaration block" of the CSSOM standard. For each property the largest shorthand is tried that it
  belongs to; if that can say all of its parts they are done with. If none can, the property is written by itself. }
function TSerializer.AsText: UnicodeString;
var
  Item: TCSSPropertyValue;
  IsWritten: array[TCSSPropertyID] of Boolean;
  WasTried: array[TCSSPropertyID] of Boolean;
  Each: P;
  I: LongInt;
  Value_: UnicodeString;
  IsDone: Boolean;

  procedure Write_(const Name, AText: UnicodeString; IsImportant: Boolean);
  begin
    if Result <> '' then Result := Result + ' ';
    Result := Result + Name + ': ' + AText;
    if IsImportant then Result := Result + ' !important';
    Result := Result + ';';
  end;

  function HasWrittenPart(ID: P): Boolean;
  var
    J: LongInt;
  begin
    for J := 0 to LonghandCount(ID) - 1 do
      if IsWritten[LonghandOf(ID, J)] then Exit(True);
    Result := False;
  end;

begin
  Result := '';
  FillChar(IsWritten, SizeOf(IsWritten), 0);
  FillChar(WasTried, SizeOf(WasTried), 0);
  for Item in FItems do
  begin
    if Item.ID = P.kVariable then
    begin
      Write_(SerializeIdentifier(UnicodeString(Item.CustomName)), Item.Value.CssText, Item.IsImportant);
      Continue;
    end;
    if IsWritten[Item.ID] then Continue;
    IsDone := False;
    if Item.ID <> P.kAll then
      for Each in gShorthands[Item.ID] do
      begin
        if (LonghandCount(Each) = 1) or WasTried[Each] then Continue;
        if PropertyData(Each).Flags * [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kDisabled] <> [] then Continue;
        WasTried[Each] := True;
        if HasWrittenPart(Each) then Continue;
        Value_ := Shorthand(Each);
        if Value_ = '' then Continue;
        Write_(GetCSSPropertyName(Each), Value_, Item.IsImportant);
        for I := 0 to LonghandCount(Each) - 1 do IsWritten[LonghandOf(Each, I)] := True;
        IsDone := True;
        Break;
      end;
    if not IsDone then Write_(GetCSSPropertyName(Item.ID), Item.Value.CssText, Item.IsImportant);
  end;
end;

{ --- for others --- }

{ What cssText and the attribute style give. }
function StyleText(Properties: TCSSPropertyValueSet): UnicodeString;
var
  Serializer: TSerializer;
begin
  Serializer := TSerializer.Create(Properties, True);
  try
    Result := Serializer.AsText;
  finally
    Serializer.Free;
  end;
end;

function ShorthandText(Properties: TCSSPropertyValueSet; ID: TCSSPropertyID): UnicodeString;
var
  Serializer: TSerializer;
begin
  Serializer := TSerializer.Create(Properties, True);
  try
    Result := Serializer.Shorthand(ID);
  finally
    Serializer.Free;
  end;
end;

{ What getPropertyValue gives. }
function PropertyValueText(Properties: TCSSPropertyValueSet; ID: TCSSPropertyID): UnicodeString;
var
  I, All: SizeInt;
begin
  All := Properties.FindPropertyIndex(P.kAll);
  if ID = P.kAll then
  begin
    if All < 0 then Exit('');
    for I := All + 1 to Properties.Count - 1 do
      if (Properties[I].ID <> P.kVariable) and
        (TCSSPropertyFlag.kAffectedByAll in PropertyData(Properties[I].ID).Flags) and
        not TCSSValue.Same(Properties[I].Value, Properties[All].Value) then
        Exit('');
    Exit(Properties[All].Value.CssText);
  end;
  if IsShorthand(ID) then Exit(ShorthandText(Properties, ID));
  I := Properties.FindPropertyIndex(ID);
  if (I < All) and (TCSSPropertyFlag.kAffectedByAll in PropertyData(ID).Flags) then I := All;
  if I >= 0 then Result := Properties[I].Value.CssText else Result := '';
end;

function PropertyValueText(Properties: TCSSPropertyValueSet; const CustomName: TAtomicString): UnicodeString;
var
  I: SizeInt;
begin
  I := Properties.FindPropertyIndex(CustomName);
  if I >= 0 then Result := Properties[I].Value.CssText else Result := '';
end;

function IsPropertyImportant(Properties: TCSSPropertyValueSet; ID: TCSSPropertyID): Boolean;
var
  I: SizeInt;
  Index: LongInt;
begin
  I := Properties.FindPropertyIndex(ID);
  if I >= 0 then Exit(Properties[I].IsImportant);
  if not IsShorthand(ID) then Exit(False);
  for Index := 0 to LonghandCount(ID) - 1 do
    if not IsPropertyImportant(Properties, LonghandOf(ID, Index)) then Exit(False);
  Result := True;
end;

initialization
  FindShorthands;
end.
