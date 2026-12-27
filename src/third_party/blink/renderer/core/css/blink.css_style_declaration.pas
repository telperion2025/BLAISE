{ blink.css_style_declaration - declarations as a script sees them: what element.style, rule.style and
  getComputedStyle give. After Chromium 150's third_party/blink/renderer/core/css/css_style_declaration.*,
  abstract_property_set_css_style_declaration.*, inline_css_style_declaration.* and
  style_rule_css_style_declaration.*. Copyright (C) 2004-2012 Apple Inc., 2006 Samuel Weinig, 2011 Research In Motion
  Limited. Pascal version copyright (c) 2026 telperion2025. GNU LGPL 2 or later, see LICENSES.

  What is different here:
  - The attribute style is always written at once. The declarations of an element are read from it again if somebody
    else changed it. }
unit blink.css_style_declaration;

{$mode delphi}{$H+}{$implicitexceptions off}{$scopedenums on}

interface

uses
  blink.heap, blink.atomic_string, blink.script_wrappable, blink.v8_binding, blink.dom, blink.css_property_names,
  blink.css_property_value_set, blink.css_parser_context;

type
  TCSSStyleDeclaration = class(TScriptWrappable)
  public
    function IdlInterface: LongInt; override;
    { those that may be changed. nil if there are none }
    function Properties: TCSSPropertyValueSet; virtual; abstract;
    { what is in Properties is another now }
    procedure Changed; virtual;
    procedure ReplaceAll(const Text: UnicodeString); virtual;
    function Context: TCSSParserContext; virtual; abstract;
    function ParentRule: TScriptWrappable; virtual;
    { they are computed }
    function IsReadOnly: Boolean; virtual;

    function CssText: UnicodeString; virtual;
    function Count: LongInt; virtual;
    function NameOf(Index: LongInt): UnicodeString; virtual;
    function TextOf(ID: TCSSPropertyID): UnicodeString; overload; virtual;
    function TextOf(const CustomName: TAtomicString): UnicodeString; overload; virtual;
    { an empty Value takes it away }
    procedure SetText(ID: TCSSPropertyID; const CustomName, Value: UnicodeString; IsImportant: Boolean);
    function Remove(const Name: UnicodeString): UnicodeString;
  end;

  { of an element }
  TInlineStyle = class(TCSSStyleDeclaration)
  private
    FProperties: TCSSPropertyValueSet;
    { of which they were read }
    FText: UnicodeString;
  public
    Element: TElement;
    constructor Create(AElement: TElement);
    procedure Trace(Visitor: TVisitor); override;
    function Properties: TCSSPropertyValueSet; override;
    procedure Changed; override;
    procedure ReplaceAll(const Text: UnicodeString); override;
    function Context: TCSSParserContext; override;
  end;

function InlineStyleOf(Element: TElement): TInlineStyle;

procedure RegisterStyleDeclarations;

implementation

uses
  v8.objects, blink.idl, blink.string_view, blink.string_functions, blink.qualified_name, blink.css_parser_mode,
  blink.css_tokenizer, blink.css_property_value, blink.css_value, blink.css_property_parser, blink.css_parser,
  blink.css_variable_parser, blink.style_property_serializer, blink.reflection;

{ TCSSStyleDeclaration }

function TCSSStyleDeclaration.IdlInterface: LongInt;
begin
  Result := iCSSStyleDeclaration;
end;

procedure TCSSStyleDeclaration.Changed;
begin
end;

function TCSSStyleDeclaration.ParentRule: TScriptWrappable;
begin
  Result := nil;
end;

function TCSSStyleDeclaration.IsReadOnly: Boolean;
begin
  Result := False;
end;

function TCSSStyleDeclaration.CssText: UnicodeString;
begin
  Result := StyleText(Properties);
end;

function TCSSStyleDeclaration.Count: LongInt;
begin
  Result := Properties.Count;
end;

function TCSSStyleDeclaration.NameOf(Index: LongInt): UnicodeString;
var
  Item: TCSSPropertyValue;
begin
  if (Index < 0) or (Index >= Count) then Exit('');
  Item := Properties[Index];
  if Item.ID = TCSSPropertyID.kVariable then Result := UnicodeString(Item.CustomName)
  else Result := GetCSSPropertyName(Item.ID);
end;

function TCSSStyleDeclaration.TextOf(ID: TCSSPropertyID): UnicodeString;
begin
  Result := PropertyValueText(Properties, ID);
end;

function TCSSStyleDeclaration.TextOf(const CustomName: TAtomicString): UnicodeString;
begin
  Result := PropertyValueText(Properties, CustomName);
end;

