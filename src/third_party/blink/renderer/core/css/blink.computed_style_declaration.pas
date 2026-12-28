{ blink.computed_style_declaration - what getComputedStyle gives. After Chromium 150's
  third_party/blink/renderer/core/css/: css_computed_style_declaration.*, properties/computed_style_utils.* and the
  functions CSSValueFromComputedStyleInternal that ask for the layout. Copyright 2004 Zack Rusin, 2004-2012 Apple Inc.,
  2007 Alexey Proskuryakov, Nicholas Shanks, 2011 Sencha, Inc.; The Chromium Authors. Pascal version copyright (c) 2026
  telperion2025. LGPL 2 or later, see licences/lgpl-2.txt. What is different here:
  - A shorthand is made from the texts of its parts.
  - The tracks of a grid are as they were written, not as they came out. }
unit blink.computed_style_declaration;

{$mode delphi}{$H+}{$implicitexceptions off}

interface

uses
  blink.heap, blink.atomic_string, blink.css_selector, blink.script_wrappable, blink.dom,
    blink.computed_style_constants,
  blink.computed_style, blink.css_property_names, blink.css_property_value_set, blink.css_parser_context,
  blink.css_style_declaration, blink.page_layout;

type
  { It keeps no values: each question looks at the style that the element has at that moment, for which the page may
    have to be styled or laid out first. }
  TComputedDeclaration = class(TCSSStyleDeclaration)
  private
    FElement: TElement;
    { What is asked for is of ::before or the like, and not of the element itself. }
    FPseudoId: TPseudoId;
    { The style as it is now. Page is what was laid out, if NeedsLayout says so. }
    function StyleNow(NeedsLayout: Boolean; out Page: TPageLayout): TComputedStyle;
    { What came out for a property when the page was laid out. }
    function UsedText(Page: TPageLayout; Style: TComputedStyle; ID: TCSSPropertyID; out Text: UnicodeString): Boolean;
    { The names of all variables that the element has. }
    function CustomNames(Style: TComputedStyle): TAtomicStrings;
  public
    { PseudoId is kPseudoIdInvalid if there is nothing of that name }
    constructor Create(AElement: TElement; APseudoId: TPseudoId);
    procedure Trace(Visitor: TVisitor); override;
    function Properties: TCSSPropertyValueSet; override;
    function Context: TCSSParserContext; override;
    function IsReadOnly: Boolean; override;
    function CssText: UnicodeString; override;
    function Count: LongInt; override;
    function NameOf(Index: LongInt): UnicodeString; override;
    function TextOf(ID: TCSSPropertyID): UnicodeString; override;
    function TextOf(const CustomName: TAtomicString): UnicodeString; override;
  end;

implementation

uses
  blink.property_registration, gfx.geometry, gfx.transform, blink.idl, blink.computed_style_text,
  blink.css_direction_aware_resolver,
  blink.css_parser_mode, blink.css_primitive_value, blink.css_property_value, blink.css_value,
  blink.css_value_keywords, blink.css_value_text, blink.layout_geometry, blink.layout_object, blink.layout_result,
  blink.layout_style, blink.layout_unit, blink.length, blink.length_functions, blink.style_engine,
  blink.style_property_serializer, blink.style_resolver, blink.style_transform, blink.css_unit_type,
    blink.css_unparsed_values;

type
  Kw = TCSSValueID;
  P = TCSSPropertyID;

var
  { all that have a name in a computed style, by name }
  gComputable: array of TCSSPropertyID;

{ Makes the list of all properties that such an object names, once for all. }
procedure FindComputable;
var
  ID: TCSSPropertyID;
  I: LongInt;

  { those that begin with a - are behind the others }
  function IsBefore(const A, B: UnicodeString): Boolean;
  begin
    if (A[1] = '-') <> (B[1] = '-') then Result := B[1] = '-' else Result := A < B;
  end;

begin
  if gComputable <> nil then Exit;
  for ID := kFirstCSSProperty to High(TCSSPropertyID) do
  begin
    { Shorthands have values here, but are not listed. }
    if IsShorthand(ID) or IsPropertyAlias(ID) or (GetCSSPropertyName(ID) = '') then Continue;
    if PropertyData(ID).Flags * [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kDisabled,
      TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kVisited] <> [] then
      Continue;
    { Its place in the order. }
    I := Length(gComputable);
    while (I > 0) and IsBefore(GetCSSPropertyName(ID), GetCSSPropertyName(gComputable[I - 1])) do Dec(I);
    Insert(ID, gComputable, I);
  end;
