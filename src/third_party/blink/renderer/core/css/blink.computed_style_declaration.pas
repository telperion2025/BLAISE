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
  TComputedDeclaration = class(TCSSStyleDeclaration)
  private
    FElement: TElement;
    FPseudoId: TPseudoId;
    function StyleNow(NeedsLayout: Boolean; out Page: TPageLayout): TComputedStyle;
    function UsedText(Page: TPageLayout; Style: TComputedStyle; ID: TCSSPropertyID; out Text: UnicodeString): Boolean;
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
  gfx.geometry, gfx.transform, blink.idl, blink.computed_style_text, blink.css_direction_aware_resolver,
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
    if IsShorthand(ID) or IsPropertyAlias(ID) or (GetCSSPropertyName(ID) = '') then Continue;
    if PropertyData(ID).Flags * [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kDisabled,
      TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kVisited] <> [] then
      Continue;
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

function TComputedDeclaration.Properties: TCSSPropertyValueSet;
begin
  Result := nil;
end;

function TComputedDeclaration.Context: TCSSParserContext;
begin
  Result := TCSSParserContext.Create(TCSSParserMode.kHTMLStandardMode);
end;

function TComputedDeclaration.IsReadOnly: Boolean;
begin
  Result := True;
end;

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
  if (FPseudoId = kPseudoIdInvalid) or not FElement.IsConnected then Exit;
  if NeedsLayout then Page := LaidOut(FElement) else Page := Styled(FElement);
  if (Page = nil) or (Page.Engine = nil) then Exit;
  Result := StyleOf(FElement);
  if (Result = nil) or (FPseudoId = kPseudoIdNone) then Exit;
  Around := Default(TStyleSurroundings);
  Around.ParentStyle := Result;
  Element := FElement;
  while (Element <> nil) and (StyleOf(Element) <> nil) and (StyleOf(Element).Display = TDisplay.kContents) do
    Element := FlatParentElement(Element);
  Around.LayoutParent := Element;
  if Element <> nil then Around.LayoutParentStyle := StyleOf(Element);
  Around.RootStyle := StyleOf(FElement.GetDocument.DocumentElement);
  Resolver := Page.Engine.NewResolver;
  try
    Result := Resolver.StyleForPseudoElement(FElement, FPseudoId, Around);
    if Result = nil then
    begin
      { there are no rules for it, so it has only what it inherits }
      Result := TComputedStyle.CreateInheriting(Around.ParentStyle, Page.Engine.Settings.InitialStyle);
    end;
  finally
    Resolver.Free;
  end;
end;

function FormatNumber(Value: Double): UnicodeString;
begin
  Result := TCSSNumericLiteralValue.Create(Value, TUnitType.kNumber).CssText;
end;

function PixelText(Value: Single; Style: TComputedStyle): UnicodeString;
begin
  Result := FormatNumber(Single(Value / Style.EffectiveZoom)) + 'px';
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
  if FPseudoId <> kPseudoIdNone then Box := nil else Box := LayoutObjectOf(FElement);
  if Box = nil then
  begin
    if ID = P.kTransform then
    begin
      Result := True;
      Text := 'none';
    end;
    Exit;
  end;
  Index := Page.FirstPiece(Box);
  if (Index < 0) or not (Box is TLayoutBox) then Exit;
  Fragment := Page.Piece(Index).Fragment;
  if Fragment = nil then Exit;
  Value := 0;
  case ID of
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
    P.kLeft, P.kTop, P.kRight, P.kBottom:
      begin
        if IsFixed(ID) or (Style.Position = Kw.kStatic) or (Style.Position = Kw.kSticky) then Exit;
        Around := Box.ContainingBlock;
        I := Page.FirstPiece(Around);
        if I < 0 then Exit;
        AroundFragment := Page.Piece(I).Fragment;
        if AroundFragment = nil then Exit;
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
    P.kTransform:
      begin
        Result := True;
        if (Style.Transform = nil) or IsWordValue(Style.Transform, Kw.kNone) then Text := 'none'
        else
        begin
          Matrix := TTransform.Translation(0, 0);
          ApplyTransformList(Style, TSizeF.Create(Fragment.Size.Width.ToFloat, Fragment.Size.Height.ToFloat), Matrix);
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
  if PropertyData(ID).Flags * [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kDisabled,
    TCSSPropertyFlag.kDescriptorOnly] <> [] then
    Exit;
  NeedsLayout := (TCSSPropertyFlag.kLayoutDependent in PropertyData(ID).Flags) and (FPseudoId = kPseudoIdNone);
  Style := StyleNow(NeedsLayout, Page);
  if Style = nil then Exit;
  ID := ResolveSurrogateProperty(ID, Style.WritingMode, Style.Direction);
  if NeedsLayout and UsedText(Page, Style, ID, Text) then Exit(Text);
  Result := ComputedStyleText(Style, ID);
end;

function TComputedDeclaration.TextOf(const CustomName: TAtomicString): UnicodeString;
var
  Style: TComputedStyle;
  Page: TPageLayout;
  Variable: TStyleVariable;
begin
  Result := '';
  Style := StyleNow(False, Page);
  if (Style = nil) or not Style.FindVariable(CustomName, Variable) then Exit;
  if Variable.Value <> nil then Result := Variable.Value.CssText
  else if Variable.Data <> nil then Result := Variable.Data.Serialize;
end;

{ in the order of their names }
function TComputedDeclaration.CustomNames(Style: TComputedStyle): TAtomicStrings;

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