procedure TCSSStyleDeclaration.ReplaceAll(const Text: UnicodeString);
var
  Old, New: TCSSPropertyValueSet;
  I: SizeInt;
begin
  New := ParseInlineStyle(Text, Context);
  Old := Properties;
  for I := Old.Count - 1 downto 0 do
    if Old[I].ID = TCSSPropertyID.kVariable then Old.Remove(Old[I].CustomName) else Old.Remove(Old[I].ID);
  for I := 0 to New.Count - 1 do Old.SetLonghand(New[I]);
  Changed;
end;

procedure TCSSStyleDeclaration.SetText(ID: TCSSPropertyID; const CustomName, Value: UnicodeString; IsImportant:
  Boolean);
var
  Stream: TCSSParserTokenStream;
  Parsed: TCSSPropertyValues;
  V: TCSSValue;
  Item: TCSSPropertyValue;
  I: SizeInt;
  HasChanged: Boolean;
  Ignored: Boolean;
begin
  if Value = '' then
  begin
    if ID = TCSSPropertyID.kVariable then HasChanged := Properties.Remove(TAtomicString.Create(CustomName))
    else HasChanged := Properties.Remove(ResolveCSSPropertyID(ID));
    if HasChanged then Changed;
    Exit;
  end;
  Parsed.Clear;
  Stream.Init(Value);
  if ID = TCSSPropertyID.kVariable then
  begin
    Stream.EnsureLookAhead;
    V := ConsumeCSSWideKeywordOnly(Stream, False, Ignored);
    if V = nil then V := ParseDeclarationValue(Value, False, Context);
    if V = nil then Exit;
    Parsed.AddCustom(TAtomicString.Create(CustomName), V, False);
  end
  else if not ParsePropertyValue(ID, False, Stream, Context, Parsed) then Exit;
  HasChanged := False;
  for I := 0 to Parsed.Count - 1 do
  begin
    Item := Parsed[I];
    Item.IsImportant := IsImportant;
    if Properties.SetLonghand(Item) then HasChanged := True;
  end;
  if HasChanged then Changed;
end;

{ what it was; empty for a shorthand }
function TCSSStyleDeclaration.Remove(const Name: UnicodeString): UnicodeString;
var
  ID: TCSSPropertyID;
  HasChanged: Boolean;
begin
  Result := '';
  ID := CssPropertyID(Name);
  if ID = TCSSPropertyID.kInvalid then Exit;
  if ID = TCSSPropertyID.kVariable then
  begin
    Result := TextOf(TAtomicString.Create(Name));
    HasChanged := Properties.Remove(TAtomicString.Create(Name));
  end
  else
  begin
    if not IsShorthand(ID) then Result := TextOf(ID);
    HasChanged := Properties.Remove(ID);
  end;
  if HasChanged then Changed;
end;

{ TInlineStyle }

constructor TInlineStyle.Create(AElement: TElement);
begin
  inherited Create;
  Element := AElement;
end;

procedure TInlineStyle.Trace(Visitor: TVisitor);
begin
  inherited Trace(Visitor);
  Visitor.Trace(Element);
  Visitor.Trace(FProperties);
end;

function TInlineStyle.Context: TCSSParserContext;
var
  Mode: TCSSParserMode;
begin
  if Element.GetDocument.InQuirksMode and Element.IsHTMLElement then Mode := kHTMLQuirksMode
  else Mode := kHTMLStandardMode;
  Result := TCSSParserContext.Create(Mode, not Element.GetDocument.IsXML, BaseUrl(Element.GetDocument));
  Result.Charset := UTF8Encode(Element.GetDocument.CharacterSet);
end;

function TInlineStyle.Properties: TCSSPropertyValueSet;
var
  Text: UnicodeString;
begin
  Text := UnicodeString(Element.GetAttribute(TQualifiedName(kStyleAttr)));
  if (FProperties = nil) or (Text <> FText) then
  begin
    FProperties := ParseInlineStyle(Text, Context);
    FText := Text;
  end;
  Result := FProperties;
end;

procedure TInlineStyle.Changed;
begin
  FText := StyleText(FProperties);
  Element.SetAttribute(TQualifiedName(kStyleAttr), TAtomicString.Create(FText));
end;

procedure TInlineStyle.ReplaceAll(const Text: UnicodeString);
begin
  FProperties := ParseInlineStyle(Text, Context);
  Changed;
end;

function InlineStyleOf(Element: TElement): TInlineStyle;
begin
  Result := TInlineStyle(Element.Parts['style']);
  if Result <> nil then Exit;
  Result := TInlineStyle.Create(Element);
  Element.Parts['style'] := Result;