end;

constructor TComputedDeclaration.Create(AElement: TElement; APseudoId: TPseudoId);
begin
  inherited Create;
  FElement := AElement;
  FPseudoId := APseudoId;
end;

procedure TComputedDeclaration.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(FElement);
end;

{ There are none that could be changed. All functions that would use them are replaced below. }
function TComputedDeclaration.Properties: TCSSPropertyValueSet;
begin
  Result := nil;
end;

{ In the values that a style writes there is nothing of old pages. }
function TComputedDeclaration.Context: TCSSParserContext;
begin
  Result := TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode);
end;

function TComputedDeclaration.IsReadOnly: Boolean;
begin
  Result := True;
end;

{ The standard says that this is empty. }
function TComputedDeclaration.CssText: UnicodeString;
begin
  Result := '';
end;

{ nil if it has none: it is not in the page, or in no slot }
function TComputedDeclaration.StyleNow(NeedsLayout: Boolean; out Page: TPageLayout): TComputedStyle;
var
  Resolver: TStyleResolver;
  Around: TStyleSurroundings;
  Element: TElement;
begin
  Result := nil;
  Page := nil;
  { Nothing has a style that is not in a page. }
  if (FPseudoId = kPseudoIdInvalid) or not FElement.IsConnected then Exit;
  { Whatever scripts have changed is taken into account first. }
  if NeedsLayout then Page := LaidOut(FElement) else Page := Styled(FElement);
  if (Page = nil) or (Page.Engine = nil) then Exit;
  Result := StyleOf(FElement);
  { The element itself. The rest is for ::before and the like, whose style is worked out here, as the page may show
    none. }
  if (Result = nil) or (FPseudoId = kPseudoIdNone) then Exit;
  Around := Default(TStyleSurroundings);
  Around.ParentStyle := Result;
  Element := FElement;
  { The box around it is not always that of the element: those with display: contents have none. }
  while (Element <> nil) and (StyleOf(Element) <> nil) and (StyleOf(Element).Display = TDisplay.kContents) do
    Element := FlatParentElement(Element);
  Around.LayoutParent := Element;
  if Element <> nil then Around.LayoutParentStyle := StyleOf(Element);
  Around.RootStyle := StyleOf(FElement.GetDocument.DocumentElement);
  Resolver := Page.Engine.NewResolver;
  try
    Result := Resolver.StyleForPseudoElement(FElement, FPseudoId, Around);
    if (Result <> nil) and (FPseudoId in [kPseudoIdBefore, kPseudoIdAfter, kPseudoIdMarker]) and
      Assigned(AnimateStyle) then
      Result := AnimateStyle(Page.Engine, Resolver, FElement, FPseudoId, nil, Result, Around);
    if Result = nil then
    begin
      { there are no rules for it, so it has only what it inherits }
      Result := TComputedStyle.CreateInheriting(Around.ParentStyle, Page.Engine.Settings.InitialStyle);
    end;
  finally
    Resolver.Free;
  end;
end;

{ A number as CSS writes it. }
function FormatNumber(Value: Double): UnicodeString;
begin
  Result := TCSSNumericLiteralValue.Create(Value, TUnitType.kNumber).CssText;
end;

{ Within the browser lengths have the zoom of the page in them. A script does not see that. }
function PixelText(Value: Single; Style: TComputedStyle): UnicodeString;
begin
  Result := FormatNumber(Single(Value / Style.EffectiveZoom)) + 'px';
end;

{ The box of ::before and the like of that element, or nil. The box knows its element, but the element does not know the
  box, so it is looked for among those directly in the element. Boxes without a node may be around it. }
function PseudoBoxOf(Element: TElement; PseudoId: TPseudoId): TLayoutObject;
var
  Around: TLayoutObject;
begin
  Around := LayoutObjectOf(Element);
  if Around = nil then Exit(nil);
  Result := Around.NextInPreOrder(Around);
  while Result <> nil do
  begin
    if (Result.PseudoId = PseudoId) and (Result.Node = Element) then Exit;
    { what is in other elements does not belong to this one }
    if Result.IsAnonymous or (Result.Node = Element) then Result := Result.NextInPreOrder(Around)
    else Result := Result.NextInPreOrderAfterChildren(Around);
  end;
end;

{ what came out when it was laid out. False if that does not matter }
function TComputedDeclaration.UsedText(Page: TPageLayout; Style: TComputedStyle; ID: TCSSPropertyID;
  out Text: UnicodeString): Boolean;
var
  Box: TLayoutObject;
  Fragment: TPhysicalBoxFragment;
  Index: LongInt;
  Width, Height, Value, Z: Single;
  Matrix: TTransform;
  Origin: TPointF;
  Whole, Holder: TPhysicalRect;
  Around: TLayoutObject;
  AroundFragment: TPhysicalBoxFragment;
  I: LongInt;

  { A length that is given in pixels needs no layout to know what it is. }
  function IsFixed(Which: TCSSPropertyID): Boolean;
  begin
    Result := Style.Length(Which).LengthType = TLengthType.kFixed;
  end;

  { of a box that is moved from where it would be }
  function RelativeInset(Opposite: TCSSPropertyID; Whole: TLayoutUnit): Single;
  var
    Own, Other: TLength;
  begin
    Own := Style.Length(ID);
    Other := Style.Length(Opposite);
    if Own.LengthType <> TLengthType.kAuto then Result := ValueForLength(Own, Whole).ToFloat
    else if Other.LengthType = TLengthType.kAuto then Result := 0
    else Result := -ValueForLength(Other, Whole).ToFloat;
  end;

begin
  Result := False;
  { What is not drawn has no box. Then the value stays as it was written, but for a transform. }
  if FPseudoId <> kPseudoIdNone then Box := PseudoBoxOf(FElement, FPseudoId) else Box := LayoutObjectOf(FElement);
  if Box = nil then
  begin
    if ID = P.kTransform then
    begin
      Result := True;
      Text := 'none';
    end;
    Exit;
  end;
  { Something in a line is no box either: width and the like have no meaning for it. }
  Index := Page.FirstPiece(Box);
  if (Index < 0) or not (Box is TLayoutBox) then Exit;
  Fragment := Page.Piece(Index).Fragment;
  if Fragment = nil then Exit;
  Value := 0;
  { Now what the property says about the box. }
  case ID of
    { The size of the contents, or that of the border box if box-sizing says so. }
    P.kWidth, P.kHeight:
      begin
        Width := Fragment.Size.Width.ToFloat;
        Height := Fragment.Size.Height.ToFloat;
        if Style.BoxSizing <> Kw.kBorderBox then
        begin
          Width := (Fragment.Size.Width - Fragment.Border.Left - Fragment.Border.Right - Fragment.Padding.Left -
            Fragment.Padding.Right).ToFloat;
          Height := (Fragment.Size.Height - Fragment.Border.Top - Fragment.Border.Bottom - Fragment.Padding.Top -
            Fragment.Padding.Bottom).ToFloat;
        end;
        if ID = P.kWidth then Value := Width else Value := Height;
        if Value < 0 then Value := 0;
      end;
    { Percentages and auto have become lengths. }
    P.kMarginLeft, P.kMarginTop, P.kMarginRight, P.kMarginBottom:
      begin
        if IsFixed(ID) then Exit;
        case ID of
          P.kMarginLeft: Value := Fragment.Margins.Left.ToFloat;
          P.kMarginTop: Value := Fragment.Margins.Top.ToFloat;
          P.kMarginRight: Value := Fragment.Margins.Right.ToFloat;
        else
          Value := Fragment.Margins.Bottom.ToFloat;
        end;
      end;
    P.kPaddingLeft, P.kPaddingTop, P.kPaddingRight, P.kPaddingBottom:
      begin
        if IsFixed(ID) then Exit;
        case ID of
          P.kPaddingLeft: Value := Fragment.Padding.Left.ToFloat;
          P.kPaddingTop: Value := Fragment.Padding.Top.ToFloat;
          P.kPaddingRight: Value := Fragment.Padding.Right.ToFloat;
        else
          Value := Fragment.Padding.Bottom.ToFloat;
        end;
      end;
    { Where a box that is taken out of its place has come to lie. }
    P.kLeft, P.kTop, P.kRight, P.kBottom:
      begin
        if IsFixed(ID) or (Style.Position = Kw.kStatic) or (Style.Position = Kw.kSticky) then Exit;
        Around := Box.ContainingBlock;
        I := Page.FirstPiece(Around);
        if I < 0 then Exit;
        AroundFragment := Page.Piece(I).Fragment;
        if AroundFragment = nil then Exit;
        { It has only been moved. A percentage is of the size of the contents of the block around. }
        if Style.Position = Kw.kRelative then
          case ID of
            P.kLeft, P.kRight:
              begin
                Whole.Size.Width := AroundFragment.Size.Width - AroundFragment.Border.Left - AroundFragment.Border.Right
                  - AroundFragment.Padding.Left - AroundFragment.Padding.Right;
                if ID = P.kLeft then Value := RelativeInset(P.kRight, Whole.Size.Width)
                else Value := RelativeInset(P.kLeft, Whole.Size.Width);
              end;
          else
            Whole.Size.Height := AroundFragment.Size.Height - AroundFragment.Border.Top - AroundFragment.Border.Bottom -
              AroundFragment.Padding.Top - AroundFragment.Padding.Bottom;
            if ID = P.kTop then Value := RelativeInset(P.kBottom, Whole.Size.Height)
            else Value := RelativeInset(P.kTop, Whole.Size.Height);
          end
        else
        begin
          { With absolute and fixed: how far the edges, with the margins, are from the inner edges of the border of the
            block around. }
          Holder := TPhysicalRect.Create(Page.Piece(I).Offset, Page.Piece(I).Size);
          Whole := TPhysicalRect.Create(Page.Piece(Index).Offset, Fragment.Size);
          case ID of
            P.kLeft: Value := (Whole.Left - Holder.Left - AroundFragment.Border.Left - Fragment.Margins.Left).ToFloat;
            P.kTop: Value := (Whole.Top - Holder.Top - AroundFragment.Border.Top - Fragment.Margins.Top).ToFloat;
            P.kRight: Value := (Holder.Right - AroundFragment.Border.Right - Whole.Right -
              Fragment.Margins.Right).ToFloat;
          else
            Value := (Holder.Bottom - AroundFragment.Border.Bottom - Whole.Bottom - Fragment.Margins.Bottom).ToFloat;
          end;
        end;
      end;
    { All functions of a transform become one matrix. }
    P.kTransform:
      begin
        Result := True;
        if (Style.Transform = nil) or IsWordValue(Style.Transform, Kw.kNone) then Text := 'none'
        else
        begin
          Matrix := TTransform.Translation(0, 0);
          ApplyTransformList(Style, TSizeF.Create(Fragment.Size.Width.ToFloat, Fragment.Size.Height.ToFloat), Matrix);
          { The six numbers of a matrix in the plane, column by column. The last two are lengths, so the zoom is taken
            out. }
          if Matrix.Is2dTransform then
          begin
            Text := 'matrix(';
            for I := 0 to 5 do
            begin
              if I > 0 then Text := Text + ', ';
              if I < 4 then Text := Text + FormatNumber(Matrix.RC[I and 1, I div 2])
              else Text := Text + FormatNumber(Matrix.RC[I and 1, 3] / Style.EffectiveZoom);
            end;
          end
          else
          begin
            { All sixteen, column by column. }
            Text := 'matrix3d(';
            for I := 0 to 15 do
            begin
              if I > 0 then Text := Text + ', ';
              Text := Text + FormatNumber(Matrix.RC[I and 3, I div 4]);
            end;
          end;
          Text := Text + ')';
        end;
        Exit;
      end;
    { The point around which it turns, in pixels from the corner of the box. }
    P.kTransformOrigin:
      begin
        Origin := TransformOriginOf(Style, TRectF.Create(0, 0, Fragment.Size.Width.ToFloat,
          Fragment.Size.Height.ToFloat), Z);
        Text := PixelText(Origin.X, Style) + ' ' + PixelText(Origin.Y, Style);
        if Z <> 0 then Text := Text + ' ' + PixelText(Z, Style);
        Exit(True);
      end;
    P.kPerspectiveOrigin:
      begin
        Origin := PerspectiveOriginOf(Style, TSizeF.Create(Fragment.Size.Width.ToFloat,
          Fragment.Size.Height.ToFloat));
        Text := PixelText(Origin.X, Style) + ' ' + PixelText(Origin.Y, Style);
        Exit(True);
      end;
  else
    Exit;
  end;
  Text := PixelText(Value, Style);
  Result := True;