end;

{ --- for scripts --- }

{ of a name in JavaScript, such as borderTop, webkitTransform or border-top }
function PropertyOfName(const Name: UnicodeString): TCSSPropertyID;
var
  Ch: WideChar;
  Text: UnicodeString;
  HasDash, HasUpper: Boolean;
  I: LongInt;
begin
  Result := TCSSPropertyID.kInvalid;
  if Name = '' then Exit;
  Text := '';
  HasDash := False;
  HasUpper := False;
  if ((Name[1] = 'w') or (Name[1] = 'W')) and (Copy(Name, 2, 5) = 'ebkit') and (Length(Name) > 6) and
    (Name[7] in ['A'..'Z']) then
    Text := '-'
  else if Name[1] in ['A'..'Z'] then Exit;
  for I := 1 to Length(Name) do
  begin
    Ch := Name[I];
    if Ch in ['A'..'Z'] then
    begin
      HasUpper := True;
      if I > 1 then Text := Text + '-';
      Text := Text + WideChar(Ord(Ch) + 32);
    end
    else
    begin
      if Ch = '-' then HasDash := True;
      Text := Text + Ch;
    end;
  end;
  if HasDash and HasUpper then Exit;
  Result := UnresolvedCSSPropertyID(TStringView.Create(Text));
  if (Result = TCSSPropertyID.kVariable) or (Result = TCSSPropertyID.kInvalid) then Exit(TCSSPropertyID.kInvalid);
  if TCSSPropertyFlag.kDescriptorOnly in PropertyData(ResolveCSSPropertyID(Result)).Flags then
    Result := TCSSPropertyID.kInvalid;
end;

function ScriptName(ID: TCSSPropertyID): UnicodeString;
var
  Ch: WideChar;
  AfterDash: Boolean;
begin
  Result := '';
  AfterDash := False;
  for Ch in GetCSSPropertyName(ID) do
  begin
    if Ch = '-' then
    begin
      AfterDash := Result <> '';
      Continue;
    end;
    if AfterDash and (Ch in ['a'..'z']) then Result := Result + WideChar(Ord(Ch) - 32) else Result := Result + Ch;
    AfterDash := False;
  end;
end;