end;

{ The value of a property as a script sees it. }
function TComputedDeclaration.TextOf(ID: TCSSPropertyID): UnicodeString;
var
  Style: TComputedStyle;
  Page: TPageLayout;
  NeedsLayout: Boolean;
  Parts: TCSSPropertyValueSet;
  Part: TCSSPropertyValue;
  I: LongInt;
  Text: UnicodeString;
begin
  Result := '';
  if ID = P.kAll then Exit;
  { A shorthand has a value if all its parts together can be written as one. }
  if IsShorthand(ID) then
  begin
    Parts := TCSSPropertyValueSet.Create(Default(TCSSPropertyValues), TCSSParserMode.kHTMLStandardMode);
    for I := 0 to LonghandCount(ID) - 1 do
    begin
      Text := TextOf(LonghandOf(ID, I));
      if Text = '' then Exit;
      Part := Default(TCSSPropertyValue);
      Part.ID := LonghandOf(ID, I);
      Part.Value := ParseValueText(Part.ID, Text, Context);
      if Part.Value = nil then Exit;
      Parts.SetLonghand(Part);
    end;
    Exit(ShorthandText(Parts, ID));
  end;
  { Those that the browser has only for itself. }
  if PropertyData(ID).Flags * [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kDisabled,
    TCSSPropertyFlag.kDescriptorOnly] <> [] then
    Exit;
  { Laying out takes time, so it is only done for properties that depend on it. }
  NeedsLayout := TCSSPropertyFlag.kLayoutDependent in PropertyData(ID).Flags;
  Style := StyleNow(NeedsLayout, Page);
  if Style = nil then Exit;
  { inline-size is width or height, whichever way the text runs. }
  ID := ResolveSurrogateProperty(ID, Style.WritingMode, Style.Direction);
  if NeedsLayout and UsedText(Page, Style, ID, Text) then Exit(Text);
  Result := ComputedStyleText(Style, ID);
end;

{ The value of a variable. One that is registered has a real value, and any other one is a text. }
function TComputedDeclaration.TextOf(const CustomName: TAtomicString): UnicodeString;
var
  Style: TComputedStyle;
  Page: TPageLayout;
  Variable: TStyleVariable;
  Registration: TPropertyRegistration;
begin
  Result := '';
  Style := StyleNow(False, Page);
  if Style = nil then Exit;
  if not Style.FindVariable(CustomName, Variable) then
  begin
    { nobody has set it, but @property may give it a value }
    Registration := nil;
    if Page.Engine.Settings.Registry <> nil then Registration := Page.Engine.Settings.Registry.Find(CustomName);
    if (Registration <> nil) and (Registration.InitialValue <> nil) then Result := Registration.InitialValue.CssText;
    Exit;
  end;
  if Variable.Value <> nil then Result := Variable.Value.CssText
  else if Variable.Data <> nil then Result := Variable.Data.Serialize;
end;

{ in the order of their names }
function TComputedDeclaration.CustomNames(Style: TComputedStyle): TAtomicStrings;

  { Goes through the variables that were set here and those that came from elements around. Only those count that still
    have a value. }
  procedure AddFrom(Variables: TStyleVariables);
  var
    Name: TAtomicString;
    Variable: TStyleVariable;
    Entry: TStyleVariables.TMap.PEntry;
    I: SizeInt;
  begin
    while Variables <> nil do
    begin
      for Entry in Variables.Map do
      begin
        Name := Entry.Key;
        if not Style.FindVariable(Name, Variable) or (Variable.Data = nil) and (Variable.Value = nil) then Continue;
        { Its place in the order. The same name may come more than once. }
        I := Result.Size;
        while (I > 0) and (Result[I - 1].Text > Name.Text) do Dec(I);
        if (I > 0) and (Result[I - 1] = Name) then Continue;
        Result.Insert(I, Name);
      end;
      Variables := Variables.Root;
    end;
  end;

begin
  Result.Clear;
  AddFrom(Style.InheritedVariables);
  AddFrom(Style.NonInheritedVariables);
end;

{ All properties, and behind them the variables. }
function TComputedDeclaration.Count: LongInt;
var
  Page: TPageLayout;
  Style: TComputedStyle;
begin
  Style := StyleNow(False, Page);
  if Style = nil then Exit(0);
  FindComputable;
  Result := Length(gComputable) + CustomNames(Style).Size;
end;

{ The first names are the same for each element. Those of the variables are not. }
function TComputedDeclaration.NameOf(Index: LongInt): UnicodeString;
var
  Page: TPageLayout;
  Style: TComputedStyle;
  Names: TAtomicStrings;
begin
  Result := '';
  Style := StyleNow(False, Page);
  if Style = nil then Exit;
  FindComputable;
  if Index < Length(gComputable) then Exit(GetCSSPropertyName(gComputable[Index]));
  Names := CustomNames(Style);
  Dec(Index, Length(gComputable));
  if Index < Names.Size then Result := Names[Index].Text;
end;

end.