{ True if it is read only, and says so }
function IsComputed(C: TCall; const Name: UnicodeString): Boolean;
begin
  Result := TCSSStyleDeclaration(C.This).IsReadOnly;
  if not Result then Exit;
  if Name = '' then
    C.Throw(TDOMExceptionCode.kNoModificationAllowedError, 'These styles are computed, and therefore read-only.')
  else
    C.Throw(TDOMExceptionCode.kNoModificationAllowedError,
      'These styles are computed, and therefore the ''' + Name + ''' property is read-only.');
end;

procedure GetCssText(C: TCall);
begin
  C.ReturnText(TCSSStyleDeclaration(C.This).CssText);
end;

procedure SetCssText(C: TCall);
begin
  if not IsComputed(C, '') then TCSSStyleDeclaration(C.This).ReplaceAll(C.Text(0));
end;

procedure GetLength(C: TCall);
begin
  C.ReturnInt(TCSSStyleDeclaration(C.This).Count);
end;

procedure GetParentRule(C: TCall);
begin
  C.Return(TCSSStyleDeclaration(C.This).ParentRule);
end;

procedure GetCssFloat(C: TCall);
begin
  C.ReturnText(TCSSStyleDeclaration(C.This).TextOf(TCSSPropertyID.kFloat));
end;

procedure SetCssFloat(C: TCall);
begin
  if not IsComputed(C, 'float') then
    TCSSStyleDeclaration(C.This).SetText(TCSSPropertyID.kFloat, '', C.Text(0), False);
end;

procedure GetPropertyValue(C: TCall);
var
  ID: TCSSPropertyID;
begin
  ID := CssPropertyID(C.Text(0));
  if ID = TCSSPropertyID.kInvalid then C.ReturnText('')
  else if ID = TCSSPropertyID.kVariable then
    C.ReturnText(TCSSStyleDeclaration(C.This).TextOf(TAtomicString.Create(C.Text(0))))
  else C.ReturnText(TCSSStyleDeclaration(C.This).TextOf(ID));
end;

procedure GetPropertyPriority(C: TCall);
var
  ID: TCSSPropertyID;
  Style: TCSSStyleDeclaration;
  I: SizeInt;
  IsImportant: Boolean;
begin
  Style := TCSSStyleDeclaration(C.This);
  ID := CssPropertyID(C.Text(0));
  IsImportant := False;
  if (ID <> TCSSPropertyID.kInvalid) and not Style.IsReadOnly then
    if ID = TCSSPropertyID.kVariable then
    begin
      I := Style.Properties.FindPropertyIndex(TAtomicString.Create(C.Text(0)));
      IsImportant := (I >= 0) and Style.Properties[I].IsImportant;
    end
    else IsImportant := IsPropertyImportant(Style.Properties, ID);
  if IsImportant then C.ReturnText('important') else C.ReturnText('');
end;

procedure GetItem(C: TCall);
begin
  C.ReturnText(TCSSStyleDeclaration(C.This).NameOf(C.Int(0)));
end;

procedure GetItemOrNothing(C: TCall);
begin
  if C.Int(0) < TCSSStyleDeclaration(C.This).Count then GetItem(C) else C.IsMissing := True;
end;

function StyleLength(Obj: TScriptWrappable): LongWord;
begin
  Result := TCSSStyleDeclaration(Obj).Count;
end;

procedure RemoveProperty(C: TCall);
begin
  if not IsComputed(C, C.Text(0)) then C.ReturnText(TCSSStyleDeclaration(C.This).Remove(C.Text(0)));
end;

procedure SetProperty(C: TCall);
var
  ID: TCSSPropertyID;
  Priority: UnicodeString;
begin
  if IsComputed(C, C.Text(0)) then Exit;
  ID := UnresolvedCSSPropertyID(TStringView.Create(C.Text(0)));
  if ID = TCSSPropertyID.kInvalid then Exit;
  Priority := C.Text(2);
  if (Priority <> '') and (ToAsciiLowerString(Priority) <> 'important') then Exit;
  TCSSStyleDeclaration(C.This).SetText(ID, C.Text(0), C.Text(1), Priority <> '');
end;

procedure GetNamed(C: TCall);
var
  ID: TCSSPropertyID;
begin
  ID := PropertyOfName(C.Text(0));
  if ID = TCSSPropertyID.kInvalid then C.IsMissing := True
  else C.ReturnText(TCSSStyleDeclaration(C.This).TextOf(ResolveCSSPropertyID(ID)));
end;

procedure SetNamed(C: TCall);
var
  ID: TCSSPropertyID;
begin
  ID := PropertyOfName(C.Text(0));
  if ID = TCSSPropertyID.kInvalid then C.IsMissing := True
  else if not IsComputed(C, GetCSSPropertyName(ID)) then
    TCSSStyleDeclaration(C.This).SetText(ID, '', C.Text(1), False);
end;

var
  gNames: TNameArray;

function StyleNames(Obj: TScriptWrappable): TNameArray;
var
  ID: TCSSPropertyID;
  Name: UnicodeString;
  I: LongInt;
begin
  if gNames = nil then
    for ID := kFirstCSSProperty to High(TCSSPropertyID) do
    begin
      if PropertyData(ID).Flags * [TCSSPropertyFlag.kInternal, TCSSPropertyFlag.kDisabled, TCSSPropertyFlag.kSurrogate,
        TCSSPropertyFlag.kDescriptorOnly, TCSSPropertyFlag.kVisited] <> [] then
        Continue;
      if GetCSSPropertyName(ID) = '' then Continue;
      Name := ScriptName(ID);
      I := Length(gNames);
      while (I > 0) and (gNames[I - 1] > Name) do Dec(I);
      Insert(Name, gNames, I);
    end;
  Result := gNames;
end;

procedure GetStyle(C: TCall);
begin
  C.Return(InlineStyleOf(TElement(C.This)));
end;

procedure RegisterStyleDeclarations;
var
  S: PSpecialHandlers;
begin
  Attribute(CSSStyleDeclaration_cssText, GetCssText, SetCssText);
  Attribute(CSSStyleDeclaration_cssFloat, GetCssFloat, SetCssFloat);
  Getter(CSSStyleDeclaration_length, GetLength);
  Getter(CSSStyleDeclaration_parentRule, GetParentRule);
  Method(CSSStyleDeclaration_getPropertyValue, GetPropertyValue);
  Method(CSSStyleDeclaration_getPropertyPriority, GetPropertyPriority);
  Method(CSSStyleDeclaration_item, GetItem);
  Method(CSSStyleDeclaration_removeProperty, RemoveProperty);
  Method(CSSStyleDeclaration_setProperty, SetProperty);
  S := SpecialHandlers(iCSSStyleDeclaration);
  S.Length := StyleLength;
  S.Item := GetItemOrNothing;
  S.Named := GetNamed;
  S.SetNamed := SetNamed;
  S.Names := StyleNames;
  Getter(ElementCSSInlineStyle_style, GetStyle);
end;

end.
